class_name Island
extends Node2D
# Floating rock, built as a stack of slices. Solid between its underside and
# whichever slice is highest at a given spot, so you can fly over the meadow
# and still hit the mountain.

@export var thickness: float = 130.0  ## How deep the solid rock goes below the meadow.
@export var terrace_step: float = 26.0  ## Height between hill slices. Smaller = smoother, slower to draw.
@export var strip_length: float = 460.0
@export var strip_width: float = 54.0
@export var vent_height: float = 2300.0
@export var vent_radius: float = 80.0  ## Keep this narrow: hard to sit in is the point.
@export var vent_lift: float = 95.0

var title: String = ""
var kind: String = "rock"
var pos: Vector2 = Vector2.ZERO
var altitude: float = 5000.0
var radius: float = 300.0
var peak: float = 0.0
var strip_heading: float = 0.0
var has_vent: bool = false
var shape_number: int = 1
var is_minor: bool = false  # small unnamed rocks: scenery and obstacles only
var solids: Array[Dictionary] = []  # {shape, top, bottom}
var structures: Array[Dictionary] = []  # the same, for what stands on it: walls, towers, extra hills
var landmarks: Array[Landmark] = []
var spotted: bool = false  # the player has been told its name
var _layers: Array[IslandLayer] = []
var _rng := RandomNumberGenerator.new()
var _vent_clock: float = 0.0
var _to_build: Array[Callable] = []  # drawing still to be prepared, a little each frame
var _is_built: bool = false


func setup_from(piece: MapIsland) -> void:
	title = piece.title
	kind = piece.kind
	pos = piece.position
	altitude = piece.altitude
	radius = piece.radius
	peak = piece.peak
	strip_heading = wrapf(piece.rotation, -PI, PI) if kind == "waystation" else 0.0
	has_vent = piece.hot_vent
	shape_number = piece.shape_number
	thickness = clampf(radius * 0.2, thickness, 420.0)  # a big island with a thin edge looks like a rug
	for slice in IslandShape.build(shape_number, radius, peak, kind == "waystation", strip_heading, thickness, terrace_step):
		solids.append({"shape": slice["shape"], "top": altitude + slice["top"], "bottom": altitude + slice["bottom"]})


func add_landmark(piece: MapLandmark) -> void:
	landmarks.append(Landmark.new(self, piece))
	for part in structures:
		peak = maxf(peak, part["top"] - altitude)


# How well a landmark placed here would fit: height difference, or INF if it would miss.
func fit(piece: MapLandmark) -> float:
	return absf(piece.altitude - altitude) if Geometry2D.is_point_in_polygon(piece.position - pos, solids[0]["shape"]) else INF


func _enter_tree() -> void:
	View.camera_moved.connect(sync_view)


func _exit_tree() -> void:
	View.camera_moved.disconnect(sync_view)


func rock_top_at(at: Vector2, height: float) -> float:
	var local: Vector2 = at - pos
	if height > altitude + peak or height < altitude - thickness or local.length_squared() > radius * radius * 1.7:
		return -1.0
	for solid in solids:
		if height <= solid["top"] and height >= solid["bottom"] and Geometry2D.is_point_in_polygon(local, solid["shape"]):
			return solid["top"]
	for solid in structures:  # the distance check is only there because it is so much quicker
		if height <= solid["top"] and height >= solid["bottom"] and local.distance_squared_to(solid["middle"]) <= solid["reach"] and Geometry2D.is_point_in_polygon(local, solid["shape"]):
			return solid["top"]
	return -1.0


func is_solid_at(at: Vector2, height: float) -> bool:
	return rock_top_at(at, height) >= 0.0


# Height of the ground directly below this spot, or -1 if there is none.
func surface_at(at: Vector2) -> float:
	var local: Vector2 = at - pos
	if local.length_squared() > radius * radius * 1.7:
		return -1.0
	var highest: float = -1.0
	for i in range(solids.size() - 1, -1, -1):
		if Geometry2D.is_point_in_polygon(local, solids[i]["shape"]):
			highest = solids[i]["top"]
			break
	for part in structures:
		if part["top"] > highest and local.distance_squared_to(part["middle"]) <= part["reach"] and Geometry2D.is_point_in_polygon(local, part["shape"]):
			highest = part["top"]
	return highest


# --- Landing -----------------------------------------------------------------

func strip_start() -> Vector2:
	return pos - Vector2.from_angle(strip_heading) * strip_length * 0.5


func strip_end() -> Vector2:
	return pos + Vector2.from_angle(strip_heading) * strip_length * 0.5


