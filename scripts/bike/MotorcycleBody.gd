class_name MotorcycleBody
extends RigidBody3D

## Realistic commuter motorcycle RigidBody3D with dual-raycast suspension,
## drivetrain/clutch integration, cornering dynamics, braking weight transfer,
## periscoping, washout skids, and beginner tip-over physics.

signal drivetrain_event(event_name: String, payload: Dictionary)
signal coach_feedback(code: String, message: String)
signal riding_fault(fault_code: String, details: Dictionary)

@export var config: BikeConfig

var drivetrain: Drivetrain
var front_ray: RayCast3D
var rear_ray: RayCast3D

# Control inputs [0..1] or [-1..1]
var steer_input: float = 0.0 # -1 left, +1 right
var throttle_input: float = 0.0
var front_brake_input: float = 0.0
var rear_brake_input: float = 0.0
var clutch_lever_input: float = 0.0 # 1.0 = pulled in, 0.0 = released

# Switchgear & view state
var left_indicator_on: bool = false
var right_indicator_on: bool = false
var headlight_high_beam: bool = false
var horn_pressed: bool = false

# Live dynamic state
var speed_mps: float = 0.0
var speed_kmh: float = 0.0
var forward_speed_mps: float = 0.0
var lean_angle_deg: float = 0.0
var target_lean_deg: float = 0.0
var steer_angle_deg: float = 0.0
var fork_compression: float = 0.0 # 0..1
var rear_compression: float = 0.0 # 0..1
var front_wheel_spin_rad: float = 0.0
var rear_wheel_spin_rad: float = 0.0
var front_grounded: bool = false
var rear_grounded: bool = false
var current_surface: String = "asphalt"
var road_grade_rad: float = 0.0

# Failure & coaching telemetry
var front_skid: bool = false
var rear_skid: bool = false
var periscoping_active: bool = false
var foot_down_active: bool = false
var tip_over_risk: float = 0.0
var has_crashed: bool = false

# Kick-start visual animation state
var kick_sweep_progress: float = 0.0
var _kick_sweep_timer: float = 0.0

var _prev_in_bite: bool = false
var _last_stall_emitted: String = ""
var _indicator_timer: float = 0.0
var indicator_blink_state: bool = false
var _last_speed_breaker_time: float = -10.0


func _ready() -> void:
	if config == null:
		config = BikeConfig.new()
	drivetrain = Drivetrain.new(config)
	mass = config.total_mass_kg
	can_sleep = false
	angular_damp = 2.5
	linear_damp = 0.05
	lock_rotation = false
	# Keep physics centered on contact stability; we manage roll/pitch smoothly
	axis_lock_angular_x = false
	axis_lock_angular_z = false

	_ensure_rays_and_collider()
	body_entered.connect(_on_body_entered)
	contact_monitor = true
	max_contacts_reported = 4


func _ensure_rays_and_collider() -> void:
	if get_node_or_null("BodyCollider") == null:
		var col := CollisionShape3D.new()
		col.name = "BodyCollider"
		var box := BoxShape3D.new()
		box.size = Vector3(0.46, 0.85, 1.55)
		col.shape = box
		col.position = Vector3(0.0, 0.62, 0.0)
		add_child(col)

	front_ray = get_node_or_null("FrontRay") as RayCast3D
	if front_ray == null:
		front_ray = RayCast3D.new()
		front_ray.name = "FrontRay"
		front_ray.position = Vector3(0.0, 0.45, -0.66)
		front_ray.target_position = Vector3(0.0, -0.58, 0.0)
		front_ray.enabled = true
		add_child(front_ray)

	rear_ray = get_node_or_null("RearRay") as RayCast3D
	if rear_ray == null:
		rear_ray = RayCast3D.new()
		rear_ray.name = "RearRay"
		rear_ray.position = Vector3(0.0, 0.45, 0.66)
		rear_ray.target_position = Vector3(0.0, -0.58, 0.0)
		rear_ray.enabled = true
		add_child(rear_ray)


func reset_bike(spawn_transform: Transform3D) -> void:
	global_transform = spawn_transform
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	lean_angle_deg = 0.0
	target_lean_deg = 0.0
	steer_angle_deg = 0.0
	front_skid = false
	rear_skid = false
	periscoping_active = false
	foot_down_active = false
	has_crashed = false
	tip_over_risk = 0.0
	drivetrain.reset()


