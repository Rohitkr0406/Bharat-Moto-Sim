class_name BikeAudioController
extends Node

## Drives layered single-cylinder RPM audio, kick-start crank/catch SFX,
## clutch biting-zone rumble + Android haptics, horn, blinker relay, and skids.

@export var bike_body: MotorcycleBody
@export var haptics_enabled: bool = true

var _p_idle: AudioStreamPlayer
var _p_mid: AudioStreamPlayer
var _p_high: AudioStreamPlayer
var _p_bite: AudioStreamPlayer
var _p_horn: AudioStreamPlayer
var _p_skid: AudioStreamPlayer
var _p_oneshot: AudioStreamPlayer
var _p_indicator: AudioStreamPlayer

var _streams: Dictionary = {}
var _was_skidding: bool = false


func _ready() -> void:
	_load_streams()
	_p_idle = _make_loop_player("idle", "engine_idle.wav", -6.0)
	_p_mid = _make_loop_player("mid", "engine_mid.wav", -40.0)
	_p_high = _make_loop_player("high", "engine_high.wav", -40.0)
	_p_bite = _make_loop_player("bite", "clutch_bite_rumble.wav", -40.0)
	_p_horn = _make_loop_player("horn", "bike_horn.wav", -4.0)
	_p_skid = _make_loop_player("skid", "tire_skid.wav", -40.0)

	_p_oneshot = AudioStreamPlayer.new()
	add_child(_p_oneshot)
	_p_indicator = AudioStreamPlayer.new()
	_p_indicator.volume_db = -8.0
	add_child(_p_indicator)

	if bike_body != null:
		bike_body.drivetrain_event.connect(_on_drivetrain_event)


func _load_streams() -> void:
	var names := [
		"engine_idle.wav", "engine_mid.wav", "engine_high.wav",
		"clutch_bite_rumble.wav", "kick_crank_fail.wav", "kick_crank_start.wav",
		"starter_crank.wav", "engine_stall.wav", "gear_clunk.wav",
		"bike_horn.wav", "indicator_click.wav", "tire_skid.wav", "gravel_crunch.wav"
	]
	for n in names:
		var path := "res://assets/audio/" + n
		if ResourceLoader.exists(path):
			var stream := load(path)
			if stream is AudioStreamWAV:
				if n in ["engine_idle.wav", "engine_mid.wav", "engine_high.wav", "clutch_bite_rumble.wav", "bike_horn.wav", "tire_skid.wav", "starter_crank.wav"]:
					stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			_streams[n] = stream


func _make_loop_player(node_name: String, file_name: String, vol_db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = node_name
	p.volume_db = vol_db
	if _streams.has(file_name):
		p.stream = _streams[file_name]
	add_child(p)
	return p


func _process(_delta: float) -> void:
	if bike_body == null or bike_body.drivetrain == null:
		return
	var dt := bike_body.drivetrain

	if dt.engine_running:
		var rpm := dt.engine_rpm
		for p in [_p_idle, _p_mid, _p_high]:
			if p.stream != null and not p.playing:
				p.play()
		var w_idle := clampf(1.0 - (rpm - 1300.0) / 2600.0, 0.0, 1.0)
		var w_mid := clampf(1.0 - absf(rpm - 4000.0) / 2800.0, 0.0, 1.0)
		var w_high := clampf((rpm - 4500.0) / 3500.0, 0.0, 1.0)
		_p_idle.volume_db = linear_to_db(maxf(0.001, w_idle * 0.55))
		_p_mid.volume_db = linear_to_db(maxf(0.001, w_mid * 0.65))
		_p_high.volume_db = linear_to_db(maxf(0.001, w_high * 0.72))
		_p_idle.pitch_scale = clampf(rpm / 1300.0, 0.65, 2.2)
		_p_mid.pitch_scale = clampf(rpm / 3900.0, 0.55, 1.8)
		_p_high.pitch_scale = clampf(rpm / 7200.0, 0.60, 1.4)

		# Biting point vibration audio
		if dt.in_biting_zone and dt.current_gear != 0:
			if _p_bite.stream != null and not _p_bite.playing:
				_p_bite.play()
			_p_bite.volume_db = -10.0
		elif _p_bite.playing:
			_p_bite.stop()
	else:
		for p in [_p_idle, _p_mid, _p_high, _p_bite]:
			if p.playing:
				p.stop()

	# Horn
	if bike_body.horn_pressed:
		if _p_horn.stream != null and not _p_horn.playing:
			_p_horn.play()
	elif _p_horn.playing:
		_p_horn.stop()

	# Skids
	var skidding := (bike_body.front_skid or bike_body.rear_skid)
	if skidding:
		if _p_skid.stream != null and not _p_skid.playing:
			_p_skid.play()
		_p_skid.volume_db = -8.0
		if not _was_skidding:
			_vibrate(55)
	elif _p_skid.playing:
		_p_skid.stop()
	_was_skidding = skidding


func play_gear_clunk() -> void:
	_play_oneshot("gear_clunk.wav", -4.0)
	_vibrate(18)


func _play_oneshot(name: String, vol_db: float = -3.0) -> void:
	if _streams.has(name):
		_p_oneshot.stream = _streams[name]
		_p_oneshot.volume_db = vol_db
		_p_oneshot.play()


func _on_drivetrain_event(event_name: String, payload: Dictionary) -> void:
	match event_name:
		"entered_biting_zone":
			if bike_body.drivetrain.current_gear != 0:
				_vibrate(25)
		"stalled":
			_play_oneshot("engine_stall.wav", -2.0)
			_vibrate(95)
		"kick_attempt":
			if payload.get("started", false):
				_play_oneshot("kick_crank_start.wav", -2.0)
				_vibrate(45)
			else:
				_play_oneshot("kick_crank_fail.wav", -2.0)
				_vibrate(30)
		"indicator_tick":
			if _streams.has("indicator_click.wav"):
				_p_indicator.stream = _streams["indicator_click.wav"]
				_p_indicator.play()
		"speed_breaker_hit", "pothole_hit":
			_play_oneshot("gravel_crunch.wav", -6.0)
			_vibrate(40)
		"collision":
			_play_oneshot("gravel_crunch.wav", 0.0)
			_vibrate(140)


func _vibrate(ms: int) -> void:
	if haptics_enabled and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)
