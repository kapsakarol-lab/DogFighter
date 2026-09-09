extends RefCounted
class_name CraftStatsLoader

# Reads one row of a craft-stats CSV and turns it into a CraftStats resource.
# Matches by column NAME, not column position, so reordering or adding
# columns in the spreadsheet doesn't silently scramble which number lands
# in which field.

static func load_craft(csv_path: String, craft_id: String) -> CraftStats:
	var file := FileAccess.open(csv_path, FileAccess.READ)
	if file == null:
		push_error("CraftStatsLoader: couldn't open %s" % csv_path)
		return CraftStats.new()

	var header: PackedStringArray = file.get_csv_line()
	var id_index := header.find("id")
	var stats: CraftStats = null
	while not file.eof_reached():
		var row: PackedStringArray = file.get_csv_line()
		if row.size() < header.size():
			continue  # blank trailing line, or similar — not a real row
		if row[id_index].strip_edges() == craft_id:
			stats = _row_to_stats(header, row)
			break
	file.close()

	if stats == null:
		push_error("CraftStatsLoader: no craft with id '%s' in %s" % [craft_id, csv_path])
		return CraftStats.new()
	return stats


# Returns [{id, display_name}, ...] for every craft in the sheet — used by
# the craft-select menu to build its buttons without needing full CraftStats
# (and the physics values that come with them) for craft you haven't picked.
static func list_craft_options(csv_path: String) -> Array[Dictionary]:
	var file := FileAccess.open(csv_path, FileAccess.READ)
	if file == null:
		push_error("CraftStatsLoader: couldn't open %s" % csv_path)
		return []

	var header: PackedStringArray = file.get_csv_line()
	var id_index := header.find("id")
	var name_index := header.find("display_name")

	var options: Array[Dictionary] = []
	while not file.eof_reached():
		var row: PackedStringArray = file.get_csv_line()
		if row.size() < header.size():
			continue
		options.append({
			"id": row[id_index].strip_edges(),
			"display_name": row[name_index].strip_edges(),
		})
	file.close()
	return options


static func _row_to_stats(header: PackedStringArray, row: PackedStringArray) -> CraftStats:
	var stats := CraftStats.new()
	for i in header.size():
		var key := header[i].strip_edges()
		var value := row[i].strip_edges()
		match key:
			"turn_rate_deg":
				stats.turn_rate_deg = value.to_float()
			"throttle_speeds":
				stats.throttle_speeds = _parse_speed_list(value)
			"engine_accel":
				stats.engine_accel = value.to_float()
			"drag":
				stats.drag = value.to_float()
			"turn_drag":
				stats.turn_drag = value.to_float()
			"starting_altitude":
				stats.starting_altitude = value.to_float()
			"dive_rate":
				stats.dive_rate = value.to_float()
			"climb_angle_deg":
				stats.climb_angle_deg = value.to_float()
			"dive_speed_gain":
				stats.dive_speed_gain = value.to_float()
			"dive_gain_growth_rate":
				stats.dive_gain_growth_rate = value.to_float()
			"dive_max_speed_multiplier":
				stats.dive_max_speed_multiplier = value.to_float()
			"velocity_realign_rate":
				stats.velocity_realign_rate = value.to_float()
			"agility_reference_speed":
				stats.agility_reference_speed = value.to_float()
			"visual_scene":
				stats.visual_scene_path = value
			"sprite_unscaled_width":
				stats.sprite_unscaled_width = value.to_float()
			"sprite_screen_fraction":
				stats.sprite_screen_fraction = value.to_float()
			"hitbox_radius":
				stats.hitbox_radius = value.to_float()
			"hit_points":
				stats.hit_points = value.to_int()
			"avoidance_radius":
				stats.avoidance_radius = value.to_float()
			"avoidance_strength":
				stats.avoidance_strength = value.to_float()
			"steering_gain":
				stats.steering_gain = value.to_float()
	return stats


# Scans every craft's top gear and returns the single fastest one in the
# sheet. Used as a stopgap bullet-speed baseline (see player.gd) until each
# weapon type has its own projectile speed instead of borrowing this.
static func get_fastest_top_speed(csv_path: String) -> float:
	var file := FileAccess.open(csv_path, FileAccess.READ)
	if file == null:
		push_error("CraftStatsLoader: couldn't open %s" % csv_path)
		return 0.0

	var header: PackedStringArray = file.get_csv_line()
	var speeds_index := header.find("throttle_speeds")

	var fastest := 0.0
	while not file.eof_reached():
		var row: PackedStringArray = file.get_csv_line()
		if row.size() < header.size():
			continue
		var speeds := _parse_speed_list(row[speeds_index].strip_edges())
		if speeds.size() > 0:
			fastest = max(fastest, speeds[speeds.size() - 1])
	file.close()
	return fastest


static func _parse_speed_list(value: String) -> Array[float]:
	var speeds: Array[float] = []
	for piece in value.split("|"):
		speeds.append(piece.to_float())
	return speeds
