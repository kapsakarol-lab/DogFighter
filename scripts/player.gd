extends Area2D

# Step 1/2 vertical slice: forward-only flight, bank to turn, discrete throttle,
# altitude as an energy trade against speed. No weapons yet — see docs/game-design-master.md §21.
#
# Actual flight physics live in scripts/flight_controller.gd (shared with
# Enemy) — this script's job is reading player input, feeding it to that
# controller, and everything else specific to being the player (the debug
# HUD, the nose gun, dying).

@export var craft_id: String = "red_baron"  # which row of craft_stats_path this craft loads — overridden by GameState if the select menu was used
@export var craft_stats_path: String = "res://data/craft_stats.csv"  # the spreadsheet of craft feel values
@export var bullet_scene_path: String = "res://scenes/bullet.tscn"
@export var bullet_speed_margin: float = 1.0  # stopgap: bullets fly this much faster than the fastest craft in the sheet — see craft_stats_loader.gd note; a per-weapon speed belongs here later
@export var reference_viewport_width: float = 1152.0  # the fixed resolution stats.sprite_screen_fraction is computed against, NOT read live from the actual window — a world/display constant, not per-craft, so it stays here rather than in CraftStats

var stats: CraftStats  # loaded from the CSV in _ready — see craft_stats.gd / craft_stats_loader.gd
var flight: FlightController
var bullet_speed: float = 0.0  # computed once in _ready — fastest craft's top speed + bullet_speed_margin
var hit_points: int = 3  # initialized from stats.hit_points in _ready — same stat column enemies already use, so the player is just another craft with HP

# Mirrored from `flight` each frame so external duck-typed reads
# (enemy.gd, depth_ring.gd, etc. calling .get("altitude") / .get("current_band"))
# keep working unchanged — those scripts don't need to know flight physics
# moved into a separate object.
var throttle_gear: int = 1
var velocity: Vector2 = Vector2.ZERO
var altitude: float = 0.0
var current_band: int = 0

var _turn_input: float = 0.0  # -1..1, read fresh each physics frame; shared by banking and turn drag
var _climb_input: float = 0.0  # -1..1, same pattern as _turn_input: S=+1 (climb), W=-1 (dive)

@onready var debug_label: Label = $CanvasLayer/DebugLabel
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var depth_ring: DepthRing = $DepthRing
@onready var hp_label: Label = $HPLabel


func _ready() -> void:
	add_to_group("player")  # lets other craft (e.g. enemies) find the player without a hand-wired reference
	if GameState.selected_craft_id != "":
		craft_id = GameState.selected_craft_id
	stats = CraftStatsLoader.load_craft(craft_stats_path, craft_id)
	hit_points = stats.hit_points
	flight = FlightController.new(self, stats)
	altitude = flight.altitude
	current_band = flight.current_band
	bullet_speed = CraftStatsLoader.get_fastest_top_speed(craft_stats_path) + bullet_speed_margin
	area_entered.connect(_on_area_entered)
	_spawn_visual()  # also sets the collision shape's radius and scales the depth ring to match
	hp_label.top_level = true  # follow position only, never rotate — same reasoning as enemy.gd's nose/tail labels


# Craft appearance is a separate scene per craft_id (via stats.visual_scene_path),
# not baked into player.tscn — a craft with a different silhouette or a
# different number of sections just points at a different file, no code change.
#
# Sized to sprite_screen_fraction of reference_viewport_width (§17) by scaling
# the visual up or down from its own raw geometry (stats.sprite_unscaled_width).
#
# Deliberately computed against a FIXED reference width, not the actual live
# viewport size. Nothing else in the game (grid spacing, throttle speeds,
# bullet/enemy sizes) scales with window size, so if this used the real
# viewport, the ship's absolute pixel size would drift with whatever window
# you happen to be running in — tiny at a small window, oversized relative to
# everything else at fullscreen. Pinning to a fixed reference keeps the ship
# a constant size like everything else; only actually changing on
# reference_viewport_width or sprite_screen_fraction, not on window resizing.
# Making the WHOLE game scale with window size instead is a much bigger,
# separate undertaking — not done here.
#
# Only the visual is scaled here, not the whole Player node — Player's own
# scale would also scale Camera2D as its child, which would zoom the whole
# world instead of just resizing the ship. The hitbox and depth ring are
# scaled by the same factor separately so nothing ends up visually mismatched.
func _spawn_visual() -> void:
	var visual_scene: PackedScene = load(stats.visual_scene_path)
	var visual_instance: Node2D = visual_scene.instantiate()
	var target_width: float = reference_viewport_width * stats.sprite_screen_fraction
	var scale_factor: float = target_width / stats.sprite_unscaled_width
	visual_instance.scale = Vector2(scale_factor, scale_factor)
	add_child(visual_instance)
	(collision_shape.shape as CircleShape2D).radius = stats.hitbox_radius * scale_factor
	depth_ring.min_radius *= scale_factor
	depth_ring.max_radius *= scale_factor
	depth_ring.streak_length *= scale_factor


