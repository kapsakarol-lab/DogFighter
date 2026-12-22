class_name Splat
extends WorldEntity
# The mark something leaves when it meets the ground: a red burst for a pilot, a
# scorched hole for a craft, a splash if it was over water. Placeholder art.

enum { BLOOD, SCORCH, WATER }

@export var burst_seconds: float = 0.18

var kind: int = BLOOD
var size: float = 20.0
var _age: float = 0.0
var _shape: PackedVector2Array = []
var _drops: PackedVector3Array = []  # x, y, radius


static func land(at: Vector2, height: float, how_big: float, which: int) -> void:
	var splat := Splat.new()
	splat.pos = at
	splat.altitude = height
	splat.size = how_big
	splat.kind = which
	Game.sky.add_child(splat)


# A craft coming down on the old world.
static func crater(at: Vector2, length: float) -> void:
	if Game.sky.backdrop.is_sea(at):
		land(at, 1.0, length * 1.2, WATER)
		for i in 6:
			Puff.spawn(at, 3.0, 1.4, length * 0.3, length * 0.9, Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.0), Vector2.from_angle(randf() * TAU) * length, 40.0)
	else:
		land(at, 1.0, length * 0.8, SCORCH)
		Puff.explosion(at, 6.0, length)
	Sounds.play_at("explosion", at, 0.0)


func _ready() -> void:
	# A ragged star: long and short spokes with random reach.
	var spokes: int = 26
	for i in spokes:
		var reach: float = randf_range(0.75, 1.25) if i % 2 == 0 else randf_range(0.35, 0.55)
		_shape.append(Vector2.from_angle(TAU * i / spokes) * reach * size)
	for i in 16:
		var out: Vector2 = Vector2.from_angle(randf() * TAU) * size * randf_range(1.1, 2.1)
		_drops.append(Vector3(out.x, out.y, size * randf_range(0.04, 0.13)))


func _process(delta: float) -> void:
	_age += delta
	if _age < 6.0:
		queue_redraw()


func _draw() -> void:
	var grown: float = ease(clampf(_age / burst_seconds, 0.05, 1.0), 0.4)
	if kind == WATER:
		for i in 4:  # rings running outward
			var t: float = clampf(_age * 0.5 - i * 0.13, 0.0, 1.0)
			if t > 0.0:
				draw_arc(Vector2.ZERO, size * (0.4 + t * 3.0), 0, TAU, 48, Color(1, 1, 1, 0.8 * (1.0 - t)), size * 0.12)
		draw_circle(Vector2.ZERO, size * grown * 0.8, Color(1, 1, 1, 0.75 * clampf(1.0 - _age * 0.6, 0.0, 1.0)))
		return
	var tone: Color = Color("a3121a") if kind == BLOOD else Color("1d1917")
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(grown, grown))
	draw_colored_polygon(_shape, tone)
	draw_circle(Vector2.ZERO, size * 0.5, tone.darkened(0.25))
	for drop in _drops:
		draw_circle(Vector2(drop.x, drop.y), drop.z, tone)
