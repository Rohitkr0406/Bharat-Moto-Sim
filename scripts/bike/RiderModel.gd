class_name RiderModel
extends Node3D

## Articulated procedural 3D commuter motorcycle rider for Third-Person (Chase) view.
## Hidden automatically in First-Person view via CockpitAnimator.apply_camera_mode().
## Features full-face helmet + tinted visor + saffron stripe, armored riding jacket,
## commuter backpack with reflective strip, jeans, boots, gloves, live handlebar-grip
## 2-bone arm IK, corner lean, head look-ahead, foot-down stance when stopped,
## kick-start right-leg sweep, and alternating leg pushes during foot-walk reverse.

var _pelvis: Node3D
var _torso_pivot: Node3D
var _head_pivot: Node3D

# Limb segment pivots (origin at proximal joint, mesh oriented along -Z or +Y via _place_segment)
var _l_upper_arm: Node3D
var _l_forearm: Node3D
var _l_glove: MeshInstance3D
var _r_upper_arm: Node3D
var _r_forearm: Node3D
var _r_glove: MeshInstance3D

var _l_thigh: Node3D
var _l_shin: Node3D
var _l_boot: Node3D
var _r_thigh: Node3D
var _r_shin: Node3D
var _r_boot: Node3D

# Optional live bike grip anchors (resolved from commuter_bike.glb)
var _grip_left_node: Node3D
var _grip_right_node: Node3D
var _shoulder_check_dir: int = 0

var _l_foot_blend: float = 1.0 # 0 = on peg, 1 = on ground
var _r_foot_blend: float = 0.0
var _smooth_lean_rad: float = 0.0
var _smooth_head_yaw: float = 0.0
var _smooth_crouch: float = 0.0

# Shared stylized-realistic PBR materials
var _mat_jacket: StandardMaterial3D
var _mat_jacket_dark: StandardMaterial3D
var _mat_saffron: StandardMaterial3D
var _mat_reflect: StandardMaterial3D
var _mat_jeans: StandardMaterial3D
var _mat_boot: StandardMaterial3D
var _mat_glove: StandardMaterial3D
var _mat_helmet: StandardMaterial3D
var _mat_visor: StandardMaterial3D
var _mat_skin: StandardMaterial3D
var _mat_pack: StandardMaterial3D


func _init() -> void:
	name = "RiderModel"
	_init_materials()
	_build_rider_hierarchy()


func _init_materials() -> void:
	_mat_jacket = StandardMaterial3D.new()
	_mat_jacket.albedo_color = Color(0.16, 0.19, 0.23) # Tactical slate riding jacket
	_mat_jacket.roughness = 0.72
	_mat_jacket.metallic = 0.05

	_mat_jacket_dark = StandardMaterial3D.new()
	_mat_jacket_dark.albedo_color = Color(0.08, 0.09, 0.11) # Armored shoulder/elbow cordura
	_mat_jacket_dark.roughness = 0.62
	_mat_jacket_dark.metallic = 0.08

	_mat_saffron = StandardMaterial3D.new()
	_mat_saffron.albedo_color = Color(0.95, 0.56, 0.06) # Bharat Moto motorsport saffron
	_mat_saffron.roughness = 0.36
	_mat_saffron.metallic = 0.12

	_mat_reflect = StandardMaterial3D.new()
	_mat_reflect.albedo_color = Color(0.86, 0.90, 0.94)
	_mat_reflect.roughness = 0.18
	_mat_reflect.metallic = 0.85

	_mat_jeans = StandardMaterial3D.new()
	_mat_jeans.albedo_color = Color(0.13, 0.18, 0.29) # Deep indigo riding denim
	_mat_jeans.roughness = 0.88
	_mat_jeans.metallic = 0.0

	_mat_boot = StandardMaterial3D.new()
	_mat_boot.albedo_color = Color(0.09, 0.08, 0.08) # Leather riding boot
	_mat_boot.roughness = 0.48
	_mat_boot.metallic = 0.08

	_mat_glove = StandardMaterial3D.new()
	_mat_glove.albedo_color = Color(0.10, 0.10, 0.12)
	_mat_glove.roughness = 0.44
	_mat_glove.metallic = 0.12

	_mat_helmet = StandardMaterial3D.new()
	_mat_helmet.albedo_color = Color(0.11, 0.13, 0.16) # Glossy gunmetal full-face helmet
	_mat_helmet.roughness = 0.18
	_mat_helmet.metallic = 0.35
	_mat_helmet.clearcoat_enabled = true
	_mat_helmet.clearcoat = 0.90
	_mat_helmet.clearcoat_roughness = 0.08

	_mat_visor = StandardMaterial3D.new()
	_mat_visor.albedo_color = Color(0.05, 0.07, 0.10) # Dark tinted reflective visor
	_mat_visor.roughness = 0.04
	_mat_visor.metallic = 0.92
	_mat_visor.clearcoat_enabled = true
	_mat_visor.clearcoat = 1.0

	_mat_skin = StandardMaterial3D.new()
	_mat_skin.albedo_color = Color(0.62, 0.44, 0.32)
	_mat_skin.roughness = 0.72

	_mat_pack = StandardMaterial3D.new()
	_mat_pack.albedo_color = Color(0.11, 0.12, 0.14) # Commuter backpack
	_mat_pack.roughness = 0.80


