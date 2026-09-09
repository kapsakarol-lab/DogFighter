extends Area2D
class_name Enemy

# An enemy aircraft. Flies under the exact same physics as the player
# (scripts/flight_controller.gd) — banking, momentum, drag, the climb-angle
# trade — rather than teleporting directly at its target. The AI's whole job
# is deciding control inputs (which way to bank, whether to climb or dive)
# each frame, exactly like a keyboard would for the player: steer toward the
# player, nudged away from anything close enough to actually collide with.
#
# A minimal patrol state now exists: outside detection_range this craft just
# loops in a broad circle (constant bank, no target-tracking) instead of
# pursuing. The moment the player closes within detection_range, it switches
# to full pursue-and-shoot with collision avoidance layered on top. The
# attack is gunfire on a timer, not ramming — the AI still closes distance on
# the player once pursuing ("dogging" them), but the actual damage comes
# from a nose gun fired straight ahead once per second, same as the player's
# own gun. This is the deliberately dumb version: it doesn't aim or lead the
# target, it just fires forward and hopes the player is in front of it. Real
# interception/leading AI, and any patrol variety beyond a plain circle
# (waypoints, formations), are both still pinned for later.

@export var craft_id: String = "enemy_fighter"
@export var craft_stats_path: String = "res://data/craft_stats.csv"
@export var reference_viewport_width: float = 1152.0  # world/display constant, not per-craft — same reasoning as player.gd
@export var bullet_scene_path: String = "res://scenes/bullet.tscn"
@export var bullet_speed_margin: float = 1.0  # same stopgap reasoning as player.gd
@export var fire_interval: float = 1.0  # seconds between shots — the "dumb" version: fires forward on a timer, doesn't aim or lead the target. Real interception AI is pinned for later.
@export var firing_cone_deg: float = 30.0  # total cone width in front of the nose the player must be inside before this enemy will fire — vertex is the nose square's center
@export var min_engagement_range: float = 220.0  # if the player gets closer than this, peel off instead of continuing to close in — without this, pure pursuit steering orbits tight circles around a close target, which is what let the player and an enemy sit on top of each other trading hits indefinitely

@export_group("Patrol")
@export var detection_range: float = 2000.0  # distance to the player at which this enemy switches from patrolling to full pursue-and-shoot
@export var patrol_turn_input: float = 0.3  # constant turn value used while patrolling out of range — produces a broad looping circle instead of a straight line; higher = tighter loop

@export_group("Self-Preservation")
@export var threat_detection_radius: float = 500.0  # how close an incoming same-band bullet needs to be before this enemy tries to duck out of band to dodge it
@export var threat_alignment_threshold: float = 0.5  # how directly a bullet must be heading toward this enemy to count as a threat (1.0 = dead-on, 0.0 = perpendicular) — filters out near-misses that just happen to be nearby

@export_group("Testing")
@export var lock_altitude: bool = false  # forces this enemy to a fixed band for testing collision/firing band-matching in isolation — see _ready and _decide_climb_input
@export var locked_band: int = 50

var stats: CraftStats
var flight: FlightController
var target: Node2D = null  # the player
var visual_instance: Node2D = null
var _visual_scale: float = 1.0
var hit_points: int = 3  # initialized from stats.hit_points in _ready, then mutated independently as it takes damage
var bullet_speed: float = 0.0  # computed once in _ready, same formula as player.gd
var _fire_timer: float = 0.0
var _colliding_enemies: Dictionary = {}  # which other enemies we were already touching last frame — see _check_enemy_collisions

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
	bullet_speed = CraftStatsLoader.get_fastest_top_speed(craft_stats_path) + bullet_speed_margin
	flight = FlightController.new(self, stats)
	flight.throttle_gear = stats.throttle_speeds.size() - 1  # always chase at top gear for now — gear tactics are a later state-machine concern
	if lock_altitude:
		flight.altitude = float(locked_band) * Bands.band_height
		flight.current_band = Bands.get_band(flight.altitude)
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
	var pursuing: bool = target != null and global_position.distance_to(target.global_position) <= detection_range

	var turn_input: float = patrol_turn_input  # broad looping circle by default
	if pursuing:
		turn_input = _decide_turn_input()
	var climb_input: float = _decide_climb_input(pursuing)

	flight.physics_process(delta, turn_input, climb_input)
	altitude = flight.altitude
	current_band = flight.current_band
	_update_perspective()
	_update_labels()
	_check_enemy_collisions()
	_check_bullet_collisions()

	if pursuing:
		_fire_timer += delta
		if _fire_timer >= fire_interval and _player_in_firing_cone():
			_fire_timer = 0.0
			_fire_nose_gun()
	else:
		_fire_timer = 0.0  # don't let the cooldown bank up while patrolling — pursuit shouldn't open with an instant volley the moment it engages


