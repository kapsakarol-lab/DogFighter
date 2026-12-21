class_name Approach
extends Node2D
# The see-through chevrons leading to a runway. Each hangs at its own height, so
# when you are on the right slope they line up and pass just underneath you.

var island: Island
var chevrons: Array[Chevron] = []


class Chevron extends WorldEntity:
	var ready_to_land: bool = false
	var turn: float = 0.0

	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, turn)
		var tone: Color = Color(0.45, 1.0, 0.5, 0.75) if ready_to_land else Color(1.0, 0.86, 0.35, 0.5)
		draw_polyline(PackedVector2Array([Vector2(-22, -62), Vector2(14, 0), Vector2(-22, 62)]), tone, 9.0)


func _init(for_island: Island) -> void:
	island = for_island


func _ready() -> void:
	for i in 7:
		var chevron := Chevron.new()
		var back: float = 70.0 + i * 125.0
		chevron.pos = island.strip_start() - Vector2.from_angle(island.strip_heading) * back
		chevron.altitude = island.altitude + 14.0 + i * 13.0
		chevron.turn = island.strip_heading
		add_child(chevron)
		chevrons.append(chevron)


func _process(_delta: float) -> void:
	var near: bool = is_instance_valid(Game.player) and Game.player.pos.distance_to(island.pos) < 3500.0 and absf(Game.player.altitude - island.altitude) < 1500.0
	visible = near
	if not near:
		return
	var ok: bool = island.can_land(Game.player)
	for chevron in chevrons:
		if chevron.ready_to_land != ok:
			chevron.ready_to_land = ok
			chevron.queue_redraw()
