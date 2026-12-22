class_name Faller
extends WorldEntity
# You, without an aeroplane. A second chance, not a second life: about 6,600 ft
# of falling to land on something, steal something, or be rescued.

enum { FREEFALL, PARACHUTE, GLIDER }

var device: int = FREEFALL
var fallen: float = 0.0
var standing: bool = false
var went_down_with_craft: bool = false  # flew into the ground: no soft landing
var steer: Vector2 = Vector2.ZERO
var _rope_to: Craft = null
var _rope_time: float = 0.0
var _swing: float = 0.0
var _ground: Island = null
var _traffic_clock: float = 1.5
var _facing: float = 0.0
var _hail_lock: float = 1.0  # a moment to get clear before you can grab anything


func _init() -> void:
	add_to_group("replayed")


func hints() -> Array[String]:
	if standing:
		return ["Space   jump off"]
	var lines: Array[String] = ["W A S D   steer"]
	if Game.gear.has("parachute"):
		lines.append("1   %s parachute" % ("cut the" if device == PARACHUTE else "open the"))
	if Game.gear.has("glider"):
		lines.append("2   %s hang glider" % ("fold the" if device == GLIDER else "open the"))
	if Game.gear.has("grapple"):
		lines.append("Click a craft   grapple it")
	if Game.gear.has("magnet"):
		lines.append("Hold F   magnet, pulls you up to metal craft")
	if lines.size() == 1:
		lines.append("Touch a craft or an island. Aim well.")
	return lines


func _process(delta: float) -> void:
	_hail_lock = maxf(_hail_lock - delta, 0.0)
	if standing:
		return
	if _rope_to != null:
		_climb_rope(delta)
		return
	_read_steering()
	var factor: float = [1.0, Rules.parachute_fall_factor, Rules.glider_fall_factor][device]
	var drift: float = [Rules.freefall_drift_speed, Rules.parachute_drift_speed, Rules.glider_drift_speed][device]
	var top_speed: float = Rules.terminal_velocity * factor
	var fall: float = -vertical_speed
	if fall < top_speed:
		# Closes on terminal velocity over about twelve seconds.
		fall += (Rules.terminal_velocity * 2.4 / Rules.seconds_to_terminal) * (1.0 - fall / (top_speed * 1.02)) * delta
	else:
		fall = lerpf(fall, top_speed, 1.0 - exp(-2.5 * delta))
	vertical_speed = -fall
	velocity = velocity.lerp(steer * drift, 1.0 - exp(-1.3 * delta))
	pos += velocity * delta
	altitude += vertical_speed * delta
	fallen += fall * delta
	_swing += delta
	if velocity.length() > 8.0:
		_facing = lerp_angle(_facing, velocity.angle(), 1.0 - exp(-4.0 * delta))
	if Game.gear.has("magnet") and Input.is_physical_key_pressed(KEY_F):
		_use_magnet(delta)
	_touch_craft()
	_touch_ground()
	_keep_sky_busy(delta)
	if altitude <= 0.0:
		_hit_earth()
	elif fallen > Rules.fatal_fall_distance:
		Game.sky.end_run("You ran out of sky.")
		set_process(false)
	queue_redraw()


func _read_steering() -> void:
	steer = Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A): steer.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D): steer.x += 1.0
	if Input.is_physical_key_pressed(KEY_W): steer.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S): steer.y += 1.0
	steer = steer.normalized()


func _unhandled_input(event: InputEvent) -> void:
	if Game.sky.input_locked:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and Game.gear.has("grapple") and not standing:
		throw_grapple(event.position)
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.physical_keycode:
		KEY_1:
			_toggle(PARACHUTE, "parachute")
		KEY_2:
			_toggle(GLIDER, "glider")
		KEY_SPACE:
			if standing:
				jump()


func _toggle(which: int, needs: String) -> void:
	if Game.gear.has(needs) and not standing:
		device = FREEFALL if device == which else which
		Sounds.play("chute")


func throw_grapple(screen: Vector2) -> void:
	var best: Craft = null
	var best_gap: float = 110.0
	for craft in Game.crafts:
		if pos.distance_to(craft.pos) - craft.radius > Rules.grapple_range or absf(altitude - craft.altitude) > Rules.grapple_vertical_range:
			continue
		var gap: float = View.seen(craft.pos, craft.altitude).distance_to(screen)
		if gap < best_gap:
			best_gap = gap
			best = craft
	Sounds.play("whoosh")
	if best == null:
		Game.say("The hook finds nothing.")
	else:
		_rope_to = best
		_rope_time = 0.0


