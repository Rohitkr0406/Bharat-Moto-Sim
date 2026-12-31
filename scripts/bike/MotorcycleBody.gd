class_name MotorcycleBody
extends RigidBody3D

## Realistic commuter motorcycle RigidBody3D with dual-raycast suspension,
## drivetrain/clutch integration, cornering dynamics, braking weight transfer,
## periscoping, washout skids, and beginner tip-over physics.

signal drivetrain_event(event_name: String, payload: Dictionary)
signal coach_feedback(code: String, message: String)
signal riding_fault(fault_code: String, details: Dictionary)

@export var config: BikeConfig

var use_native := false:
	set(value):
		use_native = value
		if drivetrain != null:
			drivetrain.use_native = value
var drivetrain: RideTransmission
var front_ray: RayCast3D
var rear_ray: RayCast3D

# Control inputs [0..1] or [-1..1]
var steer_input: float = 0.0 # -1 left, +1 right
var throttle_input: float = 0.0
var front_brake_input: float = 0.0
var rear_brake_input: float = 0.0
var clutch_lever_input: float = 0.0 # 1.0 = pulled in, 0.0 = released
var reverse_walk_input: bool = false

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
var walking_backward: bool = false
var walk_step_phase: float = 0.0
var tip_over_risk: float = 0.0
var has_crashed: bool = false
var pre_turn_speed_warning: bool = false
var rear_drag_stability_active: bool = false
var hill_hold_active: bool = false
var peg_scrape_active: bool = false

# Kick-start visual animation state
var kick_sweep_progress: float = 0.0
var _kick_sweep_timer: float = 0.0

var _prev_in_bite: bool = false
var _last_stall_emitted: String = ""
var _indicator_timer: float = 0.0
var indicator_blink_state: bool = false
var _last_speed_breaker_time: float = -10.0
var _sim_time: float = 0.0
var _feedback_cooldowns: Dictionary = {}
var _last_chirp_count: int = 0
var _chirp_skid_timer: float = 0.0
var _gravel_spin_timer: float = 0.0
var _prev_throttle_input: float = 0.0
var _was_shift_grind: bool = false
var _last_shift_grind_count: int = 0
var _last_collision_time: float = -10.0
var _impact_timer: float = 0.0
var _impact_yaw_vel: float = 0.0
var _last_safe_transform: Transform3D = Transform3D.IDENTITY
var _has_safe_transform: bool = false


func _init(native := false) -> void:
	use_native = native
	_ensure_drivetrain()


func _ensure_drivetrain() -> void:
	if config == null:
		config = BikeConfig.new()
	if drivetrain == null or drivetrain.config != config:
		drivetrain = RideTransmission.create(config) if use_native else Drivetrain.new(config)
		drivetrain.use_native = use_native


func _get_world_basis() -> Basis:
	return global_transform.basis if is_inside_tree() else transform.basis


func _apply_central_force_safe(force: Vector3) -> void:
	if is_inside_tree():
		apply_central_force(force)


func _apply_central_impulse_safe(impulse: Vector3) -> void:
	if is_inside_tree():
		apply_central_impulse(impulse)


func _emit_throttled_feedback(code: String, message: String, fault_code: String = "", fault_details: Dictionary = {}, cooldown_s: float = 2.0) -> void:
	var last_t: float = float(_feedback_cooldowns.get(code, -100.0))
	if _sim_time - last_t < cooldown_s:
		return
	_feedback_cooldowns[code] = _sim_time
	coach_feedback.emit(code, message)
	if not fault_code.is_empty():
		riding_fault.emit(fault_code, fault_details)


func _ready() -> void:
	_ensure_drivetrain()
	mass = config.total_mass_kg
	can_sleep = false
	angular_damp = 2.5
	linear_damp = 0.05
	lock_rotation = false
	# Keep physics centered on contact stability; we manage roll/pitch smoothly
	axis_lock_angular_x = false
	axis_lock_angular_z = false

	_ensure_rays_and_collider()
	collision_mask = 1 | 2 | 4
	if not body_entered.is_connected(_on_body_entered):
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
		front_ray.position = Vector3(0.0, 0.50, -0.66)
		front_ray.target_position = Vector3(0.0, -0.64, 0.0)
		front_ray.enabled = true
		add_child(front_ray)

	rear_ray = get_node_or_null("RearRay") as RayCast3D
	if rear_ray == null:
		rear_ray = RayCast3D.new()
		rear_ray.name = "RearRay"
		rear_ray.position = Vector3(0.0, 0.50, 0.66)
		rear_ray.target_position = Vector3(0.0, -0.64, 0.0)
		rear_ray.enabled = true
		add_child(rear_ray)


func reset_bike(spawn_transform: Transform3D) -> void:
	_ensure_drivetrain()
	if is_inside_tree():
		global_transform = spawn_transform
	else:
		transform = spawn_transform
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	lean_angle_deg = 0.0
	target_lean_deg = 0.0
	steer_angle_deg = 0.0
	fork_compression = 0.0
	rear_compression = 0.0
	front_skid = false
	rear_skid = false
	periscoping_active = false
	foot_down_active = false
	walking_backward = false
	walk_step_phase = 0.0
	reverse_walk_input = false
	has_crashed = false
	tip_over_risk = 0.0
	pre_turn_speed_warning = false
	rear_drag_stability_active = false
	hill_hold_active = false
	peg_scrape_active = false
	_sim_time = 0.0
	_last_speed_breaker_time = -10.0
	_feedback_cooldowns.clear()
	_last_stall_emitted = ""
	_last_chirp_count = 0
	_chirp_skid_timer = 0.0
	_gravel_spin_timer = 0.0
	_prev_throttle_input = 0.0
	_was_shift_grind = false
	_last_shift_grind_count = 0
	_last_collision_time = -10.0
	_impact_timer = 0.0
	_impact_yaw_vel = 0.0
	_last_safe_transform = spawn_transform
	_has_safe_transform = true
	road_grade_rad = asin(clampf((-spawn_transform.basis.z).y, -0.6, 0.6))
	drivetrain.reset()


