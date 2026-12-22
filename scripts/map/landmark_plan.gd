@tool
class_name LandmarkPlan
extends RefCounted
# The design of every sight that can stand on an island: a castle, a lake, a
# volcano. Shared by the game and the map editor, so what you place is what you
# see. A design is two things:
#   blocks  upright solids, each {shape, base, top, tone, cap}. Stacked up in thin
#           slices, they get their height from perspective like everything else.
#   ground  what is painted flat on the grass underneath: water, paving, fields.
# To add a new sight: add its name to KINDS, then a _build_ and maybe a _paint_.

const KINDS: PackedStringArray = ["lake", "forest", "village", "castle", "fortress", "mountain", "volcano", "lighthouse", "windmill", "temple", "stone_circle", "statue"]
# A sensible size for each, as the distance from its middle to its edge in feet.
const USUAL_SIZE: Dictionary = {"lake": 420.0, "forest": 420.0, "village": 230.0, "castle": 230.0, "fortress": 330.0, "mountain": 420.0,
	"volcano": 620.0, "lighthouse": 70.0, "windmill": 60.0, "temple": 210.0, "stone_circle": 110.0, "statue": 90.0}

const STONE := Color("b9b0a0")
const STONE_CAP := Color("d3cbbb")
const SLATE := Color("4d6585")
const TILE := Color("b1553c")
const PLASTER := Color("e6dcc2")
const WATER := Color("4f9cbd")

var kind: String
var size: float
var turn: float
var blocks: Array[Dictionary] = []
var trees: PackedVector3Array = []  # x, y, radius
var shore: PackedVector2Array = []  # lakes only
var keep_clear: float  # nothing else should grow or stand within this
var glow: float = 0.0  # radius of a fiery crater
var _dice := RandomNumberGenerator.new()


static func make(which: String, how_big: float, facing: float, number: int) -> LandmarkPlan:
	var plan := LandmarkPlan.new()
	plan.kind = which
	plan.size = how_big if how_big > 0.0 else USUAL_SIZE[which]
	plan.turn = facing
	plan.keep_clear = plan.size
	plan._dice.seed = hash("%s %d" % [which, number])
	plan.call("_build_" + which)
	return plan


func tallest() -> float:
	return blocks.reduce(func(most: float, b: Dictionary) -> float: return maxf(most, b["top"]), 0.0)


# --- Building blocks -----------------------------------------------------------

func _block(shape: PackedVector2Array, base: float, top: float, tone: Color, cap: Color, solid: bool = true) -> void:
	blocks.append({"shape": Transform2D(turn, Vector2.ZERO) * shape, "base": base, "top": top, "tone": tone, "cap": cap, "solid": solid})


func _box(at: Vector2, half: Vector2, angle: float, base: float, top: float, tone: Color, cap: Color) -> void:
	_block(Transform2D(angle, at) * PackedVector2Array([Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y), Vector2(-half.x, half.y)]), base, top, tone, cap)


func _round(at: Vector2, radius: float, base: float, top: float, tone: Color, cap: Color, sides: int = 14) -> void:
	var shape := PackedVector2Array()
	for i in sides:
		shape.append(at + Vector2.from_angle(TAU * i / sides) * radius)
	_block(shape, base, top, tone, cap)


# A house: walls, then a roof closing in on its ridge.
func _house(at: Vector2, half: Vector2, angle: float, walls: float, roof: Color) -> void:
	_box(at, half, angle, 0.0, walls, PLASTER.darkened(_dice.randf() * 0.12), roof)
	for i in 3:
		var t: float = (i + 1) / 3.0
		_box(at, Vector2(half.x, half.y * (1.0 - t * 0.85)), angle, walls + i * half.y * 0.27, walls + (i + 1) * half.y * 0.27, roof.lightened(t * 0.1), roof.lightened(t * 0.22))