# Whether you are somewhere you could land from. Not a test of nerves: the craft
# flies itself down. LandingPath then checks there is a way that hits nothing.
func can_land(craft: Craft) -> bool:
	if kind != "waystation":
		return false
	var above: float = craft.altitude - altitude
	if above < 0.0:
		return false
	if craft.stats.kind == "balloon":
		return above < Rules.landing_overhead_height and craft.pos.distance_to(pos) < radius * 1.4
	if above > 30.0 and above < Rules.landing_overhead_height and craft.pos.distance_to(pos) < Rules.landing_overhead_radius:
		return true
	return _in_cone(craft, above, strip_heading) or _in_cone(craft, above, strip_heading + PI)


func _in_cone(craft: Craft, above: float, down: float) -> bool:
	var local: Vector2 = (craft.pos - pos).rotated(-down)
	var out: float = -local.x - strip_length * 0.5  # feet still to go to the strip
	if out > Rules.landing_cone_length or out < -strip_length * 0.4:
		return false
	var far: float = maxf(out, 0.0)
	return absf(local.y) < Rules.landing_width + far * Rules.landing_width_growth \
		and above < Rules.landing_height + far * Rules.landing_height_growth \
		and absf(angle_difference(craft.flight.heading, down)) < deg_to_rad(lerpf(Rules.landing_turn_near_deg, Rules.landing_turn_far_deg, far / Rules.landing_cone_length))


# --- Hot vents ---------------------------------------------------------------

func _process(delta: float) -> void:
	if not _to_build.is_empty():
		_to_build.pop_front().call()
	if visible and altitude < View.cam_alt + 300.0:
		for landmark in landmarks:
			landmark.breathe(delta)
	if not has_vent:
		return
	for body in Game.crafts:
		var above: float = body.altitude - altitude
		if above > 0.0 and above < vent_height and body.pos.distance_to(pos) < vent_radius:
			body.extra_lift = vent_lift * (1.0 - 0.6 * above / vent_height)
	_vent_clock += delta
	if _vent_clock > 0.09 and absf(altitude - View.cam_alt) < vent_height:
		_vent_clock = 0.0
		var up: float = _rng.randf() * minf(vent_height, maxf(View.cam_alt - altitude + 250.0, 300.0))
		var out: Vector2 = Vector2.from_angle(_rng.randf() * TAU) * _rng.randf() * vent_radius * 0.8
		Puff.spawn(pos + out, altitude + up, 1.6, 10.0, 34.0, Color(1, 0.97, 0.9, 0.4), Color(1, 1, 1, 0), out * 0.15, vent_lift * 1.6)


# --- Looks -------------------------------------------------------------------

func sync_view() -> void:
	var near: bool = altitude > View.cam_alt - View.draw_depth and altitude - thickness < View.cam_alt + View.fade_above_end \
		and pos.distance_to(View.cam_pos) < View.visible_radius(altitude) + radius + 100.0
	visible = near
	if not near:
		# Start on it before it comes into view, so it never pops up half finished.
		if not _is_built and is_big() and pos.distance_to(View.cam_pos) < View.visible_radius(altitude) + radius + 1800.0 and absf(altitude - View.cam_alt) < View.draw_depth:
			_build_layers()
		if not _layers.is_empty() and pos.distance_to(View.cam_pos) > 9000.0:
			for layer in _layers:
				layer.queue_free()
			_layers.clear()
			_to_build.clear()
			_is_built = false
		return
	if not _is_built:
		_build_layers()
	var far_fade: float = smoothstep(View.draw_depth, View.draw_depth * 0.8, View.cam_alt - altitude)
	# Seen from underneath, a dozen see-through slices would add up to a solid
	# wall, so once the meadow is overhead the cliff slices drop out.
	var overhead: float = smoothstep(View.fade_above_start, View.fade_above_start + 60.0, altitude - View.cam_alt)
	for layer in _layers:
		var size: float = View.scale_at(layer.altitude) * View.pixels_per_foot()
		layer.position = View.project(pos + layer.offset, layer.altitude)
		if layer.reach > 0.0 and not View.is_on_screen(layer.position, layer.reach * size):
			layer.visible = false
			continue
		if layer.spin != 0.0:
			layer.rotation = Time.get_ticks_msec() * 0.001 * layer.spin
		layer.scale = Vector2(size, size)
		layer.z_index = View.depth_index(layer.altitude)
		layer.modulate.a = View.overhead_alpha(layer.altitude) * far_fade
		if layer.altitude != altitude:
			layer.modulate.a *= 1.0 - overhead * (1.0 if layer.altitude < altitude else 0.65)
		layer.visible = layer.modulate.a > 0.01


