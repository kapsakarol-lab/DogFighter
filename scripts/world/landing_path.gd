class_name LandingPath
extends RefCounted
# The way down to a runway from wherever you are. The craft makes one steady
# turn, flies straight, then makes a second steady turn onto the strip, which is
# how a pilot would really do it, so it looks right from any side. If you are too
# high for that, it circles first to lose the height. Both ends of the strip and
# every pair of turns are tried, shortest first, and one that would clip a rock
# is thrown away.

const STEP: float = 20.0  # feet between points

var island: Island
var points: PackedVector2Array = []
var heights: PackedFloat32Array = []
var heading_down: float = 0.0  # which way along the strip it lands
var touchdown: int = 0  # the point where the turning is over and only rolling out is left
var _speed: float
var _along: float = 0.0


static func plan(for_island: Island, craft: Craft) -> LandingPath:
	if not for_island.can_land(craft):
		return null
	if craft.stats.kind == "balloon":
		return _straight_down(for_island, craft)
	var speed: float = clampf(craft.flight.speed, Rules.landing_speed_min, Rules.landing_speed_max)
	var r: float = speed * Rules.landing_turn_radius_per_speed
	var ways: Array[Dictionary] = []
	for down in [for_island.strip_heading, for_island.strip_heading + PI]:
		var direction: Vector2 = Vector2.from_angle(down)
		var gate: Vector2 = for_island.pos - direction * (for_island.strip_length * 0.5 + 80.0)
		for first in [-1.0, 1.0]:
			for second in [-1.0, 1.0]:
				var way: Dictionary = _two_turns(craft.pos, craft.flight.heading, gate, down, r, first, second)
				if not way.is_empty():
					way["down"] = down
					ways.append(way)
	# Circling costs length too, so count it before choosing the shortest.
	var drop: float = craft.altitude - for_island.altitude
	for way in ways:
		var short_by: float = drop / Rules.landing_steepness - way["length"]
		way["circles"] = maxi(ceili(short_by / (TAU * r)), 0)
		way["length"] += way["circles"] * TAU * r
	ways.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["length"] < b["length"])
	var nearby: Array[Node] = Game.islands.filter(func(i: Island) -> bool:
		return i.pos.distance_to(for_island.pos) < i.radius * 1.3 + 3000.0 and i.altitude + i.peak > for_island.altitude - 10.0 and i.altitude - i.thickness < craft.altitude + 10.0)
	for way in ways:
		var path := LandingPath.new()
		path.island = for_island
		path._speed = speed
		path._draw_way(craft, way, r)
		if path._is_clear(nearby):
			return path
	return null


# The shortest turn, straight, turn between two places and headings. Sides are
# -1 for left and 1 for right. Empty if the two circles are too close to cross.
static func _two_turns(from: Vector2, from_heading: float, to: Vector2, to_heading: float, r: float, first: float, second: float) -> Dictionary:
	var c1: Vector2 = from + Vector2.from_angle(from_heading + PI * 0.5) * r * first
	var c2: Vector2 = to + Vector2.from_angle(to_heading + PI * 0.5) * r * second
	var gap: Vector2 = c2 - c1
	var line: float = gap.length()
	var course: float = gap.angle() if line > 1.0 else from_heading
	if first != second:
		if line < 2.0 * r:
			return {}
		course += first * asin(2.0 * r / line)
		line = sqrt(line * line - 4.0 * r * r)
	var turn_1: float = fposmod(first * (course - from_heading), TAU)
	var turn_2: float = fposmod(second * (to_heading - course), TAU)
	# Rounding can turn "already pointing there" into a whole extra circle.
	if turn_1 > TAU - 0.02: turn_1 = 0.0
	if turn_2 > TAU - 0.02: turn_2 = 0.0
	return {"length": r * (turn_1 + turn_2) + line, "first": first, "second": second, "turn_1": turn_1, "turn_2": turn_2, "line": line}


