class_name EndPanel
extends Control
# Pause menu and end-of-run summary.

@export_file("*.tscn") var hangar_scene: String = "res://scenes/hangar.tscn"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = Look.theme()
	visible = false


func show_pause() -> void:
	get_tree().paused = true
	_build("Paused", "", true)


func show_cleared() -> void:
	get_tree().paused = true
	_build("Level cleared", "Brought down: %d\nTime: %d min %02d sec\nCraft left: %d%%" % [Game.kills, int(Game.seconds / 60.0), int(Game.seconds) % 60,
		roundi(Game.player.damage.total_left() * 100.0)], true)


func show_end(reason: String) -> void:
	get_tree().paused = true
	var minutes: int = int(Game.seconds / 60.0)
	_build("Run over", "%s\n\nHighest: %s ft\nBrought down: %d\nEarned: $%d\nTime: %d min %02d sec" % [reason,
		Format.thousands(Game.highest), Game.kills, Game.earned, minutes, int(Game.seconds) % 60], false)


func _build(title: String, body: String, can_resume: bool) -> void:
	visible = true
	for child in get_children():
		child.queue_free()
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.04, 0.05, 0.55)
	shade.set_anchors_preset(PRESET_FULL_RECT)
	add_child(shade)
	var middle := CenterContainer.new()
	middle.set_anchors_preset(PRESET_FULL_RECT)
	add_child(middle)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 420
	middle.add_child(panel)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	panel.add_child(page)
	page.add_child(Look.heading(title, 46))
	if body != "":
		page.add_child(Look.note(body, 22, Look.PAPER))
	if can_resume:
		var resume: Button = Look.button("Keep flying", _resume)
		page.add_child(resume)
		if title == "Paused":  # after a fight, a stray Space should not close this
			resume.grab_focus.call_deferred()
		page.add_child(Look.button("Stick: %s" % ("W climbs, S dives" if Game.invert_climb else "S climbs, W dives"), func() -> void:
			Game.invert_climb = not Game.invert_climb
			show_pause()))
	if Rules.replay_on and Game.subject() != null or not can_resume:
		page.add_child(Look.button("Watch the last few seconds" if title == "Paused" else "Watch it again", _watch.bind(title == "Paused")))
	page.add_child(Look.button("Start again", func() -> void:
		get_tree().paused = false
		get_tree().reload_current_scene()))
	page.add_child(Look.button("Back to the hangar", func() -> void:
		get_tree().paused = false
		get_tree().change_scene_to_file(hangar_scene)))


func _watch(just_now: bool) -> void:
	var replay: Replay = Game.sky.replay
	replay.play(replay.just_now() if just_now else replay.shown, true)
	if replay.playing:
		visible = false
		await replay.finished
		visible = true


func _resume() -> void:
	visible = false
	get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if visible and not Game.sky.input_locked and event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_resume()
