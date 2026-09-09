extends Area2D
class_name Island

# Immobile terrain feature — a big brown square. Uses the same per-band
# apparent-scaling and culling rules as Enemy (Bands.get_apparent_scale /
# Bands.is_culled), and exposes the same kind of band-matched collision
# shape everything else has — but never moves and never changes altitude.
#
# What should actually HAPPEN on contact (damage? a bounce? landing?) isn't
# decided yet, so nothing reacts to overlap here — the shape exists and is
# detectable (Area2D defaults to monitoring/monitorable), ready for whichever
# side ends up owning that decision to hook into without rebuilding anything.

@export var altitude: float = 5000.0  # fixed per-instance in the scene, never changes
@export var size: float = 64.0  # square side length, in pixels, at band_delta == 0
@export var square_color: Color = Color(0.42, 0.3, 0.16, 1)

var current_band: int = 0
var target: Node2D = null

@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var band_label: Label = $BandLabel


func _ready() -> void:
	add_to_group("islands")
	current_band = Bands.get_band(altitude)
	target = get_tree().get_first_node_in_group("player") as Node2D
	(collision_shape.shape as RectangleShape2D).size = Vector2(size, size)
	band_label.text = "%.1f" % (altitude / Bands.band_height)  # fixed once — altitude never changes, no need to recompute every frame


func _process(_delta: float) -> void:
	# Visibility is the only thing that can change frame to frame (the
	# player's altitude moving in and out of cull range) — the label text
	# itself doesn't need to be touched again after _ready.
	var culled: bool = Bands.is_culled(_visual_band_delta())
	band_label.visible = not culled
	queue_redraw()  # apparent size depends on the player's live altitude, even though we never move


# Continuous — used only for the visual scale/cull calculations, so apparent
# size changes smoothly with altitude instead of jumping whenever the floored
# band number ticks over. Collision (band-matched, elsewhere) would keep
# using the integer current_band, same split as Enemy.
func _visual_band_delta() -> float:
	var player_altitude: float = altitude
	if target != null:
		player_altitude = target.get("altitude")
	return (altitude - player_altitude) / Bands.band_height


func _draw() -> void:
	var band_delta: float = _visual_band_delta()
	if Bands.is_culled(band_delta):
		return
	var apparent_scale: float = Bands.get_apparent_scale(band_delta)
	var scaled_size: float = size * apparent_scale
	draw_rect(Rect2(Vector2(-scaled_size, -scaled_size) / 2.0, Vector2(scaled_size, scaled_size)), square_color)
