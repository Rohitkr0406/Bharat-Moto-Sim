class_name BikeAudioController
extends Node

## Drives layered single-cylinder RPM audio, electric starter cranking loop,
## kick-start crank/catch SFX, speed-crossfaded street/highway ambient wind,
## clutch biting-zone rumble + Android haptics, horn, blinker relay, and skids.

@export var bike_body: MotorcycleBody
@export var haptics_enabled: bool = true
@export var city_ambience_enabled: bool = true

var _p_idle: AudioStreamPlayer
var _p_mid: AudioStreamPlayer
var _p_high: AudioStreamPlayer
var _p_bite: AudioStreamPlayer
var _p_starter: AudioStreamPlayer
var _p_horn: AudioStreamPlayer
var _p_skid: AudioStreamPlayer
var _p_ambient_gali: AudioStreamPlayer
var _p_ambient_highway: AudioStreamPlayer
var _p_city_bed: AudioStreamPlayer
var _p_ganga_bed: AudioStreamPlayer
var _p_oneshot: AudioStreamPlayer
var _p_indicator: AudioStreamPlayer

var _streams: Dictionary = {}
var _was_skidding: bool = false
var _was_cranking: bool = false
var _starter_gain: float = 0.0
var _smooth_speed_kmh: float = 0.0

var current_ambient_zone: String = ""
var _zone_check_timer: float = 0.0
var _zone_gali_scale: float = 1.0
var _zone_hw_scale: float = 1.0
var _zone_hw_floor: float = 0.0
var _grind_cooldown: float = 0.0
var _prev_dt_last_event: String = ""


func _ready() -> void:
	_load_streams()
	_p_idle = _make_loop_player("idle", "engine_idle.wav", -6.0)
	_p_mid = _make_loop_player("mid", "engine_mid.wav", -40.0)
	_p_high = _make_loop_player("high", "engine_high.wav", -40.0)
	_p_bite = _make_loop_player("bite", "clutch_bite_rumble.wav", -40.0)
	_p_starter = _make_loop_player("starter", "starter_crank.wav", -40.0)
	_p_horn = _make_loop_player("horn", "bike_horn.wav", -4.0)
	_p_skid = _make_loop_player("skid", "tire_skid.wav", -40.0)
	_p_ambient_gali = _make_loop_player("ambient_gali", "ambient_gali.wav", -40.0)
	_p_ambient_highway = _make_loop_player("ambient_highway", "ambient_highway.wav", -40.0)
	_p_city_bed = _make_loop_player("city_ambience", "city_ambience.wav", -18.0 if city_ambience_enabled else -60.0)
	_p_ganga_bed = _make_loop_player("ganga_breeze", "ganga_breeze.wav", -60.0)

	_p_oneshot = AudioStreamPlayer.new()
	add_child(_p_oneshot)
	_p_indicator = AudioStreamPlayer.new()
	_p_indicator.volume_db = -8.0
	add_child(_p_indicator)

	if bike_body != null:
		bike_body.drivetrain_event.connect(_on_drivetrain_event)
		bike_body.riding_fault.connect(_on_riding_fault)


func _load_streams() -> void:
	var loop_names: Array[String] = [
		"engine_idle.wav", "engine_mid.wav", "engine_high.wav",
		"clutch_bite_rumble.wav", "bike_horn.wav", "tire_skid.wav",
		"starter_crank.wav", "ambient_gali.wav", "ambient_highway.wav",
		"city_ambience.wav", "ganga_breeze.wav"
	]
	var names: Array[String] = [
		"engine_idle.wav", "engine_mid.wav", "engine_high.wav",
		"clutch_bite_rumble.wav", "kick_crank_fail.wav", "kick_crank_start.wav",
		"starter_crank.wav", "engine_stall.wav", "gear_clunk.wav",
		"bike_horn.wav", "indicator_click.wav", "tire_skid.wav", "gravel_crunch.wav",
		"ambient_gali.wav", "ambient_highway.wav", "city_ambience.wav", "ganga_breeze.wav"
	]
	for n: String in names:
		var path: String = "res://assets/audio/" + n
		if ResourceLoader.exists(path):
			var stream: Resource = load(path)
			if stream is AudioStreamWAV and n in loop_names:
				var wav := stream as AudioStreamWAV
				wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
				if wav.loop_end <= 0 and wav.mix_rate > 0 and wav.get_length() > 0.0:
					wav.loop_begin = 0
					wav.loop_end = int(round(wav.get_length() * float(wav.mix_rate)))
			_streams[n] = stream


