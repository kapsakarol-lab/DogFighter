class_name SkyWorld
extends Node2D
# The flight scene. Builds the world, puts you in it, and handles the moments
# when you stop simply flying: landing, docking, bailing out, the end of a run.

@export var landing_seconds: float = 2.6
@export var takeoff_seconds: float = 1.9
@export var bail_hold_seconds: float = 0.7

var input_locked: bool = false  # true while a menu or a landing has control
var map: WorldMap
var markers: Array[MapMarker] = []
var all_islands: Array[Island] = []
var storms: Array[Storm] = []
var vitals: Vitals
var director: Director
var landed_at: Island = null
var riding: Craft = null  # merchant airship giving us a lift
var bail_held: float = 0.0
var _island_clock: float = 0.0
var _ended: bool = false
var _cleared: bool = false
var _quiet_time: float = 0.0

@onready var backdrop: Backdrop = $Backdrop
@onready var hud: Hud = $Overlay/Hud
@onready var shop: Shop = $Overlay/Shop
@onready var end_panel: EndPanel = $Overlay/EndPanel


func _enter_tree() -> void:
	Game.sky = self
	Game.islands.clear()
	Game.player = null
	Game.faller = null


func _ready() -> void:
	Game.start_run()
	vitals = Vitals.new()
	add_child(vitals)
	director = Director.new()
	add_child(director)
	_build_islands()
	add_child(Clouds.new())
	add_child(Shadows.new())
	Levels.begin(self)
	_refresh_active_islands()


func _exit_tree() -> void:
	map.free()
	Game.sky = null
	Game.islands.clear()


# Turn the editor's map pieces into the real things, then throw the map away.
func _build_islands() -> void:
	map = (load(Game.level_path) as PackedScene).instantiate()
	for piece in map.get_children():
		if piece is MapIsland:
			_add_island(piece)
		elif piece is MapMarker:
			markers.append(piece)
	_scatter_rocks()


# Filler between the placed islands. The same number always gives the same rocks.
func _scatter_rocks() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = map.scatter_number
	for i in map.scatter_rocks:
		var rock := MapIsland.new()
		rock.altitude = 4300.0 + 40000.0 * pow(dice.randf(), 1.9)
		rock.radius = dice.randf_range(60, 190)
		rock.peak = 0.0 if dice.randf() < 0.45 else dice.randf_range(40, 190)
		rock.position = Vector2.from_angle(dice.randf() * TAU) * map.scatter_radius * sqrt(dice.randf())
		rock.shape_number = i + 1000
		var clear: bool = true
		for island in all_islands:  # keep runways and their approaches open
			var room: float = 1500.0 if island.kind == "waystation" else 200.0
			if not island.is_minor and absf(island.altitude - rock.altitude) < 700.0 and island.pos.distance_to(rock.position) < island.radius + rock.radius + room:
				clear = false
		if clear:
			_add_island(rock, true)
		rock.free()


func _add_island(piece: MapIsland, minor: bool = false) -> void:
	var island := Island.new()
	island.is_minor = minor
	island.setup_from(piece)
	all_islands.append(island)
	add_child(island)
	if island.kind == "waystation":
		add_child(Approach.new(island))


func first_waystation() -> Island:
	for island in all_islands:
		if island.kind == "waystation":
			return island
	return null


# Only islands near enough to matter are checked for collisions each frame.
func _refresh_active_islands() -> void:
	Game.islands.clear()
	for island in all_islands:
		if island.altitude > View.cam_alt - View.draw_depth and island.altitude < View.cam_alt + 1500.0 and island.pos.distance_to(View.cam_pos) < 5200.0:
			Game.islands.append(island)


func spawn_player(craft_id: String, at: Vector2, height: float, heading: float = 0.0) -> Craft:
	var craft: Craft = Craft.create(craft_id, "player", at, height, heading)
	adopt_craft(craft)
	add_child(craft)
	return craft


# Make this craft the one we are flying: bought, chosen or stolen.
func adopt_craft(craft: Craft) -> void:
	var pilot := PlayerPilot.new()
	pilot.name = "Pilot"
	craft.add_child(pilot)
	craft.lost.connect(_on_player_lost)
	Game.player = craft
	if is_instance_valid(Game.faller):
		Game.faller.queue_free()
		Game.faller = null
	View.subject = craft


func _process(delta: float) -> void:
	if _ended:
		return
	Game.seconds += delta
	_island_clock -= delta
	if _island_clock <= 0.0:
		_island_clock = 0.25
		_refresh_active_islands()
	var body: WorldEntity = Game.subject()
	if body != null:
		Game.highest = maxf(Game.highest, body.altitude)
	_check_cleared(delta)
	if riding != null:
		_ride()
	if is_instance_valid(Game.player) and not Game.player.carried and not input_locked:
		bail_held = bail_held + delta if Input.is_physical_key_pressed(KEY_X) else 0.0
		if bail_held > bail_hold_seconds:
			bail_held = 0.0
			Game.player.destroy()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo) or input_locked:
		return
	match event.physical_keycode:
		KEY_R:
			_interact()
		KEY_TAB:
			hud.show_condition = not hud.show_condition
		KEY_ESCAPE:
			end_panel.show_pause()


# A level is won when everything hostile that was PLACED on it is gone.
func _check_cleared(delta: float) -> void:
	if not map.end_when_cleared or _cleared or Game.seconds < 2.0:
		return
	var foes_left: bool = not director.waiting_patrols.is_empty() or director.hostile_count() > 0
	_quiet_time = 0.0 if foes_left else _quiet_time + delta
	if _quiet_time > 2.5 and is_instance_valid(Game.player):
		_cleared = true
		end_panel.show_cleared()


