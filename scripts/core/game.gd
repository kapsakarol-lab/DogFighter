extends Node
# Autoload "Game": what the current run knows about itself, and a shared
# address book so scripts can find the player, the sky and each other.

signal message(text: String, color: Color)

const GOOD := Color("a8e6a1")
const BAD := Color("ff9b85")
const NOTE := Color("f4e3b2")

# Chosen in the hangar, read by the sky scene.
var craft_id: String = "red_baron"
var level_path: String = "res://scenes/world_map.tscn"
var invert_climb: bool = false  # false: S climbs, W dives (like pulling a stick back)

# The run so far.
var money: int = 0
var gear: Dictionary = {}  # pilot equipment, kept through a bail-out: {"parachute": true}
var cargo: Array[Dictionary] = []  # freight contracts on board
var kills: int = 0
var earned: int = 0
var highest: float = 0.0
var seconds: float = 0.0

# Who is out there right now.
var sky: Node = null
var player: Craft = null  # null while falling
var faller: Node2D = null
var crafts: Array[Craft] = []
var islands: Array[Node] = []


func start_run() -> void:
	money = CraftStats.load_craft(craft_id).start_money
	gear = {}
	cargo = []
	kills = 0
	earned = 0
	highest = 0.0
	seconds = 0.0


func say(text: String, color: Color = NOTE) -> void:
	message.emit(text, color)


func earn(amount: int) -> void:
	money += amount
	earned += amount


func spend(amount: int) -> bool:
	if amount > money:
		return false
	money -= amount
	return true


# Prices in the spreadsheets are fractions of one run's income ("R").
func price(fraction: float) -> int:
	return maxi(roundi(fraction * Rules.run_income / 5.0) * 5, 0)


# The player's body: in the cockpit, or falling.
func subject() -> WorldEntity:
	if is_instance_valid(player):
		return player
	return faller if is_instance_valid(faller) else null