func trigger_kick_start(swipe_velocity: float) -> Dictionary:
	_kick_sweep_timer = 0.35
	var res := drivetrain.attempt_kick_start(swipe_velocity, throttle_input)
	if res.get("lurch", false):
		var fwd := -global_transform.basis.z
		apply_central_impulse(fwd * 240.0)
		coach_feedback.emit("kick_in_gear", "Shifted in gear! Pull clutch or shift to Neutral (N) before kick-starting.")
		riding_fault.emit("kick_in_gear", {})
	elif not res.get("started", false):
		var reason := str(res.get("reason", ""))
		match reason:
			"ignition_off":
				coach_feedback.emit(reason, "Turn the Ignition Key ON first.")
			"kill_switch_off":
				coach_feedback.emit(reason, "Flip the red Engine Kill Switch to RUN.")
			"side_stand_in_gear":
				coach_feedback.emit(reason, "Retract the Side Stand before starting in gear.")
			"weak_kick":
				coach_feedback.emit(reason, "Kick faster! Swipe down briskly on the Kick Lever.")
			"cold_needs_throttle_blip":
				coach_feedback.emit(reason, "Cold engine—give 10% throttle while swiping the kick lever down!")
			"flooded_throttle":
				coach_feedback.emit(reason, "Too much throttle flooded the engine! Keep throttle closed or ~10%.")
	drivetrain_event.emit("kick_attempt", res)
	return res


