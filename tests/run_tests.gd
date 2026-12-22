extends Node
# Checks that the rules do what they say. Run it with:
#   godot --headless --fixed-fps 60 res://tests/run_tests.tscn
# It opens the real flight scene, sets up a situation, and looks at the result.
# An optional group name after -- runs only those: flight, combat, replay, landing, world, bailout, sights, levels.

var _passed: int = 0
var _failed: Array[String] = []


func _ready() -> void:
	if get_tree().current_scene == self:
		var worker := Node.new()
		worker.set_script(get_script())
		worker.process_mode = Node.PROCESS_MODE_ALWAYS
		get_tree().root.add_child.call_deferred(worker)
		return
	await _run()
	for line in _failed:
		print("  FAILED: ", line)
	print("%d passed, %d failed" % [_passed, _failed.size()])
	get_tree().quit(1 if _failed.size() > 0 else 0)


func check(what: String, ok: bool, detail: Variant = "") -> void:
	if ok:
		_passed += 1
	else:
		_failed.append("%s  (%s)" % [what, detail])


func _run() -> void:
	Rules.replay_on = false  # replays stop the clock, so only their own test wants them
	var only: PackedStringArray = OS.get_cmdline_user_args()
	for group in ["flight", "combat", "replay", "landing", "world", "bailout", "sights", "levels"]:
		if only.is_empty() or group in only:
			await call("_test_" + group)


func open(level: String, craft: String = "red_baron") -> void:
	get_tree().paused = false
	Game.level_path = "res://scenes/levels/%s.tscn" % level if level != "world_map" else Levels.MAIN_MAP
	Game.craft_id = craft
	seed(5)
	get_tree().change_scene_to_file("res://scenes/sky.tscn")
	await frames(4)


func frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func hold(craft: Craft, turn: float, climb: float, seconds: float) -> void:
	craft.get_node("Pilot").set_process(false)
	for i in int(seconds * 60.0):
		craft.turn_input = turn
		craft.climb_input = climb
		await get_tree().process_frame


func empty_sky(craft_id: String, height: float = 9000.0) -> Craft:
	await open("03_duel", craft_id)
	Game.sky.map.end_when_cleared = false
	Game.sky.director.waiting_patrols.clear()
	for craft in Game.crafts.duplicate():
		if craft != Game.player:
			craft.queue_free()
	Game.player.altitude = height
	await frames(2)
	return Game.player


func section(craft: Craft, kind: String) -> Dictionary:
	return craft.damage.sections.filter(func(s: Dictionary) -> bool: return s["kind"] == kind)[0]


