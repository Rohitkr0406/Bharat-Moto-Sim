class_name GarageShowroom
extends Node3D

## Live 3D Concrete & Steel Motorsport Workshop Bay behind the Main Menu.
## Displays commuter_bike.glb on a rotating matte-asphalt turntable with painted
## saffron (#F59E0B) & white (#E5E7EB) motorsport markings, structural steel columns,
## overhead warm LED strips, warm key light, and cool steel rim light.

const BIKE_MODEL_PATH := "res://assets/models/commuter_bike.glb"

var _world_env: WorldEnvironment
var _cam: Camera3D
var _turntable_pivot: Node3D
var _bike_inst: Node3D

var _active: bool = true
var _orbit_time: float = 0.0
var _target_yaw: float = 2.52
var _target_pitch: float = -0.16
var _target_dist: float = 2.85
var _target_look: Vector3 = Vector3(0.24, 0.72, 0.17)

var _cur_yaw: float = 2.52
var _cur_pitch: float = -0.16
var _cur_dist: float = 2.85
var _cur_look: Vector3 = Vector3(0.24, 0.72, 0.17)
var _user_yaw_offset: float = 0.0


func _ready() -> void:
	_build_environment()
	_build_workshop_bay()
	_build_lighting()
	_build_bike()
	_build_camera()
	_update_camera(1.0)
	set_showroom_active(true)


func _exit_tree() -> void:
	if _world_env != null and is_instance_valid(_world_env) and _world_env.get_parent() == null:
		_world_env.queue_free()


func set_showroom_active(active: bool) -> void:
	_active = active
	visible = active
	set_process(active)
	if _cam != null:
		_cam.current = active
	if _world_env != null:
		if active and _world_env.get_parent() == null:
			add_child(_world_env)
		elif not active and _world_env.get_parent() == self:
			remove_child(_world_env)


func set_camera_preset(preset_id: String) -> void:
	match preset_id:
		"career":
			_target_yaw = 2.18
			_target_pitch = -0.15
			_target_dist = 2.82
			_target_look = Vector3(0.20, 0.71, 0.12)
		"rto":
			_target_yaw = 1.70
			_target_pitch = -0.13
			_target_dist = 2.92
			_target_look = Vector3(0.08, 0.70, 0.18)
		_:
			# Dramatic front-right 3/4 hero angle positioned slightly right-of-center
			_target_yaw = 2.52
			_target_pitch = -0.16
			_target_dist = 2.85
			_target_look = Vector3(0.24, 0.72, 0.17)


func add_orbit_drag(delta_x: float) -> void:
	_user_yaw_offset = clampf(_user_yaw_offset - delta_x * 0.006, -1.2, 1.2)


func _process(delta: float) -> void:
	if not _active:
		return
	_orbit_time += delta
	if _turntable_pivot != null:
		_turntable_pivot.rotate_y(deg_to_rad(9.5) * delta)
	_user_yaw_offset = lerpf(_user_yaw_offset, 0.0, clampf(delta * 0.55, 0.0, 1.0))
	_update_camera(clampf(delta * 4.2, 0.0, 1.0))


func _update_camera(blend: float) -> void:
	if _cam == null:
		return
	_cur_yaw = lerpf(_cur_yaw, _target_yaw + _user_yaw_offset, blend)
	_cur_pitch = lerpf(_cur_pitch, _target_pitch, blend)
	_cur_dist = lerpf(_cur_dist, _target_dist, blend)
	_cur_look = _cur_look.lerp(_target_look, blend)

	var sway_yaw := sin(_orbit_time * 0.30) * 0.08
	var sway_pitch := sin(_orbit_time * 0.45) * 0.018
	var yaw := _cur_yaw + sway_yaw
	var pitch := _cur_pitch + sway_pitch

	var offset := Vector3(
		sin(yaw) * cos(pitch),
		-sin(pitch),
		cos(yaw) * cos(pitch)
	) * _cur_dist
	_cam.global_position = _cur_look + offset
	_cam.look_at(_cur_look, Vector3.UP)


