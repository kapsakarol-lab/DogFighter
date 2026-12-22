class_name Replay
extends CanvasLayer
# The gun camera. It quietly notes where everything was for the last few seconds,
# then stops the game and acts it out again in slow motion with stand-ins.
# Notes rather than pictures, so slow motion stays smooth and the camera is free to
# move in close. Settings are under "Replay" in scenes/autoload/rules.tscn.

signal finished

const NOTES_PER_SECOND: float = 30.0
const KEEP_SECONDS: float = 9.0
# What one note holds, in order.
enum { TIME, X, Y, HEIGHT, TURN, BANK, PITCH, ROLL, FLAP, FLASH, LEAN, SIZE }

var playing: bool = false
var shown: Dictionary = {}  # which one was played last, so nothing is shown twice
var last_lost: Dictionary = {}  # the last craft to go down: who, when, by whom
var _clock: float = 0.0  # stops with the game, so menus leave no gap
var _note_clock: float = 0.0
var _tracks: Dictionary = {}  # node id -> {node kind, notes}
var _sparks: Array[Dictionary] = []  # smoke, fire and bullets: noted once at birth, because they fly on rails
var _big_kill_wait: float = -1.0

var _time: float
var _until: float
var _moment: float
var _star: int
var _other: int
var _actors: Dictionary = {}  # track id -> stand-in
var _spark_actors: Dictionary = {}
var _ends: Dictionary = {}  # craft id -> when its wreck takes over
var _hidden: Array[WorldEntity] = []
var _camera_spot: Vector3
var _camera_width: float
var _was: Dictionary = {}
var _film: ColorRect
var _title: Label
var _screen: Control


# A stand-in for anything with an airframe.
class Actor extends WorldEntity:
	var airframe: Airframe
	var note: PackedFloat32Array

	func sync_view() -> void:
		super()
		airframe.rotation = note[TURN]
		airframe.bank = note[BANK]
		airframe.pitch = note[PITCH]
		airframe.flip_roll = note[ROLL]
		airframe.flap_amount = note[FLAP]
		airframe.flash = note[FLASH]
		airframe.scale = Vector2.ONE * note[SIZE]
		airframe.view_tilt = (pos - View.cam_pos) * (View.scale_at(altitude) / View.camera_height) + Vector2(0.0, note[LEAN])


func _ready() -> void:
	layer = 4  # over the world and the lens, under the menus
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 90  # after everything has moved
	_screen = Control.new()
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	_screen.visible = false
	_screen.theme = Look.theme()
	add_child(_screen)
	_film = ColorRect.new()
	_film.set_anchors_preset(Control.PRESET_FULL_RECT)
	_film.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var film_material := ShaderMaterial.new()
	film_material.shader = load("res://scripts/ui/replay.gdshader")
	_film.material = film_material
	_screen.add_child(_film)
	for top in [true, false]:  # cinema bars
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.set_anchors_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
		bar.offset_top = 0.0 if top else -64.0
		bar.offset_bottom = 64.0 if top else 0.0
		_screen.add_child(bar)
	_title = _caption(HORIZONTAL_ALIGNMENT_LEFT)
	_caption(HORIZONTAL_ALIGNMENT_RIGHT).text = "Esc   skip"


func _caption(side: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	label.offset_top = -52.0
	label.offset_bottom = -12.0
	label.offset_left = 32.0
	label.offset_right = -32.0
	label.horizontal_alignment = side
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 26)
	label.add_theme_color_override("font_color", Color("f3e6c4"))
	_screen.add_child(label)
	return label


func _process(delta: float) -> void:
	if playing:
		_play_on(delta)
		return
	if get_tree().paused or not Rules.replay_on:
		return
	_clock += delta
	_note_clock -= delta
	if _note_clock <= 0.0:
		_note_clock = 1.0 / NOTES_PER_SECOND
		_note_everything()
	if _big_kill_wait > 0.0:
		_big_kill_wait -= delta
		# Never pull the pilot out of a landing or a fall for the sake of a film.
		if _big_kill_wait <= 0.0 and is_instance_valid(Game.player) and not Game.sky.input_locked:
			play(last_lost)


# --- Taking notes --------------------------------------------------------------

