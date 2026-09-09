extends Node2D
class_name DepthRing

# Purely cosmetic depth cue — reads the parent craft's altitude/band and
# draws a ring of streaks around it. Climbing: the ring starts wide and
# closes in, reaching the ship exactly as the band threshold is crossed.
# Diving: the ring starts tight against the ship and pushes outward, same
# idea in reverse. Deliberately decoupled from the band-delta sprite-scaling
# system planned in the design doc (§17) — this never touches scale, only
# draws lines, so it can't interfere with that later.
#
# Also draws the current band as a plain number — bundled in here rather
# than a separate node because this is already the exact plumbing that
# problem needs: position synced to the craft, rotation intentionally not.

@export var streak_count: int = 16
@export var max_radius: float = 90.0
@export var min_radius: float = 20.0  # keeps a visible gap from the ship's own sprite
@export var streak_length: float = 12.0
@export var climb_color: Color = Color(0.43, 0.66, 0.91, 0.9)
@export var dive_color: Color = Color(0.91, 0.54, 0.29, 0.9)
@export var flash_duration: float = 0.35
@export var band_font_size: int = 18
@export var band_text_color: Color = Color(1, 1, 1, 0.95)

var _owner_craft: Node2D
var _initialized: bool = false  # baseline is captured on the first _process, not _ready — see note below
var _last_altitude: float = 0.0
var _last_band: int = 0
var _is_climbing: bool = false
var _is_active: bool = false  # false while altitude is holding steady — hides the ring entirely
var _band_progress: float = 0.0  # 0..1, how far through the current band, toward whichever edge you're headed for
var _flash_time: float = 0.0  # >0 while the breach flash is playing
var _flash_was_climb: bool = false


func _ready() -> void:
	top_level = true  # follow the parent's position only — banking shouldn't spin the ring
	_owner_craft = get_parent() as Node2D
	# Godot calls a child's _ready() before its parent's, so player.gd hasn't
	# set the real starting altitude yet at this point — capturing a baseline
	# here would read the stale default (0.0) and fire a spurious breach flash
	# on the first frame. Deferred to the first _update_progress call instead.


func _process(delta: float) -> void:
	global_position = _owner_craft.global_position
	_update_progress(delta)
	queue_redraw()


func _update_progress(delta: float) -> void:
	var altitude: float = _owner_craft.get("altitude")
	var band_height: float = Bands.band_height
	var band: int = Bands.get_band(altitude)

	if not _initialized:
		_last_altitude = altitude
		_last_band = band
		_initialized = true

	var delta_altitude: float = altitude - _last_altitude
	_is_active = abs(delta_altitude) > 0.001
	if _is_active:
		_is_climbing = delta_altitude > 0.0
	_last_altitude = altitude

	if band != _last_band:
		_flash_time = flash_duration
		_flash_was_climb = _is_climbing
		_last_band = band

	var into_band: float = altitude - band * band_height  # 0..band_height, position within the current band
	var fraction: float = into_band / band_height
	_band_progress = fraction if _is_climbing else 1.0 - fraction

	if _flash_time > 0.0:
		_flash_time = max(_flash_time - delta, 0.0)


func _draw() -> void:
	if _is_active:
		var color: Color = climb_color if _is_climbing else dive_color
		var eased: float = 1.0 - _band_progress if _is_climbing else _band_progress
		var r: float = min_radius + (max_radius - min_radius) * eased
		for i in streak_count:
			var angle: float = TAU * i / streak_count
			var dir: Vector2 = Vector2.UP.rotated(angle)
			draw_line(dir * r, dir * (r + streak_length), color, 2.0)

	if _flash_time > 0.0:
		var t: float = 1.0 - _flash_time / flash_duration
		var burst_radius: float = 4.0 + t * 40.0
		var flash_color: Color = climb_color if _flash_was_climb else dive_color
		flash_color.a = (_flash_time / flash_duration) * 0.9
		draw_circle(Vector2.ZERO, burst_radius, flash_color)

	var band: int = Bands.get_band(_last_altitude)
	var font: Font = ThemeDB.fallback_font
	draw_string(font, Vector2(-20, 6), str(band), HORIZONTAL_ALIGNMENT_CENTER, 40, band_font_size, band_text_color)
