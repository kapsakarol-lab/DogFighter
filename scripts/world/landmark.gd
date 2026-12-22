class_name Landmark
extends RefCounted
# Turns a LandmarkPlan into the real thing on an island: solid walls to steer
# round, slices to see, and whatever moves (sails, smoke, falling water).

const SLICE_FT: float = 11.0  # height of one slice. Thinner looks smoother and draws slower.
const PLANT_AT_ONCE: int = 90

var plan: LandmarkPlan
var at: Vector2  # from the middle of the island
var river: PackedVector2Array = []  # down the middle of the stream, ending at the island's rim
var _island: Island
var _clock: float = 0.0
var _wood: PackedVector3Array = []


func _init(island: Island, piece: MapLandmark) -> void:
	_island = island
	at = piece.position - island.pos
	plan = LandmarkPlan.make(piece.kind, piece.size, piece.rotation, piece.shape_number)
	for block in plan.blocks:
		if block["solid"]:
			var middle := Vector2.ZERO
			for corner in block["shape"]:
				middle += corner / block["shape"].size()
			var reach: float = 0.0
			for corner in block["shape"]:
				reach = maxf(reach, middle.distance_squared_to(corner))
			island.structures.append({"shape": Transform2D(0.0, at) * block["shape"], "middle": at + middle, "reach": reach, "top": island.altitude + block["top"], "bottom": island.altitude + block["base"]})
	if piece.kind == "lake" and piece.river:
		_run_river(piece.rotation, piece.shape_number)


func _run_river(direction: float, number: int) -> void:
	var rim: PackedVector2Array = _island.solids[0]["shape"]
	var spot: Vector2 = at + Vector2.from_angle(direction) * plan.size * 0.7
	for i in 400:
		river.append(spot)
		if not Geometry2D.is_point_in_polygon(spot, rim):
			return
		spot += Vector2.from_angle(direction + sin(i * 0.21 + number) * 0.6) * 16.0


func is_near(spot: Vector2, margin: float) -> bool:
	if spot.distance_to(at) < plan.keep_clear + margin:
		return true
	for i in range(0, river.size(), 3):
		if river[i].distance_to(spot) < 34.0 + margin:
			return true
	return false


# --- Looks -------------------------------------------------------------------

func paint_river(l: IslandLayer) -> void:
	if not river.is_empty():
		l.draw_polyline(river, Color("d9cb94"), 50.0)
		l.draw_polyline(river, LandmarkPlan.WATER, 36.0)
		l.draw_polyline(river, Color(1, 1, 1, 0.12), 12.0)


func add_layers() -> void:
	_island.add_layer(_island.altitude + 0.4, plan.paint_ground, at, plan.size * 1.6)
	if not plan.trees.is_empty():
		_wood.clear()
		_island.build_soon(_plant.bind(0))
	var height: float = plan.tallest()
	if height > 0.0:
		_add_shadow()
		_add_slices(height)
	if plan.glow > 0.0:
		_add_crater(height)
	if not river.is_empty():
		_add_waterfall()
	if plan.kind == "windmill":
		_add_sails(plan.size / 60.0)
	elif plan.kind == "lighthouse":
		_add_beam(plan.size / 70.0)


# A thousand trees looking for a free spot at once is a stutter you can feel, so
# they are planted a few dozen per frame.
func _plant(from: int) -> void:
	for i in range(from, mini(from + PLANT_AT_ONCE, plan.trees.size())):
		var tree: Vector3 = plan.trees[i]
		if _island.is_open_ground(at + Vector2(tree.x, tree.y), tree.z):
			_wood.append(tree)
	if from + PLANT_AT_ONCE < plan.trees.size():
		_island.build_soon(_plant.bind(from + PLANT_AT_ONCE))
	else:
		_island.add_tree_layers(_wood, at, plan.size * 1.4)


func _add_shadow() -> void:
	var patches: Array[PackedVector2Array] = []
	for block in plan.blocks:
		if block["base"] > 0.0 and plan.kind in ["mountain", "volcano"]:
			continue
		var reach: Vector2 = Vector2(0.34, 0.42) * minf(block["top"], 150.0)
		var both: PackedVector2Array = block["shape"].duplicate()
		both.append_array(Transform2D(0.0, reach) * block["shape"])
		patches.append(Geometry2D.convex_hull(both))
	_island.add_layer(_island.altitude + 1.0, func(l: IslandLayer) -> void:
		for patch in patches:
			l.draw_colored_polygon(patch, Color(0.05, 0.06, 0.1, 0.17)), at, plan.size * 1.8)