func _note_everything() -> void:
	for node: WorldEntity in get_tree().get_nodes_in_group("replayed"):
		var id: int = node.get_instance_id()
		if not _tracks.has(id):
			_tracks[id] = {"notes": [] as Array[PackedFloat32Array], "kind": _kind_of(node), "from": 0, "size": 30.0}
			_describe(node, _tracks[id])
		_tracks[id]["notes"].append(_note(node))
	var oldest: float = _clock - KEEP_SECONDS
	for id in _tracks.keys():
		var notes: Array = _tracks[id]["notes"]
		while not notes.is_empty() and notes[0][TIME] < oldest:
			notes.pop_front()
		if notes.is_empty():
			_tracks.erase(id)
	while not _sparks.is_empty() and _sparks[0]["born"] < oldest:
		_sparks.pop_front()


func _kind_of(node: WorldEntity) -> String:
	if node is Faller: return "pilot"
	if node is Bomb: return "bomb"
	if node is Dragon.Segment: return "segment"
	return "airframe"


# Whatever stays the same for as long as the thing exists.
func _describe(node: WorldEntity, track: Dictionary) -> void:
	if node is Craft:
		track["size"] = node.stats.length_ft
	elif node is Wreck:
		track["from"] = node.was_craft  # so the camera can follow it down
		track["size"] = node.length_ft
	if track["kind"] == "airframe":
		var frame: Airframe = node.airframe
		track["mesh"] = frame.mesh
		track["outline"] = frame.outline_color
	elif track["kind"] == "segment":
		for key in ["size", "tone", "wings", "is_tail"]:
			track[key] = node.get(key)


func _note(node: WorldEntity) -> PackedFloat32Array:
	var note := PackedFloat32Array([_clock, node.pos.x, node.pos.y, node.altitude, 0, 0, 0, 0, 0, 0, 0, 1])
	if node is Dragon.Segment:
		note[TURN] = node.turn
		note[FLAP] = node.beat
	elif node is Faller:
		note[TURN] = node._facing
		note[FLAP] = node.device
		note[BANK] = float(node.standing)
	elif node is Bomb:
		note[TURN] = node.velocity.angle()
	else:
		var frame: Airframe = node.airframe
		note[TURN] = frame.rotation
		note[BANK] = frame.bank
		note[PITCH] = frame.pitch
		note[ROLL] = frame.flip_roll
		note[FLAP] = frame.flap_amount
		note[FLASH] = frame.flash
		note[SIZE] = frame.scale.x
		if node is Craft and node.stats.kind == "balloon":
			note[LEAN] = -node.balloon_lean
	return note


# Smoke, fire and bullets announce themselves when they appear.
func note_spark(node: WorldEntity) -> void:
	if playing or not Rules.replay_on:
		return
	var spark: Dictionary = {"born": _clock, "pos": node.pos, "altitude": node.altitude, "velocity": node.velocity, "vertical_speed": node.vertical_speed, "bullet": node is Bullet}
	if node is Bullet:
		spark["life"] = node.life
		spark["color"] = node.color
		node.tree_exited.connect(func() -> void: spark["life"] = _clock - spark["born"])
	else:
		for key in ["life", "size_from", "size_to", "color_from", "color_to"]:
			spark[key] = node.get(key)
	_sparks.append(spark)


func note_loss(craft: Craft) -> void:
	var by: Craft = craft.last_attacker if is_instance_valid(craft.last_attacker) else null
	last_lost = {"star": craft.get_instance_id(), "other": by.get_instance_id() if by != null else 0, "moment": _clock,
		"title": "%s   brought down%s" % [craft.title, " by a " + by.title if by != null and by.faction != "player" else ""]}
	if craft == Game.player:
		last_lost["title"] = "Your last flight"
	elif craft.notoriety >= Rules.replay_big_kill and craft.faction != "player":
		_big_kill_wait = Rules.replay_seconds_after


# --- Playing it back -----------------------------------------------------------

# The end of the run: whichever is newer, the craft going down or the pilot landing.
func the_end() -> Dictionary:
	if not last_lost.is_empty() and _clock - last_lost["moment"] < 0.5:
		return last_lost
	var body: WorldEntity = Game.subject()
	return {"star": body.get_instance_id() if body != null else 0, "other": 0, "moment": _clock, "title": "Your last flight"}


# Whatever just happened, for the button in the pause menu.
func just_now() -> Dictionary:
	var scene: Dictionary = the_end()
	scene["moment"] = _clock - Rules.replay_seconds_after
	scene["title"] = "A moment ago"
	if is_instance_valid(Game.player) and is_instance_valid(Game.player.last_attacker):
		scene["other"] = Game.player.last_attacker.get_instance_id()
	return scene