func add_layer(height: float, paint: Callable, offset: Vector2 = Vector2.ZERO, reach: float = 0.0) -> IslandLayer:
	var layer := IslandLayer.new()
	layer.offset = offset
	layer.reach = reach
	layer.altitude = height
	layer.paint = paint
	add_child(layer)
	_layers.append(layer)
	return layer


func _palette() -> Dictionary:
	if altitude > 40000.0:
		return {"ground": Color("7f8aa8"), "high": Color("dfe8ff"), "rock": Color("3d4360"), "plant": Color("9fb0d8")}
	if altitude > 25000.0:
		return {"ground": Color("b9b6b0"), "high": Color("f4f6fa"), "rock": Color("66636b"), "plant": Color("8d8f86")}
	if altitude > 16000.0:
		return {"ground": Color("a8a67c"), "high": Color("f3f4f2"), "rock": Color("79695a"), "plant": Color("5e7052")}
	return {"ground": Color("86a85c"), "high": Color("c3b58a"), "rock": Color("85674a"), "plant": Color("47743f")}


func is_big() -> bool:
	return radius > 600.0


func _build_layers() -> void:
	_is_built = true
	_rng.seed = hash(shape_number)
	var tones: Dictionary = _palette()
	var rim: PackedVector2Array = solids[0]["shape"]
	# The cliff: ever darker, slightly tighter copies going down.
	for i in range(6, 0, -1):
		var depth: float = thickness * i / 6.0
		var ledge: PackedVector2Array = Transform2D(0.0, Vector2.ONE * (1.0 - 0.018 * i * i / 2.0), 0.0, Vector2.ZERO) * rim
		var tone: Color = tones["rock"].darkened(0.1 + 0.085 * i)
		add_layer(altitude - depth, func(l: IslandLayer) -> void: l.draw_colored_polygon(ledge, tone))
	add_layer(altitude, _paint_ground.bind(rim, tones))
	for i in range(1, solids.size()):
		var shape: PackedVector2Array = solids[i]["shape"]
		var t: float = float(i) / solids.size()
		var tone: Color = tones["ground"].darkened(0.08).lerp(tones["rock"], minf(t * 1.6, 1.0)) if t < 0.62 else tones["rock"].lerp(tones["high"], (t - 0.5) * 2.0)
		add_layer(solids[i]["top"], _paint_terrace.bind(shape, tone))
	if kind == "waystation":
		_add_buildings()
	elif kind == "ruin":
		_add_ruins(tones)
	for landmark in landmarks:
		_to_build.append(landmark.add_layers)
	_to_build.append(_add_trees)
	if not is_big():
		while not _to_build.is_empty():
			_to_build.pop_front().call()


func _paint_ground(l: IslandLayer, rim: PackedVector2Array, tones: Dictionary) -> void:
	l.draw_colored_polygon(rim, tones["ground"])
	var inner: PackedVector2Array = Transform2D(0.0, Vector2.ONE * 0.9, 0.0, Vector2(-4, -5)) * rim
	l.draw_colored_polygon(inner, tones["ground"].lightened(0.09))
	if radius > 600.0:
		_paint_countryside(l, inner, tones)
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(shape_number + 77)
	for i in int(radius / 14.0):
		var at: Vector2 = Vector2.from_angle(dice.randf() * TAU) * radius * 0.75 * sqrt(dice.randf())
		l.draw_circle(at, dice.randf_range(8, 30), Color(tones["plant"], 0.13))
	if altitude < 16000.0 and radius > 200.0 and landmarks.is_empty():  # ploughed fields where people live
		for i in 5:
			var at: Vector2 = Vector2.from_angle(dice.randf() * TAU) * radius * 0.55
			var turn: float = dice.randf() * PI
			l.draw_set_transform(at, turn)
			var tone: Color = [Color("c9b45f"), Color("9dbb5c"), Color("b98f52")][dice.randi() % 3]
			l.draw_rect(Rect2(-34, -22, 68, 44), Color(tone, 0.75))
			for s in 6:
				l.draw_line(Vector2(-34, -18 + s * 7.5), Vector2(34, -18 + s * 7.5), Color(0, 0, 0, 0.1), 1.4)
		l.draw_set_transform(Vector2.ZERO)
	var closed: PackedVector2Array = rim.duplicate()
	closed.append(rim[0])
	l.draw_polyline(closed, tones["ground"].lightened(0.32), 3.0)
	if has_vent:
		l.draw_circle(Vector2.ZERO, vent_radius * 0.75, Color("5b4636"))
		l.draw_circle(Vector2.ZERO, vent_radius * 0.5, Color("e8874a"))
		l.draw_circle(Vector2.ZERO, vent_radius * 0.28, Color("fff0c2"))
	for landmark in landmarks:
		landmark.paint_river(l)
	if kind == "waystation":
		_paint_strip(l)


