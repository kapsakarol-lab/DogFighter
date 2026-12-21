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
@export var view_width_ft: float = 720.0  ## Feet of sky across the screen, at your own height.
@export var camera_height: float = 600.0  ## Lower = more dramatic depth, higher = flatter.
@export var altitude_lag: float = 0.6  ## Seconds the camera trails your climbs and dives. You visibly rise toward it and drop away from it.
@export var look_ahead_seconds: float = 0.32
@export var look_ahead_max: float = 125.0
@export var speed_zoom: float = 0.16  ## Extra view width at full dive speed.
@export var speed_for_full_zoom: float = 520.0

@export_group("Fading")
@export var fade_above_start: float = 70.0  ## Terrain higher above you than this turns see-through...
@export var fade_above_end: float = 430.0  ## ...and is gone by here.
@export var see_through: float = 0.2
@export var draw_depth: float = 4000.0  ## Nothing further below than this is drawn.

var cam_pos: Vector2 = Vector2.ZERO
var cam_alt: float = 5000.0  # the altitude the camera considers "level"; trails the player's
var subject: Node2D = null  # whoever the camera follows: a Craft, or a Faller after bailing out
var screen_size: Vector2 = Vector2(1280, 720)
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
	_look = Vector2.ZERO


func add_shake(amount: float) -> void:
	_shake = minf(_shake + amount, 1.0)


func _process(delta: float) -> void:
	screen_size = get_viewport().get_visible_rect().size
	if is_instance_valid(subject):
		var speed: float = subject.velocity.length()
		var look_target: Vector2 = (subject.velocity * look_ahead_seconds).limit_length(look_ahead_max)
		_look = _look.lerp(look_target, 1.0 - exp(-2.2 * delta))
		cam_pos = subject.pos + _look
		cam_alt = lerpf(cam_alt, subject.altitude, 1.0 - exp(-delta / maxf(altitude_lag, 0.01)))
		var zoom_target: float = 1.0 + speed_zoom * clampf(speed / speed_for_full_zoom, 0.0, 1.0)
		_zoom = lerpf(_zoom, zoom_target, 1.0 - exp(-1.5 * delta))
	_shake = maxf(_shake - delta * 1.8, 0.0)
	_shake_offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake * _shake * 26.0
	camera_moved.emit()


func pixels_per_foot() -> float:
	return screen_size.x / (view_width_ft * _zoom)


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
