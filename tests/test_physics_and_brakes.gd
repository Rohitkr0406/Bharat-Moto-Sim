extends RefCounted

static func assert_true(cond: bool, msg: String) -> void:
	if not cond:
		push_error("ASSERT FAILED: " + msg)
		assert(false, msg)


static func run(tree: SceneTree) -> void:
	print("[TEST] Running test_physics_and_brakes...")
	var root := Node3D.new()
	tree.root.add_child(root)

	# Create a 12-degree sloped ramp floor
	var slope := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(12.0, 0.5, 40.0)
	col.shape = box
	slope.add_child(col)
	slope.rotation_degrees.x = 12.0
	root.add_child(slope)

	var bike := MotorcycleBody.new()
	bike.config = BikeConfig.new()
	root.add_child(bike)
	bike.reset_bike(Transform3D(Basis(Vector3.RIGHT, deg_to_rad(12.0)), Vector3(0.0, 1.2, 0.0)))

	# Settle onto slope
	for _i in range(30):
		bike._physics_process(1.0 / 60.0)
		bike.linear_velocity.y = 0.0 # Headless direct step check without full server gravity drift

	# Check cornering periscoping & washout flags when leaned + heavy front brake at speed
	bike.lean_angle_deg = 22.0
	bike.speed_kmh = 38.0
	bike.forward_speed_mps = 38.0 / 3.6
	bike.linear_velocity = -bike.global_transform.basis.z * bike.forward_speed_mps
	bike.front_brake_input = 0.92
	bike.front_grounded = true
	bike.rear_grounded = true

	# Direct evaluation of periscope/washout physics logic
	bike._physics_process(1.0 / 60.0)
	assert_true(bike.periscoping_active or bike.front_skid or bike.fork_compression > 0.2,
		"Heavy front brake while leaned at speed should induce fork dive / periscoping / washout risk")

	# Check stopping with handlebars turned raises tip_over_risk & foot_down_active
	bike.linear_velocity = Vector3.ZERO
	bike.speed_kmh = 0.2
	bike.front_brake_input = 0.0
	bike.steer_input = 1.0
	for _i in range(25):
		bike._physics_process(1.0 / 60.0)
	assert_true(bike.tip_over_risk > 0.3 and bike.foot_down_active,
		"Stopping with bars sharply turned must raise tip-over risk & foot-down")

	root.queue_free()
	print("[PASS] test_physics_and_brakes passed all assertions!")
