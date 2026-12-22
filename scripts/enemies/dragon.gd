class_name Dragon
extends Node
# A boss made out of the altitude system itself. Its body follows its head
# through three dimensions, so you can read its climbs and dives along its spine.
#   Phase 1  bites, and only at your own height: change height to dodge.
#            It rears (eyes flare, "It lunges!"), charges, overshoots, and is
#            then winded. That winded moment is when you get to be the cat.
#   Phase 2  breathes fire ahead of it, over about a band and a half.
#   Phase 3  climbs above you and stoops.

@export var segment_count: int = 26
@export var segment_gap: float = 14.0
@export var fire_range: float = 330.0
@export var fire_height: float = 75.0
@export var fire_damage_per_second: float = 13.0
@export var fire_seconds: float = 1.7
@export var fire_rest: float = 3.6
@export var stoop_height: float = 430.0
@export var alert_range: float = 2800.0
@export_group("Lunge")
@export var lunge_from: float = 420.0  ## Starts a lunge when you are this close and roughly ahead of it.
@export var lunge_warning_seconds: float = 0.7
@export var lunge_seconds: float = 1.1
@export var lunge_speed: float = 560.0
@export var lunge_turn: float = 0.35  ## Share of its turning it keeps while lunging. Lower = easier to sidestep.
@export var winded_seconds: float = 3.2  ## Slow and clumsy afterwards. Your chance.
@export var lunge_rest: float = 4.0  ## Shortest wait between recovering and the next lunge.

var craft: Craft
var home: Vector2
var home_altitude: float
var _path: Array[Vector3] = []  # where the head has been: x, y, altitude
var _segments: Array[Segment] = []
var _fire_clock: float = 3.0
var _stooping: bool = false
var _announced: bool = false
var _last_phase: int = 1
var _wander: float = 0.0
var _breath_clock: float = 0.0
var _lunge_state: int = READY
var _lunge_clock: float = 0.0

enum { READY, REARING, LUNGING, WINDED, RESTING }


class Segment extends WorldEntity:
	var size: float = 10.0
	var turn: float = 0.0
	var tone: Color
	var wings: bool = false
	var beat: float = 0.0
	var is_tail: bool = false
	var hurt: float = 0.0

	func _init() -> void:
		add_to_group("replayed")

	func sync_view() -> void:
		super()
		rotation = turn
		modulate = Color(1, 1, 1, clampf(1.0 - (altitude - View.cam_alt - 260.0) / 180.0, 0.0, 1.0)).lerp(Color(3, 3, 3), hurt)
		queue_redraw()

	func _draw() -> void:
		if wings:
			var reach: float = 62.0 + 20.0 * cos(beat)
			for side in [-1.0, 1.0]:
				var membrane := PackedVector2Array([Vector2(12, side * 4), Vector2(26, side * reach * 0.55), Vector2(6, side * reach), Vector2(-14, side * reach * 0.74), Vector2(-16, side * reach * 0.45), Vector2(-28, side * 6)])
				draw_colored_polygon(membrane, Color("7d2f33").lightened(0.12 * sin(beat) + 0.1))
				for tip in [2, 3, 4]:
					draw_line(Vector2(6, side * 5), membrane[tip], Color("3a1a20"), 1.4)
		draw_circle(Vector2.ZERO, size + 1.2, Color("22181c"))
		draw_circle(Vector2.ZERO, size, tone)
		draw_circle(Vector2(-size * 0.2, -size * 0.25), size * 0.6, tone.lightened(0.18))
		draw_colored_polygon(PackedVector2Array([Vector2(size * 0.7, 0), Vector2(-size * 0.7, size * 0.3), Vector2(-size * 0.7, -size * 0.3)]), Color("e0b04a"))
		if is_tail:
			draw_colored_polygon(PackedVector2Array([Vector2(2, 0), Vector2(-9, 8), Vector2(-19, 0), Vector2(-9, -8)]), Color("e0b04a"))


