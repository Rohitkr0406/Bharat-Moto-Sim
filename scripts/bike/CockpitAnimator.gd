class_name CockpitAnimator
extends Node

## Animates the 3D commuter bike GLB hierarchy (handlebar, clutch/brake levers,
## throttle grip, wheels, kick-starter arm, side stand, rear brake pedal),
## drives dashboard LED telltales and exterior lamps, manages First-Person /
## Chase cameras with smooth corner look-ahead & shoulder checks, and updates
## alternating-frame 128x96 SubViewport side mirrors.

@export var bike_body: MotorcycleBody
@export var bike_model_root: Node3D
@export var first_person_cam: Camera3D
@export var chase_cam: Camera3D

var use_first_person: bool = true
var shoulder_check_dir: int = 0 # -1 left, 0 forward, +1 right
var mirrors_enabled: bool = true
var mirror_update_stride: int = 6 # S5 default Medium (2=High, 6=Medium, 10=Low); always even >=2

var _front_fork: Node3D
var _handlebar: Node3D
var _clutch_lever: Node3D
var _front_brake_lever: Node3D
var _throttle_grip: Node3D
var _front_wheel: Node3D
var _rear_wheel: Node3D
var _side_stand: Node3D
var _kick_pivot: Node3D
var _kick_arm: Node3D
var _rear_brake_pedal: Node3D

var _neutral_led_mat: StandardMaterial3D
var _left_turn_led_mat: StandardMaterial3D
var _right_turn_led_mat: StandardMaterial3D
var _highbeam_led_mat: StandardMaterial3D
var _sidestand_led_mat: StandardMaterial3D
var _left_blinker_mat: StandardMaterial3D
var _right_blinker_mat: StandardMaterial3D
var _headlight_mat: StandardMaterial3D
var _tail_mat: StandardMaterial3D

var _left_mirror_vp: SubViewport
var _right_mirror_vp: SubViewport
var _left_mirror_cam: Camera3D
var _right_mirror_cam: Camera3D
var _mirror_frame_toggle: int = 0
var _rider_model: RiderModel

var _base_fp_rot: Vector3 = Vector3(-0.26, 0.0, 0.0)
var _base_fp_pos: Vector3 = Vector3(0.0, 1.23, -0.02)
var _base_chase_rot: Vector3 = Vector3(-0.22, 0.0, 0.0)
var _base_chase_pos: Vector3 = Vector3(0.0, 1.85, 3.10)


func _ready() -> void:
	if bike_model_root != null:
		_bind_model_nodes(bike_model_root)
	_setup_rider()
	_setup_cameras()
	_setup_mirrors()


func _setup_rider() -> void:
	if bike_body == null:
		return
	var existing := bike_body.get_node_or_null("RiderModel") as RiderModel
	if existing != null:
		_rider_model = existing
	else:
		_rider_model = RiderModel.new()
		bike_body.add_child.call_deferred(_rider_model)
	if bike_model_root != null:
		_rider_model.bind_bike_model(bike_model_root)
	_rider_model.visible = not use_first_person


func _bind_model_nodes(root: Node3D) -> void:
	_front_fork = root.find_child("FrontFork", true, false) as Node3D
	_handlebar = root.find_child("Handlebar", true, false) as Node3D
	_clutch_lever = root.find_child("ClutchLever", true, false) as Node3D
	_front_brake_lever = root.find_child("FrontBrakeLever", true, false) as Node3D
	_throttle_grip = root.find_child("ThrottleGrip", true, false) as Node3D
	_front_wheel = root.find_child("FrontWheel", true, false) as Node3D
	_rear_wheel = root.find_child("RearWheel", true, false) as Node3D
	_side_stand = root.find_child("SideStand", true, false) as Node3D
	_kick_pivot = root.find_child("KickStarterPivot", true, false) as Node3D
	_kick_arm = root.find_child("KickStarterArm", true, false) as Node3D
	_rear_brake_pedal = root.find_child("RearBrakePedal", true, false) as Node3D

	# Dashboard 3D LED telltale nodes (safely guarded via find_child)
	_neutral_led_mat = _bind_emissive_material(root, "NeutralLED", Color(0.10, 1.00, 0.25))
	_left_turn_led_mat = _bind_emissive_material(root, "LeftTurnLED", Color(1.00, 0.60, 0.05))
	_right_turn_led_mat = _bind_emissive_material(root, "RightTurnLED", Color(1.00, 0.60, 0.05))
	_highbeam_led_mat = _bind_emissive_material(root, "HighBeamLED", Color(0.15, 0.52, 1.00))
	_sidestand_led_mat = _bind_emissive_material(root, "SideStandLED", Color(1.00, 0.16, 0.08))

	# Exterior lamp nodes (headlight, front+rear blinkers, tail/brake glow)
	_headlight_mat = _bind_emissive_material(root, "HeadlightGlow", Color(1.00, 0.95, 0.82))
	_left_blinker_mat = _bind_emissive_material(root, "LeftBlinkerGlow", Color(1.00, 0.55, 0.05), ["RearBlinker_L"])
	_right_blinker_mat = _bind_emissive_material(root, "RightBlinkerGlow", Color(1.00, 0.55, 0.05), ["RearBlinker_R"])
	_tail_mat = _bind_emissive_material(root, "TailBrakeGlow", Color(0.95, 0.05, 0.05))


