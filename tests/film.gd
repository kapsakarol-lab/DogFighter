extends Node
# Flies the game from a script and saves pictures. For checking looks without a
# person at the keyboard:
#   godot --fixed-fps 60 res://tests/film.tscn -- <level file name> <craft> <folder> "0.5:+S 2:-S 2:shot 3:quit"
# +KEY presses, -KEY releases, shot saves a frame, set:x=y sets a Game property.

var _steps: Array[PackedStringArray] = []
var _time: float = 0.0
var _folder: String
var _shots: int = 0


func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if get_parent() == get_tree().root and get_tree().current_scene == self:
		var worker := Node.new()
		worker.set_script(get_script())
		worker.process_mode = Node.PROCESS_MODE_ALWAYS
		get_tree().root.add_child.call_deferred(worker)
		Game.level_path = "res://scenes/levels/%s.tscn" % args[0] if args[0] != "world_map" else "res://scenes/world_map.tscn"
		Game.craft_id = args[1]
		seed(7)
		get_tree().change_scene_to_file.call_deferred("res://scenes/hangar.tscn" if args[0] == "hangar" else "res://scenes/sky.tscn")
		return
	_folder = args[2]
	for step in args[3].split(" ", false):
		_steps.append(step.split(":", true, 1))


func _process(delta: float) -> void:
	_time += delta
	while not _steps.is_empty() and _time >= _steps[0][0].to_float():
		_do(_steps.pop_front()[1])


func _do(what: String) -> void:
	if what == "quit":
		get_tree().quit()
	elif what == "shot" or what == "stat":
		if what == "shot":
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("%s/%02d.jpg" % [_folder, _shots], 0.9)
			_shots += 1
		var p: Craft = Game.player
		if is_instance_valid(p):
			print("t=%.1f alt=%.0f spd=%.0f vs=%.0f pitch=%.2f cpu_ms=%.1f crafts=%d nodes=%d" % [_time, p.altitude, p.flight.speed, p.vertical_speed, p.flight.pitch, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Game.crafts.size(), get_tree().get_node_count()])
	elif what.begins_with("call="):
		var expression := Expression.new()
		expression.parse(what.substr(5).replace("~", " "), ["Game", "View", "Table", "Fittings"])
		expression.execute([Game, View, Table, Fittings], self)
		if expression.has_execute_failed():
			print("call failed: ", expression.get_error_text())
	else:
		var event := InputEventKey.new()
		event.physical_keycode = OS.find_keycode_from_string(what.substr(1))
		event.pressed = what[0] == "+"
		Input.parse_input_event(event)
