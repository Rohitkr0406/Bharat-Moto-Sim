class_name WorldBuilder
extends RideBuilder

## Renderer-only authoring helpers. Runtime assembly is inherited from RideBuilder.
const TEX_ASPHALT: String = "asphalt_road.png"
const TEX_DUST_COBBLE: String = "gali_cobble_dust.png"
const TEX_RTO_SIGN: String = "rto_figure8_sign.png"

const FREE_ROAM_RTO_ORIGIN: Vector3 = Vector3(65.0, 0.0, -25.0)
const FREE_ROAM_CITY_ORIGIN: Vector3 = Vector3(0.0, 0.0, -110.0)
const FREE_ROAM_DALDALI_ORIGIN: Vector3 = Vector3(640.0, 0.0, -340.0)
const FREE_ROAM_MARINE_DRIVE_ORIGIN: Vector3 = Vector3(-196.0, 0.0, -1950.0)
const FREE_ROAM_HIGHWAY_ORIGIN: Vector3 = FREE_ROAM_MARINE_DRIVE_ORIGIN


static var graphics_quality: String:
	get: return RideBuilder.density_preset()
	set(value): RideBuilder.set_density(value)
static var quality_preset: String:
	get: return RideBuilder.quality()
	set(value): RideBuilder.set_quality(value)
static var time_of_day: String:
	get: return RideBuilder.mood()
	set(value): RideBuilder.set_mood(value)


static func apply_quality_to_env_and_sun(env: Environment, sun: DirectionalLight3D, preset: String = "") -> void:
	var p := preset if not preset.is_empty() else quality_preset
	if env != null:
		env.glow_enabled = (p == "high")
	if sun != null:
		match p:
			"high":
				sun.shadow_enabled = true
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				sun.directional_shadow_max_distance = 92.0
			"low":
				sun.shadow_enabled = false
			_: # "medium" default: one shadow split, short shadow distance
				sun.shadow_enabled = true
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
				sun.directional_shadow_max_distance = 38.0


var _texture_cache: Dictionary = {}


func _load_texture(rel_path: String) -> Texture2D:
	if _texture_cache.has(rel_path):
		return _texture_cache[rel_path] as Texture2D
	var full: String = "res://assets/textures/" + rel_path
	if ResourceLoader.exists(full):
		var tex: Texture2D = load(full) as Texture2D
		_texture_cache[rel_path] = tex
		return tex
	return null


