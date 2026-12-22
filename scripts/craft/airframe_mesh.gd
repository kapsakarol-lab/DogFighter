class_name AirframeMesh
extends RefCounted
# Shapes for each craft, described as four-sided panels with a height as well as
# a length and width: x = forward, y = right, z = up, all in feet. airframe.gd
# flattens them onto the screen. No Node3D involved, just arithmetic.

var points: PackedVector3Array = []
var colors: PackedColorArray = []  # one per panel; four points per panel
var flap: PackedFloat32Array = []  # per point: how much it rises and falls with a wingbeat
var props: Array[Vector3] = []  # propeller hubs
var prop_radius: float = 5.0
var rotor_radius: float = 0.0
var outline: PackedVector2Array = []  # simple silhouette, used for shadows

const CREAM := Color("e9d9b0")
const WOOD := Color("9a6b3f")
const STEEL := Color("8b98a3")
const DARK := Color("33302e")

static var _cache: Dictionary = {}


var _reach: float = -1.0  # worked out once, on demand


static func get_model(model: String, main: Color, accent: Color) -> AirframeMesh:
	var key: String = "%s %s %s" % [model, main.to_html(), accent.to_html()]
	if not _cache.has(key):
		var mesh := AirframeMesh.new()
		mesh.call("_build_" + model, main, accent)
		mesh.flap.resize(mesh.points.size())
		_cache[key] = mesh
	return _cache[key]


func reach(lean: float) -> float:
	if _reach < 0.0:
		for p in points:
			_reach = maxf(_reach, Vector2(p.x, p.y - p.z * lean).length())
	return _reach


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	points.append_array([a, b, c, d])
	colors.append(color)


# A tube through a list of ribs: Vector4(x, half width, half height, centre z).
func _loft(ribs: Array[Vector4], color: Color, sides: int = 8, stripes: Color = Color.TRANSPARENT, y: float = 0.0) -> void:
	for i in ribs.size() - 1:
		for s in sides:
			var a0: float = TAU * s / sides
			var a1: float = TAU * (s + 1) / sides
			var p: Array[Vector3] = []
			for corner in [[i, a0], [i + 1, a0], [i + 1, a1], [i, a1]]:
				var rib: Vector4 = ribs[corner[0]]
				p.append(Vector3(rib.x, y + cos(corner[1]) * rib.y, rib.w + sin(corner[1]) * rib.z))
			var use: Color = stripes if stripes.a > 0.0 and s % 2 == 0 else color
			_quad(p[0], p[1], p[2], p[3], use)


# Both halves of a wing. x = leading edge at the root, sweep moves the tip back.
func _wing(x: float, z: float, span: float, chord: float, tip_chord: float, sweep: float, dihedral: float, color: Color, tip_color: Color) -> void:
	var half: float = span * 0.5
	for side in [-1.0, 1.0]:
		var previous: Array[Vector3] = [Vector3(x, 0, z), Vector3(x - chord, 0, z)]
		for i in 3:
			var t: float = [0.45, 0.8, 1.0][i]
			var lead: float = x - sweep * t - (0.18 * chord if i == 2 else 0.0)
			var width: float = lerpf(chord, tip_chord, t) - (0.3 * chord if i == 2 else 0.0)
			var now: Array[Vector3] = [Vector3(lead, side * half * t, z + dihedral * t), Vector3(lead - width, side * half * t, z + dihedral * t)]
			_quad(previous[0], now[0], now[1], previous[1], tip_color if i == 1 else color)
			previous = now


func _box(center: Vector3, size: Vector3, color: Color) -> void:
	var h: Vector3 = size * 0.5
	var c: Array[Vector3] = []
	for z in [-h.z, h.z]:
		c.append_array([center + Vector3(-h.x, -h.y, z), center + Vector3(h.x, -h.y, z), center + Vector3(h.x, h.y, z), center + Vector3(-h.x, h.y, z)])
	_quad(c[4], c[5], c[6], c[7], color)
	for i in 4:
		var j: int = (i + 1) % 4
		_quad(c[i], c[j], c[j + 4], c[i + 4], color.darkened(0.15))