# One layer for every few feet of height, each holding every block cut there.
func _add_slices(height: float) -> void:
	var hill: bool = plan.kind in ["mountain", "volcano"]  # earth has no dark walls
	var step: float = maxf(SLICE_FT, height / 26.0)
	var count: int = ceili(height / step)
	for i in count:
		var low: float = i * step
		var high: float = low + step
		var here: Array[Dictionary] = plan.blocks.filter(func(b: Dictionary) -> bool: return b["base"] < high - 0.5 and b["top"] > low + 0.5)
		if here.is_empty():
			continue
		_island.add_layer(_island.altitude + high, func(l: IslandLayer) -> void:
			for block in here:
				var is_top: bool = block["top"] <= high + 0.5
				var share: float = clampf((low - block["base"]) / maxf(block["top"] - block["base"], 1.0), 0.0, 1.0)
				l.draw_colored_polygon(block["shape"], block["cap"] if is_top else block["tone"].darkened(0.02 if hill else 0.34 - 0.24 * share))
				if is_top:
					var edge: PackedVector2Array = block["shape"].duplicate()
					edge.append(edge[0])
					l.draw_polyline(edge, block["cap"].lightened(0.2), 1.6), at, plan.size * 1.5)


func _add_crater(height: float) -> void:
	_island.add_layer(_island.altitude + height + 2.0, func(l: IslandLayer) -> void:
		var middle: Vector2 = Vector2.ZERO
		for spot in plan.blocks[-1]["shape"]:
			middle += spot / plan.blocks[-1]["shape"].size()
		l.draw_circle(middle, plan.glow, Color("1d1518"))
		l.draw_circle(middle, plan.glow * 0.86, Color("a62c14"))
		l.draw_circle(middle, plan.glow * 0.7, Color("ee5f1d"))
		l.draw_circle(middle, plan.glow * 0.42, Color("ffc14a")), at, plan.size)


# White water hanging below the rim, breaking up as it goes.
func _add_waterfall() -> void:
	var lip: Vector2 = river[-1]
	var along: Vector2 = (river[-1] - river[-4]).normalized() if river.size() > 4 else lip.normalized()
	for i in 12:
		var t: float = i / 11.0
		var spread: float = lerpf(17.0, 40.0, t)
		_island.add_layer(_island.altitude - 6.0 - i * 26.0, func(l: IslandLayer) -> void:
			l.draw_set_transform(along * (4.0 + 22.0 * sqrt(t)), along.angle())
			l.draw_rect(Rect2(-7.0 - 8.0 * t, -spread, 14.0 + 16.0 * t, spread * 2.0), Color(0.86, 0.95, 1.0, lerpf(0.95, 0.12, t)))
			for s in 4:
				l.draw_rect(Rect2(-9.0, spread * (s * 0.5 - 0.85), 18.0, 4.0), Color(1, 1, 1, lerpf(0.9, 0.1, t))), lip, 90.0)


func _add_sails(k: float) -> void:
	var sails: IslandLayer = _island.add_layer(_island.altitude + 66.0 * k, func(l: IslandLayer) -> void:
		for i in 4:
			l.draw_set_transform(Vector2.ZERO, PI * 0.5 * i)
			l.draw_line(Vector2.ZERO, Vector2(50, 0) * k, Color("5d432f"), 3.0 * k)
			l.draw_rect(Rect2(Vector2(10, 0) * k, Vector2(39, 11) * k), Color("f4ecd8")), at, 60.0 * k)
	sails.spin = 0.8


func _add_beam(k: float) -> void:
	var beam: IslandLayer = _island.add_layer(_island.altitude + 146.0 * k, func(l: IslandLayer) -> void:
		for side in [1.0, -1.0]:
			l.draw_primitive(PackedVector2Array([Vector2.ZERO, Vector2(460 * side, -70), Vector2(460 * side, 70)]), PackedColorArray([Color(1, 0.96, 0.7, 0.6), Color(1, 0.96, 0.7, 0.0), Color(1, 0.96, 0.7, 0.0)]), PackedVector2Array())
		l.draw_circle(Vector2.ZERO, 6.0 * k, Color("fffbe0")), at, 470.0)
	beam.spin = 0.7


# Smoke over a volcano, mist under a waterfall. Called while the island is in view.
func breathe(delta: float) -> void:
	_clock -= delta
	if _clock > 0.0:
		return
	if plan.glow > 0.0:
		_clock = 0.22
		var out: Vector2 = Vector2.from_angle(randf() * TAU) * plan.glow * 0.5 * randf()
		Puff.spawn(_island.pos + at + out, _island.altitude + plan.tallest() + 10.0, 5.0, plan.glow * 0.3, plan.glow * 1.1, Color(0.25, 0.22, 0.23, 0.5), Color(0.5, 0.48, 0.48, 0.0), Vector2(26, -14), 62.0)
	elif not river.is_empty():
		_clock = 0.3
		Puff.spawn(_island.pos + river[-1] * 1.02, _island.altitude - randf_range(180, 320), 2.2, 22.0, 70.0, Color(0.95, 0.98, 1.0, 0.35), Color(1, 1, 1, 0.0), Vector2(randf_range(-12, 12), randf_range(-12, 12)), -30.0)
	else:
		_clock = 1000.0