func trigger_kick_start(swipe_velocity: float) -> Dictionary:
	_ensure_drivetrain()
	_kick_sweep_timer = 0.35
	var res := drivetrain.attempt_kick_start(swipe_velocity, throttle_input)
	if res.get("lurch", false):
		var fwd := -_get_world_basis().z
		_apply_central_impulse_safe(fwd * 240.0)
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

	_sim_time += delta
	_chirp_skid_timer = maxf(0.0, _chirp_skid_timer - delta)
	_gravel_spin_timer = maxf(0.0, _gravel_spin_timer - delta)
	_impact_timer = maxf(0.0, _impact_timer - delta)
	if _impact_timer <= 0.0:
		_impact_yaw_vel = 0.0
	_ensure_drivetrain()
	if front_ray == null or rear_ray == null:
		_ensure_rays_and_collider()

	var in_tree := is_inside_tree()
	# E1: Auto-respawn if bike falls off road/world into the void
	if in_tree and global_position.y < -2.5 and _has_safe_transform:
		global_transform = _last_safe_transform
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		lean_angle_deg = 0.0
		target_lean_deg = 0.0
		steer_angle_deg = 0.0
		front_skid = false
		rear_skid = false
		periscoping_active = false
		_emit_throttled_feedback("out_of_bounds_respawn", "Left road boundary! Respawned at last safe position.", "off_road_fall", {}, 2.0)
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
	var world_basis := _get_world_basis()
	var fwd := -world_basis.z
	var right := world_basis.x
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z)
	if flat_fwd.length_squared() < 0.001:
		flat_fwd = Vector3.FORWARD
	else:
		flat_fwd = flat_fwd.normalized()
	var flat_right := Vector3(right.x, 0.0, right.z)
	if flat_right.length_squared() < 0.001:
		flat_right = Vector3.RIGHT
	else:
		flat_right = flat_right.normalized()

	# Grounded suspension rays & surface detection (when inside scene tree)
	if in_tree:
		front_ray.force_raycast_update()
		rear_ray.force_raycast_update()
		front_grounded = front_ray.is_colliding()
		rear_grounded = rear_ray.is_colliding()
	var grounded_any := front_grounded or rear_grounded

	# Compute true road grade from ground contact normal so slope angle never decays
	var ground_normal := Vector3.UP
	var slope_fwd: Vector3
	if use_native:
		var normals := Vector3.ZERO
		if in_tree and front_grounded and front_ray.is_colliding():
			normals += front_ray.get_collision_normal()
		if in_tree and rear_grounded and rear_ray.is_colliding():
			normals += rear_ray.get_collision_normal()
		var contact := Chassis.contact(normals, grounded_any, flat_fwd, fwd, linear_velocity, road_grade_rad, delta)
		ground_normal = Vector3(contact[0], contact[1], contact[2])
		slope_fwd = Vector3(contact[3], contact[4], contact[5])
		road_grade_rad = contact[6]
		forward_speed_mps = contact[7]
	else:
		if grounded_any:
			var normal_sum := Vector3.ZERO
			if in_tree and front_grounded and front_ray.is_colliding():
				normal_sum += front_ray.get_collision_normal()
			if in_tree and rear_grounded and rear_ray.is_colliding():
				normal_sum += rear_ray.get_collision_normal()
			if normal_sum.length_squared() > 0.001:
				ground_normal = normal_sum.normalized()
				road_grade_rad = asin(clampf(-ground_normal.dot(flat_fwd), -0.6, 0.6))
			else:
				road_grade_rad = asin(clampf(fwd.y, -0.6, 0.6))
		else:
			road_grade_rad = lerpf(road_grade_rad, 0.0, clampf(1.5 * delta, 0.0, 1.0))

		slope_fwd = (flat_fwd - ground_normal * flat_fwd.dot(ground_normal))
		if slope_fwd.length_squared() > 0.001:
			slope_fwd = slope_fwd.normalized()
		else:
			slope_fwd = flat_fwd

		forward_speed_mps = linear_velocity.dot(slope_fwd if grounded_any else fwd)
	speed_mps = absf(forward_speed_mps)
	speed_kmh = speed_mps * 3.6

	current_surface = _detect_surface() if in_tree else current_surface
	var surface_grip := _get_surface_grip(current_surface)

	# Record last safe grounded upright transform for out-of-bounds recovery (E1)
	if in_tree and front_grounded and rear_grounded and global_position.y > -1.0 and absf(lean_angle_deg) < 28.0 and not has_crashed:
		_last_safe_transform = Transform3D(Basis(Vector3.UP, world_basis.get_euler().y), global_position + Vector3(0.0, 0.12, 0.0))
		_has_safe_transform = true

	# P3: Suspension spring-damper forces along ground_normal (so tires sit flush at y=0 and ramps support cleanly)
	var rest_len := 0.58
	var k_spring := 14500.0
	var c_damp := 950.0
	var front_susp_comp := 0.0
	var susp_force_n := 0.0
	var ray_collided := false
	var vel_n := linear_velocity.dot(ground_normal)
	if use_native:
		var front_dist := front_ray.global_position.distance_to(front_ray.get_collision_point()) if in_tree and front_grounded else -1.0
		var rear_dist := rear_ray.global_position.distance_to(rear_ray.get_collision_point()) if in_tree and rear_grounded else -1.0
		ray_collided = front_dist >= 0.0 or rear_dist >= 0.0
		var springs := Chassis.springs(front_dist, rear_dist, vel_n, rear_compression, delta)
		front_susp_comp = springs[0]
		rear_compression = springs[1]
		susp_force_n = springs[2]
	else:
		if front_grounded and in_tree and front_ray.is_colliding():
			ray_collided = true
			var dist_f := front_ray.global_position.distance_to(front_ray.get_collision_point())
			front_susp_comp = clampf((rest_len - dist_f) / 0.18, 0.0, 1.0)
			var up_f := clampf(rest_len - dist_f, 0.0, 0.25) * k_spring
			susp_force_n += maxf(0.0, up_f - vel_n * c_damp)

		if rear_grounded and in_tree and rear_ray.is_colliding():
			ray_collided = true
			var dist_r := rear_ray.global_position.distance_to(rear_ray.get_collision_point())
			var comp_r := clampf((rest_len - dist_r) / 0.18, 0.0, 1.0)
			rear_compression = lerpf(rear_compression, comp_r, clampf(12.0 * delta, 0.0, 1.0))
			var up_r := clampf(rest_len - dist_r, 0.0, 0.25) * k_spring
			susp_force_n += maxf(0.0, up_r - vel_n * c_damp)
		else:
			rear_compression = lerpf(rear_compression, 0.0, clampf(8.0 * delta, 0.0, 1.0))

	if susp_force_n > 0.0:
		_apply_central_force_safe(ground_normal * susp_force_n)

	# Update drivetrain
	drivetrain.use_native = use_native
	drivetrain.set_clutch_lever(clutch_lever_input)
	var is_braking := (front_brake_input > 0.12 or rear_brake_input > 0.12)
	var rear_wheel_ang := forward_speed_mps / config.wheel_radius_m
	drivetrain.step(delta, throttle_input, rear_wheel_ang, speed_mps, is_braking, road_grade_rad)

	# Emit biting point & stall events
	if drivetrain.in_biting_zone and not _prev_in_bite:
		drivetrain_event.emit("entered_biting_zone", {"gear": drivetrain.get_gear_label()})
	_prev_in_bite = drivetrain.in_biting_zone

	if drivetrain.last_lurch_impulse > 0.0 and rear_grounded:
		_apply_central_impulse_safe(slope_fwd * drivetrain.last_lurch_impulse * 65.0)

	if drivetrain.rev_mismatch_chirp_count > _last_chirp_count:
		_last_chirp_count = drivetrain.rev_mismatch_chirp_count
		if rear_grounded:
			_chirp_skid_timer = 0.18
		drivetrain_event.emit("rev_mismatch_chirp", {
			"gear": drivetrain.get_gear_label(),
			"rpm_gap": drivetrain.last_rev_mismatch_rpm_gap,
		})
		_emit_throttled_feedback(
			"rev_mismatch_chirp",
			"Rear tire chirped on downshift! Blip throttle or ease through the Biting Zone.",
			"",
			{},
			1.8
		)

	# Forward gear shift grind without clutch (P4)
	var new_grind_count := drivetrain.shift_grind_count > _last_shift_grind_count
	var grind_event := drivetrain.last_event == "shift_grind_no_clutch"
	if new_grind_count or (grind_event and not _was_shift_grind):
		_last_shift_grind_count = drivetrain.shift_grind_count
		_was_shift_grind = grind_event
		drivetrain_event.emit("shift_grind_no_clutch", {"gear": drivetrain.get_gear_label()})
		_emit_throttled_feedback(
			"shift_grind_no_clutch",
			"Pull the Clutch lever before shifting gears!",
			"shift_without_clutch",
			{"gear": drivetrain.current_gear},
			1.2
		)
	elif not grind_event:
		_was_shift_grind = false

	if not drivetrain.engine_running and not drivetrain.last_stall_reason.is_empty():
		if _last_stall_emitted != drivetrain.last_stall_reason:
			_last_stall_emitted = drivetrain.last_stall_reason
			_emit_stall_coaching(drivetrain.last_stall_reason)
	elif drivetrain.engine_running:
		_last_stall_emitted = ""

	# Drive force on rear wheel (tangential along slope) + gravel heavy-throttle wheelspin (P8)
	var drive_force_n := 0.0
	var throttle_rate := (throttle_input - _prev_throttle_input) / maxf(delta, 0.001)
	_prev_throttle_input = throttle_input
	if use_native:
		var abs_lean := absf(lean_angle_deg)
		var wheels := Chassis.wheels(PackedFloat64Array([delta, drivetrain.output_wheel_torque_nm, mass,
			surface_grip, throttle_rate, throttle_input, drivetrain.clutch_engagement, speed_kmh, _gravel_spin_timer,
			front_brake_input, rear_brake_input, abs_lean, road_grade_rad, front_susp_comp, fork_compression]),
			PackedFloat64Array([config.wheel_radius_m, config.max_front_brake_n, config.max_rear_brake_n,
				config.periscope_lean_deg, config.periscope_brake_threshold, config.front_washout_lean_deg,
				config.front_washout_brake_threshold]), front_grounded, rear_grounded, current_surface == "gravel",
			current_surface == "wet", drivetrain.engine_running and drivetrain.current_gear != 0, _chirp_skid_timer > 0.0)
		var flags := int(wheels[3])
		if flags & 1:
			_gravel_spin_timer = 0.28
			_emit_throttled_feedback("gravel_wheelspin", "Rear tire spinning on gravel! Roll on throttle smoothly.", "", {}, 2.0)
		front_skid = bool(flags & 12)
		rear_skid = bool(flags & 16)
		periscoping_active = bool(flags & 2)
		fork_compression = wheels[2]
		if periscoping_active:
			_emit_throttled_feedback(
				"mid_turn_front_brake",
				"Don't grab front brake mid-turn! Brake BEFORE the corner.",
				"mid_turn_front_brake_grab",
				{"lean": abs_lean},
				2.2
			)
		if flags & 4:
			_emit_throttled_feedback(
				"front_washout",
				"Front tire washed out! Ease off front brake while leaned.",
				"front_wheel_washout",
				{"surface": current_surface, "lean": abs_lean},
				2.2
			)
		elif flags & 8:
			_emit_throttled_feedback(
				"front_lockup_slippery",
				"Front wheel locked on %s! Modulate front brake gently." % current_surface,
				"front_wheel_lockup",
				{"surface": current_surface, "lean": abs_lean},
				2.2
			)
		var longitudinal := Chassis.longitudinal(PackedFloat64Array([delta, mass, road_grade_rad,
			forward_speed_mps, linear_velocity.dot(slope_fwd), wheels[0], wheels[1], front_brake_input,
			rear_brake_input, walk_step_phase]), reverse_walk_input, grounded_any, ray_collided)
		var mode := int(longitudinal[3])
		walking_backward = bool(mode & 1)
		hill_hold_active = bool(mode & 4)
		if walking_backward:
			walk_step_phase = longitudinal[2]
			forward_speed_mps = longitudinal[1]
			speed_mps = absf(forward_speed_mps)
			speed_kmh = speed_mps * 3.6
			var horizontal := slope_fwd * forward_speed_mps
			linear_velocity.x = horizontal.x
			linear_velocity.z = horizontal.z
		if longitudinal[0] != 0.0:
			_apply_central_force_safe((slope_fwd if grounded_any else flat_fwd) * longitudinal[0])
		if mode & 2:
			linear_velocity.x = 0.0
			linear_velocity.z = 0.0
		if mode & 8:
			_emit_throttled_feedback(
				"slope_rollback",
				"Rolling back on slope! Hold Rear Brake until clutch reaches the Biting Zone.",
				"",
				{},
				2.5
			)
	else:
		if rear_grounded and drivetrain.output_wheel_torque_nm != 0.0:
			drive_force_n = drivetrain.output_wheel_torque_nm / config.wheel_radius_m
			var max_traction_n := mass * 9.81 * 0.68 * surface_grip
			var gravel_dump := current_surface == "gravel" and drivetrain.engine_running and drivetrain.current_gear != 0 and (
				(throttle_rate > 2.2 and throttle_input > 0.72 and drivetrain.clutch_engagement > 0.45)
				or (throttle_input > 0.82 and drive_force_n > max_traction_n * 0.82 and speed_kmh < 32.0)
			)
			if gravel_dump:
				_gravel_spin_timer = 0.28
				_emit_throttled_feedback("gravel_wheelspin", "Rear tire spinning on gravel! Roll on throttle smoothly.", "", {}, 2.0)
			if _gravel_spin_timer > 0.0 and current_surface == "gravel":
				drive_force_n = clampf(drive_force_n * 0.68, -max_traction_n * 0.5, max_traction_n * 0.75)
			else:
				drive_force_n = clampf(drive_force_n, -max_traction_n * 0.5, max_traction_n)

		# Split Front (70% dynamic weight) & Rear (30% unloaded) braking physics
		front_skid = false
		rear_skid = (_chirp_skid_timer > 0.0) or (_gravel_spin_timer > 0.0 and current_surface == "gravel")
		periscoping_active = false
		hill_hold_active = false

		var abs_lean := absf(lean_angle_deg)
		var brake_force_total := 0.0
		var brake_dive := 0.0
		if front_grounded and front_brake_input > 0.02:
			var f_avail := config.max_front_brake_n * front_brake_input * surface_grip
			# Smooth non-ratcheting fork dive cue proportional to brake pressure
			brake_dive = front_brake_input * 0.52 * clampf(speed_kmh / 10.0, 0.45, 1.0)
			# Periscoping: heavy front brake mid-lean stands bike upright & runs wide
			if abs_lean > config.periscope_lean_deg and front_brake_input > config.periscope_brake_threshold and speed_kmh > 16.0:
				periscoping_active = true
				_emit_throttled_feedback(
					"mid_turn_front_brake",
					"Don't grab front brake mid-turn! Brake BEFORE the corner.",
					"mid_turn_front_brake_grab",
					{"lean": abs_lean},
					2.2
				)
			# Front washout (leaned) or upright front-brake lockup on gravel/wet (P5)
			var lean_grip_penalty := clampf((abs_lean - config.front_washout_lean_deg) / 28.0, 0.0, 1.0) * 0.25
			var wash_thresh := config.front_washout_brake_threshold * (1.0 - lean_grip_penalty) * (0.72 if current_surface in ["gravel", "wet"] else 1.0)
			var lean_washout := abs_lean > config.front_washout_lean_deg and front_brake_input > wash_thresh and speed_kmh > 14.0
			var upright_slippery_lockup := (current_surface in ["gravel", "wet"]) and front_brake_input > 0.78 and speed_kmh > 12.0
			if lean_washout or upright_slippery_lockup:
				front_skid = true
				f_avail *= 0.42
				if lean_washout:
					_emit_throttled_feedback(
						"front_washout",
						"Front tire washed out! Ease off front brake while leaned.",
						"front_wheel_washout",
						{"surface": current_surface, "lean": abs_lean},
						2.2
					)
				else:
					_emit_throttled_feedback(
						"front_lockup_slippery",
						"Front wheel locked on %s! Modulate front brake gently." % current_surface,
						"front_wheel_lockup",
						{"surface": current_surface, "lean": abs_lean},
						2.2
					)
			brake_force_total += f_avail

		if front_grounded:
			var target_fork := clampf(front_susp_comp + brake_dive, 0.0, 1.0)
			fork_compression = lerpf(fork_compression, target_fork, clampf(26.0 * delta, 0.0, 1.0))
		else:
			fork_compression = lerpf(fork_compression, 0.0, clampf(8.0 * delta, 0.0, 1.0))

		if rear_grounded and rear_brake_input > 0.02:
			var r_unload := clampf(1.0 - front_brake_input * 0.48, 0.35, 1.0)
			var uphill_rear_bonus := 1.0 + clampf(sin(road_grade_rad) * 0.70, 0.0, 0.15) if front_brake_input < 0.15 else 1.0
			var r_avail := config.max_rear_brake_n * rear_brake_input * surface_grip * r_unload * uphill_rear_bonus
			if (rear_brake_input > 0.80 and front_brake_input > 0.55) or (rear_brake_input > 0.85 and current_surface in ["gravel", "wet"]):
				if speed_kmh > 12.0:
					rear_skid = true
					r_avail *= 0.65
			brake_force_total += r_avail

		# Unified longitudinal solver: Drive + Slope Rollback Gravity + Aero/Rolling Drag + Braking / Hill-Hold
		walking_backward = false
		var can_foot_walk := (
			reverse_walk_input
			and grounded_any
			and speed_kmh < 5.5
			and front_brake_input < 0.35
			and rear_brake_input < 0.35
		)
		var aero_drag_n := ((0.38 * speed_mps * speed_mps + 18.0) * signf(forward_speed_mps)) if speed_mps > 0.05 else 0.0
		if can_foot_walk:
			# Rider slowly walks the bike backward with feet (works stalled, engine off, in gear, or crashed)
			walking_backward = true
			walk_step_phase += delta * 5.2
			var stride_pulse := 0.72 + 0.28 * absf(sin(walk_step_phase))
			var target_rev_mps := -0.82 * stride_pulse
			var cur_fwd_v := linear_velocity.dot(slope_fwd)
			var next_fwd_v := lerpf(cur_fwd_v, target_rev_mps, clampf(8.5 * delta, 0.0, 1.0))
			var v_horiz := slope_fwd * next_fwd_v
			linear_velocity.x = v_horiz.x
			linear_velocity.z = v_horiz.z
			if ray_collided and absf(sin(road_grade_rad)) > 0.01:
				_apply_central_force_safe(slope_fwd * (mass * 9.81 * sin(road_grade_rad)))
			forward_speed_mps = next_fwd_v
			speed_mps = absf(forward_speed_mps)
			speed_kmh = speed_mps * 3.6
		elif grounded_any:
			var slope_pull_n := mass * 9.81 * sin(road_grade_rad)
			var net_drive_n := drive_force_n - slope_pull_n - aero_drag_n
			# When suspension pushes along ground_normal, gravity + normal already provides -slope_pull_n along slope_fwd
			var active_slope_pull := 0.0 if ray_collided else slope_pull_n
			var base_long_n := drive_force_n - active_slope_pull - aero_drag_n
			if brake_force_total > 0.0:
				if speed_mps > 0.22:
					var move_dir := -signf(forward_speed_mps)
					_apply_central_force_safe(slope_fwd * (base_long_n + move_dir * brake_force_total))
				elif brake_force_total >= absf(net_drive_n):
					# Static hill-hold / stop hold: cancel slope gravity+normal pull cleanly for zero rollback
					if absf(road_grade_rad) > 0.05:
						hill_hold_active = true
					if ray_collided and absf(slope_pull_n) > 0.1:
						_apply_central_force_safe(slope_fwd * slope_pull_n)
					linear_velocity.x = 0.0
					linear_velocity.z = 0.0
				else:
					# Insufficient brake on slope -> slows rollback without holding stationary
					var brake_oppose := -signf(net_drive_n) * brake_force_total
					_apply_central_force_safe(slope_fwd * (base_long_n + brake_oppose))
			else:
				_apply_central_force_safe(slope_fwd * base_long_n)
				if road_grade_rad > 0.06 and forward_speed_mps < -0.25:
					_emit_throttled_feedback(
						"slope_rollback",
						"Rolling back on slope! Hold Rear Brake until clutch reaches the Biting Zone.",
						"",
						{},
						2.5
					)
		elif speed_mps > 0.05:
			_apply_central_force_safe(-flat_fwd * aero_drag_n)

	# Steering, Pre-Turn Speed Warning, Low-Speed Rear-Brake Drag Balance, Cornering Lean & Tip-Over Physics
	_update_steering_and_lean(delta, flat_fwd, flat_right, surface_grip)

	# P2: True lateral tire damping force (without * delta) clamped to physical tire friction
	if grounded_any:
		var lat_vel := linear_velocity.dot(flat_right)
		var lat_force_n: float
		if use_native:
			lat_force_n = BikeMath.lateral(lat_vel, mass, surface_grip, front_skid, rear_skid)
		else:
			var lat_grip := 11.0 * surface_grip
			if front_skid:
				lat_grip *= 0.28
			elif rear_skid:
				lat_grip *= 0.62
			var max_lat_n := mass * 9.81 * 1.15 * surface_grip * (0.35 if front_skid else (0.72 if rear_skid else 1.0))
			lat_force_n = clampf(lat_vel * mass * lat_grip, -max_lat_n, max_lat_n)
		_apply_central_force_safe(-flat_right * lat_force_n)

	# Wheel visual spin (spin faster during gravel wheelspin)
	var spin_mult_r := 2.4 if (_gravel_spin_timer > 0.0 and current_surface == "gravel") else (0.2 if rear_skid else 1.0)
	front_wheel_spin_rad += (forward_speed_mps / config.wheel_radius_m) * delta * (0.1 if front_skid else 1.0)
	rear_wheel_spin_rad += (forward_speed_mps / config.wheel_radius_m) * delta * spin_mult_r