# A big island needs something between its sights: hollows, meadows, and roads
# that join up the places where people live.
func _paint_countryside(l: IslandLayer, inside: PackedVector2Array, tones: Dictionary) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(shape_number + 5)
	for i in int(radius / 22.0):
		var at: Vector2 = Vector2.from_angle(dice.randf() * TAU) * radius * 0.95 * sqrt(dice.randf())
		var patch: PackedVector2Array = IslandShape.blob(dice, dice.randf_range(60, 230), at, 0.35, 16)
		var tone: Color = [tones["plant"], Color("c2c069"), Color("6f9c50")][dice.randi() % 3]
		for piece in Geometry2D.intersect_polygons(patch, inside):
			l.draw_colored_polygon(piece, Color(tone, 0.16))
	var towns := PackedVector2Array()
	if kind == "waystation":
		towns.append(Vector2.from_angle(strip_heading - PI * 0.5) * 180.0)
	for landmark in landmarks:
		if landmark.plan.kind in ["village", "castle", "fortress", "windmill", "temple", "lighthouse"]:
			towns.append(landmark.at)
	for i in range(1, towns.size()):
		var nearest: int = 0
		for j in i:
			if towns[j].distance_to(towns[i]) < towns[nearest].distance_to(towns[i]):
				nearest = j
		_paint_road(l, towns[i], towns[nearest], dice)


func _paint_road(l: IslandLayer, from: Vector2, to: Vector2, dice: RandomNumberGenerator) -> void:
	var road := PackedVector2Array()
	var side: Vector2 = (to - from).normalized().orthogonal() * dice.randf_range(-0.16, 0.16) * from.distance_to(to)
	for i in 41:
		var t: float = i / 40.0
		var at: Vector2 = from.lerp(to, t) + side * sin(t * PI) + side * 0.3 * sin(t * TAU * 2.0)
		for landmark in landmarks:  # round the lakes and hills, not through them
			if landmark.plan.kind in ["lake", "mountain", "volcano"]:
				var away: Vector2 = at - landmark.at
				var room: float = landmark.plan.size * 1.28
				if away.length() < room:
					at = landmark.at + away.normalized() * room
		road.append(at)
	l.draw_polyline(road, Color("8f8155"), 17.0)
	l.draw_polyline(road, Color("d6c596"), 12.0)


func _paint_strip(l: IslandLayer) -> void:
	l.draw_set_transform(Vector2.ZERO, strip_heading)
	var half := Vector2(strip_length, strip_width) * 0.5
	l.draw_rect(Rect2(-half - Vector2(7, 7), half * 2.0 + Vector2(14, 14)), Color("6d6350"))
	l.draw_rect(Rect2(-half, half * 2.0), Color("c2b08a"))
	for i in 9:
		l.draw_rect(Rect2(-half.x + 30 + i * 47, -2, 26, 4), Color(1, 1, 1, 0.75))
	for i in 5:
		l.draw_rect(Rect2(-half.x + 6, -21 + i * 9.5, 18, 5), Color.WHITE)
		l.draw_rect(Rect2(half.x - 24, -21 + i * 9.5, 18, 5), Color.WHITE)
	l.draw_set_transform(Vector2.ZERO)


func _paint_terrace(l: IslandLayer, shape: PackedVector2Array, tone: Color) -> void:
	# A soft dark copy underneath, away from the sun, is what lifts the slice off the page.
	l.draw_colored_polygon(Transform2D(0.0, Vector2(7, 9)) * shape, Color(0, 0, 0, 0.2))
	l.draw_colored_polygon(shape, tone)
	var closed: PackedVector2Array = shape.duplicate()
	closed.append(shape[0])
	l.draw_polyline(closed, tone.lightened(0.22), 1.8)


func _free_spot() -> Vector2:
	for attempt in 20:
		var at: Vector2 = Vector2.from_angle(_rng.randf() * TAU) * radius * 0.84 * sqrt(_rng.randf())
		var on_strip: bool = kind == "waystation" and absf(at.rotated(-strip_heading).y) < strip_width * 1.6
		if not on_strip and is_open_ground(at, 6.0) and at.length() > (vent_radius * 1.2 if has_vent else 0.0):
			return at
	return Vector2.INF


# Bare meadow: no hill, water, wall or runway.
func is_open_ground(at: Vector2, margin: float) -> bool:
	if kind == "waystation" and absf(at.rotated(-strip_heading).y) < strip_width * 1.6 and absf(at.rotated(-strip_heading).x) < strip_length:
		return false
	for landmark in landmarks:
		if landmark.is_near(at, margin):
			return false
	return surface_at(pos + at) == altitude


