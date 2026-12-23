class_name LessonManager
extends Node

## Defines the 10-stage curriculum (including Official Indian RTO MCWG ADTT Test)
## plus Free Roam, evaluating live objective checkpoints and turn-indicator rules.

signal lesson_updated(title: String, objective: String)
signal lesson_completed(summary: Dictionary)
signal milestone_achieved(code: String, label: String, details: Dictionary)
signal rto_section_changed(section_id: String, section_label: String)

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
		"title": "Lesson 10: Marine Drive (JP Ganga Path)",
		"world": "MarineDrive",
		"objective": "Cruise JP Ganga Path, overtake cleanly using Right Indicator + Pass Beam, clear PMCH U-turn.",
		"rto": false,
		"kick_only": false,
	},
	{
		"id": "FREE_ROAM",
		"title": "Free Roam: Patna Daldali -> City -> Marine Drive",
		"world": "FreeRoamWorld",
		"objective": "Ride freely across Patna Daldali Gali, City Arterial, Marine Drive (JP Ganga Path + Atal Path), Training Yard & RTO Track.",
		"rto": false,
		"free_roam": true,
		"kick_only": false,
	},
]

const FREE_ROAM_ZONES: Array[Dictionary] = [
	{
		"id": "DaldaliGali",
		"title": "Patna Daldali Gali",
		"subtitle": "Kadamkuan Interconnected Grid",
		"description": "Real-scale Patna road network: Daldali Rd, Park Rd, Janak Kishore, Chudi Gali, Thakurbari, Kadamkuan Chauraha & JP Golambar.",
	},
	{
		"id": "CityArterial",
		"title": "City Arterial",
		"subtitle": "Signalized Urban Road",
		"description": "Two-way city avenue with timed traffic signals, bus blind-spot pedestrians, car-door pop-outs, and cross traffic.",
	},
	{
		"id": "MarineDrive",
		"title": "Marine Drive",
		"subtitle": "JP Ganga Path • Digha • Atal Path",
		"description": "Real-scale Patna riverfront expressway with JP Setu truss bridge, 8-wedge Digha Rotary, PMCH viaduct U-turns & Atal Path flyover.",
	},
	{
		"id": "TrainingYard",
		"title": "Training Yard",
		"subtitle": "Open Practice Ground",
		"description": "Practice clutch biting point, 70/30 braking lanes, cornering apex cones, gravel strip, and 12-deg hill starts.",
	},
	{
		"id": "RTO_TestTrack",
		"title": "RTO Test Track",
		"subtitle": "Official ADTT Practice",
		"description": "Practice the 1.4m Figure-8 loop, 10m Balance Plank, Slope Stop & Go, and T-Junction freely with no exam fail.",
	},
]

var tracker: ViolationTracker = ViolationTracker.new()
var active_lesson: Dictionary = {}
var free_roam_mode: bool = false
var active_free_roam_zone: String = "CityArterial"
var bike_ref: MotorcycleBody
var checkpoints: Array[Vector3] = []
var current_cp_idx: int = 0
var _turn_check_zones: Array[Dictionary] = [] # { "pos": Vector3, "dir": "left"|"right", "checked": bool }
var _is_finished: bool = false
var _peak_gear_reached: int = 0
var _peak_speed_reached: float = 0.0
var _relaunch_verified: bool = false

# Beginner coaching milestone state
var _was_moving_in_gear: bool = false
var _clutch_pulled_before_stop: bool = false
var _awaiting_relaunch_after_stop: bool = false
var _stall_count_at_stop: int = 0
var _relaunch_entered_bite: bool = false
var _blind_spot_horn_hits: int = 0
var _blind_spot_horn_misses: int = 0

# RTO ADTT granular section state
var _on_balance_plank: bool = false
var _slope_hold_verified: bool = false
var _slope_stop_timer: float = 0.0


static func get_free_roam_lesson_index() -> int:
	for i in range(LESSONS.size()):
		if str(LESSONS[i].get("id", "")) == "FREE_ROAM":
			return i
	return LESSONS.size() - 1