func _update_steering_and_lean(delta: float, _flat_fwd: Vector3, _flat_right: Vector3, surface_grip: float) -> void:
	# Half-clutch + rear-brake drag stability bonus in tight low-speed Figure-8 maneuvers
	if use_native:
		rear_drag_stability_active = Chassis.rear_stability(drivetrain.current_gear, drivetrain.in_biting_zone,
			drivetrain.clutch_engagement, speed_kmh, rear_brake_input, front_brake_input)
	else:
		var half_clutch := drivetrain.current_gear != 0 and (
			drivetrain.in_biting_zone or (drivetrain.clutch_engagement > 0.05 and drivetrain.clutch_engagement < 0.85)
		)
		rear_drag_stability_active = (
			speed_kmh < 18.0
			and rear_brake_input > 0.08
			and rear_brake_input < 0.65
			and half_clutch
			and front_brake_input < 0.20
		)

	# P6: Smooth low-speed (handlebar) to high-speed (lean) transition + subtle counter-steering at speed (>22 km/h)
	var turn_blend: float
	if use_native:
		var result := BikeMath.steering(speed_kmh, steer_input, config.max_lean_deg,
			rear_drag_stability_active, lean_angle_deg, steer_angle_deg, delta)
		turn_blend = result[0]
		target_lean_deg = result[1]
		steer_angle_deg = result[2]
	else:
		turn_blend = (
			smoothstep(11.0, 24.0, speed_kmh)
			if rear_drag_stability_active
			else smoothstep(8.0, 22.0, speed_kmh)
		)
		var low_speed_blend := 1.0 - turn_blend
		var max_bar_deg := lerpf(7.5, 32.0, low_speed_blend)
		var direct_bar_deg := steer_input * max_bar_deg

		# Target lean angle proportional to speed & steer input
		var speed_lean_factor := clampf((speed_kmh - 4.0) / 30.0, 0.0, 1.0)
		target_lean_deg = steer_input * config.max_lean_deg * speed_lean_factor * (0.78 if rear_drag_stability_active else 1.0)

		# Subtle counter-steering initiation above 22 km/h: bars flick opposite lean_error during entry, then settle into trail
		var cs_blend := smoothstep(20.0, 28.0, speed_kmh)
		var lean_error := target_lean_deg - lean_angle_deg
		var counter_steer_kick := -clampf(lean_error / 18.0, -1.0, 1.0) * 6.5 if absf(lean_error) > 1.2 else 0.0
		var steady_trail_bar := clampf(lean_angle_deg / maxf(config.max_lean_deg, 1.0), -1.0, 1.0) * 3.5
		var desired_bar_deg := lerpf(direct_bar_deg, steady_trail_bar + counter_steer_kick, cs_blend)
		steer_angle_deg = lerpf(steer_angle_deg, desired_bar_deg, clampf(11.0 * delta, 0.0, 1.0))

	# Pre-turn speed warning if entering a sharp lean too fast
	pre_turn_speed_warning = false
	var abs_lean := absf(lean_angle_deg)
	var warning := 0
	if use_native:
		warning = Chassis.turn_warning(steer_input, target_lean_deg, lean_angle_deg, speed_kmh, surface_grip, front_brake_input)
	else:
		var safe_entry_kmh := 36.0 * sqrt(surface_grip)
		var entering_sharp_turn := (absf(steer_input) > 0.55 and absf(target_lean_deg) > 18.0) or abs_lean > 20.0
		if entering_sharp_turn and speed_kmh > safe_entry_kmh and front_brake_input < 0.15:
			warning = 2 if speed_kmh > 46.0 * sqrt(surface_grip) else 1
	if warning != 0:
		pre_turn_speed_warning = true
		_emit_throttled_feedback(
			"pre_turn_speed",
			"Too fast (%.0f km/h) entering sharp turn! Slow down BEFORE leaning." % speed_kmh,
			"overspeed_corner_entry" if warning == 2 else "",
			{"speed_kmh": speed_kmh, "target_lean_deg": target_lean_deg},
			2.4
		)

	var grounded_any := front_grounded or rear_grounded
	if use_native:
		var balance := Chassis.balance(PackedFloat64Array([speed_kmh, steer_input, lean_angle_deg, target_lean_deg,
			steer_angle_deg, front_brake_input, delta]), front_skid, periscoping_active, walking_backward,
			grounded_any, rear_drag_stability_active)
		target_lean_deg = balance[0]
		lean_angle_deg = balance[1]
		tip_over_risk = balance[2]
		foot_down_active = balance[3] != 0
		if balance[4] != 0:
			_emit_throttled_feedback(
				"stopped_bars_turned",
				"Straighten your handlebars right before stopping so the bike doesn't tip!",
				"stopped_with_bars_turned",
				{"steer_deg": steer_angle_deg},
				2.0
			)
	else:
		# Front washout tucks/drops the bike inward; periscoping stands it upright & runs wide
		tip_over_risk = 0.0
		if front_skid:
			var lean_dir := signf(lean_angle_deg) if abs_lean > 0.5 else signf(steer_input)
			target_lean_deg += lean_dir * 14.0
			tip_over_risk = clampf(abs_lean / 38.0, 0.25, 1.0)
		elif periscoping_active:
			target_lean_deg *= 0.35

		# Stopping with handlebars turned (>12 deg) -> beginner tip-over torque
		foot_down_active = walking_backward
		if walking_backward:
			target_lean_deg = clampf(steer_input * 3.0, -3.5, 3.5)
		elif speed_kmh < 2.5 and grounded_any:
			if absf(steer_angle_deg) > 12.0:
				var bar_risk := clampf((absf(steer_angle_deg) - 12.0) / 16.0, 0.0, 1.0)
				tip_over_risk = maxf(tip_over_risk, bar_risk)
				var brake_tip_mult := 1.0 + front_brake_input * 0.45
				target_lean_deg += signf(steer_angle_deg) * bar_risk * 22.0 * brake_tip_mult
				if bar_risk > 0.20 or abs_lean > 5.0:
					foot_down_active = true
					_emit_throttled_feedback(
						"stopped_bars_turned",
						"Straighten your handlebars right before stopping so the bike doesn't tip!",
						"stopped_with_bars_turned",
						{"steer_deg": steer_angle_deg},
						2.0
					)
			elif abs_lean > 5.0 and not rear_drag_stability_active:
				foot_down_active = true
		elif speed_kmh < 3.6 and grounded_any and abs_lean > 11.0 and not rear_drag_stability_active:
			# Walking-speed instability without rear-brake drag + half-clutch
			foot_down_active = true
			tip_over_risk = maxf(tip_over_risk, clampf((abs_lean - 11.0) / 14.0, 0.15, 0.7))

		var lean_lerp_rate := 4.8 if rear_drag_stability_active else 6.5
		lean_angle_deg = lerpf(lean_angle_deg, target_lean_deg, clampf(lean_lerp_rate * delta, 0.0, 1.0))

	# P8: Peg-scrape warning & event at extreme commuter lean (> 32 deg)
	peg_scrape_active = false
	if grounded_any and absf(lean_angle_deg) > 32.0 and speed_kmh > 18.0:
		peg_scrape_active = true
		var last_peg_t: float = float(_feedback_cooldowns.get("_peg_ev", -100.0))
		if _sim_time - last_peg_t >= 1.2:
			_feedback_cooldowns["_peg_ev"] = _sim_time
			drivetrain_event.emit("peg_scrape", {"lean_deg": absf(lean_angle_deg)})
		_emit_throttled_feedback("peg_scrape", "Footpeg scraping (%.0f° lean)! Ease lean angle to preserve clearance." % absf(lean_angle_deg), "", {}, 2.0)

	# P6: Smooth turn-rate handoff via lerpf(wheelbase_turn, lean_turn, turn_blend) (no double-counting!)
	var yaw_rate := 0.0
	if absf(forward_speed_mps) > 0.25:
		if use_native:
			yaw_rate = BikeMath.yaw(forward_speed_mps, speed_mps, config.wheelbase_m,
				steer_angle_deg, lean_angle_deg, turn_blend, surface_grip,
				rear_drag_stability_active, periscoping_active, front_skid)
		else:
			var bar_turn_boost := 1.15 if rear_drag_stability_active else 1.0
			var wheelbase_turn := (forward_speed_mps / config.wheelbase_m) * tan(deg_to_rad(-steer_angle_deg)) * bar_turn_boost
			var lean_turn := (9.81 * tan(deg_to_rad(-lean_angle_deg)) / maxf(speed_mps, 3.0))
			if periscoping_active:
				lean_turn *= 0.42
			yaw_rate = lerpf(wheelbase_turn, lean_turn, turn_blend) * clampf(surface_grip, 0.45, 1.0)
			if front_skid:
				yaw_rate *= 0.38
			elif speed_kmh > 28.0:
				var max_grip_lean_deg := rad_to_deg(atan(surface_grip * 0.92))
				if absf(lean_angle_deg) > max_grip_lean_deg:
					# Entering too fast pushes wide past lateral traction limit
					yaw_rate *= 0.78
	if _impact_timer > 0.0:
		yaw_rate += _impact_yaw_vel * (_impact_timer / 0.20)

	# Apply clean orientation (integrate exact yaw, smoothly track slope+suspension pitch & lean roll)
	var cur_basis := _get_world_basis()
	var current_euler := cur_basis.get_euler()
	var angles: Vector3
	if use_native:
		angles = Chassis.attitude(current_euler, delta, yaw_rate, rear_compression, fork_compression, road_grade_rad, lean_angle_deg)
	else:
		var new_yaw := current_euler.y + yaw_rate * delta
		var visual_pitch := clampf((rear_compression - fork_compression) * 0.14, -0.14, 0.14)
		var pitch_roll_blend := clampf(14.0 * delta, 0.0, 1.0)
		var next_pitch := lerpf(current_euler.x, visual_pitch + road_grade_rad, pitch_roll_blend)
		var next_roll := lerpf(current_euler.z, deg_to_rad(-lean_angle_deg), pitch_roll_blend)
		angles = Vector3(next_pitch, new_yaw, next_roll)
	var next_basis := Basis.from_euler(angles).orthonormalized()
	if is_inside_tree():
		global_transform.basis = next_basis
	else:
		transform.basis = next_basis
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
	if rear_ray != null and rear_ray.is_colliding():
		collider = rear_ray.get_collider()
	elif front_ray != null and front_ray.is_colliding():
		collider = front_ray.get_collider()
	if collider is Node:
		var node := collider as Node
		if node.is_in_group("surface_speed_breaker"):
			if _sim_time - _last_speed_breaker_time > 0.45 and speed_kmh > 8.0:
				_last_speed_breaker_time = _sim_time
				_apply_central_impulse_safe(Vector3.UP * clampf(speed_kmh * 7.5, 40.0, 260.0))
				drivetrain_event.emit("speed_breaker_hit", {"speed_kmh": speed_kmh})
				if speed_kmh > 26.0:
					_emit_throttled_feedback("speed_breaker_fast", "Too fast over speed-breaker! Slow down & use half-clutch.", "", {}, 1.8)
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
	if use_native:
		return Chassis.grip(surface)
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
	if body.is_in_group("road_barrier"):
		# T2: glancing touch along kerb road barrier slides gently; no crash, fault, or launch.
		if is_inside_tree():
			var v := linear_velocity
			v.y = minf(v.y, 0.05)
			linear_velocity = v
		return
	if body.is_in_group("traffic_vehicle") or body.is_in_group("gali_hazard") or body.is_in_group("world_obstacle"):
		if speed_kmh > 4.5 and (_sim_time - _last_collision_time) > 0.6:
			_last_collision_time = _sim_time
			has_crashed = true
			var world_basis := _get_world_basis()
			var flat_fwd := Vector3(-world_basis.z.x, 0.0, -world_basis.z.z)
			flat_fwd = flat_fwd.normalized() if flat_fwd.length_squared() > 0.001 else Vector3.FORWARD
			var flat_right := Vector3(world_basis.x.x, 0.0, world_basis.x.z)
			flat_right = flat_right.normalized() if flat_right.length_squared() > 0.001 else Vector3.RIGHT
			var rel_x := ((body as Node3D).global_position - global_position).dot(flat_right) if (body is Node3D and is_inside_tree()) else 0.0
			var push_dir := -signf(rel_x) if absf(rel_x) > 0.05 else 1.0
			# Solid Jolt contact (layer 2) already cancels inward velocity; apply only a
			# gentle glancing deflection so we do not double-bounce or launch the bike.
			if is_inside_tree() and use_native:
				linear_velocity = Chassis.deflect(linear_velocity, flat_fwd)
			elif is_inside_tree():
				var v := linear_velocity
				var into_spd := v.dot(flat_fwd)
				if into_spd > 0.0:
					v -= flat_fwd * (into_spd * 0.65)
				v.y = minf(v.y, 0.35)
				linear_velocity = v
			if use_native:
				var impact := Chassis.collision(rel_x, speed_mps, lean_angle_deg, config.max_lean_deg)
				_apply_central_impulse_safe((-flat_fwd * impact[0] + flat_right * impact[1]) * mass)
				_impact_timer = 0.20
				_impact_yaw_vel = impact[2]
				lean_angle_deg = impact[3]
			else:
				var rebound_fwd := clampf(speed_mps * 0.12, 0.25, 0.90)
				var rebound_lat := clampf(speed_mps * 0.10, 0.20, 0.65)
				_apply_central_impulse_safe((-flat_fwd * rebound_fwd + flat_right * push_dir * rebound_lat) * mass)
				_impact_timer = 0.20
				_impact_yaw_vel = push_dir * clampf(speed_mps * 0.25, 0.8, 2.2)
				lean_angle_deg = clampf(lean_angle_deg + push_dir * 7.5, -config.max_lean_deg, config.max_lean_deg)
			riding_fault.emit("collision", {"target": body.name, "speed_kmh": speed_kmh})
			coach_feedback.emit("collision", "Collision at %.0f km/h! Maintain safe clearance & use horn before blind spots." % speed_kmh)
			drivetrain_event.emit("collision", {"speed_kmh": speed_kmh})
