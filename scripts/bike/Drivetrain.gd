class_name Drivetrain
extends RefCounted

## Pure simulation of commuter motorcycle ignition, kick-start, 1-N-2-3-4-5 gearbox,
## wet-clutch biting point, engine braking, and authentic beginner stall failures.

const GEAR_ORDER := [1, 0, 2, 3, 4, 5] # 1-down, N, 2-3-4-5 up

var use_native := false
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
var rev_mismatch_chirp_count: int = 0
var last_rev_mismatch_rpm_gap: float = 0.0
var shift_grind_count: int = 0

var _prev_clutch_release: float = 1.0
var _low_rpm_timer: float = 0.0
var _clutch_dump_timer: float = 0.0
var _recent_fast_release: float = 0.0
var _downshift_mismatch_armed: bool = false
var _last_wheel_angular_vel_rad: float = 0.0
var _last_bike_speed_mps: float = 0.0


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
	rev_mismatch_chirp_count = 0
	last_rev_mismatch_rpm_gap = 0.0
	shift_grind_count = 0
	_prev_clutch_release = 1.0
	_low_rpm_timer = 0.0
	_clutch_dump_timer = 0.0
	_recent_fast_release = 0.0
	_downshift_mismatch_armed = false
	_last_wheel_angular_vel_rad = 0.0
	_last_bike_speed_mps = 0.0


func set_clutch_lever(pulled: float) -> void:
	clutch_lever_pulled = clampf(pulled, 0.0, 1.0)
	clutch_release = 1.0 - clutch_lever_pulled
	clutch_engagement = Powertrain.clutch(clutch_release, config.clutch_free_play_end, config.clutch_bite_end) if use_native else config.compute_clutch_engagement(clutch_release)
	in_biting_zone = (clutch_release > config.clutch_free_play_end and clutch_release < config.clutch_bite_end)


func _can_shift_to(target_gear: int) -> bool:
	if use_native:
		return Powertrain.shift(engine_running, clutch_lever_pulled, config.shift_min_clutch_pulled,
			target_gear, _last_bike_speed_mps, _last_wheel_angular_vel_rad, config.get_total_ratio(target_gear),
			engine_rpm, config.shift_rev_match_band_rpm)
	if not engine_running:
		return true
	if clutch_lever_pulled >= config.shift_min_clutch_pulled:
		return true
	# Allow clutchless rev-matched gear shifts while moving if RPM matches target gear speed
	if target_gear != 0 and _last_bike_speed_mps >= 2.0:
		var wheel_rpm := (_last_wheel_angular_vel_rad * 60.0) / TAU
		var target_coupled_rpm := maxf(0.0, wheel_rpm * config.get_total_ratio(target_gear))
		if absf(engine_rpm - target_coupled_rpm) <= config.shift_rev_match_band_rpm:
			return true
	return false


func _native_shift(direction: int) -> bool:
	var index := gear_order_idx + direction
	if index < 0 or index >= GEAR_ORDER.size():
		return false
	var target: int = GEAR_ORDER[index]
	if not _can_shift_to(target):
		shift_grind_count += 1
		last_event = "shift_grind_no_clutch"
		return false
	var result := Powertrain.engagement(current_gear, target, direction < 0, engine_running,
		side_stand_down, in_biting_zone, clutch_engagement, _last_bike_speed_mps,
		_last_wheel_angular_vel_rad, config.get_total_ratio(target), engine_rpm,
		config.rev_mismatch_min_speed_mps, config.rev_mismatch_rpm_threshold, config.idle_rpm)
	gear_order_idx = index
	current_gear = target
	last_event = "shifted_to_%s" % get_gear_label()
	_downshift_mismatch_armed = result[1] != 0.0
	if result[0] != 0.0:
		_trigger_stall("side_stand_in_gear")
	elif result[2] != 0.0:
		_trigger_rev_mismatch_chirp(result[2])
	return true


func shift_up() -> bool:
	if use_native:
		return _native_shift(1)
	if gear_order_idx >= GEAR_ORDER.size() - 1:
		return false
	var next_gear: int = GEAR_ORDER[gear_order_idx + 1]
	if not _can_shift_to(next_gear):
		shift_grind_count += 1
		last_event = "shift_grind_no_clutch"
		return false
	gear_order_idx += 1
	current_gear = next_gear
	_downshift_mismatch_armed = false
	last_event = "shifted_to_%s" % get_gear_label()
	if side_stand_down and current_gear != 0 and engine_running:
		_trigger_stall("side_stand_in_gear")
	return true