static func spawn(sky: SkyWorld, at: Vector2, height: float) -> Craft:
	var body: Craft = Craft.create("dragon", "beast", at, height, 2.4)
	body.notoriety = 5
	body.airframe.setup("dragon_head", Color("3f7a5a"), Color("e0b04a"))
	var dragon := Dragon.new()
	dragon.name = "Boss"
	dragon.craft = body
	dragon.home = at
	dragon.home_altitude = height
	body.add_child(dragon)
	body.lost.connect(dragon._on_lost)
	sky.add_child(body)
	return body


func _ready() -> void:
	process_priority = -10
	for i in segment_count:
		var part := Segment.new()
		var t: float = float(i) / segment_count
		part.size = lerpf(12.5, 3.2, t) * (0.8 + 0.5 * sin(PI * minf(t * 2.2, 1.0)))
		part.tone = Color("3f7a5a").lerp(Color("2b4f52"), t)
		part.wings = i == 5
		part.is_tail = i == segment_count - 1
		_segments.append(part)
		Game.sky.add_child.call_deferred(part)


func phase() -> int:
	var left: float = craft.damage.total_left()
	return 1 if left > 0.68 else (2 if left > 0.36 else 3)


func _process(delta: float) -> void:
	_trail_body()
	var player: Craft = Game.player
	if not is_instance_valid(player) or craft.distance_3d(player) > alert_range:
		_wander += delta * 0.25
		_steer(home + Vector2.from_angle(_wander) * 700.0, home_altitude + sin(_wander * 3.0) * 160.0)
		craft.flight.gear = 0
		return
	if not _announced:
		_announced = true
		Game.say("A dragon. It bites only at your own height.", Game.BAD)
	var now: int = phase()
	if now != _last_phase:
		_last_phase = now
		Game.say("It breathes fire!" if now == 2 else "It climbs to stoop on you!", Game.BAD)
	craft.flight.gear = mini(now + 1, 3)
	var distance: float = craft.pos.distance_to(player.pos)
	var above: float = craft.altitude - player.altitude
	if now == 3 and not _stooping:
		# Take the high ground first, wheeling overhead.
		_wander += delta * 0.9
		_steer(player.pos + player.velocity + Vector2.from_angle(_wander) * 360.0, player.altitude + stoop_height + 60.0)
		_stooping = above > stoop_height * 0.8
	else:
		var lead: Vector2 = player.pos + player.velocity * clampf(distance / 400.0, 0.0, 1.2)
		_steer(lead, player.altitude + player.vertical_speed * 0.4, distance)
		if _stooping and above < -20.0:
			_stooping = false
	_lunge(player, delta, distance)
	if now >= 2 and _lunge_state != WINDED:
		_breathe(player, delta)


# Same-speed tail chases go on for ever, so the dragon has to spend something.
func _lunge(player: Craft, delta: float, distance: float) -> void:
	_lunge_clock -= delta
	var forward: Vector2 = Vector2.from_angle(craft.flight.heading)
	match _lunge_state:
		READY:
			if distance < lunge_from and absf(forward.angle_to(player.pos - craft.pos)) < 0.5:
				_next_lunge_step(REARING, lunge_warning_seconds)
				Game.say("It rears back! Change height!", Game.BAD)
		REARING:
			craft.airframe.flash = 0.5 + 0.5 * sin(_lunge_clock * 30.0)
			if _lunge_clock <= 0.0:
				_next_lunge_step(LUNGING, lunge_seconds)
		LUNGING:
			craft.flight.speed = move_toward(craft.flight.speed, lunge_speed, 900.0 * delta)
			craft.turn_input *= lunge_turn
			craft.climb_input *= lunge_turn
			if _lunge_clock <= 0.0:
				_next_lunge_step(WINDED, winded_seconds)
				Game.say("It is winded. Get behind it!", Game.GOOD)
		WINDED:
			craft.flight.gear = 0
			craft.flight.speed = move_toward(craft.flight.speed, craft.stats.gears[0], 260.0 * delta)
			craft.turn_input *= 0.4
			craft.climb_input = 0.0
			if _lunge_clock <= 0.0:
				_next_lunge_step(RESTING, lunge_rest)
		RESTING:
			if _lunge_clock <= 0.0:
				_lunge_state = READY


