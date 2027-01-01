extends RefCounted

static var _failures: int = 0


static func assert_true(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		push_error("ASSERT FAILED: " + msg)
		assert(false, msg)


static func run(tree: SceneTree) -> void:
	_failures = 0
	print("[TEST] Running test_scene_smoke across GarageShowroom, Main.tscn, all 6 worlds, and 5 FreeRoam zones...")
	var showroom := GarageShowroom.new()
	tree.root.add_child(showroom)
	assert_true(showroom._cam != null and showroom._turntable_pivot != null and showroom._bike_inst != null, "GarageShowroom must build camera, turntable, and bike")
	showroom.set_camera_preset("career")
	showroom.set_camera_preset("rto")
	showroom.set_camera_preset("free_roam")
	showroom.add_orbit_drag(12.0)
	for _s in range(5):
		showroom.advance_showroom(1.0 / 60.0)
	showroom.set_showroom_active(false)
	assert_true(not showroom.visible, "GarageShowroom must hide when deactivated")
	showroom.set_showroom_active(true)
	assert_true(showroom.visible, "GarageShowroom must show when reactivated")
	showroom.queue_free()
	print("  [SMOKE OK] GarageShowroom")

	var main_ps := load("res://scenes/Main.tscn") as PackedScene
	assert_true(main_ps != null, "Main.tscn must load cleanly")
	var main_inst := main_ps.instantiate()
	assert_true(main_inst != null, "Main.tscn must instantiate cleanly")
	tree.root.add_child(main_inst)
	main_inst.queue_free()

	var bike_ps := load("res://assets/models/commuter_bike.glb") as PackedScene
	assert_true(bike_ps != null, "commuter_bike.glb must load cleanly")

	var worlds := ["TrainingYard", "RTO_TestTrack", "CityArterial", "DaldaliGali", "MarineDrive", "FreeRoamWorld"]
	var builder := WorldBuilder.new()
	tree.root.add_child(builder)

	for wname in worlds:
		var bike := MotorcycleBody.new()
		bike.config = BikeConfig.new()
		tree.root.add_child(bike)

		var model_inst := bike_ps.instantiate() as Node3D
		assert_true(model_inst != null, "commuter_bike.glb must instantiate in %s" % wname)
		bike.add_child(model_inst)

		var cockpit := CockpitAnimator.new()
		cockpit.bike_body = bike
		cockpit.bike_model_root = model_inst
		cockpit.mirrors_enabled = true
		bike.add_child(cockpit)

		var td := TrafficDirector.new()
		td.bike_body = bike
		tree.root.add_child(td)

		var lm := LessonManager.new()
		tree.root.add_child(lm)

		var built := builder.build_world(wname, bike, td, lm)
		assert_true(built.has("root") and built.has("spawn") and built.has("checkpoints"), "World dictionary incomplete for %s" % wname)
		var wroot: Node3D = built["root"]
		assert_true(wroot != null and wroot.get_child_count() > 0, "World root must have children in %s" % wname)
		var checkpoints: Array = built["checkpoints"]
		if wname == "FreeRoamWorld":
			assert_true(checkpoints.is_empty(), "FreeRoamWorld must have zero mission checkpoints")
			var turn_zones: Array = built.get("turn_zones", [])
			assert_true(turn_zones.is_empty(), "FreeRoamWorld must have zero mission turn_zones")
		else:
			assert_true(checkpoints.size() >= 2, "World must expose at least 2 checkpoints in %s" % wname)

		tree.root.add_child(wroot)
		bike.reset_bike(built["spawn"])

		# Simulate kick-start + clutch-in 1st gear biting point launch for 30 frames
		bike.drivetrain.set_ignition(true)
		bike.drivetrain.set_kill_switch(true)
		bike.drivetrain.set_side_stand(false)
		assert_true(bike.trigger_kick_start(0.90)["started"], "Bike must start in %s" % wname)
		bike.drivetrain.set_clutch_lever(1.0)
		assert_true(bike.drivetrain.shift_down(), "Must shift to 1st gear with clutch pulled in %s" % wname)
		assert_true(bike.drivetrain.current_gear == 1, "Bike must be in 1st gear in %s" % wname)
		bike.clutch_lever_input = 0.50
		bike.throttle_input = 0.25
		for _f in range(30):
			bike.advance_bike(1.0 / 60.0)
			cockpit.tick(1.0 / 60.0)
			td.advance_traffic(1.0 / 60.0)
		assert_true(bike.global_position.is_finite(), "Bike transform must remain finite in %s" % wname)
		assert_true(bike.drivetrain.engine_running, "Engine must remain running at biting point in %s" % wname)
		assert_true(bike.drivetrain.in_biting_zone, "Clutch 0.50 must engage biting zone in %s" % wname)
		assert_true(bike.drivetrain.output_wheel_torque_nm > 1.0, "Positive launch torque expected in %s (got %.2f Nm)" % [wname, bike.drivetrain.output_wheel_torque_nm])

		td.clear_all()
		wroot.queue_free()
		lm.queue_free()
		td.queue_free()
		bike.queue_free()
		print("  [SMOKE OK] ", wname)

	var fr_zones := ["DaldaliGali", "CityArterial", "MarineDrive", "TrainingYard", "RTO_TestTrack"]
	for zname in fr_zones:
		var z_bike := MotorcycleBody.new()
		z_bike.config = BikeConfig.new()
		tree.root.add_child(z_bike)
		var z_td := TrafficDirector.new()
		z_td.bike_body = z_bike
		tree.root.add_child(z_td)
		var z_lm := LessonManager.new()
		tree.root.add_child(z_lm)

		var z_built := builder.build_world("FreeRoamWorld", z_bike, z_td, z_lm, zname)
		var z_root: Node3D = z_built["root"]
		var z_spawn: Transform3D = z_built["spawn"]
		var z_cps: Array = z_built["checkpoints"]
		assert_true(z_root != null and z_root.get_child_count() > 0, "FreeRoamWorld (%s) root must not be empty" % zname)
		assert_true(z_cps.is_empty(), "FreeRoamWorld (%s) must have zero checkpoints" % zname)
		assert_true(z_spawn.origin.is_equal_approx(WorldBuilder.get_free_roam_spawn_for_zone(zname).origin), "FreeRoam spawn mismatch for %s" % zname)
		assert_true(WorldBuilder.get_zone_for_position(z_spawn.origin) == zname, "Zone lookup at spawn must match %s" % zname)

		z_td.clear_all()
		z_root.queue_free()
		z_lm.queue_free()
		z_td.queue_free()
		z_bike.queue_free()
		print("  [SMOKE OK] FreeRoamWorld -> ", zname)

	assert_true(WorldBuilder.get_zone_for_position(Vector3(0.0, 0.0, 0.0)) == "TrainingYard", "Zone lookup TrainingYard")
	assert_true(WorldBuilder.get_zone_for_position(Vector3(65.0, 0.0, -25.0)) == "RTO_TestTrack", "Zone lookup RTO_TestTrack")
	assert_true(WorldBuilder.get_zone_for_position(Vector3(0.0, 0.0, -150.0)) == "CityArterial", "Zone lookup CityArterial")
	assert_true(WorldBuilder.get_zone_for_position(WorldBuilder.FREE_ROAM_DALDALI_ORIGIN) == "DaldaliGali", "Zone lookup DaldaliGali")
	assert_true(WorldBuilder.get_zone_for_position(Vector3(0.0, 0.0, -900.0)) == "MarineDrive", "Zone lookup MarineDrive")

	builder.queue_free()
	if _failures > 0:
		push_error("[FAIL] test_scene_smoke had %d failure(s)" % _failures)
		tree.quit(1)
		return
	print("[PASS] test_scene_smoke passed GarageShowroom + Main.tscn + all 6 worlds + 5 FreeRoam zones!")
