extends Control

@export var craft_stats_path: String = "res://data/craft_stats.csv"
@export var flight_scene_path: String = "res://scenes/main.tscn"

@onready var button_list: VBoxContainer = $CenterContainer/VBoxContainer


func _ready() -> void:
	for option in CraftStatsLoader.list_craft_options(craft_stats_path):
		var button := Button.new()
		button.text = option["display_name"]
		button.pressed.connect(_on_craft_chosen.bind(option["id"]))
		button_list.add_child(button)


func _on_craft_chosen(craft_id: String) -> void:
	GameState.selected_craft_id = craft_id
	get_tree().change_scene_to_file(flight_scene_path)