func _roundels(x: float, y: float, z: float, r: float, color: Color) -> void:
	for side in [-1.0, 1.0]:
		var c := Vector3(x, y * side, z)
		_quad(c + Vector3(r, 0, 0), c + Vector3(0, r, 0), c + Vector3(-r, 0, 0), c + Vector3(0, -r, 0), color)


func _tail(x: float, span: float, chord: float, z: float, main: Color, accent: Color) -> void:
	_wing(x, z, span, chord, chord * 0.7, 1.0, 0.0, main, accent)
	_quad(Vector3(x, 0, z), Vector3(x - chord * 1.1, 0, z + chord * 1.35), Vector3(x - chord * 1.5, 0, z + chord * 1.35), Vector3(x - chord * 1.3, 0, z), accent)


func _plane_outline(nose: float, tail: float, wing_x: float, span: float, chord: float, tail_span: float) -> void:
	var w: float = 1.8
	var half: Array[Vector2] = [Vector2(nose, 0), Vector2(nose - 2, w), Vector2(wing_x, w), Vector2(wing_x - 1, span * 0.5),
		Vector2(wing_x - chord + 1, span * 0.5), Vector2(wing_x - chord, w), Vector2(tail + 4, w * 0.6), Vector2(tail + 3, tail_span * 0.5), Vector2(tail, tail_span * 0.5)]
	for p in half:
		outline.append(p)
	for i in range(half.size() - 1, 0, -1):
		outline.append(half[i] * Vector2(1, -1))


func _build_biplane(main: Color, accent: Color) -> void:
	_wing(5.5, -2.4, 27, 5.0, 4.6, 0.4, 1.2, main.darkened(0.12), main.darkened(0.12))
	_loft([Vector4(11, 1.5, 1.6, 0), Vector4(9, 2.0, 2.2, 0), Vector4(3, 2.0, 2.3, 0.1), Vector4(-4, 1.6, 1.9, 0.1), Vector4(-14, 0.5, 0.8, 0.5)], main)
	_loft([Vector4(11.6, 0.6, 0.6, 0), Vector4(10.8, 1.7, 1.8, 0)], STEEL)
	_tail(-10.5, 11, 3.6, 0.8, main, accent)
	_wing(7.0, 4.6, 32, 5.2, 4.8, 0.2, 0.8, main, accent)
	_roundels(4.2, 10.0, 5.5, 1.7, CREAM)
	_box(Vector3(-1.2, 0, 2.2), Vector3(2.8, 1.9, 0.9), DARK)
	_box(Vector3(-1.4, 0, 3.0), Vector3(1.2, 1.2, 1.0), CREAM)
	props = [Vector3(12, 0, 0)]
	_plane_outline(12, -14, 7, 32, 5.2, 11)


func _build_twin(main: Color, accent: Color) -> void:
	_wing(6, 0.6, 50, 8.0, 4.4, 2.0, 2.4, main, accent)
	_loft([Vector4(18, 0.8, 0.9, 0), Vector4(14, 2.4, 2.4, 0), Vector4(3, 2.6, 2.9, 0.2), Vector4(-8, 1.9, 2.2, 0.3), Vector4(-21, 0.6, 0.9, 0.9)], main)
	for side in [-9.5, 9.5]:
		_loft([Vector4(12, 0.9, 0.9, 0.8), Vector4(10, 2.1, 2.1, 0.8), Vector4(0, 1.9, 1.9, 0.8), Vector4(-6, 0.4, 0.5, 0.8)], STEEL, 8, Color.TRANSPARENT, side)
		props.append(Vector3(13, side, 0.8))
	_tail(-15, 17, 5.0, 1.0, main, accent)
	_roundels(1.4, 17.5, 2.6, 2.1, CREAM)
	_box(Vector3(6, 0, 2.8), Vector3(5, 2.6, 1.4), Color("9fc4cf"))
	_box(Vector3(-5, 0, 2.6), Vector3(3, 2.4, 1.2), DARK)
	_plane_outline(18, -21, 6, 50, 7, 17)


