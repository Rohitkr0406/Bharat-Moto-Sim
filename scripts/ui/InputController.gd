class_name InputController
extends Node

## Unified input multiplexer for Tilt/Gyro, Dual-Thumb Touch, 4-Finger Claw,
## and Desktop Keyboard testing.
## Features adaptive One-Euro-style low-pass gyro roll smoothing (suppressing
## hand-shake jitter while preserving crisp counter-steer response),
## speed-scaled steering sensitivity, and clean mode switching.

enum ControlMode {
	TILT_GYRO = 0,
	DUAL_THUMB = 1,
	CLAW_4F = 2,
}

signal control_mode_changed(new_mode: ControlMode, mode_name: String)
signal tilt_recentered(zero_roll_rad: float)

@export var bike_body: MotorcycleBody
# Existing callers retain their original preset behaviour until explicitly overridden.
var tilt_override := -1

func uses_tilt() -> bool:
	return control_mode == ControlMode.TILT_GYRO if tilt_override < 0 else tilt_override == 1

func set_tilt_enabled(enabled: bool) -> void:
	tilt_override = int(enabled)
	set_control_mode(control_mode)

@export var control_mode: ControlMode = ControlMode.TILT_GYRO

# Tilt / Gyro tuning
@export var tilt_sensitivity: float = 1.65
@export var tilt_deadzone: float = 0.045
@export var gyro_smooth_min_hz: float = 4.0 ## Low-pass cutoff when steady (kills hand-shake jitter)
@export var gyro_smooth_max_hz: float = 28.0 ## Fast cutoff during rapid tilt changes
@export var gyro_derivative_hz: float = 3.5 ## Cutoff for roll-rate estimator
@export var gyro_countersteer_boost: float = 2.4 ## Multiplier on cutoff when reversing lean direction

# Speed-scaled steering tuning
@export var speed_steer_low_kmh: float = 16.0 ## Full steering authority below this speed (Figure-8 / gali)
@export var speed_steer_high_kmh: float = 85.0 ## Highway speed where min steering scale is reached
@export var speed_steer_min_scale: float = 0.52 ## Steering authority floor at highway speed
@export var steer_nonlinearity: float = 0.32 ## Progressive center precision curve (0 = linear, 1 = quadratic)
@export var touch_steer_rise_rate: float = 8.5 ## Ramp rate for digital L/R touch buttons
@export var touch_steer_return_rate: float = 15.0 ## Snap-back / counter-steer reversal rate for touch buttons

var gyro_zero_roll: float = 0.0
var touch_steer_left: bool = false
var touch_steer_right: bool = false
var touch_steer_drag: float = 0.0 # -1..+1 from drag strip if used

# Analog touch states driven by CockpitHUD widgets
var hud_clutch_pulled: float = 1.0 # Start pulled safely
var hud_throttle: float = 0.0
var hud_front_brake: float = 0.0
var hud_rear_brake: float = 0.0
var hud_horn: bool = false
var hud_self_start: bool = false
var hud_reverse_walk: bool = false

# Internal filter & smoothing states
var _filtered_roll: float = 0.0
var _prev_raw_roll: float = 0.0
var _filtered_roll_rate: float = 0.0
var _touch_steer_smoothed: float = 0.0
var _last_screen_orientation: int = -1

var _kb_clutch: float = 0.0
var _kb_throttle: float = 0.0
var _kb_front_brake: float = 0.0


static func mode_to_name(mode: int) -> String:
	match mode:
		ControlMode.TILT_GYRO:
			return "Tilt / Gyro"
		ControlMode.DUAL_THUMB:
			return "Dual-Thumb Touch"
		ControlMode.CLAW_4F:
			return "4-Finger Claw"
		_:
			return "Unknown"


func get_active_mode_name() -> String:
	return mode_to_name(control_mode)


func get_filtered_gyro_roll() -> float:
	return _filtered_roll


func recenter_tilt() -> void:
	var grav := _read_gravity_vector()
	if grav.length_squared() > 0.1:
		gyro_zero_roll = atan2(grav.x, -grav.y)
	else:
		gyro_zero_roll = 0.0
	_filtered_roll = 0.0
	_prev_raw_roll = 0.0
	_filtered_roll_rate = 0.0
	tilt_recentered.emit(gyro_zero_roll)


func handle_orientation_change(prev_ori: int, cur_ori: int) -> void:
	# Flipping between normal and reverse landscape rotates the hardware gravity
	# vector by 180 deg relative to the screen; keep steering calibrated on flip.
	var flipped_180 := (
		(prev_ori == DisplayServer.SCREEN_LANDSCAPE and cur_ori == DisplayServer.SCREEN_REVERSE_LANDSCAPE)
		or (prev_ori == DisplayServer.SCREEN_REVERSE_LANDSCAPE and cur_ori == DisplayServer.SCREEN_LANDSCAPE)
	)
	if flipped_180:
		gyro_zero_roll = wrapf(gyro_zero_roll + PI, -PI, PI)
		_filtered_roll = 0.0
		_prev_raw_roll = 0.0
		_filtered_roll_rate = 0.0
		tilt_recentered.emit(gyro_zero_roll)
	else:
		recenter_tilt()