static func get_free_roam_zone_info(zone_id: String) -> Dictionary:
	for z: Dictionary in FREE_ROAM_ZONES:
		if str(z.get("id", "")) == zone_id:
			return z
	return FREE_ROAM_ZONES[1] if FREE_ROAM_ZONES.size() > 1 else {}


func is_free_roam() -> bool:
	return free_roam_mode


func set_free_roam_zone(zone_id: String) -> void:
	active_free_roam_zone = zone_id
	if free_roam_mode and not active_lesson.is_empty():
		var zinfo := get_free_roam_zone_info(zone_id)
		var ztitle := str(zinfo.get("title", zone_id))
		lesson_updated.emit("Free Roam — %s" % ztitle, str(zinfo.get("description", active_lesson.get("objective", ""))))


func start_lesson(lesson_idx: int, bike: MotorcycleBody, p_checkpoints: Array[Vector3], turn_zones: Array[Dictionary] = [], p_free_roam_zone: String = "") -> void:
	active_lesson = LESSONS[clampi(lesson_idx, 0, LESSONS.size() - 1)]
	bike_ref = bike
	free_roam_mode = (str(active_lesson.get("id", "")) == "FREE_ROAM") or bool(active_lesson.get("free_roam", false))
	if free_roam_mode:
		checkpoints = []
		_turn_check_zones = []
		if not p_free_roam_zone.is_empty():
			active_free_roam_zone = p_free_roam_zone
	else:
		checkpoints = p_checkpoints
		_turn_check_zones = turn_zones
	current_cp_idx = 0
	_is_finished = false
	_peak_gear_reached = 0
	_peak_speed_reached = 0.0
	_relaunch_verified = false

	_was_moving_in_gear = false
	_clutch_pulled_before_stop = false
	_awaiting_relaunch_after_stop = false
	_stall_count_at_stop = 0
	_relaunch_entered_bite = false
	_blind_spot_horn_hits = 0
	_blind_spot_horn_misses = 0

	_on_balance_plank = false
	_slope_hold_verified = false
	_slope_stop_timer = 0.0

	var is_rto := bool(active_lesson.get("rto", false)) and (not free_roam_mode)
	tracker.reset(is_rto, free_roam_mode)
	if bike_ref != null:
		if bike_ref.config != null:
			bike_ref.config.kick_only_mode = bool(active_lesson.get("kick_only", false))
		if not bike_ref.riding_fault.is_connected(_on_riding_fault):
			bike_ref.riding_fault.connect(_on_riding_fault)
		if not bike_ref.coach_feedback.is_connected(_on_coach_feedback):
			bike_ref.coach_feedback.connect(_on_coach_feedback)

	if is_rto:
		tracker.set_rto_section("figure_8")
		rto_section_changed.emit("figure_8", str(ViolationTracker.RTO_SECTION_LABELS["figure_8"]))

	if free_roam_mode:
		var zinfo := get_free_roam_zone_info(active_free_roam_zone)
		var ztitle := str(zinfo.get("title", active_free_roam_zone))
		lesson_updated.emit("Free Roam — %s" % ztitle, str(zinfo.get("description", active_lesson.get("objective", ""))))
	else:
		lesson_updated.emit(str(active_lesson["title"]), str(active_lesson["objective"]))


func notify_rto_line_touch() -> void:
	if _is_finished:
		return
	tracker.record_fault("rto_line_touch", {"section": tracker.active_rto_section})
	if bike_ref != null:
		bike_ref.coach_feedback.emit("rto_line", "RTO ADTT Sensor Triggered: Tire touched boundary line!")
	if tracker.rto_failed and not _is_finished:
		_finish_lesson()