func _build_fortress(main: Color, accent: Color) -> void:
	_wing(12, 1.0, 92, 16, 8, 5.0, 3.0, main, accent)
	_loft([Vector4(36, 1.2, 1.4, 0), Vector4(31, 4.2, 4.2, 0), Vector4(10, 5.4, 5.8, 0.4), Vector4(-12, 4.4, 5.0, 0.6), Vector4(-38, 1.2, 1.8, 2.0)], main, 10)
	for side in [-31.0, -16.0, 16.0, 31.0]:
		_loft([Vector4(19, 1.4, 1.4, 1.6), Vector4(16, 3.0, 3.0, 1.6), Vector4(0, 2.6, 2.6, 1.6), Vector4(-7, 0.6, 0.6, 1.6)], STEEL, 8, Color.TRANSPARENT, side)
		props.append(Vector3(20, side, 1.6))
	_tail(-28, 34, 9, 2.2, main, accent)
	_box(Vector3(22, 0, 5.0), Vector3(9, 5, 2.4), Color("9fc4cf"))
	_loft([Vector4(9, 0.5, 0.5, 7), Vector4(7, 3, 2, 7), Vector4(2, 3, 2, 7), Vector4(0, 0.5, 0.5, 7)], DARK, 8)
	_loft([Vector4(-9, 0.5, 0.5, 6.4), Vector4(-11, 3, 2, 6.4), Vector4(-15, 3, 2, 6.4), Vector4(-17, 0.5, 0.5, 6.4)], DARK, 8)
	_roundels(3.5, 38, 3.6, 3.2, CREAM)
	prop_radius = 7.0
	_plane_outline(36, -38, 12, 92, 14, 34)


func _build_glider(main: Color, accent: Color) -> void:
	_wing(4.5, 1.6, 54, 4.8, 2.4, 1.0, 3.0, main, accent)
	_loft([Vector4(14, 0.4, 0.5, 0), Vector4(11, 1.5, 1.6, 0), Vector4(3, 1.6, 1.8, 0.2), Vector4(-4, 0.8, 0.9, 0.4), Vector4(-14, 0.35, 0.5, 0.7)], main)
	_tail(-11, 12, 3.0, 1.0, main, accent)
	_box(Vector3(6, 0, 1.7), Vector3(4.6, 1.9, 0.9), Color("9fc4cf"))
	_plane_outline(14, -14, 4.5, 54, 4, 12)


func _build_gyro(main: Color, accent: Color) -> void:
	_loft([Vector4(9, 0.5, 0.6, 0), Vector4(7, 2.0, 2.1, 0), Vector4(0, 2.3, 2.6, 0), Vector4(-5, 0.9, 1.0, 0.2), Vector4(-12, 0.4, 0.5, 0.6)], main)
	_wing(1.5, -0.6, 11, 3.0, 2.6, 0.2, 0.4, accent, main)
	_tail(-9, 8, 3.0, 0.6, main, accent)
	_box(Vector3(1.0, 0, 2.4), Vector3(3.6, 2.4, 1.0), DARK)
	_box(Vector3(0, 0, 4.2), Vector3(0.9, 0.9, 3.6), STEEL)
	props = [Vector3(9.6, 0, 0)]
	prop_radius = 3.6
	rotor_radius = 15.0
	_plane_outline(9, -12, 1.5, 12, 3, 8)


