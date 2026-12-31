class_name InputController
extends RideInput

## Independent steering reference for test_native_parity. Excluded from APK.
enum ControlMode {
	TILT_GYRO = 0,
	DUAL_THUMB = 1,
	CLAW_4F = 2,
}

var _filtered_roll := 0.0
var _prev_raw_roll := 0.0
var _filtered_roll_rate := 0.0


func filter_gyro_roll(raw_roll: float, delta: float, gyro_z_rate: float = 0.0) -> float:
	if is_instance_valid(bike_body) and bike_body.get("use_native"):
		return gyro_sample(raw_roll, delta, gyro_z_rate)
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


func _apply_steer_response(raw_steer: float, speed_kmh: float) -> float:
	if is_instance_valid(bike_body) and bike_body.get("use_native"):
		return steer_response(raw_steer, speed_kmh)
	var clamped := clampf(raw_steer, -1.0, 1.0)
	var mag := absf(clamped)
	var shaped := signf(clamped) * lerpf(mag, mag * mag, clampf(steer_nonlinearity, 0.0, 1.0))
	return clampf(shaped * compute_speed_steer_scale(speed_kmh), -1.0, 1.0)
