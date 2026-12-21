class_name IslandLayer
extends Node2D
# One flat slice of an island at one height: a cliff ledge, the grass, a hilltop,
# the roofs. Islands look tall because each slice is drawn at its own height and
# so slides at its own rate. Each is painted once and then only moved.

var altitude: float = 0.0
var paint: Callable  # func(layer) that does the drawing


func _draw() -> void:
	paint.call(self)
