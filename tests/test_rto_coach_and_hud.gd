extends RefCounted

static var _failures: int = 0


static func assert_true(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		push_error("ASSERT FAILED: " + msg)
		assert(false, msg)


static func run(tree: SceneTree) -> void:
	_failures = 0
	print("[TEST] Running test_rto_coach_and_hud...")

	# 1. RTO ViolationTracker pass/fail rules & granular ADTT sub-scores
	var vt := ViolationTracker.new()
	vt.reset(true)
	assert_true(vt.compute_stars() == 3 and not vt.rto_failed and vt.compute_rto_score() == 100,
		"Clean RTO run starts at 3 stars and 100 score")
	vt.record_fault("rto_line_touch")
	var sub_line: Dictionary = vt.get_rto_subscores()
	assert_true(vt.rto_failed and vt.compute_stars() == 0 and int(sub_line["line_touches"]) == 1 and int(sub_line["figure_8"]) == 0,
		"RTO line touch must fail RTO test and zero figure_8 subscore")

	vt.reset(true)
	vt.record_fault("rto_foot_down")
	assert_true(vt.rto_failed and int(vt.get_rto_subscores()["foot_downs"]) == 1, "RTO foot-down must fail RTO test")

	vt.reset(true)
	vt.record_fault("rto_slope_rollback")
	var sub_slope: Dictionary = vt.get_rto_subscores()
	assert_true(vt.rto_failed and int(sub_slope["slope_rollbacks"]) == 1 and int(sub_slope["slope_hold"]) == 0,
		"RTO slope rollback must fail RTO test and zero slope_hold subscore")

	vt.reset(true)
	vt.record_fault("rto_plank_off")
	var sub_plank: Dictionary = vt.get_rto_subscores()
	assert_true(vt.rto_failed and int(sub_plank["balance_plank"]) == 0,
		"RTO balance plank slip-off must fail RTO test and zero balance_plank subscore")

	for stall_code: String in ["stall_braked_without_clutch", "stall_high_gear_launch", "stall_clutch_dump", "stall_side_stand_in_gear"]:
		vt.reset(true)
		vt.record_fault(stall_code)
		assert_true(vt.rto_failed and int(vt.get_rto_subscores()["stalls"]) == 1,
			"RTO stall (%s) must fail RTO test" % stall_code)

	# E3 cone_hit & E4 red_light_violation in RTO vs non-RTO mode
	vt.reset(true)
	vt.record_fault("cone_hit")
	assert_true(vt.rto_failed and int(vt.get_rto_subscores()["cone_hits"]) == 1,
		"RTO cone_hit must fail RTO test and increment cone_hits subscore")

	vt.reset(true)
	vt.record_fault("red_light_violation")
	var sub_red: Dictionary = vt.get_rto_subscores()
	assert_true(vt.rto_failed and int(sub_red["red_light_violations"]) == 1 and int(sub_red["t_junction"]) == 0,
		"RTO red_light_violation must fail RTO test and zero t_junction subscore")

	# Non-RTO red_light_violation & shift_without_clutch tracking
	vt.reset(false)
	vt.record_fault("red_light_violation")
	vt.record_fault("shift_without_clutch")
	assert_true(not vt.rto_failed and vt.get_fault_count("red_light_violation") == 1 and vt.get_fault_count("shift_without_clutch") == 1,
		"Non-RTO mode must track red_light_violation and shift_without_clutch without rto_failed")

	# Non-RTO star tiers
	vt.reset(false)
	vt.record_fault("missed_indicator")
	assert_true(vt.compute_stars() == 2, "1 non-RTO fault gives 2 stars")
	vt.record_fault("excess_speed")
	vt.record_fault("front_wheel_washout")
	assert_true(vt.compute_stars() == 1, "3 non-RTO faults give 1 star")
	vt.record_fault("collision")
	vt.record_fault("collision")
	vt.record_fault("collision")
	assert_true(vt.compute_stars() == 0, "6 non-RTO faults give 0 stars")

	# 2. LessonManager RTO section progression, milestones & summary flags
	var lm_holder := Node3D.new()
	tree.root.add_child(lm_holder)
	var lm_bike := MotorcycleBody.new()
	lm_bike.config = BikeConfig.new()
	lm_holder.add_child(lm_bike)
	var lm := LessonManager.new()
	lm_holder.add_child(lm)

	var last_summary: Array[Dictionary] = []
	var milestones_seen: Array[String] = []
	var sections_seen: Array[String] = []
	lm.lesson_completed.connect(func(s: Dictionary) -> void: last_summary.append(s))
	lm.milestone_achieved.connect(func(code: String, _lbl: String, _det: Dictionary) -> void: milestones_seen.append(code))
	lm.rto_section_changed.connect(func(sec_id: String, _lbl: String) -> void: sections_seen.append(sec_id))

	# Test Lesson 3 milestones: clean_clutch_stop, clean_first_gear_relaunch, blind_spot_horn_etiquette
	var cps: Array[Vector3] = [Vector3(0, 0, -50)]
	lm.start_lesson(2, lm_bike, cps)
	lm_bike.drivetrain.set_ignition(true)
	lm_bike.drivetrain.set_kill_switch(true)
	lm_bike.drivetrain.set_side_stand(false)
	lm_bike.drivetrain.attempt_kick_start(0.90, 0.10)
	lm_bike.clutch_lever_input = 1.0
	lm_bike.drivetrain.set_clutch_lever(1.0)
	lm_bike.drivetrain.shift_down() # 1st gear
	lm_bike.clutch_lever_input = 0.0
	lm_bike.drivetrain.set_clutch_lever(0.0)
	lm_bike.speed_kmh = 22.0
	lm._process(1.0 / 60.0)
	lm_bike.clutch_lever_input = 0.90
	lm_bike.speed_kmh = 10.0
	lm._process(1.0 / 60.0)
	lm_bike.speed_kmh = 0.8
	lm_bike.steer_angle_deg = 2.0
	lm._process(1.0 / 60.0)
	assert_true("clean_clutch_stop" in milestones_seen, "Pulling clutch cleanly before stop must award clean_clutch_stop")

	# Relaunch in 1st via biting point to >= 10 km/h
	lm_bike.drivetrain.set_clutch_lever(0.50)
	lm_bike.speed_kmh = 4.0
	lm._process(1.0 / 60.0)
	lm_bike.speed_kmh = 11.5
	lm._process(1.0 / 60.0)
	assert_true("clean_first_gear_relaunch" in milestones_seen, "1st-gear relaunch via biting zone must award clean_first_gear_relaunch")

	lm.notify_blind_spot_horn_ok({"hazard": "pedestrian"})
	assert_true("blind_spot_horn_etiquette" in milestones_seen, "Blind-spot horn etiquette milestone must be recorded")

	# E4 red_light_run, E3 cone collision classification, and P4 shift_grind_no_clutch normalization
	lm.notify_red_light_run({"signal": "Z-90"})
	assert_true(lm.tracker.get_fault_count("red_light_violation") == 1, "notify_red_light_run must record red_light_violation")
	lm_bike.riding_fault.emit("collision", {"target": "RTOConeObstacle"})
	assert_true(lm.tracker.get_fault_count("cone_hit") == 1, "Collision with RTOConeObstacle must classify as cone_hit")
	lm_bike.riding_fault.emit("shift_grind_no_clutch", {})
	assert_true(lm.tracker.get_fault_count("shift_without_clutch") == 1, "shift_grind_no_clutch must normalize to shift_without_clutch")

	# Test Free Roam zero-mission mode
	var rto_cps: Array[Vector3] = [
		Vector3(0, 0, -10),
		Vector3(0, 0, -20),
		Vector3(0, 0, -30),
		Vector3(0, 0, -40),
		Vector3(0, 0, -50),
	]
	assert_true(LessonManager.FREE_ROAM_ZONES.size() == 5, "FREE_ROAM_ZONES must define all 5 districts")
	var fr_idx := LessonManager.get_free_roam_lesson_index()
	last_summary.clear()
	lm.start_lesson(fr_idx, lm_bike, rto_cps, [{"pos": Vector3.ZERO, "dir": "left", "checked": false}], "DaldaliGali")
	assert_true(lm.is_free_roam() and lm.checkpoints.is_empty() and not lm.tracker.rto_mode and lm.tracker.free_roam_mode,
		"FREE_ROAM must clear checkpoints and disable RTO fail mode")
	assert_true(lm.active_free_roam_zone == "DaldaliGali", "FREE_ROAM must record selected spawn zone")
	lm_bike.global_position = Vector3(0, 0, -10)
	lm._process(1.0 / 60.0)
	lm.notify_rto_line_touch()
	lm.notify_red_light_run()
	assert_true(last_summary.is_empty() and not lm.tracker.rto_failed,
		"FREE_ROAM must never auto-complete or fail RTO on faults")

	# Test RTO lesson section transition & plank fail
	lm.start_lesson(5, lm_bike, rto_cps) # L06_rto_license
	assert_true("figure_8" in sections_seen, "RTO starts in figure_8 section")
	lm.notify_rto_section_entered("balance_plank")
	assert_true("balance_plank" in sections_seen, "Entering balance_plank must emit rto_section_changed")
	lm.notify_rto_plank_off()
	assert_true(last_summary.size() == 1 and not bool(last_summary[0]["rto_passed"]) and str(last_summary[0]["rto_fail_reason"]) == "rto_plank_off",
		"Plank slip-off must fail RTO lesson and emit summary")
	lm_holder.queue_free()

	# 3. GaliHazardAI preventive horn, peek-then-dart, stubborn cow & coach ring
	var holder := Node3D.new()
	tree.root.add_child(holder)
	var bike := MotorcycleBody.new()
	bike.config = BikeConfig.new()
	holder.add_child(bike)
	bike.global_position = Vector3(0, 0, 0)

	# 3a. Preventive horn on peeking pedestrian
	var hz := GaliHazardAI.new()
	holder.add_child(hz)
	hz.global_position = Vector3(0, 0, -16.0)
	hz.setup_hazard(null, GaliHazardAI.HazardKind.PEDESTRIAN, Vector3.RIGHT, bike)
	var evaded := [false]
	hz.hazard_evaded_safely.connect(func(_n: String) -> void: evaded[0] = true)

	hz._physics_process(0.1) # <= 22m -> PEEKING
	assert_true(hz.phase == GaliHazardAI.HazardPhase.PEEKING, "Pedestrian at 16m must enter PEEKING phase")
	var alerted := hz.notify_horn(bike.global_position)
	assert_true(alerted and hz.alerted_by_horn and hz.phase == GaliHazardAI.HazardPhase.HOLDING,
		"Horn 16m away must alert blind-spot hazard into HOLDING")
	hz.global_position = Vector3(0, 0, -10.0)
	hz._physics_process(0.1)
	assert_true(evaded[0], "Alerted hazard at trigger distance must emit hazard_evaded_safely")

	# 3b. Unalerted stray dog peek-then-dart
	var dog := GaliHazardAI.new()
	holder.add_child(dog)
	dog.global_position = Vector3(0, 0, -18.0)
	dog.setup_hazard(null, GaliHazardAI.HazardKind.STRAY_DOG, Vector3.LEFT, bike)
	var surprised := [false]
	dog.hazard_surprise_triggered.connect(func(_n: String) -> void: surprised[0] = true)
	dog._physics_process(0.1)
	assert_true(dog.phase == GaliHazardAI.HazardPhase.PEEKING, "Stray dog at 18m must enter PEEKING phase")
	dog.global_position = Vector3(0, 0, -10.0)
	dog._physics_process(0.1)
	assert_true(surprised[0] and dog.phase == GaliHazardAI.HazardPhase.DARTING,
		"Unalerted stray dog at trigger distance must enter DARTING and emit hazard_surprise_triggered")

	# 3c. Stubborn stray cow requires persistent horn (brief tap does not yield; sustained honk yields)
	var cow := GaliHazardAI.new()
	holder.add_child(cow)
	cow.global_position = Vector3(0, 0, -18.0)
	cow.setup_hazard(null, GaliHazardAI.HazardKind.STRAY_COW, Vector3.RIGHT, bike)
	cow._physics_process(0.1)
	assert_true(cow.phase == GaliHazardAI.HazardPhase.BLOCKING, "Stray cow at 18m must enter BLOCKING")
	var tap_yield := cow.notify_horn(bike.global_position)
	cow._physics_process(0.1)
	assert_true(not tap_yield and not cow.alerted_by_horn and cow.horn_persistence_progress < 1.0,
		"Brief single horn tap must NOT make stubborn cow yield")
	bike.horn_pressed = true
	for _i in range(24):
		cow._physics_process(0.05) # 1.2s sustained horn > 0.95s threshold
	bike.horn_pressed = false
	assert_true(cow.alerted_by_horn and cow.horn_persistence_progress >= 1.0 and (cow.phase == GaliHazardAI.HazardPhase.YIELDING or cow.phase == GaliHazardAI.HazardPhase.HOLDING),
		"Sustained horn >= 0.95s must make stubborn cow yield")

	for enabled in [true, false]:
		cow.set_beginner_coach_active(enabled)
		cow._physics_process(0.05)
		assert_true(cow.find_child("CoachHintRing", true, false) == null, "Coach must never create hazard rings")
	holder.queue_free()

	# 4. HUDCustomizer presets (Tilt, Dual-Thumb, 4-Finger Claw), responsive scaling, grid snap & persistence
	var hc := HUDCustomizer.new()
	for mode_val: int in [InputController.ControlMode.TILT_GYRO, InputController.ControlMode.DUAL_THUMB, InputController.ControlMode.CLAW_4F]:
		var steering := InputController.new()
		for tilt in [false,true]:
			steering.set_tilt_enabled(tilt)
			steering.set_control_mode(mode_val)
			assert_true(steering.uses_tilt() == tilt and steering.control_mode == mode_val, "Tilt and touch layout must be independent")
		steering.free()
		var layout: Dictionary = hc.get_mode_layout(mode_val)
		assert_true(layout.has_all(["Stand","Key","Kill","SelfStart","KickStartWidget"]), "Every layout needs separate start controls")
		var migrate := HUDCustomizer.new()
		var fixture := "user://test_legacy_layout.json"
		var writer := FileAccess.open(fixture, FileAccess.WRITE)
		writer.store_string(JSON.stringify({"IgnitionCluster":{"nx":0.6,"ny":0.7,"scale":1.1,"opacity":0.8}}))
		writer.close()
		assert_true(migrate.load_mode(mode_val,fixture), "Read legacy layout")
		var moved := migrate.get_mode_layout(mode_val)
		assert_true(moved.Stand.nx < moved.Key.nx and moved.Key.nx < moved.Kill.nx and moved.Kill.nx < moved.SelfStart.nx and is_equal_approx(moved.Key.ny,0.7) and is_equal_approx(moved.Kill.scale,1.1), "Split controls retain saved position and scale")
		assert_true(layout.has("ClutchSlider") and layout.has("ThrottleSlider") and layout.has("RecenterTiltBtn"),
			"Mode %d preset must define ClutchSlider, ThrottleSlider, and RecenterTiltBtn" % mode_val)

	var claw := hc.get_mode_layout(InputController.ControlMode.CLAW_4F)
	assert_true(claw.has("SteerButtons"), "4-Finger Claw preset must define SteerButtons")
	assert_true(float(claw["ClutchSlider"]["ny"]) < 0.40, "4-Finger Claw places Clutch in top-left index zone")

	var small_scale := HUDCustomizer.compute_responsive_scale(Vector2(854, 480))
	var std_scale := HUDCustomizer.compute_responsive_scale(Vector2(1280, 720))
	var large_scale := HUDCustomizer.compute_responsive_scale(Vector2(1920, 1080))
	assert_true(small_scale >= 0.72 and small_scale < std_scale and absf(std_scale - 1.0) < 0.001 and large_scale <= 1.25 and large_scale > std_scale,
		"Responsive HUD scale must scale smoothly between 0.72 and 1.25")

	hc.grid_snap_enabled = true
	hc.set_widget_transform(InputController.ControlMode.CLAW_4F, "ClutchSlider", 0.131, 0.337, 2.5, 0.1)
	var snapped_cfg: Dictionary = hc.get_mode_layout(InputController.ControlMode.CLAW_4F)["ClutchSlider"]
	assert_true(absf(float(snapped_cfg["nx"]) - 0.125) < 0.001 and absf(float(snapped_cfg["ny"]) - 0.325) < 0.001,
		"Grid snap must snap normalized positions to 0.025 steps")
	assert_true(absf(float(snapped_cfg["scale"]) - HUDCustomizer.MAX_SCALE) < 0.001 and absf(float(snapped_cfg["opacity"]) - HUDCustomizer.MIN_OPACITY) < 0.001,
		"Out-of-range scale and opacity must be clamped")

	hc.grid_snap_enabled = false
	hc.set_widget_transform(InputController.ControlMode.CLAW_4F, "ClutchSlider", 0.12, 0.33, 1.55, 0.75)
	var tmp_path := "user://test_hud_claw.json"
	hc.get_mode_layout(InputController.ControlMode.CLAW_4F)["Map"]["hidden"] = true
	hc.set_widget_transform(InputController.ControlMode.CLAW_4F, "Map",0.71,0.26,1.3,0.8)
	assert_true(hc.save_mode(InputController.ControlMode.CLAW_4F, tmp_path), "HUD layout must save cleanly")

	var hc2 := HUDCustomizer.new()
	assert_true(hc2.load_mode(InputController.ControlMode.CLAW_4F, tmp_path), "HUD layout must reload cleanly")
	var map_cfg: Dictionary = hc2.get_mode_layout(InputController.ControlMode.CLAW_4F)["Map"]
	assert_true(map_cfg.hidden and is_equal_approx(map_cfg.scale,1.3) and is_equal_approx(map_cfg.nx,0.71), "Map visibility and transform persist")
	var reloaded: Dictionary = hc2.get_mode_layout(InputController.ControlMode.CLAW_4F)["ClutchSlider"]
	assert_true(absf(float(reloaded["scale"]) - 1.55) < 0.01 and absf(float(reloaded["nx"]) - 0.12) < 0.01,
		"Reloaded widget position & scale must match saved custom layout")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))

	# 5. CockpitHUD Glassmorphic + Moto Dash + Free Roam Zone Warp + FPS overlay check
	var hud_holder := Node.new()
	tree.root.add_child(hud_holder)
	var hud_bike := MotorcycleBody.new()
	hud_bike.config = BikeConfig.new()
	hud_holder.add_child(hud_bike)
	var hud_input := InputController.new()
	hud_holder.add_child(hud_input)
	var hud := CockpitHUD.new()
	hud.bike_body = hud_bike
	hud.input_ctrl = hud_input
	hud_holder.add_child(hud)
	assert_true(hud.widgets.has("ClutchSlider") and hud.widgets.has("ThrottleSlider") and hud.widgets.has_all(["Stand", "Key", "Kill", "SelfStart", "KickStartWidget"]) and not hud.widgets.has("IgnitionCluster"),
		"CockpitHUD must build core PUBG/racing widgets")
	hud.set_free_roam_mode(true, "DaldaliGali")
	assert_true(hud._free_roam_active and hud._free_roam_zone_id == "DaldaliGali" and hud._zone_warp_btn != null and hud._zone_warp_btn.visible,
		"CockpitHUD Free Roam mode must show Zone Warp pill")
	hud.set_fps_overlay_visible(true)
	assert_true(hud._fps_panel != null and hud._fps_panel.visible, "CockpitHUD FPS overlay toggle must show _fps_panel")
	hud._process(1.0 / 60.0)
	hud_holder.queue_free()

	assert_true(_failures == 0, "All RTO/Coach/HUD assertions must pass")
	if _failures == 0:
		print("[PASS] test_rto_coach_and_hud passed all assertions!")
	else:
		push_error("[FAIL] test_rto_coach_and_hud had %d failures" % _failures)
		tree.quit(1)
