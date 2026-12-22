@tool
class_name MapMarker
extends MapPiece
# Everything on the map that is not an island. Pick what it is with "kind".
#   player_start   where Free flight begins. Leave it out to start at the first waystation.
#   storm          bad weather that drifts from here
#   airship        a merchant airship circling here, between its low and high altitude
#   patrol         enemies waiting here until you come near
#   zeppelin       the War Zeppelin
#   dragon         the Dragon

@export_enum("player_start", "storm", "airship", "patrol", "zeppelin", "dragon") var kind: String = "patrol":
	set(value):
		kind = value
		refresh()

@export_group("Patrol")
@export_enum("scout", "fighter", "gunner", "ace", "gunship", "roc") var enemy: String = "fighter":
	set(value):
		enemy = value
		refresh()
@export_range(1, 8) var how_many: int = 2:
	set(value):
		how_many = value
		refresh()
@export_range(500.0, 6000.0, 100.0, "suffix:ft") var wakes_within: float = 2500.0:  ## They appear once you are this close.
	set(value):
		wakes_within = value
		refresh()

@export_group("Airship")
@export_range(0.0, 60000.0, 100.0, "suffix:ft") var high_altitude: float = 12000.0:  ## How high it carries you. "altitude" is its lowest point.
	set(value):
		high_altitude = value
		refresh()

@export_group("Storm")
@export_range(200.0, 3000.0, 50.0, "suffix:ft") var storm_size: float = 850.0:
	set(value):
		storm_size = value
		refresh()


func draw_plan() -> void:
	var tint: Color = height_tint(altitude)
	var words: String = kind.capitalize()
	var reach: float = 150.0
	match kind:
		"player_start":
			draw_colored_polygon(PackedVector2Array([Vector2(170, 0), Vector2(-110, -100), Vector2(-60, 0), Vector2(-110, 100)]), Color("ffd84a"))
		"storm":
			reach = storm_size
			draw_circle(Vector2.ZERO, storm_size, Color(0.25, 0.28, 0.4, 0.5))
		"airship":
			_oval(Vector2(150, 48), Color("d9d3c3"))
			draw_arc(Vector2.ZERO, 1500.0, 0, TAU, 72, Color(1, 1, 1, 0.25), 10.0)
			words = "Airship, up to %d ft" % high_altitude
		"zeppelin":
			_oval(Vector2(190, 60), Color("a8443a"))
			draw_arc(Vector2.ZERO, 1300.0, 0, TAU, 72, Color(1, 0.4, 0.3, 0.3), 10.0)
			words = "War Zeppelin"
		"dragon":
			draw_arc(Vector2.ZERO, 110.0, 0.3, 5.4, 40, Color("3f9a6a"), 34.0)
		"patrol":
			for i in how_many:
				var at := Vector2((i % 4) * 90 - 130, (i / 4) * 90)
				draw_colored_polygon(PackedVector2Array([at + Vector2(45, 0), at + Vector2(-30, -34), at + Vector2(-30, 34)]), Color("d8433a"))
			draw_arc(Vector2.ZERO, wakes_within, 0, TAU, 96, Color(1, 0.35, 0.3, 0.18), 10.0)
			words = "%d x %s" % [how_many, enemy]
	draw_circle(Vector2(0, -reach - 230.0), 26.0, tint)
	label(words, -reach - 110.0)
	label("%d ft" % altitude, -reach - 20.0)


func _oval(half: Vector2, tone: Color) -> void:
	var points := PackedVector2Array()
	for i in 24:
		points.append(Vector2.from_angle(TAU * i / 24.0) * half)
	draw_colored_polygon(points, tone)
