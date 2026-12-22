class_name Clouds
extends Node2D
# Clouds at every height, each a clump of puffs that are themselves at slightly
# different heights. Climbing up through one is the strongest single cue that
# you are gaining altitude, so there is nearly always one near your level.

@export var cell_size: Vector3 = Vector3(1350, 1350, 560)  ## Average spacing. Smaller = cloudier.
@export var chance: float = 0.72
@export var puffs_min: int = 5
@export var puffs_max: int = 10
@export var opacity: float = 0.8
@export var depth_below: float = 3300.0
@export var solid_within: float = 450.0  ## Clouds nearer to your height than this get full depth.


class Lump extends Sprite2D:
	var at: Vector2
	var height: float
	var size: float
	var tone: Color


# One cloud. Close to your level every puff is placed by its own height, which is
# what makes climbing through a cloud look solid. Far below nobody can tell, so
# the whole clump moves as one piece. That saves most of the work in a wide view.
class Clump extends Node2D:
	var puffs: Array[Lump] = []
	var at: Vector2
	var height: float
	var as_one: bool = false


var _live: Dictionary = {}  # which grid cell -> its Clump, or null for clear sky
var _spare: Array[Lump] = []
var _clock: float = 0.0


func _ready() -> void:
	View.camera_moved.connect(_place)


func _process(delta: float) -> void:
	_clock -= delta
	if _clock <= 0.0:
		_clock = 0.4
		_refresh_cells()


# The same cell always grows the same cloud, so clouds stay put when you circle back.
func _refresh_cells() -> void:
	var wanted: Dictionary = {}
	var top: int = floori((View.cam_alt + 420.0) / cell_size.z)
	var bottom: int = floori((View.cam_alt - depth_below) / cell_size.z)
	for cz in range(maxi(bottom, 1), top + 1):
		var reach: float = View.visible_radius(cz * cell_size.z) + 500.0
		var lo: Vector2i = Vector2i(((View.cam_pos - Vector2(reach, reach)) / cell_size.x).floor())
		var hi: Vector2i = Vector2i(((View.cam_pos + Vector2(reach, reach)) / cell_size.x).floor())
		for cx in range(lo.x, hi.x + 1):
			for cy in range(lo.y, hi.y + 1):
				wanted[Vector3i(cx, cy, cz)] = true
	for cell in _live.keys():
		if not wanted.has(cell):
			if _live[cell] != null:
				var clump: Clump = _live[cell]
				for puff in clump.puffs:
					clump.remove_child(puff)
					_spare.append(puff)
				clump.queue_free()
			_live.erase(cell)
	for cell in wanted:
		if not _live.has(cell):
			_live[cell] = _grow(cell)


func _grow(cell: Vector3i) -> Clump:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(cell)
	var height: float = cell.z * cell_size.z
	# Thinner and rarer with altitude: above 40,000 ft there is almost nothing.
	if dice.randf() > chance * lerpf(1.0, 0.25, clampf(height / 45000.0, 0.0, 1.0)):
		return null
	var clump := Clump.new()
	var center := Vector3((cell.x + dice.randf()) * cell_size.x, (cell.y + dice.randf()) * cell_size.y, height + dice.randf() * cell_size.z)
	clump.at = Vector2(center.x, center.y)
	clump.height = center.z + 35.0
	var stretch: float = dice.randf_range(70, 210)
	var direction: Vector2 = Vector2.from_angle(dice.randf() * TAU)
	var count: int = dice.randi_range(puffs_min, puffs_max)
	for i in count:
		var t: float = float(i) / count - 0.5
		var puff: Lump = _spare.pop_back() if not _spare.is_empty() else Lump.new()
		puff.texture = Art.cloud_puff()
		var out: Vector2 = direction * t * stretch * 2.4 + direction.orthogonal() * dice.randf_range(-0.5, 0.5) * stretch
		var rise: float = dice.randf_range(0.0, 1.0)
		puff.at = Vector2(center.x, center.y) + out
		puff.height = center.z + rise * 70.0
		puff.size = dice.randf_range(0.55, 1.0) * stretch * (1.0 - absf(t)) * 2.3 / 128.0
		puff.tone = Color(0.80, 0.86, 0.92).lerp(Color(1, 0.99, 0.96), rise)  # lit on top, shaded below
		puff.visible = true
		clump.puffs.append(puff)
		clump.add_child(puff)
	add_child(clump)
	return clump


func _place() -> void:
	var foot: float = View.pixels_per_foot()
	for cell in _live:
		if _live[cell] == null:
			continue
		var clump: Clump = _live[cell]
		var size: float = View.scale_at(clump.height) * foot
		var spot: Vector2 = View.project(clump.at, clump.height)
		var above: float = clump.height - View.cam_alt
		clump.visible = above > -depth_below and View.is_on_screen(spot, 620.0 * size)
		if not clump.visible:
			continue
		var together: bool = above < -solid_within
		if together:
			if not clump.as_one:
				for puff in clump.puffs:
					puff.position = puff.at - clump.at
					puff.scale = Vector2(puff.size, puff.size)
					puff.z_index = 0
					puff.modulate = puff.tone
					puff.visible = true
			clump.position = spot
			clump.scale = Vector2(size, size)
			clump.z_index = View.depth_index(clump.height)
			clump.modulate.a = opacity * smoothstep(-depth_below, -depth_below * 0.8, above)
		else:
			if clump.as_one:
				clump.position = Vector2.ZERO
				clump.scale = Vector2.ONE
				clump.z_index = 0
				clump.modulate.a = 1.0
			_place_puffs(clump, foot)
		clump.as_one = together


func _place_puffs(clump: Clump, foot: float) -> void:
	for puff in clump.puffs:
		var above: float = puff.height - View.cam_alt
		var alpha: float = opacity
		if above > -30.0:  # at or over your level: thin out so the fight stays visible
			alpha *= lerpf(1.0, 0.36, clampf((above + 30.0) / 130.0, 0.0, 1.0)) * (1.0 - smoothstep(200.0, 400.0, above))
		puff.visible = alpha > 0.01
		if not puff.visible:
			continue
		var s: float = puff.size * View.scale_at(puff.height) * foot
		puff.position = View.project(puff.at, puff.height)
		puff.scale = Vector2(s, s)
		puff.z_index = View.depth_index(puff.height)
		puff.modulate = Color(puff.tone, alpha)


func _exit_tree() -> void:
	for puff in _spare:  # these are parked outside the scene, so nothing else frees them
		puff.free()
	_spare.clear()
