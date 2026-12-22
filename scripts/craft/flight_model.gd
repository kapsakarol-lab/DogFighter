class_name FlightModel
extends RefCounted
# How a craft moves. Player and enemies share this exact code; only the hands
# on the stick differ.
#
# The big idea is that HEIGHT AND SPEED ARE THE SAME CURRENCY. Diving turns
# height into speed. Pulling up turns speed back into height, quickly and
# steeply, until the speed is spent. After that you are left with the engine's
# own slow climb. So whoever is higher holds the money, and whoever overshoots
# has spent it. That exchange is what makes a chase feel like cat and mouse.

var stats: CraftStats
var heading: float = 0.0  # where the nose points
var track: float = 0.0  # where the craft is actually going; lags the nose, so hard turns slide
var bank: float = 0.0  # -1..1, smoothed roll
var pitch: float = 0.0  # radians, up is positive
var speed: float = 0.0
var gear: int = 0
var stalled: bool = false
var turn_rate_now: float = 0.0
var vertical_speed: float = 0.0
var velocity: Vector2 = Vector2.ZERO
var _flip_age: float = -1.0  # below 0 = not flipping
var _flip_up: float = -1.0
var _flip_speed: float = 0.0

# Set each frame by the craft: 1 = healthy. Damage, cold and upgrades act here.
var engine_power: float = 1.0
var turn_power_left: float = 1.0
var turn_power_right: float = 1.0
var control: float = 1.0
var pull: float = 0.0  # a broken wing drags you to one side
var nod: float = 0.0  # -1..1, the nose heaving by itself with the tail shot away
var lift: float = 0.0  # ft/s of free climb: vents, tow balloons, holed envelopes (negative)
var boost: float = 0.0  # extra ft/s^2 from a rocket
var flip_angle: float = 0.0  # how far through a flip the nose has gone, for drawing only
var flip_roll: float = 0.0  # and how far it has rolled back upright
var flip_rest: float = 0.0  # seconds until it can flip again
var hoisted: bool = false  # hanging by the tail from a tow balloon
var motor: float = 0.0  # balloons and gliders only: propeller speed fitted as an upgrade


func _init(craft_stats: CraftStats) -> void:
	stats = craft_stats
	gear = stats.gears.size() - 1
	speed = stats.gears[maxi(gear - 1, 0)]


func shift_gear(step: int) -> void:
	gear = clampi(gear + step, 0, stats.gears.size() - 1)


# Moves one frame and returns the change as (x, y, altitude).
func step(delta: float, altitude: float, turn_input: float, climb_input: float) -> Vector3:
	flip_rest = maxf(flip_rest - delta, 0.0)
	if is_flipping():
		_flip(delta)
		return Vector3(velocity.x, velocity.y, vertical_speed) * delta
	if hoisted:
		_hang(delta, turn_input)
		return Vector3(velocity.x, velocity.y, vertical_speed) * delta
	climb_input = clampf(climb_input + nod, -1.0, 1.0)
	match stats.kind:
		"balloon":
			_fly_balloon(delta, altitude, turn_input, climb_input)
		"airship":
			_fly_airship(delta, altitude, turn_input, climb_input)
		_:
			_fly_wing(delta, altitude, turn_input, climb_input)
	return Vector3(velocity.x, velocity.y, vertical_speed) * delta


