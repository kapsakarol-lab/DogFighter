class_name MerchantPilot
extends Node
# A cargo airship on an endless loop: around in a circle, up and down between
# two heights. Hitch a ride and it climbs in earnest.

@export var circle_radius: float = 1500.0
@export var lift_climb_fps: float = 95.0  ## Climb speed while carrying you.

var home: Vector2
var low: float = 5500.0
var high: float = 11500.0
var lift_mode: bool = false
var _climbing: bool = true
var _normal_climb: float = 0.0


func _ready() -> void:
	process_priority = -10
	_normal_climb = get_parent().stats.climb_fps


func at_top() -> bool:
	return get_parent().altitude > high - 60.0


func _process(_delta: float) -> void:
	var craft: Craft = get_parent()
	var out: Vector2 = craft.pos - home
	var ahead: Vector2 = home + out.normalized().rotated(0.5) * circle_radius
	craft.turn_input = clampf(angle_difference(craft.flight.heading, (ahead - craft.pos).angle()) * 2.0, -1.0, 1.0)
	if craft.altitude > high:
		_climbing = false
	elif craft.altitude < low:
		_climbing = true
	craft.stats.climb_fps = lift_climb_fps if lift_mode else _normal_climb
	craft.climb_input = 1.0 if lift_mode or _climbing else -0.6
	for island in Game.islands:  # edge around rock rather than through it
		if island.is_solid_at(craft.pos + craft.velocity * 3.0, craft.altitude):
			craft.climb_input = 1.0
			craft.turn_input = 1.0
