extends Node
# Autoload "Sounds". Every file in assets/sounds is made by tools/make_sounds.py;
# drop in a better .wav with the same name and it is used instead.

@export var volume_db: float = -8.0
@export var hearing_range: float = 1500.0

var _sounds: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _next: int = 0
var _last_played: Dictionary = {}
var _engine: AudioStreamPlayer
var _wind: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for sound_name in ["gun", "hit", "explosion", "crash", "bomb", "zap", "thunder", "whoosh", "coin", "click", "chute", "engine", "wind"]:
		_sounds[sound_name] = load("res://assets/sounds/%s.wav" % sound_name)
	for i in 14:
		_voices.append(_voice())
	_engine = _loop("engine")
	_wind = _loop("wind")


func _voice() -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	add_child(player)
	return player


func _loop(sound_name: String) -> AudioStreamPlayer:
	var player: AudioStreamPlayer = _voice()
	var stream: AudioStreamWAV = _sounds[sound_name].duplicate()
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = stream.data.size() / 2
	player.stream = stream
	player.volume_db = -80.0
	return player


func play(sound_name: String, quieter_db: float = 0.0) -> void:
	var now: int = Time.get_ticks_msec()
	if now - _last_played.get(sound_name, -1000) < 45:
		return  # a dozen identical sounds at once is just noise
	_last_played[sound_name] = now
	var player: AudioStreamPlayer = _voices[_next]
	_next = (_next + 1) % _voices.size()
	player.stream = _sounds[sound_name]
	player.volume_db = volume_db - quieter_db
	player.pitch_scale = randf_range(0.93, 1.07)
	player.play()


func play_at(sound_name: String, pos: Vector2, altitude: float) -> void:
	var distance: float = Vector2(pos.distance_to(View.cam_pos), altitude - View.cam_alt).length()
	if distance < hearing_range:
		play(sound_name, 26.0 * distance / hearing_range)


# The engine labours in a climb and the wind screams in a dive.
func _process(_delta: float) -> void:
	var flying: bool = is_instance_valid(Game.player) and not get_tree().paused
	var falling: bool = is_instance_valid(Game.faller) and not get_tree().paused
	for player in [_engine, _wind]:
		if (flying or falling) and not player.playing:
			player.play()
		elif not (flying or falling) and player.playing:
			player.stop()
	if flying:
		var craft: Craft = Game.player
		var push: float = float(craft.flight.gear) / maxf(craft.stats.gears.size() - 1, 1)
		var quiet: bool = craft.stats.kind in ["balloon", "glider"] or craft.fuel <= 0.0
		_engine.volume_db = -80.0 if quiet else volume_db - 16.0 + 5.0 * push
		_engine.pitch_scale = clampf(0.7 + 0.35 * push - craft.flight.pitch * 0.45, 0.4, 1.8)
		var rush: float = clampf(craft.flight.speed / 600.0 + maxf(-craft.flight.pitch, 0.0) * 0.6, 0.05, 1.3)
		_wind.volume_db = volume_db - 26.0 + 22.0 * rush
		_wind.pitch_scale = 0.6 + 0.8 * rush
	elif falling:
		_engine.volume_db = -80.0
		_wind.volume_db = volume_db - 6.0
		_wind.pitch_scale = 0.8 + absf(Game.faller.vertical_speed) / 260.0
