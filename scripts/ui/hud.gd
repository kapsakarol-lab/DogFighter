class_name Hud
extends Control
# Cockpit read-outs. All drawn by hand in one place so layout is easy to follow.

@export var ribbon_feet: float = 1600.0  ## How much altitude the ribbon on the right shows at once.
@export var ribbon_width: float = 92.0
@export var message_seconds: float = 4.5
@export var place_name_seconds: float = 4.0  ## How long an island's name stays up when you first reach it.
@export var warning_flashes_per_second: float = 1.6

const PAPER := Color("f3e6c4")
const INK := Color("2a2320")
const PANEL := Color(0.1, 0.09, 0.1, 0.55)
const AMBER := Color("ffcf5c")
const RED := Color("ff7a62")
const GREEN := Color("9be38f")

var show_condition: bool = false
var _messages: Array[Dictionary] = []
var _font: Font
var _title_font: Font
var _help_time: float = 16.0
var _place: String = ""
var _place_time: float = 0.0


func _ready() -> void:
	_font = get_theme_default_font()
	_title_font = load("res://assets/fonts/title.ttf")
	Game.message.connect(func(text: String, color: Color) -> void:
		_messages.append({"text": text, "color": color, "left": message_seconds})
		if _messages.size() > 4:
			_messages.pop_front())


func _process(delta: float) -> void:
	for line in _messages:
		line["left"] -= delta
	_messages = _messages.filter(func(line: Dictionary) -> bool: return line["left"] > 0.0)
	_help_time -= delta
	_place_time -= delta
	queue_redraw()


func show_place(title: String) -> void:
	_place = title
	_place_time = place_name_seconds


func _text(at: Vector2, text: String, size_px: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var width: float = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		at.x -= width
	elif align == HORIZONTAL_ALIGNMENT_CENTER:
		at.x -= width * 0.5
	draw_string_outline(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, 5, Color(0.08, 0.07, 0.09, 0.75 * color.a))
	draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, color)


func _arrow(at: Vector2, up: bool, size_px: float, color: Color) -> void:
	var s: float = -1.0 if up else 1.0
	draw_colored_polygon(PackedVector2Array([at + Vector2(-size_px, -s * size_px * 0.5), at + Vector2(size_px, -s * size_px * 0.5), at + Vector2(0, s * size_px * 0.8)]), color)


func _draw() -> void:
	var body: WorldEntity = Game.subject()
	if body == null:
		return
	_draw_exposure()
	_draw_altimeter(body)
	_draw_messages()
	if _place_time > 0.0:
		var tone := Color(PAPER, minf(_place_time, (place_name_seconds - _place_time) * 1.5))
		tone.a = clampf(tone.a, 0.0, 1.0)
		var wide: float = _title_font.get_string_size(_place, HORIZONTAL_ALIGNMENT_LEFT, -1, 62).x
		var at := Vector2((size.x - wide) * 0.5, size.y * 0.27)
		draw_string_outline(_title_font, at, _place, HORIZONTAL_ALIGNMENT_LEFT, -1, 62, 10, Color(0.08, 0.07, 0.09, 0.6 * tone.a))
		draw_string(_title_font, at, _place, HORIZONTAL_ALIGNMENT_LEFT, -1, 62, tone)
	_text(Vector2(24, 40), "$%d" % Game.money, 30, AMBER)
	if is_instance_valid(Game.player):
		_draw_craft_gauges(Game.player)
		_draw_prompts()
		if show_condition:
			_draw_condition(Game.player)
	elif is_instance_valid(Game.faller):
		_draw_fall(Game.faller)
	_draw_nearest_waystation(body)
	if Game.player != null and Game.player.stats != null:
		var fittings: Dictionary = Game.player.get_meta("fittings", {})
		if fittings.has("lookout") or fittings.has("aviary"):
			_draw_minimap(body, 6000.0 if not fittings.has("aviary") else 12000.0)