func set_control_mode(mode: ControlMode) -> void:
	var clamped_mode := clampi(int(mode), ControlMode.TILT_GYRO, ControlMode.CLAW_4F) as ControlMode
	var changed := (control_mode != clamped_mode)
	control_mode = clamped_mode

	# Reset transient steering & momentary inputs so nothing sticks across mode switches
	touch_steer_left = false
	touch_steer_right = false
	touch_steer_drag = 0.0
	_touch_steer_smoothed = 0.0
	hud_throttle = 0.0
	hud_front_brake = 0.0
	hud_rear_brake = 0.0
	hud_horn = false
	hud_self_start = false
	hud_reverse_walk = false

	if uses_tilt():
		recenter_tilt()

	if changed:
		control_mode_changed.emit(control_mode, get_active_mode_name())


func cycle_control_mode() -> ControlMode:
	var next_mode := ((int(control_mode) + 1) % 3) as ControlMode
	set_control_mode(next_mode)
	return control_mode


func filter_gyro_roll(raw_roll: float, delta: float, gyro_z_rate: float = 0.0) -> float:
	if is_instance_valid(bike_body) and bike_body.use_native:
		var state := RideRules.gyro(PackedFloat64Array([raw_roll, _prev_raw_roll, _filtered_roll,
			_filtered_roll_rate, gyro_z_rate, delta]), PackedFloat64Array([gyro_derivative_hz,
			gyro_smooth_min_hz, gyro_smooth_max_hz, tilt_deadzone, gyro_countersteer_boost]))
		_prev_raw_roll = raw_roll
		_filtered_roll = state[0]
		_filtered_roll_rate = state[1]
		return _filtered_roll
	var dt := maxf(delta, 0.0001)
	var err := wrapf(raw_roll - _filtered_roll, -PI, PI)
	var inst_rate := wrapf(raw_roll - _prev_raw_roll, -PI, PI) / dt
	_prev_raw_roll = raw_roll

	# Smooth derivative estimator suppresses alternating-sign hand-shake jitter
	var alpha_d := 1.0 - exp(-TAU * gyro_derivative_hz * dt)
	_filtered_roll_rate = lerpf(_filtered_roll_rate, inst_rate, alpha_d)

	var effective_rate := maxf(absf(_filtered_roll_rate), absf(gyro_z_rate) * 0.65)
	var rate_t := clampf((effective_rate - 0.18) / 1.6, 0.0, 1.0)
	var amp_t := clampf((absf(err) - 0.03) / 0.16, 0.0, 1.0)
	var adapt := maxf(rate_t, amp_t)
	var cutoff_hz := lerpf(gyro_smooth_min_hz, gyro_smooth_max_hz, adapt)

	# Boost cutoff when rider actively counter-steers against current lean direction
	var is_countersteer := (
		absf(_filtered_roll) > tilt_deadzone * 0.5
		and signf(err) != signf(_filtered_roll)
		and absf(_filtered_roll_rate) > 0.22
		and absf(err) > 0.025
	)
	if is_countersteer:
		cutoff_hz = minf(gyro_smooth_max_hz * 1.4, cutoff_hz * gyro_countersteer_boost)

	var alpha := 1.0 - exp(-TAU * cutoff_hz * dt)
	_filtered_roll = wrapf(_filtered_roll + err * alpha, -PI, PI)
	return _filtered_roll


func compute_speed_steer_scale(speed_kmh: float) -> float:
	if speed_kmh <= speed_steer_low_kmh:
		return 1.0
	var t := clampf((speed_kmh - speed_steer_low_kmh) / maxf(speed_steer_high_kmh - speed_steer_low_kmh, 1.0), 0.0, 1.0)
	# Smoothstep easing for predictable high-speed stability
	var eased := t * t * (3.0 - 2.0 * t)
	return lerpf(1.0, speed_steer_min_scale, eased)


func _apply_steer_response(raw_steer: float, speed_kmh: float) -> float:
	if is_instance_valid(bike_body) and bike_body.use_native:
		return RideRules.response(raw_steer, speed_kmh, speed_steer_low_kmh,
			speed_steer_high_kmh, speed_steer_min_scale, steer_nonlinearity)
	var clamped := clampf(raw_steer, -1.0, 1.0)
	var mag := absf(clamped)
	var shaped := signf(clamped) * lerpf(mag, mag * mag, clampf(steer_nonlinearity, 0.0, 1.0))
	return clampf(shaped * compute_speed_steer_scale(speed_kmh), -1.0, 1.0)


func _read_gravity_vector() -> Vector3:
	var grav := Input.get_gravity()
	if grav.length_squared() > 0.1:
		return grav
	if OS.has_feature("mobile"):
		var accel := Input.get_accelerometer()
		if accel.length_squared() > 0.1:
			return accel
	return Vector3.ZERO


