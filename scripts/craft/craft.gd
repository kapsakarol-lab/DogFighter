class_name Craft
extends WorldEntity
# Any flying machine or beast. It is assembled from parts that each do one job:
#   FlightModel  how it moves          DamageModel  what is broken
#   Armament     what it shoots        Airframe     what it looks like
# plus a "pilot" child node (PlayerPilot or AiPilot) that works the controls.

signal lost(craft: Craft)

var stats: CraftStats
var flight: FlightModel
var damage: DamageModel
var arms: Armament
var airframe: Airframe

var faction: String = "bandit"  # player, bandit, beast, neutral
var turn_input: float = 0.0
var climb_input: float = 0.0
var radius: float = 13.0
var fuel: float = 1.0  # 0..1
var fuel_economy: float = 1.0
var bursts_left: int = 0
var burst_time: float = 0.0
var roughness: float = 1.0  # 1 = pilot is well; below that, cold and thin air dull the hands
var extra_lift: float = 0.0  # set by vents each frame, then cleared
@export var balloon_lean: float = 0.85  ## How far a balloon is drawn leaning, so you can see its basket. 0 = straight down.
var carried: bool = false  # moved by something else: a landing, or an airship giving it a lift
var protected_time: float = 0.0
var last_attacker: Craft = null
var notoriety: int = 0
var title: String = ""
var body_points: Array[Vector3] = []  # long creatures only: more places to hit, each with its own height
var _hit_flash_from: Vector2 = Vector2.ZERO
var _smoke_clock: float = 0.0
var _wobble: float = 0.0
var _is_gone: bool = false
var pilot_aboard: bool = false  # still in it when it blew up


func _init() -> void:
	add_to_group("replayed")


static func create(craft_id: String, new_faction: String, at: Vector2, height: float, heading: float = 0.0) -> Craft:
	var craft := Craft.new()
	craft.stats = CraftStats.load_craft(craft_id)
	craft.faction = new_faction
	craft.pos = at
	craft.altitude = height
	craft.title = craft.stats.display_name
	craft.flight = FlightModel.new(craft.stats)
	craft.flight.heading = heading
	craft.flight.track = heading
	craft.velocity = Vector2.from_angle(heading) * craft.flight.speed
	craft.damage = DamageModel.new(craft.stats)
	var boss: bool = craft.stats.kind == "airship" or craft_id == "dragon"
	craft.damage.toughen(Rules.player_health if new_faction == "player" else (Rules.boss_health if boss else Rules.enemy_health))
	craft.bursts_left = craft.stats.burst_count
	craft.radius = craft.stats.length_ft * (0.15 if craft.stats.kind == "airship" else 0.44)

	craft.airframe = Airframe.new()
	var paint: Array[Color] = craft.colors()
	craft.airframe.setup(craft.stats.model, paint[0], paint[1])
	if new_faction == "bandit" or new_faction == "beast":
		craft.airframe.outline_color = Color(0.45, 0.03, 0.03, 0.95)
	craft.add_child(craft.airframe)

	craft.arms = Armament.new()
	craft.arms.craft = craft
	craft.add_child(craft.arms)
	return craft


func colors() -> Array[Color]:
	match faction:
		"player":
			match stats.id:
				"twin_prop": return [Color("5f8f86"), Color("e0b252")]
				"dreadnought": return [Color("77808c"), Color("d9a441")]
				"balloon": return [Color("e6c15a"), Color("3f7fa6")]
				"glider": return [Color("f0ead8"), Color("3d8fa8")]
				"gyrocopter": return [Color("c98f45"), Color("5e7f4e")]
				"rocketeer": return [Color("e9e2cf"), Color("e0862e")]
			return [Color("e8b93c"), Color("f3ecd6")]
		"bandit":
			if notoriety >= 4 or stats.id == "bandit_ace":
				return [Color("2f2a2d"), Color("d8232a")]
			return [Color("b32b28"), Color("5d1a1c")]
		"beast":
			return [Color("6b4a34"), Color("3f2a22")]
	return [Color("d9d3c3"), Color("7fa08a")]


