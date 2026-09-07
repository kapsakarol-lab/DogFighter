extends Area2D
class_name Bullet

@export var speed: float = 0.0  # set by whoever fires it — see player.gd _fire_nose_gun
@export var lifetime: float = 3.0  # seconds before despawning, so missed shots don't pile up forever
@export var band: int = 0  # set by whoever fires it — the band it was released in

# Bullets keep whatever band they were released in for their whole flight —
# they don't track altitude and don't change band in the air. This is a
# deliberate stand-in until attitude-based aiming exists (design doc §4);
# a real implementation would extend the engagement band while diving.

var _age: float = 0.0


func _physics_process(delta: float) -> void:
	position += Vector2.RIGHT.rotated(rotation) * speed * delta
	_age += delta
	if _age >= lifetime:
		queue_free()
