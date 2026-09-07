extends Node2D

# Reference grid so movement and turning are readable against empty sky.
# Redraws around the active camera each frame so it always looks infinite.

@export var grid_spacing: float = 200.0
@export var grid_color: Color = Color(1, 1, 1, 0.15)
@export var draw_radius: float = 2000.0  # how far out from the camera to draw lines

var _view_center: Vector2 = Vector2.ZERO


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_2d()
	if cam:
		_view_center = cam.global_position
	queue_redraw()


func _draw() -> void:
	var start_x := _view_center.x - draw_radius
	var end_x := _view_center.x + draw_radius
	var start_y := _view_center.y - draw_radius
	var end_y := _view_center.y + draw_radius

	var x: float = floor(start_x / grid_spacing) * grid_spacing
	while x < end_x:
		draw_line(Vector2(x, start_y), Vector2(x, end_y), grid_color, 1.0)
		x += grid_spacing

	var y: float = floor(start_y / grid_spacing) * grid_spacing
	while y < end_y:
		draw_line(Vector2(start_x, y), Vector2(end_x, y), grid_color, 1.0)
		y += grid_spacing
