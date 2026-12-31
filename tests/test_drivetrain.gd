extends RefCounted

static var _failures: int = 0


static func assert_true(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		push_error("ASSERT FAILED: " + msg)
		assert(false, msg)


static func run(native := false) -> void:
	_failures = 0
	print("[TEST] Running test_drivetrain...")
	var cfg := BikeConfig.new()
	assert_true(absf(cfg.primary_reduction - 3.05) < 0.01, "Primary reduction must be ~3.05 (P1)")
	assert_true(absf(cfg.get_total_ratio(1) - 2.95 * cfg.primary_reduction * cfg.final_drive_ratio) < 0.05,
		"Total gear ratio must include primary_reduction (P1)")
	assert_true(absf(cfg.max_lean_deg - 35.0) < 0.1, "Commuter max_lean_deg must be 35.0 deg (P8)")
	var dt := Drivetrain.new(cfg)
	dt.use_native = native

	# 1. Pre-ride safety & Kick-Start checks
	# Ignition OFF & Kill switch OFF fail cleanly
	var r_ign := dt.attempt_kick_start(0.90, 0.10)
	assert_true(not r_ign["started"] and r_ign["reason"] == "ignition_off", "Kick with ignition OFF must fail")

	dt.set_ignition(true)
	dt.set_kill_switch(false)
	var r_kill := dt.attempt_kick_start(0.90, 0.10)
	assert_true(not r_kill["started"] and r_kill["reason"] == "kill_switch_off", "Kick with kill switch OFF must fail")

	dt.set_kill_switch(true)
	dt.set_side_stand(true)
	dt.shift_down() # 1st gear with side stand down
	var r_stand := dt.attempt_kick_start(0.90, 0.10)
	assert_true(not r_stand["started"] and r_stand["reason"] == "side_stand_in_gear", "Kick in gear with side stand down must fail")

	dt.set_side_stand(false)
	dt.shift_to_neutral()

	# Weak kick fails
	var r_weak := dt.attempt_kick_start(0.30, 0.10)
	assert_true(not r_weak["started"] and r_weak["reason"] == "weak_kick", "Weak kick must fail")

	# Flooded throttle (> 80%) fails
	var r_flood := dt.attempt_kick_start(0.85, 0.90)
	assert_true(not r_flood["started"] and r_flood["reason"] == "flooded_throttle", "Flooded throttle kick must fail")

	# Cold engine without throttle blip & below cold_kick_velocity fails
	var r_cold := dt.attempt_kick_start(0.62, 0.0)
	assert_true(not r_cold["started"] and r_cold["reason"] == "cold_needs_throttle_blip", "Cold engine kick without blip must fail")

	# Kicking in 1st gear with clutch released lurches and fails
	dt.shift_down() # N -> 1
	dt.set_clutch_lever(0.0) # Released
	var r_gear := dt.attempt_kick_start(0.85, 0.10)
	assert_true(not r_gear["started"] and r_gear.get("lurch", false) and dt.last_lurch_impulse > 0.0,
		"Kick in gear without clutch must lurch & fail")

	# Shift back to Neutral and kick briskly with 10% throttle blip
	dt.shift_to_neutral()
	var r_ok := dt.attempt_kick_start(0.85, 0.10)
	assert_true(r_ok["started"] and dt.engine_running and not dt.cold_engine, "Kick-start in Neutral should start engine")

	# Kicking while already running returns already_running
	var r_dup := dt.attempt_kick_start(0.90, 0.10)
	assert_true(not r_dup["started"] and r_dup["reason"] == "already_running", "Kick while running must be ignored")

	# Electric starter checks (kick_only_mode vs normal)
	dt.set_ignition(false)
	dt.set_ignition(true)
	cfg.kick_only_mode = true
	assert_true(not dt.update_electric_starter(0.5, true, 0.05) and not dt.starter_cranking,
		"Electric starter must be disabled in kick_only_mode")
	cfg.kick_only_mode = false
	dt.shift_down() # 1st gear
	dt.set_clutch_lever(0.0)
	assert_true(not dt.update_electric_starter(0.5, true, 0.05),
		"Electric starter in 1st without clutch must fail")
	dt.set_clutch_lever(1.0)
	var started_elec := false
	for _i in range(25):
		if dt.update_electric_starter(0.02, true, 0.05):
			started_elec = true
			break
	assert_true(started_elec and dt.engine_running, "Electric starter in 1st with clutch pulled must start")

	# 2. Side stand down in gear cuts engine off
	dt.set_side_stand(true)
	assert_true(not dt.engine_running and dt.last_stall_reason == "side_stand_in_gear", "Side stand in gear must cut engine")

	# Restart cleanly with side stand up
	dt.set_side_stand(false)
	dt.shift_to_neutral()
	assert_true(dt.attempt_kick_start(0.85, 0.10)["started"], "Restart after side stand up")

	# 3. Verify 1-N-2-3-4-5 sequential shift order & bounds
	dt.set_clutch_lever(1.0)
	assert_true(dt.shift_down(), "N -> 1 succeeds")
	assert_true(dt.get_gear_label() == "1", "Down from N goes to 1")
	assert_true(not dt.shift_down(), "Cannot shift below 1st gear")
	assert_true(dt.shift_up(), "1 -> N succeeds")
	assert_true(dt.get_gear_label() == "N", "Up from 1 goes to N")
	assert_true(dt.shift_up(), "N -> 2 succeeds")
	assert_true(dt.get_gear_label() == "2", "Up from N goes to 2")
	dt.shift_up() # 3
	dt.shift_up() # 4
	dt.shift_up() # 5
	assert_true(dt.get_gear_label() == "5", "Top gear is 5")
	assert_true(not dt.shift_up(), "Cannot shift above 5th gear")

	# 4. Biting point (30%-65% release -> lever pulled 0.35..0.70) boundaries & smooth idle creep
	dt.set_clutch_lever(0.72) # 28% released -> free play
	assert_true(not dt.in_biting_zone and dt.clutch_engagement == 0.0, "Below 30% release must be free play")
	dt.set_clutch_lever(0.34) # 66% released -> fully engaged
	assert_true(not dt.in_biting_zone and dt.clutch_engagement == 1.0, "Above 65% release must be fully engaged")

	dt.shift_to_neutral()
	dt.set_clutch_lever(1.0) # Pull clutch before shifting while engine is running (P4)
	assert_true(dt.shift_down(), "N -> 1 with clutch pulled succeeds")
	dt.set_clutch_lever(0.52) # 48% released -> squarely inside biting point
	assert_true(dt.in_biting_zone, "Must detect biting zone")
	var creep_torque := 0.0
	for _i in range(30):
		dt.step(1.0 / 60.0, 0.0, 2.0, 0.6, false) # Even at 0.0 throttle!
		creep_torque = maxf(creep_torque, dt.output_wheel_torque_nm)
	assert_true(dt.engine_running and creep_torque > 5.0, "Biting point in 1st must produce smooth idle creep without stalling")

	# Half-clutch + rear-brake drag (Figure-8 technique) must NOT false-stall
	dt.set_clutch_lever(0.50)
	for _i in range(30):
		dt.step(1.0 / 60.0, 0.15, 2.5, 0.8, true)
	assert_true(dt.engine_running, "Half-clutch + light throttle + rear-brake drag must not stall")

	# 5. Braking to a stop in gear without pulling clutch stalls!
	dt.set_clutch_lever(0.0) # Clutch released
	for _i in range(30):
		dt.step(1.0 / 60.0, 0.0, 0.5, 0.15, true)
	assert_true(not dt.engine_running and dt.last_stall_reason == "braked_without_clutch", "Braking to stop without clutch must stall")

	# Braking to stop WITH clutch pulled stays running
	dt.shift_to_neutral()
	assert_true(dt.attempt_kick_start(0.90, 0.10)["started"], "Restart for clutch-in stop test")
	dt.set_clutch_lever(1.0)
	dt.shift_down() # 1st
	for _i in range(30):
		dt.step(1.0 / 60.0, 0.0, 0.2, 0.05, true)
	assert_true(dt.engine_running, "Braking to stop with clutch pulled must NOT stall")

	# 6. Stopping in 2nd/3rd/4th/5th gear and releasing clutch causes brief forward lurch then stalls!
	for high_gear: int in [2, 3, 4, 5]:
		dt.shift_to_neutral()
		if not dt.engine_running:
			assert_true(dt.attempt_kick_start(0.90, 0.10)["started"], "Restart for high-gear stall test")
		dt.set_clutch_lever(1.0)
		for _g in range(high_gear - 1):
			dt.shift_up()
		assert_true(dt.current_gear == high_gear, "In gear %d" % high_gear)
		dt.set_clutch_lever(0.45) # Ease into biting zone from standstill with light throttle
		var saw_initial_lurch := false
		for _i in range(90):
			dt.step(1.0 / 60.0, 0.08, 1.0, 0.3, false)
			if dt.output_wheel_torque_nm > 1.0:
				saw_initial_lurch = true
			if not dt.engine_running:
				break
		assert_true(saw_initial_lurch and not dt.engine_running and dt.last_stall_reason == "high_gear_launch",
			"Starting from stop in gear %d must lurch forward slightly and stall" % high_gear)

	# 7. P4 clutchless shift gating (shift_grind_no_clutch) & high-speed downshift rev_mismatch_chirp
	dt.shift_to_neutral()
	assert_true(dt.attempt_kick_start(0.90, 0.10)["started"], "Restart for P4/rev-mismatch tests")
	dt.set_clutch_lever(0.0) # Clutch NOT pulled while running at standstill
	var grinds_before := dt.shift_grind_count
	assert_true(not dt.shift_down() and dt.shift_grind_count == grinds_before + 1 and dt.last_event == "shift_grind_no_clutch",
		"Clutchless shift while engine running at standstill must reject and trigger shift_grind_no_clutch (P4)")

	dt.set_clutch_lever(1.0)
	dt.shift_up() # 2
	dt.shift_up() # 3
	dt.set_clutch_lever(0.0) # Fully engaged in 3rd
	var hi_speed_mps := 16.5
	var hi_wheel_rad := hi_speed_mps / cfg.wheel_radius_m
	for _i in range(25):
		dt.step(1.0 / 60.0, 0.25, hi_wheel_rad, hi_speed_mps, false)
	# Pull clutch to downshift 3 -> 2, let engine drop toward idle, then snap-release clutch without rev-matching
	dt.set_clutch_lever(1.0)
	assert_true(dt.shift_down(), "Downshift 3 -> 2 with clutch pulled must succeed")
	for _i in range(25):
		dt.step(1.0 / 60.0, 0.0, hi_wheel_rad, hi_speed_mps, false)
	var chirps_before := dt.rev_mismatch_chirp_count
	dt.set_clutch_lever(0.0)
	dt.step(1.0 / 60.0, 0.0, hi_wheel_rad, hi_speed_mps, false)
	assert_true(dt.rev_mismatch_chirp_count > chirps_before and dt.last_event == "rev_mismatch_chirp",
		"Snapping clutch out after high-speed downshift without rev-match must trigger rev_mismatch_chirp")
	assert_true(dt.last_rev_mismatch_rpm_gap >= cfg.rev_mismatch_rpm_threshold,
		"rev_mismatch_chirp must record RPM gap >= threshold")

	# Downshifting with clutch slip in biting zone avoids rev_mismatch_chirp
	var chirps_mid := dt.rev_mismatch_chirp_count
	dt.set_clutch_lever(0.55) # Slip in biting zone (>= 0.45 pulled allows shift!)
	dt.shift_down() # 2 -> 1
	for _i in range(12):
		dt.step(1.0 / 60.0, 0.25, hi_wheel_rad * 0.65, hi_speed_mps * 0.65, false)
	assert_true(dt.rev_mismatch_chirp_count == chirps_mid,
		"Downshifting with clutch slip + throttle rev-match should not trigger rev_mismatch_chirp")

	# 8. Rapid clutch dump at standstill without throttle stalls!
	dt.shift_to_neutral()
	dt.set_clutch_lever(1.0)
	dt.shift_down() # 1st
	dt.step(1.0 / 60.0, 0.0, 0.0, 0.0, false)
	dt.set_clutch_lever(0.05) # Instant dump!
	for _i in range(10):
		dt.step(1.0 / 60.0, 0.0, 0.0, 0.0, false)
	assert_true(not dt.engine_running and dt.last_stall_reason == "clutch_dump", "Rapid clutch dump must stall")

	assert_true(_failures == 0, "All drivetrain assertions must pass")
	if _failures == 0:
		print("[PASS] test_drivetrain passed all assertions!")
	else:
		push_error("[FAIL] test_drivetrain had %d failures" % _failures)
		if Engine.get_main_loop() is SceneTree:
			(Engine.get_main_loop() as SceneTree).quit(1)