func _find_mesh_instance(root: Node3D, node_name: String) -> MeshInstance3D:
	var found: Node = root.find_child(node_name, true, false)
	if found == null:
		return null
	if found is MeshInstance3D:
		return found as MeshInstance3D
	for child: Node in found.get_children():
		if child is MeshInstance3D:
			return child as MeshInstance3D
	return null


func _bind_emissive_material(root: Node3D, primary_name: String, emit_color: Color, sibling_names: Array[String] = []) -> StandardMaterial3D:
	var mesh_inst: MeshInstance3D = _find_mesh_instance(root, primary_name)
	if mesh_inst == null:
		return null

	var src_mat: Material = mesh_inst.get_active_material(0)
	var mat: StandardMaterial3D
	if src_mat is StandardMaterial3D:
		mat = (src_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
	else:
		mat = StandardMaterial3D.new()
		mat.albedo_color = emit_color * 0.25
		mat.roughness = 0.2

	mat.emission_enabled = true
	mat.emission = emit_color
	mat.emission_energy_multiplier = 0.0
	mesh_inst.material_override = mat

	for sib_name: String in sibling_names:
		var sib_mesh: MeshInstance3D = _find_mesh_instance(root, sib_name)
		if sib_mesh != null:
			sib_mesh.material_override = mat

	return mat


func _setup_cameras() -> void:
	if first_person_cam == null and bike_body != null:
		first_person_cam = Camera3D.new()
		first_person_cam.name = "FirstPersonCam"
		first_person_cam.fov = 78.0
		first_person_cam.near = 0.15
		first_person_cam.far = 420.0
		first_person_cam.position = _base_fp_pos
		first_person_cam.rotation = _base_fp_rot
		bike_body.add_child.call_deferred(first_person_cam)

	if chase_cam == null and bike_body != null:
		chase_cam = Camera3D.new()
		chase_cam.name = "ChaseCam"
		chase_cam.fov = 66.0
		chase_cam.near = 0.22
		chase_cam.far = 480.0
		chase_cam.position = _base_chase_pos
		chase_cam.rotation = _base_chase_rot
		bike_body.get_parent().add_child.call_deferred(chase_cam)

	apply_camera_mode.call_deferred()


func _setup_mirrors() -> void:
	if bike_model_root == null:
		return
	var left_glass: MeshInstance3D = _find_mesh_instance(bike_model_root, "LeftMirrorGlass")
	var right_glass: MeshInstance3D = _find_mesh_instance(bike_model_root, "RightMirrorGlass")
	if left_glass == null or right_glass == null:
		return

	_left_mirror_vp = _create_mirror_viewport("LeftMirrorVP", Vector3(-0.33, 1.07, -0.36), Vector3(0.0, PI - 0.10, 0.0))
	_right_mirror_vp = _create_mirror_viewport("RightMirrorVP", Vector3(0.33, 1.07, -0.36), Vector3(0.0, PI + 0.10, 0.0))
	_left_mirror_cam = _left_mirror_vp.get_child(0) as Camera3D
	_right_mirror_cam = _right_mirror_vp.get_child(0) as Camera3D

	_bind_mirror_texture(left_glass, _left_mirror_vp)
	_bind_mirror_texture(right_glass, _right_mirror_vp)


func _create_mirror_viewport(vp_name: String, local_pos: Vector3, local_rot: Vector3) -> SubViewport:
	var vp := SubViewport.new()
	vp.name = vp_name
	vp.size = Vector2i(128, 96)
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.positional_shadow_atlas_size = 0

	var cam := Camera3D.new()
	cam.fov = 62.0
	cam.near = 0.25
	cam.far = 36.0 # Crisp rear traffic view in narrow gali without distant city overhead
	cam.cull_mask = 1 # Layer 1: roads & vehicles (skip micro-props on layer 2+)
	cam.current = true
	vp.add_child(cam)
	add_child(vp)

	cam.set_meta("local_pos", local_pos)
	cam.set_meta("local_rot", local_rot)
	return vp


func _bind_mirror_texture(glass_mesh: MeshInstance3D, vp: SubViewport) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.disable_fog = true
	mat.albedo_texture = vp.get_texture()
	# Mirror quad has full [0..1] UV (V=0 top, U=0 left -> U=1 right).
	# Flip horizontally (U -> 1 - U) so backward camera reflection reads naturally.
	mat.uv1_scale = Vector3(-1.0, 1.0, 1.0)
	mat.uv1_offset = Vector3(1.0, 0.0, 0.0)
	glass_mesh.material_override = mat


func toggle_camera() -> void:
	use_first_person = not use_first_person
	apply_camera_mode()


func apply_camera_mode() -> void:
	if first_person_cam != null:
		first_person_cam.current = use_first_person
	if chase_cam != null:
		chase_cam.current = not use_first_person
	if _rider_model != null:
		_rider_model.visible = not use_first_person


func _process(delta: float) -> void:
	if bike_body == null or delta <= 0.0:
		return

	var anim_alpha: float = 1.0 - exp(-12.0 * delta)

	# Steering fork rotation (Y axis in Godot)
	if _front_fork != null:
		_front_fork.rotation.y = deg_to_rad(-bike_body.steer_angle_deg)

	# Clutch, front brake, rear brake pedal & throttle grip
	if _clutch_lever != null:
		_clutch_lever.rotation.y = lerpf(0.0, -0.38, bike_body.clutch_lever_input)
	if _front_brake_lever != null:
		_front_brake_lever.rotation.y = lerpf(0.0, 0.38, bike_body.front_brake_input)
	if _rear_brake_pedal != null:
		_rear_brake_pedal.rotation.x = lerpf(0.0, -0.24, bike_body.rear_brake_input)
	if _throttle_grip != null:
		_throttle_grip.rotation.x = lerpf(0.0, -0.55, bike_body.throttle_input)

	# Wheels spin around X
	if _front_wheel != null:
		_front_wheel.rotation.x = -bike_body.front_wheel_spin_rad
	if _rear_wheel != null:
		_rear_wheel.rotation.x = -bike_body.rear_wheel_spin_rad

	# Side stand & Kick-starter unfolding/sweep
	if bike_body.drivetrain != null:
		if _side_stand != null:
			var stand_down: bool = bike_body.drivetrain.side_stand_down
			_side_stand.rotation.x = lerpf(_side_stand.rotation.x, 0.45 if stand_down else -1.25, anim_alpha)
		if _kick_pivot != null and _kick_arm != null:
			var unfolded: bool = bike_body.drivetrain.kick_lever_unfolded
			_kick_pivot.rotation.y = lerpf(_kick_pivot.rotation.y, 0.65 if unfolded else 0.0, anim_alpha)
			_kick_arm.rotation.x = bike_body.kick_sweep_progress * 1.45

	# Dashboard 3D LED telltales & exterior lamps
	_update_telltale_leds()

	# Articulated 3D rider (visible in TPP chase cam, hidden in FPP)
	if _rider_model != null:
		_rider_model.visible = not use_first_person
		_rider_model.set_shoulder_check_dir(shoulder_check_dir)
		_rider_model.update_pose(delta, bike_body)

	# First-person head look-ahead into corners + shoulder check + horizon stabilization
	_update_cameras(delta)

	# Throttled alternating-frame side mirrors (30 Hz each, zero waste in chase cam)
	_update_mirrors()


func _update_telltale_leds() -> void:
	var dt: Drivetrain = bike_body.drivetrain
	var ign_on: bool = dt != null and dt.ignition_on

	# Neutral green LED
	var neutral_on: bool = ign_on and dt.current_gear == 0
	_set_led_state(_neutral_led_mat, neutral_on, Color(0.10, 1.00, 0.25), Color(0.04, 0.14, 0.06), 2.8)

	# Left / Right amber blinking (dash LEDs + exterior front/rear blinkers)
	var left_blink: bool = bike_body.left_indicator_on and bike_body.indicator_blink_state
	_set_led_state(_left_turn_led_mat, left_blink, Color(1.00, 0.60, 0.05), Color(0.22, 0.12, 0.02), 2.8)
	_set_led_state(_left_blinker_mat, left_blink, Color(1.00, 0.55, 0.05), Color(0.25, 0.13, 0.02), 3.2)

	var right_blink: bool = bike_body.right_indicator_on and bike_body.indicator_blink_state
	_set_led_state(_right_turn_led_mat, right_blink, Color(1.00, 0.60, 0.05), Color(0.22, 0.12, 0.02), 2.8)
	_set_led_state(_right_blinker_mat, right_blink, Color(1.00, 0.55, 0.05), Color(0.25, 0.13, 0.02), 3.2)

	# High-beam blue LED + Headlight glow
	var high_beam: bool = ign_on and bike_body.headlight_high_beam
	_set_led_state(_highbeam_led_mat, high_beam, Color(0.15, 0.52, 1.00), Color(0.04, 0.10, 0.22), 2.8)
	if ign_on:
		_set_led_state(_headlight_mat, true, Color(1.00, 0.97, 0.88) if high_beam else Color(1.00, 0.95, 0.82),
			Color(0.32, 0.32, 0.30), 4.2 if high_beam else 2.0)
	else:
		_set_led_state(_headlight_mat, false, Color(1.00, 0.95, 0.82), Color(0.32, 0.32, 0.30), 2.0)

	# Side-Stand red warning LED
	var stand_warn: bool = ign_on and dt.side_stand_down
	_set_led_state(_sidestand_led_mat, stand_warn, Color(1.00, 0.16, 0.08), Color(0.20, 0.04, 0.03), 2.8)

	# TailBrakeGlow brightens strongly when front or rear brake is pressed
	var braking: bool = (bike_body.front_brake_input > 0.05 or bike_body.rear_brake_input > 0.05)
	if braking:
		_set_led_state(_tail_mat, true, Color(1.00, 0.10, 0.06), Color(0.28, 0.03, 0.03), 4.8)
	elif ign_on:
		_set_led_state(_tail_mat, true, Color(0.80, 0.05, 0.05), Color(0.28, 0.03, 0.03), 1.1)
	else:
		_set_led_state(_tail_mat, false, Color(0.80, 0.05, 0.05), Color(0.28, 0.03, 0.03), 1.1)


func _set_led_state(mat: StandardMaterial3D, active: bool, on_color: Color, off_albedo: Color, on_energy: float, off_energy: float = 0.0) -> void:
	if mat == null:
		return
	if active:
		mat.albedo_color = on_color
		mat.emission_enabled = true
		mat.emission = on_color
		mat.emission_energy_multiplier = on_energy
	else:
		mat.albedo_color = off_albedo
		mat.emission_enabled = off_energy > 0.0
		mat.emission = on_color
		mat.emission_energy_multiplier = off_energy


static var look_gain := 1.0
static var auto_center := true
var look := Vector2.ZERO
var looking := false
var idle := 0.0
var anchor := Vector3.ZERO
var heading := 0.0
var initialized := false

func _exit_tree() -> void:
	if is_instance_valid(chase_cam):
		chase_cam.queue_free()

func drag_view(offset: Vector2) -> void:
	idle = 0.0
	look -= offset * look_gain * TAU / get_viewport().get_visible_rect().size.x
	look.y = clampf(look.y, deg_to_rad(-35), deg_to_rad(45))

func _update_cameras(delta: float) -> void:
	var limit := deg_to_rad(125.0 if use_first_person else 160.0)
	look.x = clampf(look.x, -limit, limit)
	idle = 0.0 if looking else idle + delta
	if auto_center and idle > 2.0 and bike_body.linear_velocity.length() > 0.8:
		look *= exp(-5.0 * delta)
	if _rider_model != null:
		_rider_model.gaze = look
	var lean_rad: float = deg_to_rad(bike_body.lean_angle_deg)
	var steer_rad: float = deg_to_rad(bike_body.steer_angle_deg)
	var yaw_alpha: float = 1.0 - exp(-10.0 * delta)
	var pitch_alpha: float = 1.0 - exp(-9.0 * delta)
	var roll_alpha: float = 1.0 - exp(-8.5 * delta)
	var pos_alpha: float = 1.0 - exp(-9.0 * delta)

	if first_person_cam != null:
		# Negative Y rotation looks right (+lean_angle_deg = right turn)
		var look_ahead_yaw: float = clampf(-lean_rad * 0.30 - steer_rad * 0.20, -0.28, 0.28)
		var shoulder_yaw: float = float(-shoulder_check_dir) * 1.18
		var target_yaw: float = shoulder_yaw if shoulder_check_dir != 0 else look_ahead_yaw
		var target_pitch: float = _base_fp_rot.x - bike_body.fork_compression * 0.05 + bike_body.rear_compression * 0.02
		var target_roll: float = clampf(lean_rad * 0.35, -0.22, 0.22) if shoulder_check_dir == 0 else 0.0

		first_person_cam.rotation.y = lerpf(first_person_cam.rotation.y, target_yaw + look.x, yaw_alpha)
		first_person_cam.rotation.x = lerpf(first_person_cam.rotation.x, target_pitch + look.y, pitch_alpha)
		first_person_cam.rotation.z = lerpf(first_person_cam.rotation.z, target_roll, roll_alpha)

		var target_pos := Vector3(
			_base_fp_pos.x + clampf(lean_rad * 0.12, -0.06, 0.06),
			_base_fp_pos.y - bike_body.fork_compression * 0.03,
			_base_fp_pos.z
		)
		first_person_cam.position = first_person_cam.position.lerp(target_pos, pos_alpha)

	if chase_cam != null and chase_cam.is_inside_tree():
		var focus := bike_body.global_position + Vector3.UP * 1.22
		var forward := bike_body.global_basis.z
		var yaw := atan2(forward.x, forward.z)
		if not initialized or anchor.distance_to(focus) > 5.0:
			anchor = focus
			heading = yaw
			initialized = true
		anchor = anchor.lerp(focus, 1.0 - exp(-22.0 * delta))
		heading = lerp_angle(heading, yaw, yaw_alpha)
		var orientation := Basis.from_euler(Vector3(_base_chase_rot.x + look.y, heading + look.x, 0))
		var end := anchor + orientation.z * 3.17
		var ray := PhysicsRayQueryParameters3D.create(focus, end, 1 | 4, [bike_body.get_rid()])
		ray.hit_from_inside = true
		var hit := bike_body.get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty():
			end = focus.move_toward(end, maxf(0, focus.distance_to(hit.position) - 0.45))
		chase_cam.global_transform = Transform3D(orientation, end)


func _update_mirrors() -> void:
	var stride := maxi(mirror_update_stride, 2)
	if (stride % 2) != 0:
		stride += 1
	_mirror_frame_toggle = (_mirror_frame_toggle + 1) % stride
	var right_slot := stride >> 1
	var active_mirrors: bool = mirrors_enabled and use_first_person

	if _left_mirror_vp != null and _left_mirror_cam != null:
		if active_mirrors and _mirror_frame_toggle == 0:
			_sync_mirror_cam(_left_mirror_cam)
			_left_mirror_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		else:
			_left_mirror_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED

	if _right_mirror_vp != null and _right_mirror_cam != null:
		if active_mirrors and _mirror_frame_toggle == right_slot:
			_sync_mirror_cam(_right_mirror_cam)
			_right_mirror_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		else:
			_right_mirror_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _sync_mirror_cam(cam: Camera3D) -> void:
	if bike_body == null:
		return
	var lpos: Vector3 = cam.get_meta("local_pos", Vector3.ZERO)
	var lrot: Vector3 = cam.get_meta("local_rot", Vector3.ZERO)
	cam.global_transform = bike_body.global_transform * Transform3D(Basis.from_euler(lrot), lpos)
