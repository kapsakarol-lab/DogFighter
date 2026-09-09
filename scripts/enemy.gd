extends Area2D
class_name Enemy

# An enemy aircraft. Flies under the exact same physics as the player
# (scripts/flight_controller.gd) — banking, momentum, drag, the climb-angle
# trade — rather than teleporting directly at its target. The AI's whole job
# is deciding control inputs (which way to bank, whether to climb or dive)
# each frame, exactly like a keyboard would for the player: steer toward the
# player, nudged away from anything close enough to actually collide with.
#
# Patrol/flee states are deliberately not here yet — pinned for later, this
# is pursue-only with collision avoidance layered on top.

@export var craft_id: String = "enemy_fighter"
@export var craft_stats_path: String = "res://data/craft_stats.csv"
@export var reference_viewport_width: float = 1152.0  # world/display constant, not per-craft — same reasoning as player.gd

var stats: CraftStats
var flight: FlightController
var target: Node2D = null  # the player
var visual_instance: Node2D = null
var _visual_scale: float = 1.0
var hit_points: int = 3  # initialized from stats.hit_points in _ready, then mutated independently as it takes damage

# Mirrored from `flight` each frame — same reasoning as player.gd: other
# scripts (other enemies avoiding this one, player's own collision check)
# duck-type-read these as plain properties.
var altitude: float = 0.0
var current_band: int = 0

@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var nose_label: Label = $NoseLabel
@onready var tail_label: Label = $TailLabel


func _ready() -> void:
	add_to_group("enemies")  # lets the test-completion scaffold, and other enemies' avoidance, find/track us
	stats = CraftStatsLoader.load_craft(craft_stats_path, craft_id)
	hit_points = stats.hit_points
	flight = FlightController.new(self, stats)
	flight.throttle_gear = stats.throttle_speeds.size() - 1  # always chase at top gear for now — gear tactics are a later state-machine concern
	altitude = flight.altitude
	current_band = flight.current_band
	target = get_tree().get_first_node_in_group("player") as Node2D
	area_entered.connect(_on_area_entered)
	_spawn_visual()
	nose_label.top_level = true  # follow position only, never rotate — same reasoning as depth_ring.gd
	tail_label.top_level = true


# Same reasoning as player.gd's _spawn_visual: sized to a fixed reference
# width so absolute pixel size doesn't drift with window size, and the
# hitbox is scaled by the same factor so it stays matched to what's drawn.
func _spawn_visual() -> void:
	var visual_scene: PackedScene = load(stats.visual_scene_path)
	visual_instance = visual_scene.instantiate()
	var target_width: float = reference_viewport_width * stats.sprite_screen_fraction
	_visual_scale = target_width / stats.sprite_unscaled_width
	visual_instance.scale = Vector2(_visual_scale, _visual_scale)
	add_child(visual_instance)
	(collision_shape.shape as CircleShape2D).radius = stats.hitbox_radius * _visual_scale


func _physics_process(delta: float) -> void:
	var turn_input: float = 0.0
	var climb_input: float = 0.0
	if target != null:
		turn_input = _decide_turn_input()
		climb_input = _decide_climb_input()
	flight.physics_process(delta, turn_input, climb_input)
	altitude = flight.altitude
	current_band = flight.current_band
	_update_perspective()
	_update_labels()


# Base desire is "point at the player," nudged by a repulsion vector from
# anything close enough to actually collide with (same band only — a craft
# in a different band can't collide, so there's nothing to dodge). Never
# includes the player in that repulsion — enemies deliberately don't avoid
# the player, only each other and terrain.
func _decide_turn_input() -> float:
	var to_target: Vector2 = target.global_position - global_position
	var desired_direction: Vector2 = Vector2.RIGHT.rotated(rotation)
	if to_target.length() > 0.01:
		desired_direction = to_target.normalized()
	desired_direction += _avoidance_vector()

	var desired_angle: float = desired_direction.angle()
	var heading_error: float = angle_difference(rotation, desired_angle)
	return clamp(heading_error * stats.steering_gain, -1.0, 1.0)