func _pointed_tower(at: Vector2, radius: float, height: float, roof: Color) -> void:
	_round(at, radius, 0.0, height, STONE, STONE_CAP)
	for i in 5:
		var t: float = i / 5.0
		_round(at, radius * 1.15 * (1.0 - t), height + radius * 1.5 * t, height + radius * 1.5 * (t + 0.2), roof.lightened(0.2 * t), roof.lightened(0.07 + 0.2 * t), 12)


# --- The sights ----------------------------------------------------------------

func _build_lake() -> void:
	shore = Transform2D(turn, Vector2.ZERO) * _soft_blob()
	keep_clear = size * 1.2


# Water wears its edges smooth, so no jagged corners here.
func _soft_blob() -> PackedVector2Array:
	var a: float = _dice.randf() * TAU
	var b: float = _dice.randf() * TAU
	var c: float = _dice.randf() * TAU
	var shape := PackedVector2Array()
	for i in 72:
		var angle: float = TAU * i / 72.0
		shape.append(Vector2.from_angle(angle) * size * (0.95 + 0.15 * sin(angle * 2.0 + a) + 0.09 * sin(angle * 3.0 + b) + 0.045 * sin(angle * 5.0 + c)))
	return shape


func _build_forest() -> void:
	keep_clear = 0.0  # trees can share with anything, so everything else pushes them aside
	var wood: PackedVector2Array = IslandShape.blob(_dice, size, Vector2.ZERO, 0.3, 30)
	for i in mini(int(size * size / 260.0), 1100):
		var at: Vector2 = Vector2.from_angle(_dice.randf() * TAU) * size * 1.25 * sqrt(_dice.randf())
		if Geometry2D.is_point_in_polygon(at, wood):
			trees.append(Vector3(at.x, at.y, _dice.randf_range(9, 17)))


func _build_village() -> void:
	var k: float = size / 230.0
	# The church in the middle, spire and all.
	_house(Vector2(26, -44) * k, Vector2(34, 15) * k, 0.0, 24.0 * k, SLATE)
	_box(Vector2(-14, -44) * k, Vector2(11, 11) * k, 0.0, 0.0, 50.0 * k, STONE, STONE_CAP)
	for i in 5:
		_box(Vector2(-14, -44) * k, Vector2.ONE * 11.0 * k * (1.0 - i / 5.0), 0.0, (50.0 + i * 8.0) * k, (58.0 + i * 8.0) * k, SLATE, SLATE.lightened(0.1 + i * 0.06))
	var taken := PackedVector2Array([Vector2(26, -44) * k, Vector2(-14, -44) * k, Vector2.ZERO])
	for attempt in 90:
		if taken.size() > 24:
			break
		var at: Vector2 = Vector2.from_angle(_dice.randf() * TAU) * size * _dice.randf_range(0.3, 0.85)
		var crowded: bool = absf(at.y) < 20.0 * k  # leave the main street open
		for other in taken:
			crowded = crowded or other.distance_to(at) < 52.0 * k
		if not crowded:
			taken.append(at)
			_house(at, Vector2(_dice.randf_range(14, 20), _dice.randf_range(10, 13)) * k, _dice.randf_range(-0.35, 0.35) + (PI * 0.5 if _dice.randf() < 0.35 else 0.0), 13.0 * k, [TILE, Color("8d6a48"), Color("a8703f")][_dice.randi() % 3])