func _build_rocket(main: Color, accent: Color) -> void:
	_wing(5, 0.6, 32, 7.0, 3.2, 4.0, 1.6, main, accent)
	_loft([Vector4(14, 0.3, 0.3, 0), Vector4(11, 1.5, 1.6, 0), Vector4(3, 2.0, 2.2, 0), Vector4(-6, 1.7, 1.8, 0.1), Vector4(-14, 0.9, 1.0, 0.4)], main)
	for side in [-5.0, 5.0]:
		_loft([Vector4(5, 0.2, 0.2, -0.6), Vector4(2, 1.0, 1.0, -0.6), Vector4(-6, 1.0, 1.0, -0.6), Vector4(-7, 0.6, 0.6, -0.6)], accent, 6, CREAM, side)
	_tail(-10, 13, 4.4, 0.8, main, accent)
	_roundels(0.8, 11, 2.0, 1.6, CREAM)
	_box(Vector3(0.5, 0, 2.1), Vector3(3.6, 1.9, 1.0), Color("9fc4cf"))
	props = [Vector3(14.2, 0, 0)]
	_plane_outline(14, -14, 5, 32, 6, 13)


func _build_balloon(main: Color, accent: Color) -> void:
	_box(Vector3(0, 0, -24), Vector3(8, 7, 6), WOOD)
	for corner in [Vector2(3.5, 3), Vector2(3.5, -3), Vector2(-3.5, 3), Vector2(-3.5, -3)]:
		var c: Vector2 = corner
		_quad(Vector3(c.x, c.y, -21), Vector3(c.x * 2.6, c.y * 2.6, -4), Vector3(c.x * 2.6, c.y * 2.6 + 0.5, -4), Vector3(c.x, c.y + 0.5, -21), DARK)
	var gores: int = 16
	var rings: Array[Vector2] = [Vector2(5, -8), Vector2(14, 0), Vector2(21, 9), Vector2(23, 17), Vector2(20, 27), Vector2(12, 34), Vector2(0.5, 37)]
	for i in rings.size() - 1:
		for g in gores:
			var a: Vector2 = Vector2.from_angle(TAU * g / gores)
			var b: Vector2 = Vector2.from_angle(TAU * (g + 1) / gores)
			var lo: Vector2 = rings[i]
			var hi: Vector2 = rings[i + 1]
			_quad(Vector3(a.x * lo.x, a.y * lo.x, lo.y), Vector3(b.x * lo.x, b.y * lo.x, lo.y),
				Vector3(b.x * hi.x, b.y * hi.x, hi.y), Vector3(a.x * hi.x, a.y * hi.x, hi.y), main if g % 2 == 0 else accent)
	for i in 18:
		outline.append(Vector2.from_angle(TAU * i / 18) * 23)


# The glider's tail balloon: a striped teardrop with its neck at the origin.
func _build_tow_balloon(main: Color, accent: Color) -> void:
	var gores: int = 12
	var rings: Array[Vector2] = [Vector2(1.5, 0), Vector2(9, 7), Vector2(15, 16), Vector2(16, 23), Vector2(12, 31), Vector2(5, 35), Vector2(0.4, 36)]
	for i in rings.size() - 1:
		for g in gores:
			var a: Vector2 = Vector2.from_angle(TAU * g / gores)
			var b: Vector2 = Vector2.from_angle(TAU * (g + 1) / gores)
			_quad(Vector3(a.x * rings[i].x, a.y * rings[i].x, rings[i].y), Vector3(b.x * rings[i].x, b.y * rings[i].x, rings[i].y),
				Vector3(b.x * rings[i + 1].x, b.y * rings[i + 1].x, rings[i + 1].y), Vector3(a.x * rings[i + 1].x, a.y * rings[i + 1].x, rings[i + 1].y), main if g % 2 == 0 else accent)
	for i in 14:
		outline.append(Vector2.from_angle(TAU * i / 14) * 16)


func _hull(length: float, radius: float, main: Color, accent: Color, sides: int) -> void:
	var ribs: Array[Vector4] = []
	for i in 11:
		var t: float = i / 10.0
		var r: float = radius * maxf(pow(sin(PI * pow(t, 0.8)), 0.6), 0.03)
		ribs.append(Vector4(length * (0.5 - t), r, r, 0))
		outline.append(Vector2(length * (0.5 - t), r))
	for i in range(9, 0, -1):
		outline.append(Vector2(length * (0.5 - i / 10.0), -ribs[i].y))
	_loft(ribs, main, sides, accent)