func _test_flight() -> void:
	var p: Craft = await empty_sky("red_baron")
	var speed_before: float = p.flight.speed
	await hold(p, 0, 1, 3.0)
	var early_climb: float = p.vertical_speed
	check("climbing costs speed", p.flight.speed < speed_before - 50.0, p.flight.speed)
	await hold(p, 0, 1, 8.0)
	check("a zoom climb runs out", p.vertical_speed < early_climb * 0.5, "%.0f then %.0f" % [early_climb, p.vertical_speed])
	check("the engine's own climb remains", p.vertical_speed > 15.0, p.vertical_speed)
	var slow: float = p.flight.speed
	await hold(p, 0, -1, 3.0)
	check("diving gives speed back", p.flight.speed > slow + 80.0, p.flight.speed)
	check("falling is at least twice as fast as climbing", -p.vertical_speed > 80.0, p.vertical_speed)
	await hold(p, 0, 0, 2.0)
	var level: float = p.altitude
	await hold(p, 0, 0, 2.0)
	check("hands off means level", absf(p.altitude - level) < 5.0, p.altitude - level)

	p = await empty_sky("red_baron", 19950.0)
	await hold(p, 0, 1, 25.0)
	check("the ceiling holds without any rule", p.altitude < 21200.0 and absf(p.vertical_speed) < 20.0, "%.0f ft, %.0f ft/s" % [p.altitude, p.vertical_speed])

	var circles: Dictionary = {}
	for id in ["red_baron", "twin_prop", "dreadnought", "gyrocopter", "glider", "rocketeer"]:
		p = await empty_sky(id)
		await hold(p, 1, 0, 3.0)
		circles[id] = p.flight.speed / maxf(absf(p.flight.turn_rate_now), 0.01)
		check("%s still flying after a hard turn" % id, is_instance_valid(p) and not p.flight.stalled)
	print("  turn circle radius, ft: ", circles.keys().map(func(k: String) -> String: return "%s %d" % [k, circles[k]]))
	check("gyrocopter turns tightest", circles["gyrocopter"] < circles["red_baron"] and circles["red_baron"] < circles["twin_prop"], circles)

	p = await empty_sky("glider")
	level = p.altitude
	await hold(p, 0, 0, 6.0)
	check("glider always sinks", p.altitude < level - 30.0, p.altitude - level)
	level = p.altitude
	p.use_burst()
	await hold(p, 0, 0, 7.0)
	check("tow balloon lifts the glider", p.altitude > level + 300.0, p.altitude - level)
	await hold(p, 0, 0, 2.0)
	check("the glider flies on after the tow", not p.flight.hoisted and not p.flight.stalled, p.flight.speed)
	var way: Vector2 = p.velocity.normalized()
	var start: Vector2 = p.pos
	p.use_burst()
	await hold(p, 0, 0, 2.0)
	check("hoisted, it hangs nose down", p.flight.pitch < -0.9, p.flight.pitch)
	check("and drifts on the way it was going", (p.pos - start).normalized().dot(way) > 0.99 and p.pos.distance_to(start) > 200.0, p.pos - start)
	check("the balloon is really there", TowBalloon.flying.size() == 1 and TowBalloon.flying[0].altitude > p.altitude)
	TowBalloon.flying[0].take_hit(99.0)
	await frames(3)
	check("popping it ends the tow", TowBalloon.flying.is_empty() and not p.flight.hoisted)

	for over_the_top in [false, true]:
		p = await empty_sky("red_baron")
		await hold(p, 0, 0, 1.0)
		level = p.altitude
		var nose: float = p.flight.heading
		var speed: float = p.flight.speed
		check("light craft can flip", p.flip(over_the_top))
		await hold(p, 0, 0, 1.3)
		var name_of: String = "over the top" if over_the_top else "nose over"
		check("flip %s reverses direction" % name_of, absf(angle_difference(p.flight.heading, nose)) > 3.0 and p.velocity.dot(Vector2.from_angle(nose)) < -200.0, p.flight.heading)
		check("flip %s changes height the right way" % name_of, absf(p.altitude - level - (90.0 if over_the_top else -90.0)) < 25.0, p.altitude - level)
		check("flip %s keeps you flying" % name_of, p.flight.speed > speed * 0.7 and not p.flight.stalled and not p.flight.is_flipping(), p.flight.speed)
		check("no second flip straight away", not p.flip(false))
	for id in ["dreadnought", "gyrocopter", "balloon"]:
		p = await empty_sky(id)
		check("%s does not flip" % id, not p.flip(false))

	p = await empty_sky("balloon")
	level = p.altitude
	var from: Vector2 = p.pos
	await hold(p, 0, 1, 10.0)
	check("balloon climbs", p.altitude > level + 250.0, p.altitude - level)
	check("wind carries the balloon", p.pos.distance_to(from) > 300.0, p.pos.distance_to(from))

	p = await empty_sky("red_baron")
	p.fuel = 0.0
	level = p.altitude
	await hold(p, 0, 0, 8.0)
	check("out of fuel means gliding down, not falling", p.altitude < level - 40.0 and p.altitude > level - 900.0, p.altitude - level)


func foe(at: Vector2, height: float, id: String = "bandit_fighter") -> Craft:
	var craft: Craft = Craft.create(id, "bandit", at, height, 0.0)
	craft.lost.connect(Game.sky.director._on_enemy_lost)
	craft.notoriety = 2
	Game.sky.add_child(craft)
	craft.carried = true  # held still, as a target
	craft.velocity = Vector2.ZERO
	return craft


