class_name ZeppelinBoss
extends Node
# The lesson of this fight is GET ABOVE IT. The flanks and belly are plated and
# covered by guns; the top is bare cloth that no gun can see. It knows, so it
# keeps climbing and dropping to take the high ground away from you.

@export var gun_range: float = 820.0
@export var guns_see_above: float = 55.0  ## The guns cannot aim at anything higher than this over the spine.
@export var guns_see_below: float = 420.0
@export var gun_interval: float = 0.36
@export var gun_spread: float = 0.09
@export var circle_radius: float = 1300.0
@export var alert_range: float = 1500.0
@export var height_change_seconds: float = 13.0

var craft: Craft
var home: Vector2
var home_altitude: float
var _gun_clock: float = 0.0
var _mount: int = 0
var _phase: int = 0
var _height_clock: float = 0.0
var _wanted_altitude: float
var _announced: bool = false


static func spawn(sky: SkyWorld, at: Vector2, height: float) -> Craft:
	var ship: Craft = Craft.create("zeppelin", "bandit", at, height, 0.6)
	ship.notoriety = 5
	ship.airframe.setup("warship", Color("8d3a33"), Color("3a2a2c"))
	var boss := ZeppelinBoss.new()
	boss.name = "Boss"
	boss.craft = ship
	boss.home = at
	boss.home_altitude = height
	boss._wanted_altitude = height
	ship.add_child(boss)
	ship.lost.connect(boss._on_lost)
	sky.add_child(ship)
	return ship


func _ready() -> void:
	process_priority = -10


func _process(delta: float) -> void:
	var out: Vector2 = craft.pos - home
	var ahead: Vector2 = home + (out.normalized() if out.length() > 1.0 else Vector2.RIGHT).rotated(0.4) * circle_radius
	craft.turn_input = clampf(angle_difference(craft.flight.heading, (ahead - craft.pos).angle()) * 2.0, -1.0, 1.0)
	craft.climb_input = clampf((_wanted_altitude - craft.altitude) / 60.0, -1.0, 1.0)
	var player: Craft = Game.player
	if not is_instance_valid(player) or craft.distance_3d(player) > alert_range:
		return
	if not _announced:
		_announced = true
		Game.say("A war zeppelin. Its flanks are plated. Attack from above!", Game.BAD)
	_height_clock -= delta
	if _height_clock <= 0.0:
		_height_clock = height_change_seconds
		_wanted_altitude = clampf(player.altitude + randf_range(-60.0, 260.0), home_altitude - 700.0, home_altitude + 900.0)
	_shoot(player, delta)
	var left: float = craft.damage.total_left()
	if (_phase == 0 and left < 0.7) or (_phase == 1 and left < 0.4):
		_phase += 1
		Game.say("It launches fighters!", Game.BAD)
		for i in 2:
			Game.sky.director.spawn_one(Table.find("res://data/enemies.csv", "fighter"), craft.pos + Vector2(0, 60 * (i * 2 - 1)), craft.altitude - 80.0, craft.flight.heading)


func _shoot(player: Craft, delta: float) -> void:
	_gun_clock -= delta
	if _gun_clock > 0.0:
		return
	_gun_clock = gun_interval
	var above: float = player.altitude - (craft.altitude + craft.radius)
	if above > guns_see_above or above < -guns_see_below or craft.pos.distance_to(player.pos) > gun_range:
		return
	_mount = (_mount + 1) % 4
	var mount: Vector2 = [Vector2(90, -34), Vector2(90, 34), Vector2(-70, -34), Vector2(-70, 34)][_mount]
	var from: Vector2 = craft.pos + mount.rotated(craft.flight.heading)
	var time: float = from.distance_to(player.pos) / Rules.bullet_speed
	var lead: Vector2 = player.pos + player.velocity * time
	var bullet := Bullet.new()
	bullet.shooter = craft
	bullet.pos = from
	bullet.altitude = craft.altitude
	bullet.fired_from_altitude = craft.altitude
	bullet.velocity = (lead - from).normalized().rotated(randf_range(-gun_spread, gun_spread)) * Rules.bullet_speed
	bullet.vertical_speed = (player.altitude + player.vertical_speed * time - craft.altitude) / maxf(time, 0.05)
	bullet.life = gun_range / Rules.bullet_speed
	bullet.damage = craft.stats.gun_damage
	bullet.color = Color(1, 0.45, 0.35)
	Game.sky.add_child(bullet)
	Sounds.play_at("gun", from, craft.altitude)


func _on_lost(ship: Craft) -> void:
	var prize: int = Game.price(0.6)
	Game.kills += 1
	Game.earn(prize)
	Game.say("The zeppelin goes down!   +$%d" % prize, Game.GOOD)
	for i in 7:
		Puff.explosion(ship.pos + Vector2.from_angle(ship.flight.heading) * (i - 3) * 45.0, ship.altitude + 20.0, 40.0)