func _build_airship(main: Color, accent: Color) -> void:
	_box(Vector3(12, 0, -36), Vector3(52, 13, 11), WOOD)
	_hull(230, 32, main, accent, 14)
	_wing(-72, 0, 92, 30, 16, 10, 0, WOOD, accent)
	_quad(Vector3(-70, 0, 20), Vector3(-92, 0, 50), Vector3(-108, 0, 50), Vector3(-104, 0, 12), WOOD)
	for side in [-38.0, 38.0]:
		_loft([Vector4(10, 1, 1, -14), Vector4(6, 4, 4, -14), Vector4(-8, 3, 3, -14)], STEEL, 8, Color.TRANSPARENT, side)
		props.append(Vector3(12, side, -14))
	prop_radius = 9.0


func _build_warship(main: Color, accent: Color) -> void:
	_box(Vector3(60, 0, -50), Vector3(60, 16, 14), DARK)
	_hull(330, 45, main, accent, 16)
	_wing(-104, 0, 136, 44, 24, 14, 0, accent, main)
	_quad(Vector3(-100, 0, 30), Vector3(-130, 0, 78), Vector3(-152, 0, 78), Vector3(-150, 0, 16), accent)
	for x in [40.0, -40.0]:
		for side in [-54.0, 54.0]:
			_box(Vector3(x - 5, side * 0.88, -12), Vector3(5, 16, 3), DARK)
			_loft([Vector4(x + 12, 1, 1, -14), Vector4(x + 8, 5, 5, -14), Vector4(x - 12, 4, 4, -14)], STEEL, 8, Color.TRANSPARENT, side)
			props.append(Vector3(x + 14, side, -14))
	prop_radius = 11.0


func _build_bird(main: Color, accent: Color) -> void:
	for side in [-1.0, 1.0]:
		_quad(Vector3(5, 0, 1), Vector3(9, side * 11, 1), Vector3(-1, side * 12, 1), Vector3(-5, 0, 1), main)
		_quad(Vector3(9, side * 11, 1), Vector3(1, side * 25, 1), Vector3(-6, side * 22, 1), Vector3(-1, side * 12, 1), accent)
	flap = [0, 0.45, 0.45, 0, 0.45, 1.0, 1.0, 0.45, 0, 0.45, 0.45, 0, 0.45, 1.0, 1.0, 0.45]
	_loft([Vector4(16, 0.3, 0.3, 1), Vector4(13, 1.6, 1.6, 1), Vector4(10, 1.7, 1.7, 0.6), Vector4(3, 3.0, 2.8, 0), Vector4(-7, 2.0, 1.8, 0), Vector4(-10, 1.2, 0.8, 0)], main)
	_quad(Vector3(-8, -1.6, 0), Vector3(-17, -5, 0), Vector3(-17, 5, 0), Vector3(-8, 1.6, 0), accent)
	_quad(Vector3(18, 0, 0.6), Vector3(15, 1.0, 1), Vector3(14.5, 0, 1.6), Vector3(15, -1.0, 1), Color("e2a93b"))
	_plane_outline(17, -16, 7, 48, 9, 9)


func _build_dragon_head(main: Color, accent: Color) -> void:
	_loft([Vector4(26, 1.5, 1.2, 0), Vector4(19, 4.5, 3.0, 0), Vector4(9, 7.0, 5.0, 1), Vector4(0, 9.0, 6.0, 0), Vector4(-9, 8.0, 6.0, 0)], main)
	for side in [-1.0, 1.0]:
		_quad(Vector3(5, side * 5, 5), Vector3(-15, side * 12, 9), Vector3(-17, side * 10, 9), Vector3(0, side * 3, 6), accent)
		_box(Vector3(10, side * 4.6, 4.5), Vector3(3, 2, 1.6), Color("ffd34d"))
		_quad(Vector3(23, side * 1.6, 1.5), Vector3(20, side * 5, 1.5), Vector3(18, side * 3, 2), Vector3(20, side * 1.4, 2), accent)
	_plane_outline(26, -14, 6, 26, 12, 8)