func notify_rto_slope_rollback() -> void:
	if _is_finished:
		return
	tracker.record_fault("rto_slope_rollback", {"section": "slope_hold"})
	if bike_ref != null:
		bike_ref.coach_feedback.emit("rto_rollback", "RTO Fail: Rolled back > 30cm on slope! Hold Rear Brake until clutch bites.")
	if tracker.rto_failed and not _is_finished:
		_finish_lesson()


func notify_rto_plank_off() -> void:
	if _is_finished:
		return
	tracker.record_fault("rto_plank_off", {"section": "balance_plank"})
	if bike_ref != null:
		bike_ref.coach_feedback.emit("rto_plank", "RTO Fail: Tire slipped off the 10m Balance Plank! Look ahead & feather rear brake.")
	if tracker.rto_failed and not _is_finished:
		_finish_lesson()


func notify_rto_section_entered(section_id: String) -> void:
	if _is_finished or not bool(active_lesson.get("rto", false)):
		return
	if tracker.rto_sections.has(section_id):
		tracker.set_rto_section(section_id)
		rto_section_changed.emit(section_id, str(ViolationTracker.RTO_SECTION_LABELS.get(section_id, section_id)))


func notify_blind_spot_horn_ok(details: Dictionary = {}) -> void:
	if _is_finished:
		return
	_record_blind_spot_horn_ok(details)


func notify_red_light_run(details: Dictionary = {}) -> void:
	if _is_finished:
		return
	var fault_details := details.duplicate()
	if active_lesson.get("rto", false) and not fault_details.has("section"):
		fault_details["section"] = "t_junction"
	tracker.record_fault("red_light_violation", fault_details)
	if bike_ref != null:
		bike_ref.coach_feedback.emit("red_light_violation", "Red Light Violation! Stop behind the line when the signal is RED.")
	if tracker.rto_failed and active_lesson.get("rto", false) and not _is_finished:
		_finish_lesson()


func notify_cone_hit(details: Dictionary = {}) -> void:
	if _is_finished:
		return
	tracker.record_fault("cone_hit", details)
	if bike_ref != null:
		bike_ref.coach_feedback.emit("cone_hit", "Cone knocked down! Maintain smooth line & half-clutch control.")
	if tracker.rto_failed and active_lesson.get("rto", false) and not _is_finished:
		_finish_lesson()


func notify_shift_without_clutch(details: Dictionary = {}) -> void:
	if _is_finished:
		return
	tracker.record_fault("shift_without_clutch", details)
	if bike_ref != null:
		bike_ref.coach_feedback.emit("shift_without_clutch", "Pull Clutch before shifting gears while the engine is running!")


func _is_cone_target(target_name: String) -> bool:
	var low := target_name.to_lower()
	return low.contains("cone") or low.contains("sensor_pole") or low.contains("sensorpole")


func _on_riding_fault(code: String, details: Dictionary) -> void:
	if _is_finished:
		return
	if active_lesson.get("rto", false) and code == "stopped_with_bars_turned":
		tracker.record_fault("rto_foot_down", details)
	elif code == "shift_grind_no_clutch" or code == "shift_without_clutch":
		tracker.record_fault("shift_without_clutch", details)
	elif code == "collision" and _is_cone_target(str(details.get("target", ""))):
		tracker.record_fault("cone_hit", details)
	else:
		tracker.record_fault(code, details)
	if code == "blind_spot_no_horn":
		_blind_spot_horn_misses += 1
	if tracker.rto_failed and active_lesson.get("rto", false):
		_finish_lesson()


func _on_coach_feedback(code: String, _message: String) -> void:
	if _is_finished:
		return
	if code == "blind_spot_horn_ok":
		_record_blind_spot_horn_ok({"source": "traffic_director"})


func _record_blind_spot_horn_ok(details: Dictionary) -> void:
	_blind_spot_horn_hits += 1
	var first := tracker.record_milestone("blind_spot_horn_etiquette", "Blind-Spot Horn Etiquette", details)
	milestone_achieved.emit("blind_spot_horn_etiquette", "Blind-Spot Horn Etiquette", {"first": first, "hits": _blind_spot_horn_hits})


