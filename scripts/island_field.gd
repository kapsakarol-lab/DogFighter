extends Node2D

# Spawns a large scattered field of islands as actual navigable obstacles —
# for testing enemy AI avoidance against something real, rather than 10
# hand-placed landmarks. Arranged as a staggered (checkerboard-offset) grid
# across both space and altitude, generated at _ready() rather than hand-
# authored as 100 individual scene nodes.

@export var island_scene: PackedScene = preload("res://scenes/island.tscn")
@export var bands: Array[int] = [0, 10, 20, 30, 40, 50, 60, 70, 80, 90]
@export var columns: int = 10
@export var column_spacing: float = 400.0
@export var start_x: float = 800.0
@export var row_y_a: float = 100.0  # even rows
@export var row_y_b: float = 250.0  # odd rows — the small offset plus the column stagger below is what gives the checkerboard look


func _ready() -> void:
	for row in bands.size():
		var band: int = bands[row]
		var altitude: float = band * Bands.band_height
		var is_odd_row: bool = row % 2 == 1
		var stagger: float = column_spacing / 2.0 if is_odd_row else 0.0
		var y: float = row_y_b if is_odd_row else row_y_a
		for col in columns:
			# instantiate() returns generic Node — cast to Island explicitly so
			# .position (Node2D) and .altitude (Island-specific) are recognized.
			var island := island_scene.instantiate() as Island
			island.position = Vector2(start_x + col * column_spacing + stagger, y)
			island.altitude = altitude
			add_child(island)
