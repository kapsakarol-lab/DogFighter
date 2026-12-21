class_name Shop
extends Control
# The waystation counter, and the smaller one on a merchant airship.
# The game is paused behind it. Every purchase rebuilds the lists, so prices
# and buttons are always up to date.

const UPGRADES: String = "res://data/upgrades.csv"
@export var lift_price: float = 0.08  ## Fractions of a run's income (R).
@export var airship_markup: float = 1.25
@export var passage_price: float = 0.1
@export var burst_price: float = 0.04
@export var freight_base_pay: float = 0.05
@export var freight_pay_per_climb_foot: float = 0.00002
@export var freight_pay_per_foot: float = 0.000007

var _island: Island = null
var _airship: Craft = null
var _tab: String = "Repairs"
var _offers: Dictionary = {}  # contracts on each island's board, by island name


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = Look.theme()
	visible = false


func open_waystation(island: Island) -> void:
	_island = island
	_airship = null
	_tab = "Repairs" if is_instance_valid(Game.player) else "Craft for sale"
	if not _offers.has(island.title):
		_offers[island.title] = _write_contracts(island)
	_open()


func open_airship(airship: Craft) -> void:
	_airship = airship
	_island = null
	_tab = "Passage"
	_open()


func _open() -> void:
	get_tree().paused = true
	visible = true
	_rebuild()


func _close() -> void:
	visible = false
	get_tree().paused = false


func _price(fraction: float) -> int:
	return Game.price(fraction * (airship_markup if _airship != null else 1.0))


func _rebuild() -> void:
	for child in get_children():
		child.queue_free()
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.04, 0.05, 0.45)
	shade.set_anchors_preset(PRESET_FULL_RECT)
	add_child(shade)
	var middle := CenterContainer.new()
	middle.set_anchors_preset(PRESET_FULL_RECT)
	add_child(middle)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(980, 600)
	middle.add_child(panel)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	panel.add_child(page)

	var top := HBoxContainer.new()
	page.add_child(top)
	var title: Label = Look.heading(_island.title if _island != null else "Merchant Airship")
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(title)
	top.add_child(Look.heading("$%d" % Game.money, 34))

	var tabs := HBoxContainer.new()
	page.add_child(tabs)
	var names: Array[String] = []
	if _airship != null:
		names.append("Passage")
	if is_instance_valid(Game.player):
		names.append_array(["Repairs", "Craft upgrades", "Crew"] if _airship == null else ["Repairs"])
		if _airship == null:
			names.append("Freight")
	names.append_array(["Pilot gear", "Craft for sale"])
	for tab_name in names:
		var tab: Button = Look.button(tab_name, func() -> void:
			_tab = tab_name
			_rebuild())
		if tab_name == _tab:
			tab.add_theme_stylebox_override("normal", Look.theme().get_stylebox("pressed", "Button"))
		tabs.add_child(tab)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 7)
	scroll.add_child(list)
	match _tab:
		"Repairs": _fill_repairs(list)
		"Craft upgrades": _fill_upgrades(list, "craft")
		"Crew": _fill_upgrades(list, "crew")
		"Pilot gear": _fill_upgrades(list, "gear")
		"Freight": _fill_freight(list)
		"Craft for sale": _fill_craft(list)
		"Passage": _fill_passage(list)

	var leave: Button = Look.button(_leave_text(), _leave)
	leave.custom_minimum_size.y = 46
	page.add_child(leave)  # not focused: a pilot still pressing Space must not take off again by accident


func _leave_text() -> String:
	if not is_instance_valid(Game.player):
		return "Jump off the edge"
	return "Take off" if _island != null else "Cast off"


func _leave() -> void:
	_close()
	if not is_instance_valid(Game.player):
		Game.sky.input_locked = false
		Game.faller.jump()
	elif _island != null:
		Game.sky.take_off()
	else:
		Game.sky.input_locked = false
		Game.player.protected_time = 3.0