# Base desire is "point at the player," nudged by a repulsion vector from
# anything close enough to actually collide with (same band only — a craft
# in a different band can't collide, so there's nothing to dodge). This is
# NOT the same thing as avoiding the player — enemies still fly straight at
# the player's position from range, they just peel off instead of continuing
# to close past min_engagement_range. Without that, pure-pursuit steering
# (always turning straight at a moving target) orbits into a tight circle
# once it's on top of the target, which is what let an enemy and the player
# sit stuck together trading hits.
func _decide_turn_input() -> float:
	var to_target: Vector2 = target.global_position - global_position
	var desired_direction: Vector2 = Vector2.RIGHT.rotated(rotation)
	if to_target.length() > 0.01:
		if to_target.length() < min_engagement_range:
			desired_direction = -to_target.normalized()  # too close — peel off
		else:
			desired_direction = to_target.normalized()
	desired_direction += _avoidance_vector()

	var desired_angle: float = desired_direction.angle()
	var heading_error: float = angle_difference(rotation, desired_angle)
	return clamp(heading_error * stats.steering_gain, -1.0, 1.0)


func _decide_climb_input(pursuing: bool) -> float:
	if lock_altitude:
		return 0.0  # holds altitude dead still — see _ready, which snaps flight.altitude to locked_band once
	var evade_input: float = _evade_climb_input()
	if evade_input != 0.0:
		return evade_input  # self-preservation overrides everything else while a threat is live — not blended, so it's a clean duck rather than a half-hearted one, and it applies whether patrolling or pursuing
	if not pursuing:
		return 0.0  # patrolling: hold altitude, no reason to climb/dive toward a player that's not being chased yet
	var target_altitude: float = target.get("altitude")
	if flight.altitude < target_altitude - 1.0:
		return 1.0  # climb — matches the player's own S=climb convention
	elif flight.altitude > target_altitude + 1.0:
		return -1.0  # dive
	return 0.0


# Cheap, purely reactive self-preservation: no new AI state, just one more
# vote in the same climb/dive decision pursuit already makes each frame. If
# a player bullet in this enemy's own band is closing in, duck to an
# adjacent band rather than holding position to keep shooting — as soon as
# the bullet clears (misses, expires, or the enemy leaves the band), this
# stops returning a value and pursuit resumes on the very next frame. This
# is what actually balances self-preservation against the chase: nothing is
# remembered between frames, so the craft is only ever as cautious as the
# immediate threat in front of it.
func _evade_climb_input() -> float:
	for bullet in get_tree().get_nodes_in_group("bullets"):
		var b := bullet as Bullet
		if b.faction != "player" or b.band != current_band:
			continue
		var offset: Vector2 = global_position - b.global_position
		var distance: float = offset.length()
		if distance >= threat_detection_radius or distance < 0.001:
			continue
		var bullet_direction: Vector2 = Vector2.RIGHT.rotated(b.rotation)
		if bullet_direction.dot(offset.normalized()) < threat_alignment_threshold:
			continue  # not actually heading toward us — a bullet merely nearby isn't a threat
		# Threat confirmed. Dive by default — it also builds speed, which
		# helps put distance between the enemy and whatever's chasing it —
		# but climb instead if there's less than one band of air underneath.
		return -1.0 if altitude > Bands.band_height else 1.0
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
# a hit unless the bands actually match. Bullets and enemy-vs-enemy are both
# handled separately by manual per-frame checks — see _check_bullet_collisions
# and _check_enemy_collisions for why.
func _on_area_entered(area: Area2D) -> void:
	if area is Island:
		var island := area as Island
		if island.current_band == current_band:
			_take_hit()