# A strip of altitude scrolling past a fixed pointer. Read it as a side view of
# the sky: marks on it are craft and islands at their true heights.
func _draw_altimeter(body: WorldEntity) -> void:
	var height: float = size.y * 0.72
	var box := Rect2(size.x - ribbon_width - 18, (size.y - height) * 0.5, ribbon_width, height)
	draw_rect(box, Color(INK, 0.72))
	var per_foot: float = height / ribbon_feet
	var middle: float = box.get_center().y
	var first: int = ceili((body.altitude - ribbon_feet * 0.5) / 20.0) * 20
	for mark in range(first, int(body.altitude + ribbon_feet * 0.5), 20):
		if mark < 0:
			continue
		var y: float = middle - (mark - body.altitude) * per_foot
		if mark % 100 == 0:
			draw_line(Vector2(box.position.x, y), Vector2(box.position.x + 20, y), PAPER, 2.0)
			draw_string(_font, Vector2(box.position.x + 26, y + 6), Format.thousands(mark), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(PAPER, 0.85))
		else:
			draw_line(Vector2(box.position.x, y), Vector2(box.position.x + 8, y), Color(PAPER, 0.4), 1.0)
	for island in Game.islands:
		if island.pos.distance_to(body.pos) < 1300.0 + island.radius:
			var top: float = clampf(middle - (island.altitude + island.peak - body.altitude) * per_foot, box.position.y, box.end.y)
			var bottom: float = clampf(middle - (island.altitude - island.thickness - body.altitude) * per_foot, box.position.y, box.end.y)
			if bottom > top:
				draw_rect(Rect2(box.position.x - 9, top, 8, bottom - top), Color("b98a5a"))
	for craft in Game.crafts:
		if craft == body or craft.pos.distance_to(body.pos) > 1800.0:
			continue
		var y: float = middle - (craft.altitude - body.altitude) * per_foot
		if y > box.position.y and y < box.end.y:
			var tone: Color = RED if craft.faction in ["bandit", "beast"] else GREEN
			draw_colored_polygon(PackedVector2Array([Vector2(box.position.x - 22, y - 6), Vector2(box.position.x - 10, y), Vector2(box.position.x - 22, y + 6)]), tone)
	if is_instance_valid(Game.player):
		_ribbon_line(box, middle, per_foot, body.altitude, Game.player.stats.ceiling, "CEILING", AMBER)
	_ribbon_line(box, middle, per_foot, body.altitude, 0.0, "GROUND", RED)
	for line in [["cold", Rules.cold_altitude, "COLD"], ["oxygen", Rules.oxygen_altitude, "THIN AIR"], ["pressure", Rules.pressure_altitude, "PRESSURE"]]:
		if not Game.sky.vitals.is_safe_from(line[0]):
			_ribbon_line(box, middle, per_foot, body.altitude, line[1], line[2], RED)
	draw_rect(Rect2(box.position.x - 4, middle - 19, box.size.x + 10, 38), INK)
	draw_rect(Rect2(box.position.x - 4, middle - 19, box.size.x + 10, 38), AMBER, false, 2.0)
	_text(Vector2(box.end.x, middle + 10), Format.thousands(body.altitude), 28, PAPER, HORIZONTAL_ALIGNMENT_RIGHT)
	# Climb needle: a bar growing up or down from the pointer.
	var climb: float = clampf(body.vertical_speed / 260.0, -1.0, 1.0) * height * 0.4
	var tone: Color = Color("8fd0ff") if climb > 0.0 else Color("ffab6b")
	draw_rect(Rect2(box.end.x + 5, minf(middle, middle - climb), 8, absf(climb)), tone)
	if is_instance_valid(Game.player) and Game.player.stats.kind == "balloon":
		for step in range(-6, 7):  # a balloonist steers by reading the wind at each height
			var level: float = body.altitude + step * 120.0
			var y: float = middle - step * 120.0 * per_foot
			var wind: Vector2 = Rules.wind_at(level).normalized() * 17.0
			var at := Vector2(box.position.x - 46, y)
			draw_line(at - wind, at + wind, PAPER, 2.5)
			draw_circle(at + wind, 4.0, PAPER)


