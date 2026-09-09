extends Node

# Autoload singleton (registered in project.godot [autoload] as a scene, not
# a bare script — that's what keeps band_height editable in the Inspector
# rather than only live-tunable during Play; see scenes/world_bands.tscn).
#
# Every craft, player or enemy, gets its band through get_band() here instead
# of computing it locally, so there's exactly one source of truth for "what
# band is this altitude in" — no risk of two craft disagreeing because one
# script has a stale band_height.

@export var band_height: float = 100.0  # ft per band — back to design doc §2's original spec, so §17's H=600 applies directly without rescaling
@export var pixels_per_foot: float = 1.92  # the one ratio the whole game should convert real-world feet through — derived once: reference_viewport_width(1152, player.gd) * sprite_screen_fraction(0.05) / standard craft length (30 ft, design doc §17)
@export var perspective_camera_height: float = 600.0  # ft — §17's H, the constant in the per-band apparent-size formula below
@export var cull_bands_above: int = 6  # a craft more than this many bands above is hidden — "above the camera," matching where the perspective formula itself breaks down
@export var cull_bands_below: int = 10  # a craft this many bands below (or more) is hidden — "out of sight" below


func get_band(altitude: float) -> int:
	return floori(altitude / band_height)


func feet_to_pixels(feet: float) -> float:
	return feet * pixels_per_foot


func pixels_to_feet(pixels: float) -> float:
	return pixels / pixels_per_foot


# §17's perspective formula: a craft band_delta bands above the viewer renders
# at H / (H - band_height * band_delta) times normal size. Verified against
# the doc's own table at H=600, band_height=100: +3 -> 2.00x, +2 -> 1.50x,
# +1 -> 1.20x, 0 -> 1.00x, -2 -> 0.75x, -5 -> 0.55x, -10 -> 0.38x — all match.
#
# band_delta is a float here, not the floored int from get_band() — callers
# should pass (my_altitude - viewer_altitude) / band_height directly, so the
# scale changes continuously with altitude instead of jumping only when the
# floored band number ticks over. Collision/hit logic must keep using the
# integer band (get_band) separately — this float version is for visuals only.
#
# The doc notes this breaks down at +6 bands (denominator hits zero) and
# expects craft that far above to be culled/faded rather than rendered at an
# absurd size — no culling exists yet, so this clamps the result instead of
# dividing by zero or going negative.
func get_apparent_scale(band_delta: float) -> float:
	var denominator: float = perspective_camera_height - band_height * band_delta
	if denominator <= 0.0:
		return 3.0
	return min(perspective_camera_height / denominator, 3.0)


# Purely visual — this doesn't remove or disable anything, just hides it, so
# a craft that pursues back into range reappears having kept moving the
# whole time. The illusion is "out of sight," not "gone." Takes the same
# continuous float band_delta as get_apparent_scale, for the same reason.
func is_culled(band_delta: float) -> bool:
	return band_delta > cull_bands_above or band_delta <= -cull_bands_below
