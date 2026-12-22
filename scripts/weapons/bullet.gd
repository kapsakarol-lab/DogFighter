class_name Bullet
extends WorldEntity

var shooter: Craft = null
var damage: float = 4.0
var life: float = 0.7
var color: Color = Color(1, 0.93, 0.6)
var fired_from_altitude: float = 0.0


func _ready() -> void:
	Game.sky.replay.note_spark(self)


func _process(delta: float) -> void:
	var before: Vector2 = pos
	pos += velocity * delta
	altitude += vertical_speed * delta
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	# Check the whole path covered this frame, so a fast bullet can never skip
	# through a target between two frames (the September bug).
	for craft in Game.crafts:
		if is_instance_valid(shooter) and not shooter.is_hostile_to(craft):
			continue
		if absf(altitude - craft.altitude) > craft.half_height() + 5.0:
			continue
		if craft.distance_to_path(before, pos) <= craft.radius:
			craft.take_hit(damage, Geometry2D.get_closest_point_to_segment(craft.pos, before, pos), fired_from_altitude, shooter)
			Puff.spark(craft.pos.lerp(pos, 0.5), altitude)
			queue_free()
			return
	for balloon in TowBalloon.flying:
		if is_instance_valid(shooter) and shooter.is_hostile_to(balloon.craft) and balloon.is_hit(before, pos, altitude):
			balloon.take_hit(damage)
			queue_free()
			return
	for island in Game.islands:
		if island.is_solid_at(pos, altitude):
			Puff.smoke(pos, altitude, 0.3, 3.0)
			queue_free()
			return


func _draw() -> void:
	var angle: float = velocity.angle()
	draw_set_transform(Vector2.ZERO, angle)
	draw_line(Vector2(-24, 0), Vector2(0, 0), Color(color, 0.35), 2.6)
	draw_line(Vector2(-13, 0), Vector2(3, 0), color, 1.3)