func _connect_free_roam_zones(root: Node3D) -> void:
	# 1. Prevent Z-fighting where RTOGround overlaps YardFloor east edge
	var rto_ground: Node3D = root.get_node_or_null("RTOGround") as Node3D
	if rto_ground != null:
		rto_ground.position.y = -0.254

	# 2. Open the DaldaliGali mouth at Z=-240 (remove GaliShop_0 blocking the connector)
	var gali_branch: Node = root.get_node_or_null("DaldaliGaliBranch")
	if gali_branch != null:
		var blocking_shop: Node = gali_branch.get_node_or_null("GaliShop_0")
		if blocking_shop != null:
			gali_branch.remove_child(blocking_shop)
			blocking_shop.queue_free()

	var asphalt_tex: Texture2D = _load_texture(TEX_ASPHALT)
	var road_mat: StandardMaterial3D = StandardMaterial3D.new()
	road_mat.roughness = 0.88
	if asphalt_tex != null:
		road_mat.albedo_texture = asphalt_tex
		road_mat.albedo_color = Color(0.86, 0.87, 0.89)
	else:
		road_mat.albedo_color = Color(0.18, 0.19, 0.21)

	var curb_mat: StandardMaterial3D = StandardMaterial3D.new()
	curb_mat.albedo_color = Color(0.72, 0.68, 0.62)
	curb_mat.roughness = 0.85

	var stripe_mat: StandardMaterial3D = StandardMaterial3D.new()
	stripe_mat.albedo_color = Color(0.95, 0.85, 0.18)
	stripe_mat.roughness = 0.7

	# 3. Seamless non-overlapping asphalt bridge between CityArterial east edge (X=+5.8) & RideWorld.west_entry()
	var bridge_end_x: float = FREE_ROAM_DALDALI_ORIGIN.x + RideWorld.west_entry().x
	var bridge_start_x: float = 5.8
	var bridge_len: float = bridge_end_x - bridge_start_x
	var bridge_cx: float = (bridge_start_x + bridge_end_x) * 0.5
	var bridge_cz: float = FREE_ROAM_DALDALI_ORIGIN.z + RideWorld.west_entry().y
	var bridge_w: float = RideWorld.west_half_width() * 2.0
	var gali_bridge_mat: StandardMaterial3D = road_mat.duplicate() as StandardMaterial3D
	gali_bridge_mat.uv1_scale = Vector3(12.0, 2.0, 1.0)
	_make_connector_slab(root, "FreeRoamCityToDaldaliBridge", Vector3(bridge_len, 0.5, bridge_w), Vector3(bridge_cx, -0.25, bridge_cz), gali_bridge_mat)
	# Bridge edge kerbs & layer-3 slide barriers derived strictly from PatnaDrivable.WEST_ENTRY_* (legacy FreeRoamCityDaldaliCurbN/S deleted)
	var b_pm := PhysicsMaterial.new()
	b_pm.friction = 0.02
	b_pm.bounce = 0.0
	for bside: Array in [["N", -1.0], ["S", 1.0]]:
		var sz_off: float = float(bside[1]) * (RideWorld.west_half_width() + 0.18)
		var kerb_mi := MeshInstance3D.new()
		kerb_mi.name = "FreeRoamWestBridgeKerb%s" % str(bside[0])
		var kbm := BoxMesh.new()
		kbm.size = Vector3(bridge_len, 0.25, 0.36)
		kbm.material = curb_mat
		kerb_mi.mesh = kbm
		kerb_mi.position = Vector3(bridge_cx, 0.125, bridge_cz + sz_off)
		root.add_child(kerb_mi)
		var b_sb := StaticBody3D.new()
		b_sb.name = "FreeRoamWestBridgeBarrier%s" % str(bside[0])
		b_sb.position = Vector3(bridge_cx, 0.75, bridge_cz + sz_off)
		b_sb.collision_layer = 4
		b_sb.collision_mask = 0
		b_sb.physics_material_override = b_pm
		b_sb.add_to_group("road_barrier")
		var b_col := CollisionShape3D.new()
		var b_bx := BoxShape3D.new()
		b_bx.size = Vector3(bridge_len, 1.5, 0.36)
		b_col.shape = b_bx
		b_sb.add_child(b_col)
		root.add_child(b_sb)
	for bi: int in range(9):
		_make_connector_strip(root, Vector3(4.0, 0.02, 0.16), Vector3(16.0 + float(bi) * 11.5, 0.032, bridge_cz), stripe_mat)

	# 4. Seamless connector road bridging CityArterial end (Z=-380) <-> Atal Path South / Shivpuri Loop (Z=-720) with zero overlap
	var hw_bridge_mat: StandardMaterial3D = road_mat.duplicate() as StandardMaterial3D
	hw_bridge_mat.uv1_scale = Vector3(2.5, 42.0, 1.0)
	_make_connector_slab(root, "FreeRoamCityToHighwayBridge", Vector3(16.0, 0.5, 312.0), Vector3(0.0, -0.25, -536.0), hw_bridge_mat)
	_make_connector_slab(root, "FreeRoamBridgeCurbL", Vector3(0.5, 0.7, 312.0), Vector3(-8.25, 0.35, -536.0), curb_mat, "world_obstacle")
	_make_connector_slab(root, "FreeRoamBridgeCurbR", Vector3(0.5, 0.7, 312.0), Vector3(8.25, 0.35, -536.0), curb_mat, "world_obstacle")
	for i: int in range(28):
		_make_connector_strip(root, Vector3(0.18, 0.02, 4.0), Vector3(0.0, 0.032, -386.0 - float(i) * 10.8), stripe_mat)


