extends Node2D

# Step 1/2 vertical slice: forward-only flight, bank to turn, discrete throttle,
# altitude as an energy trade against speed. No weapons yet — see docs/game-design-master.md §21.

@export var craft_id: String = "red_baron"  # which row of craft_stats_path this craft loads — overridden by GameState if the select menu was used
@export var craft_stats_path: String = "res://data/craft_stats.csv"  # the spreadsheet of craft feel values
@export var bullet_scene_path: String = "res://scenes/bullet.tscn"
@export var bullet_speed_margin: float = 1.0  # stopgap: bullets fly this much faster than the fastest craft in the sheet — see craft_stats_loader.gd note; a per-weapon speed belongs here later

var stats: CraftStats  # loaded from the CSV in _ready — see craft_stats.gd / craft_stats_loader.gd
var bullet_speed: float = 0.0  # computed once in _ready — fastest craft's top speed + bullet_speed_margin

var throttle_gear: int = 1  # index into stats.throttle_speeds; not persisted, it's runtime state
var velocity: Vector2 = Vector2.ZERO  # actual momentum — this is what moves the plane, not the gear
var altitude: float = 0.0  # plain float per CLAUDE.md — not encoded in physics layers
var current_band: int = 0  # from the shared Bands singleton — public so future weapon/engagement checks can read it
var _turn_input: float = 0.0  # -1..1, read fresh each physics frame; shared by banking and turn drag
var _climb_input: float = 0.0  # -1..1, same pattern as _turn_input: S=+1 (climb), W=-1 (dive)
var _dive_hold_time: float = 0.0  # seconds continuously diving; resets the instant you're not diving

@onready var debug_label: Label = $CanvasLayer/DebugLabel


func _ready() -> void:
	add_to_group("player")  # lets other craft (e.g. enemies) find the player without a hand-wired reference
	if GameState.selected_craft_id != "":
		craft_id = GameState.selected_craft_id
	stats = CraftStatsLoader.load_craft(craft_stats_path, craft_id)
	altitude = stats.starting_altitude
	current_band = Bands.get_band(altitude)
	bullet_speed = CraftStatsLoader.get_fastest_top_speed(craft_stats_path) + bullet_speed_margin
	_spawn_visual()


# Craft appearance is a separate scene per craft_id (via stats.visual_scene_path),
# not baked into player.tscn — a craft with a different silhouette or a
# different number of sections just points at a different file, no code change.
func _spawn_visual() -> void:
	var visual_scene: PackedScene = load(stats.visual_scene_path)
	add_child(visual_scene.instantiate())


func _physics_process(delta: float) -> void:
	_read_turn_input()
	_read_climb_input()
	_handle_banking(delta)
	_apply_engine_thrust(delta)
	_handle_altitude(delta)
	_apply_drag(delta)
	position += velocity * delta
	current_band = Bands.get_band(altitude)


func _process(_delta: float) -> void:
	debug_label.text = "Gear %d/%d   Target %.0f px/s   Actual %.0f px/s   Alt %.0f   Band %d" % [
		throttle_gear + 1, stats.throttle_speeds.size(), stats.throttle_speeds[throttle_gear], velocity.length(), altitude, current_band
	]


# Public hook for anything outside this script that should shove the plane
# around — a collision, a wind gust, a future explosion. The engine and drag
# above only ever push on velocity through this same channel, so nothing
# needs special-casing later.
func apply_impulse(force: Vector2) -> void:
	velocity += force


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_fire_nose_gun()


# Fires one bullet from each front corner of the nose square — the two
# corners that DON'T touch the wings (see scenes/craft_visuals/standard_visual.tscn:
# the nose is PackedVector2Array(12,-4, 20,-4, 20,4, 12,4) — (12,-4) and (12,4)
# are the wing-side corners, so (20,-4) and (20,4) are the front pair used here).
func _fire_nose_gun() -> void:
	var bullet_scene: PackedScene = load(bullet_scene_path)
	var nose_corners: Array[Vector2] = [Vector2(20, -4), Vector2(20, 4)]
	for corner in nose_corners:
		var bullet := bullet_scene.instantiate() as Bullet
		bullet.global_position = to_global(corner)
		bullet.rotation = rotation
		bullet.speed = bullet_speed
		bullet.band = current_band
		get_parent().add_child(bullet)


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.physical_keycode == KEY_Q:
		throttle_gear = max(throttle_gear - 1, 0)
	elif event.physical_keycode == KEY_E:
		throttle_gear = min(throttle_gear + 1, stats.throttle_speeds.size() - 1)


