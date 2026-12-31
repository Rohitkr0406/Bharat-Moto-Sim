extends SceneTree

const TestDrivetrain = preload("res://tests/test_drivetrain.gd")
const TestPhysics = preload("res://tests/test_physics_and_brakes.gd")
const TestRtoHud = preload("res://tests/test_rto_coach_and_hud.gd")
const TestSmoke = preload("res://tests/test_scene_smoke.gd")

var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	print("=== Bharat Moto Sim Headless Test Suite ===")
	TestDrivetrain.run()
	TestPhysics.run(self)
	var baseline_failures := TestDrivetrain._failures + TestPhysics._failures
	print("=== Repeat drivetrain and physics assertions on Rust ===")
	TestDrivetrain.run(true)
	TestPhysics.run(self, true)
	TestRtoHud.run(self)
	TestSmoke.run(self)
	if baseline_failures > 0 or TestDrivetrain._failures > 0 or TestPhysics._failures > 0 or TestRtoHud._failures > 0 or TestSmoke._failures > 0:
		push_error("=== HEADLESS TESTS FAILED ===")
		quit(1)
		return false
	print("=== ALL HEADLESS TESTS PASSED ===")
	quit(0)
	return false
