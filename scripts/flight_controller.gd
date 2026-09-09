extends RefCounted
class_name FlightController

# Shared flight physics for any craft — player or enemy. Owns velocity,
# altitude, band, and throttle gear; the owning node just feeds turn/climb
# input each frame (from the keyboard for the player, from AI decisions for
# an enemy) and reads back state. Pulled out of player.gd so enemies — which
# are aircraft too — fly under the exact same momentum/climb/turn model
# instead of a hand-copied duplicate that would drift every time either one
# gets tuned.
#
# This is exactly player.gd's old physics functions, unchanged in substance,
# just parameterized on turn_input/climb_input instead of reading Input
# directly, and writing to `craft.position`/`craft.rotation` instead of self.

var stats: CraftStats
var craft: Node2D  # the owning node — this controller reads/writes its position and rotation

var velocity: Vector2 = Vector2.ZERO
var altitude: float = 0.0
var current_band: int = 0
var throttle_gear: int = 1
var _dive_hold_time: float = 0.0


func _init(owning_craft: Node2D, craft_stats: CraftStats) -> void:
	craft = owning_craft
	stats = craft_stats
	altitude = stats.starting_altitude
	current_band = Bands.get_band(altitude)


func shift_gear_up() -> void:
	throttle_gear = min(throttle_gear + 1, stats.throttle_speeds.size() - 1)


func shift_gear_down() -> void:
	throttle_gear = max(throttle_gear - 1, 0)


# Public hook for anything that should shove the craft around — a collision,
# a wind gust, a future explosion. Engine thrust and drag only ever push on
# velocity through this same channel, so nothing needs special-casing later.
func apply_impulse(force: Vector2) -> void:
	velocity += force


func physics_process(delta: float, turn_input: float, climb_input: float) -> void:
	_handle_banking(delta, turn_input)
	_realign_velocity(delta)
	_apply_engine_thrust(delta)
	_handle_altitude(delta, climb_input)
	_apply_drag(delta, turn_input)
	craft.position += velocity * delta
	current_band = Bands.get_band(altitude)


func _handle_banking(delta: float, turn_input: float) -> void:
	craft.rotation += deg_to_rad(stats.turn_rate_deg) * turn_input * delta


# The plane can't sustain flying opposite to where its nose points, absent an
# external shove (apply_impulse) or — eventually — tail/wing damage reducing
# this rate toward zero. Only ever bends velocity's DIRECTION, never its
# magnitude. The rate itself drops as speed climbs past agility_reference_speed,
# so fighting momentum gets harder the faster you're going (wider effective
# turn radius at speed) — this never touches turn_rate_deg, only how fast the
# actual momentum follows the nose.
func _realign_velocity(delta: float) -> void:
	if velocity.length() < 0.01:
		return
	var speed_factor: float = 1.0 / (1.0 + velocity.length() / stats.agility_reference_speed)
	var effective_rate: float = stats.velocity_realign_rate * speed_factor
	var current_angle: float = velocity.angle()
	var max_step: float = deg_to_rad(effective_rate) * delta
	var new_angle: float = rotate_toward(current_angle, craft.rotation, max_step)
	velocity = Vector2.RIGHT.rotated(new_angle) * velocity.length()


func _handle_altitude(delta: float, climb_input: float) -> void:
	if climb_input >= 0.0:
		_dive_hold_time = 0.0  # not diving (climbing or idle) — reset the ramp
	if climb_input == 0.0:
		return
	# Altitude has no 2D screen direction — it's a separate float, not a spot
	# on the map (CLAUDE.md). So the energy trade acts on current speed
	# directly, whatever direction the craft happens to be flying in.
	var speed := velocity.length()
	var direction := velocity.normalized()
	if climb_input > 0.0:
		# Climbing redirects existing forward momentum through climb_angle_deg
		# rather than an independent flat debuff — see craft_stats.gd. climb
		# rate is re-derived fresh from CURRENT speed every frame (not a
		# compounding loss); the horizontal loss uses (1 - cos(theta)) as a
		# drag-like decay constant, same mathematical form as _apply_drag,
		# just only active while climbing — that's what keeps it stable.
		var climb_angle: float = deg_to_rad(stats.climb_angle_deg)
		var climb_rate_fps: float = Bands.pixels_to_feet(speed) * sin(climb_angle)
		altitude += climb_rate_fps * delta
		var horizontal_decay: float = 1.0 - cos(climb_angle)
		speed -= speed * horizontal_decay * delta
	else:
		altitude = max(altitude - stats.dive_rate * delta, 0.0)
		_dive_hold_time += delta
		# Exponential ramp: the gain rate multiplies by dive_gain_growth_rate
		# every second held diving, so a quick tap barely does anything but a
		# sustained dive builds up fast.
		var current_gain_rate: float = stats.dive_speed_gain * pow(stats.dive_gain_growth_rate, _dive_hold_time)
		var top_gear_speed: float = stats.throttle_speeds[stats.throttle_speeds.size() - 1]
		var dive_ceiling := top_gear_speed * stats.dive_max_speed_multiplier
		speed = min(speed + current_gain_rate * delta, dive_ceiling)
	velocity = direction * speed


func _apply_engine_thrust(delta: float) -> void:
	# Engine only ever pushes forward, and only while under the current
	# gear's target — no reverse thrust. Gated on total speed, not the
	# component along the current heading (banking shouldn't inject free
	# energy — see the git history on this one, it was a real bug once).
	var forward := Vector2.RIGHT.rotated(craft.rotation)
	var target_speed: float = stats.throttle_speeds[throttle_gear]
	if velocity.length() < target_speed:
		velocity += forward * stats.engine_accel * delta


func _apply_drag(delta: float, turn_input: float) -> void:
	# Banking costs extra drag — full deflection adds turn_drag on top of
	# the ambient drag; no input adds none.
	var current_drag: float = stats.drag + stats.turn_drag * abs(turn_input)
	velocity -= velocity * current_drag * delta