func _process(delta: float) -> void:
	if _is_finished or bike_ref == null or active_lesson.is_empty():
		return
	if bike_ref.drivetrain == null:
		return

	_peak_gear_reached = maxi(_peak_gear_reached, bike_ref.drivetrain.current_gear)
	_peak_speed_reached = maxf(_peak_speed_reached, bike_ref.speed_kmh)

	_update_clutch_stop_and_relaunch_milestones()

	# RTO live monitoring (foot-downs, balance plank adherence, slope hold)
	if active_lesson.get("rto", false):
		if bike_ref.foot_down_active and current_cp_idx > 0:
			tracker.record_fault("rto_foot_down", {"cp": current_cp_idx, "section": tracker.active_rto_section})
			if tracker.rto_failed:
				_finish_lesson()
				return

		if tracker.active_rto_section == "balance_plank" and bike_ref.front_ray != null and bike_ref.rear_ray != null:
			var f_col: Object = bike_ref.front_ray.get_collider()
			var r_col: Object = bike_ref.rear_ray.get_collider()
			var f_name: String = str((f_col as Node).name) if f_col is Node else ""
			var r_name: String = str((r_col as Node).name) if r_col is Node else ""
			if f_name == "RTOBalancePlank" or r_name == "RTOBalancePlank":
				_on_balance_plank = true
			elif _on_balance_plank and bike_ref.front_grounded and bike_ref.rear_grounded:
				if f_name != "RTOBalancePlank" and r_name != "RTOBalancePlank":
					if current_cp_idx < checkpoints.size() and bike_ref.global_position.distance_to(checkpoints[current_cp_idx]) > 4.8:
						notify_rto_plank_off()
						return

		if tracker.active_rto_section == "slope_hold":
			if bike_ref.road_grade_rad > 0.08 and bike_ref.speed_kmh < 2.2 and (bike_ref.rear_brake_input > 0.15 or bike_ref.drivetrain.in_biting_zone):
				_slope_stop_timer += maxf(delta, 0.0)
				if _slope_stop_timer >= 0.4:
					_slope_hold_verified = true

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
				var fault_details := {"expected": need}
				if active_lesson.get("rto", false):
					fault_details["section"] = "t_junction"
				tracker.record_fault("missed_indicator", fault_details)
				bike_ref.coach_feedback.emit("missed_ind", "Missed %s indicator before turning!" % need.to_upper())
			else:
				bike_ref.coach_feedback.emit("clean_indicator", "Good %s indicator signal before turning!" % need.to_upper())

	# Checkpoint progression (disabled in mission-free Free Roam mode)
	if not free_roam_mode and current_cp_idx < checkpoints.size():
		var target := checkpoints[current_cp_idx]
		if bike_ref.global_position.distance_to(target) < 4.5:
			current_cp_idx += 1
			if active_lesson.get("rto", false):
				_advance_rto_section_on_checkpoint(current_cp_idx, checkpoints.size())
			if current_cp_idx >= checkpoints.size():
				_finish_lesson()
			else:
				lesson_updated.emit(
					str(active_lesson["title"]),
					"Checkpoint %d/%d cleared — %s" % [current_cp_idx, checkpoints.size(), str(active_lesson["objective"])]
				)