func shift_down() -> bool:
	if use_native:
		return _native_shift(-1)
	if gear_order_idx <= 0:
		return false
	var prev_gear := current_gear
	var next_gear: int = GEAR_ORDER[gear_order_idx - 1]
	if not _can_shift_to(next_gear):
		shift_grind_count += 1
		last_event = "shift_grind_no_clutch"
		return false
	gear_order_idx -= 1
	current_gear = next_gear
	last_event = "shifted_to_%s" % get_gear_label()
	if side_stand_down and current_gear != 0 and engine_running:
		_downshift_mismatch_armed = false
		_trigger_stall("side_stand_in_gear")
		return true

	# Arm downshift rev-mismatch check when shifting into a lower driving gear (5->4, 4->3, 3->2, 2->1, or N->1 at speed)
	if engine_running and current_gear != 0 and (prev_gear > current_gear or (prev_gear == 0 and _last_bike_speed_mps >= config.rev_mismatch_min_speed_mps)):
		_downshift_mismatch_armed = true
		if not in_biting_zone and clutch_engagement >= 0.75 and _last_bike_speed_mps >= config.rev_mismatch_min_speed_mps:
			var wheel_rpm := (_last_wheel_angular_vel_rad * 60.0) / TAU
			var next_coupled_rpm := maxf(0.0, wheel_rpm * config.get_total_ratio(current_gear))
			var rpm_gap := next_coupled_rpm - engine_rpm
			if rpm_gap >= config.rev_mismatch_rpm_threshold and next_coupled_rpm > config.idle_rpm + 1100.0:
				_trigger_rev_mismatch_chirp(rpm_gap)
	else:
		_downshift_mismatch_armed = false
	return true


