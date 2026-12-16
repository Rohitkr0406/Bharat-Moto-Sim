extends RefCounted

static func assert_true(cond: bool, msg: String) -> void:
	if not cond:
		push_error("ASSERT FAILED: " + msg)
		assert(false, msg)


static func run() -> void:
	print("[TEST] Running test_drivetrain...")
	var cfg := BikeConfig.new()
	var dt := Drivetrain.new(cfg)

	# 1. Pre-ride safety & Kick-Start checks
	dt.set_ignition(true)
	dt.set_kill_switch(true)
	dt.set_side_stand(false)
	dt.shift_to_neutral()

	# Weak kick fails
	var r_weak := dt.attempt_kick_start(0.30, 0.10)
	assert_true(not r_weak["started"] and r_weak["reason"] == "weak_kick", "Weak kick must fail")

	# Kicking in 1st gear with clutch released lurches and fails
	dt.shift_down() # N -> 1
	dt.set_clutch_lever(0.0) # Released
	var r_gear := dt.attempt_kick_start(0.85, 0.10)
	assert_true(not r_gear["started"] and r_gear.get("lurch", false), "Kick in gear without clutch must lurch & fail")

	# Shift back to Neutral and kick briskly with 10% throttle blip
	dt.shift_to_neutral()
	var r_ok := dt.attempt_kick_start(0.85, 0.10)
	assert_true(r_ok["started"] and dt.engine_running, "Kick-start in Neutral should start engine")

	# 2. Side stand down in gear cuts engine off
	dt.set_side_stand(true)
	dt.shift_down() # 1st gear
	assert_true(not dt.engine_running and dt.last_stall_reason == "side_stand_in_gear", "Side stand in gear must cut engine")

	# Restart cleanly with side stand up
	dt.set_side_stand(false)
	dt.shift_to_neutral()
	assert_true(dt.attempt_kick_start(0.85, 0.10)["started"], "Restart after side stand up")

	# 3. Verify 1-N-2-3-4-5 sequential shift order
	dt.set_clutch_lever(1.0)
	dt.shift_down()
	assert_true(dt.get_gear_label() == "1", "Down from N goes to 1")
	dt.shift_up()
	assert_true(dt.get_gear_label() == "N", "Up from 1 goes to N")
	dt.shift_up()
	assert_true(dt.get_gear_label() == "2", "Up from N goes to 2")
	dt.shift_up()
	dt.shift_up()
	dt.shift_up()
	assert_true(dt.get_gear_label() == "5", "Top gear is 5")

	# 4. Biting point (30%-65% release -> lever pulled 0.35..0.70) produces creep in 1st without stalling
	dt.shift_to_neutral()
	dt.shift_down() # 1st
	dt.set_clutch_lever(0.52) # 48% released -> squarely inside biting point
	assert_true(dt.in_biting_zone, "Must detect biting zone")
	var creep_torque := 0.0
	for _i in range(30):
		dt.step(1.0 / 60.0, 0.05, 2.0, 0.6, false)
		creep_torque = maxf(creep_torque, dt.output_wheel_torque_nm)
	assert_true(dt.engine_running and creep_torque > 5.0, "Biting point in 1st must produce forward torque without stalling")

	# 5. Braking to a stop in gear without pulling clutch stalls!
	dt.set_clutch_lever(0.0) # Clutch released
	for _i in range(30):
		dt.step(1.0 / 60.0, 0.0, 0.5, 0.15, true)
	assert_true(not dt.engine_running and dt.last_stall_reason == "braked_without_clutch", "Braking to stop without clutch must stall")

	# 6. Stopping in 3rd gear and releasing clutch to biting point lurches slightly then stalls!
	dt.shift_to_neutral()
	assert_true(dt.attempt_kick_start(0.90, 0.10)["started"], "Restart for high-gear stall test")
	dt.set_clutch_lever(1.0)
	dt.shift_up() # 2
	dt.shift_up() # 3
	assert_true(dt.current_gear == 3, "In 3rd gear")
	dt.set_clutch_lever(0.45) # Ease into biting zone from standstill with light throttle
	var saw_initial_lurch := false
	for _i in range(60):
		dt.step(1.0 / 60.0, 0.10, 1.0, 0.3, false)
		if dt.output_wheel_torque_nm > 1.0:
			saw_initial_lurch = true
		if not dt.engine_running:
			break
	assert_true(saw_initial_lurch and not dt.engine_running and dt.last_stall_reason == "high_gear_launch",
		"Starting from stop in 3rd gear must lurch forward slightly and stall")

	# 7. Rapid clutch dump at standstill without throttle stalls!
	dt.shift_to_neutral()
	assert_true(dt.attempt_kick_start(0.90, 0.10)["started"], "Restart for clutch dump test")
	dt.set_clutch_lever(1.0)
	dt.shift_down() # 1st
	dt.step(1.0 / 60.0, 0.0, 0.0, 0.0, false)
	dt.set_clutch_lever(0.05) # Instant dump!
	for _i in range(10):
		dt.step(1.0 / 60.0, 0.0, 0.0, 0.0, false)
	assert_true(not dt.engine_running and dt.last_stall_reason == "clutch_dump", "Rapid clutch dump must stall")

	print("[PASS] test_drivetrain passed all assertions!")
