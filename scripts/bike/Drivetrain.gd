class_name Drivetrain
extends RefCounted

## Pure simulation of commuter motorcycle ignition, kick-start, 1-N-2-3-4-5 gearbox,
## wet-clutch biting point, engine braking, and authentic beginner stall failures.

const GEAR_ORDER := [1, 0, 2, 3, 4, 5] # 1-down, N, 2-3-4-5 up

var config: BikeConfig

# Pre-ride & electrical state
var ignition_on: bool = false
var kill_switch_run: bool = true
var side_stand_down: bool = true
var engine_running: bool = false
var cold_engine: bool = true

# Transmission & clutch state
var gear_order_idx: int = 1 # Starts in Neutral (0)
var current_gear: int = 0
var clutch_lever_pulled: float = 0.0 # 1.0 = pulled to bar, 0.0 = released
var clutch_release: float = 1.0
var clutch_engagement: float = 1.0
var in_biting_zone: bool = false

# Kick-start state
var kick_lever_unfolded: bool = false
var starter_cranking: bool = false
var _crank_timer: float = 0.0

# Engine telemetry
var engine_rpm: float = 0.0
var output_wheel_torque_nm: float = 0.0
var stall_risk: float = 0.0
var last_stall_reason: String = ""
var last_event: String = ""
var last_lurch_impulse: float = 0.0

var _prev_clutch_release: float = 1.0
var _low_rpm_timer: float = 0.0
var _clutch_dump_timer: float = 0.0


func _init(p_config: BikeConfig = null) -> void:
	config = p_config if p_config != null else BikeConfig.new()
	reset()


func reset() -> void:
	ignition_on = false
	kill_switch_run = true
	side_stand_down = true
	engine_running = false
	cold_engine = true
	gear_order_idx = 1
	current_gear = 0
	clutch_lever_pulled = 0.0
	clutch_release = 1.0
	clutch_engagement = 1.0
	in_biting_zone = false
	kick_lever_unfolded = false
	starter_cranking = false
	_crank_timer = 0.0
	engine_rpm = 0.0
	output_wheel_torque_nm = 0.0
	stall_risk = 0.0
	last_stall_reason = ""
	last_event = ""
	last_lurch_impulse = 0.0
	_prev_clutch_release = 1.0
	_low_rpm_timer = 0.0
	_clutch_dump_timer = 0.0


func set_clutch_lever(pulled: float) -> void:
	clutch_lever_pulled = clampf(pulled, 0.0, 1.0)
	clutch_release = 1.0 - clutch_lever_pulled
	clutch_engagement = config.compute_clutch_engagement(clutch_release)
	in_biting_zone = (clutch_release > config.clutch_free_play_end and clutch_release < config.clutch_bite_end)


func shift_up() -> bool:
	if gear_order_idx >= GEAR_ORDER.size() - 1:
		return false
	gear_order_idx += 1
	current_gear = GEAR_ORDER[gear_order_idx]
	last_event = "shifted_to_%s" % get_gear_label()
	if side_stand_down and current_gear != 0 and engine_running:
		_trigger_stall("side_stand_in_gear")
	return true


func shift_down() -> bool:
	if gear_order_idx <= 0:
		return false
	gear_order_idx -= 1
	current_gear = GEAR_ORDER[gear_order_idx]
	last_event = "shifted_to_%s" % get_gear_label()
	if side_stand_down and current_gear != 0 and engine_running:
		_trigger_stall("side_stand_in_gear")
	return true


func shift_to_neutral() -> void:
	gear_order_idx = 1
	current_gear = 0
	last_event = "shifted_to_N"


func get_gear_label() -> String:
	return "N" if current_gear == 0 else str(current_gear)


func set_side_stand(down: bool) -> void:
	side_stand_down = down
	if side_stand_down and current_gear != 0 and engine_running:
		_trigger_stall("side_stand_in_gear")


func set_ignition(on: bool) -> void:
	ignition_on = on
	if not ignition_on and engine_running:
		engine_running = false
		engine_rpm = 0.0
		last_event = "ignition_off"


func set_kill_switch(run: bool) -> void:
	kill_switch_run = run
	if not kill_switch_run and engine_running:
		engine_running = false
		engine_rpm = 0.0
		last_event = "kill_switch_off"