func shoot_for(p: Craft, seconds: float) -> void:
	p.get_node("Pilot").set_process(false)
	p.arms.trigger = true
	await frames(int(seconds * 60.0))
	p.arms.trigger = false
	await frames(50)


func _test_combat() -> void:
	await _test_lens()
	var p: Craft = await empty_sky("red_baron")
	var target: Craft = foe(p.pos + Vector2(620, 0), p.altitude + 20.0)
	await shoot_for(p, 0.4)
	check("level target is hit", not is_instance_valid(target) or target.damage.total_left() < 1.0)
	if is_instance_valid(target):
		target.queue_free()
	target = foe(p.pos + Vector2(620, 0), p.altitude + 190.0)
	await shoot_for(p, 0.4)
	check("target two bands up is safe from level guns", target.damage.total_left() == 1.0, target.damage.total_left())
	target.queue_free()
	await hold(p, 0, -1, 1.5)
	var reach: float = 420.0
	target = foe(p.pos + Vector2(reach, 0) + p.velocity * 0.2, p.altitude + tan(p.flight.pitch) * reach + p.vertical_speed * 0.2)
	await shoot_for(p, 0.3)
	check("diving lets you hit bands below", not is_instance_valid(target) or target.damage.total_left() < 1.0)

	p = await empty_sky("red_baron")
	var healthy: float = 0.0
	await hold(p, -1, 0, 2.0)
	healthy = absf(p.flight.turn_rate_now)
	p.damage.hurt(section(p, "left_wing"), section(p, "left_wing")["max"] * 0.8)
	section(p, "left_wing")["fire"] = false
	await hold(p, 1, 0, 1.5)
	check("a shot-up left wing makes turning right harder", absf(p.flight.turn_rate_now) < healthy * 0.85, "%.2f was %.2f" % [p.flight.turn_rate_now, healthy])
	p = await empty_sky("red_baron")
	section(p, "engine")["hp"] = 0.0
	await hold(p, 0, 0, 3.0)
	check("a dead engine glides", is_instance_valid(p) and p.vertical_speed < -3.0, p.vertical_speed)
	await _test_cripple()

	p = await empty_sky("red_baron")
	section(p, "tail")["hp"] = section(p, "tail")["max"] * 0.5
	section(p, "tail")["fire"] = true
	await hold(p, 0, -1, 6.0)
	check("a long fast dive blows out a fire", not section(p, "tail")["fire"], p.flight.speed)

	p = await empty_sky("red_baron")
	var ship: Craft = foe(p.pos + Vector2(0, 0), p.altitude, "zeppelin")
	ship.take_hit(100.0, ship.pos, ship.altitude, p)
	var side: float = 1.0 - ship.damage.total_left()
	ship.take_hit(100.0, ship.pos, ship.altitude + 100.0, p)
	var top: float = 1.0 - ship.damage.total_left() - side
	check("zeppelin is soft on top", top > side * 3.0, "%.3f vs %.3f" % [top, side])

	p = await empty_sky("red_baron")
	target = foe(p.pos + Vector2(500, 0), p.altitude)
	target.last_attacker = p
	var money: int = Game.money
	target.destroy()
	check("bounty is paid", Game.money > money, Game.money - money)

	p = await empty_sky("dreadnought")
	target = foe(p.pos, p.altitude - 300.0)
	target.pos = Bomb.landing_point(p, 292.0)
	p.arms._drop_bomb()
	await frames(200)
	check("bombs fall onto craft below", not is_instance_valid(target) or target.damage.total_left() < 1.0)
	p = await empty_sky("balloon")
	target = foe(p.pos + Vector2(120, 0), p.altitude + 80.0)
	p.arms._discharge()
	check("the coil needs no aiming", target.damage.total_left() < 1.0)


