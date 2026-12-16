class_name LessonManager
extends Node

## Defines the 10-stage curriculum (including Official Indian RTO MCWG ADTT Test)
## plus Free Roam, evaluating live objective checkpoints and turn-indicator rules.

signal lesson_updated(title: String, objective: String)
signal lesson_completed(summary: Dictionary)

const LESSONS := [
	{
		"id": "L01_kick_bite",
		"title": "Lesson 1: Pre-Ride, Kick-Start & Biting Point",
		"world": "TrainingYard",
		"objective": "Stand UP -> Key ON -> Neutral -> Kick-Start -> Shift 1st -> Crawl 25m in Biting Zone.",
		"rto": false,
		"kick_only": true,
	},
	{
		"id": "L02_gears_crawl",
		"title": "Lesson 2: Half-Clutch Crawl & 1-5 Shifting",
		"world": "TrainingYard",
		"objective": "Reach 45 km/h smoothly shifting 1 -> 2 -> 3 -> 4 without clutch-dumping.",
		"rto": false,
		"kick_only": false,
	},
	{
		"id": "L03_brake_no_stall",
		"title": "Lesson 3: Stopping Without Stalling (Clutch + Downshift)",
		"world": "TrainingYard",
		"objective": "Accelerate to 35 km/h, pull Clutch, 70/30 Brake to 0 km/h, downshift to 1st & relaunch cleanly.",
		"rto": false,
		"kick_only": false,
	},
	{
		"id": "L04_cornering",
		"title": "Lesson 4: Cornering Mastery & Low-Speed U-Turn",
		"world": "TrainingYard",
		"objective": "Brake BEFORE the curve, hold steady throttle + rear-brake drag through the Figure-8 loop.",
		"rto": false,
		"kick_only": false,
	},
	{
		"id": "L05_hill_start",
		"title": "Lesson 5: Hill-Start Balance on 12° Slope",
		"world": "TrainingYard",
		"objective": "Stop mid-slope with Rear Brake, find Clutch Biting Point + throttle, release Rear Brake cleanly.",
		"rto": false,
		"kick_only": false,
	},
	{
		"id": "L06_rto_license",
		"title": "Lesson 6: Official Indian RTO Driving License Test",
		"world": "RTO_TestTrack",
		"objective": "Clear ADTT Figure-8, Balance Plank, Slope Hold, and T-Junction with 0 line touches, 0 foot-downs, 0 stalls.",
		"rto": true,
		"kick_only": false,
	},
	{
		"id": "L07_city_blindspot",
		"title": "Lesson 7: City Arterial & Blind-Spot Pop-Outs",
		"world": "CityArterial",
		"objective": "Use Left/Right Indicators before lane turns, Horn at blind buses/doors, reach finish.",
		"rto": false,
		"kick_only": false,
	},
	{
		"id": "L08_daldali_squeeze",
		"title": "Lesson 8: Daldali Road (Patna) Narrow Gali Crawl",
		"world": "DaldaliGali",
		"objective": "Navigate past parked scooters, thelas & e-rickshaws using half-clutch without colliding.",
		"rto": false,
		"kick_only": false,
	},
	{
		"id": "L09_daldali_horn",
		"title": "Lesson 9: Blind Gali Corners, Cows & Pedestrians",
		"world": "DaldaliGali",
		"objective": "Sound Horn 10-25m before blind alleys and modulate speed over speed-breakers.",
		"rto": false,
		"kick_only": false,
	},
	{
		"id": "L10_highway",
		"title": "Lesson 10: Indian National Highway Overtaking",
		"world": "IndianHighway",
		"objective": "Merge cleanly, overtake slow trucks using Right Indicator + Pass Beam + Mirror check.",
		"rto": false,
		"kick_only": false,
	},
	{
		"id": "FREE_ROAM",
		"title": "Free Roam: Connected Patna City -> Gali -> Highway",
		"world": "FreeRoamWorld",
		"objective": "Practice any skill freely across Training Yard, RTO Track, Daldali Gali & Highway.",
		"rto": false,
		"kick_only": false,
	},
]

var tracker: ViolationTracker = ViolationTracker.new()
var active_lesson: Dictionary = {}
var bike_ref: MotorcycleBody
var checkpoints: Array[Vector3] = []
var current_cp_idx: int = 0
var _turn_check_zones: Array[Dictionary] = [] # { "pos": Vector3, "dir": "left"|"right", "checked": bool }
var _is_finished: bool = false
var _peak_gear_reached: int = 0
var _peak_speed_reached: float = 0.0
var _relaunch_verified: bool = false


