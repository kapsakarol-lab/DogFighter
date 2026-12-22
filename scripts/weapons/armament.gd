class_name Armament
extends Node2D
# Every weapon a craft carries. The pilot (human or AI) only says "trigger is
# down" and "I am aiming there"; this decides what comes out.

var craft: Craft
var trigger: bool = false
var bomb_trigger: bool = false
var aim_direction: Vector2 = Vector2.RIGHT  # for swivel guns
var damage_bonus: float = 1.0
var _cooldown: Dictionary = {}
var _zap_time: float = 0.0
var _zap_points: Array[Vector3] = []  # x, y, altitude of whatever the coil just struck
var _barrel: int = 0


func _process(delta: float) -> void:
	for key in _cooldown:
		_cooldown[key] -= delta
	_zap_time = maxf(_zap_time - delta, 0.0)
	for weapon in craft.stats.weapons:
		match weapon:
			"nose", "nose4":
				if trigger and not craft.flight.is_flipping() and _ready_to_fire(weapon, craft.stats.gun_interval):
					_fire_nose(weapon == "nose4")
			"turret":
				if trigger and _ready_to_fire(weapon, craft.stats.gun_interval):
					_fire_swivel(Vector2(2, 0), aim_direction)
			"turret2":
				if trigger and _ready_to_fire(weapon, craft.stats.gun_interval):
					_barrel += 1
					_fire_swivel(Vector2(5 if _barrel % 2 == 0 else -13, 0), aim_direction)
			"rear":
				_fire_rear_gunner()
			"bombs":
				if bomb_trigger and _ready_to_fire(weapon, 0.55):
					_drop_bomb()
			"tesla":
				if trigger and _ready_to_fire(weapon, craft.stats.gun_interval):
					_discharge()
	queue_redraw()


func _ready_to_fire(weapon: String, interval: float) -> bool:
	if _cooldown.get(weapon, 0.0) > 0.0:
		return false
	_cooldown[weapon] = interval
	return true


func _fire_nose(four_guns: bool) -> void:
	var forward: Vector2 = Vector2.from_angle(craft.flight.heading)
	var pitch: float = craft.flight.pitch
	var answer: Dictionary = Combat.best_target(craft, forward, pitch, Rules.level_window, Rules.aim_assist_cone_deg)
	var climb: float = tan(pitch) * Rules.bullet_speed
	if not answer.is_empty():
		climb = (answer["altitude"] - craft.altitude) / maxf(answer["time"], 0.02)
	for y in ([-9.0, -2.0, 2.0, 9.0] if four_guns else [-2.0, 2.0]):
		var offset: float = y
		_shoot(Vector2(craft.stats.length_ft * 0.4, offset), forward.rotated(randf_range(-0.012, 0.012) - offset * 0.0012), climb, 0.5 if four_guns else 1.0)
	Sounds.play_at("gun", craft.pos, craft.altitude)


func _fire_swivel(mount: Vector2, direction: Vector2) -> void:
	var answer: Dictionary = Combat.best_target(craft, direction, 0.0, Rules.turret_vertical_window, Rules.aim_assist_cone_deg)
	var climb: float = 0.0
	if not answer.is_empty():
		climb = (answer["altitude"] - craft.altitude) / maxf(answer["time"], 0.02)
	_shoot(mount, direction.rotated(randf_range(-0.02, 0.02)), climb, 1.0)
	Sounds.play_at("gun", craft.pos, craft.altitude)


# The two-seater's gunner: covers the tail, never fires forward.
func _fire_rear_gunner() -> void:
	if _cooldown.get("rear", 0.0) > 0.0:
		return
	var back: Vector2 = -Vector2.from_angle(craft.flight.heading)
	var answer: Dictionary = Combat.best_target(craft, back, 0.0, Rules.level_window * 1.4, 55.0)
	if answer.is_empty():
		_cooldown["rear"] = 0.3
		return
	_cooldown["rear"] = craft.stats.gun_interval * (1.0 if randf() < 0.8 else 7.0)  # short bursts
	var direction: Vector2 = (answer["lead"] - craft.pos).normalized().rotated(randf_range(-0.07, 0.07))
	_shoot(Vector2(-6, 0), direction, (answer["altitude"] - craft.altitude) / maxf(answer["time"], 0.02), 1.0)
	Sounds.play_at("gun", craft.pos, craft.altitude)


func _shoot(mount: Vector2, direction: Vector2, climb: float, share: float) -> void:
	var bullet := Bullet.new()
	bullet.shooter = craft
	bullet.pos = craft.pos + mount.rotated(craft.flight.heading)
	bullet.altitude = craft.altitude
	bullet.fired_from_altitude = craft.altitude
	bullet.velocity = direction * Rules.bullet_speed
	bullet.vertical_speed = climb
	bullet.life = Rules.gun_range / Rules.bullet_speed
	bullet.damage = craft.stats.gun_damage * share * damage_bonus
	bullet.color = Color(1, 0.94, 0.62) if craft.faction == "player" else Color(1, 0.52, 0.4)
	Game.sky.add_child(bullet)


func _drop_bomb() -> void:
	var bomb := Bomb.new()
	bomb.shooter = craft
	bomb.pos = craft.pos
	bomb.altitude = craft.altitude - 8.0
	bomb.velocity = craft.velocity
	Game.sky.add_child(bomb)
	Sounds.play_at("bomb", craft.pos, craft.altitude)


# No aiming: everything hostile close by, a band and a half up or down, gets it.
func _discharge() -> void:
	_zap_points.clear()
	for other in Game.crafts.duplicate():
		if not craft.is_hostile_to(other):
			continue
		if craft.pos.distance_to(other.pos) - other.radius < Rules.tesla_radius and absf(other.altitude - craft.altitude) < 150.0 + other.half_height():
			_zap_points.append(Vector3(other.pos.x, other.pos.y, other.altitude))
			other.take_hit(Rules.tesla_damage * damage_bonus, craft.pos, craft.altitude, craft)
	_zap_time = 0.22
	Sounds.play_at("zap", craft.pos, craft.altitude)


func _draw() -> void:
	if _zap_time <= 0.0:
		return
	var glow := Color(0.7, 0.9, 1.0, _zap_time / 0.22)
	draw_arc(Vector2.ZERO, Rules.tesla_radius * (1.0 - _zap_time * 1.5), 0, TAU, 48, Color(glow, glow.a * 0.4), 2.0)
	var ends: Array[Vector2] = []
	for hit in _zap_points:
		ends.append(to_local(View.project(Vector2(hit.x, hit.y), hit.z)))
	for i in 6:  # stray arcs, so a miss still looks dangerous
		ends.append(Vector2.from_angle(randf() * TAU) * randf_range(40, Rules.tesla_radius * 0.8))
	for end in ends:
		var bolt := PackedVector2Array([Vector2.ZERO])
		for step in range(1, 7):
			bolt.append(end * step / 7.0 + Vector2(randf_range(-9, 9), randf_range(-9, 9)))
		bolt.append(end)
		draw_polyline(bolt, glow, 2.2)
