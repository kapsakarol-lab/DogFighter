@tool
class_name IslandShape
extends RefCounted
# Works out an island's outline and hills from its settings. Shared by the game
# and the map editor, so what you see on the map is what you fly over.


static func blob(dice: RandomNumberGenerator, size: float, center: Vector2, wobble: float, points: int) -> PackedVector2Array:
	var result := PackedVector2Array()
	var a: float = dice.randf() * TAU
	var b: float = dice.randf() * TAU
	for i in points:
		var angle: float = TAU * i / points
		var r: float = 1.0 + wobble * (0.5 * sin(angle * 2.0 + a) + 0.32 * sin(angle * 5.0 + b) + 0.2 * dice.randf_range(-1, 1))
		result.append(center + Vector2.from_angle(angle) * size * r)
	return result


# Small islands are simple blobs. Big ones get bays and headlands.
static func _coast(dice: RandomNumberGenerator, radius: float) -> PackedVector2Array:
	if radius <= 600.0:
		return blob(dice, radius, Vector2.ZERO, 0.13, 34)
	var noise := FastNoiseLite.new()
	noise.seed = dice.randi()
	noise.frequency = 1.0
	noise.fractal_octaves = 4
	var shape := PackedVector2Array()
	for i in 96:
		var out: Vector2 = Vector2.from_angle(TAU * i / 96.0)
		shape.append(out * radius * (0.94 + 0.3 * noise.get_noise_2d(out.x * 1.3, out.y * 1.3)))
	return shape


# A list of flat slices {shape, top, bottom}, lowest first. Heights are measured
# from the meadow. The first slice is the main body of rock.
static func build(shape_seed: int, radius: float, peak: float, is_waystation: bool, strip_heading: float, thickness: float, step_height: float) -> Array[Dictionary]:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(shape_seed)
	var slices: Array[Dictionary] = [{"shape": _coast(dice, radius), "top": 0.0, "bottom": -thickness}]
	if peak <= 0.0:
		return slices
	# On a waystation the hill keeps well clear of the runway.
	var side: Vector2 = Vector2.from_angle(strip_heading + PI * 0.5) if is_waystation else Vector2.from_angle(dice.randf() * TAU)
	var center: Vector2 = side * radius * (0.62 if is_waystation else 0.2)
	var base: float = radius * (0.27 if is_waystation else 0.62)
	var steps: int = mini(ceili(peak / step_height), 26)
	step_height = maxf(step_height, peak / steps)
	for i in steps:
		var t: float = (i + 1.0) / steps
		slices.append({"shape": blob(dice, base * lerpf(1.0, 0.16, pow(t, 0.8)), center, 0.2, 22), "top": peak * t, "bottom": peak * t - step_height - 1.0})
	return slices
