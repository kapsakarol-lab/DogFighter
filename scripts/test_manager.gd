extends Node2D

# Temporary test-completion scaffold — not a real win/loss system, just a
# quick way to see "all enemies gone" or "player died" while testing. Counts
# enemies present at the start and listens for each one leaving the tree;
# player.gd calls announce() directly on death. Rip this out once real
# objectives/conditions exist.

@export var win_text: String = "Test Completed"
@export var death_text: String = "Test Completed: You died"
@export var craft_select_scene_path: String = "res://scenes/craft_select.tscn"

var _enemies_remaining: int = 0
var _game_over: bool = false  # guards against both conditions firing (e.g. last enemy and player dying the same frame)

@onready var announcement_label: Label = $CanvasLayer/AnnouncementLabel
@onready var restart_button: Button = $CanvasLayer/RestartButton


func _ready() -> void:
	add_to_group("test_manager")  # lets player.gd find this without a hand-wired reference
	var enemies := get_tree().get_nodes_in_group("enemies")
	_enemies_remaining = enemies.size()
	for enemy in enemies:
		enemy.tree_exited.connect(_on_enemy_removed)
	restart_button.pressed.connect(_on_restart_pressed)


func _on_enemy_removed() -> void:
	if _game_over:
		return
	_enemies_remaining -= 1
	if _enemies_remaining <= 0:
		announce(win_text)


# Public — player.gd calls this directly on death, with its own message.
func announce(text: String) -> void:
	if _game_over:
		return
	_game_over = true
	announcement_label.text = text
	announcement_label.visible = true
	restart_button.visible = true
	get_tree().paused = true  # freezes all _process/_physics_process — the simplest "end the game" for a test
	# restart_button itself is process_mode = ALWAYS (set in main.tscn) so it
	# still receives clicks while the tree is paused.


func _on_restart_pressed() -> void:
	get_tree().paused = false  # must unpause before leaving, or the new scene loads frozen too
	get_tree().change_scene_to_file(craft_select_scene_path)