func _build_environment() -> void:
	_world_env = WorldEnvironment.new()
	_world_env.name = "ShowroomEnv"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.102, 0.114, 0.141) # #1A1D24
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.36, 0.42)
	env.ambient_light_energy = 1.05
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.08
	env.glow_enabled = true
	env.glow_intensity = 0.25
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 1.15
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.16
	env.fog_enabled = true
	env.fog_light_color = Color(0.12, 0.135, 0.165)
	env.fog_density = 0.016
	_world_env.environment = env


func _make_box(box_name: String, sz: Vector3, pos: Vector3, mat: Material, parent_node: Node3D = self) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = sz
	var mi := MeshInstance3D.new()
	mi.name = box_name
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent_node.add_child(mi)
	return mi


func _build_workshop_bay() -> void:
	# Textured concrete bay floor (#242830 base tinted over PBR concrete)
	var concrete_mat := StandardMaterial3D.new()
	concrete_mat.albedo_color = Color(0.24, 0.27, 0.32)
	concrete_mat.metallic = 0.10
	concrete_mat.roughness = 0.68
	if ResourceLoader.exists("res://assets/textures/pbr/concrete_clean.png"):
		concrete_mat.albedo_texture = load("res://assets/textures/pbr/concrete_clean.png") as Texture2D
	if ResourceLoader.exists("res://assets/textures/pbr/concrete_normal.png"):
		concrete_mat.normal_enabled = true
		concrete_mat.normal_texture = load("res://assets/textures/pbr/concrete_normal.png") as Texture2D
		concrete_mat.normal_scale = 0.65
	concrete_mat.uv1_scale = Vector3(4.0, 4.0, 1.0)

	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(16.0, 0.12, 16.0)
	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "GarageConcreteFloor"
	floor_mi.mesh = floor_mesh
	floor_mi.material_override = concrete_mat
	floor_mi.position = Vector3(0.0, -0.06, 0.0)
	add_child(floor_mi)

	# Dark industrial garage walls (#1A1D24)
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.102, 0.114, 0.141) # #1A1D24
	wall_mat.metallic = 0.15
	wall_mat.roughness = 0.72

	_make_box("BayWallNorth", Vector3(16.0, 6.0, 0.3), Vector3(0.0, 3.0, -6.2), wall_mat)
	_make_box("BayWallSouth", Vector3(16.0, 6.0, 0.3), Vector3(0.0, 3.0, 6.8), wall_mat)
	_make_box("BayWallWest", Vector3(0.3, 6.0, 14.0), Vector3(-6.4, 3.0, 0.2), wall_mat)
	_make_box("BayWallEast", Vector3(0.3, 6.0, 14.0), Vector3(6.4, 3.0, 0.2), wall_mat)
	_make_box("BayCeiling", Vector3(16.0, 0.25, 14.0), Vector3(0.0, 5.4, 0.2), wall_mat)

	# Structural steel columns & overhead roof beams
	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.18, 0.205, 0.245)
	steel_mat.metallic = 0.78
	steel_mat.roughness = 0.38

	for cx: float in [-4.5, 0.0, 4.5]:
		_make_box("SteelColN_%d" % int(cx + 5), Vector3(0.28, 5.4, 0.32), Vector3(cx, 2.7, -5.92), steel_mat)
	for cz: float in [-3.6, 0.0, 3.6]:
		_make_box("SteelColW_%d" % int(cz + 5), Vector3(0.32, 5.4, 0.28), Vector3(-6.12, 2.7, cz), steel_mat)
		_make_box("SteelColE_%d" % int(cz + 5), Vector3(0.32, 5.4, 0.28), Vector3(6.12, 2.7, cz), steel_mat)
		_make_box("RoofTruss_%d" % int(cz + 5), Vector3(12.6, 0.22, 0.24), Vector3(0.0, 5.15, cz), steel_mat)

	# Painted concrete floor safety border stripes (#F59E0B & #E5E7EB)
	var saffron_mat := StandardMaterial3D.new()
	saffron_mat.albedo_color = Color(0.961, 0.620, 0.043) # #F59E0B
	saffron_mat.roughness = 0.62

	var white_paint_mat := StandardMaterial3D.new()
	white_paint_mat.albedo_color = Color(0.898, 0.906, 0.922) # #E5E7EB
	white_paint_mat.roughness = 0.65

	_make_box("BayStripeN", Vector3(5.6, 0.004, 0.08), Vector3(0.0, 0.002, -3.2), saffron_mat)
	_make_box("BayStripeW", Vector3(0.08, 0.004, 5.6), Vector3(-2.8, 0.002, -0.4), white_paint_mat)
	_make_box("BayStripeE", Vector3(0.08, 0.004, 5.6), Vector3(2.8, 0.002, -0.4), white_paint_mat)

	# Overhead warm LED strip light fixtures
	var led_mat := StandardMaterial3D.new()
	led_mat.albedo_color = Color(1.0, 0.95, 0.86)
	led_mat.emission_enabled = true
	led_mat.emission = Color(1.0, 0.92, 0.78)
	led_mat.emission_energy_multiplier = 2.0

	for lz: float in [-2.2, 0.6, 3.2]:
		_make_box("CeilingLightHousing_%d" % int(lz * 10), Vector3(3.6, 0.08, 0.22), Vector3(0.0, 4.96, lz), steel_mat)
		_make_box("CeilingLEDStrip_%d" % int(lz * 10), Vector3(3.4, 0.03, 0.14), Vector3(0.0, 4.91, lz), led_mat)

	# Low-profile brushed steel turntable collar
	var collar_mesh := CylinderMesh.new()
	collar_mesh.top_radius = 1.88
	collar_mesh.bottom_radius = 2.02
	collar_mesh.height = 0.07
	collar_mesh.radial_segments = 40
	var collar_mi := MeshInstance3D.new()
	collar_mi.name = "TurntableSteelCollar"
	collar_mi.mesh = collar_mesh
	collar_mi.material_override = steel_mat
	collar_mi.position = Vector3(0.0, 0.035, 0.0)
	add_child(collar_mi)

	# Rotating dark asphalt/steel turntable deck
	_turntable_pivot = Node3D.new()
	_turntable_pivot.name = "TurntablePivot"
	_turntable_pivot.position = Vector3(0.0, 0.07, 0.0)
	add_child(_turntable_pivot)

	var deck_mesh := CylinderMesh.new()
	deck_mesh.top_radius = 1.82
	deck_mesh.bottom_radius = 1.84
	deck_mesh.height = 0.03
	deck_mesh.radial_segments = 40
	var deck_mat := StandardMaterial3D.new()
	deck_mat.albedo_color = Color(0.11, 0.125, 0.15)
	deck_mat.metallic = 0.22
	deck_mat.roughness = 0.66
	var deck_mi := MeshInstance3D.new()
	deck_mi.name = "TurntableAsphaltDeck"
	deck_mi.mesh = deck_mesh
	deck_mi.material_override = deck_mat
	deck_mi.position = Vector3(0.0, 0.015, 0.0)
	_turntable_pivot.add_child(deck_mi)

	# Painted saffron & white motorsport turntable stripes on top of deck
	_make_box("DeckCenterLine", Vector3(0.06, 0.004, 3.1), Vector3(0.0, 0.032, 0.0), white_paint_mat, _turntable_pivot)
	_make_box("DeckStripeL", Vector3(0.09, 0.004, 2.6), Vector3(-0.68, 0.032, 0.0), saffron_mat, _turntable_pivot)
	_make_box("DeckStripeR", Vector3(0.09, 0.004, 2.6), Vector3(0.68, 0.032, 0.0), saffron_mat, _turntable_pivot)
	_make_box("DeckStopBarF", Vector3(1.1, 0.004, 0.08), Vector3(0.0, 0.032, -1.25), saffron_mat, _turntable_pivot)
	_make_box("DeckStopBarR", Vector3(1.1, 0.004, 0.08), Vector3(0.0, 0.032, 1.25), white_paint_mat, _turntable_pivot)


