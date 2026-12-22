class_name Combat
extends RefCounted
# The question every gun, enemy pilot and on-screen marker asks: "can this
# shooter hit that target right now?" Kept in one place so what the marker
# promises is exactly what the bullets do.


# Where to point, how long the bullet takes, and whether the HEIGHTS work out.
# A fixed gun shoots along the nose, so its line of fire tips with your pitch:
# level guns reach your own level, and a dive reaches the levels below you.
static func solve(shooter: WorldEntity, pitch: float, target: WorldEntity, window: float) -> Dictionary:
	var distance: float = shooter.pos.distance_to(target.pos)
	var time: float = distance / Rules.bullet_speed
	for i in 2:  # refine once, because the target moves while the bullet flies
		time = shooter.pos.distance_to(target.pos + target.velocity * time) / Rules.bullet_speed
	var lead: Vector2 = target.pos + target.velocity * time
	var meet_altitude: float = target.altitude + target.vertical_speed * time
	var gun_line: float = shooter.altitude + tan(pitch) * shooter.pos.distance_to(lead)
	var reach: float = window
	if target is Craft:
		reach += target.half_height()
	return {"lead": lead, "time": time, "altitude": meet_altitude, "miss": meet_altitude - gun_line,
		"level": absf(meet_altitude - gun_line) <= reach, "in_range": distance <= Rules.gun_range}


# Of everything roughly in front of the gun, the one it would hit.
static func best_target(shooter: Craft, direction: Vector2, pitch: float, window: float, cone_deg: float) -> Dictionary:
	var best: Dictionary = {}
	var best_angle: float = deg_to_rad(cone_deg)
	for other in Game.crafts:
		if not shooter.is_hostile_to(other):
			continue
		var answer: Dictionary = solve(shooter, pitch, other, window)
		if not answer["level"] or not answer["in_range"]:
			continue
		var angle: float = absf(direction.angle_to(answer["lead"] - shooter.pos))
		# Something big and close fills more of the sights.
		angle -= atan2(other.radius, maxf(shooter.pos.distance_to(other.pos), 1.0)) * 0.6
		if angle < best_angle:
			best_angle = angle
			answer["target"] = other
			best = answer
	return best
