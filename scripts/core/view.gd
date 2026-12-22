extends Node
# Autoload "View": the imaginary camera, and the reason altitude LOOKS like
# altitude. The camera hangs camera_height feet above the player, looking
# straight down. Anything lower is further from it, so it is drawn BOTH smaller
# AND closer to the middle of the screen. That second part (parallax) is what
# the first prototype was missing: resizing alone reads as "bigger", while
# things sliding past each other at different rates reads as "deeper".
#
# Everything still lives on 2D nodes. This file just answers "where on screen,
# and how big?" for a position plus a plain altitude number.

signal camera_moved  # everything visible repositions itself when this fires

@export_group("Camera")
@export var view_width_ft: float = 1725.0  ## Feet of sky across the screen, at your own height. The mouse wheel changes this while flying.
@export var narrowest_view_ft: float = 700.0  ## How far the wheel can zoom in...
@export var widest_view_ft: float = 3000.0  ## ...and out.
@export var camera_height: float = 600.0  ## Lower = more dramatic depth, higher = flatter.
@export var altitude_lag: float = 0.6  ## Seconds the camera trails your climbs and dives. You visibly rise toward it and drop away from it.
@export var look_ahead_seconds: float = 0.45
@export var look_ahead_max: float = 190.0
@export var speed_zoom: float = 0.16  ## Extra view width at full dive speed.
@export var speed_for_full_zoom: float = 520.0

# A wide view shows enemies coming but makes your own plane tiny, so the middle
# is seen through a magnifying glass. See lens.gd for the drawing of it.
@export_group("Lens")
@export var lens_on: bool = true  ## L switches it while flying.
@export var lens_view_width_ft: float = 720.0  ## Inside the lens things are as big as if the screen were only this many feet wide. Lower = bigger plane.
@export_range(1.05, 6.0) var lens_margin: float = 1.4  ## Size of the circle compared with your craft. 1.4 = a little bigger than the craft, whichever craft it is.
@export var lens_pilot_ft: float = 13.0  ## The craft-sized allowance for a pilot in free fall.
@export_range(0.1, 0.9) var lens_flat_share: float = 0.8  ## The inner part with even magnification. Between it and the ring the picture squeezes down to the outside scale, so nothing is hidden behind the edge.

@export_group("Fading")
@export var fade_above_start: float = 70.0  ## Terrain higher above you than this turns see-through...
@export var fade_above_end: float = 430.0  ## ...and is gone by here.
@export var see_through: float = 0.2
@export var draw_depth: float = 4000.0  ## Nothing further below than this is drawn.

var cam_pos: Vector2 = Vector2.ZERO
var cam_alt: float = 5000.0  # the altitude the camera considers "level"; trails the player's
var subject: Node2D = null  # whoever the camera follows: a Craft, or a Faller after bailing out
var screen_size: Vector2 = Vector2(1280, 720)
var _width: float = 0.0  # view_width_ft, eased, so the wheel glides
var _lens_reach: float = 20.0  # feet from the middle of the craft to its furthest tip, eased
var _look: Vector2 = Vector2.ZERO
var _zoom: float = 1.0
var _shake: float = 0.0
var _shake_offset: Vector2 = Vector2.ZERO


func _ready() -> void:
	process_priority = 100  # after everything has moved this frame, before anything is drawn


func snap_to(new_subject: Node2D) -> void:
	subject = new_subject
	cam_pos = subject.pos
	cam_alt = subject.altitude
	_width = view_width_ft
	_lens_reach = _wanted_lens_reach()
	_look = Vector2.ZERO


# Put the camera somewhere by hand and redraw. Only the replay needs this.
func stage(pos: Vector2, altitude: float, width: float) -> void:
	cam_pos = pos
	cam_alt = altitude
	_width = width
	camera_moved.emit()


func add_shake(amount: float) -> void:
	_shake = minf(_shake + amount, 1.0)


func _process(delta: float) -> void:
	screen_size = get_viewport().get_visible_rect().size
	if is_instance_valid(subject):
		var speed: float = subject.velocity.length()
		var look_target: Vector2 = (subject.velocity * look_ahead_seconds).limit_length(look_ahead_max)
		_look = _look.lerp(look_target, 1.0 - exp(-2.2 * delta))
		cam_pos = subject.pos + _look
		_lens_reach = lerpf(_lens_reach, _wanted_lens_reach(), 1.0 - exp(-6.0 * delta))
		cam_alt = lerpf(cam_alt, subject.altitude, 1.0 - exp(-delta / maxf(altitude_lag, 0.01)))
		var zoom_target: float = 1.0 + speed_zoom * clampf(speed / speed_for_full_zoom, 0.0, 1.0)
		_zoom = lerpf(_zoom, zoom_target, 1.0 - exp(-1.5 * delta))
	_width = lerpf(_width, view_width_ft, 1.0 - exp(-9.0 * delta)) if _width > 0.0 else view_width_ft
	_shake = maxf(_shake - delta * 1.8, 0.0)
	_shake_offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake * _shake * 26.0
	camera_moved.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(Game.sky) or Game.sky.input_locked:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			view_width_ft = maxf(view_width_ft / 1.08, narrowest_view_ft)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			view_width_ft = minf(view_width_ft * 1.08, widest_view_ft)
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_L:
		lens_on = not lens_on


