extends Node
# Autoload "Rules": the one place for every number that is about the WORLD
# rather than about one craft. Open scenes/autoload/rules.tscn, click the Rules
# node, and all of these appear as sliders in the Inspector.
# Numbers that differ between craft live in data/craft_stats.csv instead.
#
# Units everywhere: feet, feet per second, seconds. Pixels only exist in view.gd.

@export_group("Altitude")
@export var band_height: float = 100.0  ## Feet per altitude band. Used for read-outs and the enemy chevrons.
@export var level_window: float = 60.0  ## Two craft are "level" (can shoot flat, can ram) if their heights differ by less than this.
@export var armstrong_limit: float = 63000.0  ## Absolute roof of the world.

@export_group("Flight")
@export var gravity: float = 70.0  ## Real gravity is 32. Higher = climbing costs more speed and diving gives more. This is THE "weight" dial.
@export var engine_help_in_zoom: float = 0.08  ## Engine power left over while climbing steeper than the engine can really manage. Near 0 = a zoom climb is a one-off purchase. At 1 you could zoom for ever.
@export var pitch_response: float = 2.6  ## How quickly the nose rises and falls. Lower = heavier.
@export var overspeed_decay: float = 0.16  ## How fast speed gained in a dive leaks away once level. Lower = you keep it longer.
@export var dive_speed_limit: float = 1.75  ## Dive speed cap, as a multiple of the craft's top speed.
@export var thin_air_engine_loss: float = 0.3  ## Share of top speed lost by the time a craft reaches its ceiling.
@export var stall_recovery_pitch_deg: float = 32.0  ## How hard the nose drops in a stall.
@export var wind_effect_on_planes: float = 0.0  ## 0 = only balloons care about wind. Try 0.2 for drifting dogfights.

@export_group("Tow balloon")
@export var hoist_lift: float = 105.0  ## Feet per second straight up while the glider hangs from its balloon.
@export var hoist_drag: float = 0.1  ## How fast the drift dies away. 0 = keeps its momentum for ever.
@export var hoist_nose_down_deg: float = 62.0  ## How steeply it hangs.
@export var hoist_swing_deg: float = 70.0  ## Degrees per second A and D can swing the hanging nose.

@export_group("Guns")
@export var bullet_speed: float = 1150.0
@export var gun_range: float = 720.0
@export var aim_assist_cone_deg: float = 13.0  ## Inside this cone, bullets climb or sink to reach the target's height (never sideways).
@export var turret_vertical_window: float = 160.0  ## Swivel guns reach this far above and below.
@export var plunging_fire_height: float = 50.0  ## Shoot armoured airships from at least this far above to do full damage.
@export var armour_from_level: float = 0.2  ## Damage multiplier against airship armour when NOT above it.
@export var bomb_gravity: float = 95.0
@export var bomb_blast_radius: float = 95.0
@export var bomb_damage: float = 42.0
@export var tesla_radius: float = 170.0
@export var tesla_damage: float = 9.0

@export_group("Damage")
@export var island_crash_damage: float = 30.0  ## Hit points taken by the worst-hit section when you fly into rock at cruise speed.
@export var ram_damage: float = 13.0
@export var crash_grace_seconds: float = 1.6
@export var fire_damage_per_second: float = 1.3
@export var fire_spread_chance: float = 0.05  ## Per second.
@export var dive_extinguish_speed: float = 1.12  ## Dive faster than this multiple of top speed to blow a fire out.
@export var dive_extinguish_seconds: float = 1.6

@export_group("Fuel")
@export var fuel_climb_multiplier: float = 1.5
@export var fuel_dive_multiplier: float = 0.5

@export_group("Bailing out")
@export var terminal_velocity: float = 167.0  ## Design doc: 10,000 ft per minute.
@export var seconds_to_terminal: float = 12.0
@export var fatal_fall_distance: float = 6600.0
@export var glider_fall_factor: float = 0.333
@export var parachute_fall_factor: float = 0.2
@export var freefall_drift_speed: float = 95.0
@export var glider_drift_speed: float = 190.0
@export var parachute_drift_speed: float = 38.0
@export var unequipped_survivable_fall: float = 50.0
@export var grapple_range: float = 330.0
@export var grapple_vertical_range: float = 170.0
@export var magnet_range: float = 190.0
@export var magnet_vertical_range: float = 420.0
@export var hijack_odds_bare: float = 0.34
@export var hijack_odds_knife: float = 0.5
@export var hijack_odds_gun: float = 1.0

@export_group("Altitude hazards")
@export var cold_altitude: float = 10000.0
@export var oxygen_altitude: float = 15000.0
@export var pressure_altitude: float = 40000.0
@export var cold_seconds: float = 150.0  ## Seconds of exposure before full effect, well above the line. Longer near the line.
@export var oxygen_seconds: float = 70.0
@export var pressure_seconds: float = 25.0
@export var exposure_recovery_seconds: float = 14.0

@export_group("Economy")
@export var run_income: float = 1000.0  ## "R" in the design doc. Every price is a fraction of this.
@export var repair_price: float = 0.05  ## R, for one section from wrecked to mint.
@export var fuel_price: float = 0.05  ## R, for a full tank.

@export_group("Encounters")
@export var encounter_gap_min: float = 28.0
@export var encounter_gap_max: float = 55.0
@export var spawn_distance: float = 1500.0
@export var attackers_at_once: int = 2  ## Others hang back and reposition. Raise for chaos.
@export var give_up_distance: float = 5200.0


func band_of(altitude: float) -> int:
	return floori(altitude / band_height)


# Air gets thinner with height, so each craft's climb fades to nothing at its
# own ceiling. This is the design doc's R = R0 * (1 - altitude / ceiling).
func climb_left(altitude: float, ceiling: float) -> float:
	return clampf(1.0 - altitude / maxf(ceiling, 1.0), -0.25, 1.0)


# Wind turns with height. Planes ignore it, but a balloon steers by choosing
# WHICH height to float at, so its map is the altimeter.
func wind_at(altitude: float) -> Vector2:
	var direction: float = altitude / 1000.0 * 0.85 + sin(altitude / 2300.0) * 1.3
	var strength: float = 85.0 + 45.0 * sin(altitude / 1700.0) + minf(altitude / 400.0, 60.0)
	return Vector2.from_angle(direction) * strength
