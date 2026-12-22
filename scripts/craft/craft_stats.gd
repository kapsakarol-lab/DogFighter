class_name CraftStats
extends RefCounted
# One craft's numbers, read from its row in data/craft_stats.csv. A fresh copy
# is made per craft in the sky, so upgrades can change it safely.

const PATH: String = "res://data/craft_stats.csv"

var id: String
var display_name: String
var blurb: String
var kind: String  # plane, glider, balloon or airship: which set of flight rules applies
var model: String
var length_ft: float
var metal: bool  # the magnet only grips metal
var gears: Array[float] = []  # level speed for each throttle gear, ft/s
var climb_fps: float  # climb it can hold forever at sea level, ft/s
var ceiling: float
var turn_rate_deg: float
var agility_speed: float  # at this speed turn rate has halved. LOWER = speed costs more turning.
var roll_response: float
var grip: float  # how tightly the flight path follows the nose. Lower = more slide.
var engine_accel: float
var turn_drag: float
var zoom_angle_deg: float  # steepest climb while it still has speed to burn
var dive_angle_deg: float
var stall_speed: float
var sections: Array[Dictionary] = []
var armour: float  # share of every hit ignored
var weapons: PackedStringArray
var gun_damage: float
var gun_interval: float
var fuel_seconds: float  # a full tank at top gear, flying level. 0 = needs no fuel.
var burst_kind: String
var burst_count: int
var cabin: String  # none, insulated (cold), sealed (+ oxygen), pressurised (+ pressure)
var cargo_slots: int
var start_money: int
var price: float
var flip_seconds: float  # how long a nose-over flip takes. 0 = too big or too odd to do one.


static func load_craft(craft_id: String) -> CraftStats:
	var row: Dictionary = Table.find(PATH, craft_id)
	var s := CraftStats.new()
	for key in ["id", "display_name", "blurb", "kind", "model", "length_ft", "ceiling", "turn_rate_deg",
			"agility_speed", "roll_response", "grip", "engine_accel", "turn_drag", "zoom_angle_deg",
			"dive_angle_deg", "stall_speed", "armour", "gun_damage", "gun_interval", "fuel_seconds",
			"burst_kind", "burst_count", "cabin", "cargo_slots", "start_money", "price", "flip_seconds"]:
		s.set(key, row[key])
	s.metal = row["metal"] > 0.0
	s.climb_fps = row["climb_fpm"] / 60.0
	s.weapons = Table.list(row["weapons"])
	for gear in Table.list(row["gears"]):
		s.gears.append(gear.to_float())
	for text in Table.list(row["sections"]):
		var part: PackedStringArray = text.split(":")
		s.sections.append({"name": part[0], "kind": part[1], "max": part[2].to_float(),
			"offset": Vector2(part[3].to_float(), part[4].to_float())})
	return s


static func playable_rows() -> Array[Dictionary]:
	return Table.rows(PATH).filter(func(row: Dictionary) -> bool: return row["playable"] == 1.0)


func top_speed() -> float:
	return gears[gears.size() - 1]


# Below this a zoom climb runs out of puff and settles into the slow, honest one.
func climb_speed() -> float:
	return maxf(top_speed() * 0.5, stall_speed * 1.25)