func _enter_tree() -> void:
	super()
	Game.crafts.append(self)


func _exit_tree() -> void:
	super()
	Game.crafts.erase(self)


# Middle to furthest tip as drawn, so the magnifier can fit any craft.
func reach_ft() -> float:
	return airframe.mesh.reach(balloon_lean if stats.kind == "balloon" else 0.0)


func half_height() -> float:
	return radius if stats.kind == "airship" else 17.0


# Long airships are treated as a line down the spine, everything else as a dot.
func distance_to_path(from: Vector2, to: Vector2) -> float:
	if not body_points.is_empty():
		var nearest: float = pos.distance_to(Geometry2D.get_closest_point_to_segment(pos, from, to))
		for point in body_points:
			if absf(point.z - altitude) < 60.0:  # only the parts of it near its head's height
				var spot := Vector2(point.x, point.y)
				nearest = minf(nearest, spot.distance_to(Geometry2D.get_closest_point_to_segment(spot, from, to)) + 6.0)
		return nearest
	if stats.kind != "airship":
		return pos.distance_to(Geometry2D.get_closest_point_to_segment(pos, from, to))
	var spine: Vector2 = Vector2.from_angle(flight.heading) * stats.length_ft * 0.36
	var pair: PackedVector2Array = Geometry2D.get_closest_points_between_segments(pos - spine, pos + spine, from, to)
	return pair[0].distance_to(pair[1])


func is_hostile_to(other: Craft) -> bool:
	if other == self or other.faction == faction or other._is_gone:
		return false
	return faction == "player" and other.faction != "neutral" or other.faction == "player" and faction != "neutral" \
		or (faction == "beast" and other.faction == "bandit") or (faction == "bandit" and other.faction == "beast")


func _process(delta: float) -> void:
	protected_time = maxf(protected_time - delta, 0.0)
	if not carried:
		_apply_condition(delta)
		_burn_fuel(delta)
		var move: Vector3 = flight.step(delta, altitude, turn_input + _wobble, climb_input)
		pos += Vector2(move.x, move.y)
		altitude = clampf(altitude + move.z, 0.0, Rules.armstrong_limit)
		velocity = flight.velocity
		vertical_speed = flight.vertical_speed
		_check_rock()
		_check_earth()
		_check_ramming()
	extra_lift = 0.0
	damage.step(delta, flight.speed > stats.top_speed() * Rules.dive_extinguish_speed and flight.pitch < -0.2)
	_trail_smoke(delta)
	if damage.is_lost() and not _is_gone:
		destroy(true)


# Turn broken sections into feelings at the stick.
func _apply_condition(delta: float) -> void:
	var tail: float = damage.average_usefulness("tail")
	var left: float = damage.average_usefulness("left_wing")
	var right: float = damage.average_usefulness("right_wing")
	flight.engine_power = damage.average_usefulness("engine") if fuel > 0.0 else 0.0
	# The weaker wing drops, so it always wants to turn that way, and fighting it is
	# what you lose the strength for.
	flight.turn_power_left = lerpf(0.35, 1.0, right)
	flight.turn_power_right = lerpf(0.35, 1.0, left)
	flight.pull = (left - right) * 0.22
	flight.control = lerpf(0.3, 1.0, tail) * lerpf(0.35, 1.0, roughness)
	_wobble = sin(Time.get_ticks_msec() * 0.006) * (1.0 - tail) * 0.35 if tail < 0.75 else 0.0
	flight.lift = extra_lift
	flight.nod = 0.0
	if damage.has_player and stats.kind != "airship":
		_apply_cripple()
	if stats.kind != "airship" and damage.has_kind("envelope"):
		# A torn balloon climbs less and less, then starts to fall.
		flight.lift -= (1.0 - damage.average_usefulness("envelope")) * 62.0
	burst_time = maxf(burst_time - delta, 0.0)
	flight.boost = 0.0
	flight.hoisted = burst_time > 0.0 and stats.burst_kind == "gas"
	if burst_time > 0.0:
		if stats.burst_kind == "rocket":
			flight.boost = 260.0
			Puff.fire(pos - Vector2.from_angle(flight.heading) * 15.0, altitude, 5.0)
		else:
			flight.lift += Rules.hoist_lift


