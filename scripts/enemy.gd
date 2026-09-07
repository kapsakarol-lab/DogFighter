extends Area2D

# The simplest pursuit AI: move directly toward wherever the player currently
# is, treating x, y, and altitude as three equal axes of one pursuit vector.
# Altitude is not a special case with its own rules — same as x and y.

@export var pursue_speed: float = 60.0  # px/sec (and ft/sec of altitude) — one speed, shared across all three axes
@export var starting_altitude: float = 5000.0
@export var radius: float = 16.0
@export var circle_color: Color = Color(0.8, 0.3, 0.3, 1)

var altitude: float = 0.0
var current_band: int = 0
var target: Node2D = null

@onready var band_label: Label = $BandLabel
@onready var collision_shape: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	altitude = starting_altitude
	current_band = Bands.get_band(altitude)
	target = get_tree().get_first_node_in_group("player") as Node2D
	(collision_shape.shape as CircleShape2D).radius = radius  # keep the hitbox in sync with the drawn circle
	area_entered.connect(_on_area_entered)


func _physics_process(delta: float) -> void:
	_pursue(delta)
	current_band = Bands.get_band(altitude)
	_update_label()


# One direct pursuit vector across all three axes. Vector3 is used here
# purely as a 3-number calculator (x, y, altitude) so a single .normalized()
# gives the correct direction accounting for all three at once — this isn't
# 3D physics or a Node3D, just borrowing the struct's math (CLAUDE.md's "2D
# nodes only" rule is about nodes, not plain value types).
func _pursue(delta: float) -> void:
	if target == null:
		return
	var target_altitude: float = target.get("altitude")
	var from := Vector3(global_position.x, global_position.y, altitude)
	var to := Vector3(target.global_position.x, target.global_position.y, target_altitude)
	var step: Vector3 = (to - from).normalized() * pursue_speed * delta
	global_position += Vector2(step.x, step.y)
	altitude = max(altitude + step.z, 0.0)


# 2D overlap alone doesn't mean a hit — a bullet from a different band is
# passing through a different slice of sky, even though its screen position
# happens to overlap. Altitude/band stays a plain int comparison here rather
# than anything encoded in physics layers (CLAUDE.md), so a mismatched band
# is simply ignored: the bullet keeps flying, nothing happens to either side.
func _on_area_entered(area: Area2D) -> void:
	if not (area is Bullet):
		return
	var bullet := area as Bullet
	if bullet.band == current_band:
		bullet.queue_free()
		queue_free()


func _update_label() -> void:
	var band_float: float = altitude / Bands.band_height
	band_label.text = "%.1f" % band_float


func _draw() -> void:
	draw_circle(Vector2.ZERO, radius, circle_color)