func _build_castle() -> void:
	var k: float = size / 230.0
	keep_clear = size * 1.1
	var wall: float = 132.0 * k
	for i in 4:
		var angle: float = PI * 0.5 * i
		var out: Vector2 = Vector2.from_angle(angle)
		if i == 0:  # the gate side is two shorter walls with a gap
			for side in [-1.0, 1.0]:
				_box(out * wall + out.orthogonal() * side * 78.0 * k, Vector2(9, 52) * k, angle, 0.0, 42.0 * k, STONE, STONE_CAP)
				_round(out * wall + out.orthogonal() * side * 25.0 * k, 15.0 * k, 0.0, 62.0 * k, STONE, STONE_CAP)
			_box(out * wall, Vector2(8, 14) * k, angle, 26.0 * k, 48.0 * k, STONE, STONE_CAP)
		else:
			_box(out * wall, Vector2(9 * k, wall), angle, 0.0, 42.0 * k, STONE, STONE_CAP)
	for corner in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
		_pointed_tower(corner * wall, 26.0 * k, 72.0 * k, SLATE)
	_box(Vector2(-42, 0) * k, Vector2(42, 50) * k, 0.0, 0.0, 92.0 * k, STONE.lightened(0.06), STONE_CAP)
	for corner in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
		_pointed_tower(Vector2(-42, 0) * k + corner * Vector2(42, 50) * k, 12.0 * k, 104.0 * k, TILE)
	_pointed_tower(Vector2(-42, 0) * k, 20.0 * k, 126.0 * k, TILE)
	_house(Vector2(48, 78) * k, Vector2(38, 15) * k, 0.0, 20.0 * k, TILE)
	_house(Vector2(48, -78) * k, Vector2(38, 15) * k, 0.0, 20.0 * k, TILE)


# A star fort. From above, the shape says what it is before anything else does.
func _build_fortress() -> void:
	var k: float = size / 330.0
	keep_clear = size * 1.05
	var grey := Color("8d8a86")
	_block(_star(0.9, 0.6), 0.0, 34.0 * k, grey, grey.lightened(0.16))
	_block(_star(0.8, 0.53), 34.0 * k, 44.0 * k, grey.darkened(0.08), Color("8f9a63"))
	_round(Vector2.ZERO, 84.0 * k, 44.0 * k, 104.0 * k, grey, grey.lightened(0.25), 20)
	_round(Vector2.ZERO, 60.0 * k, 104.0 * k, 124.0 * k, grey.darkened(0.1), grey.lightened(0.1), 20)
	_round(Vector2.ZERO, 13.0 * k, 124.0 * k, 176.0 * k, grey.darkened(0.2), Color("b23a34"), 8)
	for i in 5:
		var angle: float = TAU * (i + 0.5) / 5.0
		_house(Vector2.from_angle(angle) * 130.0 * k, Vector2(14, 34) * k, angle, 62.0 * k, Color("6d4f43"))
	for i in 5:  # a big old gun on every point of the star
		var angle: float = TAU * i / 5.0
		var at: Vector2 = Vector2.from_angle(angle) * size * 0.66
		_round(at, 19.0 * k, 44.0 * k, 54.0 * k, Color("5c5f66"), Color("777b84"))
		_box(at + Vector2.from_angle(angle) * 20.0 * k, Vector2(22, 4) * k, angle, 54.0 * k, 61.0 * k, Color("35373d"), Color("4b4e56"))


func _star(tip: float, waist: float) -> PackedVector2Array:
	var shape := PackedVector2Array()
	for i in 5:
		var angle: float = TAU * i / 5.0
		var half: float = 0.09
		shape.append(Vector2.from_angle(angle - half * 2.6) * size * lerpf(waist, tip, 0.42))
		shape.append(Vector2.from_angle(angle) * size * tip)
		shape.append(Vector2.from_angle(angle + half * 2.6) * size * lerpf(waist, tip, 0.42))
		shape.append(Vector2.from_angle(angle + PI / 5.0 - 0.2) * size * waist)
		shape.append(Vector2.from_angle(angle + PI / 5.0 + 0.2) * size * waist)
	return shape


func _build_mountain() -> void:
	_slopes(size * 0.95, 0.13)


func _build_volcano() -> void:
	_slopes(size * 0.62, 0.36)
	glow = size * 0.25