func _process(delta: float) -> void:
	if bike_body == null or delta <= 0.0:
		return

	var speed_kmh := bike_body.speed_kmh
	var steer := 0.0

	# 1. Active mobile / touch steering mode
	if uses_tilt() and OS.has_feature("mobile"):
		var cur_ori := int(DisplayServer.screen_get_orientation())
		if _last_screen_orientation != -1 and cur_ori != _last_screen_orientation:
			handle_orientation_change(_last_screen_orientation, cur_ori)
		_last_screen_orientation = cur_ori
		var grav := _read_gravity_vector()
		if grav.length_squared() > 0.1:
			var raw_roll := wrapf(atan2(grav.x, -grav.y) - gyro_zero_roll, -PI, PI)
			var gyro_z := Input.get_gyroscope().z
			var smooth_roll := filter_gyro_roll(raw_roll, delta, gyro_z)
			if absf(smooth_roll) > tilt_deadzone:
				var active_roll := smooth_roll - signf(smooth_roll) * tilt_deadzone
				steer = _apply_steer_response(active_roll * tilt_sensitivity, speed_kmh)
	else:
		# Dual-Thumb Touch, 4-Finger Claw, or desktop mouse-touch testing
		if bike_body.use_native:
			_touch_steer_smoothed = RideRules.touch(touch_steer_left, touch_steer_right, _touch_steer_smoothed,
				delta, touch_steer_rise_rate, touch_steer_return_rate)
		else:
			var target_touch := (1.0 if touch_steer_right else 0.0) - (1.0 if touch_steer_left else 0.0)
			var is_reversing := (target_touch != 0.0 and signf(target_touch) != signf(_touch_steer_smoothed) and absf(_touch_steer_smoothed) > 0.05)
			var rate := touch_steer_return_rate if (target_touch == 0.0 or is_reversing) else touch_steer_rise_rate
			_touch_steer_smoothed = move_toward(_touch_steer_smoothed, target_touch, rate * delta)

		if absf(touch_steer_drag) > 0.01:
			steer = _apply_steer_response(touch_steer_drag, speed_kmh)
		elif absf(_touch_steer_smoothed) > 0.001:
			steer = _apply_steer_response(_touch_steer_smoothed, speed_kmh)

	# 2. Desktop keyboard fallback (always active for automated & PC testing)
	var kb_steer := Input.get_axis("steer_left", "steer_right") if InputMap.has_action("steer_left") else (
		(1.0 if (Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) else 0.0)
		- (1.0 if (Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)) else 0.0)
	)
	if absf(kb_steer) > 0.01:
		steer = clampf(kb_steer * compute_speed_steer_scale(speed_kmh), -1.0, 1.0)

	var kb_throt_pressed := Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
	var kb_fbrake_pressed := Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
	var kb_rbrake_pressed := Input.is_key_pressed(KEY_SPACE)
	var kb_clutch_pressed := Input.is_key_pressed(KEY_SHIFT)

	bike_body.steer_input = clampf(steer, -1.0, 1.0)
	if bike_body.use_native:
		var inputs := RideRules.controls(delta, _kb_throttle, _kb_front_brake, _kb_clutch,
			kb_throt_pressed, kb_fbrake_pressed, kb_rbrake_pressed, kb_clutch_pressed,
			hud_throttle, hud_front_brake, hud_rear_brake, hud_clutch_pulled)
		_kb_throttle = inputs[0]
		_kb_front_brake = inputs[1]
		_kb_clutch = inputs[2]
		bike_body.throttle_input = inputs[3]
		bike_body.front_brake_input = inputs[4]
		bike_body.rear_brake_input = inputs[5]
		bike_body.clutch_lever_input = inputs[6]
	else:
		_kb_throttle = move_toward(_kb_throttle, 1.0 if kb_throt_pressed else 0.0, 4.0 * delta)
		_kb_front_brake = move_toward(_kb_front_brake, 1.0 if kb_fbrake_pressed else 0.0, 4.5 * delta)
		_kb_clutch = move_toward(_kb_clutch, 1.0 if kb_clutch_pressed else 0.0, 3.2 * delta)

		bike_body.throttle_input = maxf(hud_throttle, _kb_throttle)
		bike_body.front_brake_input = maxf(hud_front_brake, _kb_front_brake)
		bike_body.rear_brake_input = 1.0 if kb_rbrake_pressed else hud_rear_brake
		bike_body.clutch_lever_input = maxf(hud_clutch_pulled, _kb_clutch) if (kb_clutch_pressed or _kb_clutch > 0.01) else hud_clutch_pulled
	bike_body.horn_pressed = hud_horn or Input.is_key_pressed(KEY_H)
	bike_body.reverse_walk_input = hud_reverse_walk or Input.is_key_pressed(KEY_B)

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
			KEY_P:
				bike_body.headlight_high_beam = not bike_body.headlight_high_beam
			KEY_T:
				recenter_tilt()
			KEY_M:
				cycle_control_mode()