func _climb_rope(delta: float) -> void:
	if not is_instance_valid(_rope_to) or _rope_to.damage.is_lost():
		_rope_to = null
		return
	_rope_time += delta
	pos = pos.lerp(_rope_to.pos, 1.0 - exp(-4.0 * delta))
	altitude = lerpf(altitude, _rope_to.altitude + 8.0, 1.0 - exp(-4.0 * delta))
	velocity = _rope_to.velocity
	queue_redraw()
	if _rope_time > 0.9:
		var craft: Craft = _rope_to
		_rope_to = null
		board(craft)


# The magnet only grips metal, and is the one way to go UP while falling.
func _use_magnet(delta: float) -> void:
	for craft in Game.crafts:
		var above: float = craft.altitude - altitude
		if craft.stats.metal and above > -40.0 and above < Rules.magnet_vertical_range and pos.distance_to(craft.pos) < Rules.magnet_range + craft.radius:
			vertical_speed = lerpf(vertical_speed, clampf(above * 2.2, 30.0, 330.0), 1.0 - exp(-6.0 * delta))
			velocity = velocity.lerp(craft.velocity + (craft.pos - pos) * 2.5, 1.0 - exp(-5.0 * delta))
			fallen = maxf(fallen - maxf(vertical_speed, 0.0) * delta, 0.0)
			return


func _touch_craft() -> void:
	if _hail_lock > 0.0:
		return
	for craft in Game.crafts:
		if craft.distance_to_path(pos, pos) < craft.radius + 14.0 and absf(craft.altitude - altitude) < craft.half_height() + 16.0:
			board(craft)
			return


func board(craft: Craft) -> void:
	if craft.stats.id == "merchant":
		device = FREEFALL
		vertical_speed = 0.0
		_hail_lock = 5.0
		Game.sky.input_locked = true
		Game.sky.shop.open_airship(craft)
		return
	if craft.faction == "beast" or craft.stats.kind == "airship" or craft.stats.model == "fortress":
		Game.say("Too much for one person to take over.", Game.BAD)
		_shaken_off(craft)
		return
	var odds: float = Rules.hijack_odds_gun if Game.gear.has("pistol") else (Rules.hijack_odds_knife if Game.gear.has("knife") else Rules.hijack_odds_bare)
	if randf() > odds:
		Game.say("The pilot fights you off!", Game.BAD)
		_shaken_off(craft)
		return
	_take_over(craft)


func _shaken_off(craft: Craft) -> void:
	_hail_lock = 1.6
	altitude -= craft.half_height() + 22.0
	velocity = craft.velocity * 0.3
	vertical_speed = -30.0


# You get what you stole, bullet holes included.
func _take_over(craft: Craft) -> void:
	Game.say("The %s is yours!" % craft.title, Game.GOOD)
	Sounds.play("coin")
	for link in craft.lost.get_connections():
		craft.lost.disconnect(link["callable"])
	var old_pilot: Node = craft.get_node_or_null("Pilot")
	if old_pilot != null:
		craft.remove_child(old_pilot)
		old_pilot.queue_free()
	craft.faction = "player"
	craft.notoriety = 0
	craft.fuel = randf_range(0.45, 0.9)
	craft.stats.fuel_seconds = 380.0
	craft.stats.cargo_slots = 1
	craft.stats.gun_damage *= 1.6  # you are a better shot than the last owner
	craft.protected_time = 3.0
	var tougher: float = 1.35 * Rules.player_health / Rules.enemy_health
	for section in craft.damage.sections:
		section["max"] *= tougher
		section["hp"] *= tougher
	craft.airframe.setup(craft.stats.model, craft.colors()[0], craft.colors()[1])
	craft.airframe.outline_color = Color(0.1, 0.09, 0.1, 0.9)
	Game.sky.adopt_craft(craft)


func _touch_ground() -> void:
	for island in Game.islands:
		var top: float = island.rock_top_at(pos, altitude)
		if top < 0.0:
			continue
		altitude = top + 3.0
		var soft: bool = -vertical_speed <= Rules.terminal_velocity * 0.4 or fallen <= Rules.unequipped_survivable_fall
		if not soft:
			_smash(altitude)
			Game.sky.end_run("You hit the ground at %d feet per second." % -vertical_speed)
			set_process(false)
			return
		standing = true
		velocity = Vector2.ZERO
		vertical_speed = 0.0
		fallen = 0.0
		device = FREEFALL
		_ground = island
		queue_redraw()
		if island.kind == "waystation":
			Game.sky.input_locked = true
			Game.sky.shop.open_waystation(island)
		else:
			Game.say("Safe, but nobody sells aeroplanes here.")
		return


func _hit_earth() -> void:
	altitude = 0.0
	var sea: bool = Game.sky.backdrop.is_sea(pos)
	var where: String = "sea" if sea else "ground"
	if -vertical_speed <= Rules.terminal_velocity * 0.4 and not went_down_with_craft:
		Game.sky.end_run("You came down gently on the %s, but there is no way back up." % where)
		if sea:
			Splat.land(pos, 1.0, 10.0, Splat.WATER)
	else:
		if sea:
			Splat.land(pos, 1.0, 26.0, Splat.WATER)
		_smash(2.0)
		Game.sky.end_run("You flew into the %s." % where if went_down_with_craft else "You hit the %s at %d feet per second." % [where, -vertical_speed])
	set_process(false)


