class_name PlayerPilot
extends Node
# Reads the keyboard and mouse and works the controls of whichever craft this
# node is attached to. Nothing about how flying works lives here.

var craft: Craft
var _special_was_down: bool = false


func _ready() -> void:
	craft = get_parent()
	process_priority = -10  # decide before the craft moves


func _process(_delta: float) -> void:
	if Game.sky.input_locked or craft.carried:
		craft.turn_input = 0.0
		craft.climb_input = 0.0
		craft.arms.trigger = false
		craft.arms.bomb_trigger = false
		return
	craft.turn_input = _axis([KEY_A, KEY_LEFT], [KEY_D, KEY_RIGHT])
	craft.climb_input = _axis([KEY_W, KEY_UP], [KEY_S, KEY_DOWN]) * (-1.0 if Game.invert_climb else 1.0)
	craft.arms.trigger = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_physical_key_pressed(KEY_SPACE)
	# One button for whatever this craft's trick is, so there is no extra key to
	# learn: bombs for the big one, a flip for the light ones.
	var special: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_physical_key_pressed(KEY_F)
	craft.arms.bomb_trigger = special
	if special and not _special_was_down and not Game.sky.vitals.unconscious:
		craft.flip(craft.climb_input > 0.3)
	_special_was_down = special
	var mouse_spot: Vector2 = View.unproject(View.from_lens(craft.get_viewport().get_mouse_position()), craft.altitude)
	craft.arms.aim_direction = (mouse_spot - craft.pos).normalized()
	if Game.sky.vitals.unconscious:
		craft.turn_input = 0.0
		craft.climb_input = -0.8  # slumped on the stick: the dive is what saves you
		craft.arms.trigger = false


func _axis(minus: Array, plus: Array) -> float:
	var value: float = 0.0
	if minus.any(func(key: int) -> bool: return Input.is_physical_key_pressed(key)):
		value -= 1.0
	if plus.any(func(key: int) -> bool: return Input.is_physical_key_pressed(key)):
		value += 1.0
	return value


func _unhandled_input(event: InputEvent) -> void:
	if Game.sky.input_locked or craft.carried or not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.physical_keycode:
		KEY_Q:
			craft.flight.shift_gear(-1)
			Sounds.play("click")
		KEY_E:
			craft.flight.shift_gear(1)
			Sounds.play("click")
		KEY_C:
			craft.use_burst()
