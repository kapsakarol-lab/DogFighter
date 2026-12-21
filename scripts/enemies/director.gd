class_name Director
extends Node
# Decides when trouble turns up, what it is made of, whose turn it is to attack,
# and what you are paid for surviving it.

@export var bounty_by_notoriety: PackedFloat32Array = [0.0, 0.01, 0.02, 0.04, 0.08, 0.15]  ## Fractions of a run's income (R).
@export var encounters_on: bool = true
@export var relentless: bool = false  ## Enemies never lose track of you or wander off. On in levels that end when cleared.

var waiting_patrols: Array[MapMarker] = []  # placed on the map, asleep until you are near
var _next: float = 14.0
var _turn_clock: float = 0.0


func _process(delta: float) -> void:
	_share_turns(delta)
	_forget_stragglers()
	_wake_patrols()
	if not encounters_on or not is_instance_valid(Game.player) or Game.player.carried or Game.sky.input_locked:
		return
	_next -= delta
	if _next <= 0.0 and hostile_count() <= 2:
		_next = randf_range(Rules.encounter_gap_min, Rules.encounter_gap_max)
		_spawn_encounter()


func hostile_count() -> int:
	return Game.crafts.filter(func(c: Craft) -> bool: return c.faction in ["bandit", "beast"]).size()


func _share_turns(delta: float) -> void:
	_turn_clock -= delta
	if _turn_clock > 0.0 or not is_instance_valid(Game.player):
		return
	_turn_clock = 1.2
	var waiting: Array[AiPilot] = []
	for craft in Game.crafts:
		var pilot := craft.get_node_or_null("Pilot") as AiPilot
		if pilot != null and pilot.leader == null and pilot.state != AiPilot.FLEE:
			waiting.append(pilot)
	waiting.sort_custom(func(a: AiPilot, b: AiPilot) -> bool:
		return a.craft.distance_3d(Game.player) < b.craft.distance_3d(Game.player))
	for i in waiting.size():
		waiting[i].has_turn = i < Rules.attackers_at_once


func _forget_stragglers() -> void:
	var body: WorldEntity = Game.subject()
	if body == null or relentless:
		return
	for craft in Game.crafts:
		var pilot := craft.get_node_or_null("Pilot") as AiPilot
		if pilot != null and pilot.leader == null and craft.distance_3d(body) > Rules.give_up_distance:
			craft.queue_free()


func _wake_patrols() -> void:
	if not is_instance_valid(Game.player):
		return
	for piece in waiting_patrols:
		var gap := Vector2(Game.player.pos.distance_to(piece.position), Game.player.altitude - piece.altitude)
		if gap.length() < piece.wakes_within:
			waiting_patrols.erase(piece)
			var row: Dictionary = Table.find("res://data/enemies.csv", piece.enemy)
			for i in piece.how_many:
				spawn_one(row, piece.position + Vector2(0, (i - piece.how_many * 0.5) * 130.0), piece.altitude + i * 25.0, piece.rotation)
			return


func _spawn_encounter() -> void:
	var height: float = Game.player.altitude
	var choices: Array[Dictionary] = Table.rows("res://data/enemies.csv").filter(func(row: Dictionary) -> bool:
		return height >= row["min_altitude"] and height <= row["max_altitude"])
	if choices.is_empty():
		return
	var row: Dictionary = _weighted(choices)
	spawn_group(row, randi_range(int(row["min_group"]), int(row["max_group"])))
	# Now and then a mixed bag, so formations are not always uniform.
	if randf() < 0.35 and row["notoriety"] >= 3.0:
		spawn_group(Table.find("res://data/enemies.csv", "fighter"), 2)
	Game.say("%s ahead" % row["name"], Game.BAD)


func _weighted(choices: Array[Dictionary]) -> Dictionary:
	var total: float = 0.0
	for row in choices:
		total += row["weight"]
	var roll: float = randf() * total
	for row in choices:
		roll -= row["weight"]
		if roll <= 0.0:
			return row
	return choices[-1]


func spawn_group(row: Dictionary, count: int, distance: float = -1.0, height_offset: float = INF) -> Array[Craft]:
	var result: Array[Craft] = []
	var body: WorldEntity = Game.subject()
	var forward: float = body.velocity.angle() + randf_range(-0.9, 0.9)
	var center: Vector2 = body.pos + Vector2.from_angle(forward) * (distance if distance > 0.0 else Rules.spawn_distance)
	var height: float = body.altitude + (height_offset if height_offset != INF else randf_range(-250.0, 420.0))
	for i in count:
		var at: Vector2 = center + Vector2.from_angle(forward + PI * 0.5) * (i - count * 0.5) * 130.0
		var level: float = maxf(height + randf_range(-60, 60), 300.0)
		for island in Game.islands:  # never appear inside a mountain
			if island.is_solid_at(at, level):
				level = island.altitude + island.peak + 150.0
		result.append(spawn_one(row, at, level, forward + PI))
	return result


func spawn_one(row: Dictionary, at: Vector2, height: float, heading: float) -> Craft:
	var craft: Craft = Craft.create(row["craft_id"], row["faction"], at, height, heading)
	craft.notoriety = int(row["notoriety"])
	craft.title = row["name"]
	var pilot := AiPilot.new()
	if relentless:
		pilot.notice_range = 100000.0
	pilot.name = "Pilot"
	pilot.skill = row["skill"]
	craft.add_child(pilot)
	craft.lost.connect(_on_enemy_lost)
	Game.sky.add_child(craft)
	return craft


# Luring someone into a mountain pays the same as shooting them.
func _on_enemy_lost(craft: Craft) -> void:
	var body: WorldEntity = Game.subject()
	var credit: bool = is_instance_valid(craft.last_attacker) and craft.last_attacker.faction == "player"
	if body == null or not (credit or craft.distance_3d(body) < 900.0):
		return
	Game.kills += 1
	var bounty: int = Game.price(bounty_by_notoriety[clampi(craft.notoriety, 0, 5)])
	Game.earn(bounty)
	Game.say("%s down   +$%d" % [craft.title, bounty], Game.GOOD)
	Sounds.play("coin")
