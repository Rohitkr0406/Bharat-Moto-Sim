class_name TrafficAgent
extends CharacterBody3D

## AI vehicle agent for Indian city, Daldali gali, and national highway traffic.
## Supports e-rickshaw narrow-lane weaving, slow-climbing trucks with blindspot
## zones, wrong-side shoulder two-wheelers with flashing headlights, overtaking
## clearance checks, and collision-safe horn-yield lateral nudges.

@export var vehicle_type: String = "auto_rickshaw"
@export var cruise_speed_mps: float = 7.5
@export var wrong_side: bool = false
@export var loop_path: bool = true
@export var max_lateral_offset: float = 1.15
@export var climbing_grade_threshold: float = 0.03
@export var forced_climbing: bool = false

var lane_offset_from_center: float = 0.0
var waypoints: Array[Vector3] = []
var current_wp_idx: int = 0
var lateral_offset: float = 0.0
var bike_ref: MotorcycleBody

# Live telemetry exposed for TrafficDirector, World builders, and tests
var is_climbing: bool = false
var is_flashing_headlight: bool = false
var current_blindspot_zone: String = ""
var blindspot_dwell_sec: float = 0.0
var is_sleeping: bool = false
var reached_path_end: bool = false

var _prev_wp_idx: int = 0
var _director: Node = null
var _half_width: float = 0.64
var _half_length: float = 1.275

var _yield_timer: float = 0.0
var _yield_target_offset: float = 0.0
var _overtake_timer: float = 0.0
var _overtake_target_offset: float = 0.0
var _sudden_stop_timer: float = 0.0
var _next_stop_cooldown: float = 12.0

var _weave_time: float = 0.0
var _weave_phase: float = 0.0
var _weave_freq: float = 1.05
var _weave_amp: float = 0.28

var _flash_time: float = 0.0
var _headlight_mesh: MeshInstance3D = null
var _headlight_mat: StandardMaterial3D = null
var _headlight_omni: OmniLight3D = null
var _model_headlights: Array[Node3D] = []
var _wheel_nodes: Array[Node3D] = []
var _tail_mats: Array[StandardMaterial3D] = []
var _head_mats: Array[StandardMaterial3D] = []
var _contact_shadow: MeshInstance3D = null

var _blocked_side: int = 0 # -1 left blocked, +1 right blocked, 0 clear
var _blocked_side_timer: float = 0.0
var _blocked_wait_timer: float = 0.0
var _avoid_timer: float = 0.0
var _avoid_offset: float = 0.0
var _current_grade: float = 0.0

var _has_start_state: bool = false
var _start_pos: Vector3 = Vector3.ZERO
var _start_rot: Vector3 = Vector3.ZERO
var _start_wp_idx: int = 0
var _start_prev_wp_idx: int = 0

# Reusable per-agent query buffers (zero heap allocations per tick; separate buffers keep nested queries safe)
var _peer_buf_aware: Array[TrafficAgent] = []
var _peer_buf_helper: Array[TrafficAgent] = []

# S3 Change 2: 10 Hz staggered decision cache (60 Hz / 6 = 10 Hz); bike & <6m peers still run every tick
const DECISION_STRIDE: int = 6
const CLOSE_PEER_RADIUS: float = 6.5
const CLOSE_PEER_DIST_SQ: float = 36.0 # 6.0m live check every tick
var _decision_slot: int = 0
var _has_cached_decision: bool = false
var _cached_leader_cap: float = 0.0
var _cached_has_tailgater: bool = false
var _cached_oncoming_avoid: float = 0.0
var _cached_safe_lat: float = 0.0
var _cached_desired_lat: float = 0.0

# S3 Change 3: far-vehicle simple mode with hysteresis (simple > 55m, full < 45m from player bike)
const FAR_ENTER_DIST_SQ: float = 55.0 * 55.0 # 3025.0
const FAR_EXIT_DIST_SQ: float = 45.0 * 45.0  # 2025.0
const FAR_CHECK_INTERVAL_S: float = 0.10     # 10 Hz gap check (time-based so staggered at any dt)
var is_far_mode: bool = false
var _far_leader_cap: float = 0.0
var _far_hard_stop: bool = false
var _has_far_cache: bool = false
var _far_check_timer: float = 0.0

const MAX_OTHER_HALF_LEN: float = 4.4 # indian_bus (8.8m * 0.5)
const MAX_OTHER_HALF_WID: float = 1.2 # indian_bus (2.4m * 0.5)


func _clear_decision_cache() -> void:
	_has_cached_decision = false
	_cached_leader_cap = cruise_speed_mps
	_cached_has_tailgater = false
	_cached_oncoming_avoid = 0.0
	_cached_safe_lat = 0.0
	_cached_desired_lat = 0.0
	_has_far_cache = false
	_far_leader_cap = cruise_speed_mps
	_far_hard_stop = false
	_far_check_timer = float(_decision_slot) * (FAR_CHECK_INTERVAL_S / float(DECISION_STRIDE))


func _ready() -> void:
	add_to_group("traffic_vehicle")
	collision_layer = 2
	collision_mask = 1
	_decision_slot = abs(int(get_instance_id())) % DECISION_STRIDE
	_weave_phase = randf() * TAU
	_weave_freq = randf_range(0.85, 1.30)
	if not _has_start_state:
		capture_start_state()


func capture_start_state() -> void:
	_has_start_state = true
	if is_inside_tree():
		_start_pos = global_position
		_start_rot = global_rotation
	else:
		_start_pos = position
		_start_rot = rotation
	_start_wp_idx = current_wp_idx
	_start_prev_wp_idx = _prev_wp_idx


var stream: Node
var network: RefCounted
var lane_id := -1
var lane_time := 0.0

func bind_lane(graph: RefCounted, lane: int) -> void:
	stream = get_parent().get_node_or_null("PatnaChunks")
	network = graph
	lane_id = lane
	network.enter(get_instance_id(), lane, Vector2(global_position.x, global_position.z), _half_length, _half_width, Fleet.catalog[vehicle_type].turn_radius)
	look_at(waypoints[1], Vector3.UP)

func reset_to_start() -> void:
	if not _has_start_state:
		return
	if is_inside_tree():
		global_position = _start_pos
		global_rotation = _start_rot
	else:
		position = _start_pos
		rotation = _start_rot
	velocity = Vector3.ZERO
	lateral_offset = 0.0
	if network != null:
		bind_lane(network, lane_id)
	current_wp_idx = _start_wp_idx
	_prev_wp_idx = _start_prev_wp_idx
	_yield_timer = 0.0
	_yield_target_offset = 0.0
	_overtake_timer = 0.0
	_overtake_target_offset = 0.0
	_sudden_stop_timer = 0.0
	_next_stop_cooldown = 12.0
	_weave_time = 0.0
	_flash_time = 0.0
	_avoid_timer = 0.0
	_blocked_side = 0
	_blocked_side_timer = 0.0
	_current_grade = 0.0
	is_climbing = false
	is_flashing_headlight = false
	current_blindspot_zone = ""
	blindspot_dwell_sec = 0.0
	_clear_decision_cache()


func set_director(dir_node: Node) -> void:
	_director = dir_node