func _physics_process(delta: float) -> void:
	if delta <= 0.0:
		return

	if _kick_sweep_timer > 0.0:
		_kick_sweep_timer = maxf(0.0, _kick_sweep_timer - delta)
		kick_sweep_progress = sin((1.0 - _kick_sweep_timer / 0.35) * PI)
	else:
		kick_sweep_progress = 0.0

	# Blinker relay timing (~1.4 Hz)
	if left_indicator_on or right_indicator_on:
		_indicator_timer += delta
		if _indicator_timer >= 0.38:
			_indicator_timer = 0.0
			indicator_blink_state = not indicator_blink_state
			drivetrain_event.emit("indicator_tick", {"on": indicator_blink_state})
	else:
		_indicator_timer = 0.0
		indicator_blink_state = false

	# Forward vector in Godot is -Z
	var fwd := -global_transform.basis.z
	var right := global_transform.basis.x
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z).normalized()
	if flat_fwd.length_squared() < 0.001:
		flat_fwd = Vector3.FORWARD
	var flat_right := Vector3(right.x, 0.0, right.z).normalized()

	forward_speed_mps = linear_velocity.dot(fwd)
	speed_mps = absf(forward_speed_mps)
	speed_kmh = speed_mps * 3.6
	road_grade_rad = asin(clampf(fwd.y, -0.6, 0.6))

	# Grounded suspension rays & surface detection
	front_ray.force_raycast_update()
	rear_ray.force_raycast_update()
	front_grounded = front_ray.is_colliding()
	rear_grounded = rear_ray.is_colliding()

	current_surface = _detect_surface()
	var surface_grip := _get_surface_grip(current_surface)

	# Suspension spring-damper forces
	var rest_len := 0.50
	var k_spring := 9800.0
	var c_damp := 780.0
	if front_grounded:
		var dist_f := front_ray.global_position.distance_to(front_ray.get_collision_point())
		var comp_f := clampf((rest_len - dist_f) / 0.18, 0.0, 1.0)
		fork_compression = lerpf(fork_compression, comp_f, 12.0 * delta)
		var up_f := clampf(rest_len - dist_f, 0.0, 0.25) * k_spring
		var vel_y_f := linear_velocity.y
		apply_force(Vector3.UP * maxf(0.0, up_f - vel_y_f * c_damp), front_ray.global_position - global_position)
	else:
		fork_compression = lerpf(fork_compression, 0.0, 8.0 * delta)

	if rear_grounded:
		var dist_r := rear_ray.global_position.distance_to(rear_ray.get_collision_point())
		var comp_r := clampf((rest_len - dist_r) / 0.18, 0.0, 1.0)
		rear_compression = lerpf(rear_compression, comp_r, 12.0 * delta)
		var up_r := clampf(rest_len - dist_r, 0.0, 0.25) * k_spring
		var vel_y_r := linear_velocity.y
		apply_force(Vector3.UP * maxf(0.0, up_r - vel_y_r * c_damp), rear_ray.global_position - global_position)
	else:
		rear_compression = lerpf(rear_compression, 0.0, 8.0 * delta)

	# Update drivetrain
	drivetrain.set_clutch_lever(clutch_lever_input)
	var is_braking := (front_brake_input > 0.12 or rear_brake_input > 0.12)
	var rear_wheel_ang := forward_speed_mps / config.wheel_radius_m
	drivetrain.step(delta, throttle_input, rear_wheel_ang, speed_mps, is_braking, road_grade_rad)

	# Emit biting point & stall events
	if drivetrain.in_biting_zone and not _prev_in_bite:
		drivetrain_event.emit("entered_biting_zone", {"gear": drivetrain.get_gear_label()})
	_prev_in_bite = drivetrain.in_biting_zone

	if drivetrain.last_lurch_impulse > 0.0 and rear_grounded:
		apply_central_impulse(flat_fwd * drivetrain.last_lurch_impulse * 65.0)

	if not drivetrain.engine_running and not drivetrain.last_stall_reason.is_empty():
		if _last_stall_emitted != drivetrain.last_stall_reason:
			_last_stall_emitted = drivetrain.last_stall_reason
			_emit_stall_coaching(drivetrain.last_stall_reason)
	elif drivetrain.engine_running:
		_last_stall_emitted = ""

	# Drive force on rear wheel
	if rear_grounded and drivetrain.output_wheel_torque_nm != 0.0:
		var drive_force_n := drivetrain.output_wheel_torque_nm / config.wheel_radius_m
		var max_traction_n := mass * 9.81 * 0.65 * surface_grip
		drive_force_n = clampf(drive_force_n, -max_traction_n * 0.5, max_traction_n)
		apply_central_force(flat_fwd * drive_force_n)

	# Split Front (70% dynamic weight) & Rear (30% unloaded) braking physics
	front_skid = false
	rear_skid = false
	periscoping_active = false

	var abs_lean := absf(lean_angle_deg)
	var brake_force_total := 0.0
	if front_grounded and front_brake_input > 0.02:
		var f_avail := config.max_front_brake_n * front_brake_input * surface_grip
		# Fork dive visual cue
		fork_compression = clampf(fork_compression + front_brake_input * 0.45, 0.0, 1.0)
		# Periscoping: heavy front brake mid-lean tries to stand bike upright & run wide!
		if abs_lean > config.periscope_lean_deg and front_brake_input > config.periscope_brake_threshold and speed_kmh > 16.0:
			periscoping_active = true
			coach_feedback.emit("mid_turn_front_brake", "Don't grab front brake mid-turn! Brake BEFORE the corner.")
			riding_fault.emit("mid_turn_front_brake_grab", {"lean": abs_lean})
		# Front washout check
		var wash_thresh := config.front_washout_brake_threshold * (0.72 if current_surface in ["gravel", "wet"] else 1.0)
		if abs_lean > config.front_washout_lean_deg and front_brake_input > wash_thresh and speed_kmh > 14.0:
			front_skid = true
			f_avail *= 0.45
			riding_fault.emit("front_wheel_washout", {"surface": current_surface})
			coach_feedback.emit("front_washout", "Front tire washed out! Ease off front brake while leaned.")
		brake_force_total += f_avail

	if rear_grounded and rear_brake_input > 0.02:
		var r_unload := clampf(1.0 - front_brake_input * 0.48, 0.35, 1.0)
		var r_avail := config.max_rear_brake_n * rear_brake_input * surface_grip * r_unload
		if (rear_brake_input > 0.80 and front_brake_input > 0.55) or (rear_brake_input > 0.85 and current_surface in ["gravel", "wet"]):
			if speed_kmh > 12.0:
				rear_skid = true
				r_avail *= 0.65
		brake_force_total += r_avail

	# Apply longitudinal braking opposite velocity (or hold bike stationary on slope!)
	if brake_force_total > 0.0 and (front_grounded or rear_grounded):
		if speed_mps > 0.18:
			var move_dir := -signf(forward_speed_mps)
			apply_central_force(flat_fwd * move_dir * brake_force_total)
		else:
			# Static friction hill-hold when brakes applied at near-zero speed
			var slope_pull_n := mass * 9.81 * sin(road_grade_rad)
			if brake_force_total >= absf(slope_pull_n):
				linear_velocity.x *= 0.65
				linear_velocity.z *= 0.65

	# Aerodynamic + rolling drag
	var aero_n := 0.38 * speed_mps * speed_mps + 18.0 * signf(forward_speed_mps)
	if speed_mps > 0.05:
		apply_central_force(-flat_fwd * aero_n)

	# Steering, Low-Speed Rear-Brake Drag Balance, Cornering Lean & Tip-Over Physics
	_update_steering_and_lean(delta, flat_fwd, flat_right, surface_grip)

	# Lateral tire grip (prevent sideways ice-skating, allow controlled rear slip if rear_skid)
	if front_grounded or rear_grounded:
		var lat_vel := linear_velocity.dot(flat_right)
		var lat_grip := 11.0 * surface_grip
		if front_skid:
			lat_grip *= 0.32
		elif rear_skid:
			lat_grip *= 0.62
		apply_central_force(-flat_right * lat_vel * mass * lat_grip * delta * 18.0)

	# Wheel visual spin
	front_wheel_spin_rad += (forward_speed_mps / config.wheel_radius_m) * delta * (0.1 if front_skid else 1.0)
	rear_wheel_spin_rad += (forward_speed_mps / config.wheel_radius_m) * delta * (0.2 if rear_skid else 1.0)