func _build_lighting() -> void:
	# Warm front-right key light (illuminates bike & concrete bay cleanly)
	var key_light := SpotLight3D.new()
	key_light.name = "WorkshopWarmKeySpot"
	key_light.light_color = Color(1.0, 0.92, 0.80)
	key_light.light_energy = 5.5
	key_light.spot_range = 14.0
	key_light.spot_angle = 52.0
	key_light.spot_attenuation = 0.65
	key_light.shadow_enabled = false
	key_light.position = Vector3(2.8, 3.9, 3.5)
	add_child(key_light)
	key_light.look_at(Vector3(0.0, 0.72, 0.0), Vector3.UP)

	# Secondary warm overhead workshop light
	var top_key := DirectionalLight3D.new()
	top_key.name = "WorkshopOverheadKey"
	top_key.light_color = Color(1.0, 0.95, 0.88)
	top_key.light_energy = 1.05
	top_key.shadow_enabled = false
	top_key.rotation_degrees = Vector3(-56.0, 28.0, 0.0)
	add_child(top_key)

	# Cool steel rear-left rim light (crisp mechanical edge highlights, zero neon)
	var steel_rim := SpotLight3D.new()
	steel_rim.name = "SteelRimSpot"
	steel_rim.light_color = Color(0.76, 0.85, 0.98)
	steel_rim.light_energy = 4.6
	steel_rim.spot_range = 12.0
	steel_rim.spot_angle = 48.0
	steel_rim.shadow_enabled = false
	steel_rim.position = Vector3(-3.0, 2.5, -3.2)
	add_child(steel_rim)
	steel_rim.look_at(Vector3(0.0, 0.75, 0.0), Vector3.UP)

	# Balanced bay bounce fill
	var fill := OmniLight3D.new()
	fill.name = "BayBounceFill"
	fill.light_color = Color(0.84, 0.87, 0.92)
	fill.light_energy = 1.25
	fill.omni_range = 12.0
	fill.shadow_enabled = false
	fill.position = Vector3(-1.8, 2.4, 2.2)
	add_child(fill)