# Terraces getting smaller. "last" is how much of the width is left at the top.
func _slopes(height: float, last: float) -> void:
	var steps: int = clampi(ceili(height / 30.0), 5, 20)
	var fiery: bool = kind == "volcano"
	var low: Color = Color("5f7a45") if not fiery else Color("5a4a40")
	var rock: Color = Color("80694f") if not fiery else Color("40343a")
	var high: Color = (Color("f4f6fa") if height > 330.0 else Color("b8a884")) if not fiery else Color("2f262b")
	var lean: Vector2 = Vector2.from_angle(_dice.randf() * TAU) * size * 0.1
	var outline: PackedVector2Array = IslandShape.blob(_dice, size, Vector2.ZERO, 0.2, 30)
	for i in steps:
		var t: float = float(i) / (steps - 1)
		var tone: Color = low.lerp(rock, minf(t * 2.6, 1.0)) if t < 0.62 else rock.lerp(high, smoothstep(0.62, 0.8, t))
		var share: float = lerpf(1.0, last, pow(t, 0.72))
		var slice := PackedVector2Array()
		for p in outline:
			slice.append(p * share * _dice.randf_range(0.95, 1.05) + lean * t)
		_block(slice, height * i / steps - 1.0, height * (i + 1) / steps, tone.darkened(0.12), tone)


func _build_lighthouse() -> void:
	var k: float = size / 70.0
	keep_clear = size * 1.4
	_house(Vector2(-44, 14) * k, Vector2(20, 13) * k, 0.3, 14.0 * k, TILE)
	for i in 6:
		_round(Vector2.ZERO, (19.0 - i * 1.6) * k, i * 22.0 * k, (i + 1) * 22.0 * k, [Color("c8443a"), Color("f0ebe0")][i % 2], [Color("d8584c"), Color.WHITE][i % 2], 16)
	_round(Vector2.ZERO, 14.0 * k, 132.0 * k, 138.0 * k, Color("4a4a50"), Color("6a6a72"), 16)
	_round(Vector2.ZERO, 7.0 * k, 138.0 * k, 152.0 * k, Color("ffe9a0"), Color("fff6cf"), 12)


func _build_windmill() -> void:
	var k: float = size / 60.0
	keep_clear = size * 1.3
	for i in 5:
		_round(Vector2.ZERO, (17.0 - i * 1.9) * k, i * 11.0 * k, (i + 1) * 11.0 * k, PLASTER.darkened(0.08), PLASTER, 10)
	_round(Vector2.ZERO, 9.5 * k, 55.0 * k, 62.0 * k, Color("7c4a35"), Color("95593f"), 10)


func _build_temple() -> void:
	var k: float = size / 210.0
	var sand := Color("d9c79a")
	for i in 6:
		_box(Vector2(-40, 0) * k, Vector2.ONE * (118.0 - i * 17.0) * k, 0.0, i * 22.0 * k, (i + 1) * 22.0 * k, sand.darkened(0.3), sand.darkened(0.12 - 0.04 * i) if i < 3 else sand.lightened(0.05 * i))
	for i in 7:  # the great stair
		_box(Vector2(84 - i * 14, 0) * k, Vector2(9, 15) * k, 0.0, i * 18.0 * k, (i + 1) * 18.0 * k, sand.darkened(0.05), Color("efe3c2"))
	_box(Vector2(-40, 0) * k, Vector2(20, 20) * k, 0.0, 132.0 * k, 158.0 * k, sand, Color("e2b437"))
	for i in 4:
		_box(Vector2(-40, 0) * k, Vector2.ONE * (24.0 - i * 6.0) * k, 0.0, (158.0 + i * 7.0) * k, (165.0 + i * 7.0) * k, Color("c9982a"), Color("f0c64a").lightened(i * 0.08))
	for i in 5:
		for side in [-1.0, 1.0]:
			_round(Vector2(104 + i * 22, side * 38) * k, 5.0 * k, 0.0, 42.0 * k, sand.darkened(0.1), Color("efe3c2"), 8)


