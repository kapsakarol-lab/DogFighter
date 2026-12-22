@tool
class_name MapIsland
extends MapPiece
# A floating island. For a waystation, ROTATE the piece to aim the runway. Planes
# land from either end and take off the way the arrow points.

@export_enum("rock", "ruin", "waystation") var kind: String = "rock":
	set(value):
		kind = value
		refresh()
@export var title: String = "":  ## Shown to the player. Freight contracts use it too, so keep waystation names unique.
	set(value):
		title = value
		refresh()
@export_range(50.0, 1200.0, 5.0, "or_greater", "suffix:ft") var radius: float = 300.0:
	set(value):
		radius = value
		refresh()
@export_range(0.0, 900.0, 10.0, "or_greater", "suffix:ft") var peak: float = 0.0:  ## Height of the hill on top. It is solid rock.
	set(value):
		peak = value
		refresh()
@export var hot_vent: bool = false:  ## Free lift in a narrow column above the middle.
	set(value):
		hot_vent = value
		refresh()
@export_range(0, 9999) var shape_number: int = 1:  ## Each number is a different coastline. Try a few.
	set(value):
		shape_number = value
		refresh()


func draw_plan() -> void:
	var tint: Color = height_tint(altitude)
	var slices: Array[Dictionary] = IslandShape.build(shape_number, radius, peak, kind == "waystation", 0.0, 130.0, 60.0)
	for i in slices.size():
		draw_colored_polygon(slices[i]["shape"], tint.darkened(0.25) if i == 0 else tint.darkened(0.1).lerp(Color.WHITE, 0.12 * i))
	if hot_vent:
		draw_circle(Vector2.ZERO, 80.0, Color("ff8a3c"))
	if kind == "waystation":
		# The pale wedges are the approaches, one for each end. Keep rocks of a similar height out of it.
		for end in [-1.0, 1.0]:
			draw_colored_polygon(PackedVector2Array([Vector2(end * 230, -60), Vector2(end * 1730, -500), Vector2(end * 1730, 500), Vector2(end * 230, 60)]), Color(1, 0.9, 0.4, 0.16))
		draw_rect(Rect2(-230, -27, 460, 54), Color("d8c08c"))
		draw_polyline(PackedVector2Array([Vector2(110, -45), Vector2(190, 0), Vector2(110, 45)]), Color.WHITE, 14.0)
	elif kind == "ruin":
		for i in 8:
			draw_circle(Vector2.from_angle(TAU * i / 8.0) * radius * 0.5, 14.0, Color("efe9dc"))
	label(title if title != "" else kind, -radius - 110.0)
	label("%d ft" % altitude, -radius - 20.0)
