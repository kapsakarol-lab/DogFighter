class_name Bomb
extends WorldEntity
# Falls with real acceleration, so it visibly shrinks away beneath you. Goes off
# when it reaches rock, or the height of any enemy it is close to.

var shooter: Craft = null
var _age: float = 0.0


func _init() -> void:
	add_to_group("replayed")


# Where a bomb released now would be once it had dropped this far.
static func landing_point(from: Craft, drop: float) -> Vector2:
	var time: float = sqrt(maxf(drop, 0.0) * 2.0 / Rules.bomb_gravity)
	return from.pos + from.velocity * time


func _process(delta: float) -> void:
	_age += delta
	pos += velocity * delta
	vertical_speed -= Rules.bomb_gravity * delta
	altitude += vertical_speed * delta
	if fmod(_age, 0.08) < delta:
		Puff.smoke(pos, altitude, 0.2, 2.0)
	for craft in Game.crafts:
		if craft == shooter or (is_instance_valid(shooter) and not shooter.is_hostile_to(craft)):
			continue
		if absf(altitude - craft.altitude) < craft.half_height() + 14.0 and craft.distance_to_path(pos, pos) < craft.radius + 22.0:
			explode()
			return
	for island in Game.islands:
		if island.is_solid_at(pos, altitude):
			explode()
			return
	if altitude < View.cam_alt - View.draw_depth or altitude < 0.0:
		queue_free()


func explode() -> void:
	Puff.explosion(pos, altitude, 34.0)
	Sounds.play_at("explosion", pos, altitude)
	for craft in Game.crafts.duplicate():
		if craft == shooter:
			continue
		var gap: float = maxf(craft.distance_to_path(pos, pos) - craft.radius, 0.0)
		if gap < Rules.bomb_blast_radius and absf(craft.altitude - altitude) < Rules.bomb_blast_radius + craft.half_height():
			var strength: float = 1.0 - 0.6 * gap / Rules.bomb_blast_radius
			craft.take_hit(Rules.bomb_damage * strength, pos, altitude + 500.0, shooter)
	queue_free()


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, velocity.angle())
	draw_circle(Vector2(2, 0), 3.0, Color("2b2b2f"))
	draw_colored_polygon(PackedVector2Array([Vector2(3, -3), Vector2(3, 3), Vector2(-6, 1.4), Vector2(-9, 3.4), Vector2(-9, -3.4), Vector2(-6, -1.4)]), Color("2b2b2f"))