# Stops the game, shows the scene, and puts everything back. Wait for "finished".
func play(scene: Dictionary, again: bool = false) -> void:
	_big_kill_wait = -1.0
	if playing or scene.is_empty() or not Rules.replay_on or (scene == shown and not again) or not _tracks.has(scene["star"]):
		return
	shown = scene
	playing = true
	_star = scene["star"]
	_other = scene["other"]
	_moment = scene["moment"]
	_time = maxf(_moment - Rules.replay_seconds_before, _first_note())
	_until = minf(_moment + Rules.replay_seconds_after, _clock)
	_title.text = scene["title"]
	_ends.clear()
	for id in _tracks:
		if _tracks[id]["from"] != 0:
			_ends[_tracks[id]["from"]] = _tracks[id]["notes"][0][TIME]
	_was = {"paused": get_tree().paused, "lens": View.lens_on, "width": View._width, "zoom": View._zoom, "pos": View.cam_pos, "alt": View.cam_alt}
	get_tree().paused = true
	View.lens_on = false
	View._zoom = 1.0
	View._shake_offset = Vector2.ZERO
	for name in ["Markers", "Hud"]:
		Game.sky.get_node("Overlay/" + name).visible = false
	for child in Game.sky.get_children():
		if child is WorldEntity and (child.is_in_group("replayed") or child is Puff or child is Bullet):
			child.hidden_for_replay = true
			_hidden.append(child)
	_screen.visible = true
	_camera_width = 0.0
	_play_on(0.0)


func _first_note() -> float:
	var first: float = INF
	for id in _tracks:
		first = minf(first, _tracks[id]["notes"][0][TIME])
	return first


func _play_on(delta: float) -> void:
	# Quick lead-up, easing into slow motion around the moment itself.
	var pace: float = lerpf(Rules.replay_lead_speed, Rules.replay_slow_speed, smoothstep(-1.1, -0.5, _time - _moment))
	pace = lerpf(pace, Rules.replay_lead_speed * 0.7, smoothstep(0.25, 0.8, _time - _moment))
	_time += delta * pace
	if _time >= _until:
		stop()
		return
	_film.material.set_shader_parameter("clock", fmod(_time * 3.0, 60.0))
	_place_actors()
	_place_sparks()
	_place_camera(delta)


func _place_actors() -> void:
	for id in _tracks:
		var note: PackedFloat32Array = _note_at(_tracks[id]["notes"], _time)
		if note.is_empty() or _time >= _ends.get(id, INF):
			if _actors.has(id):
				_actors[id].queue_free()
				_actors.erase(id)
			continue
		if not _actors.has(id):
			_actors[id] = _cast(_tracks[id], note)
		var actor: WorldEntity = _actors[id]
		actor.pos = Vector2(note[X], note[Y])
		actor.altitude = note[HEIGHT]
		if actor is Actor:
			actor.note = note
		elif actor is Dragon.Segment:
			actor.turn = note[TURN]
			actor.beat = note[FLAP]
		elif actor is Faller:
			actor._facing = note[TURN]
			actor.device = int(note[FLAP])
			actor.standing = note[BANK] > 0.5
			actor._swing = note[TIME]
			actor.queue_redraw()
		elif actor is Bomb:
			actor.velocity = Vector2.from_angle(note[TURN])
			actor.queue_redraw()


func _cast(track: Dictionary, note: PackedFloat32Array) -> WorldEntity:
	var actor: WorldEntity
	match track["kind"]:
		"pilot": actor = Faller.new()
		"bomb": actor = Bomb.new()
		"segment":
			actor = Dragon.Segment.new()
			for key in ["size", "tone", "wings", "is_tail"]:
				actor.set(key, track[key])
		_:
			actor = Actor.new()
			actor.note = note
			actor.airframe = Airframe.new()
			actor.airframe.wear(track["mesh"])
			actor.airframe.outline_color = track["outline"]
			actor.add_child(actor.airframe)
	_put_on_stage(actor)
	return actor


func _put_on_stage(actor: WorldEntity) -> void:
	actor.process_mode = Node.PROCESS_MODE_ALWAYS
	Game.sky.add_child(actor)
	actor.remove_from_group("replayed")
	actor.set_process(false)  # it does as it is told; it does not fly
	actor.set_process_unhandled_input(false)