# Losing a big piece must leave you in the air, warned, and barely flying.
func _test_cripple() -> void:
	for kind in ["left_wing", "right_wing", "tail"]:
		var p: Craft = await empty_sky("red_baron")
		var wander: float = 0.0
		section(p, kind)["hp"] = 0.0
		var was: float = p.flight.heading
		p.get_node("Pilot").set_process(false)
		for i in 60 * 8:
			await get_tree().process_frame
			wander += absf(angle_difference(was, p.flight.heading))
			was = p.flight.heading
		check("no %s: still flying, warned, hard to hold" % kind, is_instance_valid(p) and Game.player == p and p.damage.should_bail() and wander > 0.8, wander)
	var p: Craft = await empty_sky("red_baron")
	section(p, "right_wing")["hp"] = 0.0
	await hold(p, -1, 0, 1.0)
	var heading: float = p.flight.heading
	await hold(p, -1, 0, 4.0)
	check("full opposite stick just about holds it straight", absf(angle_difference(heading, p.flight.heading)) < 0.9, angle_difference(heading, p.flight.heading))
	check("no flips on one wing", not p.flip(false))
	for part in p.damage.sections:
		part["hp"] = 0.0
	p.damage._warned_for = 0.0
	await frames(60)
	check("shot to pieces, you still get a moment to jump", is_instance_valid(p) and Game.player == p)
	await frames(60 * 3)
	check("staying in means going down with it", Game.player == null and Game.faller == null and Game.sky._ended)
	get_tree().paused = false
	var foe: Craft = (await empty_sky("red_baron")).get_parent().director.spawn_one(Table.find("res://data/enemies.csv", "scout"), Vector2(400, 300), 9000.0, 0.0)
	var plain: CraftStats = CraftStats.load_craft("bandit_scout")
	check("health is doubled for them and for you", foe.damage.sections[0]["max"] == plain.sections[0]["max"] * 2.0 and Game.player.damage.sections[0]["max"] == 60.0)
	section(foe, "tail")["hp"] = 0.0
	await frames(3)
	check("enemies still go down at once", not is_instance_valid(foe))


func _test_replay() -> void:
	Rules.replay_on = true
	var p: Craft = await empty_sky("red_baron")
	var ace: Craft = Game.sky.director.spawn_one(Table.find("res://data/enemies.csv", "ace"), p.pos + Vector2(300, 60), p.altitude, 0.0)
	await frames(90)
	var replay: Replay = Game.sky.replay
	ace.destroy()
	await frames(60)
	check("nothing plays at once", not replay.playing)
	await frames(40)
	check("a big kill is replayed", replay.playing and get_tree().paused)
	check("with a stand-in for each craft", replay._actors.size() >= 2, replay._actors.size())
	check("that is really drawn", replay._actors.values().all(func(a: WorldEntity) -> bool: return not a is Replay.Actor or a.airframe._item.is_valid()))
	var health: float = p.damage.total_left()
	var clock: float = Game.seconds
	var length: int = 0
	while replay.playing and length < 60 * 30:
		length += 1
		await get_tree().process_frame
	check("it ends by itself in good time", length > 120 and length < 60 * 13, length / 60.0)
	print("  replay took %.1f s" % (length / 60.0))
	check("and the game goes on where it stopped", not get_tree().paused and Game.player == p and p.visible and p.damage.total_left() == health and Game.seconds - clock < 0.1)
	await frames(2)
	check("no stand-ins are left behind", Game.sky.get_children().filter(func(n: Node) -> bool: return n is Replay.Actor).is_empty())
	p.destroy(true)
	await frames(100)
	check("your death is replayed", replay.playing)
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	Input.parse_input_event(esc)
	await frames(3)
	check("Esc skips it", not replay.playing and Game.sky.end_panel.visible)
	Game.sky.end_panel._watch(false)
	await frames(5)
	check("and it can be watched again", replay.playing)
	replay.stop()
	await frames(2)
	check("then the menu is back", Game.sky.end_panel.visible and get_tree().paused)
	get_tree().paused = false
	Rules.replay_on = false


func landed() -> void:
	for i in 60 * 25:
		if Game.sky.shop.visible:
			return
		await get_tree().process_frame