func shift_to_neutral() -> void:
	gear_order_idx = 1
	current_gear = 0
	_downshift_mismatch_armed = false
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
	if use_native:
		const EVENTS := ["", "kick_ignored_running", "kick_fail_ignition_off", "kick_fail_kill_switch",
			"kick_fail_side_stand", "kick_fail_in_gear_lurch", "kick_fail_weak", "kick_fail_flooded", "kick_fail_cold_needs_blip"]
		const REASONS := ["", "already_running", "ignition_off", "kill_switch_off", "side_stand_in_gear",
			"kick_in_gear_no_clutch", "weak_kick", "flooded_throttle", "cold_needs_throttle_blip"]
		var refusal := Powertrain.kick(engine_running, ignition_on, kill_switch_run, side_stand_down,
			current_gear, clutch_engagement, swipe_velocity, throttle, cold_engine,
			PackedFloat64Array([config.min_kick_velocity, config.flood_throttle_threshold,
				config.cold_blip_min_throttle, config.cold_kick_velocity]))
		if refusal != 0:
			last_event = EVENTS[refusal]
			if refusal == 5:
				last_lurch_impulse = 1.6
				return {"started": false, "reason": REASONS[refusal], "lurch": true}
			return {"started": false, "reason": REASONS[refusal]}
	else:
		if engine_running:
			last_event = "kick_ignored_running"
			return {"started": false, "reason": "already_running"}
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
		if cold_engine and throttle < config.cold_blip_min_throttle and swipe_velocity < config.cold_kick_velocity:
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
	var started := false
	if use_native:
		var stage := Powertrain.starter(config.kick_only_mode, holding_start, engine_running,
			ignition_on and kill_switch_run, side_stand_down, current_gear, clutch_engagement,
			throttle > config.flood_throttle_threshold, _crank_timer, dt)
		starter_cranking = stage == 5
		match stage:
			1: _crank_timer = 0.0
			2: last_event = "start_fail_ignition_or_kill"
			3: last_event = "start_fail_side_stand"
			4: last_event = "start_fail_pull_clutch_or_neutral"
			5: _crank_timer += dt
			6: started = true
	else:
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
		started = _crank_timer >= (0.35 if throttle <= config.flood_throttle_threshold else 0.75)
	if started:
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
	_last_wheel_angular_vel_rad = wheel_angular_vel_rad
	_last_bike_speed_mps = bike_speed_mps

	if use_native:
		var result := Powertrain.advance(PackedFloat64Array([dt, throttle, wheel_angular_vel_rad, bike_speed_mps,
			road_grade_rad, current_gear, engine_rpm, clutch_release, _prev_clutch_release,
			clutch_engagement, _recent_fast_release, _clutch_dump_timer, _low_rpm_timer]),
			PackedFloat64Array([config.get_total_ratio(current_gear), config.get_total_ratio(1),
				config.idle_rpm, config.max_rpm, config.stall_rpm, config.peak_torque_nm, config.engine_friction_nm,
				config.max_clutch_torque_nm, config.engine_inertia, config.clutch_dump_release_rate,
				config.rev_mismatch_rpm_threshold, config.rev_mismatch_min_speed_mps]),
			engine_running, side_stand_down, is_braking, in_biting_zone, _downshift_mismatch_armed)
		_prev_clutch_release = clutch_release
		engine_rpm = result[0]
		output_wheel_torque_nm = result[1]
		stall_risk = result[2]
		_recent_fast_release = result[3]
		_clutch_dump_timer = result[4]
		_low_rpm_timer = result[5]
		_downshift_mismatch_armed = result[6] != 0
		if result[7] > 0:
			_trigger_rev_mismatch_chirp(result[7])
		var failure := int(result[8])
		if failure:
			const STALLS := ["", "side_stand_in_gear", "clutch_dump", "braked_without_clutch",
				"high_gear_launch", "insufficient_throttle_at_bite"]
			last_lurch_impulse = 0.0 if failure == 1 else (2.4 if failure == 2 else 1.8)
			_trigger_stall(STALLS[failure])
		return

	var safe_dt := maxf(dt, 0.0001)
	var delta_release := clutch_release - _prev_clutch_release
	var release_rate := delta_release / safe_dt
	_prev_clutch_release = clutch_release

	if not engine_running:
		engine_rpm = move_toward(engine_rpm, 0.0, 3500.0 * dt)
		stall_risk = 0.0
		_recent_fast_release = 0.0
		_clutch_dump_timer = 0.0
		_downshift_mismatch_armed = false
		return

	if side_stand_down and current_gear != 0:
		_trigger_stall("side_stand_in_gear")
		return

	var total_ratio := config.get_total_ratio(current_gear)
	var wheel_rpm := (wheel_angular_vel_rad * 60.0) / TAU
	var coupled_rpm := maxf(0.0, wheel_rpm * total_ratio)

	# Track rapid clutch-dump release across 1 or more frames (1st gear standstill dump)
	if release_rate > config.clutch_dump_release_rate and delta_release > 0.0:
		_recent_fast_release = minf(1.0, _recent_fast_release + delta_release)
	else:
		_recent_fast_release = maxf(0.0, _recent_fast_release - 3.5 * dt)

	if current_gear == 1 and not is_braking and _recent_fast_release > 0.30 and clutch_release > 0.58 and bike_speed_mps < 2.2 and throttle < 0.35:
		_clutch_dump_timer += dt
		if delta_release >= 0.45 or _clutch_dump_timer >= 0.05:
			last_lurch_impulse = 2.4
			_trigger_stall("clutch_dump")
			return
	else:
		_clutch_dump_timer = 0.0

	# Compute free-revving target RPM & combustion torque
	var engine_torque := config.compute_engine_torque(engine_rpm, throttle)
	var free_target_rpm := config.idle_rpm + throttle * (config.max_rpm - config.idle_rpm)
	var idle_governor := clampf((config.idle_rpm - engine_rpm) * 0.018, 0.0, 5.5)
	var net_engine_torque := engine_torque + idle_governor - config.engine_friction_nm

	# Neutral or fully pulled clutch: engine revs freely
	if current_gear == 0 or clutch_engagement <= 0.001:
		var accel_rpm_s := (free_target_rpm - engine_rpm) * (5.5 if throttle > 0.05 else 3.2)
		engine_rpm = clampf(engine_rpm + accel_rpm_s * dt, 0.0, config.max_rpm)
		_low_rpm_timer = 0.0
		stall_risk = 0.0
		return

	# Check high-speed downshift rev-mismatch when engaging clutch without slip or rev-match
	var chirp_brake_spike := 0.0
	if _downshift_mismatch_armed:
		var rpm_gap := coupled_rpm - engine_rpm
		if rpm_gap < config.rev_mismatch_rpm_threshold * 0.75:
			# Smooth clutch slip or throttle rev-match closed the RPM gap cleanly
			_downshift_mismatch_armed = false
		elif not in_biting_zone and clutch_engagement >= 0.75:
			if bike_speed_mps >= config.rev_mismatch_min_speed_mps and rpm_gap >= config.rev_mismatch_rpm_threshold and coupled_rpm > config.idle_rpm + 1100.0:
				_trigger_rev_mismatch_chirp(rpm_gap)
				chirp_brake_spike = -clampf(rpm_gap * 0.0028, 1.5, 6.5)
			else:
				_downshift_mismatch_armed = false

	# Engaged or slipping in the clutch biting zone
	var rpm_diff := engine_rpm - coupled_rpm
	var clutch_capacity := config.max_clutch_torque_nm * clutch_engagement
	var transferred_engine_torque := clampf(net_engine_torque + rpm_diff * 0.011 * clutch_engagement, -clutch_capacity, clutch_capacity)

	# Engine braking when off-throttle above coupled idle (or chirp spike on un-matched downshift)
	if throttle < 0.04 and coupled_rpm > config.idle_rpm + 350.0:
		var eng_brake := -clampf((coupled_rpm - config.idle_rpm) * 0.0018, 0.25, 4.2) * clutch_engagement
		transferred_engine_torque = minf(transferred_engine_torque, eng_brake)
	if chirp_brake_spike < 0.0:
		transferred_engine_torque = clampf(transferred_engine_torque + chirp_brake_spike, -clutch_capacity, clutch_capacity)

	# High-gear low-speed load penalty (models stalling when trying to start in 2nd/3rd/4th/5th)
	var ratio_1st := config.get_total_ratio(1)
	var gear_difficulty := pow(ratio_1st / maxf(total_ratio, 0.5), 1.55)
	var slope_resistance := maxf(0.0, sin(road_grade_rad)) * 20.0
	var base_launch_drag := 1.8 if current_gear == 1 else 3.6 * gear_difficulty
	var launch_resistance := 0.0
	if bike_speed_mps < 2.8:
		# Stationary inertia fights the engine heavily in high gears and on uphill slopes
		launch_resistance = (1.0 - clampf(bike_speed_mps / 2.8, 0.0, 1.0)) * (base_launch_drag + slope_resistance) * clutch_engagement

	# Braking without pulling clutch resists the drivetrain when brakes hold the rear wheel
	var brake_drag := 0.0
	var clutch_not_pulled := (not in_biting_zone) or (clutch_engagement > 0.80 and throttle < 0.04)
	if is_braking and clutch_not_pulled and bike_speed_mps < 2.2:
		brake_drag = 6.5 * clutch_engagement

	# Apply wheel torque (scaled by total gear ratio)
	output_wheel_torque_nm = transferred_engine_torque * total_ratio

	# Update engine RPM under drivetrain load
	var slip_drag := maxf(0.0, rpm_diff) * 0.0028 * gear_difficulty * clutch_engagement
	var load_drag := launch_resistance + slip_drag + brake_drag
	var rpm_delta_drive := ((net_engine_torque - load_drag) / config.engine_inertia) * 9.549 * dt

	# Clutch coupling pulls engine_rpm toward coupled_rpm:
	# - Gentle slip in 1st-gear biting zone enables smooth idle creep & low-speed rear-brake drag
	# - Overrun (coupled_rpm > engine_rpm) spins the engine up smoothly
	# - High engagement or high-gear launch from stop locks tightly
	var lock_factor: float
	if coupled_rpm > engine_rpm:
		lock_factor = clutch_engagement * (0.45 if in_biting_zone else 1.0)
	elif not in_biting_zone or (is_braking and clutch_engagement > 0.80 and throttle < 0.04):
		lock_factor = clutch_engagement
	elif current_gear >= 2 and bike_speed_mps < 2.2:
		lock_factor = clampf(pow(clutch_engagement, 1.4) * 0.55 * gear_difficulty * 0.5, 0.0, 1.0)
	else:
		lock_factor = 0.0

	var lock_pull := (coupled_rpm - engine_rpm) * clampf(lock_factor * 12.0 * dt, 0.0, 0.85)
	engine_rpm = clampf(engine_rpm + rpm_delta_drive * (1.0 - 0.6 * lock_factor) + lock_pull, 0.0, config.max_rpm)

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


func _trigger_rev_mismatch_chirp(rpm_gap: float) -> void:
	_downshift_mismatch_armed = false
	rev_mismatch_chirp_count += 1
	last_rev_mismatch_rpm_gap = rpm_gap
	last_event = "rev_mismatch_chirp"


func _trigger_stall(reason: String) -> void:
	engine_running = false
	engine_rpm = 0.0
	output_wheel_torque_nm = 0.0
	stall_risk = 1.0
	_downshift_mismatch_armed = false
	last_stall_reason = reason
	last_event = "stalled:" + reason
