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
@export var dive_rate: float = 60.0
@export var climb_angle_deg: float = 20.0  # the angle current forward speed gets redirected through while climbing — see player.gd _handle_altitude for the trig
@export var dive_speed_gain: float = 900.0
@export var dive_gain_growth_rate: float = 1.2649  # dive gain multiplies by this every second you hold the dive — the "exponential ramp" (√1.6, half the ramp speed of the original 1.6)
@export var dive_max_speed_multiplier: float = 2.0
@export var velocity_realign_rate: float = 180.0  # deg/sec — how fast momentum's direction chases the nose AT LOW SPEED. High = on-rails, no slip; low = lots of independent drift. Faster than turn_rate_deg so a sustained bank mostly keeps pace, with some lag/slip visible mid-turn
@export var agility_reference_speed: float = 450.0  # px/sec — the realign rate above is halved around this speed, and keeps dropping further above it, so fighting momentum gets harder the faster you're going
@export var visual_scene_path: String = "res://scenes/craft_visuals/standard_visual.tscn"  # instanced as a child in _ready — swap this per-craft for a different silhouette or section count, no code changes needed
@export var sprite_unscaled_width: float = 34.0  # nose-to-tail span of visual_scene_path's shape, in its own raw units — must match that scene's actual geometry, used to compute the on-screen scale factor
@export var sprite_screen_fraction: float = 0.05  # target width, as a fraction of reference_viewport_width — this is what "size" actually means per-craft (design doc §17)
@export var hitbox_radius: float = 20.0  # rough circle standing in for the craft's actual shape, before scaling — good enough until real per-section hitboxes exist
@export var hit_points: int = 3
@export var avoidance_radius: float = 100.0  # px — AI-only: how far out this craft starts steering away from islands/other craft. Ignored by the player
@export var avoidance_strength: float = 1.0  # AI-only: how strongly avoidance competes against pursuing its target
@export var steering_gain: float = 4.0  # AI-only: how sharply turn_input reacts to heading error — higher snaps to full turn sooner