func _physics_process(delta: float) -> void:
	_read_turn_input()
	_read_climb_input()
	flight.physics_process(delta, _turn_input, _climb_input)
	velocity = flight.velocity
	altitude = flight.altitude
	current_band = flight.current_band
	throttle_gear = flight.throttle_gear
	_check_bullet_collisions()


func _process(_delta: float) -> void:
	var speed_fps: float = Bands.pixels_to_feet(velocity.length())
	var pos_ft: Vector2 = Vector2(Bands.pixels_to_feet(global_position.x), Bands.pixels_to_feet(global_position.y))
	debug_label.text = "Gear %d/%d   Target %.0f px/s   Actual %.0f px/s (%.1f ft/s)   Alt %.0f   Band %d   Pos (%.0f, %.0f) px   Pos (%.1f, %.1f) ft" % [
		throttle_gear + 1, stats.throttle_speeds.size(), stats.throttle_speeds[throttle_gear], velocity.length(), speed_fps, altitude, current_band, global_position.x, global_position.y, pos_ft.x, pos_ft.y
	]
	hp_label.text = str(hit_points)
	hp_label.global_position = global_position + Vector2(0, -40)


func apply_impulse(force: Vector2) -> void:
	flight.apply_impulse(force)


# Same band-matching rule as bullet-vs-enemy hits: 2D overlap alone doesn't
# mean contact if the two craft are in different bands — they're passing
# through different slices of sky that only happen to project to the same
# screen position. Band stays a plain int comparison, not a physics layer.
# Bullets are handled separately by _check_bullet_collisions, not here.
func _on_area_entered(area: Area2D) -> void:
	if area is Enemy:
		var enemy := area as Enemy
		if enemy.current_band == current_band:
			_take_hit()
	elif area is Island:
		var island := area as Island
		if island.current_band == current_band:
			# Placeholder so contact is at least visible while the real
			# consequence (damage? bounce? landing?) is still undecided.
			print("Player touched island at band %d" % island.current_band)


# Same reasoning as enemy.gd's _check_bullet_collisions: a bullet is the
# fastest, thinnest thing in the game, so relying on the area_entered signal
# risked exactly what got reported — a bullet passing clean through a target
# at a matching band without the engine's discrete broadphase ever catching
# the overlap. Checked every frame by actual distance instead.
func _check_bullet_collisions() -> void:
	for node in get_tree().get_nodes_in_group("bullets"):
		var bullet := node as Bullet
		if bullet.faction != "enemy" or bullet.band != current_band:
			continue
		var combined_radius: float = (collision_shape.shape as CircleShape2D).radius + bullet.collision_radius
		if global_position.distance_to(bullet.global_position) <= combined_radius:
			bullet.queue_free()
			_take_hit()
			break  # this bullet is consumed — no need to keep scanning for it


# Same rule as enemy.gd's _take_hit: any same-band contact costs 1 HP,
# whether it's a bullet or physically running into another craft.
func _take_hit() -> void:
	hit_points -= 1
	if hit_points <= 0:
		_die()


func _die() -> void:
	var manager := get_tree().get_first_node_in_group("test_manager")
	if manager:
		manager.announce("Test Completed: You died")
	queue_free()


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
		bullet.faction = "player"
		get_parent().add_child(bullet)


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.physical_keycode == KEY_Q:
		flight.shift_gear_down()
	elif event.physical_keycode == KEY_E:
		flight.shift_gear_up()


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
