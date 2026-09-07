extends Node

# Autoload singleton (registered in project.godot [autoload]). Carries the
# chosen craft from the select menu into the flight scene — change_scene_to_file()
# has no way to pass arguments directly, so this is the bridge between them.
var selected_craft_id: String = "red_baron"