func _smash(height: float) -> void:
	Splat.land(pos, height, 20.0, Splat.BLOOD)
	Sounds.play("crash")
	View.add_shake(0.8)
	modulate.a = 0.0  # there is not much left to draw


# Run off the nearest edge and start falling again.
func jump() -> void:
	if _ground != null:
		var out: Vector2 = (pos - _ground.pos).normalized() if pos.distance_to(_ground.pos) > 1.0 else Vector2.RIGHT
		pos = _ground.pos + out * (_ground.radius * 1.32 + 30.0)
		altitude = _ground.altitude - 5.0
		velocity = out * 70.0
	standing = false
	_ground = null


func taken_to_waystation(airship: Craft) -> void:
	var best: Island = null
	for island in Game.sky.all_islands:
		if island.kind == "waystation" and (best == null or _distance(island, airship) < _distance(best, airship)):
			best = island
	pos = best.pos
	altitude = best.altitude + 3.0
	standing = true
	_ground = best
	View.snap_to(self)
	Game.sky.input_locked = true
	Game.sky.shop.open_waystation(best)


func _distance(island: Island, airship: Craft) -> float:
	return island.pos.distance_to(airship.pos) + absf(island.altitude - airship.altitude)


# There must be something to aim for, so craft keep crossing the sky below you.
func _keep_sky_busy(delta: float) -> void:
	_traffic_clock -= delta
	if _traffic_clock > 0.0:
		return
	_traffic_clock = 4.5
	var below: int = Game.crafts.filter(func(c: Craft) -> bool:
		return c.altitude < altitude - 100.0 and c.altitude > altitude - 1800.0 and c.pos.distance_to(pos) < 1200.0).size()
	if below >= 4:
		return
	var id: String = ["scout", "fighter", "gunner"].pick_random()
	var row: Dictionary = Table.find("res://data/enemies.csv", id)
	var from: Vector2 = pos + velocity * 4.0 + Vector2.from_angle(randf() * TAU) * randf_range(120, 420)
	var drop: float = maxf(-vertical_speed * randf_range(3.5, 6.0), 260.0)
	Game.sky.director.spawn_one(row, from, maxf(altitude - drop, 200.0), randf() * TAU)


func sync_view() -> void:
	super()
	rotation = 0.0


func _draw() -> void:
	if _rope_to != null and is_instance_valid(_rope_to):
		draw_line(Vector2.ZERO, to_local(View.project(_rope_to.pos, _rope_to.altitude)), Color("d8c090"), 1.2)
	if Game.gear.has("grapple") and not standing and _rope_to == null:
		for craft in Game.crafts:
			if pos.distance_to(craft.pos) - craft.radius < Rules.grapple_range and absf(altitude - craft.altitude) < Rules.grapple_vertical_range:
				draw_arc(to_local(View.project(craft.pos, craft.altitude)), 24.0, 0, TAU, 28, Color(1, 0.88, 0.45, 0.9), 1.6)
	draw_set_transform(Vector2.ZERO, _facing)
	var kick: float = sin(_swing * 9.0) * (0.6 if device == FREEFALL and not standing else 0.1)
	for side in [-1.0, 1.0]:  # arms and legs flail when nothing is holding you up
		draw_line(Vector2(1.5, side * 1.5), Vector2(4.0 + kick, side * 6.0), Color("8a5a34"), 1.8)
		draw_line(Vector2(-3, side), Vector2(-9.0, side * (3.0 + kick * side)), Color("4a4a58"), 2.0)
	draw_circle(Vector2(-1, 0), 3.2, Color("8a5a34"))
	draw_circle(Vector2(3.2, 0), 2.3, Color("e9c9a0"))
	if device == PARACHUTE:
		for i in 10:
			var a: Vector2 = Vector2.from_angle(TAU * i / 10.0) * 17.0
			var b: Vector2 = Vector2.from_angle(TAU * (i + 1) / 10.0) * 17.0
			draw_colored_polygon(PackedVector2Array([Vector2.ZERO, a, b]), Color(Color("f3ead2") if i % 2 == 0 else Color("cf5b43"), 0.86))
	elif device == GLIDER:
		draw_colored_polygon(PackedVector2Array([Vector2(12, 0), Vector2(-7, 21), Vector2(-3, 0)]), Color(Color("e2b04a"), 0.92))
		draw_colored_polygon(PackedVector2Array([Vector2(12, 0), Vector2(-3, 0), Vector2(-7, -21)]), Color(Color("c98f34"), 0.92))