func _read_turn_input() -> void:
	_turn_input = 0.0
	if Input.is_physical_key_pressed(KEY_A):
		_turn_input -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		_turn_input += 1.0


func _read_climb_input() -> void:
	# Joystick-style: W (push forward) noses down and dives, S (pull back) climbs.
	_climb_input = 0.0
	if Input.is_physical_key_pressed(KEY_W):
		_climb_input -= 1.0
	if Input.is_physical_key_pressed(KEY_S):
		_climb_input += 1.0


func _handle_banking(delta: float) -> void:
	rotation += deg_to_rad(stats.turn_rate_deg) * _turn_input * delta


func _handle_altitude(delta: float) -> void:
	if _climb_input >= 0.0:
		_dive_hold_time = 0.0  # not diving (climbing or idle) — reset the ramp
	if _climb_input == 0.0:
		return
	# Altitude has no 2D screen direction — it's a separate float, not a spot
	# on the map (CLAUDE.md). So the energy trade acts on your current speed
	# directly, whatever direction you happen to be flying in: climbing dials
	# it down, diving dials it up. Rebuilding via direction * speed (rather
	# than adding a vector) never shoves you into reverse.
	var speed := velocity.length()
	var direction := velocity.normalized()
	if _climb_input > 0.0:
		altitude += stats.climb_rate * delta
		var target_speed: float = stats.throttle_speeds[throttle_gear]
		var climb_floor := target_speed * stats.climb_min_speed_fraction
		speed = max(speed - stats.climb_speed_cost * delta, climb_floor)
	else:
		# TODO (noted, not implemented): the dive still kicks in the instant W
		# is pressed. The intent is a brief "floating" moment first — the nose
		# pitching down before gravity and engine actually take hold — rather
		# than acceleration starting immediately. Needs a short delay/wind-up
		# before _dive_hold_time and the speed gain below start accumulating.
		altitude = max(altitude - stats.dive_rate * delta, 0.0)
		_dive_hold_time += delta
		# Exponential ramp: the gain rate multiplies by dive_gain_growth_rate
		# every second you hold the dive, so a quick tap barely does anything
		# but committing to a sustained dive builds up fast.
		var current_gain_rate: float = stats.dive_speed_gain * pow(stats.dive_gain_growth_rate, _dive_hold_time)
		var top_gear_speed: float = stats.throttle_speeds[stats.throttle_speeds.size() - 1]
		var dive_ceiling := top_gear_speed * stats.dive_max_speed_multiplier
		speed = min(speed + current_gain_rate * delta, dive_ceiling)
	velocity = direction * speed


func _apply_engine_thrust(delta: float) -> void:
	# Engine only ever pushes forward, and only while under the current gear's
	# target — no reverse thrust, so easing off the throttle just lets drag
	# slow you down instead of actively braking.
	#
	# Gate on total speed, not the component along the current nose direction.
	# Banking changes the nose direction without changing existing momentum,
	# so a dot-product gate sees a false "still below target" every time you
	# turn and keeps injecting thrust — inflating total speed instead of
	# redirecting it. Gating on total speed means a turn just costs you
	# whatever drag takes, same as it should.
	var forward := Vector2.RIGHT.rotated(rotation)
	var target_speed: float = stats.throttle_speeds[throttle_gear]
	if velocity.length() < target_speed:
		velocity += forward * stats.engine_accel * delta


func _apply_drag(delta: float) -> void:
	# Banking to generate a turn takes extra lift, which costs extra drag in
	# real flight. Model it as a bonus drag term proportional to how hard
	# you're currently turning — full deflection (|_turn_input| == 1) adds
	# turn_drag on top of the ambient drag; no input adds none.
	var current_drag: float = stats.drag + stats.turn_drag * abs(_turn_input)
	velocity -= velocity * current_drag * delta