func _build_bike() -> void:
	if _turntable_pivot == null:
		return
	var ps := load(BIKE_MODEL_PATH) as PackedScene
	if ps == null:
		return
	_bike_inst = ps.instantiate() as Node3D
	if _bike_inst == null:
		return
	_bike_inst.name = "ShowroomBike"
	_bike_inst.position = Vector3(0.0, 0.03, 0.0)
	_bike_inst.rotation.y = 0.0
	_turntable_pivot.add_child(_bike_inst)

	# Subtle parked running-lamp look on headlight & tail lamp
	var hl := _bike_inst.find_child("HeadlightGlow", true, false) as MeshInstance3D
	if hl != null and hl.get_active_material(0) != null:
		var hl_mat := hl.get_active_material(0).duplicate() as StandardMaterial3D
		if hl_mat != null:
			hl_mat.emission_enabled = true
			hl_mat.emission = Color(1.0, 0.94, 0.82)
			hl_mat.emission_energy_multiplier = 1.8
			hl.material_override = hl_mat

	var tl := _bike_inst.find_child("TailBrakeGlow", true, false) as MeshInstance3D
	if tl != null and tl.get_active_material(0) != null:
		var tl_mat := tl.get_active_material(0).duplicate() as StandardMaterial3D
		if tl_mat != null:
			tl_mat.emission_enabled = true
			tl_mat.emission = Color(0.95, 0.14, 0.08)
			tl_mat.emission_energy_multiplier = 1.5
			tl.material_override = tl_mat


func _build_camera() -> void:
	_cam = Camera3D.new()
	_cam.name = "ShowroomCamera"
	_cam.fov = 40.0
	_cam.near = 0.1
	_cam.far = 50.0
	add_child(_cam)