# Try every craft from all over the landing funnel, at both ends.
func _test_landing() -> void:
	for id in ["red_baron", "twin_prop", "dreadnought", "balloon", "glider", "gyrocopter", "rocketeer"]:
		await open("02_landing", id)
		var p: Craft = Game.player
		var strip: Island = Game.sky.first_waystation()
		var dice := RandomNumberGenerator.new()
		dice.seed = 11
		var inside: int = 0
		var found: int = 0
		var ends: Dictionary = {}
		for i in 300:
			p.pos = strip.pos + Vector2(dice.randf_range(-1700, 1700), dice.randf_range(-800, 800))
			p.altitude = strip.altitude + dice.randf_range(10, 800)
			p.flight.heading = dice.randf_range(-PI, PI)
			if not strip.can_land(p) or strip.is_solid_at(p.pos, p.altitude):
				continue
			inside += 1
			var path: LandingPath = LandingPath.plan(strip, p)
			if path != null:
				found += 1
				ends[roundi(cos(path.heading_down))] = true
				if path.points[path.points.size() - 1].distance_to(strip.pos) > 200.0 or path.heights[path.heights.size() - 1] > strip.altitude + 7.0:
					check("%s path ends on the strip" % id, false, path.points[path.points.size() - 1])
		check("%s nearly always finds a way down" % id, inside > 30 and found >= inside * 0.93, "%d of %d" % [found, inside])
		if id != "balloon":
			check("%s uses both ends" % id, ends.size() == 2, ends)

	# And really fly the hard one: a dreadnought, high up and pointing sideways.
	await open("02_landing", "dreadnought")
	var big: Craft = Game.player
	var base: Island = Game.sky.first_waystation()
	big.pos = base.pos + Vector2(1300, 350)
	big.altitude = base.altitude + 700.0
	big.flight.heading = -PI * 0.55
	big.flight.track = big.flight.heading
	Game.sky._refresh_active_islands()
	var health: float = big.damage.total_left()
	Game.sky._interact()
	check("a high, sideways dreadnought may land", big.carried)
	var began: float = Game.seconds
	var worst_jump: float = 0.0
	while not Game.sky.shop.visible and Game.seconds < began + 25.0:
		var was: Vector2 = big.pos
		await get_tree().process_frame
		worst_jump = maxf(worst_jump, big.pos.distance_to(was))
	check("and gets there without a scratch", Game.sky.shop.visible and big.damage.total_left() == health)
	check("smoothly", worst_jump < 9.0, worst_jump)
	check("in reasonable time", Game.seconds - began < 14.0, Game.seconds - began)
	print("  dreadnought landing took %.1f s" % (Game.seconds - began))
	get_tree().paused = false


