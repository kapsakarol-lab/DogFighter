@tool
class_name MapPiece
extends Node2D
# Something you can drag into scenes/world_map.tscn. In the editor it draws a
# plan view of itself with its altitude written on it. When the game starts,
# sky_world.gd reads where each piece is and builds the real thing there.
#
# One editor unit is one foot. Move a piece with the mouse; set its height with
# "altitude" in the Inspector, because a flat map has no up.

@export_range(0.0, 62000.0, 10.0, "or_greater", "suffix:ft") var altitude: float = 6000.0:
	set(value):
		altitude = value
		refresh()


func refresh() -> void:
	if not Engine.is_editor_hint():
		return
	var map := get_parent() as WorldMap
	visible = map == null or map.shows(altitude)
	queue_redraw()


func _ready() -> void:
	refresh()


# The plan view is only for the editor.
func _draw() -> void:
	if Engine.is_editor_hint():
		draw_plan()


func draw_plan() -> void:
	pass


func label(text: String, y: float, px: int = 90) -> void:
	var font: Font = ThemeDB.fallback_font
	draw_set_transform(Vector2.ZERO, -global_rotation)  # words stay upright when a piece is turned
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string_outline(font, Vector2(-width * 0.5, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 22, Color(0.08, 0.07, 0.1, 0.85))
	draw_string(font, Vector2(-width * 0.5, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color.WHITE)
	draw_set_transform(Vector2.ZERO)


# Low pieces are green, middling ones gold, high ones blue-white.
static func height_tint(height: float) -> Color:
	if height < 16000.0:
		return Color("6fbf5b").lerp(Color("e0b84a"), clampf((height - 5000.0) / 11000.0, 0.0, 1.0))
	return Color("e0b84a").lerp(Color("c9dcff"), clampf((height - 16000.0) / 24000.0, 0.0, 1.0))
