class_name CockpitAnimator
extends Node

## Animates the 3D commuter bike GLB hierarchy (handlebar, clutch/brake levers,
## throttle grip, wheels, kick-starter arm, blinkers), drives First-Person / Chase
## cameras with shoulder checks, and updates optimized SubViewport side mirrors.

@export var bike_body: MotorcycleBody
@export var bike_model_root: Node3D
@export var first_person_cam: Camera3D
@export var chase_cam: Camera3D

var use_first_person: bool = true
var shoulder_check_dir: int = 0 # -1 left, 0 forward, +1 right
var mirrors_enabled: bool = true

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
var _left_blinker_mat: StandardMaterial3D
var _right_blinker_mat: StandardMaterial3D
var _headlight_mat: StandardMaterial3D
var _tail_mat: StandardMaterial3D

var _left_mirror_vp: SubViewport
var _right_mirror_vp: SubViewport
var _left_mirror_cam: Camera3D
var _right_mirror_cam: Camera3D
var _mirror_frame_toggle: int = 0

var _base_fp_rot: Vector3 = Vector3(-0.18, 0.0, 0.0)
var _base_fp_pos: Vector3 = Vector3(0.0, 1.38, -0.08)


func _ready() -> void:
	if bike_model_root != null:
		_bind_model_nodes(bike_model_root)
	_setup_cameras()
	_setup_mirrors()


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


func _setup_cameras() -> void:
	if first_person_cam == null and bike_body != null:
		first_person_cam = Camera3D.new()
		first_person_cam.name = "FirstPersonCam"
		first_person_cam.fov = 72.0
		first_person_cam.near = 0.08
		first_person_cam.far = 450.0
		first_person_cam.position = _base_fp_pos
		first_person_cam.rotation = _base_fp_rot
		bike_body.add_child(first_person_cam)

	if chase_cam == null and bike_body != null:
		chase_cam = Camera3D.new()
		chase_cam.name = "ChaseCam"
		chase_cam.fov = 66.0
		chase_cam.near = 0.1
		chase_cam.far = 500.0
		chase_cam.position = Vector3(0.0, 1.85, 3.10)
		chase_cam.rotation = Vector3(-0.22, 0.0, 0.0)
		bike_body.add_child(chase_cam)

	apply_camera_mode()


func _setup_mirrors() -> void:
	if bike_model_root == null:
		return
	var left_glass := bike_model_root.find_child("LeftMirrorGlass", true, false) as MeshInstance3D
	var right_glass := bike_model_root.find_child("RightMirrorGlass", true, false) as MeshInstance3D
	if left_glass == null or right_glass == null:
		return

	_left_mirror_vp = _create_mirror_viewport("LeftMirrorVP", Vector3(-0.32, 1.05, -0.35), Vector3(0.0, PI - 0.18, 0.0))
	_right_mirror_vp = _create_mirror_viewport("RightMirrorVP", Vector3(0.32, 1.05, -0.35), Vector3(0.0, PI + 0.18, 0.0))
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
	vp.shadow_atlas_size = 0

	var cam := Camera3D.new()
	cam.fov = 62.0
	cam.near = 0.25
	cam.far = 140.0
	cam.cull_mask = 1 # Layer 1: roads & vehicles (skip micro-props on layer 2+)
	vp.add_child(cam)
	add_child(vp)

	cam.set_meta("local_pos", local_pos)
	cam.set_meta("local_rot", local_rot)
	return vp


func _bind_mirror_texture(glass_mesh: MeshInstance3D, vp: SubViewport) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = vp.get_texture()
	# Flip horizontally so mirror reflection reads naturally
	mat.uv1_scale = Vector3(-1.0, 1.0, 1.0)
	glass_mesh.material_override = mat


func toggle_camera() -> void:
	use_first_person = not use_first_person
	apply_camera_mode()


func apply_camera_mode() -> void:
	if first_person_cam != null:
		first_person_cam.current = use_first_person
	if chase_cam != null:
		chase_cam.current = not use_first_person


func _process(delta: float) -> void:
	if bike_body == null:
		return

	# Steering fork rotation (Y axis in Godot)
	if _front_fork != null:
		_front_fork.rotation.y = deg_to_rad(-bike_body.steer_angle_deg)

	# Clutch & front brake levers
	if _clutch_lever != null:
		_clutch_lever.rotation.y = lerpf(0.0, -0.38, bike_body.clutch_lever_input)
	if _front_brake_lever != null:
		_front_brake_lever.rotation.y = lerpf(0.0, 0.38, bike_body.front_brake_input)
	if _throttle_grip != null:
		_throttle_grip.rotation.x = lerpf(0.0, -0.55, bike_body.throttle_input)

	# Wheels spin around X
	if _front_wheel != null:
		_front_wheel.rotation.x = -bike_body.front_wheel_spin_rad
	if _rear_wheel != null:
		_rear_wheel.rotation.x = -bike_body.rear_wheel_spin_rad

	# Side stand & Kick-starter unfolding/sweep
	if _side_stand != null:
		var stand_down := bike_body.drivetrain.side_stand_down
		_side_stand.rotation.x = lerpf(_side_stand.rotation.x, 0.45 if stand_down else -1.25, 10.0 * delta)
	if _kick_pivot != null and _kick_arm != null:
		var unfolded := bike_body.drivetrain.kick_lever_unfolded
		_kick_pivot.rotation.y = lerpf(_kick_pivot.rotation.y, 0.65 if unfolded else 0.0, 12.0 * delta)
		_kick_arm.rotation.x = bike_body.kick_sweep_progress * 1.45

	# First-person head look-ahead into corners + shoulder check
	if first_person_cam != null:
		var look_ahead_yaw := clampf(deg_to_rad(bike_body.lean_angle_deg) * 0.28, -0.22, 0.22)
		var shoulder_yaw := float(-shoulder_check_dir) * 1.18
		var target_yaw := shoulder_yaw if shoulder_check_dir != 0 else look_ahead_yaw
		var target_pitch := _base_fp_rot.x - bike_body.fork_compression * 0.05
		first_person_cam.rotation.y = lerpf(first_person_cam.rotation.y, target_yaw, 11.0 * delta)
		first_person_cam.rotation.x = lerpf(first_person_cam.rotation.x, target_pitch, 10.0 * delta)

	# Throttled alternating-frame side mirrors (30 Hz each, zero waste in chase cam)
	_mirror_frame_toggle = (_mirror_frame_toggle + 1) % 2
	var active_mirrors := mirrors_enabled and use_first_person
	if _left_mirror_vp != null and _left_mirror_cam != null:
		_sync_mirror_cam(_left_mirror_cam)
		_left_mirror_vp.render_target_update_mode = SubViewport.UPDATE_ONCE if (active_mirrors and _mirror_frame_toggle == 0) else SubViewport.UPDATE_DISABLED
	if _right_mirror_vp != null and _right_mirror_cam != null:
		_sync_mirror_cam(_right_mirror_cam)
		_right_mirror_vp.render_target_update_mode = SubViewport.UPDATE_ONCE if (active_mirrors and _mirror_frame_toggle == 1) else SubViewport.UPDATE_DISABLED


func _sync_mirror_cam(cam: Camera3D) -> void:
	if bike_body == null:
		return
	var lpos: Vector3 = cam.get_meta("local_pos", Vector3.ZERO)
	var lrot: Vector3 = cam.get_meta("local_rot", Vector3.ZERO)
	cam.global_transform = bike_body.global_transform * Transform3D(Basis.from_euler(lrot), lpos)
