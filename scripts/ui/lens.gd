class_name Lens
extends CanvasLayer
# The magnifying glass around your plane. The world is drawn a second time, close
# up, into a small hidden picture, and a round patch of the screen shows that
# picture instead. Drawing it again (rather than stretching the screen) is what
# keeps the plane sharp. Its settings are in scenes/autoload/view.tscn.

@export var ring_color: Color = Color("d9b25a")
@export var ring_px: float = 3.0

var _camera: SubViewport
var _glass: ColorRect


func _ready() -> void:
	layer = 1  # over the world, under the markers and dials
	_camera = SubViewport.new()
	_camera.world_2d = get_viewport().world_2d
	_camera.disable_3d = true
	_camera.gui_disable_input = true
	add_child(_camera)
	_glass = ColorRect.new()
	_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var glass_material := ShaderMaterial.new()
	glass_material.shader = load("res://scripts/ui/lens.gdshader")
	glass_material.set_shader_parameter("close_up", _camera.get_texture())
	_glass.material = glass_material
	add_child(_glass)
	View.camera_moved.connect(_place)


func _place() -> void:
	if not is_inside_tree():  # the level is being swapped out
		return
	var on: bool = View.lens_active()
	_glass.visible = on
	_camera.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if not on:
		return
	var center: Vector2 = View.lens_center()
	var radius: float = View.lens_radius_px()
	var power: float = View.lens_power()
	# On a big monitor the game is stretched, so the close-up needs more pixels too.
	var detail: float = clampf(power * get_tree().root.get_screen_transform().get_scale().x, 1.0, 4.0)
	var side: int = mini(ceili(radius * 2.0 * detail / 16.0) * 16, 2048)
	if _camera.size.x != side:
		_camera.size = Vector2i(side, side)
	var zoom: float = side / (radius * 2.0)
	_camera.canvas_transform = Transform2D(0.0, Vector2(zoom, zoom), 0.0, Vector2(side, side) * 0.5 - center * zoom)
	_glass.position = center - Vector2(radius, radius)
	_glass.size = Vector2(radius, radius) * 2.0
	var glass_material: ShaderMaterial = _glass.material
	glass_material.set_shader_parameter("power", power)
	glass_material.set_shader_parameter("flat_share", View.lens_flat_share)
	glass_material.set_shader_parameter("ring_color", ring_color)
	glass_material.set_shader_parameter("ring_share", ring_px / radius)