func set_sleeping(sleep: bool) -> void:
	if is_sleeping == sleep and is_physics_processing() == (not sleep) and is_processing() == (not sleep):
		return
	is_sleeping = sleep
	set_physics_process(not sleep)
	set_process(not sleep)
	_clear_decision_cache()
	if sleep:
		velocity = Vector3.ZERO
		current_blindspot_zone = ""
		blindspot_dwell_sec = 0.0


func set_pooled_inactive() -> void:
	if network != null:
		network.leave(get_instance_id())
		network = null
	visible = false
	collision_layer = 0
	set_sleeping(true)
	velocity = Vector3.ZERO
	lateral_offset = 0.0
	_yield_timer = 0.0
	_overtake_timer = 0.0
	_sudden_stop_timer = 0.0
	_avoid_timer = 0.0
	_blocked_side = 0
	_blocked_side_timer = 0.0
	_blocked_wait_timer = 0.0
	is_flashing_headlight = false
	current_blindspot_zone = ""
	blindspot_dwell_sec = 0.0
	_clear_decision_cache()


func reconfigure_for_pool(p_waypoints: Array[Vector3], p_speed_mps: float, start_pos: Vector3, p_wrong_side: bool = false) -> void:
	waypoints = p_waypoints
	cruise_speed_mps = p_speed_mps
	wrong_side = p_wrong_side or vehicle_type == "wrong_side_scooter"
	_prev_wp_idx = 0
	current_wp_idx = 1 if waypoints.size() > 1 else 0
	velocity = Vector3.ZERO
	lateral_offset = 0.0
	_yield_timer = 0.0
	_yield_target_offset = 0.0
	_overtake_timer = 0.0
	_overtake_target_offset = 0.0
	_sudden_stop_timer = 0.0
	_next_stop_cooldown = randf_range(10.0, 22.0)
	_weave_time = 0.0
	_flash_time = 0.0
	_avoid_timer = 0.0
	_blocked_side = 0
	_blocked_side_timer = 0.0
	_current_grade = 0.0
	is_climbing = false
	is_flashing_headlight = false
	reached_path_end = false
	current_blindspot_zone = ""
	blindspot_dwell_sec = 0.0
	is_far_mode = false
	_clear_decision_cache()
	if is_inside_tree():
		global_position = start_pos
		if waypoints.size() > 1:
			var look_xz := Vector3(waypoints[1].x, global_position.y, waypoints[1].z)
			if global_position.distance_squared_to(look_xz) > 0.01:
				look_at(look_xz, Vector3.UP)
	else:
		position = start_pos
	if bike_ref != null and is_inside_tree():
		is_far_mode = global_position.distance_squared_to(bike_ref.global_position) > FAR_ENTER_DIST_SQ
	collision_layer = 2
	visible = true
	set_sleeping(false)
	capture_start_state()


func get_half_width() -> float:
	return _half_width


func get_half_length() -> float:
	return _half_length


func is_heavy_vehicle() -> bool:
	return vehicle_type == "indian_truck" or vehicle_type == "indian_bus"


func is_two_wheeler() -> bool:
	return wrong_side or Fleet.catalog.get(vehicle_type, {}).get("kind","") in ["moto","scooter"] or vehicle_type in ["wrong_side_scooter", "two_wheeler", "scooter"]


func get_forward_dir() -> Vector3:
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		return Vector3.FORWARD
	return fwd.normalized()


func is_bike_in_blindspot() -> bool:
	return current_blindspot_zone != ""


func setup_vehicle(model_scene: PackedScene, p_type: String, p_waypoints: Array[Vector3], p_speed_mps: float, p_bike: MotorcycleBody, p_wrong_side: bool = false) -> void:
	vehicle_type = p_type
	waypoints = p_waypoints
	cruise_speed_mps = p_speed_mps
	bike_ref = p_bike
	if p_wrong_side or vehicle_type == "wrong_side_scooter":
		wrong_side = true

	_prev_wp_idx = 0
	current_wp_idx = 1 if waypoints.size() > 1 else 0
	if waypoints.size() > 0:
		global_position = waypoints[0]
		if waypoints.size() > 1:
			var look_xz := Vector3(waypoints[1].x, global_position.y, waypoints[1].z)
			if global_position.distance_squared_to(look_xz) > 0.01:
				look_at(look_xz, Vector3.UP)

	var box_size := _compute_box_size(vehicle_type)
	_half_width = box_size.x * 0.5
	_half_length = box_size.z * 0.5

	if vehicle_type == "e_rickshaw":
		max_lateral_offset = minf(max_lateral_offset, 0.58)
	elif is_heavy_vehicle():
		max_lateral_offset = minf(max_lateral_offset, 0.78)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = box_size
	col.shape = box
	col.position = Vector3(0.0, box_size.y * 0.5, 0.0)
	add_child(col)

	if model_scene != null and Fleet.catalog.has(p_type) and model_scene.resource_path.begins_with(Fleet.DIR):
		Fleet.add_models(self, p_type, model_scene)
	elif model_scene != null:
		var inst := model_scene.instantiate() as Node3D
		add_child(inst)
		_cache_model_headlights(inst)
		_cache_wheels_and_lamps(inst)
		_apply_random_paint_variant(inst, p_type)
		var v_idx: int = abs(int(get_instance_id())) % 3
		if StaticMeshBatcher.merge_subtree_into_single_mesh(inst, "veh|%s|%d" % [p_type, v_idx], false, 95.0, 1) != null:
			_wheel_nodes.clear()
			_model_headlights.clear()
			_head_mats.clear()
			_tail_mats.clear()

	_ensure_contact_shadow(box_size)

	if is_two_wheeler() and vehicle_type != "parked_scooter":
		_setup_headlight_flasher()

	capture_start_state()


func _compute_box_size(p_type: String) -> Vector3:
	if Fleet.catalog.has(p_type):
		var size: Array = Fleet.catalog[p_type].size
		return Vector3(size[0], size[1], size[2])
	match p_type:
		"indian_truck":
			return Vector3(2.3, 2.8, 7.6)
		"indian_bus":
			return Vector3(2.4, 2.8, 8.8)
		"indian_car":
			return Vector3(1.7, 1.45, 3.8)
		"e_rickshaw":
			return Vector3(1.05, 1.75, 2.4)
		"parked_scooter":
			return Vector3(0.65, 1.1, 1.65)
		"cycle_rickshaw":
			return Vector3(1.02, 1.72, 2.15)
		"wrong_side_scooter", "two_wheeler", "scooter", "moving_scooter":
			return Vector3(0.65, 1.25, 1.75)
		_:
			return Vector3(1.28, 1.7, 2.55)


func _cache_model_headlights(root_node: Node) -> void:
	for child in root_node.find_children("*", "Node3D", true, false):
		var lname := child.name.to_lower()
		if "headlight" in lname or "lamp" in lname:
			_model_headlights.append(child as Node3D)