func _update_steering_and_lean(delta: float, _flat_fwd: Vector3, _flat_right: Vector3, surface_grip: float) -> void:
	# Low speed (<18 km/h): wide handlebar turn; High speed (>=18 km/h): lean-driven cornering
	var low_speed_blend := 1.0 - clampf((speed_kmh - 8.0) / 14.0, 0.0, 1.0)
	var max_bar_deg := lerpf(7.5, 32.0, low_speed_blend)
	var desired_bar_deg := steer_input * max_bar_deg
	steer_angle_deg = lerpf(steer_angle_deg, desired_bar_deg, 9.0 * delta)

	# Rear-brake drag stability bonus at low speeds (< 18 km/h)
	var rear_drag_stable := (speed_kmh < 18.0 and rear_brake_input > 0.08 and rear_brake_input < 0.60 and drivetrain.in_biting_zone)

	# Target lean angle proportional to speed & steer input
	var speed_lean_factor := clampf((speed_kmh - 4.0) / 30.0, 0.0, 1.0)
	target_lean_deg = steer_input * config.max_lean_deg * speed_lean_factor * (0.75 if rear_drag_stable else 1.0)
	if periscoping_active:
		# Periscoping stands the bike upright, forcing a wider arc!
		target_lean_deg *= 0.35

	# Stopping with handlebars turned -> beginner tip-over torque!
	foot_down_active = false
	tip_over_risk = 0.0
	if speed_kmh < 2.2 and (front_grounded or rear_grounded):
		if absf(steer_angle_deg) > 12.0:
			tip_over_risk = clampf((absf(steer_angle_deg) - 12.0) / 18.0, 0.0, 1.0)
			target_lean_deg += signf(steer_angle_deg) * tip_over_risk * 18.0
			if tip_over_risk > 0.45:
				foot_down_active = true
				coach_feedback.emit("stopped_bars_turned", "Straighten your handlebars right before stopping so the bike doesn't tip!")
				riding_fault.emit("stopped_with_bars_turned", {"steer_deg": steer_angle_deg})
		elif absf(lean_angle_deg) > 4.0:
			foot_down_active = true

	lean_angle_deg = lerpf(lean_angle_deg, target_lean_deg, 6.5 * delta)

	# Compute yaw turn rate from handlebar angle (low speed) + lean physics (high speed)
	var yaw_rate := 0.0
	if absf(forward_speed_mps) > 0.25:
		var wheelbase_turn := (forward_speed_mps / config.wheelbase_m) * tan(deg_to_rad(-steer_angle_deg)) * low_speed_blend
		var lean_turn := (9.81 * tan(deg_to_rad(-lean_angle_deg)) / maxf(speed_mps, 3.0)) * (1.0 - low_speed_blend)
		if periscoping_active:
			lean_turn *= 0.42
		yaw_rate = (wheelbase_turn + lean_turn) * clampf(surface_grip, 0.45, 1.0)

	# Apply clean orientation (preserve yaw, apply lean roll & slight suspension pitch)
	var current_euler := rotation
	var new_yaw := current_euler.y + yaw_rate * delta
	var visual_pitch := clampf((rear_compression - fork_compression) * 0.14, -0.14, 0.14)
	# Keep road slope pitch when grounded
	var target_basis := Basis.from_euler(Vector3(visual_pitch + road_grade_rad * 0.35, new_yaw, deg_to_rad(-lean_angle_deg)))
	global_transform.basis = global_transform.basis.slerp(target_basis, clampf(14.0 * delta, 0.0, 1.0)).orthonormalized()
	angular_velocity = Vector3.ZERO


