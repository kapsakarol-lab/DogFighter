class_name TowBalloon
extends WorldEntity
# The glider's way back up: a gas canister bursts a balloon out of its tail, the
# glider swings nose down and the balloon hauls it skyward by the tail. It is a big soft target, so using one
# in the middle of a fight is a gamble.

const TOW_SECONDS: float = 7.0

static var flying: Array[TowBalloon] = []

@export var rope_back_ft: float = 34.0  ## How far behind the glider it rides. Far enough that you can still see the glider.
@export var rope_up_ft: float = 30.0
@export var radius: float = 16.0
@export var hit_points: float = 14.0
@export var inflate_seconds: float = 0.5

var craft: Craft
var airframe: Airframe
var _full: float = 0.0  # 0 = limp, 1 = round
var _age: float = 0.0
var _sway: float = 0.0
var _let_go: bool = false


func _init() -> void:
	add_to_group("replayed")


static func attach(to: Craft) -> void:
	var balloon := TowBalloon.new()
	balloon.craft = to
	balloon.pos = to.pos
	balloon.altitude = to.altitude
	Game.sky.add_child(balloon)


func _ready() -> void:
	process_priority = 10  # after the glider has moved, or the rope trails a frame behind
	flying.append(self)
	tree_exited.connect(func() -> void: flying.erase(self))
	airframe = Airframe.new()
	airframe.setup("tow_balloon", Color("d9573f"), Color("f3ead2"))
	add_child(airframe)
	for i in 7:
		var out: Vector2 = Vector2.from_angle(randf() * TAU) * randf_range(20.0, 45.0)
		Puff.spawn(craft.pos - Vector2.from_angle(craft.flight.heading) * 14.0, craft.altitude + 6.0, 0.8, 4.0, 15.0, Color(1, 1, 1, 0.7), Color(1, 1, 1, 0.0), craft.velocity * 0.7 + out, 25.0)


func _process(delta: float) -> void:
	_age += delta
	if not _let_go and (not is_instance_valid(craft) or craft.burst_time <= 0.0 or craft.carried):
		_let_go = true
		velocity = craft.velocity * 0.3 if is_instance_valid(craft) else Vector2.ZERO
	if _let_go:  # spent: drifts up and away, shrinking
		_full -= delta * 0.6
		pos += velocity * delta
		altitude += 70.0 * delta
		if _full <= 0.0:
			queue_free()
	else:
		_full = minf(_full + delta / inflate_seconds, 1.0)
		_sway = lerpf(_sway, craft.flight.bank * 14.0, 1.0 - exp(-2.0 * delta)) + sin(_age * 2.3) * 0.05
		var behind: Vector2 = Vector2(-rope_back_ft, _sway).rotated(craft.flight.heading)
		pos = craft.pos + behind * lerpf(0.5, 1.0, _full)
		altitude = craft.altitude + rope_up_ft * _full
	queue_redraw()


func is_hit(from: Vector2, to: Vector2, height: float) -> bool:
	return not _let_go and absf(height - altitude - 18.0) < 24.0 \
		and pos.distance_to(Geometry2D.get_closest_point_to_segment(pos, from, to)) < radius


func take_hit(amount: float) -> void:
	hit_points -= amount
	airframe.flash = 1.0
	if hit_points > 0.0:
		return
	craft.burst_time = 0.0
	Puff.explosion(pos, altitude + 15.0, 9.0)
	Sounds.play_at("explosion", pos, altitude)
	if craft == Game.player:
		Game.say("Your tow balloon is popped!", Game.BAD)
	queue_free()


func sync_view() -> void:
	super()
	# It bursts open: swells past full size, then settles.
	airframe.scale = Vector2.ONE * maxf(_full + 0.45 * sin(_full * PI) * _full, 0.05)
	airframe.view_tilt = (pos - View.cam_pos) * (View.scale_at(altitude) / View.camera_height)
	# It hangs over the glider, so let a little of what is beneath show through.
	airframe.modulate.a = 0.93


func _draw() -> void:
	if _let_go or not is_instance_valid(craft):
		return
	var tail: Vector2 = craft.pos - Vector2.from_angle(craft.flight.heading) * craft.stats.length_ft * 0.42 * cos(craft.flight.pitch)
	draw_line(to_local(View.project(tail, craft.altitude - sin(craft.flight.pitch) * craft.stats.length_ft * 0.42)), Vector2.ZERO, Color("3a2c22"), 1.1)