func unfold_kick_lever(unfolded: bool) -> void:
	kick_lever_unfolded = unfolded


func attempt_kick_start(swipe_velocity: float, throttle: float) -> Dictionary:
	last_lurch_impulse = 0.0
	if not ignition_on:
		last_event = "kick_fail_ignition_off"
		return {"started": false, "reason": "ignition_off"}
	if not kill_switch_run:
		last_event = "kick_fail_kill_switch"
		return {"started": false, "reason": "kill_switch_off"}
	if side_stand_down and current_gear != 0:
		last_event = "kick_fail_side_stand"
		return {"started": false, "reason": "side_stand_in_gear"}
	if current_gear != 0 and clutch_engagement > 0.15:
		# Classic beginner mistake: kicking while in gear with clutch out lurches bike & fails
		last_lurch_impulse = 1.6
		last_event = "kick_fail_in_gear_lurch"
		return {"started": false, "reason": "kick_in_gear_no_clutch", "lurch": true}
	if swipe_velocity < config.min_kick_velocity:
		last_event = "kick_fail_weak"
		return {"started": false, "reason": "weak_kick"}
	if throttle > config.flood_throttle_threshold:
		last_event = "kick_fail_flooded"
		return {"started": false, "reason": "flooded_throttle"}
	if cold_engine and throttle < 0.02 and swipe_velocity < 0.72:
		last_event = "kick_fail_cold_needs_blip"
		return {"started": false, "reason": "cold_needs_throttle_blip"}

	engine_running = true
	cold_engine = false
	engine_rpm = config.idle_rpm + 900.0 + clampf(throttle, 0.0, 0.5) * 1400.0
	_low_rpm_timer = 0.0
	last_stall_reason = ""
	last_event = "kick_started"
	return {"started": true, "reason": "ok"}


func update_electric_starter(dt: float, holding_start: bool, throttle: float) -> bool:
	if config.kick_only_mode:
		starter_cranking = false
		return false
	if not holding_start or engine_running:
		starter_cranking = false
		_crank_timer = 0.0
		return false
	if not ignition_on or not kill_switch_run:
		starter_cranking = false
		last_event = "start_fail_ignition_or_kill"
		return false
	if side_stand_down and current_gear != 0:
		starter_cranking = false
		last_event = "start_fail_side_stand"
		return false
	if current_gear != 0 and clutch_engagement > 0.15:
		starter_cranking = false
		last_event = "start_fail_pull_clutch_or_neutral"
		return false

	starter_cranking = true
	_crank_timer += dt
	if _crank_timer >= (0.35 if throttle <= config.flood_throttle_threshold else 0.75):
		engine_running = true
		cold_engine = false
		engine_rpm = config.idle_rpm + 700.0
		_low_rpm_timer = 0.0
		starter_cranking = false
		_crank_timer = 0.0
		last_stall_reason = ""
		last_event = "electric_started"
		return true
	return false