func _build_stone_circle() -> void:
	var k: float = size / 110.0
	for i in 14:
		var angle: float = TAU * i / 14.0
		if _dice.randf() < 0.86:
			_box(Vector2.from_angle(angle) * 80.0 * k, Vector2(5, 11) * k, angle, 0.0, _dice.randf_range(24, 32) * k, Color("85837f"), Color("aeaca5"))
		if _dice.randf() < 0.5:
			_box(Vector2.from_angle(angle + PI / 14.0) * 80.0 * k, Vector2(5, 20) * k, angle + PI / 14.0, 32.0 * k, 38.0 * k, Color("7a7874"), Color("bdbab2"))
	for i in 5:
		var angle: float = TAU * i / 5.0
		_box(Vector2.from_angle(angle) * 38.0 * k, Vector2(6, 13) * k, angle, 0.0, 42.0 * k, Color("7d7b77"), Color("b8b5ad"))
	_box(Vector2.ZERO, Vector2(8, 15) * k, 0.4, 0.0, 8.0 * k, Color("8d8a84"), Color("c9c5ba"))


# Arms held wide, so it still reads as a person from straight above.
func _build_statue() -> void:
	var k: float = size / 90.0
	var bronze := Color("5f9c87")
	_round(Vector2.ZERO, 60.0 * k, 0.0, 18.0 * k, STONE, STONE_CAP, 8)
	_round(Vector2.ZERO, 44.0 * k, 18.0 * k, 44.0 * k, STONE, STONE_CAP, 8)
	for i in 11:  # the robe
		var t: float = i / 10.0
		_ellipse(Vector2.ZERO, Vector2(lerpf(27.0, 15.0, t), lerpf(31.0, 23.0, t)) * k, (44.0 + i * 13.0) * k, (57.0 + i * 13.0) * k, bronze.darkened(0.25 - t * 0.15))
	for side in [-1.0, 1.0]:
		_block(Transform2D(0.0, Vector2.ONE * k, 0.0, Vector2.ZERO) * PackedVector2Array([Vector2(-11, side * 18), Vector2(13, side * 18), Vector2(10, side * 62), Vector2(-15, side * 58)]), 158.0 * k, 180.0 * k, bronze.darkened(0.3), bronze.lightened(0.05))  # sleeve
		_box(Vector2(3, side * 70.0) * k, Vector2(5, 15) * k, 0.0, 166.0 * k, 178.0 * k, bronze.darkened(0.1), bronze.lightened(0.2))
		_round(Vector2(4, side * 88.0) * k, 7.0 * k, 166.0 * k, 178.0 * k, bronze, bronze.lightened(0.34), 8)
	_ellipse(Vector2.ZERO, Vector2(14, 27) * k, 187.0 * k, 196.0 * k, bronze)
	_round(Vector2(2, 0) * k, 19.0 * k, 196.0 * k, 201.0 * k, Color("b98a22"), Color("f0c64a"), 16)  # a gilded halo sets the head off
	for i in 3:
		_ellipse(Vector2(3, 0) * k, Vector2(12, 11) * k * [0.85, 1.0, 0.7][i], (196.0 + i * 12.0) * k, (208.0 + i * 12.0) * k, bronze.lightened(0.08 + i * 0.1))


func _ellipse(at: Vector2, half: Vector2, base: float, top: float, tone: Color) -> void:
	var shape := PackedVector2Array()
	for i in 18:
		shape.append(at + Vector2.from_angle(TAU * i / 18.0) * half)
	_block(shape, base, top, tone, tone.lightened(0.14))


# --- Painted on the grass ------------------------------------------------------