func _emit_stall_coaching(reason: String) -> void:
	drivetrain_event.emit("stalled", {"reason": reason, "gear": drivetrain.get_gear_label()})
	riding_fault.emit("stall_" + reason, {"gear": drivetrain.current_gear})
	match reason:
		"braked_without_clutch":
			coach_feedback.emit(reason, "Stalled! Pull the Clutch BEFORE coming to a stop in gear.")
		"high_gear_launch":
			coach_feedback.emit(reason, "Stalled in %s gear! After stopping, downshift to 1st before releasing clutch." % drivetrain.get_gear_label())
		"clutch_dump":
			coach_feedback.emit(reason, "Clutch released too fast! Pause inside the green Biting Zone and add gentle throttle.")
		"side_stand_in_gear":
			coach_feedback.emit(reason, "Engine cut off: retract the Side Stand before shifting into gear.")
		_:
			coach_feedback.emit(reason, "Engine stalled! Pull clutch, ease through the Biting Zone with 15% throttle.")


func _detect_surface() -> String:
	var collider: Object = null
	if rear_ray.is_colliding():
		collider = rear_ray.get_collider()
	elif front_ray.is_colliding():
		collider = front_ray.get_collider()
	if collider is Node:
		var node := collider as Node
		if node.is_in_group("surface_speed_breaker"):
			var now := Time.get_ticks_msec() * 0.001
			if now - _last_speed_breaker_time > 0.45 and speed_kmh > 8.0:
				_last_speed_breaker_time = now
				apply_central_impulse(Vector3.UP * clampf(speed_kmh * 7.5, 40.0, 260.0))
				drivetrain_event.emit("speed_breaker_hit", {"speed_kmh": speed_kmh})
				if speed_kmh > 26.0:
					coach_feedback.emit("speed_breaker_fast", "Too fast over speed-breaker! Slow down & use half-clutch.")
			return "speed_breaker"
		if node.is_in_group("surface_gravel"):
			return "gravel"
		if node.is_in_group("surface_wet"):
			return "wet"
		if node.is_in_group("surface_pothole"):
			if speed_kmh > 22.0:
				drivetrain_event.emit("pothole_hit", {"speed_kmh": speed_kmh})
			return "gravel"
	return "asphalt"


func _get_surface_grip(surface: String) -> float:
	match surface:
		"gravel":
			return 0.62
		"wet":
			return 0.70
		"speed_breaker":
			return 0.85
		_:
			return 1.0


func _on_body_entered(body: Node) -> void:
	if body.is_in_group("traffic_vehicle") or body.is_in_group("gali_hazard") or body.is_in_group("world_obstacle"):
		if speed_kmh > 10.0:
			has_crashed = true
			riding_fault.emit("collision", {"target": body.name, "speed_kmh": speed_kmh})
			coach_feedback.emit("collision", "Collision at %.0f km/h! Maintain safe clearance & use horn before blind spots." % speed_kmh)
			drivetrain_event.emit("collision", {"speed_kmh": speed_kmh})
