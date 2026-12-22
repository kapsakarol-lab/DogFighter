class_name Approach
extends Node2D
# The see-through chevrons leading down to a runway, one set for each end. They
# spread like a funnel, because that is the shape of the space you can land from.
# The end you would land at turns green.

@export var chevron_count: int = 7
@export var spacing: float = 205.0

var island: Island
var chevrons: Array[Chevron] = []


class Chevron extends WorldEntity:
	var ready_to_land: bool = false
	var turn: float = 0.0
	var half_width: float = 62.0

	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, turn)
		var tone: Color = Color(0.45, 1.0, 0.5, 0.75) if ready_to_land else Color(1.0, 0.86, 0.35, 0.5)
		tone.a *= clampf(130.0 / half_width, 0.35, 1.0)  # the wide ones would shout otherwise
		var deep: float = 30.0 + half_width * 0.12
		draw_polyline(PackedVector2Array([Vector2(-deep, -half_width), Vector2(14, 0), Vector2(-deep, half_width)]), tone, 9.0)


func _init(for_island: Island) -> void:
	island = for_island


func _ready() -> void:
	for down in [island.strip_heading, island.strip_heading + PI]:
		for i in chevron_count:
			var chevron := Chevron.new()
			var out: float = 70.0 + i * spacing
			chevron.pos = island.pos - Vector2.from_angle(down) * (island.strip_length * 0.5 + out)
			chevron.altitude = island.altitude + 14.0 + out * 0.1
			chevron.turn = down
			chevron.half_width = 50.0 + out * Rules.landing_width_growth * 0.6
			add_child(chevron)
			chevrons.append(chevron)


func _process(_delta: float) -> void:
	var near: bool = is_instance_valid(Game.player) and Game.player.pos.distance_to(island.pos) < 3500.0 and absf(Game.player.altitude - island.altitude) < 1500.0
	visible = near
	if not near:
		return
	var way: LandingPath = Game.sky._landing_now if Game.sky._landing_now != null else Game.sky.landing
	for chevron in chevrons:
		var ok: bool = way != null and way.island == island and absf(angle_difference(way.heading_down, chevron.turn)) < 0.1
		if chevron.ready_to_land != ok:
			chevron.ready_to_land = ok
			chevron.queue_redraw()