func _decide_climb_input() -> float:
	var target_altitude: float = target.get("altitude")
	if flight.altitude < target_altitude - 1.0:
		return 1.0  # climb — matches the player's own S=climb convention
	elif flight.altitude > target_altitude + 1.0:
		return -1.0  # dive
	return 0.0


func _avoidance_vector() -> Vector2:
	# get_nodes_in_group() returns generic Node references — cast to Node2D
	# explicitly rather than passing them straight into a Node2D parameter,
	# since GDScript's static analyzer won't narrow that automatically.
	var push: Vector2 = Vector2.ZERO
	for island in get_tree().get_nodes_in_group("islands"):
		push += _repulsion_from(island as Node2D)
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy == self:
			continue
		push += _repulsion_from(enemy as Node2D)
	return push * stats.avoidance_strength


func _repulsion_from(obstacle: Node2D) -> Vector2:
	var obstacle_band: int = obstacle.get("current_band")
	if obstacle_band != current_band:
		return Vector2.ZERO  # different band — can't actually collide, nothing to dodge
	var offset: Vector2 = global_position - obstacle.global_position
	var distance: float = offset.length()
	if distance >= stats.avoidance_radius or distance < 0.001:
		return Vector2.ZERO
	var strength: float = 1.0 - distance / stats.avoidance_radius
	return offset.normalized() * strength


# Same contact rule everywhere in this project: 2D overlap alone doesn't mean
# a hit unless the bands actually match. Each side reacts only to its OWN
# hit_points here — when two enemies collide, BOTH independently detect the
# overlap and both call _take_hit() on themselves, so the collision damages
# both symmetrically without any cross-calling (and without double-counting
# a single overlap as two hits on the same craft).
func _on_area_entered(area: Area2D) -> void:
	if area is Bullet:
		var bullet := area as Bullet
		if bullet.band == current_band:
			bullet.queue_free()
			_take_hit()
	elif area is Enemy:
		var other := area as Enemy
		if other.current_band == current_band:
			_take_hit()
	elif area is Island:
		var island := area as Island
		if island.current_band == current_band:
			_take_hit()


func _take_hit() -> void:
	hit_points -= 1
	if hit_points <= 0:
		queue_free()


# §17's perspective effect, same formula as before — now scales the actual
# visual node instead of a custom _draw() circle, since the sprite is a real
# instanced scene. Culling hides the visual and both labels; the hitbox
# stays active regardless (purely visual, same reasoning as before — a hit
# only ever succeeds at band_delta == 0, where apparent scale is always 1.0
# anyway, so culled craft were never hittable in the first place).
func _update_perspective() -> void:
	var band_delta: float = _visual_band_delta()
	var culled: bool = Bands.is_culled(band_delta)
	visual_instance.visible = not culled
	if not culled:
		var apparent_scale: float = Bands.get_apparent_scale(band_delta)
		visual_instance.scale = Vector2(_visual_scale, _visual_scale) * apparent_scale


func _visual_band_delta() -> float:
	var player_altitude: float = altitude
	if target != null:
		player_altitude = target.get("altitude")
	return (altitude - player_altitude) / Bands.band_height


func _update_labels() -> void:
	var culled: bool = Bands.is_culled(_visual_band_delta())
	nose_label.visible = not culled
	tail_label.visible = not culled
	nose_label.text = "%.1f" % (altitude / Bands.band_height)
	tail_label.text = str(hit_points)

	var nose_offset: Vector2 = Vector2(20, 0) * _visual_scale
	var tail_offset: Vector2 = Vector2(-14, 0) * _visual_scale
	nose_label.global_position = global_position + nose_offset.rotated(rotation)
	tail_label.global_position = global_position + tail_offset.rotated(rotation)


func apply_impulse(force: Vector2) -> void:
	flight.apply_impulse(force)