func _place_sparks() -> void:
	for i in _sparks.size():
		var spark: Dictionary = _sparks[i]
		var age: float = _time - spark["born"]
		if age < 0.0 or age >= spark["life"]:
			if _spark_actors.has(i):
				_spark_actors[i].queue_free()
				_spark_actors.erase(i)
			continue
		if not _spark_actors.has(i):
			var fresh: WorldEntity = Bullet.new() if spark["bullet"] else Puff.new()
			for key in (["color", "velocity"] if spark["bullet"] else ["life", "size_from", "size_to", "color_from", "color_to"]):
				fresh.set(key, spark[key])
			_put_on_stage(fresh)
			_spark_actors[i] = fresh
		var actor: WorldEntity = _spark_actors[i]
		actor.pos = spark["pos"] + spark["velocity"] * age
		actor.altitude = spark["altitude"] + spark["vertical_speed"] * age
		if actor is Puff:
			actor.age = age
			actor.queue_redraw()


# Between two notes, blend them. Before the first or well after the last, nothing.
func _note_at(notes: Array, time: float) -> PackedFloat32Array:
	var last: int = notes.size() - 1
	if time < notes[0][TIME] or time > notes[last][TIME] + 1.5 / NOTES_PER_SECOND:
		return PackedFloat32Array()
	if time >= notes[last][TIME]:
		return notes[last]
	var low: int = 0
	var high: int = last
	while high - low > 1:
		var half: int = (low + high) / 2
		if notes[half][TIME] <= time:
			low = half
		else:
			high = half
	var a: PackedFloat32Array = notes[low]
	var b: PackedFloat32Array = notes[high]
	var t: float = (time - a[TIME]) / maxf(b[TIME] - a[TIME], 0.0001)
	var mix: PackedFloat32Array = a.duplicate()
	for i in a.size():
		mix[i] = lerp_angle(a[i], b[i], t) if i in [TURN, PITCH, ROLL] else lerpf(a[i], b[i], t)
	return mix


# Follow the star, then its wreck. Keep the other party in the picture if they are close.
func _place_camera(delta: float) -> void:
	var note := PackedFloat32Array()
	var size: float = 30.0
	for id in _tracks:
		if id == _star or _tracks[id]["from"] == _star:
			var now: PackedFloat32Array = _note_at(_tracks[id]["notes"], _time)
			if not now.is_empty():
				note = now
				size = _tracks[id]["size"]
	if not note.is_empty():
		var spot := Vector3(note[X], note[Y], note[HEIGHT])
		var width: float = clampf(size * 14.0, 420.0, 2200.0)
		if _tracks.has(_other):
			var foe: PackedFloat32Array = _note_at(_tracks[_other]["notes"], _time)
			if not foe.is_empty():
				var gap: float = Vector2(foe[X] - note[X], foe[Y] - note[Y]).length()
				var share: float = 0.4 * (1.0 - smoothstep(500.0, 900.0, gap))
				spot = spot.lerp(Vector3(foe[X], foe[Y], note[HEIGHT]), share)
				width = maxf(width, minf(gap * 1.9, 1500.0) if share > 0.0 else width)
		if _camera_width == 0.0:
			_camera_spot = spot
			_camera_width = width
		_camera_spot = _camera_spot.lerp(spot, 1.0 - exp(-9.0 * delta))
		_camera_width = lerpf(_camera_width, width, 1.0 - exp(-1.6 * delta))
	View.stage(Vector2(_camera_spot.x, _camera_spot.y), _camera_spot.z, maxf(_camera_width, 420.0))


func _input(event: InputEvent) -> void:
	if playing and event is InputEventKey and event.pressed:
		get_viewport().set_input_as_handled()
		if event.physical_keycode == KEY_ESCAPE and not event.echo:
			stop()


func stop() -> void:
	if not playing:
		return
	playing = false
	for actor in _actors.values() + _spark_actors.values():
		actor.queue_free()
	_actors.clear()
	_spark_actors.clear()
	for node in _hidden:
		if is_instance_valid(node):
			node.hidden_for_replay = false
	_hidden.clear()
	_screen.visible = false
	for name in ["Markers", "Hud"]:
		Game.sky.get_node("Overlay/" + name).visible = true
	View.lens_on = _was["lens"]
	View._zoom = _was["zoom"]
	View.stage(_was["pos"], _was["alt"], _was["width"])
	get_tree().paused = _was["paused"]
	if is_instance_valid(Game.player):
		Game.player.protected_time = maxf(Game.player.protected_time, 1.5)  # time to find your bearings
	finished.emit()