# Only you ever feel this: enemies are finished at this point.
func _apply_cripple() -> void:
	var left_gone: bool = damage.is_gone("left_wing")
	var right_gone: bool = damage.is_gone("right_wing")
	if left_gone != right_gone:
		var side: float = 1.0 if right_gone else -1.0
		flight.pull = Rules.lost_wing_pull * side
		flight.turn_power_left = 0.6
		flight.turn_power_right = 0.6
	flight.lift -= Rules.lost_wing_sink * (int(left_gone) + int(right_gone))
	if damage.is_gone("tail"):
		var clock: float = Time.get_ticks_msec() * 0.001
		_wobble = (sin(clock * 2.3) + 0.6 * sin(clock * 3.7)) * Rules.lost_tail_wobble * 0.65
		flight.nod = sin(clock * 2.9) * Rules.lost_tail_wobble
	if damage.is_gone("hull"):
		flight.control *= Rules.lost_hull_control
		flight.engine_power *= Rules.lost_hull_control


func _burn_fuel(delta: float) -> void:
	if stats.fuel_seconds <= 0.0 or faction != "player":
		return
	var rate: float = stats.gears[flight.gear] / stats.top_speed()
	if climb_input > 0.0:
		rate *= Rules.fuel_climb_multiplier
	elif climb_input < 0.0:
		rate *= Rules.fuel_dive_multiplier
	var before: float = fuel
	fuel = maxf(fuel - rate * fuel_economy * delta / stats.fuel_seconds, 0.0)
	if before > 0.2 and fuel <= 0.2:
		Game.say("Fuel low. Find a waystation.", Game.BAD)
	if before > 0.0 and fuel <= 0.0:
		Game.say("Out of fuel. You can still glide.", Game.BAD)


# Returns false if this craft cannot, or not yet.
func flip(over_the_top: bool) -> bool:
	if carried or damage.is_crippled() or not flight.start_flip(over_the_top):
		return false
	Sounds.play_at("whoosh", pos, altitude)
	return true


func use_burst() -> void:
	if bursts_left <= 0 or burst_time > 0.0 or flight.is_flipping():
		return
	bursts_left -= 1
	burst_time = 1.1 if stats.burst_kind == "rocket" else TowBalloon.TOW_SECONDS
	if stats.burst_kind != "rocket":
		TowBalloon.attach(self)
	Sounds.play_at("whoosh", pos, altitude)


# Rock hurts, a lot. Skimming the top is a scrape; hitting the side is a wreck.
func _check_rock() -> void:
	if protected_time > 0.0:
		return
	for island in Game.islands:
		var top: float = island.rock_top_at(pos, altitude)
		if top < 0.0:
			continue
		var speed_share: float = clampf(flight.speed / 300.0, 0.5, 1.8)
		var from_above: bool = top - altitude < 45.0
		var strength: float = Rules.island_crash_damage * speed_share * (0.6 if from_above else 1.0)
		if from_above:
			altitude = top + 6.0
			flight.pitch = 0.3
			damage.crash(strength, Vector2(0, 0))
		else:
			var away: Vector2 = (pos - island.pos).normalized()
			damage.crash(strength, (-away).rotated(-flight.heading) * 12.0)
			pos += away * 25.0
			flight.track = away.angle()
			flight.heading = lerp_angle(flight.heading, away.angle(), 0.7)
			flight.speed *= 0.55
		protected_time = Rules.crash_grace_seconds
		airframe.flash = 1.0
		Puff.explosion(pos, altitude, 12.0)
		Sounds.play_at("crash", pos, altitude)
		if faction == "player":
			View.add_shake(0.9)
			Game.say("You hit the island!", Game.BAD)
		return


# The old world at the bottom. Nothing survives flying into it.
func _check_earth() -> void:
	if altitude <= 4.0 and not _is_gone:
		Splat.crater(pos, stats.length_ft)
		destroy()


