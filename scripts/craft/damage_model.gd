class_name DamageModel
extends RefCounted
# Health by section, never as one bar. Each section, when hurt, takes away
# something you can FEEL: engines cost speed and climb, wings cost turning (and
# pull you to that side), the tail costs crispness, an envelope costs lift.

signal section_changed(section: Dictionary, old_condition: int)

enum { MINT, WEATHERED, DAMAGED, SMOKING, ON_FIRE, OUT }
const CONDITION_NAMES: Array[String] = ["Mint", "Weathered", "Damaged", "Smoking", "On fire", "Out of commission"]

var sections: Array[Dictionary] = []
var armour: float = 0.0
var has_player: bool = false  # you get to nurse a wreck; other pilots give up at once
var _dive_time: float = 0.0
var _warned_for: float = 0.0  # seconds since the bail-out warning came on


func _init(stats: CraftStats) -> void:
	armour = stats.armour
	for template in stats.sections:
		var section: Dictionary = template.duplicate()
		section["hp"] = section["max"]
		section["fire"] = false
		sections.append(section)


func toughen(factor: float) -> void:
	for section in sections:
		section["max"] *= factor
		section["hp"] *= factor


static func condition(section: Dictionary) -> int:
	var left: float = section["hp"] / section["max"]
	if left <= 0.0:
		return OUT
	if section["fire"]:
		return ON_FIRE
	if left <= 0.35:
		return SMOKING
	if left <= 0.65:
		return DAMAGED
	return WEATHERED if left <= 0.92 else MINT


# local_hit: where it struck, relative to the craft (forward, right) in feet.
func hit(amount: float, local_hit: Vector2) -> Dictionary:
	var nearest: Dictionary = sections[0]
	for section in sections:
		if section["hp"] <= 0.0 and sections.size() > 1:
			continue  # already gone; let the shot find something that matters
		if nearest["hp"] <= 0.0 or local_hit.distance_to(section["offset"]) < local_hit.distance_to(nearest["offset"]):
			nearest = section
	hurt(nearest, amount * (1.0 - armour))
	return nearest


func hurt(section: Dictionary, amount: float) -> void:
	var before: int = condition(section)
	section["hp"] = maxf(section["hp"] - amount, 0.0)
	var left: float = section["hp"] / section["max"]
	if left > 0.0 and left < 0.35 and not section["fire"] and randf() < amount / section["max"] * 1.8:
		section["fire"] = true
	if section["hp"] <= 0.0:
		section["fire"] = false
	if condition(section) != before:
		section_changed.emit(section, before)


# Something big hit everything at once: rock, a bomb, another craft.
func crash(amount: float, local_hit: Vector2) -> void:
	var worst: Dictionary = hit(amount / maxf(1.0 - armour, 0.1), local_hit)
	for section in sections:
		if section != worst:
			hurt(section, amount * 0.35)


func step(delta: float, fast_dive: bool) -> void:
	_warned_for = _warned_for + delta if should_bail() else 0.0
	_dive_time = _dive_time + delta if fast_dive else 0.0
	for section in sections:
		if not section["fire"]:
			continue
		if _dive_time > Rules.dive_extinguish_seconds:
			section["fire"] = false  # the slipstream blew it out
			section_changed.emit(section, ON_FIRE)
			continue
		hurt(section, Rules.fire_damage_per_second * delta)
		if randf() < Rules.fire_spread_chance * delta:
			var other: Dictionary = sections.pick_random()
			if other["hp"] > 0.0:
				hurt(other, other["max"] * 0.1)
				other["fire"] = other["hp"] > 0.0 and other["hp"] / other["max"] < 0.8


# 1 when healthy, unaffected by scratches, then sliding away to 0.
static func usefulness(section: Dictionary) -> float:
	var left: float = section["hp"] / section["max"]
	return 0.0 if left <= 0.0 else lerpf(0.3, 1.0, smoothstep(0.05, 0.75, left))


func average_usefulness(kind: String) -> float:
	var total: float = 0.0
	var count: int = 0
	for section in sections:
		if section["kind"] == kind:
			total += usefulness(section)
			count += 1
	return total / count if count > 0 else 1.0


func has_kind(kind: String) -> bool:
	return sections.any(func(s: Dictionary) -> bool: return s["kind"] == kind)


func total_left() -> float:
	var hp: float = 0.0
	var full: float = 0.0
	for section in sections:
		hp += section["hp"]
		full += section["max"]
	return hp / full


func is_gone(kind: String) -> bool:
	return has_kind(kind) and average_usefulness(kind) <= 0.0


func is_lost() -> bool:
	if has_player:
		return total_left() < Rules.blows_up_at and _warned_for > Rules.bail_warning_seconds
	return is_crippled() or total_left() < 0.12


func should_bail() -> bool:
	return is_crippled() or total_left() < 0.25


# A dead engine still glides. Without a wing, the envelope, the hull or the tail,
# nobody can really fly it.
func is_crippled() -> bool:
	for kind in ["left_wing", "right_wing", "tail", "hull"]:
		if is_gone(kind):
			return true
	var envelopes: Array[Dictionary] = sections.filter(func(s: Dictionary) -> bool: return s["kind"] == "envelope")
	if envelopes.size() > 0:
		var holed: int = envelopes.filter(func(s: Dictionary) -> bool: return s["hp"] <= 0.0).size()
		if holed * 2 > envelopes.size() or holed == envelopes.size():
			return true
	return false


func worst_condition() -> int:
	var worst: int = MINT
	for section in sections:
		worst = maxi(worst, condition(section))
	return worst


func repair(section: Dictionary, amount: float, cap: float = 1.0) -> void:
	section["hp"] = clampf(section["hp"] + amount, section["hp"], maxf(section["max"] * cap, section["hp"]))
	if section["hp"] / section["max"] > 0.35:
		section["fire"] = false