func _ribbon_line(box: Rect2, middle: float, per_foot: float, here: float, level: float, label: String, tone: Color) -> void:
	var y: float = middle - (level - here) * per_foot
	if y > box.position.y + 12 and y < box.end.y:
		draw_line(Vector2(box.position.x, y), Vector2(box.end.x, y), tone, 3.0)
		_text(Vector2(box.position.x - 26, y + 6), label, 17, tone, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_craft_gauges(craft: Craft) -> void:
	var y: float = size.y - 26
	var speed_share: float = craft.flight.speed / (craft.stats.top_speed() * Rules.dive_speed_limit)
	var box := Rect2(24, y - 44, 230, 12)
	draw_rect(box.grow(3), Color(INK, 0.7))
	draw_rect(Rect2(box.position, Vector2(box.size.x * clampf(speed_share, 0, 1), box.size.y)), Color("8fd0ff").lerp(Color("ff9a5c"), smoothstep(0.55, 0.95, speed_share)))
	if craft.stats.stall_speed > 0.0:
		var x: float = box.position.x + box.size.x * craft.stats.stall_speed / (craft.stats.top_speed() * Rules.dive_speed_limit)
		draw_line(Vector2(x, box.position.y - 4), Vector2(x, box.end.y + 4), RED, 2.0)
	_text(Vector2(24, y - 54), "%d ft/s" % craft.flight.speed, 26, PAPER)
	if craft.stats.kind == "plane":
		for i in craft.stats.gears.size():
			var pip := Rect2(140 + i * 17, y - 72, 13, 16)
			draw_rect(pip, AMBER if i <= craft.flight.gear else Color(INK, 0.7))
	if craft.stats.fuel_seconds > 0.0:
		var tank := Rect2(24, y - 20, 230, 12)
		draw_rect(tank.grow(3), Color(INK, 0.7))
		draw_rect(Rect2(tank.position, Vector2(tank.size.x * craft.fuel, tank.size.y)), RED if craft.fuel < 0.2 else GREEN)
		_text(Vector2(264, y - 8), "FUEL", 16, Color(PAPER, 0.85))
	if craft.stats.burst_kind != "none":
		_text(Vector2(264, y - 32), "%s x%d  [C]" % ["ROCKET" if craft.stats.burst_kind == "rocket" else "TOW", craft.bursts_left], 18, AMBER if craft.bursts_left > 0 else Color(PAPER, 0.4))
	if craft.stats.flip_seconds > 0.0:
		_text(Vector2(264, y - 56), "FLIP  [Right click]", 18, AMBER if craft.flight.can_flip() else Color(PAPER, 0.4))
	if craft.flight.stalled:
		_text(Vector2(size.x * 0.5, size.y * 0.66), "STALL", 40, RED, HORIZONTAL_ALIGNMENT_CENTER)
	elif _rock_ahead(craft):
		_text(Vector2(size.x * 0.5, size.y * 0.66), "PULL UP", 40, RED, HORIZONTAL_ALIGNMENT_CENTER)
	if craft.damage.should_bail() and not craft.carried:
		_draw_bail_warning(craft)
	elif Game.sky.bail_held > 0.1:
		_draw_bail_bar(size.y * 0.72)
	if _help_time > 0.0:
		var lines: Array[String] = ["A / D  turn      S  climb      W  dive", "Q / E  throttle      Click or Space  fire      Tab  damage report"]
		if Game.invert_climb:
			lines[0] = "A / D  turn      W  climb      S  dive"
		lines.append("Mouse wheel  see further or closer      L  magnifier on or off")
		if "bombs" in craft.stats.weapons:
			lines.append("Right click or F  drop bombs      Mouse  aims the turrets")
		if craft.stats.flip_seconds > 0.0:
			lines.append("Right click or F  flip and reverse      Hold %s too  go over the top" % ("W" if Game.invert_climb else "S"))
		for i in lines.size():
			_text(Vector2(size.x * 0.5, size.y - 22 - (lines.size() - 1 - i) * 26), lines[i], 21, Color(PAPER, clampf(_help_time * 0.5, 0, 1)), HORIZONTAL_ALIGNMENT_CENTER)


# It only ever warns. Jumping, and when, is up to the pilot.
func _draw_bail_warning(craft: Craft) -> void:
	var beat: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.001 * TAU * warning_flashes_per_second)
	_vignette(Color(0.85, 0.05, 0.03, 0.12 + 0.3 * beat), 100.0)
	var gone: PackedStringArray = []
	for section in craft.damage.sections:
		if section["hp"] <= 0.0:
			gone.append(section["name"].to_upper())
	var middle: float = size.x * 0.5
	if not gone.is_empty():
		_text(Vector2(middle, size.y * 0.2), "%s GONE" % " AND ".join(gone.slice(-2)), 26, PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(middle, size.y * 0.2 + 48), "HOLD X TO BAIL OUT", 46, RED.lerp(Color.WHITE, beat * 0.7), HORIZONTAL_ALIGNMENT_CENTER)
	if Game.sky.bail_held > 0.0:
		_draw_bail_bar(size.y * 0.2 + 62)