func _test_world() -> void:
	await open("02_landing")
	var p: Craft = Game.player
	var strip: Island = Game.sky.first_waystation()
	p.pos = strip.strip_start() - Vector2(500, 40)
	p.altitude = strip.altitude + 90.0
	check("lined up means you can land", strip.can_land(p))
	p.flight.heading = PI
	check("close in and pointing away means you cannot", not strip.can_land(p) or p.pos.distance_to(strip.pos) < Rules.landing_overhead_radius)
	p.flight.heading = 0.0
	p.altitude = strip.altitude + 700.0
	check("far too high at the strip end means you cannot", not strip._in_cone(p, 700.0, 0.0))
	p.altitude = strip.altitude + 90.0
	section(p, "tail")["hp"] = 4.0
	p.fuel = 0.3
	Game.cargo.append({"to": strip.title, "pay": 77, "goods": "Test", "climb": 0.0})
	var money: int = Game.money
	Game.sky._refresh_active_islands()
	Game.sky._interact()
	await landed()
	var shop: Shop = Game.sky.shop
	check("landing opens the shop", shop.visible and get_tree().paused)
	check("freight pays on arrival", Game.money == money + 77, Game.money - money)
	for tab in ["Repairs", "Craft upgrades", "Crew", "Freight", "Pilot gear", "Craft for sale"]:
		shop._tab = tab
		shop._rebuild()
		await frames(1)
		var buttons: Array[Node] = shop.find_children("*", "Button", true, false)
		check("shop tab %s has something in it" % tab, buttons.size() > 7, buttons.size())
	shop._tab = "Repairs"
	shop._rebuild()
	await frames(2)
	money = Game.money
	for label in ["Fuel", "Repair everything"]:
		press_row(shop, label)
		await frames(2)
	check("repairs and fuel work and cost money", p.damage.total_left() > 0.999 and p.fuel == 1.0 and Game.money < money, "%s %s" % [p.damage.total_left(), p.fuel])
	var fit: Fittings = Fittings.of(p)
	var ceiling: float = p.stats.ceiling
	for id in ["super1", "guns", "engine", "wings", "tank", "armour", "cargo", "monkey", "lookout", "sealed"]:
		fit.fit(id)
	check("supercharger raises the ceiling", p.stats.ceiling == ceiling + 6000.0)
	shop._change_craft("gyrocopter")
	await frames(2)
	check("can buy a different craft", Game.player.stats.id == "gyrocopter")
	shop._leave()
	await get_tree().create_timer(2.4).timeout
	check("take-off hands back control", not Game.player.carried and not Game.sky.input_locked and Game.player.altitude > strip.altitude + 50.0)

	p = Game.player
	p.protected_time = 0.0
	p.pos = strip.pos - Vector2(strip.radius * 1.25, 0)
	p.altitude = strip.altitude - 60.0
	p.flight.heading = 0.0
	p.flight.track = 0.0
	Game.sky._refresh_active_islands()
	var before: float = p.damage.total_left()
	await hold(p, 0, 0, 1.5)
	check("flying into an island hurts badly", not is_instance_valid(p) or p.damage.total_left() < before - 0.2, p.damage.total_left() if is_instance_valid(p) else "lost")

	p = await empty_sky("red_baron", 21000.0)
	p.stats.ceiling = 60000.0
	for i in 60:
		Game.sky.vitals._process(1.0)
	check("no mask at 21,000 ft means blacking out", Game.sky.vitals.unconscious, Game.sky.vitals.oxygen_debt)
	Game.gear["mask"] = true
	for i in 20:
		Game.sky.vitals._process(1.0)
	check("a mask fixes it", not Game.sky.vitals.unconscious)

	await open("12_high_altitude")
	var airship: Craft = Game.crafts.filter(func(c: Craft) -> bool: return c.stats.id == "merchant")[0]
	Game.player.pos = airship.pos
	Game.player.altitude = airship.altitude + 70.0
	check("can hail an airship alongside", Game.sky.dockable_airship() == airship)
	Game.sky.start_riding(airship)
	var level: float = airship.altitude
	await frames(600)
	check("the lift climbs with you on it", Game.player.altitude > level + 500.0, Game.player.altitude - level)
	Game.sky.stop_riding()
	await frames(30)
	check("letting go gives control back", not Game.player.carried)

	await open("01_climbing_school")
	var vent: Island = Game.sky.all_islands.filter(func(i: Island) -> bool: return i.has_vent)[0]
	p = Game.player
	p.get_node("Pilot").set_process(false)
	p.pos = vent.pos
	p.altitude = vent.altitude + 200.0
	await frames(2)
	check("hot vents lift you", p.flight.lift > 40.0, p.flight.lift)


func press_row(shop: Shop, label: String) -> void:
	for node in shop.find_children("*", "Label", true, false):
		if node.text == label and not node.is_queued_for_deletion():
			for sibling in node.get_parent().get_children():
				if sibling is Button and not sibling.disabled:
					sibling.pressed.emit()
					return