func _cache_wheels_and_lamps(root_node: Node) -> void:
	_wheel_nodes.clear()
	_tail_mats.clear()
	_head_mats.clear()
	for child in root_node.find_children("*", "Node3D", true, false):
		var lname := child.name.to_lower()
		if lname.begins_with("wheel"):
			_wheel_nodes.append(child as Node3D)
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			if ("tail" in lname or "brake" in lname) and mi.get_active_material(0) is StandardMaterial3D:
				var tm := (mi.get_active_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
				tm.emission_enabled = true
				tm.emission = Color(1.0, 0.08, 0.05)
				tm.emission_energy_multiplier = 1.2
				mi.material_override = tm
				_tail_mats.append(tm)
			elif ("headlight" in lname or "headlamp" in lname) and mi.get_active_material(0) is StandardMaterial3D:
				var hm := (mi.get_active_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
				hm.emission_enabled = true
				hm.emission = Color(1.0, 0.94, 0.72)
				hm.emission_energy_multiplier = 2.0
				mi.material_override = hm
				_head_mats.append(hm)


func _apply_random_paint_variant(root_node: Node, p_type: String) -> void:
	var palette: Array[Color] = []
	match p_type:
		"indian_car":
			palette = [Color(0.90, 0.90, 0.92), Color(0.68, 0.71, 0.74), Color(0.76, 0.14, 0.14)]
		"indian_bus":
			palette = [Color(0.10, 0.34, 0.68), Color(0.78, 0.16, 0.16), Color(0.14, 0.50, 0.28)]
		"moving_scooter", "wrong_side_scooter", "scooter":
			palette = [Color(0.12, 0.13, 0.16), Color(0.72, 0.14, 0.16), Color(0.14, 0.38, 0.68)]
		_:
			return
	var chosen: Color = palette[abs(int(get_instance_id())) % palette.size()]
	for mi_n in root_node.find_children("*", "MeshInstance3D", true, false):
		var mi := mi_n as MeshInstance3D
		var ln := mi.name.to_lower()
		if "body" in ln or "shell" in ln or "apron" in ln or "cowling" in ln or "rearbody" in ln or "hood" in ln:
			var src := mi.get_active_material(0)
			if src is StandardMaterial3D:
				var m := (src as StandardMaterial3D).duplicate() as StandardMaterial3D
				m.albedo_color = chosen
				m.roughness = minf(m.roughness, 0.38)
				mi.material_override = m


func _ensure_contact_shadow(box_size: Vector3) -> void:
	if _contact_shadow != null:
		return
	var tex_path := "res://assets/textures/pbr/contact_shadow.png"
	if not ResourceLoader.exists(tex_path):
		return
	var pm := PlaneMesh.new()
	pm.size = Vector2(box_size.x * 1.45, box_size.z * 1.25)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(tex_path) as Texture2D
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.no_depth_test = false
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	pm.material = mat
	_contact_shadow = MeshInstance3D.new()
	_contact_shadow.name = "ContactShadow"
	_contact_shadow.mesh = pm
	_contact_shadow.position = Vector3(0.0, 0.025, 0.0)
	_contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_contact_shadow)


func set_dusk_lights(is_dusk: bool) -> void:
	for hm: StandardMaterial3D in _head_mats:
		hm.emission_energy_multiplier = 4.6 if is_dusk else 1.8
	for tm: StandardMaterial3D in _tail_mats:
		tm.emission_energy_multiplier = 2.6 if is_dusk else 1.0


func _setup_headlight_flasher() -> void:
	if _headlight_mesh != null:
		return
	var mount_pos := Vector3(0.0, 0.88, -_half_length + 0.12)

	_headlight_mat = StandardMaterial3D.new()
	_headlight_mat.albedo_color = Color(1.0, 0.96, 0.82)
	_headlight_mat.emission_enabled = true
	_headlight_mat.emission = Color(1.0, 0.94, 0.70)
	_headlight_mat.emission_energy_multiplier = 0.0

	var sphere := SphereMesh.new()
	sphere.radius = 0.09
	sphere.height = 0.18
	_headlight_mesh = MeshInstance3D.new()
	_headlight_mesh.name = "HeadlightFlashBulb"
	_headlight_mesh.mesh = sphere
	_headlight_mesh.material_override = _headlight_mat
	_headlight_mesh.position = mount_pos
	add_child(_headlight_mesh)

	_headlight_omni = OmniLight3D.new()
	_headlight_omni.name = "HeadlightFlashOmni"
	_headlight_omni.shadow_enabled = false
	_headlight_omni.omni_range = 6.5
	_headlight_omni.light_color = Color(1.0, 0.94, 0.72)
	_headlight_omni.light_energy = 0.0
	_headlight_omni.position = mount_pos + Vector3(0.0, 0.0, -0.18)
	add_child(_headlight_omni)


func notify_player_horn(bike_pos: Vector3) -> void:
	var bike_fwd := Vector3.FORWARD
	if bike_ref != null:
		bike_fwd = -bike_ref.global_transform.basis.z
	notify_player_signal(bike_pos, bike_fwd, true, false)


func notify_player_signal(bike_pos: Vector3, bike_fwd: Vector3, is_horn: bool, is_high_beam: bool) -> void:
	if is_sleeping or vehicle_type == "parked_scooter":
		return
	var d := global_position.distance_to(bike_pos)
	var max_range := 34.0 if is_high_beam else 26.0
	if d > max_range:
		return

	var fwd := get_forward_dir()
	var right := fwd.cross(Vector3.UP).normalized()
	var to_bike := Vector3(bike_pos.x - global_position.x, 0.0, bike_pos.z - global_position.z)
	var bike_fwd_flat := Vector3(bike_fwd.x, 0.0, bike_fwd.z)
	if bike_fwd_flat.length_squared() > 0.01:
		bike_fwd_flat = bike_fwd_flat.normalized()
	else:
		bike_fwd_flat = fwd

	var bike_long := to_bike.dot(fwd)
	var bike_lat := to_bike.dot(right)
	var is_oncoming := wrong_side or fwd.dot(bike_fwd_flat) < -0.45

	# Ignore bikes that have already passed well ahead in same-direction flow
	if not is_oncoming and bike_long > _half_length + 3.5:
		return

	var desired_side := 1.0
	if is_oncoming:
		# Oncoming vehicle / wrong-side scooter nudges away from bike's lateral side
		desired_side = -1.0 if bike_lat >= 0.0 else 1.0
	else:
		# Same-direction vehicle yields to outer shoulder (+right) unless player is squeezing on right
		desired_side = -1.0 if bike_lat > 0.35 else 1.0

	var nudge_mag := 0.55 if vehicle_type == "e_rickshaw" else (0.60 if is_heavy_vehicle() else 0.85)
	if is_horn or is_high_beam:
		_yield_target_offset = _clamp_safe_lateral_offset(desired_side * nudge_mag, fwd, right)
		_yield_timer = 2.6
		# Honking breaks an auto/e-rickshaw out of a lingering sudden passenger stop
		if is_horn and _sudden_stop_timer > 0.4:
			_sudden_stop_timer = 0.25


func get_blindspot_zone_for(world_pos: Vector3) -> String:
	if not is_heavy_vehicle():
		return ""
	var fwd := get_forward_dir()
	var right := fwd.cross(Vector3.UP).normalized()
	var rel := Vector3(world_pos.x - global_position.x, 0.0, world_pos.z - global_position.z)
	var long_dist := rel.dot(fwd)
	var lat_dist := rel.dot(right)

	if long_dist < -_half_length + 0.3 and long_dist > -(_half_length + 7.5) and absf(lat_dist) < (_half_width + 0.55):
		return "rear"
	if long_dist >= -(_half_length + 0.5) and long_dist <= (_half_length + 1.2):
		if lat_dist < -_half_width and lat_dist > -(_half_width + 2.4):
			return "left"
		if lat_dist > _half_width and lat_dist < (_half_width + 2.4):
			return "right"
	return ""


func _physics_process(delta: float) -> void:
	if is_sleeping or waypoints.size() < 2 or vehicle_type == "parked_scooter":
		return
	var _prof := TrafficDirector.profile_ride or OS.is_debug_build()
	var _pt0 := Time.get_ticks_usec() if _prof else 0
	if network != null:
		lane_time += delta
		var p := bike_ref.global_position if bike_ref != null else Vector3.ONE * 1e5
		var v := bike_ref.linear_velocity if bike_ref != null else Vector3.ZERO
		var pose: Vector4 = network.drive(get_instance_id(), delta, cruise_speed_mps, Vector2(p.x, p.z), Vector2(v.x, v.z), lane_time)
		global_position = Vector3(pose.x, global_position.y, pose.y)
		global_rotation = Vector3(0, pose.z, 0)
		if p.distance_squared_to(global_position) < 3025:
			for wheel in _wheel_nodes:
				wheel.rotate_x(-pose.w * delta / 0.30)
			for lamp in _tail_mats:
				lamp.emission_energy_multiplier = 4.2 if pose.w < velocity.length() - 0.025 else 1.1
		velocity = -global_basis.z * pose.w
		if _prof:
			TrafficDirector.prof_veh_us += Time.get_ticks_usec() - _pt0
			TrafficDirector.prof_veh_ticks += 1
		return

	# Hysteresis switch between simple plain-transform far mode (>55m) and full simulation (<45m)
	var bike_dist_sq := -1.0
	if bike_ref != null and is_instance_valid(bike_ref):
		var b_dx := bike_ref.global_position.x - global_position.x
		var b_dz := bike_ref.global_position.z - global_position.z
		bike_dist_sq = b_dx * b_dx + b_dz * b_dz
		if is_far_mode:
			if bike_dist_sq < FAR_EXIT_DIST_SQ:
				is_far_mode = false
				_clear_decision_cache()
		else:
			if bike_dist_sq > FAR_ENTER_DIST_SQ:
				is_far_mode = true
				_has_far_cache = false
				_far_leader_cap = cruise_speed_mps
				_far_hard_stop = false
				_far_check_timer = float(_decision_slot) * (FAR_CHECK_INTERVAL_S / float(DECISION_STRIDE))
	elif is_far_mode:
		is_far_mode = false
		_clear_decision_cache()

	if is_far_mode:
		_physics_process_far(delta, _prof, _pt0)
		return

	_weave_time += delta
	_flash_time += delta
	if _yield_timer > 0.0:
		_yield_timer = maxf(0.0, _yield_timer - delta)
	if _overtake_timer > 0.0:
		_overtake_timer = maxf(0.0, _overtake_timer - delta)
	if _blocked_side_timer > 0.0:
		_blocked_side_timer = maxf(0.0, _blocked_side_timer - delta)
		if _blocked_side_timer <= 0.0:
			_blocked_side = 0

	var seg := _resolve_path_segment()
	if not bool(seg["valid"]):
		velocity = velocity.move_toward(Vector3.ZERO, 8.0 * delta)
		var _pm0 := Time.get_ticks_usec() if _prof else 0
		move_and_slide()
		var _pm1 := Time.get_ticks_usec() if _prof else 0
		_separate_from_peers()
		if _prof:
			var _pt1 := Time.get_ticks_usec()
			TrafficDirector.prof_veh_move_us += _pm1 - _pm0
			TrafficDirector.prof_veh_sep_us += _pt1 - _pm1
			TrafficDirector.prof_veh_us += _pt1 - _pt0
			TrafficDirector.prof_veh_ticks += 1
		return

	var seg_fwd: Vector3 = seg["fwd"]
	var seg_right: Vector3 = seg["right"]
	var seg_len: float = float(seg["len"])
	var along: float = float(seg["along"])
	var prev_wp: Vector3 = seg["prev_wp"]
	var target_wp: Vector3 = seg["target_wp"]

	_current_grade = (target_wp.y - prev_wp.y) / maxf(seg_len, 1.0)
	_update_heavy_vehicle_state(delta)
	_update_wrong_side_headlight(seg_fwd)

	var do_full_decision := (not _has_cached_decision) or (((Engine.get_physics_frames() + _decision_slot) % DECISION_STRIDE) == 0)
	var has_tailgater: bool
	var leader_cap: float
	var oncoming_avoid: float
	var has_close_peer := false

	var _pa0 := Time.get_ticks_usec() if _prof else 0
	if do_full_decision:
		var awareness := _evaluate_traffic_awareness(seg_fwd, seg_right)
		leader_cap = float(awareness["leader_cap"])
		has_tailgater = bool(awareness["has_tailgater"])
		oncoming_avoid = float(awareness["oncoming_avoid"])
		_cached_leader_cap = leader_cap
		_cached_has_tailgater = has_tailgater
		_cached_oncoming_avoid = oncoming_avoid
		_has_cached_decision = true
	else:
		# Live <6m peer check every tick so close vehicles never react late
		var close_aw := _evaluate_close_peer_awareness(seg_fwd, seg_right)
		has_close_peer = bool(close_aw["has_close_peer"])
		leader_cap = minf(_cached_leader_cap, float(close_aw["leader_cap"]))
		has_tailgater = _cached_has_tailgater or bool(close_aw["has_tailgater"])
		var close_oncoming := float(close_aw["oncoming_avoid"])
		oncoming_avoid = close_oncoming if absf(close_oncoming) > 0.05 else _cached_oncoming_avoid
	if _prof:
		TrafficDirector.prof_veh_aware_us += Time.get_ticks_usec() - _pa0

	# Auto-rickshaws & e-rickshaws occasionally pull over for passengers, never brake-checking tailgaters
	if vehicle_type in ["auto_rickshaw", "e_rickshaw"] and not wrong_side:
		_next_stop_cooldown -= delta
		if _next_stop_cooldown <= 0.0:
			var bike_close := bike_ref != null and bike_ref.global_position.distance_to(global_position) < 8.0
			if not has_tailgater and not bike_close and _yield_timer <= 0.0:
				_sudden_stop_timer = 2.2
				_yield_target_offset = _clamp_safe_lateral_offset(0.35, seg_fwd, seg_right)
			_next_stop_cooldown = randf_range(14.0, 26.0)

	if _sudden_stop_timer > 0.0:
		_sudden_stop_timer -= delta
		lateral_offset = lerpf(lateral_offset, _yield_target_offset, 3.0 * delta)
		velocity = velocity.move_toward(Vector3.ZERO, 11.0 * delta)
		var _pm0 := Time.get_ticks_usec() if _prof else 0
		move_and_slide()
		var _pm1 := Time.get_ticks_usec() if _prof else 0
		_separate_from_peers()
		if _prof:
			var _pt1 := Time.get_ticks_usec()
			TrafficDirector.prof_veh_move_us += _pm1 - _pm0
			TrafficDirector.prof_veh_sep_us += _pt1 - _pm1
			TrafficDirector.prof_veh_us += _pt1 - _pt0
			TrafficDirector.prof_veh_ticks += 1
		return

	var desired_lat := 0.0
	if _yield_timer > 0.0:
		desired_lat = _yield_target_offset
	elif _overtake_timer > 0.0:
		desired_lat = _overtake_target_offset
	elif absf(oncoming_avoid) > 0.05:
		desired_lat = oncoming_avoid
	elif vehicle_type == "e_rickshaw":
		desired_lat = sin(_weave_time * _weave_freq + _weave_phase) * _weave_amp

	var bike_within_6m := (bike_dist_sq >= 0.0 and bike_dist_sq <= 42.25) # 6.5m

	var _pl0 := Time.get_ticks_usec() if _prof else 0
	var safe_lat: float
	if do_full_decision or has_close_peer or bike_within_6m or _blocked_side != 0 or absf(desired_lat - _cached_desired_lat) > 0.05:
		safe_lat = _clamp_safe_lateral_offset(desired_lat, seg_fwd, seg_right)
		_cached_safe_lat = safe_lat
		_cached_desired_lat = desired_lat
	else:
		safe_lat = _cached_safe_lat
	if _prof:
		TrafficDirector.prof_veh_lat_us += Time.get_ticks_usec() - _pl0
	if _avoid_timer > 0.0:
		_avoid_timer -= delta
		if _is_lateral_position_clear(_avoid_offset, seg_fwd, seg_right):
			safe_lat = _avoid_offset
	lateral_offset = lerpf(lateral_offset, safe_lat, 4.2 * delta)

	var prev_flat := Vector3(prev_wp.x, global_position.y, prev_wp.z)
	var flat_pos := Vector3(global_position.x, global_position.y, global_position.z)
	var lookahead_dist := clampf(cruise_speed_mps * 0.55, 2.5, 6.5)
	var lookahead_along := minf(along + lookahead_dist, seg_len)
	var steer_target := prev_flat + seg_fwd * lookahead_along + seg_right * lateral_offset
	var steer_vec := steer_target - flat_pos
	var desired_dir := steer_vec.normalized() if steer_vec.length_squared() > 0.001 else seg_fwd

	var target_speed := cruise_speed_mps
	if is_heavy_vehicle() and (_current_grade > climbing_grade_threshold or forced_climbing):
		is_climbing = true
		var effective_grade := maxf(_current_grade, 0.08 if forced_climbing else 0.0)
		target_speed *= clampf(1.0 - effective_grade * 3.4, 0.40, 0.75)
	else:
		is_climbing = false

	if leader_cap < 0.25:
		_blocked_wait_timer += delta
		if _blocked_wait_timer > 4.5:
			# Anti-deadlock tie-break: creep briefly so crossing jams always drain
			leader_cap = 1.4
	else:
		_blocked_wait_timer = 0.0
	target_speed = minf(target_speed, leader_cap)

	if wrong_side and _yield_timer > 0.0:
		target_speed = minf(target_speed, cruise_speed_mps * 0.70)

	# Slow down / avoid if player bike is directly in path
	if bike_ref != null:
		var to_bike := Vector3(bike_ref.global_position.x - global_position.x, 0.0, bike_ref.global_position.z - global_position.z)
		var b_long := to_bike.dot(seg_fwd)
		var b_lat := to_bike.dot(seg_right)
		if b_long > 0.0 and b_long < 12.0 and absf(b_lat) < (_half_width + 0.85):
			if wrong_side:
				target_speed = minf(target_speed, 0.0 if b_long < (_half_length + 2.4) else cruise_speed_mps * 0.45)
			else:
				target_speed = minf(target_speed, 0.0 if b_long < (_half_length + 2.8) else cruise_speed_mps * 0.35)

	var desired_vel := desired_dir * target_speed
	var current_horiz_speed := Vector2(velocity.x, velocity.z).length()
	var accel_rate := (3.0 if is_heavy_vehicle() else 6.5) if target_speed > current_horiz_speed else (6.5 if is_heavy_vehicle() else 11.0)
	var next_horiz := Vector3(velocity.x, 0.0, velocity.z).move_toward(desired_vel, accel_rate * delta)

	velocity.x = next_horiz.x
	velocity.z = next_horiz.z
	if absf(target_wp.y - prev_wp.y) > 0.02:
		var t_seg := clampf(along / maxf(seg_len, 0.1), 0.0, 1.0)
		var expected_y := lerpf(prev_wp.y, target_wp.y, t_seg)
		velocity.y = clampf((expected_y - global_position.y) * 8.0, -4.0, 4.0)
	else:
		velocity.y = 0.0

	if next_horiz.length_squared() > 0.08 and desired_dir.length_squared() > 0.01:
		var look_target := global_position + desired_dir
		look_at(Vector3(look_target.x, global_position.y, look_target.z), Vector3.UP)

	var _pm0 := Time.get_ticks_usec() if _prof else 0
	move_and_slide()
	var _pm1 := Time.get_ticks_usec() if _prof else 0
	_separate_from_peers()
	var _ps1 := Time.get_ticks_usec() if _prof else 0
	_ignore_road_surface_colliders()
	_check_lateral_wall_collisions(seg_right)
	_steer_around_static_obstacles(seg_fwd, seg_right)

	# Wheel spin & brake light response
	var horiz_spd := Vector2(velocity.x, velocity.z).length()
	if not _wheel_nodes.is_empty() and horiz_spd > 0.05:
		var spin_d := (horiz_spd / 0.30) * delta
		for wn: Node3D in _wheel_nodes:
			wn.rotate_x(-spin_d)
	var is_braking := (target_speed < current_horiz_speed - 0.8) or (target_speed < 0.25)
	for tm: StandardMaterial3D in _tail_mats:
		tm.emission_energy_multiplier = 4.2 if is_braking else 1.1
	if _prof:
		TrafficDirector.prof_veh_move_us += _pm1 - _pm0
		TrafficDirector.prof_veh_sep_us += _ps1 - _pm1
		TrafficDirector.prof_veh_us += Time.get_ticks_usec() - _pt0
		TrafficDirector.prof_veh_ticks += 1


# S3 Change 3: cheap plain-transform path follower for vehicles beyond 55m (hysteresis back at 45m).
# Skips move_and_slide, peer separation, wall/obstacle checks, wheel spin, lamp updates & lateral clamping.
# Keeps a 10 Hz staggered same-lane gap + junction/oncoming yield check so far vehicles never overlap.
func _physics_process_far(delta: float, _prof: bool, _pt0: int) -> void:
	if _yield_timer > 0.0:
		_yield_timer = maxf(0.0, _yield_timer - delta)
	if _overtake_timer > 0.0:
		_overtake_timer = maxf(0.0, _overtake_timer - delta)
	if _sudden_stop_timer > 0.0:
		_sudden_stop_timer = maxf(0.0, _sudden_stop_timer - delta)
	is_climbing = false
	is_flashing_headlight = false
	current_blindspot_zone = ""
	blindspot_dwell_sec = 0.0

	var seg := _resolve_path_segment()
	if not bool(seg["valid"]):
		velocity = velocity.move_toward(Vector3.ZERO, 10.0 * delta)
		if _prof:
			TrafficDirector.prof_veh_us += Time.get_ticks_usec() - _pt0
			TrafficDirector.prof_veh_ticks += 1
		return

	var seg_fwd: Vector3 = seg["fwd"]
	var seg_right: Vector3 = seg["right"]
	var seg_len: float = float(seg["len"])
	var along: float = float(seg["along"])
	var prev_wp: Vector3 = seg["prev_wp"]
	var target_wp: Vector3 = seg["target_wp"]

	var do_far_check := not _has_far_cache
	_far_check_timer -= delta
	if _far_check_timer <= 0.0:
		do_far_check = true
		_far_check_timer = FAR_CHECK_INTERVAL_S
	if do_far_check:
		var _pa0 := Time.get_ticks_usec() if _prof else 0
		_far_leader_cap = _compute_far_leader_cap(seg_fwd, seg_right)
		_has_far_cache = true
		if _prof:
			TrafficDirector.prof_veh_aware_us += Time.get_ticks_usec() - _pa0

	var target_speed := minf(cruise_speed_mps, _far_leader_cap)
	if target_speed < 0.25:
		_blocked_wait_timer += delta
	else:
		_blocked_wait_timer = 0.0

	# Smoothly relax lateral offset back toward lane center without grid clamping
	lateral_offset = lerpf(lateral_offset, 0.0, 2.0 * delta)

	var cur_spd := Vector2(velocity.x, velocity.z).length()
	var accel := (3.5 if is_heavy_vehicle() else 6.5) if target_speed > cur_spd else (10.0 if is_heavy_vehicle() else 14.0)
	var next_spd: float
	if _far_hard_stop:
		next_spd = 0.0
	else:
		next_spd = move_toward(cur_spd, target_speed, accel * delta)
	velocity.x = seg_fwd.x * next_spd
	velocity.z = seg_fwd.z * next_spd

	# Advance strictly along the exact keep-left lane centerline (zero corner cutting or lane drift)
	var next_along := clampf(along + next_spd * delta, 0.0, seg_len)
	var new_pos := Vector3(prev_wp.x, 0.0, prev_wp.z) + seg_fwd * next_along + seg_right * lateral_offset
	if absf(target_wp.y - prev_wp.y) > 0.02:
		var t_seg := clampf(next_along / maxf(seg_len, 0.1), 0.0, 1.0)
		new_pos.y = lerpf(prev_wp.y, target_wp.y, t_seg)
	else:
		new_pos.y = prev_wp.y
	global_position = new_pos

	if next_spd > 0.1:
		var lt := new_pos + seg_fwd
		look_at(Vector3(lt.x, new_pos.y, lt.z), Vector3.UP)

	if _prof:
		TrafficDirector.prof_veh_us += Time.get_ticks_usec() - _pt0
		TrafficDirector.prof_veh_ticks += 1


func _compute_far_leader_cap(seg_fwd: Vector3, seg_right: Vector3) -> float:
	_far_hard_stop = false
	var cap := cruise_speed_mps
	var my_spd := Vector2(velocity.x, velocity.z).length()
	var query_r := maxf(24.0, _half_length + MAX_OTHER_HALF_LEN + my_spd * 1.6 + 6.0)
	_fill_nearby_peers(query_r, _peer_buf_aware)
	var my_pos := global_position
	var my_id := get_instance_id()
	for other: TrafficAgent in _peer_buf_aware:
		if other == self or not is_instance_valid(other) or other.is_sleeping:
			continue
		var rel := Vector3(other.global_position.x - my_pos.x, 0.0, other.global_position.z - my_pos.z)
		var long_d := rel.dot(seg_fwd)
		var lat_d := rel.dot(seg_right)
		var comb_w := _half_width + other.get_half_width()
		var comb_l := _half_length + other.get_half_length()
		var dir_dot := other.get_forward_dir().dot(seg_fwd)

		# Same-direction leader gap maintenance (prevents far vehicles driving through each other)
		if dir_dot > 0.45 and long_d > 0.0 and absf(lat_d) < comb_w + 0.45:
			var gap := long_d - comb_l
			var other_spd := Vector2(other.velocity.x, other.velocity.z).length()
			var safe_gap := 3.2 + my_spd * 1.05
			if gap < 2.2:
				_far_hard_stop = true
				return 0.0
			if gap < safe_gap:
				var factor := clampf((gap - 2.2) / maxf(safe_gap - 2.2, 0.5), 0.0, 1.0)
				cap = minf(cap, other_spd * factor)
		# Cross-traffic yield (deterministic tie-breaker prevents overlap; account for perpendicular vehicle length!)
		elif absf(dir_dot) <= 0.45 and long_d > -0.5 and long_d < comb_l + 6.5 and absf(lat_d) < comb_l + 1.0:
			var other_blocking_cone := absf(lat_d) < comb_w + 1.2 and long_d < comb_l + 2.8
			if other_blocking_cone or (my_id > other.get_instance_id() and long_d < comb_l + 5.5):
				_far_hard_stop = (long_d < comb_l + 2.8)
				cap = minf(cap, 0.0)
		# Opposite-direction tight overlap guard
		elif dir_dot < -0.45 and long_d > 0.0 and long_d < comb_l + 4.5 and absf(lat_d) < comb_w + 0.35:
			if my_id > other.get_instance_id():
				_far_hard_stop = (long_d < comb_l + 2.4)
				cap = minf(cap, 0.0)
	return cap


func _resolve_path_segment() -> Dictionary:
	var target := waypoints[current_wp_idx]
	var prev_wp := waypoints[_prev_wp_idx]
	var flat_pos := Vector3(global_position.x, 0.0, global_position.z)
	var prev_flat := Vector3(prev_wp.x, 0.0, prev_wp.z)
	var target_flat := Vector3(target.x, 0.0, target.z)
	var seg_vec := target_flat - prev_flat
	var seg_len := seg_vec.length()
	var seg_fwd := seg_vec / seg_len if seg_len > 0.05 else (target_flat - flat_pos).normalized()
	if seg_fwd.length_squared() < 0.001:
		return {"valid": false}

	var along := (flat_pos - prev_flat).dot(seg_fwd) if seg_len > 0.05 else 0.0
	if along >= seg_len - 1.5 or flat_pos.distance_to(target_flat) < 1.8:
		if current_wp_idx + 1 >= waypoints.size() and not loop_path:
			reached_path_end = true
			return {"valid": false}
		_prev_wp_idx = current_wp_idx
		current_wp_idx = (current_wp_idx + 1) % waypoints.size()
		target = waypoints[current_wp_idx]
		prev_wp = waypoints[_prev_wp_idx]
		prev_flat = Vector3(prev_wp.x, 0.0, prev_wp.z)
		target_flat = Vector3(target.x, 0.0, target.z)
		seg_vec = target_flat - prev_flat
		seg_len = seg_vec.length()
		if seg_len < 0.05:
			return {"valid": false}
		seg_fwd = seg_vec / seg_len
		along = (flat_pos - prev_flat).dot(seg_fwd)

	var seg_right := seg_fwd.cross(Vector3.UP).normalized()
	return {
		"valid": true,
		"fwd": seg_fwd,
		"right": seg_right,
		"len": seg_len,
		"along": along,
		"prev_wp": prev_wp,
		"target_wp": target,
	}


func _update_heavy_vehicle_state(delta: float) -> void:
	if not is_heavy_vehicle() or bike_ref == null:
		current_blindspot_zone = ""
		blindspot_dwell_sec = 0.0
		return
	current_blindspot_zone = get_blindspot_zone_for(bike_ref.global_position)
	if current_blindspot_zone != "":
		blindspot_dwell_sec += delta
	else:
		blindspot_dwell_sec = maxf(0.0, blindspot_dwell_sec - delta * 2.0)


func _update_wrong_side_headlight(seg_fwd: Vector3) -> void:
	if not is_two_wheeler() or vehicle_type == "parked_scooter":
		return
	var should_flash := false
	if wrong_side:
		var dist := 999.0
		var bike_ahead := true
		if bike_ref != null:
			var to_bike := Vector3(bike_ref.global_position.x - global_position.x, 0.0, bike_ref.global_position.z - global_position.z)
			dist = to_bike.length()
			bike_ahead = to_bike.dot(seg_fwd) > -2.0
		if dist < 55.0 and bike_ahead:
			# Aggressive Indian wrong-side double-flash pattern
			var phase := fmod(_flash_time, 0.72)
			should_flash = (phase < 0.12) or (phase >= 0.22 and phase < 0.34)
		elif dist < 95.0:
			should_flash = fmod(_flash_time, 1.4) < 0.14

	is_flashing_headlight = should_flash
	if _headlight_mat != null:
		_headlight_mat.emission_energy_multiplier = 6.5 if should_flash else 0.0
	if _headlight_omni != null:
		_headlight_omni.light_energy = 2.6 if should_flash else 0.0
	for lamp in _model_headlights:
		if is_instance_valid(lamp):
			lamp.visible = should_flash


func _get_peer_agents() -> Array:
	if _director != null and _director.has_method("get_active_agents"):
		return _director.get_active_agents()
	var tree := get_tree()
	if tree != null:
		return tree.get_nodes_in_group("traffic_vehicle")
	return []


func _fill_nearby_peers(radius: float, out: Array[TrafficAgent]) -> void:
	if _director != null and _director.has_method("fill_peers_in_radius"):
		_director.fill_peers_in_radius(global_position, radius, out)
		return
	out.clear()
	for node in _get_peer_agents():
		if is_instance_valid(node) and node is TrafficAgent:
			out.append(node as TrafficAgent)


func _evaluate_traffic_awareness(seg_fwd: Vector3, seg_right: Vector3) -> Dictionary:
	# Old loop rejects rel.length_squared() > 2025.0 (exact 45.0m radius)
	_fill_nearby_peers(45.5, _peer_buf_aware)
	return _evaluate_awareness_from_buf(_peer_buf_aware, seg_fwd, seg_right, 2025.0, true)


func _evaluate_close_peer_awareness(seg_fwd: Vector3, seg_right: Vector3) -> Dictionary:
	_fill_nearby_peers(CLOSE_PEER_RADIUS, _peer_buf_aware)
	return _evaluate_awareness_from_buf(_peer_buf_aware, seg_fwd, seg_right, CLOSE_PEER_DIST_SQ, false)


func _evaluate_awareness_from_buf(
	peers: Array[TrafficAgent],
	seg_fwd: Vector3,
	seg_right: Vector3,
	max_dist_sq: float,
	allow_overtake: bool
) -> Dictionary:
	var leader_cap := cruise_speed_mps
	var has_tailgater := false
	var oncoming_avoid := 0.0
	var has_close_peer := false
	var closest_leader_gap := 999.0
	var closest_leader_speed := cruise_speed_mps

	var my_pos := global_position
	for other: TrafficAgent in peers:
		if other == self or not is_instance_valid(other):
			continue
		var rel := Vector3(other.global_position.x - my_pos.x, 0.0, other.global_position.z - my_pos.z)
		var rsq := rel.length_squared()
		if rsq > max_dist_sq:
			continue
		if rsq <= CLOSE_PEER_DIST_SQ:
			has_close_peer = true

		var long_d := rel.dot(seg_fwd)
		var lat_d := rel.dot(seg_right)
		var comb_w := _half_width + other.get_half_width()
		var comb_l := _half_length + other.get_half_length()
		var dir_dot := other.get_forward_dir().dot(seg_fwd)
		var other_speed := Vector2(other.velocity.x, other.velocity.z).length()

		# Rear tailgater check prevents sudden brake-check pile-ups
		if long_d < 0.0 and long_d > -(comb_l + 6.5) and absf(lat_d) < comb_w + 0.45:
			has_tailgater = true

		# Same-direction vehicle ahead in our lane corridor (queue cleanly instead of overlapping)
		if dir_dot > 0.45 and long_d > 0.0 and absf(lat_d) < comb_w + 0.45:
			var gap := long_d - comb_l
			var my_speed := Vector2(velocity.x, velocity.z).length()
			var safe_gap := 2.6 + my_speed * 0.65
			if gap < closest_leader_gap:
				closest_leader_gap = gap
				closest_leader_speed = other_speed
			if gap < safe_gap:
				var factor := clampf((gap - 1.8) / maxf(safe_gap - 1.8, 0.5), 0.0, 1.0)
				leader_cap = minf(leader_cap, other_speed * factor)
			if gap < 1.6:
				leader_cap = 0.0

		# Cross-traffic junction yield (deterministic priority tie-breaker avoids mutual deadlock)
		elif absf(dir_dot) <= 0.45 and long_d > -0.5 and long_d < comb_l + 5.5 and absf(lat_d) < comb_w + 3.0:
			var other_dist := rel.length()
			var yield_to_other := (other_dist < comb_l + 2.2) or (other_speed > 1.5 and get_instance_id() > other.get_instance_id())
			if yield_to_other:
				if long_d < comb_l + 1.8:
					leader_cap = 0.0
				else:
					leader_cap = minf(leader_cap, cruise_speed_mps * 0.25)

		# Opposite-direction approaching vehicle in close lateral overlap
		elif dir_dot < -0.45 and long_d > 0.0 and long_d < comb_l + 24.0:
			if absf(lat_d) < comb_w + 0.35:
				var avoid_dir := (-1.0 if not wrong_side else (-1.0 if lat_d >= 0.0 else 1.0))
				oncoming_avoid = avoid_dir * 0.65
				if long_d < comb_l + 2.5 and absf(lat_d) < comb_w + 0.10:
					if get_instance_id() > other.get_instance_id():
						leader_cap = 0.0
					else:
						leader_cap = minf(leader_cap, cruise_speed_mps * 0.45)
				elif long_d < comb_l + 5.5:
					leader_cap = minf(leader_cap, cruise_speed_mps * 0.55)

		# Emergency anti-overlap check for very tight gaps (< 2.2 m center-to-center)
		if rel.length() < 2.2 and long_d > -0.25:
			if get_instance_id() > other.get_instance_id():
				leader_cap = 0.0

	# Initiate smooth AI overtaking only when overtaking corridor is verified clear
	if allow_overtake and closest_leader_gap < 14.0 and closest_leader_gap > 1.5 and _overtake_timer <= 0.0 and _yield_timer <= 0.0:
		if cruise_speed_mps > closest_leader_speed + 1.8 and not is_heavy_vehicle() and vehicle_type != "e_rickshaw" and not wrong_side:
			var max_right_off := maxf(0.0, lane_offset_from_center - 0.35)
			var sides: Array[float] = [-1.0]
			if max_right_off >= 0.6:
				sides.append(1.0)
			for candidate_side in sides:
				var candidate_off := candidate_side * minf(1.05, max_lateral_offset)
				if candidate_off > max_right_off:
					candidate_off = max_right_off
				if _is_overtake_corridor_clear(candidate_off, seg_fwd, seg_right, 22.0):
					_overtake_target_offset = candidate_off
					_overtake_timer = 3.0
					break

	return {
		"leader_cap": leader_cap,
		"has_tailgater": has_tailgater,
		"oncoming_avoid": oncoming_avoid,
		"has_close_peer": has_close_peer,
	}


func _is_overtake_corridor_clear(candidate_off: float, seg_fwd: Vector3, seg_right: Vector3, forward_range: float) -> bool:
	if _blocked_side != 0 and signf(candidate_off) == float(_blocked_side):
		return false
	var shift := candidate_off - lateral_offset

	if bike_ref != null:
		var to_bike := Vector3(bike_ref.global_position.x - global_position.x, 0.0, bike_ref.global_position.z - global_position.z)
		var b_long := to_bike.dot(seg_fwd)
		var b_lat := to_bike.dot(seg_right) - shift
		if b_long > -(_half_length + 4.0) and b_long < forward_range and absf(b_lat) < (_half_width + 0.95):
			return false

	# Query radius covers longest overtake look-ahead (comb_l + forward_range + 14m oncoming) plus lateral shift
	var max_long := _half_length + MAX_OTHER_HALF_LEN + maxf(forward_range + 14.0, 3.0)
	var max_lat := _half_width + MAX_OTHER_HALF_WID + 0.45 + absf(shift)
	var query_r := sqrt(max_long * max_long + max_lat * max_lat) + 0.5
	_fill_nearby_peers(query_r, _peer_buf_helper)
	var my_pos := global_position
	for other: TrafficAgent in _peer_buf_helper:
		if other == self or not is_instance_valid(other):
			continue
		var rel := Vector3(other.global_position.x - my_pos.x, 0.0, other.global_position.z - my_pos.z)
		var long_d := rel.dot(seg_fwd)
		var lat_d := rel.dot(seg_right) - shift
		var comb_w := _half_width + other.get_half_width() + 0.45
		var comb_l := _half_length + other.get_half_length()
		var dir_dot := other.get_forward_dir().dot(seg_fwd)
		var check_ahead := forward_range + (14.0 if dir_dot < -0.45 else 0.0)
		if long_d > -(comb_l + 3.0) and long_d < (comb_l + check_ahead) and absf(lat_d) < comb_w:
			return false
	return true


func _clamp_safe_lateral_offset(desired_offset: float, seg_fwd: Vector3, seg_right: Vector3) -> float:
	var max_right := max_lateral_offset if wrong_side else minf(max_lateral_offset, maxf(0.0, lane_offset_from_center - 0.35))
	var clamped := clampf(desired_offset, -max_lateral_offset, max_right)
	if _blocked_side != 0 and signf(clamped) == float(_blocked_side):
		clamped = 0.0

	var steps: Array[float] = [1.0, 0.5, 0.0]
	for s in steps:
		var cand := clamped * s
		if _is_lateral_position_clear(cand, seg_fwd, seg_right):
			return cand
	return 0.0


func _is_lateral_position_clear(cand_offset: float, seg_fwd: Vector3, seg_right: Vector3) -> bool:
	var shift := cand_offset - lateral_offset
	if bike_ref != null:
		var to_bike := Vector3(bike_ref.global_position.x - global_position.x, 0.0, bike_ref.global_position.z - global_position.z)
		var b_long := to_bike.dot(seg_fwd)
		var b_lat := to_bike.dot(seg_right) - shift
		if absf(b_long) < (_half_length + 2.2) and absf(b_lat) < (_half_width + 0.65):
			return false

	var max_long := _half_length + MAX_OTHER_HALF_LEN + 1.8
	var max_lat := _half_width + MAX_OTHER_HALF_WID + 0.35 + absf(shift)
	var query_r := sqrt(max_long * max_long + max_lat * max_lat) + 0.5
	_fill_nearby_peers(query_r, _peer_buf_helper)
	var my_pos := global_position
	for other: TrafficAgent in _peer_buf_helper:
		if other == self or not is_instance_valid(other):
			continue
		var rel := Vector3(other.global_position.x - my_pos.x, 0.0, other.global_position.z - my_pos.z)
		var long_d := rel.dot(seg_fwd)
		var lat_d := rel.dot(seg_right) - shift
		var comb_w := _half_width + other.get_half_width() + 0.35
		var comb_l := _half_length + other.get_half_length() + 1.8
		if absf(long_d) < comb_l and absf(lat_d) < comb_w:
			return false
	return true


# Potholes and speed breakers are thin static boxes meant for the player's bike. A traffic
# body that bumps into one head-on stops against it forever, so drive over them instead.
func _ignore_road_surface_colliders() -> void:
	for i in range(get_slide_collision_count()):
		var body := get_slide_collision(i).get_collider() as PhysicsBody3D
		if body != null and (body.is_in_group("surface_pothole") or body.is_in_group("surface_speed_breaker")):
			add_collision_exception_with(body)


func _check_lateral_wall_collisions(seg_right: Vector3) -> void:
	for i in range(get_slide_collision_count()):
		var col := get_slide_collision(i)
		var n := col.get_normal()
		var side_dot := n.dot(seg_right)
		if absf(side_dot) > 0.45:
			# Normal points away from obstacle; if normal points left (-seg_right), right side (+1) is blocked
			_blocked_side = 1 if side_dot < 0.0 else -1
			_blocked_side_timer = 0.70
			break


# A parked prop that pokes into the lane stops a vehicle dead. Edge sideways around it,
# going at most as far as the road's centre line.
func _steer_around_static_obstacles(seg_fwd: Vector3, seg_right: Vector3) -> void:
	for i in range(get_slide_collision_count()):
		var col := get_slide_collision(i)
		var body := col.get_collider() as StaticBody3D
		if body == null or not body.is_in_group("world_obstacle") or col.get_normal().dot(seg_fwd) > -0.5:
			continue
		var hit_side := (col.get_position() - global_position).dot(seg_right)
		var step := -0.5 if hit_side > 0.25 else 0.5
		var max_right := max_lateral_offset if wrong_side else minf(max_lateral_offset, lane_offset_from_center)
		_avoid_offset = clampf(lateral_offset + step, -max_lateral_offset, max_right)
		_avoid_timer = 2.0
		return


func _compute_separation_push() -> Vector3:
	const MIN_CENTER_DIST: float = 1.65
	const MIN_SQ: float = MIN_CENTER_DIST * MIN_CENTER_DIST
	var my_pos := global_position
	var total_push := Vector3.ZERO
	# Extra margin covers vehicles that moved slightly since grid build earlier in this physics tick
	_fill_nearby_peers(4.5, _peer_buf_helper)
	for other: TrafficAgent in _peer_buf_helper:
		if other == self or not is_instance_valid(other) or other.is_sleeping:
			continue
		var diff := Vector3(my_pos.x - other.global_position.x, 0.0, my_pos.z - other.global_position.z)
		var dsq := diff.length_squared()
		if dsq < MIN_SQ:
			var d := sqrt(dsq)
			var push_dir := diff / d if d > 0.001 else Vector3(1.0, 0.0, 0.0)
			total_push += push_dir * ((MIN_CENTER_DIST - d) * 0.75)
	return total_push


func _separate_from_peers() -> void:
	var total_push := _compute_separation_push()
	if total_push.length_squared() > 0.0001:
		var prev_p := global_position
		move_and_collide(total_push)
		if global_position.distance_squared_to(prev_p) < 0.0004:
			var back_dir := -get_forward_dir()
			move_and_collide(back_dir * 0.25)