func _draw_bail_bar(y: float) -> void:
	var box := Rect2(size.x * 0.5 - 110, y, 220, 10)
	draw_rect(box.grow(3), Color(INK, 0.7))
	draw_rect(Rect2(box.position, Vector2(box.size.x * clampf(Game.sky.bail_held / Game.sky.bail_hold_seconds, 0, 1), box.size.y)), RED)


func _rock_ahead(craft: Craft) -> bool:
	if craft.carried or craft.protected_time > 0.0 or Game.sky.landable_island() != null:
		return false
	if craft.altitude + craft.vertical_speed * 2.0 < 0.0:  # the ground
		return true
	for look in [0.4, 0.8, 1.3]:
		for island in Game.islands:
			if island.is_solid_at(craft.pos + craft.velocity * look, craft.altitude + craft.vertical_speed * look):
				return true
	return false


func _draw_prompts() -> void:
	var prompt: String = ""
	if Game.sky.riding != null:
		prompt = "R   let go"
	elif Game.sky.input_locked or Game.player.carried:
		return
	elif Game.sky.landable_island() != null:
		prompt = "R   land"
	elif Game.sky.dockable_airship() != null:
		prompt = "R   hail the airship"
	if prompt != "":
		_text(Vector2(size.x * 0.5, size.y * 0.78), prompt, 32, GREEN, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_messages() -> void:
	for i in _messages.size():
		var line: Dictionary = _messages[i]
		_text(Vector2(size.x * 0.5, 50 + i * 32), line["text"], 27, Color(line["color"], clampf(line["left"], 0, 1)), HORIZONTAL_ALIGNMENT_CENTER)


# Without a lookout you still have a chart: the way to the nearest runway.
func _draw_nearest_waystation(body: WorldEntity) -> void:
	var best: Island = null
	var best_score: float = INF
	for island in Game.sky.all_islands:
		if island.kind != "waystation":
			continue
		var climb: float = island.altitude - body.altitude
		var score: float = island.pos.distance_to(body.pos) + (climb * 4.0 if climb > 0.0 else -climb * 0.8)
		if score < best_score and island.pos.distance_to(body.pos) > 500.0:
			best_score = score
			best = island
	var goals: Array[Array] = []
	if best != null:
		goals.append([best, best.title, GREEN])
	for contract in Game.cargo:
		for island in Game.sky.all_islands:
			if island.title == contract["to"] and island != best:
				goals.append([island, "Freight: " + island.title, AMBER])
	for goal in goals:
		var island: Island = goal[0]
		var way: Vector2 = island.pos - body.pos
		var center := size * 0.5
		var reach := Vector2(size.x * 0.5 - 190, size.y * 0.5 - 116)
		var direction: Vector2 = way.normalized()
		var at: Vector2 = center + direction * minf(reach.x / maxf(absf(direction.x), 0.01), reach.y / maxf(absf(direction.y), 0.01))
		var on_screen: Vector2 = View.seen(island.pos, island.altitude)
		if View.is_on_screen(on_screen, -90.0) and absf(island.altitude - body.altitude) < 3000.0:
			at = on_screen + Vector2(0, -30)
		else:
			draw_set_transform(at, direction.angle())
			draw_colored_polygon(PackedVector2Array([Vector2(12, 0), Vector2(-5, -10), Vector2(-5, 10)]), goal[2])
			draw_set_transform(Vector2.ZERO)
			at -= Vector2(direction.x * 84.0, direction.y * 34.0)  # words sit inside the arrow
		_text(at + Vector2(0, 4), goal[1], 18, goal[2], HORIZONTAL_ALIGNMENT_CENTER)
		var climb: float = island.altitude - body.altitude
		_text(at + Vector2(6, 22), "%s ft off, %s %s" % [Format.thousands(way.length()), "up" if climb > 0 else "down", Format.thousands(absf(climb))], 16, Color(PAPER, 0.9), HORIZONTAL_ALIGNMENT_CENTER)


# The damage report. Exact states live here rather than on a health bar, so
# in a fight you go by feel and by smoke.
func _draw_condition(craft: Craft) -> void:
	var box := Rect2(24, 62, 262, 40 + craft.damage.sections.size() * 27)
	draw_rect(box, Color(INK, 0.8))
	_text(box.position + Vector2(14, 28), craft.title, 22, AMBER)
	for i in craft.damage.sections.size():
		var section: Dictionary = craft.damage.sections[i]
		var state: int = DamageModel.condition(section)
		var y: float = box.position.y + 58 + i * 27
		_text(Vector2(box.position.x + 14, y), section["name"], 19, PAPER)
		_text(Vector2(box.end.x - 14, y), DamageModel.CONDITION_NAMES[state], 19, [GREEN, GREEN, AMBER, Color("ffa04d"), RED, Color("a09a94")][state], HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_exposure() -> void:
	var vitals: Vitals = Game.sky.vitals
	var frost: float = vitals.cold
	if frost > 0.02:
		_vignette(Color(0.85, 0.94, 1.0, frost * 0.75), 90.0 + 150.0 * frost)
	if vitals.oxygen_debt > 0.02:
		_vignette(Color(0.02, 0.0, 0.05, minf(vitals.oxygen_debt * 1.2, 0.97)), 120.0 + 480.0 * vitals.oxygen_debt)
	if vitals.pressure > 0.02:
		_vignette(Color(0.6, 0.0, 0.05, vitals.pressure * 0.9), 120.0 + 300.0 * vitals.pressure)
	if vitals.unconscious:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.0, 0.05, 0.72))