func _make_loop_player(node_name: String, file_name: String, vol_db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = node_name
	p.volume_db = vol_db
	if _streams.has(file_name):
		p.stream = _streams[file_name]
	add_child(p)
	return p


func reset_audio() -> void:
	for p in [_p_idle, _p_mid, _p_high, _p_bite, _p_starter, _p_horn, _p_skid, _p_oneshot, _p_indicator]:
		if p != null and p.playing:
			p.stop()
	_was_skidding = false
	_was_cranking = false
	_starter_gain = 0.0
	_smooth_speed_kmh = 0.0
	_grind_cooldown = 0.0
	_prev_dt_last_event = ""
	_zone_check_timer = 0.0


func _process(delta: float) -> void:
	if bike_body == null or bike_body.drivetrain == null:
		return
	var dt := bike_body.drivetrain
	var safe_delta := clampf(delta, 0.0, 0.1)
	_grind_cooldown = maxf(0.0, _grind_cooldown - safe_delta)
	_smooth_speed_kmh = lerpf(_smooth_speed_kmh, bike_body.speed_kmh, clampf(8.0 * safe_delta, 0.0, 1.0))

	if dt.last_event == "shift_grind_no_clutch" and _prev_dt_last_event != "shift_grind_no_clutch":
		_play_shift_grind()
	_prev_dt_last_event = dt.last_event

	_zone_check_timer -= safe_delta
	if _zone_check_timer <= 0.0:
		_zone_check_timer = 0.25
		current_ambient_zone = _detect_ambient_zone()
	_update_zone_ambient_weights(safe_delta)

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

	# Smooth electric starter cranking loop
	var cranking := dt.starter_cranking and not dt.engine_running
	if cranking:
		if _p_starter.stream != null and not _p_starter.playing:
			_p_starter.play()
		_starter_gain = move_toward(_starter_gain, 0.58, 16.0 * safe_delta)
		_p_starter.volume_db = linear_to_db(maxf(0.001, _starter_gain))
		_p_starter.pitch_scale = 0.92 if bike_body.throttle_input > 0.5 else 1.0
		if not _was_cranking:
			_vibrate(20)
	else:
		if _was_cranking and dt.engine_running:
			_vibrate(35)
		_starter_gain = move_toward(_starter_gain, 0.0, 14.0 * safe_delta)
		if _p_starter.playing:
			if _starter_gain <= 0.005:
				_p_starter.stop()
			else:
				_p_starter.volume_db = linear_to_db(_starter_gain)
	_was_cranking = cranking

	# Ambient street (low speed) & highway wind/tire (high speed) crossfade + FreeRoam zone weighting + speed-scaled pitch
	var hw_t := clampf((_smooth_speed_kmh - 15.0) / 55.0, 0.0, 1.0)
	var hw_blend := hw_t * hw_t * (3.0 - 2.0 * hw_t)
	var gali_gain := lerpf(0.14, 0.24, clampf(_smooth_speed_kmh / 20.0, 0.0, 1.0)) * (1.0 - hw_blend) * _zone_gali_scale
	var hw_speed_gain := hw_blend * lerpf(0.18, 0.62, clampf((_smooth_speed_kmh - 15.0) / 85.0, 0.0, 1.0))
	var hw_gain := maxf(_zone_hw_floor, hw_speed_gain * _zone_hw_scale)

	_update_ambient_player(_p_ambient_gali, gali_gain, clampf(0.92 + _smooth_speed_kmh / 120.0, 0.90, 1.25))
	_update_ambient_player(_p_ambient_highway, hw_gain, clampf(0.76 + _smooth_speed_kmh / 95.0, 0.76, 1.65))
	if city_ambience_enabled:
		var is_md_zone := (current_ambient_zone == "MarineDrive" or current_ambient_zone == "IndianHighway")
		var is_clean_zone := (current_ambient_zone == "TrainingYard" or current_ambient_zone == "RTO_TestTrack")
		_update_ambient_player(_p_city_bed, 0.0 if (is_md_zone or is_clean_zone) else 0.34, 1.0)
		_update_ambient_player(_p_ganga_bed, 0.38 if is_md_zone else 0.0, 1.0)
	else:
		_update_ambient_player(_p_city_bed, 0.0, 1.0)
		_update_ambient_player(_p_ganga_bed, 0.0, 1.0)

	# Horn
	if bike_body.horn_pressed:
		if _p_horn.stream != null and not _p_horn.playing:
			_p_horn.play()
	elif _p_horn.playing:
		_p_horn.stop()

	# Skids with speed-scaled tire pitch
	var skidding := (bike_body.front_skid or bike_body.rear_skid)
	if skidding:
		if _p_skid.stream != null and not _p_skid.playing:
			_p_skid.play()
		_p_skid.volume_db = lerpf(-13.0, -5.0, clampf(_smooth_speed_kmh / 60.0, 0.0, 1.0))
		_p_skid.pitch_scale = clampf(0.78 + _smooth_speed_kmh / 75.0, 0.78, 1.55)
		if not _was_skidding:
			_vibrate(55)
	elif _p_skid.playing:
		_p_skid.stop()
	_was_skidding = skidding


func _detect_ambient_zone() -> String:
	if bike_body == null:
		return "TrainingYard"
	var world_name: String = _find_active_world_name()
	if world_name == "FreeRoamWorld" or world_name.is_empty():
		return _query_world_zone(bike_body.global_position)
	return world_name


func _find_active_world_name() -> String:
	if not is_inside_tree():
		return ""
	var known_worlds: Array[String] = ["FreeRoamWorld", "DaldaliGali", "MarineDrive", "IndianHighway", "CityArterial", "RTO_TestTrack", "TrainingYard"]
	var tree: SceneTree = get_tree()
	var cur_scene: Node = tree.current_scene
	if cur_scene != null:
		var active_world: Node = cur_scene.get_node_or_null("ActiveWorld")
		if active_world != null:
			for ch: Node in active_world.get_children():
				if ch.name in known_worlds:
					return ch.name
	var tree_root: Node = tree.root
	if tree_root != null:
		for wname: String in known_worlds:
			if tree_root.get_node_or_null(wname) != null:
				return wname
	return ""


func _query_world_zone(pos: Vector3) -> String:
	var wb_script: Script = WorldBuilder
	if wb_script != null and wb_script.has_method("get_zone_for_position"):
		return str(wb_script.call("get_zone_for_position", pos))
	if pos.z <= -680.0:
		return "MarineDrive"
	if pos.x >= 10.0 and pos.z <= -215.0:
		return "DaldaliGali"
	if pos.z <= -95.0:
		return "CityArterial"
	if pos.x >= 45.0:
		return "RTO_TestTrack"
	return "TrainingYard"


func _update_zone_ambient_weights(delta: float) -> void:
	var target_gali: float = 0.90
	var target_hw: float = 0.95
	var target_hw_floor: float = 0.0
	match current_ambient_zone:
		"DaldaliGali":
			target_gali = 1.30
			target_hw = 0.45
			target_hw_floor = 0.0
		"CityArterial":
			target_gali = 0.95
			target_hw = 0.85
			target_hw_floor = 0.0
		"MarineDrive", "IndianHighway":
			target_gali = 0.35
			target_hw = 1.22
			target_hw_floor = 0.08
		_:
			target_gali = 0.90
			target_hw = 0.95
			target_hw_floor = 0.0
	var rate: float = clampf(3.0 * delta, 0.0, 1.0)
	_zone_gali_scale = lerpf(_zone_gali_scale, target_gali, rate)
	_zone_hw_scale = lerpf(_zone_hw_scale, target_hw, rate)
	_zone_hw_floor = lerpf(_zone_hw_floor, target_hw_floor, rate)


func _update_ambient_player(player: AudioStreamPlayer, gain: float, pitch: float) -> void:
	if player == null or player.stream == null:
		return
	if gain > 0.002:
		if not player.playing:
			player.play()
		player.volume_db = linear_to_db(gain)
		player.pitch_scale = pitch
	elif player.playing:
		player.stop()


func play_gear_clunk() -> void:
	_play_oneshot("gear_clunk.wav", -4.0)
	_vibrate(18)


func _play_shift_grind() -> void:
	if _grind_cooldown > 0.0:
		return
	_grind_cooldown = 0.14
	_play_oneshot("gear_clunk.wav", -4.5, 1.35)
	_vibrate(28)


func _play_oneshot(name: String, vol_db: float = -3.0, pitch_scale: float = 1.0) -> void:
	if _streams.has(name):
		_p_oneshot.stream = _streams[name]
		_p_oneshot.volume_db = vol_db
		_p_oneshot.pitch_scale = pitch_scale
		_p_oneshot.play()


func _on_riding_fault(fault_code: String, _details: Dictionary) -> void:
	if fault_code == "shift_grind_no_clutch":
		_play_shift_grind()


func _on_drivetrain_event(event_name: String, payload: Dictionary) -> void:
	match event_name:
		"entered_biting_zone":
			if bike_body.drivetrain.current_gear != 0:
				_vibrate(25)
		"shift_grind_no_clutch":
			_play_shift_grind()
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