func _make_connector_slab(parent: Node3D, sname: String, size: Vector3, pos: Vector3, mat: StandardMaterial3D, group_tag: String = "") -> StaticBody3D:
	var sb: StaticBody3D = StaticBody3D.new()
	sb.name = sname
	sb.position = pos
	sb.collision_layer = 1
	if not group_tag.is_empty():
		sb.add_to_group(group_tag)
	var col: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	col.shape = box
	sb.add_child(col)
	var mi: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	sb.add_child(mi)
	parent.add_child(sb)
	return sb


func _make_connector_strip(parent: Node3D, size: Vector3, pos: Vector3, mat: StandardMaterial3D) -> void:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.position = pos
	var bm: BoxMesh = BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	parent.add_child(mi)


static func apply_shared_environment(parent: Node3D, world_name: String, mood_override: String = "", quality_override: String = "") -> void:
	var mood: String = mood_override if not mood_override.is_empty() else time_of_day
	if mood == "daylight":
		mood = "morning"
	var qual: String = quality_override if not quality_override.is_empty() else quality_preset
	var env_node: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	var sky: Sky = Sky.new()
	var is_md: bool = (world_name == "MarineDrive" or world_name == "IndianHighway")
	var hdri_path := "res://assets/textures/hdri/kloofendal_48d_puresky_1k.hdr"

	if mood == "dusk":
		var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color(0.06, 0.14, 0.36)
		sky_mat.sky_horizon_color = Color(0.32, 0.34, 0.54)
		sky_mat.ground_horizon_color = Color(0.16, 0.18, 0.26)
		sky_mat.ground_bottom_color = Color(0.06, 0.07, 0.11)
		sky_mat.sun_angle_max = 24.0
		sky_mat.sun_curve = 0.14
		sky.sky_material = sky_mat
		env.ambient_light_color = Color(0.52, 0.64, 0.90)
		env.ambient_light_energy = 0.50
		env.ambient_light_sky_contribution = 0.80
		env.fog_light_color = Color(0.32, 0.34, 0.54)
		env.fog_density = 1.0
		env.fog_depth_begin = 100.0 if is_md else 52.0
		env.fog_depth_end = 360.0 if is_md else 178.0
		env.fog_depth_curve = 1.25 if is_md else 1.35
		env.fog_sky_affect = 0.22
		env.tonemap_exposure = 1.08
		env.glow_intensity = 0.22
	elif ResourceLoader.exists(hdri_path):
		# Shared verified Poly Haven CC0 1K HDRI sky used by BOTH full game & preview tools!
		var pm := PanoramaSkyMaterial.new()
		pm.panorama = load(hdri_path) as Texture2D
		pm.energy_multiplier = 0.60 if mood == "morning" else 0.54
		sky.sky_material = pm
		env.ambient_light_energy = 0.62 if mood == "morning" else 0.56
		env.ambient_light_sky_contribution = 0.90
		env.fog_light_color = Color(0.76, 0.82, 0.88) if mood == "morning" else Color(0.84, 0.74, 0.60)
		env.fog_density = 1.0
		env.fog_depth_begin = (120.0 if mood == "morning" else 110.0) if is_md else (62.0 if mood == "morning" else 58.0)
		env.fog_depth_end = (420.0 if mood == "morning" else 390.0) if is_md else (184.0 if mood == "morning" else 182.0)
		env.fog_depth_curve = 1.20 if is_md else (1.30 if mood == "morning" else 1.35)
		env.fog_sky_affect = 0.18
		env.tonemap_exposure = 0.98
		env.glow_intensity = 0.14
	else:
		var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color(0.10, 0.40, 0.84)
		sky_mat.sky_horizon_color = Color(0.80, 0.74, 0.64)
		sky_mat.ground_horizon_color = Color(0.48, 0.44, 0.38)
		sky_mat.ground_bottom_color = Color(0.18, 0.17, 0.15)
		sky.sky_material = sky_mat
		env.ambient_light_energy = 0.58
		env.ambient_light_sky_contribution = 0.88
		env.fog_light_color = Color(0.80, 0.74, 0.64)
		env.fog_density = 1.0
		env.fog_depth_begin = 110.0 if is_md else 58.0
		env.fog_depth_end = 390.0 if is_md else 182.0
		env.fog_depth_curve = 1.25 if is_md else 1.35
		env.fog_sky_affect = 0.18
		env.tonemap_exposure = 0.98
		env.glow_intensity = 0.14

	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 4.0
	env.glow_bloom = 0.035 if mood == "dusk" else 0.020
	env.glow_hdr_threshold = 1.18 if mood == "dusk" else 1.45
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.03
	env.adjustment_saturation = 1.08
	env.adjustment_brightness = 1.02
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env_node.environment = env
	parent.add_child(env_node)

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	if mood == "dusk":
		sun.rotation_degrees = Vector3(-24.0, -42.0, 0.0)
		sun.light_color = Color(0.58, 0.68, 0.94)
		sun.light_energy = 0.48
	elif mood == "morning":
		sun.rotation_degrees = Vector3(-42.0, -34.0, 0.0)
		sun.light_color = Color(1.0, 0.97, 0.93)
		sun.light_energy = 1.48
	else:
		# Soft warm golden hour oriented cleanly along Daldali canyon (zero crushed black facades!)
		sun.rotation_degrees = Vector3(-34.0, -38.0, 0.0)
		sun.light_color = Color(1.0, 0.91, 0.76)
		sun.light_energy = 1.46
	sun.shadow_bias = 0.055
	sun.shadow_normal_bias = 2.2
	apply_quality_to_env_and_sun(env, sun, qual)
	parent.add_child(sun)