func _draw_way(craft: Craft, way: Dictionary, r: float) -> void:
	heading_down = way["down"]
	var at: Vector2 = craft.pos
	var heading: float = craft.flight.heading
	points.append(at)
	for part in [[way["first"], way["turn_1"] + TAU * way["circles"]], [0.0, way["line"]], [way["second"], way["turn_2"]]]:
		var side: float = part[0]
		var length: float = part[1] * (r if side != 0.0 else 1.0)
		var count: int = ceili(length / STEP)
		for i in count:
			var bend: float = side * length / count / r
			# Aim along the middle of the bend so the arc closes exactly.
			at += Vector2.from_angle(heading + bend * 0.5) * (length / count)
			heading += bend
			points.append(at)
	touchdown = points.size() - 1
	var stop: Vector2 = island.pos + Vector2.from_angle(heading_down) * (island.strip_length * 0.5 - 70.0)
	var roll: int = ceili(at.distance_to(stop) / STEP)
	for i in range(1, roll + 1):
		points.append(points[touchdown].lerp(stop, float(i) / roll))
	for i in points.size():
		var t: float = clampf(float(i) / maxf(touchdown, 1.0), 0.0, 1.0)
		var over_grass: float = clampf(float(i - touchdown) / 8.0, 0.0, 1.0)
		heights.append(lerpf(craft.altitude, island.altitude + 24.0, smoothstep(0.0, 1.0, t)) - 18.0 * over_grass if i > 0 else craft.altitude)


static func _straight_down(for_island: Island, craft: Craft) -> LandingPath:
	var path := LandingPath.new()
	path.island = for_island
	path.heading_down = craft.flight.heading
	path._speed = 130.0
	var reach: float = Vector2(craft.pos.distance_to(for_island.pos), craft.altitude - for_island.altitude).length()
	var count: int = maxi(ceili(reach / STEP), 12)
	for i in count + 1:
		var t: float = float(i) / count
		path.points.append(craft.pos.lerp(for_island.pos, smoothstep(0.0, 1.0, t)))
		path.heights.append(lerpf(craft.altitude, for_island.altitude + 6.0, t))
	path.touchdown = count - 6
	return path


func _is_clear(nearby: Array[Node]) -> bool:
	for i in range(2, points.size(), 2):
		for other in nearby:
			if other.is_solid_at(points[i], heights[i] - 4.0):
				return false
	return true


# Move the craft along. Returns true once it has rolled to a stop.
func fly(craft: Craft, delta: float) -> bool:
	var rolling: float = clampf((_along - touchdown) / maxf(points.size() - 1 - touchdown, 1.0), 0.0, 1.0)
	var pace: float = _speed * maxf(sqrt(1.0 - rolling), 0.08)  # steady braking
	_along += pace * delta / STEP
	var last: int = points.size() - 1
	var i: int = mini(int(_along), last - 1)
	var t: float = minf(_along - i, 1.0)
	var before: Vector2 = craft.pos
	craft.pos = points[i].lerp(points[i + 1], t)
	var height: float = lerpf(heights[i], heights[i + 1], t)
	craft.vertical_speed = (height - craft.altitude) / maxf(delta, 0.001)
	craft.altitude = height
	craft.velocity = (craft.pos - before) / maxf(delta, 0.001)
	var flight: FlightModel = craft.flight
	flight.speed = pace
	flight.velocity = craft.velocity
	if craft.stats.kind != "balloon":
		var course: float = (points[i + 1] - points[i]).angle() if points[i + 1] != points[i] else heading_down
		var swing: float = angle_difference(flight.heading, course)
		flight.heading = lerp_angle(flight.heading, course, 1.0 - exp(-9.0 * delta))
		flight.track = flight.heading
		flight.bank = lerpf(flight.bank, clampf(swing * 6.0, -0.9, 0.9), 1.0 - exp(-4.0 * delta))
		flight.pitch = lerpf(flight.pitch, atan2(craft.vertical_speed, maxf(pace, 40.0)), 1.0 - exp(-5.0 * delta))
	return _along >= last
