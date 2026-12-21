class_name Shadows
extends Node2D
# Craft shadows on island tops. The gap between a craft and its shadow IS its
# height over the ground, which is the oldest trick there is for showing it.

@export var sun_slant: Vector2 = Vector2(0.34, 0.42)  ## How far a shadow moves sideways per foot of height.
@export var darkness: float = 0.42
@export var fade_height: float = 1100.0

var _pool: Array[Polygon2D] = []


func _ready() -> void:
	View.camera_moved.connect(_cast)


func _cast() -> void:
	var used: int = 0
	for craft in Game.crafts:
		for island in Game.islands:
			var gap: float = craft.altitude - island.altitude
			if gap < 0.0 or gap > fade_height or not island.visible:
				continue
			var at: Vector2 = craft.pos + sun_slant * gap
			var ground: float = island.surface_at(at)
			if ground > craft.altitude or ground < 0.0:
				continue
			if ground > island.altitude:  # landed on a hill: the drop is shorter there
				at = craft.pos + sun_slant * (craft.altitude - ground)
			if used >= _pool.size():
				_pool.append(Polygon2D.new())
				add_child(_pool[used])
			var shadow: Polygon2D = _pool[used]
			used += 1
			shadow.visible = true
			shadow.polygon = craft.airframe.mesh.outline
			shadow.position = View.project(at, ground)
			shadow.scale = Vector2.ONE * View.scale_at(ground) * View.pixels_per_foot()
			shadow.rotation = craft.flight.heading
			shadow.z_index = View.depth_index(ground) + 1
			shadow.color = Color(0.05, 0.06, 0.12, darkness * (1.0 - gap / fade_height))
			break
	for i in range(used, _pool.size()):
		_pool[i].visible = false
