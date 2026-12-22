class_name Storm
extends Node2D
# A drifting patch of bad weather. Inside it the enemy markers go dead, and
# lightning picks a spot, glows for a moment, then strikes it.

@export var size: float = 850.0
@export var half_height: float = 420.0
@export var drift_speed: float = 40.0
@export var strike_gap_min: float = 1.3
@export var strike_gap_max: float = 3.0
@export var warning_seconds: float = 0.95
@export var strike_radius: float = 75.0
@export var strike_damage: float = 11.0

var pos: Vector2
var altitude: float
var _drift: Vector2
var _next_strike: float = 2.0


class Lump extends WorldEntity:
	var size: float = 100.0
	var tone: Color

	func _draw() -> void:
		draw_texture_rect(Art.cloud_puff(), Rect2(-size, -size, size * 2, size * 2), false, tone)

	func sync_view() -> void:
		super()
		var above: float = altitude - View.cam_alt
		modulate.a = lerpf(1.0, 0.3, clampf((above + 40.0) / 140.0, 0.0, 1.0)) * (1.0 - smoothstep(220.0, 420.0, above))


class Strike extends WorldEntity:
	var wait: float = 1.0
	var reach: float = 75.0
	var hurt: float = 10.0
	var flash: float = 0.0
	var _path: PackedVector2Array = []

	func _process(delta: float) -> void:
		if flash > 0.0:
			flash -= delta * 3.5
			if flash <= 0.0:
				queue_free()
		else:
			wait -= delta
			if wait <= 0.0:
				_hit()
		queue_redraw()

	func _hit() -> void:
		flash = 1.0
		Sounds.play_at("thunder", pos, altitude)
		var at := Vector2(-260, -420)
		for i in 9:
			_path.append(at.lerp(Vector2.ZERO, i / 8.0) + (Vector2(randf_range(-26, 26), randf_range(-26, 26)) if i < 8 else Vector2.ZERO))
		for craft in Game.crafts.duplicate():
			if craft.pos.distance_to(pos) < reach + craft.radius * 0.5 and absf(craft.altitude - altitude) < 140.0:
				craft.damage.crash(hurt, Vector2.ZERO)
				craft.airframe.flash = 1.0
				if craft.faction == "player":
					View.add_shake(0.8)

	func _draw() -> void:
		if flash > 0.0:
			draw_circle(Vector2.ZERO, reach * 1.6, Color(0.9, 0.95, 1.0, flash * 0.5))
			draw_polyline(_path, Color(0.95, 0.98, 1.0, flash), 7.0)
			draw_polyline(_path, Color(0.7, 0.8, 1.0, flash * 0.4), 20.0)
		else:
			var charge: float = 1.0 - wait
			draw_circle(Vector2.ZERO, reach, Color(0.8, 0.9, 1.0, 0.10 + 0.14 * charge))
			draw_arc(Vector2.ZERO, reach * (1.6 - 0.6 * charge), 0, TAU, 40, Color(0.85, 0.93, 1.0, 0.75), 3.0)


func setup(at: Vector2, height: float) -> void:
	pos = at
	altitude = height
	_drift = Vector2.from_angle(randf() * TAU) * drift_speed
	for i in mini(int(34.0 * pow(size / 850.0, 2.0)), 110):
		var lump := Lump.new()
		lump.pos = at + Vector2.from_angle(randf() * TAU) * size * sqrt(randf())
		lump.altitude = height + randf_range(-half_height, half_height)
		lump.size = randf_range(90, 230)
		lump.tone = Color(0.23, 0.25, 0.32, 0.8).lerp(Color(0.46, 0.5, 0.58, 0.8), randf())
		add_child(lump)


func contains(at: Vector2, height: float) -> bool:
	return at.distance_to(pos) < size and absf(height - altitude) < half_height + 60.0


func _process(delta: float) -> void:
	pos += _drift * delta
	for child in get_children():
		if child is Lump:
			child.pos += _drift * delta
	var body: WorldEntity = Game.subject()
	if body == null or not contains(body.pos, body.altitude):
		return
	_next_strike -= delta
	if _next_strike <= 0.0:
		_next_strike = randf_range(strike_gap_min, strike_gap_max)
		var strike := Strike.new()
		# Aimed near where you are heading, so flying straight through is a gamble.
		strike.pos = body.pos + body.velocity * warning_seconds + Vector2.from_angle(randf() * TAU) * randf_range(10, 230)
		strike.altitude = body.altitude
		strike.wait = warning_seconds
		strike.reach = strike_radius
		strike.hurt = strike_damage
		add_child(strike)
