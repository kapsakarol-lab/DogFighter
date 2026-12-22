extends Node
# Lets the computer fly your side and reports how the fight went, for balance:
#   godot --headless --fixed-fps 60 res://tests/battle.tscn -- <level> <craft> <seconds> <skill> <seed> [flip]

var _log: Dictionary = {"alt_min": INF, "alt_max": 0.0, "speed_max": 0.0, "states": {}, "first_kill": -1.0}
var _limit: float
var _craft: Craft
var _started: bool = false


func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if get_tree().current_scene == self:
		var worker := Node.new()
		worker.set_script(get_script())
		worker.process_mode = Node.PROCESS_MODE_ALWAYS
		get_tree().root.add_child.call_deferred(worker)
		Game.level_path = "res://scenes/levels/%s.tscn" % args[0] if args[0] != "world_map" else "res://scenes/world_map.tscn"
		Game.craft_id = args[1]
		seed(args[4].to_int())
		get_tree().change_scene_to_file.call_deferred("res://scenes/sky.tscn")
		return
	_limit = args[2].to_float()
	Rules.replay_on = false  # it stops the clock, which here means the fight is won


func _process(_delta: float) -> void:
	if Game.sky == null or Game.sky.vitals == null:
		return
	if not _started:
		_started = true
		_craft = Game.player
		var old: Node = _craft.get_node("Pilot")
		_craft.remove_child(old)
		old.free()
		var bot := AiPilot.new()
		bot.name = "Pilot"
		bot.skill = OS.get_cmdline_user_args()[3].to_float()
		bot.flips = OS.get_cmdline_user_args().size() > 5
		bot.has_turn = true
		bot.leader = _craft
		_craft.add_child(bot)
		return
	if not is_instance_valid(Game.player) or Game.seconds > _limit or get_tree().paused:
		_report("LOST" if not is_instance_valid(Game.player) else ("WON" if get_tree().paused else "time up"))
		return
	_log["alt_min"] = minf(_log["alt_min"], _craft.altitude)
	_log["alt_max"] = maxf(_log["alt_max"], _craft.altitude)
	_log["speed_max"] = maxf(_log["speed_max"], _craft.flight.speed)
	if Game.kills > 0 and _log["first_kill"] < 0.0:
		_log["first_kill"] = snappedf(Game.seconds, 0.1)
	for craft in Game.crafts:
		var pilot := craft.get_node_or_null("Pilot") as AiPilot
		if pilot != null and craft != _craft:
			var state: String = AiPilot.STATE_NAMES[pilot.state]
			_log["states"][state] = _log["states"].get(state, 0) + 1


func _report(result: String) -> void:
	var left: String = "-" if not is_instance_valid(Game.player) else "%d%%" % roundi(Game.player.damage.total_left() * 100)
	var total: int = _log["states"].values().reduce(func(a: int, b: int) -> int: return a + b, 0)
	var shares: String = ""
	for state in _log["states"]:
		shares += "%s %d%%  " % [state, 100 * _log["states"][state] / maxi(total, 1)]
	print("%s %s after %.0fs kills=%d first=%.0fs health=%s alt %.0f-%.0f top speed %.0f | enemies: %s" % [result, Game.level_path.get_file(), Game.seconds, Game.kills, _log["first_kill"], left, _log["alt_min"], _log["alt_max"], _log["speed_max"], shares])
	set_process(false)
	get_tree().quit()