func bind_bike_model(bike_model_root: Node3D) -> void:
	if bike_model_root == null:
		return
	_grip_left_node = bike_model_root.find_child("GripLeft", true, false) as Node3D
	_grip_right_node = bike_model_root.find_child("ThrottleGrip", true, false) as Node3D


func set_shoulder_check_dir(dir: int) -> void:
	_shoulder_check_dir = clampi(dir, -1, 1)


func _make_capsule_mesh(radius: float, height: float, mat: Material, radial_segs: int = 10) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = radius
	cap.height = height
	cap.radial_segments = radial_segs
	cap.rings = 4
	mi.mesh = cap
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return mi


func _make_box_mesh(size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = size
	mi.mesh = bx
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return mi


func _make_sphere_mesh(radius: float, height: float, mat: Material, radial_segs: int = 14, rings: int = 8) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = radius
	sp.height = height
	sp.radial_segments = radial_segs
	sp.rings = rings
	mi.mesh = sp
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return mi


func _make_segment_node(radius: float, mat: Material, joint_radius: float = 0.0) -> Node3D:
	# Local +Y runs from 0 (start joint) to 1 (end joint) scaled cleanly by _place_segment
	var root := Node3D.new()
	var body := _make_capsule_mesh(radius, 1.0, mat, 10)
	body.name = "Mesh"
	body.position = Vector3(0.0, 0.5, 0.0)
	root.add_child(body)
	if joint_radius > 0.0:
		var j := _make_sphere_mesh(joint_radius, joint_radius * 2.0, mat, 10, 6)
		j.position = Vector3.ZERO
		root.add_child(j)
	return root


func _build_boot() -> Node3D:
	var b := Node3D.new()
	var sole := _make_box_mesh(Vector3(0.105, 0.04, 0.23), _mat_jacket_dark)
	sole.position = Vector3(0.0, 0.02, -0.04)
	b.add_child(sole)
	var upper := _make_box_mesh(Vector3(0.095, 0.095, 0.19), _mat_boot)
	upper.position = Vector3(0.0, 0.075, -0.03)
	b.add_child(upper)
	var cuff := _make_capsule_mesh(0.048, 0.14, _mat_boot, 10)
	cuff.position = Vector3(0.0, 0.14, 0.02)
	b.add_child(cuff)
	return b


func _build_rider_hierarchy() -> void:
	# Seated pelvis positioned over commuter RiderSeat (Godot: seat center ~(0, 0.74, 0.34), top ~0.79)
	_pelvis = Node3D.new()
	_pelvis.name = "Pelvis"
	_pelvis.position = Vector3(0.0, 0.85, 0.24)
	add_child(_pelvis)

	var hip_mesh := _make_capsule_mesh(0.135, 0.34, _mat_jeans, 12)
	hip_mesh.rotation.z = PI * 0.5
	_pelvis.add_child(hip_mesh)

	var belt := _make_box_mesh(Vector3(0.31, 0.055, 0.23), _mat_jacket_dark)
	belt.position = Vector3(0.0, 0.06, 0.0)
	_pelvis.add_child(belt)

	# Torso pivot at lower back, leans forward naturally toward commuter handlebars
	_torso_pivot = Node3D.new()
	_torso_pivot.name = "TorsoPivot"
	_torso_pivot.position = Vector3(0.0, 0.07, 0.01)
	_torso_pivot.rotation.x = -0.34 # Lean forward ~19 deg toward bars
	_pelvis.add_child(_torso_pivot)

	var waist := _make_box_mesh(Vector3(0.29, 0.22, 0.20), _mat_jacket)
	waist.position = Vector3(0.0, 0.12, 0.0)
	_torso_pivot.add_child(waist)

	var chest := _make_box_mesh(Vector3(0.36, 0.28, 0.23), _mat_jacket)
	chest.position = Vector3(0.0, 0.33, -0.01)
	_torso_pivot.add_child(chest)

	# Saffron racing shoulder stripes & back panel (visible unmistakably from Chase Cam!)
	var back_stripe := _make_box_mesh(Vector3(0.22, 0.055, 0.03), _mat_saffron)
	back_stripe.position = Vector3(0.0, 0.42, 0.105)
	_torso_pivot.add_child(back_stripe)

	for side: float in [-1.0, 1.0]:
		var sh_pad := _make_sphere_mesh(0.078, 0.145, _mat_jacket_dark, 10, 8)
		sh_pad.position = Vector3(side * 0.195, 0.43, -0.01)
		_torso_pivot.add_child(sh_pad)

		var sh_accent := _make_box_mesh(Vector3(0.065, 0.025, 0.14), _mat_saffron)
		sh_accent.position = Vector3(side * 0.18, 0.48, -0.01)
		_torso_pivot.add_child(sh_accent)

	# Commuter slim backpack with crisp reflective safety stripe
	var pack := _make_box_mesh(Vector3(0.26, 0.34, 0.12), _mat_pack)
	pack.position = Vector3(0.0, 0.28, 0.155)
	_torso_pivot.add_child(pack)

	var pack_top := _make_box_mesh(Vector3(0.22, 0.07, 0.10), _mat_jacket_dark)
	pack_top.position = Vector3(0.0, 0.46, 0.145)
	_torso_pivot.add_child(pack_top)

	var refl := _make_box_mesh(Vector3(0.20, 0.024, 0.012), _mat_reflect)
	refl.position = Vector3(0.0, 0.20, 0.218)
	_torso_pivot.add_child(refl)

	var pack_saffron := _make_box_mesh(Vector3(0.04, 0.26, 0.014), _mat_saffron)
	pack_saffron.position = Vector3(0.0, 0.29, 0.217)
	_torso_pivot.add_child(pack_saffron)

	# Neck collar
	var neck := _make_capsule_mesh(0.055, 0.11, _mat_skin, 10)
	neck.position = Vector3(0.0, 0.51, -0.015)
	_torso_pivot.add_child(neck)

	var collar := _make_capsule_mesh(0.076, 0.06, _mat_jacket_dark, 10)
	collar.position = Vector3(0.0, 0.48, -0.01)
	_torso_pivot.add_child(collar)

	# Head + Glossy Full-Face Helmet + Curved Tinted Visor + Motorsport Stripe + Rear Spoiler
	_head_pivot = Node3D.new()
	_head_pivot.name = "HeadPivot"
	_head_pivot.position = Vector3(0.0, 0.57, -0.02)
	_head_pivot.rotation.x = 0.28 # Counter torso forward lean so rider looks straight ahead
	_torso_pivot.add_child(_head_pivot)

	var shell := _make_sphere_mesh(0.134, 0.270, _mat_helmet, 18, 12)
	shell.position = Vector3(0.0, 0.055, 0.0)
	_head_pivot.add_child(shell)

	var chin := _make_box_mesh(Vector3(0.155, 0.082, 0.11), _mat_helmet)
	chin.position = Vector3(0.0, -0.015, -0.062)
	chin.rotation.x = -0.18
	_head_pivot.add_child(chin)

	var visor := _make_sphere_mesh(0.128, 0.118, _mat_visor, 16, 8)
	visor.position = Vector3(0.0, 0.056, -0.022)
	visor.scale = Vector3(0.99, 0.68, 0.98)
	_head_pivot.add_child(visor)

	# Flush saffron racing stripe curving tightly across helmet crown
	var stripe_top := _make_sphere_mesh(0.136, 0.274, _mat_saffron, 14, 10)
	stripe_top.position = Vector3(0.0, 0.055, 0.0)
	stripe_top.scale = Vector3(0.16, 1.0, 0.99)
	_head_pivot.add_child(stripe_top)

	var spoiler := _make_box_mesh(Vector3(0.125, 0.020, 0.070), _mat_jacket_dark)
	spoiler.position = Vector3(0.0, 0.082, 0.105)
	spoiler.rotation.x = 0.36
	_head_pivot.add_child(spoiler)

	var back_vent := _make_box_mesh(Vector3(0.095, 0.018, 0.014), _mat_reflect)
	back_vent.position = Vector3(0.0, 0.005, 0.118)
	_head_pivot.add_child(back_vent)

	# Arms & Gloves (placed directly in RiderModel space via analytical 2-bone IK)
	_l_upper_arm = _make_segment_node(0.056, _mat_jacket, 0.056)
	_l_forearm = _make_segment_node(0.046, _mat_jacket_dark, 0.048)
	_l_glove = _make_sphere_mesh(0.044, 0.10, _mat_glove, 10, 6)
	add_child(_l_upper_arm)
	add_child(_l_forearm)
	add_child(_l_glove)

	_r_upper_arm = _make_segment_node(0.056, _mat_jacket, 0.056)
	_r_forearm = _make_segment_node(0.046, _mat_jacket_dark, 0.048)
	_r_glove = _make_sphere_mesh(0.044, 0.10, _mat_glove, 10, 6)
	add_child(_r_upper_arm)
	add_child(_r_forearm)
	add_child(_r_glove)

	# Legs & Riding Boots (placed in RiderModel space via analytical 2-bone IK)
	_l_thigh = _make_segment_node(0.072, _mat_jeans, 0.072)
	_l_shin = _make_segment_node(0.058, _mat_jeans, 0.058)
	_l_boot = _build_boot()
	add_child(_l_thigh)
	add_child(_l_shin)
	add_child(_l_boot)

	_r_thigh = _make_segment_node(0.072, _mat_jeans, 0.072)
	_r_shin = _make_segment_node(0.058, _mat_jeans, 0.058)
	_r_boot = _build_boot()
	add_child(_r_thigh)
	add_child(_r_shin)
	add_child(_r_boot)


func _solve_two_bone_ik(origin: Vector3, target: Vector3, len1: float, len2: float, pole_dir: Vector3) -> Vector3:
	var to_t := target - origin
	var dist := to_t.length()
	var min_d := absf(len1 - len2) + 0.02
	var max_d := (len1 + len2) - 0.008
	dist = clampf(dist, min_d, max_d)
	var fwd := to_t.normalized() if to_t.length_squared() > 1e-6 else Vector3.DOWN

	var cos_a := clampf((len1 * len1 + dist * dist - len2 * len2) / (2.0 * len1 * dist), -1.0, 1.0)
	var along := cos_a * len1
	var perp := sqrt(maxf(0.0, len1 * len1 - along * along))

	var bend := pole_dir - fwd * pole_dir.dot(fwd)
	if bend.length_squared() < 1e-6:
		bend = Vector3.RIGHT.cross(fwd)
	bend = bend.normalized()
	return origin + fwd * along + bend * perp


func _place_segment(seg: Node3D, a: Vector3, b: Vector3) -> void:
	var delta := b - a
	var length := delta.length()
	if length < 0.005:
		return
	var y_axis := delta / length
	var ref := Vector3.FORWARD if absf(y_axis.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var x_axis := ref.cross(y_axis).normalized()
	var z_axis := x_axis.cross(y_axis).normalized()
	seg.transform = Transform3D(Basis(x_axis, y_axis, z_axis), a)
	var mesh := seg.get_node_or_null("Mesh") as MeshInstance3D
	if mesh != null:
		mesh.scale = Vector3(1.0, length, 1.0)
		mesh.position = Vector3(0.0, length * 0.5, 0.0)


func _get_grip_local(side: int, steer_deg: float) -> Vector3:
	var node: Node3D = _grip_left_node if side < 0 else _grip_right_node
	if node != null and is_inside_tree() and get_parent() is Node3D:
		var parent_3d := get_parent() as Node3D
		return parent_3d.to_local(node.global_position)
	# Calibrated fallback matching commuter_bike.glb handlebar sweep & steering pivot (0, 0, -0.44)
	var pivot := Vector3(0.0, 0.0, -0.44)
	var base := Vector3(float(side) * 0.31, 0.96, -0.35)
	var rot := Basis(Vector3.UP, deg_to_rad(-steer_deg))
	return pivot + rot * (base - pivot)


var gaze := Vector2.ZERO

func update_pose(delta: float, bike_body: MotorcycleBody) -> void:
	if bike_body == null:
		return
	var dt := maxf(delta, 0.001)
	var blend := 1.0 - exp(-10.0 * dt)

	var lean_rad := deg_to_rad(bike_body.lean_angle_deg)
	var steer_deg := bike_body.steer_angle_deg
	var walking := bike_body.walking_backward
	var speed_kmh := bike_body.speed_kmh
	var kick_prog := bike_body.kick_sweep_progress

	# Extra sporty body lean into corners + slight aero tuck at highway speed
	var target_body_lean := clampf(lean_rad * 0.22, -0.18, 0.18) if not walking else 0.0
	_smooth_lean_rad = lerpf(_smooth_lean_rad, target_body_lean, blend)

	var target_crouch := clampf((speed_kmh - 25.0) / 70.0, 0.0, 1.0) * 0.14
	if walking:
		target_crouch = -0.10 # Slightly upright when walking bike backward
	_smooth_crouch = lerpf(_smooth_crouch, target_crouch, blend)

	var pelvis_bob := (0.018 * absf(sin(bike_body.walk_step_phase))) if walking else 0.0
	_pelvis.position = Vector3(
		_smooth_lean_rad * 0.18,
		0.85 + pelvis_bob - _smooth_crouch * 0.12,
		0.24 + (0.03 if walking else 0.0)
	)
	var turn := clampf(_smooth_head_yaw + gaze.x, -1.396, 1.396)
	_torso_pivot.rotation = Vector3(-0.34 - _smooth_crouch, clampf(gaze.x - turn, -0.32, 0.32) if absf(gaze.x) > 1.396 else 0.0, -_smooth_lean_rad)

	# Head looks smoothly into turn or checks over shoulder
	var look_yaw := clampf(-lean_rad * 0.32 - deg_to_rad(steer_deg) * 0.22, -0.34, 0.34)
	if _shoulder_check_dir != 0:
		look_yaw = float(-_shoulder_check_dir) * 1.10
	_smooth_head_yaw = lerpf(_smooth_head_yaw, look_yaw, blend)
	_head_pivot.rotation = Vector3(0.28 + _smooth_crouch * 0.85 + gaze.y, turn, _smooth_lean_rad * 0.55)

	# Resolve shoulder world-local positions inside RiderModel space
	var t_basis := _pelvis.transform.basis * _torso_pivot.transform.basis
	var t_origin := _pelvis.transform.origin + _pelvis.transform.basis * _torso_pivot.transform.origin
	var l_shoulder := t_origin + t_basis * Vector3(-0.195, 0.43, -0.01)
	var r_shoulder := t_origin + t_basis * Vector3(0.195, 0.43, -0.01)

	# Arms IK locked to actual turning handlebar grips
	var l_grip := _get_grip_local(-1, steer_deg) + Vector3(0.0, 0.025, 0.02)
	var r_grip := _get_grip_local(1, steer_deg) + Vector3(0.0, 0.025, 0.02)

	var l_elbow := _solve_two_bone_ik(l_shoulder, l_grip, 0.29, 0.28, Vector3(-0.75, -0.55, 0.35))
	var r_elbow := _solve_two_bone_ik(r_shoulder, r_grip, 0.29, 0.28, Vector3(0.75, -0.55, 0.35))
	_place_segment(_l_upper_arm, l_shoulder, l_elbow)
	_place_segment(_l_forearm, l_elbow, l_grip)
	_l_glove.position = l_grip
	_place_segment(_r_upper_arm, r_shoulder, r_elbow)
	_place_segment(_r_forearm, r_elbow, r_grip)
	_r_glove.position = r_grip

	# Foot targets: pegs vs ground vs alternating walk-backward pushes vs kick-start sweep
	var l_hip := _pelvis.position + Vector3(-0.125, -0.01, 0.0)
	var r_hip := _pelvis.position + Vector3(0.125, -0.01, 0.0)

	var l_peg := Vector3(-0.22, 0.31, 0.06)
	var r_peg := Vector3(0.22, 0.31, 0.06)
	var l_ground := Vector3(-0.30, 0.01, 0.14)
	var r_ground := Vector3(0.30, 0.01, 0.14)

	var stopped := speed_kmh < 2.2 or bike_body.foot_down_active
	var target_l_down := 1.0 if (stopped or walking) else 0.0
	var target_r_down := 1.0 if (walking or (stopped and bike_body.tip_over_risk > 0.25)) else 0.0
	_l_foot_blend = lerpf(_l_foot_blend, target_l_down, 1.0 - exp(-8.0 * dt))
	_r_foot_blend = lerpf(_r_foot_blend, target_r_down, 1.0 - exp(-8.0 * dt))

	var l_foot := l_peg.lerp(l_ground, _l_foot_blend)
	var r_foot := r_peg.lerp(r_ground, _r_foot_blend)

	var l_foot_pitch := 0.0
	var r_foot_pitch := 0.0
	if walking:
		# Alternating left/right backward push stride
		var ph := bike_body.walk_step_phase
		var l_step := sin(ph)
		var r_step := sin(ph + PI)
		l_foot += Vector3(-0.02, maxf(0.0, l_step) * 0.085, l_step * 0.18)
		r_foot += Vector3(0.02, maxf(0.0, r_step) * 0.085, r_step * 0.18)
		l_foot_pitch = -l_step * 0.25
		r_foot_pitch = -r_step * 0.25
	elif kick_prog > 0.02:
		# Right leg follows kick-starter sweep down briskly
		r_foot = Vector3(0.28, lerpf(0.56, 0.16, kick_prog), lerpf(0.18, 0.22, kick_prog))
		r_foot_pitch = -0.35 * kick_prog

	var l_knee := _solve_two_bone_ik(l_hip, l_foot + Vector3(0.0, 0.07, 0.0), 0.42, 0.41, Vector3(-0.32, 0.15, -0.95))
	var r_knee := _solve_two_bone_ik(r_hip, r_foot + Vector3(0.0, 0.07, 0.0), 0.42, 0.41, Vector3(0.32, 0.15, -0.95))
	_place_segment(_l_thigh, l_hip, l_knee)
	_place_segment(_l_shin, l_knee, l_foot + Vector3(0.0, 0.06, 0.0))
	_l_boot.position = l_foot
	_l_boot.rotation = Vector3(l_foot_pitch, 0.08 if _l_foot_blend > 0.3 else 0.0, 0.0)

	_place_segment(_r_thigh, r_hip, r_knee)
	_place_segment(_r_shin, r_knee, r_foot + Vector3(0.0, 0.06, 0.0))
	_r_boot.position = r_foot
	_r_boot.rotation = Vector3(r_foot_pitch, -0.08 if _r_foot_blend > 0.3 else 0.0, 0.0)
