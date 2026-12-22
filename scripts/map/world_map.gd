@tool
class_name WorldMap
extends Node2D
# The top of scenes/world_map.tscn. Everything placed under it becomes the world.

@export var title: String = ""  ## Name in the menu. Blank = the file name.
@export_multiline var blurb: String = ""

@export_group("Rules of this level")
@export var end_when_cleared: bool = false  ## Finish once every patrol and boss placed on the map is beaten.
@export var random_encounters: bool = false  ## Bandits that turn up by themselves, on top of any patrols you place.
@export var start_without_craft: bool = false  ## Begin in free fall.
@export var name_the_places: bool = false  ## Show an island's title the first time you come upon it.
@export var extra_money: int = 0
@export var starting_gear: PackedStringArray = []  ## Names from the id column of data/upgrades.csv, such as parachute or mask.

@export_group("What the editor shows (no effect on the game)")
@export_range(0.0, 62000.0, 500.0, "suffix:ft") var show_from: float = 0.0:
	set(value):
		show_from = value
		_refresh_pieces()
@export_range(0.0, 62000.0, 500.0, "suffix:ft") var show_to: float = 62000.0:
	set(value):
		show_to = value
		_refresh_pieces()

@export_group("Filler")
@export var scatter_rocks: int = 0  ## Small unnamed rocks added between your pieces for depth. They keep clear of runways. 0 = only what you placed.
@export var scatter_radius: float = 8500.0
@export var scatter_lowest: float = 4300.0  ## Heights the rocks are spread between. Most end up low.
@export var scatter_highest: float = 44300.0
@export var scatter_number: int = 1911  ## Same number, same rocks. Change it to deal a new hand.


# Lets you press F6 on a map in the editor and fly it straight away.
func _ready() -> void:
	if not Engine.is_editor_hint() and get_tree().current_scene == self:
		Game.level_path = scene_file_path
		get_tree().change_scene_to_file.call_deferred("res://scenes/sky.tscn")


func shows(height: float) -> bool:
	return height >= show_from and height <= show_to


func _refresh_pieces() -> void:
	for child in get_children():
		if child is MapPiece:
			child.refresh()


func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	# A faint grid, 1,000 ft to a square, and the edge of the scattered rocks.
	for i in range(-18, 19):
		var tone := Color(1, 1, 1, 0.16 if i == 0 else 0.06)
		draw_line(Vector2(i * 1000, -18000), Vector2(i * 1000, 18000), tone, 8.0)
		draw_line(Vector2(-18000, i * 1000), Vector2(18000, i * 1000), tone, 8.0)
	draw_arc(Vector2.ZERO, scatter_radius, 0, TAU, 96, Color(1, 1, 1, 0.12), 14.0)
