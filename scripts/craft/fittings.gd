class_name Fittings
extends Node
# Upgrades and crew bolted to one craft. They go down with it.
# Pilot gear is separate (Game.gear) because it survives a bail-out.

@export var monkey_repair_per_second: float = 0.55
@export var monkey_repair_cap: float = 0.6  ## Field repairs stop at "Damaged"; waystations still matter.

var craft: Craft
var owned: Dictionary = {}  # id -> how many


static func of(target: Craft) -> Fittings:
	var fittings := target.get_node_or_null("Fittings") as Fittings
	if fittings == null:
		fittings = Fittings.new()
		fittings.name = "Fittings"
		fittings.craft = target
		target.add_child(fittings)
		target.set_meta("fittings", fittings.owned)
	return fittings


func fit(id: String) -> void:
	owned[id] = owned.get(id, 0) + 1
	var s: CraftStats = craft.stats
	match id:
		"super1": s.ceiling += 6000.0
		"super2": s.ceiling += 7000.0
		"super3": s.ceiling += 9000.0
		"armour":
			craft.damage.armour = minf(craft.damage.armour + 0.15, 0.6)
			craft.fuel_economy *= 1.15
		"guns": craft.arms.damage_bonus += 0.3
		"engine":
			for i in s.gears.size():
				s.gears[i] *= 1.08
			s.climb_fps *= 1.12
		"wings": s.turn_rate_deg *= 1.1
		"tank": s.fuel_seconds *= 1.4
		"motor": craft.flight.motor = 130.0 if s.kind == "balloon" else s.gears[0] * 1.25
		"insulated", "sealed", "pressurised": s.cabin = id
		"cargo": s.cargo_slots += 2
		"escort": _hire_escort()


# Upgrades that would do nothing on this craft are simply not offered.
func makes_sense(id: String) -> bool:
	var level: Dictionary = Vitals.CABIN_LEVELS
	match id:
		"motor": return craft.stats.kind in ["balloon", "glider"]
		"super1", "super2", "super3", "engine": return craft.stats.kind == "plane"
		"wings": return craft.stats.kind != "balloon"
		"tank": return craft.stats.fuel_seconds > 0.0
		"insulated", "sealed": return level[craft.stats.cabin] < level[id]
		"aviary": return craft.stats.length_ft > 40.0
	return true


func _hire_escort() -> void:
	var row: Dictionary = {"craft_id": "bandit_fighter", "faction": "player", "notoriety": 0, "name": "Wingman", "skill": 0.7}
	var at: Vector2 = craft.pos - Vector2.from_angle(craft.flight.heading) * 90.0 + Vector2(0, 60)
	var escort: Craft = Craft.create(row["craft_id"], "player", at, craft.altitude + 70.0, craft.flight.heading)
	escort.title = "Wingman"
	var pilot := AiPilot.new()
	pilot.name = "Pilot"
	pilot.skill = 0.7
	pilot.leader = craft
	pilot.has_turn = true
	escort.add_child(pilot)
	escort.lost.connect(func(_c: Craft) -> void:
		Game.say("Your wingman is down.", Game.BAD)
		owned.erase("escort"))
	Game.sky.add_child(escort)


func _process(delta: float) -> void:
	if not owned.has("monkey"):
		return
	for section in craft.damage.sections:
		if section["hp"] > 0.0 and section["hp"] < section["max"] * monkey_repair_cap:
			craft.damage.repair(section, monkey_repair_per_second * delta, monkey_repair_cap)
			return  # one job at a time; it is only a monkey