func start_lesson(lesson_idx: int, bike: MotorcycleBody, p_checkpoints: Array[Vector3], turn_zones: Array[Dictionary] = []) -> void:
	active_lesson = LESSONS[clampi(lesson_idx, 0, LESSONS.size() - 1)]
	bike_ref = bike
	checkpoints = p_checkpoints
	current_cp_idx = 0
	_turn_check_zones = turn_zones
	_is_finished = false
	_peak_gear_reached = 0
	_peak_speed_reached = 0.0
	_relaunch_verified = false

	tracker.reset(bool(active_lesson.get("rto", false)))
	if bike_ref != null:
		bike_ref.config.kick_only_mode = bool(active_lesson.get("kick_only", false))
		if not bike_ref.riding_fault.is_connected(_on_riding_fault):
			bike_ref.riding_fault.connect(_on_riding_fault)

	lesson_updated.emit(str(active_lesson["title"]), str(active_lesson["objective"]))


func notify_rto_line_touch() -> void:
	tracker.record_fault("rto_line_touch", {})
	if bike_ref != null:
		bike_ref.coach_feedback.emit("rto_line", "RTO ADTT Sensor Triggered: Tire touched boundary line!")
	if tracker.rto_failed and not _is_finished:
		_finish_lesson()


func notify_rto_slope_rollback() -> void:
	tracker.record_fault("rto_slope_rollback", {})
	if bike_ref != null:
		bike_ref.coach_feedback.emit("rto_rollback", "RTO Fail: Rolled back > 30cm on slope! Hold Rear Brake until clutch bites.")
	if tracker.rto_failed and not _is_finished:
		_finish_lesson()


func _on_riding_fault(code: String, details: Dictionary) -> void:
	if _is_finished:
		return
	if active_lesson.get("rto", false) and code == "stopped_with_bars_turned":
		tracker.record_fault("rto_foot_down", details)
	else:
		tracker.record_fault(code, details)
	if tracker.rto_failed and active_lesson.get("rto", false):
		_finish_lesson()


func _process(_delta: float) -> void:
	if _is_finished or bike_ref == null or active_lesson.is_empty():
		return

	_peak_gear_reached = maxi(_peak_gear_reached, bike_ref.drivetrain.current_gear)
	_peak_speed_reached = maxf(_peak_speed_reached, bike_ref.speed_kmh)

	if bike_ref.drivetrain.current_gear == 1 and bike_ref.speed_kmh > 8.0 and _peak_speed_reached > 30.0:
		_relaunch_verified = true

	# RTO foot-down check inside active test
	if active_lesson.get("rto", false) and bike_ref.foot_down_active and current_cp_idx > 0:
		tracker.record_fault("rto_foot_down", {"cp": current_cp_idx})
		if tracker.rto_failed:
			_finish_lesson()
			return

	# Indicator-before-turn verification
	for tz in _turn_check_zones:
		if bool(tz.get("checked", false)):
			continue
		var tz_pos: Vector3 = tz["pos"]
		if bike_ref.global_position.distance_to(tz_pos) < 6.0:
			tz["checked"] = true
			var need := str(tz["dir"])
			var ok := (need == "left" and bike_ref.left_indicator_on) or (need == "right" and bike_ref.right_indicator_on)
			if not ok:
				tracker.record_fault("missed_indicator", {"expected": need})
				bike_ref.coach_feedback.emit("missed_ind", "Missed %s indicator before turning!" % need.to_upper())

	# Checkpoint progression
	if current_cp_idx < checkpoints.size():
		var target := checkpoints[current_cp_idx]
		if bike_ref.global_position.distance_to(target) < 4.5:
			current_cp_idx += 1
			if current_cp_idx >= checkpoints.size():
				_finish_lesson()
			else:
				lesson_updated.emit(
					str(active_lesson["title"]),
					"Checkpoint %d/%d cleared — %s" % [current_cp_idx, checkpoints.size(), str(active_lesson["objective"])]
				)


func _finish_lesson() -> void:
	_is_finished = true
	var summary := tracker.build_summary()
	summary["lesson_id"] = active_lesson.get("id", "")
	summary["lesson_title"] = active_lesson.get("title", "")
	lesson_completed.emit(summary)