# One line: what it is, what it does, and a button with the price.
func _row(list: VBoxContainer, title: String, detail: String, button_text: String, action: Callable, enabled: bool, tone: Color = Look.PAPER) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	list.add_child(row)
	var name_label := Label.new()
	name_label.text = title
	name_label.custom_minimum_size.x = 215
	name_label.add_theme_color_override("font_color", tone)
	row.add_child(name_label)
	var detail_label: Label = Look.note(detail)
	detail_label.size_flags_horizontal = SIZE_EXPAND_FILL
	detail_label.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(detail_label)
	var buy: Button = Look.button(button_text, func() -> void:
		action.call()
		if visible:
			_rebuild(), enabled)
	buy.custom_minimum_size.x = 150
	row.add_child(buy)


func _buy_row(list: VBoxContainer, title: String, detail: String, cost: int, action: Callable, tone: Color = Look.PAPER) -> void:
	_row(list, title, detail, "$%d" % cost, func() -> void:
		if Game.spend(cost):
			action.call(), Game.money >= cost, tone)


func _repair_cost(section: Dictionary) -> int:
	var missing: float = 1.0 - section["hp"] / section["max"]
	return 0 if missing < 0.01 else maxi(_price(Rules.repair_price * missing), 5)


func _fill_repairs(list: VBoxContainer) -> void:
	var craft: Craft = Game.player
	if craft.stats.fuel_seconds > 0.0:
		if craft.fuel < 0.99:
			var cost: int = maxi(_price(Rules.fuel_price * (1.0 - craft.fuel)), 5)
			# Never strand anyone: with an empty purse you still get enough to reach the next strip.
			if Game.money < cost and craft.fuel < 0.35:
				_row(list, "Fuel", "You are broke. They will put a little in the tank anyway.", "Free", func() -> void: craft.fuel = 0.35, true)
			else:
				_buy_row(list, "Fuel", "%d%% full" % roundi(craft.fuel * 100), cost, func() -> void: craft.fuel = 1.0)
		else:
			_row(list, "Fuel", "Tank is full", "Full", func() -> void: pass, false)
	if craft.stats.burst_kind != "none":
		var full: bool = craft.bursts_left >= craft.stats.burst_count
		var label: String = "Rocket" if craft.stats.burst_kind == "rocket" else "Tow balloon"
		if full:
			_row(list, label, "%d of %d on board" % [craft.bursts_left, craft.stats.burst_count], "Full", func() -> void: pass, false)
		else:
			_buy_row(list, label, "%d of %d on board" % [craft.bursts_left, craft.stats.burst_count], _price(burst_price), func() -> void: craft.bursts_left += 1)
	var total: int = 0
	for section in craft.damage.sections:
		total += _repair_cost(section)
	if total > 0:
		_buy_row(list, "Repair everything", "", total, func() -> void:
			for section in craft.damage.sections:
				craft.damage.repair(section, section["max"]), Color("ffcf5c"))
	for section in craft.damage.sections:
		var state: int = DamageModel.condition(section)
		var cost: int = _repair_cost(section)
		if cost == 0:
			_row(list, section["name"], DamageModel.CONDITION_NAMES[state], "Sound", func() -> void: pass, false)
		else:
			_buy_row(list, section["name"], DamageModel.CONDITION_NAMES[state], cost, func() -> void: craft.damage.repair(section, section["max"]))


func _fill_upgrades(list: VBoxContainer, kind: String) -> void:
	var fittings: Fittings = Fittings.of(Game.player) if is_instance_valid(Game.player) else null
	for item in Table.rows(UPGRADES):
		if item["kind"] != kind:
			continue
		var id: String = item["id"]
		var owned: int = int(Game.gear.has(id)) if kind == "gear" else fittings.owned.get(id, 0)
		if kind != "gear" and owned == 0 and not fittings.makes_sense(id):
			continue
		if owned >= int(item["max"]):
			_row(list, item["name"], item["blurb"], "Owned", func() -> void: pass, false, Color("9be38f"))
			continue
		if item["requires"] != "" and not fittings.owned.has(item["requires"]):
			_row(list, item["name"], item["blurb"], "Needs %s" % Table.find(UPGRADES, item["requires"])["name"], func() -> void: pass, false)
			continue
		var label: String = item["name"] + ("  (%d of %d)" % [owned, int(item["max"])] if item["max"] > 1.0 and owned > 0 else "")
		_buy_row(list, label, item["blurb"], _price(item["price"]), func() -> void:
			if kind == "gear":
				Game.gear[id] = true
			else:
				fittings.fit(id))


