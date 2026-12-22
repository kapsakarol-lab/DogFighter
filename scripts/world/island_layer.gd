class_name IslandLayer
extends Node2D
# One flat slice of an island at one height: a cliff ledge, the grass, a hilltop,
# the roofs. Islands look tall because each slice is drawn at its own height and
# so slides at its own rate. Each is painted once and then only moved.

var altitude: float = 0.0
var offset: Vector2 = Vector2.ZERO  # from the middle of the island
var reach: float = 0.0  # how far the drawing extends, so it can be skipped off screen. 0 = never skip.
var spin: float = 0.0  # radians a second, for sails and beams
var paint: Callable  # func(layer) that does the drawing


func _draw() -> void:
	paint.call(self)
