extends Resource
class_name CraftStats

# All the tunable feel values that used to live directly on player.gd, now
# pulled from data/craft_stats.csv instead — one row per craft, one column
# per field below. The defaults here only matter if a CSV load fails.

@export var turn_rate_deg: float = 120.0
@export var throttle_speeds: Array[float] = [150.0, 300.0, 450.0]
@export var engine_accel: float = 600.0
@export var drag: float = 1.0
@export var turn_drag: float = 1.5
@export var starting_altitude: float = 5000.0
@export var climb_rate: float = 300.0
@export var dive_rate: float = 600.0
@export var climb_speed_cost: float = 900.0
@export var climb_min_speed_fraction: float = 0.75
@export var dive_speed_gain: float = 900.0
@export var dive_gain_growth_rate: float = 1.2649  # dive gain multiplies by this every second you hold the dive — the "exponential ramp" (√1.6, half the ramp speed of the original 1.6)
@export var dive_max_speed_multiplier: float = 2.0
@export var visual_scene_path: String = "res://scenes/craft_visuals/standard_visual.tscn"  # instanced as a child in _ready — swap this per-craft for a different silhouette or section count, no code changes needed