func _fly_wing(delta: float, altitude: float, turn_input: float, climb_input: float) -> void:
	var air: float = Rules.climb_left(altitude, stats.ceiling)
	_turn(delta, turn_input)

	# 1. What pitch is the pilot allowed right now?
	var throttle: float = stats.gears[gear] / stats.top_speed()
	var honest_climb: float = stats.climb_fps * air * throttle * engine_power
	if stats.kind == "glider":
		honest_climb = stats.climb_fps  # negative: it always sinks
	elif engine_power < 0.15:
		honest_climb = -14.0  # dead engine: a poor glider
	var sustained: float = clampf(honest_climb / maxf(speed, 60.0), -0.4, 0.4)
	var spare_speed: float = smoothstep(stats.climb_speed(), stats.climb_speed() * 1.5, speed)
	var wanted: float = minf(sustained, 0.0)
	if climb_input > 0.0:
		wanted = lerpf(wanted, lerpf(sustained, sin(deg_to_rad(stats.zoom_angle_deg)), spare_speed), climb_input)
	elif climb_input < 0.0:
		wanted = lerpf(wanted, -sin(deg_to_rad(stats.dive_angle_deg)), -climb_input)

	# 2. Too slow to fly at all? The nose drops whether you like it or not.
	if speed < stats.stall_speed:
		stalled = true
	elif speed > stats.stall_speed * 1.3:
		stalled = false
	if stalled:
		wanted = -sin(deg_to_rad(Rules.stall_recovery_pitch_deg))
	pitch = lerpf(pitch, asin(clampf(wanted, -0.95, 0.95)), 1.0 - exp(-Rules.pitch_response * control * delta))

	# 3. Engine and drag pull speed toward the throttle setting.
	var thin: float = 1.0 - Rules.thin_air_engine_loss * clampf(altitude / stats.ceiling, 0.0, 1.0)
	var target: float = stats.gears[gear] * thin * lerpf(0.45, 1.0, engine_power)
	if stats.kind == "glider":
		target = maxf(stats.gears[0], motor)
	if speed < target:
		# In a steep climb the engine is already busy holding the honest climb, so
		# the rest of the height has to be paid for out of speed.
		var zooming: float = smoothstep(0.0, 0.06, sin(pitch) - maxf(sustained, 0.0))
		speed += stats.engine_accel * engine_power * lerpf(1.0, Rules.engine_help_in_zoom, zooming) * clampf((target - speed) / (stats.top_speed() * 0.22), 0.0, 1.0) * delta
	else:
		speed -= (speed - target) * Rules.overspeed_decay * delta
	speed += boost * delta

	# 4. Gravity. Climbing only charges for what the engine cannot carry by itself.
	var slope: float = sin(pitch)
	if slope > 0.0:
		speed -= Rules.gravity * maxf(slope - maxf(sustained, 0.0), 0.0) * delta
	else:
		speed -= Rules.gravity * (slope - minf(sustained, 0.0)) * delta
	speed -= speed * stats.turn_drag * bank * bank * delta
	speed = clampf(speed, 25.0, stats.top_speed() * Rules.dive_speed_limit)

	velocity = Vector2.from_angle(track) * speed * cos(pitch)
	vertical_speed = speed * slope + lift - (22.0 if stalled else 0.0)


func _turn(delta: float, turn_input: float) -> void:
	var power: float = turn_power_right if turn_input > 0.0 else turn_power_left
	var wanted_bank: float = clampf(turn_input * power + pull, -1.0, 1.0)
	bank = lerpf(bank, wanted_bank, 1.0 - exp(-stats.roll_response * control * delta))
	# Fast craft turn wide. This one line is the "agility_speed" dial.
	var ratio: float = speed / stats.agility_speed
	turn_rate_now = deg_to_rad(stats.turn_rate_deg) * bank / (1.0 + ratio * ratio)
	if stalled:
		turn_rate_now *= 0.35
	heading = wrapf(heading + turn_rate_now * delta, -PI, PI)
	track = lerp_angle(track, heading, 1.0 - exp(-stats.grip * delta))


# No wings, no throttle: it goes where the wind goes and only chooses its height.
func _fly_balloon(delta: float, altitude: float, turn_input: float, climb_input: float) -> void:
	var air: float = Rules.climb_left(altitude, stats.ceiling)
	var wanted: float = 0.0
	if climb_input > 0.0:
		wanted = stats.climb_fps * air * climb_input
	elif climb_input < 0.0:
		wanted = stats.climb_fps * 0.55 * climb_input  # it cannot dive out of trouble
	vertical_speed = lerpf(vertical_speed, wanted + lift, 1.0 - exp(-1.1 * delta))
	heading = wrapf(heading + deg_to_rad(stats.turn_rate_deg) * turn_input * control * delta, -PI, PI)
	bank = lerpf(bank, turn_input * 0.4, 1.0 - exp(-2.0 * delta))
	pitch = 0.0
	var drift: Vector2 = Rules.wind_at(altitude) + Vector2.from_angle(heading) * motor * engine_power
	velocity = velocity.lerp(drift, 1.0 - exp(-stats.grip * delta))
	speed = velocity.length()
	track = velocity.angle()