func paint_ground(l: CanvasItem) -> void:
	match kind:
		"lake":
			l.draw_colored_polygon(_grown(shore, 1.09), Color("d9cb94"))
			l.draw_colored_polygon(shore, Color("76bccb"))
			l.draw_colored_polygon(_grown(shore, 0.9), WATER)
			l.draw_colored_polygon(_grown(shore, 0.68), WATER.darkened(0.14))
			l.draw_colored_polygon(_grown(shore, 0.42), WATER.darkened(0.25))
			for i in int(size / 9.0):  # glints
				var at: Vector2 = Vector2.from_angle(_dice.randf() * TAU) * size * 0.72 * sqrt(_dice.randf())
				l.draw_line(at, at + Vector2(_dice.randf_range(8, 26), 0), Color(1, 1, 1, 0.22), 2.0)
			for i in 3:  # and a few boats
				var at: Vector2 = Vector2.from_angle(_dice.randf() * TAU) * size * 0.5
				l.draw_set_transform(at, _dice.randf() * TAU)
				l.draw_colored_polygon(PackedVector2Array([Vector2(13, 0), Vector2(4, 5), Vector2(-10, 4), Vector2(-10, -4), Vector2(4, -5)]), Color("6d4a30"))
				l.draw_colored_polygon(PackedVector2Array([Vector2(5, 1), Vector2(-4, 12), Vector2(-5, 1)]), Color("f5efe0"))
			l.draw_set_transform(Vector2.ZERO)
		"castle":
			l.draw_set_transform(Vector2.ZERO, turn)
			var k: float = size / 230.0
			l.draw_rect(Rect2(Vector2.ONE * -196.0 * k, Vector2.ONE * 392.0 * k), Color("cbbd8c"))
			l.draw_rect(Rect2(Vector2.ONE * -186.0 * k, Vector2.ONE * 372.0 * k), WATER.darkened(0.12))
			l.draw_rect(Rect2(Vector2.ONE * -162.0 * k, Vector2.ONE * 324.0 * k), Color("7f9b54"))
			l.draw_rect(Rect2(Vector2.ONE * -126.0 * k, Vector2.ONE * 252.0 * k), Color("bfb39a"))
			l.draw_rect(Rect2(Vector2(126, -12) * k, Vector2(110, 24) * k), Color("9a7950"))  # the bridge
			l.draw_set_transform(Vector2.ZERO)
		"fortress":
			l.draw_colored_polygon(Transform2D(turn, Vector2.ZERO) * _star(1.08, 0.78), Color("7c7a5a"))
			l.draw_colored_polygon(Transform2D(turn, Vector2.ZERO) * _star(1.0, 0.7), Color("4f4c42"))
		"village":
			l.draw_set_transform(Vector2.ZERO, turn)
			for i in 9:  # strips of farmland round the edge
				var at: Vector2 = Vector2.from_angle(TAU * i / 9.0 + 0.3) * size * 1.12
				var tone: Color = [Color("cdb75f"), Color("9dbb5c"), Color("b98f52"), Color("86a548")][_dice.randi() % 4]
				l.draw_set_transform(at.rotated(turn), turn + TAU * i / 9.0)
				var half := Vector2(size * 0.19, size * 0.3)
				l.draw_rect(Rect2(-half, half * 2.0), tone)
				for s in 9:
					l.draw_line(Vector2(-half.x, half.y * (s / 4.5 - 0.95)), Vector2(half.x, half.y * (s / 4.5 - 0.95)), Color(0, 0, 0, 0.1), 2.0)
			l.draw_set_transform(Vector2.ZERO, turn)
			l.draw_circle(Vector2.ZERO, size * 0.27, Color("cdbb90"))
			l.draw_rect(Rect2(-size, -size * 0.05, size * 2.0, size * 0.1), Color("cdbb90"))
			l.draw_set_transform(Vector2.ZERO)
		"temple":
			l.draw_set_transform(Vector2.ZERO, turn)
			l.draw_rect(Rect2(-size * 0.85, -size * 0.7, size * 1.85, size * 1.4), Color("c7b488"))
			l.draw_rect(Rect2(size * 0.2, -size * 0.12, size * 0.8, size * 0.24), Color("e8dcb8"))
			l.draw_set_transform(Vector2.ZERO)
		"stone_circle", "statue":
			l.draw_circle(Vector2.ZERO, size, Color("a9b56a"))
			l.draw_circle(Vector2.ZERO, size * 0.62, Color("b8bd7c"))
		"volcano":
			l.draw_colored_polygon(IslandShape.blob(_dice, size * 1.15, Vector2.ZERO, 0.25, 40), Color("4b403c"))


static func _grown(shape: PackedVector2Array, share: float) -> PackedVector2Array:
	return Transform2D(0.0, Vector2.ONE * share, 0.0, Vector2.ZERO) * shape