# Markers and mouse go through the same bend as the picture.
func _test_lens() -> void:
	var p: Craft = await empty_sky("red_baron")
	await frames(10)
	var center: Vector2 = View.lens_center()
	var worst: float = 0.0
	var last: float = -1.0
	var in_order: bool = true
	for i in 60:
		var plain: Vector2 = center + Vector2(View.lens_radius_px() * 1.2 * i / 60.0, 0).rotated(0.7)
		var eye: Vector2 = View.through_lens(plain)
		worst = maxf(worst, View.from_lens(eye).distance_to(plain))
		in_order = in_order and eye.distance_to(center) > last
		last = eye.distance_to(center)
	check("lens and back again lands on the same spot", View.lens_active() and worst < 0.5, worst)
	var fits: bool = true
	for id in ["gyrocopter", "dreadnought", "glider"]:
		var other: Craft = await empty_sky(id)
		await frames(30)
		var tip: Vector2 = View.seen(other.pos + Vector2(other.reach_ft(), 0), other.altitude) - View.lens_center()
		fits = fits and tip.length() < View.lens_radius_px() * 0.85 and tip.length() > View.lens_radius_px() * 0.6
	check("the lens fits each craft snugly", fits)
	p = await empty_sky("red_baron")
	await frames(10)
	center = View.lens_center()
	check("the lens hides nothing at its edge", in_order)
	var ahead: Vector2 = View.seen(p.pos + Vector2.from_angle(0.4) * 150.0, p.altitude) - center
	var width: float = View.view_width_ft
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	get_viewport().push_input(wheel)
	check("the wheel zooms out", View.view_width_ft > width, View.view_width_ft)
	View.view_width_ft = width
	var key := InputEventKey.new()
	key.physical_keycode = KEY_L
	key.pressed = true
	get_viewport().push_input(key)
	check("L puts the magnifier away", not View.lens_active())
	View.lens_on = true
	check("the lens keeps directions true", absf(ahead.angle() - 0.4) < 0.02, ahead.angle())


func _splats() -> int:
	return Game.sky.get_children().filter(func(n: Node) -> bool: return n is Splat).size()


func _test_bailout() -> void:
	var p: Craft = await empty_sky("red_baron")
	Game.gear = {"parachute": true, "pistol": true, "grapple": true, "magnet": true}
	p.destroy()
	await frames(4)
	var f: Faller = Game.faller
	check("losing the craft starts a fall", is_instance_valid(f) and Game.player == null)
	await frames(60 * 12)
	check("free fall nears terminal speed in about 12 s", -f.vertical_speed > 135.0, f.vertical_speed)
	check("about 1,500 ft gone by then", f.fallen > 900.0 and f.fallen < 1900.0, f.fallen)
	f._toggle(Faller.PARACHUTE, "parachute")
	await frames(200)
	check("a parachute slows you to a fifth", -f.vertical_speed < 40.0, f.vertical_speed)
	for craft in Game.crafts.duplicate():
		craft.queue_free()
	await frames(2)
	var prey: Craft = Game.sky.director.spawn_one(Table.find("res://data/enemies.csv", "scout"), f.pos + Vector2(150, 0), f.altitude - 40.0, 0.0)
	await frames(2)
	f.throw_grapple(View.seen(prey.pos, prey.altitude))
	await frames(90)
	check("grapple and pistol steal the craft", Game.player == prey and prey.faction == "player", Game.player)
	await hold(prey, 1, 0, 1.0)
	check("the stolen craft flies", prey.velocity.length() > 80.0)

	p = await empty_sky("red_baron", 500.0)
	p.get_node("Pilot").set_process(false)
	p.climb_input = -1.0
	await frames(60 * 5)
	check("flying into the ground ends the run", Game.player == null and Game.sky._ended, p)
	check("and leaves a mark", _splats() >= 2, _splats())
	p = await empty_sky("red_baron", 900.0)
	p.destroy()
	await frames(4)
	Game.faller.vertical_speed = -120.0
	await frames(60 * 7)
	check("a pilot falling to the ground is a splat", Game.sky._ended and _splats() >= 1, _splats())

	await open("02_landing")
	Game.player.destroy()
	await frames(4)
	f = Game.faller
	var strip: Island = Game.sky.first_waystation()
	f.pos = strip.pos + Vector2(0, -60)
	f.altitude = strip.altitude + 30.0
	f.fallen = 0.0
	f.vertical_speed = -10.0
	Game.sky._refresh_active_islands()
	await frames(120)
	check("a short drop onto a waystation is survived", f.standing and Game.sky.shop.visible)
	Game.sky.shop._change_craft("red_baron")
	Game.sky.shop._leave()
	await get_tree().create_timer(2.4).timeout
	check("buying a craft puts you back in the air", is_instance_valid(Game.player) and not Game.player.carried)

	await empty_sky("red_baron")
	Game.player.destroy()
	await frames(4)
	Game.faller.fallen = 6650.0
	await frames(3)
	check("fall too far and the run ends", Game.sky._ended)
	get_tree().paused = false


