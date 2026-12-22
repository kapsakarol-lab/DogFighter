class_name AiPilot
extends Node
# An enemy pilot. It only moves the same stick the player has, so it obeys the
# same energy rules: it has to climb to earn a dive, and it can overshoot.
#
#   PATROL  nobody around
#   PERCH   not my turn: circle above the target and bank some height
#   ATTACK  my turn: point the guns where the target will be
#   EXTEND  just made a pass: run straight and climb, then come back
#   EVADE   someone is on my tail: break, jink, change height
#   FLEE    badly hurt: dive for home

enum { PATROL, PERCH, ATTACK, EXTEND, EVADE, FLEE }
const STATE_NAMES: Array[String] = ["patrol", "perch", "attack", "extend", "evade", "flee"]

@export var skill: float = 0.5  ## 0..1. Better pilots aim tighter, notice you sooner and use height more.
@export var perch_height: float = 230.0
@export var perch_distance: float = 620.0
@export var notice_range: float = 2600.0
@export var fire_range: float = 520.0
@export var break_distance: float = 150.0

@export var flips: bool = false  ## Flips over when chased. Off for every enemy so far: this is your trick.

var craft: Craft
var state: int = PATROL
var leader: Craft = null  # wingmen follow someone when there is nobody to fight
var has_turn: bool = false  # the Director hands out attack turns so you are never mobbed
var _state_time: float = 0.0
var _jink: float = 1.0
var _jink_climb: float = 0.0
var _jink_clock: float = 0.0
var _burst_clock: float = 0.0
var _side: float = 1.0
var _wander: float = 0.0


func _ready() -> void:
	craft = get_parent()
	process_priority = -10
	_side = [-1.0, 1.0].pick_random()
	_wander = randf() * TAU


func _go(new_state: int) -> void:
	if state != new_state:
		state = new_state
		_state_time = 0.0


func _process(delta: float) -> void:
	_state_time += delta
	craft.arms.trigger = false
	var target: Craft = _pick_target()
	_choose_state(target)
	match state:
		PATROL:
			if is_instance_valid(leader):
				_steer(leader.pos + leader.velocity * 1.5 + Vector2(-60, 90).rotated(leader.flight.heading), leader.altitude + 60.0)
				craft.flight.gear = craft.stats.gears.size() - 1 if craft.pos.distance_to(leader.pos) > 160.0 else 1
				_avoid_rock()
				return
			_wander += delta * 0.12 * _side
			_steer(craft.pos + Vector2.from_angle(_wander) * 500.0, craft.altitude, 0.5)
			craft.flight.gear = 1
		PERCH:
			var around: Vector2 = (craft.pos - target.pos).normalized().rotated(0.55 * _side) * perch_distance
			_steer(target.pos + target.velocity * 0.8 + around, target.altitude + perch_height * (0.5 + skill))
			craft.flight.gear = craft.stats.gears.size() - 1
		ATTACK:
			_attack(target, delta)
		EXTEND:
			_steer(craft.pos + Vector2.from_angle(craft.flight.heading) * 600.0, craft.altitude + 260.0)
		EVADE:
			_evade(delta)
		FLEE:
			_steer(craft.pos + (craft.pos - target.pos).normalized() * 900.0, craft.altitude - 350.0)
			craft.flight.gear = craft.stats.gears.size() - 1
	_avoid_rock()


func _pick_target() -> Craft:
	var best: Craft = null
	var best_distance: float = notice_range
	for other in Game.crafts:
		if craft.is_hostile_to(other):
			# Everyone would rather have you than a passing bird.
			var distance: float = craft.distance_3d(other) * (1.0 if other.faction == "player" else 1.8)
			if distance < best_distance:
				best_distance = distance
				best = other
	return best


func _choose_state(target: Craft) -> void:
	if target == null:
		_go(PATROL)
		return
	if state == FLEE:
		if _state_time > 9.0 and craft.damage.average_usefulness("engine") > 0.2:
			_go(PERCH)  # got away, thought better of it
		return
	if craft.notoriety < 4 and craft.faction == "bandit" and _state_time > 4.0 and (craft.damage.total_left() < 0.4 or craft.damage.average_usefulness("engine") < 0.2):
		_go(FLEE)
		return
	if state == EVADE:
		if _state_time > 1.5 + skill * 1.6:
			_go(EXTEND if randf() < skill else PERCH)
		return
	if _is_being_chased(target) and _state_time > 0.5 and randf() < 0.02 + skill * 0.06:
		if flips and craft.flip(false):
			_go(ATTACK)
			return
		_jink_clock = 0.0
		_go(EVADE)
		return
	if state == EXTEND:
		if _state_time > 1.6 + skill:
			_go(ATTACK if has_turn else PERCH)
		return
	_go(ATTACK if has_turn else PERCH)


