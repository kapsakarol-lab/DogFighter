class_name WorldEntity
extends Node2D
# Anything with a place in the sky: craft, bullets, clouds, wrecks.
# "pos" and "altitude" (both in feet) are the truth. The Node2D's own position,
# scale and z_index are only the picture of that truth, refreshed by View.

var pos: Vector2 = Vector2.ZERO
var altitude: float = 0.0
var velocity: Vector2 = Vector2.ZERO  # across the map, ft/s
var vertical_speed: float = 0.0  # ft/s, up is positive
var hidden_for_replay: bool = false  # its stand-in is on screen instead


func _enter_tree() -> void:
	View.camera_moved.connect(sync_view)


func _exit_tree() -> void:
	View.camera_moved.disconnect(sync_view)


func sync_view() -> void:
	position = View.project(pos, altitude)
	var size: float = View.scale_at(altitude) * View.pixels_per_foot()
	scale = Vector2(size, size)
	z_index = View.depth_index(altitude)
	visible = not hidden_for_replay and altitude > View.cam_alt - View.draw_depth and altitude < View.cam_alt + 480.0 \
		and View.is_on_screen(position, 400.0)


# Straight-line distance including height.
func distance_3d(other: WorldEntity) -> float:
	var flat: float = pos.distance_to(other.pos)
	return Vector2(flat, altitude - other.altitude).length()


func is_level_with(other_altitude: float, window: float = -1.0) -> bool:
	return absf(altitude - other_altitude) <= (window if window > 0.0 else Rules.level_window)
