class_name Puff
extends WorldEntity
# One blob of smoke, fire, steam or cloud vapour. It has a height like anything
# else, so smoke trails drop away beneath you when you climb out of them.

const MOST_AT_ONCE: int = 260
static var alive: int = 0

var life: float = 1.0
var age: float = 0.0
var size_from: float = 4.0
var size_to: float = 14.0
var color_from: Color = Color.WHITE
var color_to: Color = Color(1, 1, 1, 0)


static func spawn(at: Vector2, height: float, seconds: float, from_size: float, to_size: float, from: Color, to: Color, drift: Vector2 = Vector2.ZERO, rise: float = 0.0) -> void:
	if alive >= MOST_AT_ONCE or Game.sky == null:
		return
	var puff := Puff.new()
	puff.pos = at
	puff.altitude = height
	puff.life = seconds
	puff.size_from = from_size
	puff.size_to = to_size
	puff.color_from = from
	puff.color_to = to
	puff.velocity = drift
	puff.vertical_speed = rise
	Game.sky.add_child(puff)


static func smoke(at: Vector2, height: float, dark: float, size: float = 5.0) -> void:
	var shade := Color(0.85, 0.84, 0.82, 0.55).lerp(Color(0.1, 0.1, 0.1, 0.75), dark)
	spawn(at + _jitter(1.5), height, randf_range(1.0, 1.7), size, size * 4.2, shade, Color(shade, 0.0), _jitter(6.0), randf_range(2, 10))


static func fire(at: Vector2, height: float, size: float = 6.0) -> void:
	spawn(at + _jitter(1.5), height + 2.0, randf_range(0.25, 0.5), size, size * 2.0, Color(1.0, 0.85, 0.4, 0.95), Color(0.95, 0.25, 0.05, 0.0), _jitter(10.0), 12.0)


static func spark(at: Vector2, height: float) -> void:
	for i in 3:
		spawn(at, height + 3.0, 0.22, 3.0, 0.5, Color(1, 0.95, 0.7), Color(1, 0.6, 0.2, 0.2), _jitter(90.0), randf_range(-40, 60))


static func explosion(at: Vector2, height: float, size: float) -> void:
	spawn(at, height + 4.0, 0.18, size * 1.2, size * 2.6, Color(1, 1, 0.9, 0.95), Color(1, 0.8, 0.4, 0.0))
	for i in 12:
		var out: Vector2 = Vector2.from_angle(randf() * TAU) * randf_range(0.3, 1.2) * size
		spawn(at + out * 0.3, height, randf_range(0.4, 0.8), size * 0.6, size * 1.1, Color(1.0, 0.75, 0.3, 0.95), Color(0.7, 0.15, 0.05, 0.0), out * 1.6, randf_range(-30, 50))
		spawn(at + out * 0.5, height - 3.0, randf_range(1.2, 2.4), size * 0.5, size * 1.8, Color(0.16, 0.14, 0.13, 0.75), Color(0.3, 0.29, 0.28, 0.0), out * 0.7, randf_range(-20, 30))


static func _jitter(amount: float) -> Vector2:
	return Vector2(randf_range(-amount, amount), randf_range(-amount, amount))


func _ready() -> void:
	alive += 1
	Game.sky.replay.note_spark(self)
	tree_exited.connect(func() -> void: alive -= 1)


func _process(delta: float) -> void:
	age += delta
	if age >= life:
		queue_free()
		return
	pos += velocity * delta
	altitude += vertical_speed * delta
	queue_redraw()


func _draw() -> void:
	var t: float = age / life
	var size: float = lerpf(size_from, size_to, sqrt(t))
	draw_texture_rect(Art.soft_circle(), Rect2(-size, -size, size * 2, size * 2), false, color_from.lerp(color_to, t))