func _is_being_chased(target: Craft) -> bool:
	var gap: Vector2 = craft.pos - target.pos
	return gap.length() < 560.0 and absf(Vector2.from_angle(target.flight.heading).angle_to(gap)) < 0.32 \
		and absf(target.altitude - craft.altitude) < 190.0


func _attack(target: Craft, delta: float) -> void:
	var distance: float = craft.pos.distance_to(target.pos)
	var answer: Dictionary = Combat.solve(craft, craft.flight.pitch, target, Rules.level_window)
	var melee: bool = "talons" in craft.stats.weapons
	var swivel: bool = "turret2" in craft.stats.weapons
	if swivel:  # a gunship wants to sit alongside, not point at you
		var beside: Vector2 = (craft.pos - target.pos).normalized().rotated(0.7 * _side) * 260.0
		_steer(target.pos + beside, target.altitude)
	else:
		# Tip the nose so the gun line passes through the target's height.
		_steer(answer["lead"], answer["altitude"], 1.0, distance)
	# Better pilots throttle back instead of sailing past.
	var closing: float = craft.flight.speed - target.flight.speed
	var top: int = craft.stats.gears.size() - 1
	craft.flight.gear = maxi(top - 2, 0) if skill > 0.6 and distance < 260.0 and closing > 40.0 else top
	if distance < break_distance and not melee and not swivel:
		_go(EXTEND)
		return
	if melee:
		if distance < 40.0:
			_go(EXTEND)
		return
	var nose: Vector2 = Vector2.from_angle(craft.flight.heading)
	if swivel:
		nose = (answer["lead"] - craft.pos).normalized()
		craft.arms.aim_direction = nose.rotated(randf_range(-0.09, 0.09))
	_burst_clock -= delta
	if _burst_clock < -(0.45 + skill * 0.5):  # fire in bursts, then pause
		_burst_clock = randf_range(0.5, 1.3) * (1.5 - skill)
	var lined_up: bool = absf(nose.angle_to(answer["lead"] - craft.pos)) < lerpf(0.2, 0.09, skill)
	var level: bool = answer["level"] or (swivel and absf(target.altitude - craft.altitude) < Rules.turret_vertical_window)
	craft.arms.trigger = _burst_clock <= 0.0 and lined_up and level and distance < fire_range


func _evade(delta: float) -> void:
	_jink_clock -= delta
	if _jink_clock <= 0.0:
		_jink_clock = randf_range(0.7, 1.5)
		_jink = -_jink
		# Up if there is speed to spend, down if not. That choice is the duel.
		_jink_climb = 1.0 if craft.flight.speed > craft.stats.climb_speed() * 1.5 else -1.0
		if randf() > skill:
			_jink_climb *= randf_range(-1.0, 0.6)
	craft.turn_input = _jink
	craft.climb_input = _jink_climb
	craft.flight.gear = craft.stats.gears.size() - 1


# Turn toward a spot and tilt toward a height.
func _steer(spot: Vector2, height: float, firmness: float = 1.0, distance: float = -1.0) -> void:
	var error: float = angle_difference(craft.flight.heading, (spot - craft.pos).angle())
	craft.turn_input = clampf(error * 3.2, -1.0, 1.0) * firmness
	var gap: float = height - craft.altitude
	var run: float = distance if distance > 0.0 else 420.0
	var slope: float = sin(atan2(gap, maxf(run, 90.0)))
	var limit: float = sin(deg_to_rad(craft.stats.zoom_angle_deg if slope > 0.0 else craft.stats.dive_angle_deg))
	craft.climb_input = clampf(slope / maxf(limit, 0.05), -1.0, 1.0) * firmness


func _avoid_rock() -> void:
	if craft.altitude + craft.vertical_speed * 2.5 < 220.0:  # the ground
		craft.climb_input = 1.0
	for look in [0.5, 1.1, 1.8]:
		var ahead: Vector2 = craft.pos + craft.velocity * look
		var height: float = craft.altitude + craft.vertical_speed * look
		for island in Game.islands:
			var top: float = island.rock_top_at(ahead, height - 20.0)
			if top < 0.0:
				continue
			var side: float = signf(Vector2.from_angle(craft.flight.heading).cross(island.pos - craft.pos))
			craft.turn_input = -side
			craft.climb_input = 1.0 if top - craft.altitude < 160.0 else 0.0
			craft.arms.trigger = false
			return