func step(dt: float, throttle: float, wheel_angular_vel_rad: float, bike_speed_mps: float, is_braking: bool, road_grade_rad: float = 0.0) -> void:
	last_lurch_impulse = 0.0
	output_wheel_torque_nm = 0.0
	throttle = clampf(throttle, 0.0, 1.0)

	var release_rate := (clutch_release - _prev_clutch_release) / maxf(dt, 0.0001)
	_prev_clutch_release = clutch_release

	if not engine_running:
		engine_rpm = move_toward(engine_rpm, 0.0, 3500.0 * dt)
		stall_risk = 0.0
		return

	if side_stand_down and current_gear != 0:
		_trigger_stall("side_stand_in_gear")
		return

	var total_ratio := config.get_total_ratio(current_gear)
	var wheel_rpm := (wheel_angular_vel_rad * 60.0) / TAU
	var coupled_rpm := maxf(0.0, wheel_rpm * total_ratio)

	# Detect sudden clutch dump at low speed in gear
	if current_gear != 0 and release_rate > 2.4 and clutch_release > 0.58 and bike_speed_mps < 2.2 and throttle < 0.35:
		_clutch_dump_timer += dt
		if _clutch_dump_timer >= 0.05:
			last_lurch_impulse = 2.4
			_trigger_stall("clutch_dump")
			return
	else:
		_clutch_dump_timer = 0.0

	# Compute free-revving target RPM & combustion torque
	var engine_torque := config.compute_engine_torque(engine_rpm, throttle)
	var free_target_rpm := config.idle_rpm + throttle * (config.max_rpm - config.idle_rpm)
	var idle_governor := clampf((config.idle_rpm - engine_rpm) * 0.012, 0.0, 4.5)
	var net_engine_torque := engine_torque + idle_governor - config.engine_friction_nm

	# Neutral or fully pulled clutch: engine revs freely
	if current_gear == 0 or clutch_engagement <= 0.001:
		var accel_rpm_s := (free_target_rpm - engine_rpm) * (5.5 if throttle > 0.05 else 3.2)
		engine_rpm = clampf(engine_rpm + accel_rpm_s * dt, 0.0, config.max_rpm)
		_low_rpm_timer = 0.0
		stall_risk = 0.0
		return

	# Engaged or slipping in the clutch biting zone
	var rpm_diff := engine_rpm - coupled_rpm
	var clutch_capacity := config.max_clutch_torque_nm * clutch_engagement
	var transferred_engine_torque := clampf(net_engine_torque + rpm_diff * 0.018 * clutch_engagement, -clutch_capacity, clutch_capacity)

	# Engine braking when off-throttle above coupled idle
	if throttle < 0.04 and coupled_rpm > config.idle_rpm + 350.0:
		var eng_brake := -clampf((coupled_rpm - config.idle_rpm) * 0.0045, 0.5, 11.0) * clutch_engagement
		transferred_engine_torque = minf(transferred_engine_torque, eng_brake)

	# High-gear low-speed load penalty (models stalling when trying to start in 2nd/3rd/4th/5th)
	var ratio_1st := config.get_total_ratio(1)
	var gear_difficulty := pow(ratio_1st / maxf(total_ratio, 0.5), 1.55)
	var slope_resistance := maxf(0.0, sin(road_grade_rad)) * 18.0
	var launch_resistance := 0.0
	if bike_speed_mps < 2.8:
		# Stationary inertia fights the engine heavily in high gears!
		launch_resistance = (1.0 - clampf(bike_speed_mps / 2.8, 0.0, 1.0)) * (3.2 * gear_difficulty + slope_resistance) * clutch_engagement

	# Apply wheel torque (scaled by total gear ratio)
	output_wheel_torque_nm = transferred_engine_torque * total_ratio

	# Update engine RPM under drivetrain load
	var load_drag := (launch_resistance + maxf(0.0, (engine_rpm - coupled_rpm) * 0.0075 * gear_difficulty)) * clutch_engagement
	var rpm_delta_drive := ((net_engine_torque - load_drag) / config.engine_inertia) * 9.549 * dt
	# When heavily engaged, pull engine_rpm toward coupled_rpm
	var lock_pull := (coupled_rpm - engine_rpm) * clampf(clutch_engagement * 12.0 * dt, 0.0, 0.85)
	engine_rpm = clampf(engine_rpm + rpm_delta_drive * (1.0 - 0.6 * clutch_engagement) + lock_pull, 0.0, config.max_rpm)

	# Evaluate stall risk and authentic stall triggers
	stall_risk = clampf((config.stall_rpm + 280.0 - engine_rpm) / 380.0, 0.0, 1.0) if clutch_engagement > 0.25 else 0.0

	if clutch_engagement > 0.30 and engine_rpm < config.stall_rpm:
		_low_rpm_timer += dt
		var grace := 0.08 if is_braking else 0.14
		if _low_rpm_timer >= grace:
			last_lurch_impulse = 1.8
			if is_braking:
				_trigger_stall("braked_without_clutch")
			elif current_gear >= 2 and bike_speed_mps < 2.5:
				_trigger_stall("high_gear_launch")
			else:
				_trigger_stall("insufficient_throttle_at_bite")
			return
	else:
		_low_rpm_timer = 0.0


func _trigger_stall(reason: String) -> void:
	engine_running = false
	engine_rpm = 0.0
	output_wheel_torque_nm = 0.0
	stall_risk = 1.0
	last_stall_reason = reason
	last_event = "stalled:" + reason