func _next_lunge_step(step: int, seconds: float) -> void:
	_lunge_state = step
	_lunge_clock = seconds


func _steer(spot: Vector2, height: float, distance: float = 420.0) -> void:
	var error: float = angle_difference(craft.flight.heading, (spot - craft.pos).angle())
	craft.turn_input = clampf(error * 2.6, -1.0, 1.0)
	var slope: float = sin(atan2(height - craft.altitude, maxf(distance, 110.0)))
	craft.climb_input = clampf(slope / sin(deg_to_rad(45.0)), -1.0, 1.0)


func _breathe(player: Craft, delta: float) -> void:
	_fire_clock -= delta
	if _fire_clock < -fire_seconds:
		_fire_clock = fire_rest
	var forward: Vector2 = Vector2.from_angle(craft.flight.heading)
	var gap: Vector2 = player.pos - craft.pos
	if _fire_clock > 0.0 or (_fire_clock > -0.05 and (gap.length() > fire_range * 1.3 or absf(forward.angle_to(gap)) > 0.7)):
		_fire_clock = maxf(_fire_clock, 0.0)
		return
	var slope: float = tan(craft.flight.pitch)
	_breath_clock -= delta
	if _breath_clock <= 0.0:
		_breath_clock = 0.03
		var aim: Vector2 = forward.rotated(randf_range(-0.22, 0.22)) * 430.0
		Puff.spawn(craft.pos + forward * 22.0, craft.altitude, 0.75, 6.0, 48.0, Color(1.0, 0.86, 0.4, 0.95), Color(0.85, 0.15, 0.03, 0.0), aim + craft.velocity * 0.4, slope * 430.0 + randf_range(-60, 60))
	if gap.length() < fire_range and absf(forward.angle_to(gap)) < 0.3 and absf(player.altitude - (craft.altitude + slope * gap.length())) < fire_height and player.protected_time <= 0.0:
		player.take_hit(fire_damage_per_second * delta, player.pos + Vector2(randf_range(-10, 10), randf_range(-10, 10)), craft.altitude, craft)


# Lay the body along the path the head has flown, one segment every few feet.
func _trail_body() -> void:
	var head := Vector3(craft.pos.x, craft.pos.y, craft.altitude)
	if _path.is_empty():
		var back: Vector2 = -Vector2.from_angle(craft.flight.heading)
		for i in segment_count + 2:
			_path.append(head + Vector3(back.x, back.y, 0) * segment_gap * i)
	while _path[0].distance_to(head) > segment_gap:
		_path.push_front(_path[0].move_toward(head, segment_gap))
	_path.resize(segment_count + 2)
	var spill: float = _path[0].distance_to(head) / segment_gap
	craft.body_points.clear()
	for i in segment_count:
		var part: Segment = _segments[i]
		var at: Vector3 = _path[i + 1].lerp(_path[i], spill)
		var next: Vector3 = _path[i] if i > 0 else head
		part.pos = Vector2(at.x, at.y)
		part.altitude = at.z
		part.turn = Vector2(next.x - at.x, next.y - at.y).angle()
		part.beat = Time.get_ticks_msec() * 0.007
		part.hurt = craft.airframe.flash * 0.6
		if i % 3 == 0:
			craft.body_points.append(at)


func _on_lost(_craft: Craft) -> void:
	var prize: int = Game.price(0.8)
	Game.kills += 1
	Game.earn(prize)
	Game.say("The dragon falls!   +$%d" % prize, Game.GOOD)
	for part in _segments:
		if is_instance_valid(part):
			Puff.explosion(part.pos, part.altitude, part.size * 2.0)
			part.queue_free()
