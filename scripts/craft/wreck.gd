class_name Wreck
extends WorldEntity
# A beaten craft tumbling out of the sky, burning and shrinking as it goes.

var airframe: Airframe
var _spin: float = 0.0
var _roll: float = 0.0
var _clock: float = 0.0
var length_ft: float = 30.0
var was_craft: int = 0  # which craft this used to be, for the replay


func _init() -> void:
	add_to_group("replayed")


func setup_from(craft: Craft) -> void:
	pos = craft.pos
	altitude = craft.altitude
	velocity = craft.velocity * 0.7
	vertical_speed = minf(craft.vertical_speed, 0.0)
	length_ft = craft.stats.length_ft
	was_craft = craft.get_instance_id()
	_spin = randf_range(1.5, 4.0) * [-1, 1].pick_random() * (0.12 if length_ft > 100.0 else 1.0)
	airframe = craft.airframe
	craft.remove_child(airframe)
	add_child(airframe)


func _process(delta: float) -> void:
	vertical_speed = maxf(vertical_speed - Rules.gravity * (0.35 if length_ft > 100.0 else 0.9) * delta, -260.0)
	velocity *= exp(-0.25 * delta)
	pos += velocity * delta
	altitude += vertical_speed * delta
	_roll += _spin * delta
	airframe.rotation += _spin * delta
	airframe.bank = sin(_roll * 1.4)
	airframe.pitch = -0.4
	_clock += delta
	if _clock > 0.05:
		_clock = 0.0
		var at: Vector2 = pos + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * length_ft * 0.3
		Puff.fire(at, altitude, length_ft * 0.16)
		Puff.smoke(at, altitude, 1.0, length_ft * 0.2)
	for island in Game.islands:
		if island.is_solid_at(pos, altitude):
			Puff.explosion(pos, altitude, length_ft)
			Sounds.play_at("explosion", pos, altitude)
			queue_free()
			return
	if altitude <= 0.0:
		Splat.crater(pos, length_ft)
		queue_free()
	elif altitude < View.cam_alt - View.draw_depth:
		queue_free()
