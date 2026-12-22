class_name Look
extends RefCounted
# Shared style for menus: brass, ink and old paper.

const INK := Color("2a2320")
const PAPER := Color("f0e2bd")
const BRASS := Color("c79a3f")
static var _theme: Theme


static func _flat(fill: Color, edge: Color, width: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(width)
	box.set_corner_radius_all(3)
	box.content_margin_left = 14
	box.content_margin_right = 14
	box.content_margin_top = 7
	box.content_margin_bottom = 7
	return box


static func theme() -> Theme:
	if _theme != null:
		return _theme
	_theme = Theme.new()
	_theme.default_font = load("res://assets/fonts/hud.ttf")
	_theme.default_font_size = 20
	_theme.set_stylebox("normal", "Button", _flat(Color("4a3a2c"), BRASS.darkened(0.25), 1))
	_theme.set_stylebox("hover", "Button", _flat(Color("6a5238"), BRASS, 2))
	_theme.set_stylebox("pressed", "Button", _flat(Color("8a6a40"), BRASS, 2))
	_theme.set_stylebox("disabled", "Button", _flat(Color("3a312a"), Color("4c4037"), 1))
	_theme.set_stylebox("focus", "Button", _flat(Color.TRANSPARENT, Color("ffe27a"), 2))
	_theme.set_color("font_color", "Button", PAPER)
	_theme.set_color("font_hover_color", "Button", Color.WHITE)
	_theme.set_color("font_disabled_color", "Button", Color("8f8272"))
	_theme.set_color("font_color", "Label", PAPER)
	_theme.set_stylebox("panel", "PanelContainer", _flat(Color(INK, 0.94), BRASS, 2))
	return _theme


static func heading(text: String, px: int = 40) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", load("res://assets/fonts/title.ttf"))
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", Color("ffcf5c"))
	return label


static func note(text: String, px: int = 17, tone: Color = Color("c9b98f")) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", tone)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


static func button(text: String, action: Callable, enabled: bool = true) -> Button:
	var result := Button.new()
	result.text = text
	result.disabled = not enabled
	result.pressed.connect(func() -> void: Sounds.play("click"))
	result.pressed.connect(action)
	return result