# --- Landing and docking -----------------------------------------------------

func landable_island() -> Island:
	if not is_instance_valid(Game.player):
		return null
	for island in Game.islands:
		if island.can_land(Game.player):
			return island
	return null


func dockable_airship() -> Craft:
	var body: WorldEntity = Game.subject()
	if body == null:
		return null
	for craft in Game.crafts:
		if craft.stats.id == "merchant" and craft.distance_to_path(body.pos, body.pos) < 150.0 and absf(craft.altitude - body.altitude) < 160.0:
			return craft
	return null


func _interact() -> void:
	if riding != null:
		stop_riding()
		return
	if not is_instance_valid(Game.player) or Game.player.carried:
		return
	var island: Island = landable_island()
	if island != null:
		land(island)
		return
	var airship: Craft = dockable_airship()
	if airship != null:
		input_locked = true
		get_tree().paused = true
		shop.open_airship(airship)


func land(island: Island) -> void:
	var craft: Craft = Game.player
	input_locked = true
	craft.carried = true
	landed_at = island
	var stop: Vector2 = island.pos if craft.stats.kind == "balloon" else island.strip_end() - Vector2.from_angle(island.strip_heading) * 70.0
	var turn: float = craft.flight.heading if craft.stats.kind == "balloon" else island.strip_heading
	var glide: Tween = create_tween().set_parallel()
	glide.tween_property(craft, "pos", stop, landing_seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	glide.tween_property(craft, "altitude", island.altitude + 6.0, landing_seconds * 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	glide.tween_property(craft.flight, "heading", craft.flight.heading + angle_difference(craft.flight.heading, turn), landing_seconds * 0.4)
	glide.tween_property(craft.flight, "bank", 0.0, 0.4)
	glide.tween_property(craft.flight, "pitch", 0.0, landing_seconds * 0.7)
	craft.velocity = Vector2.ZERO
	await glide.finished
	_deliver_freight(island)
	shop.open_waystation(island)


func _deliver_freight(island: Island) -> void:
	for contract in Game.cargo.duplicate():
		if contract["to"] == island.title:
			Game.cargo.erase(contract)
			Game.earn(contract["pay"])
			Game.say("Freight delivered   +$%d" % contract["pay"], Game.GOOD)
			Sounds.play("coin")


func take_off() -> void:
	var island: Island = landed_at
	var craft: Craft = Game.player
	landed_at = null
	craft.carried = true
	craft.altitude = island.altitude + 6.0
	var balloon: bool = craft.stats.kind == "balloon"
	var turn: float = island.strip_heading
	craft.pos = island.pos if balloon else island.strip_start()
	craft.flight.heading = turn
	craft.flight.track = turn
	craft.flight.speed = craft.stats.gears[maxi(craft.stats.gears.size() - 2, 0)] if not balloon else 0.0
	craft.flight.gear = maxi(craft.stats.gears.size() - 2, 0)
	View.snap_to(craft)
	var run: Tween = create_tween().set_parallel()
	run.tween_property(craft, "pos", craft.pos if balloon else island.strip_end(), takeoff_seconds).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	run.tween_property(craft, "altitude", island.altitude + 75.0, takeoff_seconds).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	run.tween_property(craft.flight, "pitch", 0.25, takeoff_seconds)
	await run.finished
	craft.carried = false
	craft.protected_time = 4.0
	input_locked = false


# --- Riding a merchant airship -----------------------------------------------

func start_riding(airship: Craft) -> void:
	riding = airship
	airship.get_node("Pilot").lift_mode = true
	if is_instance_valid(Game.player):
		Game.player.carried = true
	Game.say("Riding up. Press R to let go.", Game.NOTE)


func _ride() -> void:
	if not is_instance_valid(riding):
		riding = null
		return
	var craft: Craft = Game.player
	craft.flight.heading = riding.flight.heading
	craft.flight.bank = 0.0
	craft.flight.pitch = 0.0
	craft.pos = riding.pos
	craft.altitude = riding.altitude + riding.radius + 14.0
	craft.velocity = riding.velocity
	if riding.get_node("Pilot").at_top():
		Game.say("This is as high as the airship goes.", Game.NOTE)
		stop_riding()


func stop_riding() -> void:
	riding.get_node("Pilot").lift_mode = false
	Game.player.carried = false
	Game.player.protected_time = 3.0
	Game.player.altitude += 50.0
	Game.player.flight.speed = Game.player.stats.climb_speed()
	Game.player.flight.track = Game.player.flight.heading
	riding = null


# --- Losing the craft --------------------------------------------------------

func _on_player_lost(craft: Craft) -> void:
	riding = null
	Game.player = null
	Game.cargo.clear()
	View.add_shake(1.0)
	var faller := Faller.new()
	faller.pos = craft.pos
	faller.altitude = craft.altitude + 8.0
	faller.velocity = craft.velocity * 0.6
	if craft.altitude < 10.0:
		faller.went_down_with_craft = true
		faller.altitude = 0.0
	Game.faller = faller
	View.subject = faller
	add_child.call_deferred(faller)
	if not faller.went_down_with_craft:
		Game.say("Bail out!", Game.BAD)


func end_run(reason: String) -> void:
	if _ended:
		return
	_ended = true
	input_locked = true
	end_panel.show_end(reason)


func storm_over(body: WorldEntity) -> bool:
	return storms.any(func(s: Storm) -> bool: return s.contains(body.pos, body.altitude))
