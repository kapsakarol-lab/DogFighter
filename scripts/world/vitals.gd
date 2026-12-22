class_name Vitals
extends Node
# What height does to the pilot's body. Each threat can be answered by the craft
# (a cabin) or by the pilot (gear). Cabins stop helping the instant you leave them.

const CABIN_LEVELS: Dictionary = {"none": 0, "insulated": 1, "sealed": 2, "pressurised": 3}

var cold: float = 0.0  # all three run 0..1
var oxygen_debt: float = 0.0
var pressure: float = 0.0
var unconscious: bool = false
var _warned: Dictionary = {}


func is_safe_from(threat: String) -> bool:
	var cabin: int = 0
	if is_instance_valid(Game.player):
		cabin = CABIN_LEVELS[Game.player.stats.cabin]
	match threat:
		"cold": return cabin >= 1 or Game.gear.has("jacket") or Game.gear.has("suit")
		"oxygen": return cabin >= 2 or Game.gear.has("mask") or Game.gear.has("suit")
	return cabin >= 3 or Game.gear.has("suit")


func _process(delta: float) -> void:
	var body: WorldEntity = Game.subject()
	if body == null or Game.sky.input_locked:
		return
	cold = _drift(cold, "cold", body.altitude, Rules.cold_altitude, Rules.cold_seconds, delta)
	oxygen_debt = _drift(oxygen_debt, "oxygen", body.altitude, Rules.oxygen_altitude, Rules.oxygen_seconds, delta)
	pressure = _drift(pressure, "pressure", body.altitude, Rules.pressure_altitude, Rules.pressure_seconds, delta)
	if oxygen_debt >= 1.0 and not unconscious:
		unconscious = true
		Game.say("You have blacked out!", Game.BAD)
	elif unconscious and oxygen_debt < 0.72:
		unconscious = false
		Game.say("You come to.", Game.GOOD)
	if is_instance_valid(Game.player):
		Game.player.roughness = clampf(1.0 - cold * 0.6 - oxygen_debt * 0.4, 0.15, 1.0)
	if pressure >= 1.0:
		Game.sky.end_run("Your blood boiled at %s feet." % Format.thousands(body.altitude))


func _drift(value: float, threat: String, altitude: float, line: float, seconds: float, delta: float) -> float:
	if altitude < line or is_safe_from(threat):
		return maxf(value - delta / Rules.exposure_recovery_seconds, 0.0)
	if not _warned.has(threat):
		_warned[threat] = true
		Game.say({"cold": "It is getting cold. Your hands are stiffening.", "oxygen": "The air is thin. You will black out without a mask.",
			"pressure": "The pressure is too low to survive for long!"}[threat], Game.BAD)
	# Just over the line is uncomfortable; far over it is dangerous.
	var severity: float = clampf((altitude - line) / (line * 0.2), 0.25, 1.6)
	return minf(value + delta * severity / seconds, 1.0)
