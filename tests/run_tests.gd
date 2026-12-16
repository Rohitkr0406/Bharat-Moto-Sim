extends SceneTree

const TestDrivetrain = preload("res://tests/test_drivetrain.gd")
const TestPhysics = preload("res://tests/test_physics_and_brakes.gd")
const TestRtoHud = preload("res://tests/test_rto_coach_and_hud.gd")
const TestSmoke = preload("res://tests/test_scene_smoke.gd")


func _init() -> void:
	print("=== Bharat Moto Sim Headless Test Suite ===")
	TestDrivetrain.run()
	TestPhysics.run(self)
	TestRtoHud.run(self)
	TestSmoke.run(self)
	print("=== ALL HEADLESS TESTS PASSED ===")
	quit(0)
