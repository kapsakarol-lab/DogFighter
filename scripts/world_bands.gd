extends Node

# Autoload singleton (registered in project.godot [autoload] as a scene, not
# a bare script — that's what keeps band_height editable in the Inspector
# rather than only live-tunable during Play; see scenes/world_bands.tscn).
#
# Every craft, player or enemy, gets its band through get_band() here instead
# of computing it locally, so there's exactly one source of truth for "what
# band is this altitude in" — no risk of two craft disagreeing because one
# script has a stale band_height.

@export var band_height: float = 1000.0  # ft per band — 10x design doc §2's ~100ft, widened for gameplay feel


func get_band(altitude: float) -> int:
	return floori(altitude / band_height)
