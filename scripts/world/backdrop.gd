class_name Backdrop
extends Node2D
# Everything behind and between: the lands far below, sheets of haze that make
# deep things pale, and drifting specks that show which way you are moving.

@export var haze_strength: float = 0.085  ## Paleness added by each sheet. Higher = murkier depths.
@export var haze_depths: PackedFloat32Array = [130, 280, 480, 740, 1060, 1450, 1920, 2480, 3130, 3850]
@export var speck_count: int = 240
@export var speck_box: Vector3 = Vector3(1.5, 0.95, 900)  ## The specks live in a box around the camera and wrap around its edges. Width and depth are in screen widths, height is in feet.
@export var speck_streak_seconds: float = 0.05  ## Longer = more speed-blur.

var _ground: ColorRect
var _sheets: Array[ColorRect] = []
var _noise_image: Image
var _specks: Specks


class Specks extends Node2D:
	var points: PackedVector3Array = []  # as shares of the box
	var box_shape: Vector3
	var streak: float
	var last_cam: Vector3
	var camera_velocity: Vector3

	func _draw() -> void:
		var cam := Vector3(View.cam_pos.x, View.cam_pos.y, View.cam_alt)
		var box := Vector3(box_shape.x * View.view_width_ft, box_shape.y * View.view_width_ft, box_shape.z)
		var thin: float = clampf(View.lens_view_width_ft / View.view_width_ft, 0.4, 1.0)  # or the lens makes them fat
		for share in points:
			var p: Vector3 = share * box
			# Wrap each speck into the box around the camera, so there are always some near.
			var rel := Vector3(fposmod(p.x - cam.x, box.x) - box.x * 0.5, fposmod(p.y - cam.y, box.y) - box.y * 0.5, fposmod(p.z - cam.z, box.z) - box.z * 0.68)
			var now: Vector2 = View.project(Vector2(rel.x + cam.x, rel.y + cam.y), rel.z + cam.z)
			# Where it was a moment ago as seen from where the camera was. The line
			# between streams outward in a dive and inward in a climb.
			var past: Vector3 = rel + camera_velocity * streak
			var before: Vector2 = View.project(Vector2(past.x + cam.x, past.y + cam.y), past.z + cam.z)
			var near: float = View.scale_at(rel.z + cam.z)
			var edge: float = minf(1.0 - absf(rel.x) / (box.x * 0.5), 1.0 - absf(rel.y) / (box.y * 0.5))
			var fade_z: float = smoothstep(-box.z * 0.68, -box.z * 0.45, rel.z) * smoothstep(box.z * 0.32, box.z * 0.2, rel.z)
			var alpha: float = clampf(edge * 5.0, 0.0, 1.0) * fade_z * clampf(near * 0.42, 0.0, 0.7)
			if now.distance_squared_to(before) < 4.0:
				before = now + Vector2(2, 0)
			draw_line(before, now, Color(1, 1, 1, alpha), clampf(near * 1.5 * thin, 0.6, 5.0))


func _ready() -> void:
	_ground = _sheet(-4095)
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.011
	noise.fractal_octaves = 5
	var texture := NoiseTexture2D.new()
	texture.noise = noise
	texture.width = 512
	texture.height = 512
	texture.seamless = true
	var material_ground := ShaderMaterial.new()
	material_ground.shader = load("res://scripts/world/ground.gdshader")
	material_ground.set_shader_parameter("noise", texture)
	_ground.material = material_ground
	for depth in haze_depths:
		_sheets.append(_sheet(-int(depth)))
	_specks = Specks.new()
	_specks.box_shape = speck_box
	_specks.streak = speck_streak_seconds
	_specks.z_index = 1000
	for i in speck_count:
		_specks.points.append(Vector3(randf(), randf(), randf()))
	add_child(_specks)
	View.camera_moved.connect(_on_camera_moved)


# Is this spot of the old world water? Reads the same noise the ground is painted
# from, so it agrees with what you see to within a hundred feet or so.
func is_sea(at: Vector2) -> bool:
	if _noise_image == null:
		_noise_image = (_ground.material.get_shader_parameter("noise") as NoiseTexture2D).get_image()
	if _noise_image == null:
		return false
	return _noise_at(at / 52000.0) * 0.72 + _noise_at(at / 13000.0 + Vector2(0.37, 0.37)) * 0.28 < 0.47


func _noise_at(uv: Vector2) -> float:
	var size: Vector2i = _noise_image.get_size()
	return _noise_image.get_pixel(posmod(int(uv.x * size.x), size.x), posmod(int(uv.y * size.y), size.y)).r


func _sheet(depth: int) -> ColorRect:
	var rect := ColorRect.new()
	rect.z_index = depth
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)
	return rect


func _on_camera_moved() -> void:
	var sky: Color = Art.sky_color(View.cam_alt)
	for i in _sheets.size():
		var sheet: ColorRect = _sheets[i]
		sheet.size = View.screen_size
		# Haze cannot hang below the ground, so the land sharpens as you come down.
		var room: float = clampf((View.cam_alt - haze_depths[i]) / 250.0, 0.0, 1.0)
		sheet.color = Color(sky, haze_strength * room)
		sheet.visible = room > 0.0
	_ground.size = View.screen_size
	var shader: ShaderMaterial = _ground.material
	shader.set_shader_parameter("camera_ft", View.cam_pos)
	shader.set_shader_parameter("view_ft", View.screen_size / (View.scale_at(0.0) * View.pixels_per_foot()))
	shader.set_shader_parameter("closeness", 1.0 - smoothstep(500.0, 3200.0, View.cam_alt))
	shader.set_shader_parameter("haze", sky)
	shader.set_shader_parameter("haze_amount", clampf(0.12 + View.cam_alt / 42000.0, 0.0, 0.88))
	var delta: float = maxf(get_process_delta_time(), 0.001)
	var cam := Vector3(View.cam_pos.x, View.cam_pos.y, View.cam_alt)
	var moved: Vector3 = (cam - _specks.last_cam) / delta
	_specks.last_cam = cam
	if moved.length() < 4000.0:  # ignore teleports
		_specks.camera_velocity = _specks.camera_velocity.lerp(moved, 0.3)
	_specks.queue_redraw()