func build_soon(work: Callable) -> void:
	_to_build.push_front(work)


func _add_trees(spots: PackedVector3Array = PackedVector3Array()) -> void:
	if altitude > 40000.0:
		return
	var wanted: int = mini(int(radius / (7.0 if altitude < 16000.0 else 16.0) * maxf(radius / 900.0, 1.0)), 500)
	for i in mini(wanted - spots.size(), 60):
		var at: Vector2 = _free_spot()
		if at == Vector2.INF:
			at = Vector2.ZERO  # nowhere left: a tree of no size
		spots.append(Vector3(at.x, at.y, _rng.randf_range(6, 12) if at != Vector2.ZERO else 0.0))
	if spots.size() < wanted:
		build_soon(_add_trees.bind(spots))
		return
	add_tree_layers(spots, Vector2.ZERO, 0.0)


# Three sizes of disc at three heights make a round tree.
func add_tree_layers(spots: PackedVector3Array, at: Vector2, reach: float) -> void:
	var plant: Color = _palette()["plant"]
	for step in 3:
		var tone: Color = plant.lightened(0.13 * step)
		var share: float = [1.0, 0.8, 0.45][step]
		add_layer(altitude + 5.0 + step * 9.0, func(l: IslandLayer) -> void:
			var disc: Texture2D = Art.disc()
			if step == 0:
				for s in spots:
					l.draw_texture_rect(disc, Rect2(s.x + 5 - s.z, s.y + 6 - s.z, s.z * 2.0, s.z * 2.0), false, Color(0, 0, 0, 0.18))
			for i in spots.size():
				var s: Vector3 = spots[i]
				var r: float = s.z * share
				l.draw_texture_rect(disc, Rect2(s.x - r, s.y - r, r * 2.0, r * 2.0), false, tone.lightened(0.05 * (i % 3))), at, reach)


# Buildings are stacks too: walls, walls, walls, roof.
func _add_block_stack(blocks: Array[Dictionary]) -> void:
	for step in 4:
		add_layer(altitude + 3.0 + step * 9.0, func(l: IslandLayer) -> void:
			for block in blocks:
				l.draw_set_transform(block["at"], block["turn"])
				var half: Vector2 = block["size"] * 0.5
				if step == 0:
					l.draw_rect(Rect2(-half + Vector2(8, 10), half * 2.0), Color(0, 0, 0, 0.22))
				if step < 3:
					l.draw_rect(Rect2(-half, half * 2.0), block["wall"].darkened(0.3 - step * 0.1))
				elif block["roof"].a > 0.0:
					l.draw_rect(Rect2(-half, Vector2(half.x * 2, half.y)), block["roof"].lightened(0.14))
					l.draw_rect(Rect2(Vector2(-half.x, 0), Vector2(half.x * 2, half.y)), block["roof"].darkened(0.1))
			l.draw_set_transform(Vector2.ZERO))


func _add_buildings() -> void:
	var blocks: Array[Dictionary] = []
	var across: Vector2 = Vector2.from_angle(strip_heading - PI * 0.5)
	var along: Vector2 = Vector2.from_angle(strip_heading)
	for i in 3:
		blocks.append({"at": along * (-120.0 + i * 92.0) + across * 92.0, "turn": strip_heading, "size": Vector2(66, 48),
			"wall": Color("d8c7a0"), "roof": [Color("b4533c"), Color("5f7f92"), Color("b4533c")][i]})
	for i in 5:
		blocks.append({"at": along * (-150.0 + i * 62.0) + across * (150.0 + _rng.randf_range(-8, 14)), "turn": strip_heading + _rng.randf_range(-0.2, 0.2),
			"size": Vector2(30, 24), "wall": Color("e6dcc2"), "roof": [Color("9c5a3c"), Color("7a6a55"), Color("c08a4a")][i % 3]})
	_add_block_stack(blocks)


func _add_ruins(tones: Dictionary) -> void:
	var blocks: Array[Dictionary] = []
	var stone: Color = tones["rock"].lightened(0.45)
	for i in 10:
		var angle: float = TAU * i / 10.0
		if _rng.randf() < 0.75:
			blocks.append({"at": Vector2.from_angle(angle) * radius * 0.55 * Vector2(1, 0.8), "turn": angle, "size": Vector2(15, 15), "wall": stone, "roof": stone if _rng.randf() < 0.6 else Color.TRANSPARENT})
	_add_block_stack(blocks)