func _update_clutch_stop_and_relaunch_milestones() -> void:
	if bike_ref.drivetrain.engine_running and bike_ref.drivetrain.current_gear >= 1 and bike_ref.speed_kmh >= 12.0:
		_was_moving_in_gear = true
		if bike_ref.speed_kmh >= 18.0 and bike_ref.clutch_lever_input < 0.30:
			_clutch_pulled_before_stop = false

	if _was_moving_in_gear and bike_ref.speed_kmh > 2.0 and bike_ref.speed_kmh < 20.0:
		if bike_ref.clutch_lever_input >= 0.65:
			_clutch_pulled_before_stop = true

	if _was_moving_in_gear and bike_ref.speed_kmh <= 1.8:
		_was_moving_in_gear = false
		_awaiting_relaunch_after_stop = true
		_stall_count_at_stop = tracker.get_stall_count()
		_relaunch_entered_bite = false
		var clean_stop := (
			bike_ref.drivetrain.engine_running
			and (_clutch_pulled_before_stop or bike_ref.clutch_lever_input >= 0.65)
			and absf(bike_ref.steer_angle_deg) <= 12.0
		)
		if clean_stop:
			var first := tracker.record_milestone("clean_clutch_stop", "Clean Clutch-In Stop", {"peak_speed_kmh": _peak_speed_reached})
			milestone_achieved.emit("clean_clutch_stop", "Clean Clutch-In Stop", {"first": first})
			if first:
				bike_ref.coach_feedback.emit("milestone_clean_clutch_stop", "Great stop! Pulled clutch cleanly before halting without stalling.")
		_clutch_pulled_before_stop = false

	if _awaiting_relaunch_after_stop:
		if bike_ref.drivetrain.current_gear == 1 and bike_ref.drivetrain.in_biting_zone:
			_relaunch_entered_bite = true
		if bike_ref.drivetrain.engine_running and bike_ref.drivetrain.current_gear == 1 and bike_ref.speed_kmh >= 10.0:
			if tracker.get_stall_count() == _stall_count_at_stop:
				_relaunch_verified = true
				_awaiting_relaunch_after_stop = false
				var first_relaunch := tracker.record_milestone("clean_first_gear_relaunch", "Clean 1st-Gear Relaunch", {"biting_zone_used": _relaunch_entered_bite})
				milestone_achieved.emit("clean_first_gear_relaunch", "Clean 1st-Gear Relaunch", {"first": first_relaunch, "biting_zone_used": _relaunch_entered_bite})
				if first_relaunch:
					bike_ref.coach_feedback.emit("milestone_clean_relaunch", "Smooth 1st-gear relaunch! Clean biting-point modulation with zero stall.")
			else:
				_stall_count_at_stop = tracker.get_stall_count()
				_relaunch_entered_bite = false


func _advance_rto_section_on_checkpoint(cp_idx: int, total_cps: int) -> void:
	match cp_idx:
		2:
			tracker.complete_rto_section("figure_8", true)
			tracker.set_rto_section("balance_plank")
			rto_section_changed.emit("balance_plank", str(ViolationTracker.RTO_SECTION_LABELS["balance_plank"]))
		3:
			tracker.complete_rto_section("balance_plank", true)
			tracker.set_rto_section("slope_hold")
			rto_section_changed.emit("slope_hold", str(ViolationTracker.RTO_SECTION_LABELS["slope_hold"]))
		4:
			var note := "slope_stop_verified" if _slope_hold_verified else ""
			tracker.complete_rto_section("slope_hold", true, 0, note)
			if total_cps > 4:
				tracker.set_rto_section("t_junction")
				rto_section_changed.emit("t_junction", str(ViolationTracker.RTO_SECTION_LABELS["t_junction"]))
			else:
				tracker.complete_rto_section("t_junction", true)
		_:
			if cp_idx >= 5 and cp_idx >= total_cps:
				tracker.complete_rto_section("t_junction", true)


func _finish_lesson() -> void:
	if free_roam_mode:
		return
	_is_finished = true
	if active_lesson.get("rto", false):
		tracker.finalize_rto_sections()
	var summary := tracker.build_summary()
	summary["lesson_id"] = active_lesson.get("id", "")
	summary["lesson_title"] = active_lesson.get("title", "")
	summary["free_roam_mode"] = free_roam_mode
	summary["free_roam_zone"] = active_free_roam_zone
	summary["relaunch_verified"] = _relaunch_verified
	summary["slope_hold_verified"] = _slope_hold_verified
	summary["blind_spot_horn_hits"] = _blind_spot_horn_hits
	summary["blind_spot_horn_misses"] = _blind_spot_horn_misses
	lesson_completed.emit(summary)
