class_name Markers
extends Control
# Marks drawn over the fight. Each answers one question:
#   size of the craft     is it above or below me? (perspective does this for free)
#   arrow and number      how many bands away exactly?
#   yellow brackets       can I hit it RIGHT NOW, height-wise?
#   small ring            where do I point so the bullets meet it?
# Inside a storm they all go dark.

@export var marker_range: float = 1500.0
@export var marker_height_range: float = 1100.0
@export var show_lead_ring: bool = true
@export var show_height_lines: bool = true

var _font: Font


func _ready() -> void:
	_font = get_theme_default_font()


func _process(_delta: float) -> void:
	queue_redraw()


func _label(at: Vector2, text: String, tone: Color, px: int = 19) -> void:
	draw_string_outline(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 5, Color(0.08, 0.05, 0.06, 0.8))
	draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, tone)


func _draw() -> void:
	var body: WorldEntity = Game.subject()
	if body == null or (Game.sky.input_locked and Game.sky.riding == null) or Game.sky.storm_over(body):
		return
	if Game.sky.landing != null and Game.sky.riding == null:
		_draw_way_down(Game.sky.landing)
	for craft in Game.crafts:
		if craft == body or craft.stats.id == "merchant" and craft.pos.distance_to(body.pos) > 3000.0:
			continue
		_mark(craft, body)
	if is_instance_valid(Game.player) and "bombs" in Game.player.stats.weapons:
		_draw_bomb_sight(Game.player)


# The route the craft will fly if you press R now.
func _draw_way_down(way: LandingPath) -> void:
	for i in range(3, way.touchdown, 3):
		draw_circle(View.seen(way.points[i], way.heights[i]), 2.6, Color(0.55, 1.0, 0.6, 0.6))


func _mark(craft: Craft, body: WorldEntity) -> void:
	var gap: float = craft.altitude - body.altitude
	if craft.pos.distance_to(body.pos) > marker_range + craft.radius or absf(gap) > marker_height_range:
		return
	var hostile: bool = craft.faction in ["bandit", "beast"]
	var tone: Color = Color("ff7a62") if hostile else Color("9be38f")
	var at: Vector2 = View.seen(craft.pos, craft.altitude)
	var bands: int = roundi(gap / Rules.band_height)

	if not View.is_on_screen(at, -24.0):
		_edge_arrow(at, tone, bands)
		return
	var r: float = clampf(craft.stats.length_ft * 0.5 * View.scale_at(craft.altitude) * View.pixels_per_foot() * View.lens_zoom_at(View.project(craft.pos, craft.altitude)), 12.0, 90.0) + 8.0
	var tag: Vector2 = at + Vector2(r * 0.8, -r * 0.8)
	if bands != 0:
		var up: float = -1.0 if bands > 0 else 1.0
		draw_polyline(PackedVector2Array([tag + Vector2(0, -up * 4), tag + Vector2(7, up * 4), tag + Vector2(14, -up * 4)]), tone, 3.0)
		_label(tag + Vector2(19, 7), str(absi(bands)), tone)
	# A thread to the spot on YOUR level that it is directly over or under. That
	# spot, not the picture, is where it really is relative to your guns.
	if show_height_lines and absf(gap) > 45.0 and absf(gap) < 420.0:
		var level_spot: Vector2 = View.seen(craft.pos, body.altitude)
		draw_line(at, level_spot, Color(tone, 0.4), 1.5)
		draw_arc(level_spot, 5.0, 0, TAU, 12, Color(tone, 0.55), 1.5)
	if not hostile or not is_instance_valid(Game.player):
		return
	var player: Craft = Game.player
	var swivel: bool = "turret" in player.stats.weapons or "turret2" in player.stats.weapons
	if "tesla" in player.stats.weapons:
		if player.pos.distance_to(craft.pos) - craft.radius < Rules.tesla_radius and absf(gap) < 150.0:
			_brackets(at, r)
		return
	var answer: Dictionary = Combat.solve(player, 0.0 if swivel else player.flight.pitch, craft, Rules.turret_vertical_window if swivel else Rules.level_window)
	if answer["level"] and answer["in_range"]:
		_brackets(at, r)
		if show_lead_ring:
			var lead: Vector2 = View.seen(answer["lead"], body.altitude)
			draw_arc(lead, 7.0, 0, TAU, 20, Color("ffe27a"), 2.0)
			draw_circle(lead, 1.8, Color("ffe27a"))


func _brackets(at: Vector2, r: float) -> void:
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var corner: Vector2 = at + Vector2(sx, sy) * r
			draw_polyline(PackedVector2Array([corner - Vector2(sx * 9, 0), corner, corner - Vector2(0, sy * 9)]), Color("ffe27a"), 2.5)


func _edge_arrow(at: Vector2, tone: Color, bands: int) -> void:
	var middle: Vector2 = size * 0.5
	var direction: Vector2 = (at - middle).normalized()
	var reach := Vector2(middle.x - 136, middle.y - 34)
	var spot: Vector2 = middle + direction * minf(reach.x / maxf(absf(direction.x), 0.01), reach.y / maxf(absf(direction.y), 0.01))
	draw_set_transform(spot, direction.angle())
	draw_colored_polygon(PackedVector2Array([Vector2(12, 0), Vector2(-7, -8), Vector2(-3, 0), Vector2(-7, 8)]), tone)
	draw_set_transform(Vector2.ZERO)
	if bands != 0:
		_label(spot - direction * 26.0 + Vector2(-9, 7), ("+%d" if bands > 0 else "%d") % bands, tone, 17)


# Shows where a bomb dropped now would be when it reaches the next thing below.
func _draw_bomb_sight(craft: Craft) -> void:
	var level: float = -1.0
	for other in Game.crafts:
		if craft.is_hostile_to(other) and other.altitude < craft.altitude - 40.0 and other.pos.distance_to(craft.pos) < 900.0:
			level = maxf(level, other.altitude)
	if level < 0.0:
		return
	var spot: Vector2 = View.seen(Bomb.landing_point(craft, craft.altitude - level), level)
	var tone := Color("ffe27a")
	draw_arc(spot, 15.0, 0, TAU, 28, tone, 2.0)
	draw_line(spot - Vector2(22, 0), spot + Vector2(22, 0), tone, 1.5)
	draw_line(spot - Vector2(0, 22), spot + Vector2(0, 22), tone, 1.5)
