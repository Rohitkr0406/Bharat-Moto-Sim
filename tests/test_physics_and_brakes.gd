extends RefCounted

static var _failures: int = 0


static func assert_true(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		push_error("ASSERT FAILED: " + msg)
		assert(false, msg)


static func run(tree: SceneTree, native := false) -> void:
	_failures = 0
	print("[TEST] Running test_physics_and_brakes...")
	var root := Node3D.new()
	tree.root.add_child(root)

	# 1. Create a 12-degree sloped ramp floor (top surface at origin y=0)
	var slope := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(12.0, 0.5, 40.0)
	col.shape = box
	col.position = Vector3(0.0, -0.25, 0.0)
	slope.add_child(col)
	slope.rotation_degrees.x = 12.0
	root.add_child(slope)

	# 2. Separate flat asphalt floor at x=30 so Jolt transforms don't lag between sub-tests
	var flat_floor := StaticBody3D.new()
	var fcol := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(20.0, 0.5, 40.0)
	fcol.shape = fbox
	fcol.position = Vector3(0.0, -0.25, 0.0)
	flat_floor.add_child(fcol)
	flat_floor.position = Vector3(30.0, 0.0, 0.0)
	root.add_child(flat_floor)

	# 3. Separate gravel floor at x=60 for P5 upright lockup & P8 gravel wheelspin checks
	var gravel_floor := StaticBody3D.new()
	gravel_floor.add_to_group("surface_gravel")
	var gcol := CollisionShape3D.new()
	var gbox := BoxShape3D.new()
	gbox.size = Vector3(20.0, 0.5, 40.0)
	gcol.shape = gbox
	gcol.position = Vector3(0.0, -0.25, 0.0)
	gravel_floor.add_child(gcol)
	gravel_floor.position = Vector3(60.0, 0.0, 0.0)
	root.add_child(gravel_floor)

	var bike := MotorcycleBody.new()
	bike.use_native = native
	bike.config = BikeConfig.new()
	root.add_child(bike)

	var faults_seen: Array[String] = []
	var events_seen: Array[String] = []
	var coaches_seen: Array[String] = []
	bike.riding_fault.connect(func(code: String, _d: Dictionary) -> void: faults_seen.append(code))
	bike.drivetrain_event.connect(func(ev: String, _p: Dictionary) -> void: events_seen.append(ev))
	bike.coach_feedback.connect(func(code: String, _m: String) -> void: coaches_seen.append(code))

	bike.reset_bike(Transform3D(Basis(Vector3.RIGHT, deg_to_rad(12.0)), Vector3(0.0, 0.10, 0.0)))

	# Settle rays onto 12-deg slope
	for _i in range(10):
		bike._physics_process(1.0 / 60.0)
		bike.linear_velocity.y = 0.0
	assert_true(bike.front_grounded and bike.rear_grounded, "Bike rays must ground on 12-deg slope")
	assert_true(bike.road_grade_rad > 0.17, "Road grade must reflect ~12-deg uphill slope (got %.3f)" % bike.road_grade_rad)

	# 1a. Rear-brake hill-hold vs insufficient brake on 12-deg slope
	bike.linear_velocity = Vector3.ZERO
	bike.rear_brake_input = 0.10 # Insufficient (~89 N vs ~438 N slope pull)
	bike._physics_process(1.0 / 60.0)
	assert_true(not bike.hill_hold_active, "Light rear brake (< slope pull) must NOT trigger hill_hold_active")

	bike.rear_brake_input = 0.85 # Sufficient rear brake holds stationary on 12-deg slope
	bike._physics_process(1.0 / 60.0)
	assert_true(bike.hill_hold_active and bike.linear_velocity.x == 0.0 and bike.linear_velocity.z == 0.0,
		"Firm rear brake on 12-deg slope must engage hill_hold_active with zero horizontal drift")

	# 1b. Slope rollback coaching when rolling backwards with no brake
	bike.rear_brake_input = 0.0
	var fwd_slope := -bike.global_transform.basis.z
	bike.linear_velocity = -fwd_slope * 0.6
	bike._physics_process(1.0 / 60.0)
	assert_true("slope_rollback" in coaches_seen, "Rolling backward on uphill slope must emit slope_rollback coaching")

	# Move onto flat asphalt floor at x=30 for cornering, braking, and tip-over checks
	var flat_spawn := Transform3D(Basis.IDENTITY, Vector3(30.0, 0.10, 0.0))
	bike.reset_bike(flat_spawn)
	for _i in range(5):
		bike._physics_process(1.0 / 60.0)
		bike.linear_velocity.y = 0.0
	assert_true(bike.front_grounded and bike.rear_grounded, "Bike rays must ground on flat floor")

	# 2a. Pre-turn speed warning when entering sharp lean too fast without braking
	faults_seen.clear()
	coaches_seen.clear()
	bike.lean_angle_deg = 22.0
	bike.steer_input = 0.90
	bike.front_brake_input = 0.0
	bike.rear_brake_input = 0.0
	bike.linear_velocity = -bike.global_transform.basis.z * (48.0 / 3.6)
	bike._physics_process(1.0 / 60.0)
	assert_true(bike.pre_turn_speed_warning and "pre_turn_speed" in coaches_seen and "overspeed_corner_entry" in faults_seen,
		"Entering sharp lean above 46 km/h without braking must trigger pre_turn_speed_warning & overspeed_corner_entry")

	# 2b. Low-speed rear-brake drag + half-clutch Figure-8 stability
	bike.reset_bike(flat_spawn)
	bike.drivetrain.set_ignition(true)
	bike.drivetrain.set_kill_switch(true)
	bike.drivetrain.set_side_stand(false)
	bike.drivetrain.attempt_kick_start(0.90, 0.10)
	bike.clutch_lever_input = 1.0 # Pull clutch before shifting while running (P4)
	bike.drivetrain.set_clutch_lever(1.0)
	assert_true(bike.drivetrain.shift_down(), "Shift N -> 1 with clutch pulled must succeed")
	bike.clutch_lever_input = 0.50 # Biting zone
	bike.rear_brake_input = 0.30
	bike.front_brake_input = 0.0
	bike.steer_input = 0.85
	bike.linear_velocity = -bike.global_transform.basis.z * (11.0 / 3.6)
	bike._physics_process(1.0 / 60.0)
	assert_true(bike.rear_drag_stability_active and not bike.foot_down_active,
		"Low-speed half-clutch + rear brake drag must engage Figure-8 stability without foot-down")

	# 2c. Periscoping (moderate front brake mid-lean) vs Washout (heavy front brake mid-lean)
	bike.rear_brake_input = 0.0
	bike.clutch_lever_input = 0.0
	bike.lean_angle_deg = 16.0
	bike.steer_input = 0.45
	bike.linear_velocity = -bike.global_transform.basis.z * (32.0 / 3.6)
	bike.front_brake_input = 0.65
	bike._physics_process(1.0 / 60.0)
	assert_true(bike.periscoping_active and not bike.front_skid,
		"Moderate front brake mid-lean must trigger periscoping stand-up before washout")

	# Reset cooldowns before heavy washout test
	bike.reset_bike(flat_spawn)
	faults_seen.clear()
	bike.lean_angle_deg = 22.0
	bike.steer_input = 0.65
	bike.linear_velocity = -bike.global_transform.basis.z * (38.0 / 3.6)
	bike.front_brake_input = 0.92
	bike._physics_process(1.0 / 60.0)
	assert_true(bike.periscoping_active and bike.front_skid and bike.fork_compression > 0.2,
		"Heavy front brake while leaned at speed must induce fork dive, periscoping & front_skid washout")
	assert_true("mid_turn_front_brake_grab" in faults_seen and "front_wheel_washout" in faults_seen,
		"Washout must emit mid_turn_front_brake_grab and front_wheel_washout faults")

	# 2d. P4 shift_grind_no_clutch forwarding & rev_mismatch_chirp forwarding from Drivetrain
	bike.reset_bike(flat_spawn)
	bike.steer_input = 0.0
	bike.front_brake_input = 0.0
	bike.rear_brake_input = 0.0
	bike.throttle_input = 0.0
	events_seen.clear()
	faults_seen.clear()
	bike.drivetrain.set_ignition(true)
	bike.drivetrain.set_kill_switch(true)
	bike.drivetrain.set_side_stand(false)
	bike.drivetrain.attempt_kick_start(0.90, 0.10)
	bike.clutch_lever_input = 0.0
	bike.drivetrain.set_clutch_lever(0.0)
	assert_true(not bike.drivetrain.shift_down(), "Clutchless shift while running must be rejected (P4)")
	bike._physics_process(1.0 / 60.0)
	assert_true("shift_grind_no_clutch" in events_seen and "shift_without_clutch" in faults_seen,
		"Clutchless shift grind must forward shift_grind_no_clutch event and shift_without_clutch fault (P4)")

	events_seen.clear()
	bike.clutch_lever_input = 1.0
	bike.drivetrain.set_clutch_lever(1.0)
	bike.drivetrain.shift_up() # 2
	bike.drivetrain.shift_up() # 3
	bike.clutch_lever_input = 0.0
	bike.throttle_input = 0.25
	bike.linear_velocity = -bike.global_transform.basis.z * 16.5
	for _i in range(20):
		bike._physics_process(1.0 / 60.0)
	# Pull clutch to downshift 3 -> 2, let engine drop toward idle, then snap-release without rev-match
	bike.throttle_input = 0.0
	bike.clutch_lever_input = 1.0
	bike.drivetrain.set_clutch_lever(1.0)
	assert_true(bike.drivetrain.shift_down(), "Downshift 3 -> 2 with clutch pulled must succeed")
	for _i in range(25):
		bike._physics_process(1.0 / 60.0)
	bike.clutch_lever_input = 0.0
	bike._physics_process(1.0 / 60.0)
	assert_true("rev_mismatch_chirp" in events_seen and bike.rear_skid,
		"High-speed downshift without rev-match must emit rev_mismatch_chirp and brief rear_skid")

	# 2e. P6 counter-steer initiation at speed (>22 km/h) & P8 peg-scrape (>32 deg lean)
	bike.reset_bike(flat_spawn)
	bike.front_brake_input = 0.0
	bike.rear_brake_input = 0.0
	bike.throttle_input = 0.0
	bike.clutch_lever_input = 0.0
	bike.lean_angle_deg = 0.0
	bike.steer_input = 1.0
	bike.linear_velocity = -bike.global_transform.basis.z * (34.0 / 3.6)
	bike._physics_process(1.0 / 60.0)
	assert_true(bike.steer_angle_deg < -0.1,
		"Counter-steer initiation above 22 km/h must momentarily steer opposite to target lean (P6)")

	events_seen.clear()
	coaches_seen.clear()
	bike.lean_angle_deg = 33.5
	bike._physics_process(1.0 / 60.0)
	assert_true(bike.peg_scrape_active and "peg_scrape" in events_seen and "peg_scrape" in coaches_seen,
		"Deep commuter lean > 32 deg at speed must trigger peg_scrape_active and event (P8)")

	# 2f. P5 upright front-brake lockup & P8 gravel rear wheelspin on surface_gravel (x=60)
	var gravel_spawn := Transform3D(Basis.IDENTITY, Vector3(60.0, 0.10, 0.0))
	bike.reset_bike(gravel_spawn)
	bike.steer_input = 0.0
	bike.lean_angle_deg = 0.0
	bike.rear_brake_input = 0.0
	bike.front_brake_input = 0.85
	bike.linear_velocity = -bike.global_transform.basis.z * (22.0 / 3.6)
	faults_seen.clear()
	bike._physics_process(1.0 / 60.0)
	assert_true(bike.current_surface == "gravel" and bike.front_skid and "front_wheel_lockup" in faults_seen,
		"Upright heavy front brake on gravel must trigger front_skid and front_wheel_lockup fault (P5)")

	bike.reset_bike(gravel_spawn)
	bike.front_brake_input = 0.0
	bike.drivetrain.set_ignition(true)
	bike.drivetrain.set_kill_switch(true)
	bike.drivetrain.set_side_stand(false)
	bike.drivetrain.attempt_kick_start(0.90, 0.10)
	bike.clutch_lever_input = 1.0
	bike.drivetrain.set_clutch_lever(1.0)
	bike.drivetrain.shift_down() # 1st
	bike.clutch_lever_input = 0.0
	bike.throttle_input = 0.0
	bike.linear_velocity = -bike.global_transform.basis.z * (10.0 / 3.6)
	bike._physics_process(1.0 / 60.0)
	coaches_seen.clear()
	bike.throttle_input = 0.92 # Sudden heavy throttle dump on gravel
	bike._physics_process(1.0 / 60.0)
	assert_true(bike.rear_skid and "gravel_wheelspin" in coaches_seen,
		"Heavy throttle dump on gravel must trigger brief rear wheelspin & coaching (P8)")

	# 2g. P7 collision threshold (> 4.5 km/h vs < 4.5 km/h)
	bike.reset_bike(flat_spawn)
	var obs := StaticBody3D.new()
	obs.name = "TestWallObstacle"
	obs.add_to_group("world_obstacle")
	root.add_child(obs)
	obs.global_position = Vector3(31.0, 0.0, 0.0)

	faults_seen.clear()
	bike.linear_velocity = -bike.global_transform.basis.z * (3.5 / 3.6)
	bike._physics_process(1.0 / 60.0)
	bike._on_body_entered(obs)
	assert_true(not ("collision" in faults_seen), "Impact below 4.5 km/h must NOT emit collision fault (P7)")

	bike.linear_velocity = -bike.global_transform.basis.z * (6.0 / 3.6)
	bike._physics_process(1.0 / 60.0)
	bike._on_body_entered(obs)
	assert_true(bike.has_crashed and "collision" in faults_seen,
		"Impact above 4.5 km/h must emit collision fault (P7)")

	# 2h. E1 out-of-bounds respawn (y < -2.5 restores last safe grounded transform)
	bike.reset_bike(flat_spawn)
	bike.front_brake_input = 0.0
	bike.rear_brake_input = 0.0
	bike.throttle_input = 0.0
	bike.steer_input = 0.0
	for _i in range(4):
		bike._physics_process(1.0 / 60.0) # Record _last_safe_transform at x=30
	faults_seen.clear()
	coaches_seen.clear()
	bike.global_position = Vector3(30.0, -3.2, 0.0)
	bike._physics_process(1.0 / 60.0)
	assert_true(bike.global_position.y > -0.5 and "out_of_bounds_respawn" in coaches_seen and "off_road_fall" in faults_seen,
		"Falling below y=-2.5 must auto-respawn to last safe transform with off_road_fall fault (E1)")

	# 2i. Stopping with handlebars straight (clean) vs turned (>12 deg) tip-over torque
	bike.reset_bike(flat_spawn)
	bike.front_brake_input = 0.0
	bike.rear_brake_input = 0.0
	bike.throttle_input = 0.0
	bike.clutch_lever_input = 1.0
	bike.linear_velocity = Vector3.ZERO
	bike.steer_input = 0.0
	for _i in range(10):
		bike._physics_process(1.0 / 60.0)
	assert_true(bike.tip_over_risk == 0.0 and not bike.foot_down_active,
		"Stopping with straight bars must not trigger tip-over risk or foot-down")

	faults_seen.clear()
	bike.front_brake_input = 0.60
	bike.steer_input = 1.0
	for _i in range(25):
		bike._physics_process(1.0 / 60.0)
	assert_true(bike.steer_angle_deg > 12.0 and bike.tip_over_risk > 0.3 and bike.foot_down_active,
		"Stopping with bars sharply turned must raise tip-over risk & foot-down")
	assert_true("stopped_with_bars_turned" in faults_seen,
		"Stopping with bars sharply turned must emit stopped_with_bars_turned fault")

	root.queue_free()
	assert_true(_failures == 0, "All physics & brake assertions must pass")
	if _failures == 0:
		print("[PASS] test_physics_and_brakes passed all assertions!")
	else:
		push_error("[FAIL] test_physics_and_brakes had %d failures" % _failures)
		tree.quit(1)
