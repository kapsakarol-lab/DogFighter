extends Area2D
class_name Bullet

@export var speed: float = 0.0  # set by whoever fires it — see player.gd _fire_nose_gun
@export var lifetime: float = 3.0  # seconds before despawning, so missed shots don't pile up forever
@export var band: int = 0  # set by whoever fires it — the band it was released in
@export var faction: String = "player"  # "player" or "enemy" — set by whoever fires it, so hit-detection knows who's allowed to be hurt by this bullet
@export var collision_radius: float = 4.0  # approximate radius used by player.gd/enemy.gd's manual per-frame hit checks — the real shape is this 8x2 rectangle, but a circle approximation is enough for hit detection and, unlike relying on the area_entered signal, can't miss a fast thin bullet crossing a target within a single physics tick

# Bullets keep whatever band they were released in for their whole flight —
# they don't track altitude and don't change band in the air. This is a
# deliberate stand-in until attitude-based aiming exists (design doc §4);
# a real implementation would extend the engagement band while diving.

var _age: float = 0.0


func _ready() -> void:
	add_to_group("bullets")  # lets enemy.gd's self-preservation check scan for incoming threats without a hand-wired reference


func _physics_process(delta: float) -> void:
	position += Vector2.RIGHT.rotated(rotation) * speed * delta
	_age += delta
	if _age >= lifetime:
		queue_free()