func pixels_per_foot() -> float:
	return screen_size.x / (maxf(_width, 1.0) * _zoom)


# --- The lens ----------------------------------------------------------------
# "Plain" means where project() puts something. "Seen" means where the lens then
# shows it. Directions from your plane are the same in both, so aiming is true.

func lens_power() -> float:
	return maxf(_width / lens_view_width_ft, 1.0)


func lens_active() -> bool:
	return lens_on and lens_power() > 1.05 and is_instance_valid(subject)


func lens_center() -> Vector2:
	return project(subject.pos, subject.altitude)


func lens_radius_px() -> float:
	return minf(_lens_reach * lens_margin * pixels_per_foot() * lens_power(), screen_size.y * 0.45)


# What the circle has to fit around: the craft, and its tow balloon if it has one up.
func _wanted_lens_reach() -> float:
	var craft := subject as Craft
	if craft == null:
		return lens_pilot_ft
	var reach: float = craft.reach_ft()
	for balloon in TowBalloon.flying:
		if balloon.craft == craft:
			reach = maxf(reach, balloon.pos.distance_to(craft.pos) + balloon.radius)
	return reach


# Distance from the lens centre: seen -> plain, as shares of the radius. The
# same sum is in lens.gdshader. Change both or markers will miss their targets.
func _seen_to_plain(seen: float) -> float:
	var power: float = lens_power()
	if seen <= lens_flat_share:
		return seen / power
	if seen >= 1.0:
		return seen
	var span: float = 1.0 - lens_flat_share
	var t: float = (seen - lens_flat_share) / span
	var start: float = lens_flat_share / power
	return start + span / power * t + (1.0 - start - span / power) * t * t


# Where the eye sees a plain screen point, for markers drawn on top of the lens.
func through_lens(plain: Vector2) -> Vector2:
	if not lens_active():
		return plain
	var away: Vector2 = plain - lens_center()
	var share: float = away.length() / lens_radius_px()
	if share >= 1.0 or share < 0.0001:
		return plain
	var low: float = share
	var high: float = 1.0
	for i in 14:  # halve the gap until it is far below a pixel
		var half: float = (low + high) * 0.5
		if _seen_to_plain(half) < share:
			low = half
		else:
			high = half
	return lens_center() + away * (low / share)


func from_lens(seen: Vector2) -> Vector2:
	if not lens_active():
		return seen
	var away: Vector2 = seen - lens_center()
	var share: float = away.length() / lens_radius_px()
	if share >= 1.0 or share < 0.0001:
		return seen
	return lens_center() + away * (_seen_to_plain(share) / share)


# How much bigger the lens makes something at this plain point.
func lens_zoom_at(plain: Vector2) -> float:
	if not lens_active():
		return 1.0
	var away: float = plain.distance_to(lens_center())
	if away < 1.0:
		return lens_power()
	return through_lens(plain).distance_to(lens_center()) / away


# project(), then through the lens: where the player sees it.
func seen(pos: Vector2, altitude: float) -> Vector2:
	return through_lens(project(pos, altitude))


# How large something at this altitude looks compared with something level.
func scale_at(altitude: float) -> float:
	return camera_height / maxf(camera_height - (altitude - cam_alt), 90.0)


func project(pos: Vector2, altitude: float) -> Vector2:
	return screen_size * 0.5 + _shake_offset + (pos - cam_pos) * scale_at(altitude) * pixels_per_foot()


# The reverse: which spot in the sky at this altitude is under this pixel.
func unproject(screen: Vector2, altitude: float) -> Vector2:
	return cam_pos + (screen - screen_size * 0.5) / (scale_at(altitude) * pixels_per_foot())


# Draw order is simply height. Godot limits z_index to +-4096.
func depth_index(altitude: float) -> int:
	return clampi(roundi(altitude - cam_alt), -4000, 900)


# 1 at or below your level, fading for terrain and cloud between you and the camera.
func overhead_alpha(altitude: float) -> float:
	var above: float = altitude - cam_alt
	if above <= fade_above_start:
		return 1.0
	if above >= fade_above_end:
		return 0.0
	var t: float = (above - fade_above_start) / (fade_above_end - fade_above_start)
	return lerpf(1.0, see_through, minf(t * 3.0, 1.0)) * (1.0 - smoothstep(0.55, 1.0, t))


func is_on_screen(screen: Vector2, margin: float) -> bool:
	return Rect2(Vector2.ZERO, screen_size).grow(margin).has_point(screen)


# Feet from the camera's centre to the furthest corner visible at this depth.
func visible_radius(altitude: float) -> float:
	return screen_size.length() * 0.5 / (scale_at(altitude) * pixels_per_foot())