# Bullet hits used to rely on the area_entered signal too, same problem as
# _check_enemy_collisions: a bullet is the fastest, thinnest thing in the
# game (an 8x2 rectangle), so it's the single most likely case to cross a
# target within one physics tick without the engine catching it — which is
# exactly what got reported (a player bullet passing clean through an enemy
# at a matching band). Checked every frame instead, using collision_radius
# as a cheap circle approximation of the bullet's real rectangle. No rising-
# edge tracking needed here, unlike enemy-vs-enemy: the bullet is freed the
# instant it hits, so it physically can't still be "touching" next frame.
func _check_bullet_collisions() -> void:
	for node in get_tree().get_nodes_in_group("bullets"):
		var bullet := node as Bullet
		if bullet.faction != "player" or bullet.band != current_band:
			continue
		var combined_radius: float = (collision_shape.shape as CircleShape2D).radius + bullet.collision_radius
		if global_position.distance_to(bullet.global_position) <= combined_radius:
			bullet.queue_free()
			_take_hit()
			break  # this bullet is consumed — no need to keep scanning for it


# Enemy-vs-enemy used to rely on the area_entered SIGNAL, same as bullets and
# islands — but that only fires on a discrete engine broadphase step, and two
# same-speed patrolling enemies grazing each other at a shallow angle can
# cross paths within a single physics tick without the engine ever reporting
# an overlap, especially now that patrol doesn't avoid other enemies. This
# checks actual distance between centers every frame instead, which can't
# miss a glancing pass the same way. _colliding_enemies tracks who we were
# already touching last frame so a hit only lands on the rising edge (just
# like area_entered would) rather than every single frame two craft stay
# overlapped — each side still only ever calls _take_hit() on itself, so a
# mutual collision still damages both symmetrically without cross-calling.
func _check_enemy_collisions() -> void:
	var still_touching: Dictionary = {}
	for node in get_tree().get_nodes_in_group("enemies"):
		var other := node as Enemy
		if other == self or other.current_band != current_band:
			continue
		var combined_radius: float = (collision_shape.shape as CircleShape2D).radius + (other.collision_shape.shape as CircleShape2D).radius
		if global_position.distance_to(other.global_position) >= combined_radius:
			continue
		still_touching[other] = true
		if not _colliding_enemies.has(other):
			_take_hit()
	_colliding_enemies = still_touching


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


# Gates firing on the player actually being roughly in front of this enemy —
# without this, "dumb" forward-only firing would shoot constantly regardless
# of where the player actually is, including behind. Vertex is the center of
# the nose square (see standard_visual.tscn: nose corners run x=12..20,
# y=-4..4, so the center is local (16, 0)) — same unscaled local-space
# convention _fire_nose_gun already uses for its corner offsets.
func _player_in_firing_cone() -> bool:
	if target == null:
		return false
	var vertex: Vector2 = to_global(Vector2(16, 0))
	var to_target: Vector2 = target.global_position - vertex
	if to_target.length() < 0.01:
		return true
	var forward: Vector2 = Vector2.RIGHT.rotated(rotation)
	var angle_to_target: float = abs(forward.angle_to(to_target))
	return angle_to_target <= deg_to_rad(firing_cone_deg / 2.0)


# Same mechanics and nose-corner offsets as player.gd's _fire_nose_gun —
# fires straight ahead, no aiming. faction="enemy" so hit-detection knows
# these bullets can only hurt the player, never other enemies.
func _fire_nose_gun() -> void:
	var bullet_scene: PackedScene = load(bullet_scene_path)
	var nose_corners: Array[Vector2] = [Vector2(20, -4), Vector2(20, 4)]
	for corner in nose_corners:
		var bullet := bullet_scene.instantiate() as Bullet
		bullet.global_position = to_global(corner)
		bullet.rotation = rotation
		bullet.speed = bullet_speed
		bullet.band = current_band
		bullet.faction = "enemy"
		get_parent().add_child(bullet)