func _vignette(tone: Color, depth: float) -> void:
	var clear := Color(tone, 0.0)
	var a := Vector2.ZERO
	var b := Vector2(size.x, 0)
	var c := size
	var d := Vector2(0, size.y)
	var i := Vector2(depth, depth)
	var inner: Array[Vector2] = [a + i, b + Vector2(-depth, depth), c - i, d + Vector2(depth, -depth)]
	var outer: Array[Vector2] = [a, b, c, d]
	for k in 4:
		var n: int = (k + 1) % 4
		draw_primitive(PackedVector2Array([outer[k], outer[n], inner[n], inner[k]]), PackedColorArray([tone, tone, clear, clear]), PackedVector2Array())


func _draw_fall(faller: Faller) -> void:
	var left: float = clampf(Rules.fatal_fall_distance - faller.fallen, 0.0, maxf(faller.altitude, 0.0))
	var box := Rect2(size.x * 0.5 - 200, size.y - 58, 400, 14)
	if not faller.standing:
		draw_rect(box.grow(3), Color(INK, 0.7))
		draw_rect(Rect2(box.position, Vector2(box.size.x * left / Rules.fatal_fall_distance, box.size.y)), RED if left < 2000.0 else AMBER)
		_text(Vector2(size.x * 0.5, box.position.y - 12), "%s ft of falling left" % Format.thousands(left), 22, PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	var hints: Array[String] = faller.hints()
	for i in hints.size():
		_text(Vector2(24, size.y - 30 - (hints.size() - 1 - i) * 27), hints[i], 21, PAPER)


func _draw_minimap(body: WorldEntity, reach: float) -> void:
	var r: float = 92.0
	var center := Vector2(size.x - ribbon_width - 170, 116)
	draw_circle(center, r + 4, Color(INK, 0.75))
	draw_arc(center, r + 4, 0, TAU, 48, AMBER, 2.0)
	for island in Game.sky.all_islands:
		var offset: Vector2 = (island.pos - body.pos) / reach * r
		if island.is_minor or offset.length() > r or absf(island.altitude - body.altitude) > 3500.0:
			continue
		draw_circle(center + offset, 5.0, GREEN if island.kind == "waystation" else Color("b98a5a"))
	for craft in Game.crafts:
		var offset: Vector2 = (craft.pos - body.pos) / reach * r
		if craft != body and offset.length() < r and absf(craft.altitude - body.altitude) < 2500.0:
			var tone: Color = RED if craft.faction in ["bandit", "beast"] else PAPER
			_arrow(center + offset, craft.altitude >= body.altitude, 5.0, tone)
	draw_circle(center, 3.0, Color.WHITE)