func _add_checkpoint_marker(parent: Node3D, pos: Vector3, idx: int) -> void:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "Checkpoint_%d" % idx
	mi.position = pos + Vector3(0.0, 1.4, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = 1.6
	cyl.bottom_radius = 1.6
	cyl.height = 0.12
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.15, 0.92, 0.40, 0.45)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.15, 0.92, 0.40)
	mat.emission_energy_multiplier = 1.4
	cyl.material = mat
	mi.mesh = cyl
	parent.add_child(mi)


func _add_rto_signboard(parent: Node3D, pos: Vector3) -> void:
	var sign_tex: Texture2D = _load_texture(TEX_RTO_SIGN)
	if sign_tex == null:
		return
	var holder: Node3D = Node3D.new()
	holder.name = "RTOSignboard"
	holder.position = pos

	var post_mat: StandardMaterial3D = StandardMaterial3D.new()
	post_mat.albedo_color = Color(0.24, 0.26, 0.29)
	post_mat.roughness = 0.55
	post_mat.metallic = 0.6

	var post: MeshInstance3D = MeshInstance3D.new()
	var post_mesh: BoxMesh = BoxMesh.new()
	post_mesh.size = Vector3(0.10, 2.2, 0.10)
	post_mesh.material = post_mat
	post.mesh = post_mesh
	post.position = Vector3(0.0, 1.1, 0.0)
	holder.add_child(post)

	var board_mat: StandardMaterial3D = StandardMaterial3D.new()
	board_mat.albedo_texture = sign_tex
	board_mat.roughness = 0.45

	var board: MeshInstance3D = MeshInstance3D.new()
	var board_mesh: BoxMesh = BoxMesh.new()
	board_mesh.size = Vector3(1.6, 1.6, 0.08)
	board_mesh.material = board_mat
	board.mesh = board_mesh
	board.position = Vector3(0.0, 2.1, 0.0)
	holder.add_child(board)

	parent.add_child(holder)
