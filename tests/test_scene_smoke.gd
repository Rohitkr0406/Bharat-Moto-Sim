extends RefCounted

static func assert_true(cond: bool, msg: String) -> void:
	if not cond:
		push_error("ASSERT FAILED: " + msg)
		assert(false, msg)


static func run(tree: SceneTree) -> void:
	print("[TEST] Running test_scene_smoke across all 6 worlds...")
	var worlds := ["TrainingYard", "RTO_TestTrack", "CityArterial", "DaldaliGali", "IndianHighway", "FreeRoamWorld"]
	var builder := WorldBuilder.new()
	tree.root.add_child(builder)

	for wname in worlds:
		var bike := MotorcycleBody.new()
		bike.config = BikeConfig.new()
		tree.root.add_child(bike)

		var td := TrafficDirector.new()
		td.bike_body = bike
		tree.root.add_child(td)

		var lm := LessonManager.new()
		tree.root.add_child(lm)

		var built := builder.build_world(wname, bike, td, lm)
		var wroot: Node3D = built["root"]
		tree.root.add_child(wroot)
		bike.reset_bike(built["spawn"])

		# Simulate kick-start + 1st gear biting point launch for 30 frames
		bike.drivetrain.set_ignition(true)
		bike.drivetrain.set_kill_switch(true)
		bike.drivetrain.set_side_stand(false)
		assert_true(bike.trigger_kick_start(0.90)["started"], "Bike must start in %s" % wname)
		bike.drivetrain.shift_down()
		bike.clutch_lever_input = 0.50
		bike.throttle_input = 0.25
		for _f in range(30):
			bike._physics_process(1.0 / 60.0)
			td._process(1.0 / 60.0)
		assert_true(bike.global_position.is_finite(), "Bike transform must remain finite in %s" % wname)

		wroot.queue_free()
		lm.queue_free()
		td.queue_free()
		bike.queue_free()
		print("  [SMOKE OK] ", wname)

	builder.queue_free()
	print("[PASS] test_scene_smoke passed all 6 worlds!")