# Every sight must build, stand on its island and be solid where it looks solid.
func _test_sights() -> void:
	for kind in LandmarkPlan.KINDS:
		var plan: LandmarkPlan = LandmarkPlan.make(kind, 0.0, 0.4, 3)
		check("%s has something to see" % kind, not plan.blocks.is_empty() or not plan.trees.is_empty() or not plan.shore.is_empty())
		check("%s has its own map piece" % kind, load("res://scenes/map_pieces/sight_%s.tscn" % kind).instantiate().kind == kind)
	await open("00_big_world")
	var sights: int = 0
	var placed: int = Game.sky.map.get_children().filter(func(n: Node) -> bool: return n is MapLandmark).size()
	for island in Game.sky.all_islands:
		sights += island.landmarks.size()
		for sight in island.landmarks:
			if sight.plan.kind == "castle":
				var tower: Vector2 = island.pos + sight.at + Vector2(-42, 0).rotated(sight.plan.turn) * sight.plan.size / 230.0
				check("%s's castle keep is solid" % island.title, island.is_solid_at(tower, island.altitude + 60.0) and not island.is_solid_at(tower, island.altitude + 900.0))
			check("%s: its %s is on dry land" % [island.title, sight.plan.kind], island.surface_at(island.pos + sight.at) >= island.altitude)
	check("every sight found an island", sights == placed and sights > 50, "%d of %d" % [sights, placed])
	# Fly to each big island in turn: the slowest single frame is the hitch you would feel.
	var p: Craft = Game.player
	p.protected_time = 1000.0
	Game.sky.input_locked = false
	var worst: int = 0
	for island in Game.sky.all_islands:
		if island.radius < 1000.0:
			continue
		p.carried = true
		p.pos = island.pos + Vector2(island.radius * 0.5, 0)
		p.altitude = island.altitude + 1200.0
		View.snap_to(p)
		for i in 40:
			var before: int = Time.get_ticks_msec()
			await get_tree().process_frame
			worst = maxi(worst, Time.get_ticks_msec() - before)
	check("no stutter on reaching a big island", worst < 100, worst)
	print("  slowest frame on reaching a big island took %d ms" % worst)
	check("places are named as you reach them", Game.sky.all_islands.filter(func(i: Island) -> bool: return i.spotted).size() >= 1)


func _test_levels() -> void:
	var levels: Array[Dictionary] = Levels.all()
	check("levels are found", levels.size() >= 16, levels.size())
	for level in levels:
		var file: String = level["path"].get_file().get_basename()
		await open(file)
		await frames(20)
		check("%s starts" % file, Game.subject() != null)
		check("%s has a name and a description" % file, level["title"] != "" and level["blurb"] != "")
		for island in Game.sky.all_islands:
			if island.kind != "waystation":
				continue
			var blocked: String = ""
			for i in 32:  # nothing solid on the way down to either end of any runway
				var back: float = 100.0 + (i % 16) * 50.0
				var down: float = island.strip_heading + (PI if i >= 16 else 0.0)
				var spot: Vector2 = island.pos - Vector2.from_angle(down) * (island.strip_length * 0.5 + back)
				for other in Game.sky.all_islands:
					if other != island and other.is_solid_at(spot, island.altitude + 40.0 + back * 0.08):
						blocked = other.title
			check("%s: %s has a clear approach" % [file, island.title], blocked == "", blocked)
	await open("03_duel")
	for i in 5:
		await frames(10)
		for craft in Game.crafts.duplicate():
			if craft != Game.player:
				craft.destroy()
	await get_tree().create_timer(4.5).timeout
	check("beating everyone clears the level", Game.sky._cleared and Game.sky.end_panel.visible, "%s foes, %s waiting, %.1f s, quiet %.1f, player %s" % [Game.sky.director.hostile_count(), Game.sky.director.waiting_patrols.size(), Game.seconds, Game.sky._quiet_time, Game.player])
	get_tree().paused = false
