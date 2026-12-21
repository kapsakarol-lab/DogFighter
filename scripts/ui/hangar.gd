extends Control
# First screen: pick a craft, pick a level.

@export_file("*.tscn") var sky_scene: String = "res://scenes/sky.tscn"

var _preview: Airframe
var _info: Label
var _name: Label
var _craft_buttons: Dictionary = {}
var _clock: float = 0.0


func _ready() -> void:
	theme = Look.theme()
	var back := ColorRect.new()
	back.color = Color("33566b")
	back.set_anchors_preset(PRESET_FULL_RECT)
	add_child(back)
	var page := HBoxContainer.new()
	page.set_anchors_preset(PRESET_FULL_RECT)
	page.offset_left = 44
	page.offset_top = 36
	page.offset_right = -44
	page.offset_bottom = -36
	page.add_theme_constant_override("separation", 40)
	add_child(page)

	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 250
	left.add_theme_constant_override("separation", 8)
	page.add_child(left)
	left.add_child(Look.heading("Choose a craft", 28))
	for row in CraftStats.playable_rows():
		var button: Button = Look.button(row["display_name"], _choose.bind(row["id"]))
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_craft_buttons[row["id"]] = button
		left.add_child(button)

	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = SIZE_EXPAND_FILL
	page.add_child(middle)
	_name = Look.heading("", 44)
	middle.add_child(_name)
	_info = Look.note("", 20, Look.PAPER)
	middle.add_child(_info)

	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 350
	page.add_child(right)
	right.add_child(Look.heading("Choose a level", 28))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	for level in Levels.all():
		var button: Button = Look.button(level["title"], _start.bind(level["path"]))
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		list.add_child(button)
		list.add_child(Look.note(level["blurb"], 15, Color("dfe6da")))
		if level["path"] == Game.level_path:
			button.grab_focus.call_deferred()
	_choose(Game.craft_id)


func _choose(craft_id: String) -> void:
	Game.craft_id = craft_id
	for id in _craft_buttons:
		_craft_buttons[id].add_theme_color_override("font_color", Color("ffcf5c") if id == craft_id else Look.PAPER)
	var sample: Craft = Craft.create(craft_id, "player", Vector2.ZERO, 0.0)
	var s: CraftStats = sample.stats
	_name.text = s.display_name
	var climb: String = "always sinking" if s.climb_fps < 0.0 else "%s ft/min" % Format.thousands(s.climb_fps * 60.0)
	_info.text = "%s\n\nTop speed: %s\nClimb: %s\nCeiling: %s ft\nTurning: %d degrees/sec\nStarting money: $%d" % [s.blurb,
		"%d ft/s" % s.top_speed() if s.kind != "balloon" else "the wind's", climb, Format.thousands(s.ceiling), s.turn_rate_deg, s.start_money]
	if _preview != null:
		_preview.queue_free()
	_preview = sample.airframe
	sample.remove_child(_preview)
	sample.free()
	add_child(_preview)
	_preview.scale = Vector2.ONE * clampf(230.0 / s.length_ft, 2.6, 7.0)


# The preview rocks through its banks and climbs so you can see its shape.
func _process(delta: float) -> void:
	_clock += delta
	if _preview != null:
		_preview.position = Vector2(size.x * 0.46, size.y * 0.74)
		_preview.rotation = -PI * 0.5 + sin(_clock * 0.4) * 0.35
		_preview.bank = sin(_clock * 1.1) * 0.8
		_preview.pitch = sin(_clock * 0.7) * 0.35


func _start(level_path: String) -> void:
	Game.level_path = level_path
	get_tree().change_scene_to_file(sky_scene)
