class_name InputController
extends Node

## Unified input multiplexer for Tilt/Gyro, Dual-Thumb Touch, 4-Finger Claw,
## and Desktop Keyboard testing.

enum ControlMode {
	TILT_GYRO = 0,
	DUAL_THUMB = 1,
	CLAW_4F = 2,
}

@export var bike_body: MotorcycleBody
@export var control_mode: ControlMode = ControlMode.TILT_GYRO
@export var tilt_sensitivity: float = 1.65
@export var tilt_deadzone: float = 0.045

var gyro_zero_roll: float = 0.0
var touch_steer_left: bool = false
var touch_steer_right: bool = false
var touch_steer_drag: float = 0.0 # -1..+1 from drag strip if used

# Analog touch states driven by CockpitHUD widgets
var hud_clutch_pulled: float = 1.0 # Start pulled or released per mode
var hud_throttle: float = 0.0
var hud_front_brake: float = 0.0
var hud_rear_brake: float = 0.0
var hud_horn: bool = false
var hud_self_start: bool = false

var _kb_clutch: float = 0.0
var _kb_throttle: float = 0.0
var _kb_front_brake: float = 0.0


func recenter_tilt() -> void:
	var grav := Input.get_gravity()
	if grav.length_squared() > 0.1:
		gyro_zero_roll = atan2(grav.x, -grav.y)
	else:
		gyro_zero_roll = 0.0


func set_control_mode(mode: ControlMode) -> void:
	control_mode = mode


func _process(delta: float) -> void:
	if bike_body == null:
		return

	# Steering
	var steer := 0.0
	if control_mode == ControlMode.TILT_GYRO and OS.has_feature("mobile"):
		var grav := Input.get_gravity()
		if grav.length_squared() > 0.1:
			var roll := atan2(grav.x, -grav.y) - gyro_zero_roll
			if absf(roll) > tilt_deadzone:
				steer = clampf((roll - signf(roll) * tilt_deadzone) * tilt_sensitivity, -1.0, 1.0)
	else:
		if touch_steer_left:
			steer -= 1.0
		if touch_steer_right:
			steer += 1.0
		if absf(touch_steer_drag) > 0.01:
			steer = clampf(touch_steer_drag, -1.0, 1.0)

	# Desktop keyboard fallback (always active for rapid PC & automated testing)
	var kb_steer := Input.get_axis("steer_left", "steer_right") if InputMap.has_action("steer_left") else (
		(1.0 if Input.is_key_pressed(KEY_D) else 0.0) - (1.0 if Input.is_key_pressed(KEY_A) else 0.0)
	)
	if absf(kb_steer) > 0.01:
		steer = kb_steer

	var kb_throt_pressed := Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
	var kb_fbrake_pressed := Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
	var kb_rbrake_pressed := Input.is_key_pressed(KEY_SPACE)
	var kb_clutch_pressed := Input.is_key_pressed(KEY_SHIFT)

	_kb_throttle = move_toward(_kb_throttle, 1.0 if kb_throt_pressed else 0.0, 4.0 * delta)
	_kb_front_brake = move_toward(_kb_front_brake, 1.0 if kb_fbrake_pressed else 0.0, 4.5 * delta)
	_kb_clutch = move_toward(_kb_clutch, 1.0 if kb_clutch_pressed else 0.0, 3.2 * delta)

	bike_body.steer_input = clampf(steer, -1.0, 1.0)
	bike_body.throttle_input = maxf(hud_throttle, _kb_throttle)
	bike_body.front_brake_input = maxf(hud_front_brake, _kb_front_brake)
	bike_body.rear_brake_input = 1.0 if kb_rbrake_pressed else hud_rear_brake
	bike_body.clutch_lever_input = maxf(hud_clutch_pulled, _kb_clutch) if kb_clutch_pressed else hud_clutch_pulled
	bike_body.horn_pressed = hud_horn or Input.is_key_pressed(KEY_H)

	# Electric self-start holding
	if bike_body.drivetrain != null:
		bike_body.drivetrain.update_electric_starter(delta, hud_self_start or Input.is_key_pressed(KEY_R), bike_body.throttle_input)


func _unhandled_key_input(event: InputEvent) -> void:
	if bike_body == null or bike_body.drivetrain == null:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_E:
				bike_body.drivetrain.shift_up()
			KEY_Q:
				bike_body.drivetrain.shift_down()
			KEY_K:
				bike_body.drivetrain.unfold_kick_lever(true)
				bike_body.trigger_kick_start(0.85)
			KEY_I:
				bike_body.drivetrain.set_ignition(not bike_body.drivetrain.ignition_on)
			KEY_X:
				bike_body.drivetrain.set_side_stand(not bike_body.drivetrain.side_stand_down)
			KEY_Z:
				bike_body.left_indicator_on = not bike_body.left_indicator_on
				if bike_body.left_indicator_on:
					bike_body.right_indicator_on = false
			KEY_C:
				bike_body.right_indicator_on = not bike_body.right_indicator_on
				if bike_body.right_indicator_on:
					bike_body.left_indicator_on = false
