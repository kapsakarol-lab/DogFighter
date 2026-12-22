class_name Airframe
extends Node2D
# Draws a craft from its height-aware panels, so banking tips the wings, pitching
# tilts the nose toward or away from you, and light rolls across the surfaces.
# This is the second half of the altitude illusion: the craft's own body shows
# what it is doing before the world around it has had time to change.

@export var bank_angle_deg: float = 58.0  ## How far a full turn visibly rolls the craft.
@export var pitch_exaggeration: float = 1.0  ## How much of the real pitch is shown. Past about 1.2 a diving craft turns into a sliver.
@export var body_perspective: float = 0.009  ## Raised parts look larger, lowered parts smaller. 0 = flat.
@export var outline_px: float = 1.7

var mesh: AirframeMesh
var bank: float = 0.0
var pitch: float = 0.0
var flip_roll: float = 0.0  # radians, only during a flip
var flap_amount: float = 0.0
var throttle: float = 1.0
var outline_color: Color = Color(0.1, 0.09, 0.1, 0.9)
var flash: float = 0.0  # 1 = just been hit
var view_tilt: Vector2 = Vector2.ZERO  # we see the sides of things that are away from screen centre
var _spin: float = 0.0
var _item: RID


func setup(model: String, main: Color, accent: Color) -> void:
	wear(AirframeMesh.get_model(model, main, accent))


func wear(new_mesh: AirframeMesh) -> void:
	mesh = new_mesh
	_item = get_canvas_item()


func _process(delta: float) -> void:
	_spin += delta * (14.0 + 30.0 * throttle)
	flash = maxf(flash - delta * 6.0, 0.0)
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	if mesh == null:
		return
	var heading: float = global_rotation
	var roll: float = bank * deg_to_rad(bank_angle_deg) + flip_roll
	# Roll about the nose axis (right wing down when turning right), then pitch.
	var pose := Basis(Vector3(0, 1, 0), -pitch * pitch_exaggeration) * Basis(Vector3(1, 0, 0), -roll)
	var source: PackedVector3Array = mesh.points
	if flap_amount != 0.0:
		source = source.duplicate()
		for i in source.size():
			source[i].z += mesh.flap[i] * flap_amount
	var turned: PackedVector3Array = Transform3D(pose, Vector3.ZERO) * source
	var tilt: Vector2 = view_tilt.rotated(-heading)
	var sun: Vector3 = Vector3(-0.45, -0.55, 0.72).rotated(Vector3(0, 0, 1), -heading).normalized()

	var flat := PackedVector2Array()
	flat.resize(turned.size())
	for i in turned.size():
		var p: Vector3 = turned[i]
		flat[i] = Vector2(p.x, p.y) * (1.0 + p.z * body_perspective) + tilt * p.z

	# Lowest panels first. Sorting whole numbers is far quicker than a custom sort.
	var count: int = mesh.colors.size()
	var order := PackedInt64Array()
	order.resize(count)
	for q in count:
		var k: int = q * 4
		var depth: float = turned[k].z + turned[k + 1].z + turned[k + 2].z + turned[k + 3].z
		order[q] = int((depth + 2000.0) * 100.0) * 4096 + q
	order.sort()

	var out_points := PackedVector2Array()
	var out_colors := PackedColorArray()
	var indices := PackedInt32Array()
	out_points.resize(count * 4)
	out_colors.resize(count * 4)
	indices.resize(count * 6)
	for n in count:
		var q: int = order[n] & 4095
		var k: int = q * 4
		var normal: Vector3 = (turned[k + 2] - turned[k]).cross(turned[k + 3] - turned[k + 1]).normalized()
		if normal.z < 0.0:
			normal = -normal
		var light: float = 0.5 + 0.62 * maxf(normal.dot(sun), 0.0)
		var shade: Color = mesh.colors[q]
		shade = Color(minf(shade.r * light, 1.0), minf(shade.g * light, 1.0), minf(shade.b * light, 1.0)).lerp(Color.WHITE, flash * 0.75)
		var m: int = n * 4
		for j in 4:
			out_points[m + j] = flat[k + j]
			out_colors[m + j] = shade
		var w: int = n * 6
		indices[w] = m
		indices[w + 1] = m + 1
		indices[w + 2] = m + 2
		indices[w + 3] = m
		indices[w + 4] = m + 2
		indices[w + 5] = m + 3

	# The outline is the same shape stamped four times, slightly offset, underneath.
	var line := PackedColorArray([outline_color])
	var reach: float = outline_px / maxf(global_scale.x, 0.05)
	for offset in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		draw_set_transform(offset * reach * 0.8)
		RenderingServer.canvas_item_add_triangle_array(_item, indices, out_points, line)
	draw_set_transform(Vector2.ZERO)
	RenderingServer.canvas_item_add_triangle_array(_item, indices, out_points, out_colors)
	_draw_propellers(pose, tilt)


func _draw_propellers(pose: Basis, tilt: Vector2) -> void:
	for hub in mesh.props:
		var c: Vector3 = pose * hub
		var at: Vector2 = Vector2(c.x, c.y) * (1.0 + c.z * body_perspective) + tilt * c.z
		# Seen from above, a spinning blade is a line that grows and shrinks.
		var reach: float = mesh.prop_radius * cos(_spin)
		draw_line(at + Vector2(0, -reach), at + Vector2(0, reach), Color(0.15, 0.13, 0.12, 0.9), 0.7)
		draw_line(at + Vector2(0, -mesh.prop_radius), at + Vector2(0, mesh.prop_radius), Color(0.95, 0.95, 0.9, 0.22 * throttle), 1.3)
	if mesh.rotor_radius > 0.0:
		var top: Vector3 = pose * Vector3(0, 0, 6.2)
		var at := Vector2(top.x, top.y) + tilt * 6.0
		draw_circle(at, mesh.rotor_radius, Color(1, 1, 1, 0.09))
		for i in 2:
			var blade: Vector2 = Vector2.from_angle(_spin * 0.55 + PI * 0.5 * i) * mesh.rotor_radius
			draw_line(at - blade, at + blade, Color(0.2, 0.18, 0.17, 0.85), 1.0)
