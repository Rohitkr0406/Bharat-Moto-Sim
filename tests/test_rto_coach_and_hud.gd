extends RefCounted

static func assert_true(cond: bool, msg: String) -> void:
	if not cond:
		push_error("ASSERT FAILED: " + msg)
		assert(false, msg)


static func run(tree: SceneTree) -> void:
	print("[TEST] Running test_rto_coach_and_hud...")

	# 1. RTO ViolationTracker pass/fail rules
	var vt := ViolationTracker.new()
	vt.reset(true)
	assert_true(vt.compute_stars() == 3 and not vt.rto_failed, "Clean RTO run starts at 3 stars")
	vt.record_fault("rto_line_touch")
	assert_true(vt.rto_failed and vt.compute_stars() == 0, "RTO line touch must fail RTO test")

	vt.reset(true)
	vt.record_fault("rto_foot_down")
	assert_true(vt.rto_failed, "RTO foot-down must fail RTO test")

	vt.reset(false)
	vt.record_fault("missed_indicator")
	assert_true(vt.compute_stars() == 2, "1 non-RTO fault gives 2 stars")

	# 2. GaliHazardAI preventive horn reaction
	var holder := Node3D.new()
	tree.root.add_child(holder)
	var bike := MotorcycleBody.new()
	holder.add_child(bike)
	bike.global_position = Vector3(0, 0, 0)

	var hz := GaliHazardAI.new()
	holder.add_child(hz)
	hz.global_position = Vector3(0, 0, -16.0)
	hz.setup_hazard(null, GaliHazardAI.HazardKind.PEDESTRIAN, Vector3.RIGHT, bike)

	var alerted := hz.notify_horn(bike.global_position)
	assert_true(alerted and hz.alerted_by_horn, "Horn 16m away must alert blind-spot hazard")
	holder.queue_free()

	# 3. HUDCustomizer presets (Tilt, Dual-Thumb, 4-Finger Claw) & drag/resize persistence
	var hc := HUDCustomizer.new()
	var claw := hc.get_mode_layout(InputController.ControlMode.CLAW_4F)
	assert_true(claw.has("ClutchSlider") and claw.has("ThrottleSlider") and claw.has("SteerButtons"),
		"4-Finger Claw preset must define clutch, throttle, and steer widgets")
	assert_true(float(claw["ClutchSlider"]["ny"]) < 0.40, "4-Finger Claw places Clutch in top-left index zone")

	hc.set_widget_transform(InputController.ControlMode.CLAW_4F, "ClutchSlider", 0.12, 0.33, 1.55, 0.75)
	var tmp_path := "user://test_hud_claw.json"
	assert_true(hc.save_mode(InputController.ControlMode.CLAW_4F, tmp_path), "HUD layout must save cleanly")

	var hc2 := HUDCustomizer.new()
	assert_true(hc2.load_mode(InputController.ControlMode.CLAW_4F, tmp_path), "HUD layout must reload cleanly")
	var reloaded: Dictionary = hc2.get_mode_layout(InputController.ControlMode.CLAW_4F)["ClutchSlider"]
	assert_true(absf(float(reloaded["scale"]) - 1.55) < 0.01 and absf(float(reloaded["nx"]) - 0.12) < 0.01,
		"Reloaded widget position & scale must match saved custom layout")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))

	print("[PASS] test_rto_coach_and_hud passed all assertions!")
