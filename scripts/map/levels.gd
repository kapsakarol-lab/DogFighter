class_name Levels
extends RefCounted
# Finds the playable maps and starts one. The menu lists the main map plus every
# scene in scenes/levels/, so a new level is just a new file in that folder.

const MAIN_MAP: String = "res://scenes/world_map.tscn"
const FOLDER: String = "res://scenes/levels/"


# [{path, title, blurb}], in file-name order, main map first.
static func all() -> Array[Dictionary]:
	var paths: Array[String] = [MAIN_MAP]
	var files: PackedStringArray = ResourceLoader.list_directory(FOLDER)
	files.sort()
	for file in files:
		if file.ends_with(".tscn"):
			paths.append(FOLDER + file)
	var result: Array[Dictionary] = []
	for path in paths:
		var map := (load(path) as PackedScene).instantiate() as WorldMap
		if map == null:
			push_warning("%s is not a WorldMap scene, so it is not in the menu" % path)
			continue
		result.append({"path": path, "title": map.title if map.title != "" else path.get_file().get_basename().capitalize(), "blurb": map.blurb})
		map.free()
	return result


# Put everything on the map into the sky, then the player.
static func begin(sky: SkyWorld) -> void:
	var map: WorldMap = sky.map
	sky.director.relentless = map.end_when_cleared
	sky.director.encounters_on = map.random_encounters
	Game.money += map.extra_money
	for id in map.starting_gear:
		Game.gear[id] = true
	var start: MapMarker = null
	for piece in sky.markers:
		match piece.kind:
			"player_start":
				start = piece
			"storm":
				_add_storm(sky, piece)
			"airship":
				_add_airship(sky, piece)
			"zeppelin":
				ZeppelinBoss.spawn(sky, piece.position, piece.altitude)
			"dragon":
				Dragon.spawn(sky, piece.position, piece.altitude)
			"patrol":
				sky.director.waiting_patrols.append(piece)
	_place_player(sky, start)
	View.snap_to(Game.subject())


static func _place_player(sky: SkyWorld, start: MapMarker) -> void:
	var at: Vector2 = start.position if start != null else Vector2.ZERO
	var height: float = start.altitude if start != null else 6000.0
	if sky.map.start_without_craft:
		var faller := Faller.new()
		faller.pos = at
		faller.altitude = height
		faller.velocity = Vector2(160, 0)
		Game.faller = faller
		sky.add_child(faller)
		return
	var base: Island = sky.first_waystation()
	if start != null or base == null:
		sky.spawn_player(Game.craft_id, at, height, start.rotation if start != null else 0.0)
		return
	sky.spawn_player(Game.craft_id, base.strip_start(), base.altitude + 6.0, base.strip_heading)
	sky.landed_at = base
	sky.input_locked = true
	sky.take_off()


static func _add_airship(sky: SkyWorld, piece: MapMarker) -> void:
	var airship: Craft = Craft.create("merchant", "neutral", piece.position, lerpf(piece.altitude, piece.high_altitude, 0.12), randf() * TAU)
	var pilot := MerchantPilot.new()
	pilot.name = "Pilot"
	pilot.home = piece.position
	pilot.low = piece.altitude
	pilot.high = maxf(piece.high_altitude, piece.altitude + 500.0)
	airship.add_child(pilot)
	sky.add_child(airship)


static func _add_storm(sky: SkyWorld, piece: MapMarker) -> void:
	var storm := Storm.new()
	storm.size = piece.storm_size
	storm.setup(piece.position, piece.altitude)
	sky.storms.append(storm)
	sky.add_child(storm)