func is_flipping() -> bool:
	return _flip_age >= 0.0


func can_flip() -> bool:
	return stats.flip_seconds > 0.0 and flip_rest <= 0.0 and not is_flipping() and not hoisted and not stalled


# Head over heels: half a loop, then a roll upright, and you are going back the
# way you came. Nose over drops you under whoever is behind. Over the top costs
# speed instead, and needs enough of it.
func start_flip(over_the_top: bool) -> bool:
	if not can_flip():
		return false
	_flip_up = 1.0 if over_the_top and speed > climb_speed_needed() else -1.0
	_flip_age = 0.0
	_flip_speed = speed
	return true


func climb_speed_needed() -> float:
	return maxf(stats.climb_speed(), stats.stall_speed * 1.4)


func _flip(delta: float) -> void:
	_flip_age += delta
	var share: float = minf(_flip_age / stats.flip_seconds, 1.0)
	var angle: float = PI * share
	velocity = Vector2.from_angle(track) * _flip_speed * cos(angle)
	vertical_speed = _flip_up * Rules.flip_height * PI / (2.0 * stats.flip_seconds) * sin(angle)
	flip_angle = _flip_up * angle
	flip_roll = PI * smoothstep(1.0 - Rules.flip_roll_share, 1.0, share)
	pitch = lerpf(pitch, 0.0, 1.0 - exp(-6.0 * delta))
	bank = lerpf(bank, 0.0, 1.0 - exp(-6.0 * delta))
	if share < 1.0:
		return
	# Upside down and backwards, rolled over, is simply the other way round, so
	# the picture does not jump when the flip hands back to normal flying.
	heading = wrapf(heading + PI, -PI, PI)
	track = wrapf(track + PI, -PI, PI)
	flip_angle = 0.0
	flip_roll = 0.0
	_flip_age = -1.0
	flip_rest = Rules.flip_rest_seconds
	# Height and speed are one currency here too.
	var energy: float = _flip_speed * _flip_speed - 2.0 * Rules.gravity * Rules.flip_height * _flip_up
	speed = maxf(sqrt(maxf(energy, 0.0)) * Rules.flip_speed_kept, stats.stall_speed * 1.1)
	velocity = Vector2.from_angle(track) * speed


# On the tow balloon: nose down, tail up, no wings to steer with. Like the hot air
# balloon it goes where it was already going. You can only swing the nose round
# to choose which way you will dive off when it lets go.
func _hang(delta: float, turn_input: float) -> void:
	velocity *= exp(-Rules.hoist_drag * delta)
	vertical_speed = lerpf(vertical_speed, lift, 1.0 - exp(-2.2 * delta))
	heading = wrapf(heading + deg_to_rad(Rules.hoist_swing_deg) * turn_input * delta, -PI, PI)
	bank = lerpf(bank, 0.0, 1.0 - exp(-3.0 * delta))
	pitch = lerpf(pitch, -deg_to_rad(Rules.hoist_nose_down_deg), 1.0 - exp(-4.0 * delta))
	speed = maxf(velocity.length(), stats.stall_speed * 1.35)  # enough to fly away on
	track = velocity.angle()
	stalled = false


func _fly_airship(delta: float, altitude: float, turn_input: float, climb_input: float) -> void:
	heading = wrapf(heading + deg_to_rad(stats.turn_rate_deg) * turn_input * delta, -PI, PI)
	track = heading
	speed = move_toward(speed, stats.gears[gear] * lerpf(0.3, 1.0, engine_power), stats.engine_accel * delta)
	var wanted: float = stats.climb_fps * climb_input * Rules.climb_left(altitude, stats.ceiling)
	vertical_speed = lerpf(vertical_speed, wanted + lift, 1.0 - exp(-0.6 * delta))
	pitch = lerpf(pitch, clampf(vertical_speed / 160.0, -0.15, 0.15), 1.0 - exp(-delta))
	velocity = Vector2.from_angle(track) * speed