func _write_contracts(island: Island) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var places: Array = Game.sky.all_islands.filter(func(i: Island) -> bool:
		return i.kind == "waystation" and i != island and i.pos.distance_to(island.pos) < 9500.0 and absf(i.altitude - island.altitude) < 6500.0)
	places.shuffle()
	for place in places.slice(0, 3):
		var climb: float = maxf(place.altitude - island.altitude, 0.0)
		var pay: int = Game.price(freight_base_pay + climb * freight_pay_per_climb_foot + place.pos.distance_to(island.pos) * freight_pay_per_foot)
		result.append({"to": place.title, "pay": pay, "goods": ["Crates of tea", "Machine parts", "Mail sacks", "Lamp oil", "Tinned food", "Bolts of canvas"].pick_random(),
			"climb": place.altitude - island.altitude})
	return result


func _fill_freight(list: VBoxContainer) -> void:
	var slots: int = Game.player.stats.cargo_slots
	list.add_child(Look.note("Cargo slots used: %d of %d. Freight is lost if you lose the craft." % [Game.cargo.size(), slots]))
	for contract in Game.cargo:
		_row(list, contract["goods"], "On board, bound for %s" % contract["to"], "$%d" % contract["pay"], func() -> void: pass, false, Color("9be38f"))
	for contract in _offers[_island.title]:
		var climb: float = contract["climb"]
		var detail: String = "To %s, %s ft %s" % [contract["to"], Format.thousands(absf(climb)), "up" if climb > 0 else "down"]
		_row(list, contract["goods"], detail, "Take for $%d" % contract["pay"], func() -> void:
			Game.cargo.append(contract)
			_offers[_island.title].erase(contract), Game.cargo.size() < slots)


func _fill_craft(list: VBoxContainer) -> void:
	for row in CraftStats.playable_rows():
		if is_instance_valid(Game.player) and Game.player.stats.id == row["id"]:
			_row(list, row["display_name"], row["blurb"], "Yours", func() -> void: pass, false, Color("9be38f"))
			continue
		_buy_row(list, row["display_name"], row["blurb"], _price(row["price"]), func() -> void: _change_craft(row["id"]))


func _change_craft(craft_id: String) -> void:
	var at: Vector2
	var height: float
	if _island != null:
		at = _island.pos
		height = _island.altitude + 6.0
	else:
		at = _airship.pos
		height = _airship.altitude + _airship.radius + 14.0
	if is_instance_valid(Game.player):
		Game.player.queue_free()
	var craft: Craft = Game.sky.spawn_player(craft_id, at, height)
	craft.carried = _island != null
	Game.sky.landed_at = _island
	if _tab == "Craft for sale":
		_tab = "Repairs"


func _fill_passage(list: VBoxContainer) -> void:
	if is_instance_valid(Game.player):
		var high: float = _airship.get_node("Pilot").high
		_buy_row(list, "Ride the lift", "Hook on and be carried up as far as %s ft. Costs no fuel." % Format.thousands(high), _price(lift_price), func() -> void:
			_close()
			Game.sky.input_locked = false
			Game.sky.start_riding(_airship))
	else:
		_buy_row(list, "Safe passage", "They will drop you at the nearest waystation.", _price(passage_price), func() -> void:
			_close()
			Game.faller.taken_to_waystation(_airship))
	if not is_instance_valid(Game.player):
		list.add_child(Look.note("If you can pay for neither passage nor a craft, they throw you back."))