func _check_ramming() -> void:
	if protected_time > 0.0:
		return
	for other in Game.crafts:
		if other == self or other.carried or other.protected_time > 0.0 or absf(other.altitude - altitude) > half_height() + other.half_height() - 6.0:
			continue
		if other.distance_to_path(pos, pos) > other.radius + radius * 0.6:
			continue
		if faction == other.faction and faction != "player":
			continue  # bandits are allowed to be good at formation flying
		for pair in [[self, other], [other, self]]:
			var one: Craft = pair[0]
			var two: Craft = pair[1]
			var strength: float = Rules.ram_damage
			if "talons" in two.stats.weapons:
				strength = two.stats.gun_damage
			elif "talons" in one.stats.weapons:
				strength *= 0.4
			if one.stats.kind != "airship":
				one.damage.crash(strength, (two.pos - one.pos).rotated(-one.flight.heading))
			one.protected_time = 1.0
			one.airframe.flash = 1.0
			one.last_attacker = two
		Puff.explosion((pos + other.pos) * 0.5, altitude, 8.0)
		Sounds.play_at("crash", pos, altitude)
		if faction == "player" or other.faction == "player":
			View.add_shake(0.6)
		return


func take_hit(amount: float, at: Vector2, from_altitude: float, attacker: Craft) -> void:
	if protected_time > 0.0 and faction == "player":
		return
	if is_instance_valid(attacker):
		last_attacker = attacker
	if stats.kind == "airship" and from_altitude - altitude < Rules.plunging_fire_height:
		amount *= Rules.armour_from_level  # the belly and flanks are plated; the top is only cloth
	damage.hit(amount, (at - pos).rotated(-flight.heading))
	airframe.flash = 1.0
	Sounds.play_at("hit", pos, altitude)
	if faction == "player":
		View.add_shake(0.16)


func _trail_smoke(delta: float) -> void:
	_smoke_clock += delta
	if _smoke_clock < 0.07:
		return
	_smoke_clock = 0.0
	for section in damage.sections:
		var state: int = DamageModel.condition(section)
		if state < DamageModel.SMOKING:
			continue
		var at: Vector2 = pos + section["offset"].rotated(flight.heading)
		if state == DamageModel.ON_FIRE:
			Puff.fire(at, altitude)
			Puff.smoke(at, altitude, 1.0)
		elif randf() < 0.7:
			Puff.smoke(at, altitude, 0.45 if state == DamageModel.SMOKING else 0.85, 3.5)


# Without the pilot aboard, whoever was flying it is thrown clear and falls.
func destroy(with_pilot: bool = false) -> void:
	if _is_gone:
		return
	pilot_aboard = with_pilot
	_is_gone = true
	Game.crafts.erase(self)  # at once, so nobody shoots at, rams or steals a wreck
	Game.sky.replay.note_loss(self)
	lost.emit(self)
	var wreck := Wreck.new()
	wreck.setup_from(self)
	Game.sky.add_child(wreck)
	Puff.explosion(pos, altitude, clampf(stats.length_ft * 0.5, 14.0, 60.0))
	Sounds.play_at("explosion", pos, altitude)
	queue_free()


func sync_view() -> void:
	super()
	airframe.rotation = flight.heading
	airframe.bank = flight.bank
	airframe.pitch = flight.pitch + flight.flip_angle
	airframe.flip_roll = flight.flip_roll
	airframe.throttle = flight.engine_power
	airframe.view_tilt = (pos - View.cam_pos) * (View.scale_at(altitude) / View.camera_height)
	if stats.kind == "balloon":
		# From straight above a balloon hides its own basket and could be a parasol.
		# Lean the picture so the basket hangs into view.
		airframe.view_tilt += Vector2(0.0, -balloon_lean)
	if stats.model == "bird":
		airframe.flap_amount = sin(Time.get_ticks_msec() * 0.011 + get_instance_id() % 7) * (3.0 if climb_input < 0.0 else 9.0)
	# A craft well above you goes see-through instead of blotting out the fight.
	modulate.a = 1.0 if faction == "player" else clampf(1.0 - (altitude - View.cam_alt - 230.0) / 200.0, 0.0, 1.0)
