class_name WorldBuilder
extends Node

## Procedurally assembles mobile-optimized 3D environments (TrainingYard,
## RTO_TestTrack, CityArterial, DaldaliGali, IndianHighway, FreeRoamWorld)
## by delegating to specialized builders and applying shared generated
## textures, occlusion culling, and mobile visibility-range LODs.

const TEX_ASPHALT: String = "asphalt_road.png"
const TEX_DUST_COBBLE: String = "gali_cobble_dust.png"
const TEX_RTO_SIGN: String = "rto_figure8_sign.png"

const FREE_ROAM_RTO_ORIGIN: Vector3 = Vector3(65.0, 0.0, -25.0)
const FREE_ROAM_CITY_ORIGIN: Vector3 = Vector3(0.0, 0.0, -110.0)
const FREE_ROAM_DALDALI_ORIGIN: Vector3 = Vector3(640.0, 0.0, -340.0)
const FREE_ROAM_MARINE_DRIVE_ORIGIN: Vector3 = Vector3(-196.0, 0.0, -1950.0)
const FREE_ROAM_HIGHWAY_ORIGIN: Vector3 = FREE_ROAM_MARINE_DRIVE_ORIGIN

static var graphics_quality: String = "high" # density scale: "low" | "medium" | "high" (kept "high" so traffic/people count is unchanged)
static var quality_preset: String = "medium" # rendering preset (S5): "low" | "medium" | "high"
static var time_of_day: String = "golden_hour" # "morning" | "golden_hour" | "dusk"


static func get_mirror_update_stride(preset: String = "") -> int:
	var p := preset if not preset.is_empty() else quality_preset
	match p:
		"high": return 2   # alternating every frame (original High look)
		"low": return 10   # mirrors ON, low rate (1/5th cost)
		_: return 6        # medium default: mirrors ON, lower rate (1/3rd cost)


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


static func apply_quality_preset(target_root: Node, preset: String = "") -> void:
	var p := preset if not preset.is_empty() else quality_preset
	quality_preset = p
	if target_root == null:
		return
	for n: Node in target_root.find_children("*", "WorldEnvironment", true, false):
		var we := n as WorldEnvironment
		if we != null and we.environment != null:
			apply_quality_to_env_and_sun(we.environment, null, p)
	for n: Node in target_root.find_children("*", "DirectionalLight3D", true, false):
		var dl := n as DirectionalLight3D
		if dl != null:
			apply_quality_to_env_and_sun(null, dl, p)

var _model_cache: Dictionary = {}
var _texture_cache: Dictionary = {}


# Debug-build load timing: t = WorldBuilder.perf_mark("label", t)
static func perf_mark(label: String, since_usec: int) -> int:
	var now := Time.get_ticks_usec()
	if OS.is_debug_build() or OS.has_feature("android"):
		print("PERF %s %.1f ms" % [label, (now - since_usec) / 1000.0])
	return now


static func get_density_scale() -> float:
	match graphics_quality:
		"low": return 0.45
		"medium": return 0.72
		_: return 1.0


static func get_zone_for_position(pos: Vector3) -> String:
	if pos.z <= -680.0:
		return "MarineDrive"
	if pos.x >= 115.0 and pos.z >= -665.0 and pos.z <= -25.0:
		return "DaldaliGali"
	if pos.x >= 38.0 and pos.z >= -135.0 and pos.z <= 25.0:
		return "RTO_TestTrack"
	if pos.z <= -98.0:
		return "CityArterial"
	return "TrainingYard"


static func get_zone_spawn(zone_name: String) -> Transform3D:
	return get_free_roam_spawn_for_zone(zone_name)


static func get_free_roam_spawn_for_zone(zone_name: String) -> Transform3D:
	match zone_name:
		"TrainingYard":
			return Transform3D(Basis.IDENTITY, Vector3(0.0, 0.35, 0.0))
		"RTO_TestTrack":
			return Transform3D(Basis.IDENTITY, FREE_ROAM_RTO_ORIGIN + Vector3(0.0, 0.35, -3.5))
		"DaldaliGali":
			return PatnaRoadGraph.get_spawn_transform(FREE_ROAM_DALDALI_ORIGIN, "daldali_park", "daldali_kabiraj")
		"MarineDrive", "IndianHighway":
			return MarineDriveRoadGraph.get_spawn_transform(FREE_ROAM_MARINE_DRIVE_ORIGIN)
		_:
			return Transform3D(Basis.IDENTITY, FREE_ROAM_CITY_ORIGIN + Vector3(2.4, 0.35, -2.0))


func _load_model(rel_path: String) -> PackedScene:
	if _model_cache.has(rel_path):
		return _model_cache[rel_path] as PackedScene
	var full: String = "res://assets/models/" + rel_path
	if ResourceLoader.exists(full):
		var ps: PackedScene = load(full) as PackedScene
		_model_cache[rel_path] = ps
		return ps
	return null


func _load_texture(rel_path: String) -> Texture2D:
	if _texture_cache.has(rel_path):
		return _texture_cache[rel_path] as Texture2D
	var full: String = "res://assets/textures/" + rel_path
	if ResourceLoader.exists(full):
		var tex: Texture2D = load(full) as Texture2D
		_texture_cache[rel_path] = tex
		return tex
	return null


func build_world(
	world_name: String,
	bike: MotorcycleBody,
	traffic_dir: TrafficDirector,
	lesson_mgr: LessonManager,
	free_roam_spawn_zone: String = "CityArterial"
) -> Dictionary:
	var root: Node3D = Node3D.new()
	root.name = world_name
	var temp_attached: bool = false
	if is_inside_tree():
		add_child(root)
		temp_attached = true

	# Mobile-friendly lighting + sky
	_add_environment(root, world_name)

	var load_cb: Callable = Callable(self, "_load_model")
	var spawn: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.35, 0.0))
	var checkpoints: Array[Vector3] = []
	var turn_zones: Array[Dictionary] = []

	match world_name:
		"TrainingYard":
			var res: Dictionary = TrainingYardBuilder.build(root, Vector3.ZERO, load_cb, lesson_mgr)
			spawn = res["spawn"] as Transform3D
			checkpoints = res["checkpoints"] as Array[Vector3]
			turn_zones = res.get("turn_zones", []) as Array[Dictionary]
		"RTO_TestTrack":
			var res: Dictionary = RTOTrackBuilder.build(root, Vector3.ZERO, load_cb, lesson_mgr)
			spawn = res["spawn"] as Transform3D
			checkpoints = res["checkpoints"] as Array[Vector3]
			turn_zones = res.get("turn_zones", []) as Array[Dictionary]
			_add_rto_signboard(root, Vector3(-5.2, 0.0, -7.5))
		"CityArterial":
			var res: Dictionary = CityAndHighwayBuilder.build_city(root, Vector3.ZERO, load_cb, bike, traffic_dir, lesson_mgr, true)
			spawn = res["spawn"] as Transform3D
			checkpoints = res["checkpoints"] as Array[Vector3]
			turn_zones = res.get("turn_zones", []) as Array[Dictionary]
		"DaldaliGali":
			var res: Dictionary = PatnaMapBuilder.build(root, Vector3.ZERO, load_cb, bike, traffic_dir, false)
			spawn = res["spawn"] as Transform3D
			checkpoints = res["checkpoints"] as Array[Vector3]
			turn_zones = res.get("turn_zones", []) as Array[Dictionary]
		"MarineDrive", "IndianHighway":
			var res: Dictionary = MarineDriveBuilder.build(root, Vector3.ZERO, load_cb, bike, traffic_dir, false)
			spawn = res["spawn"] as Transform3D
			checkpoints = res["checkpoints"] as Array[Vector3]
			turn_zones = res.get("turn_zones", []) as Array[Dictionary]
		"FreeRoamWorld":
			var perf_t := Time.get_ticks_usec()
			var ty: Dictionary = TrainingYardBuilder.build(root, Vector3.ZERO, load_cb, lesson_mgr)
			perf_t = perf_mark("zone_training_yard", perf_t)
			var rto: Dictionary = RTOTrackBuilder.build(root, FREE_ROAM_RTO_ORIGIN, load_cb, lesson_mgr)
			_add_rto_signboard(root, FREE_ROAM_RTO_ORIGIN + Vector3(-5.2, 0.0, -7.5))
			perf_t = perf_mark("zone_rto", perf_t)
			var city: Dictionary = CityAndHighwayBuilder.build_city(root, FREE_ROAM_CITY_ORIGIN, load_cb, bike, traffic_dir, lesson_mgr, false)
			perf_t = perf_mark("zone_city", perf_t)
			var gali: Dictionary = PatnaMapBuilder.build(root, FREE_ROAM_DALDALI_ORIGIN, load_cb, bike, traffic_dir, true, get_free_roam_spawn_for_zone(free_roam_spawn_zone).origin)
			perf_t = perf_mark("zone_daldali", perf_t)
			var hw: Dictionary = MarineDriveBuilder.build(root, FREE_ROAM_MARINE_DRIVE_ORIGIN, load_cb, bike, traffic_dir, true)
			perf_t = perf_mark("zone_marine_drive", perf_t)

			_connect_free_roam_zones(root)

			var zone_spawns: Dictionary = {
				"TrainingYard": ty["spawn"],
				"RTO_TestTrack": rto["spawn"],
				"CityArterial": city["spawn"],
				"DaldaliGali": gali["spawn"],
				"MarineDrive": hw["spawn"],
				"IndianHighway": hw["spawn"],
			}
			if zone_spawns.has(free_roam_spawn_zone):
				spawn = zone_spawns[free_roam_spawn_zone] as Transform3D
			else:
				spawn = city["spawn"] as Transform3D
			# Free Roam is completely mission-free (zero checkpoints / turn-zone penalties)
			checkpoints = []
			turn_zones = []

	# Visual checkpoint rings (skipped in FreeRoamWorld because checkpoints is empty)
	for i: int in range(checkpoints.size()):
		_add_checkpoint_marker(root, checkpoints[i], i + 1)

	# Apply generated surface textures, mobile LOD visibility ranges, and occluders
	_apply_world_textures(root)
	_apply_mobile_optimizations(root, world_name)

	if temp_attached and root.get_parent() == self:
		remove_child(root)

	return {
		"root": root,
		"spawn": spawn,
		"checkpoints": checkpoints,
		"turn_zones": turn_zones,
	}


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

	# 3. Seamless non-overlapping asphalt bridge between CityArterial east edge (X=+5.8) & PatnaDrivable.WEST_ENTRY_A
	var bridge_end_x: float = FREE_ROAM_DALDALI_ORIGIN.x + PatnaDrivable.WEST_ENTRY_A.x
	var bridge_start_x: float = 5.8
	var bridge_len: float = bridge_end_x - bridge_start_x
	var bridge_cx: float = (bridge_start_x + bridge_end_x) * 0.5
	var bridge_cz: float = FREE_ROAM_DALDALI_ORIGIN.z + PatnaDrivable.WEST_ENTRY_A.y
	var bridge_w: float = PatnaDrivable.WEST_ENTRY_HALF_W * 2.0
	var gali_bridge_mat: StandardMaterial3D = road_mat.duplicate() as StandardMaterial3D
	gali_bridge_mat.uv1_scale = Vector3(12.0, 2.0, 1.0)
	_make_connector_slab(root, "FreeRoamCityToDaldaliBridge", Vector3(bridge_len, 0.5, bridge_w), Vector3(bridge_cx, -0.25, bridge_cz), gali_bridge_mat)
	# Bridge edge kerbs & layer-3 slide barriers derived strictly from PatnaDrivable.WEST_ENTRY_* (legacy FreeRoamCityDaldaliCurbN/S deleted)
	var b_pm := PhysicsMaterial.new()
	b_pm.friction = 0.02
	b_pm.bounce = 0.0
	for bside: Array in [["N", -1.0], ["S", 1.0]]:
		var sz_off: float = float(bside[1]) * (PatnaDrivable.WEST_ENTRY_HALF_W + 0.18)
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


func _add_environment(parent: Node3D, world_name: String) -> void:
	apply_shared_environment(parent, world_name, time_of_day, quality_preset)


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


func _apply_world_textures(root: Node3D) -> void:
	var asphalt_tex: Texture2D = _load_texture(TEX_ASPHALT)
	var asphalt_nrm: Texture2D = _load_texture("res://assets/textures/pbr/asphalt_normal.png")
	var dust_tex: Texture2D = _load_texture(TEX_DUST_COBBLE)
	var sand_nrm: Texture2D = _load_texture("res://assets/textures/pbr/sand_normal.png")
	if asphalt_tex == null and dust_tex == null:
		return

	var tex_specs: Dictionary = {
		"YardFloor": {"tex": asphalt_tex, "nrm": asphalt_nrm, "uv": Vector3(18.0, 22.0, 1.0), "tint": Color(0.84, 0.85, 0.87), "rough": 0.78},
		"HillRampUp": {"tex": asphalt_tex, "nrm": asphalt_nrm, "uv": Vector3(1.5, 4.0, 1.0), "tint": Color(0.88, 0.89, 0.91), "rough": 0.76},
		"HillPlateau": {"tex": asphalt_tex, "nrm": asphalt_nrm, "uv": Vector3(1.5, 2.0, 1.0), "tint": Color(0.88, 0.89, 0.91), "rough": 0.76},
		"HillRampDown": {"tex": asphalt_tex, "nrm": asphalt_nrm, "uv": Vector3(1.5, 4.0, 1.0), "tint": Color(0.88, 0.89, 0.91), "rough": 0.76},
		"RTOGround": {"tex": asphalt_tex, "nrm": asphalt_nrm, "uv": Vector3(9.0, 14.0, 1.0), "tint": Color(0.92, 0.93, 0.95), "rough": 0.76},
		"RTOSlopeUp": {"tex": asphalt_tex, "nrm": asphalt_nrm, "uv": Vector3(1.2, 2.4, 1.0), "tint": Color(0.86, 0.87, 0.89), "rough": 0.76},
		"RTOSlopeTop": {"tex": asphalt_tex, "nrm": asphalt_nrm, "uv": Vector3(1.2, 1.2, 1.0), "tint": Color(0.86, 0.87, 0.89), "rough": 0.76},
		"RTOSlopeDown": {"tex": asphalt_tex, "nrm": asphalt_nrm, "uv": Vector3(1.2, 2.4, 1.0), "tint": Color(0.86, 0.87, 0.89), "rough": 0.76},
		"GravelTestStrip": {"tex": dust_tex, "nrm": sand_nrm, "uv": Vector3(1.5, 7.0, 1.0), "tint": Color(0.95, 0.90, 0.82), "rough": 0.94},
	}

	_apply_textures_recursive(root, tex_specs)


func _apply_textures_recursive(node: Node, tex_specs: Dictionary) -> void:
	if node is StaticBody3D and tex_specs.has(node.name):
		var spec: Dictionary = tex_specs[node.name] as Dictionary
		var tex: Texture2D = spec["tex"] as Texture2D
		if tex != null:
			for child: Node in node.get_children():
				if child is MeshInstance3D:
					var mi: MeshInstance3D = child as MeshInstance3D
					if mi.mesh is BoxMesh:
						var bm: BoxMesh = mi.mesh as BoxMesh
						var mat: StandardMaterial3D = StandardMaterial3D.new()
						mat.albedo_texture = tex
						mat.uv1_scale = spec["uv"] as Vector3
						mat.albedo_color = spec["tint"] as Color
						mat.roughness = float(spec["rough"])
						var nrm: Texture2D = spec.get("nrm", null) as Texture2D
						if nrm != null:
							mat.normal_enabled = true
							mat.normal_texture = nrm
							mat.normal_scale = 0.18
						bm.material = mat
	for child: Node in node.get_children():
		_apply_textures_recursive(child, tex_specs)


func _apply_mobile_optimizations(root: Node3D, world_name: String) -> void:
	var prop_cull_dist: float = 175.0 if (world_name == "IndianHighway" or world_name == "FreeRoamWorld") else 135.0
	var small_cull_dist: float = 95.0
	var strip_cull_dist: float = 130.0 if world_name != "IndianHighway" else 185.0
	_optimize_node_recursive(root, prop_cull_dist, small_cull_dist, strip_cull_dist)


func _optimize_node_recursive(node: Node, prop_cull_dist: float, small_cull_dist: float, strip_cull_dist: float) -> void:
	if node is TrafficAgent or node is GaliHazardAI:
		return

	var nname: String = node.name
	if nname == "PoliceBoothBase" and node is Node3D:
		var has_occ: bool = false
		for c: Node in node.get_children():
			if c is OccluderInstance3D:
				has_occ = true
				break
		if not has_occ:
			var occ: OccluderInstance3D = OccluderInstance3D.new()
			var box_occ: BoxOccluder3D = BoxOccluder3D.new()
			box_occ.size = Vector3(1.7, 2.3, 2.3)
			occ.occluder = box_occ
			(node as Node3D).add_child(occ)

	if node is GeometryInstance3D:
		var gi: GeometryInstance3D = node as GeometryInstance3D
		var pnode: Node = node.get_parent()
		var pname: String = pnode.name if pnode != null else ""

		if _is_ground_or_deck_name(pname) or _is_ground_or_deck_name(nname):
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gi.visibility_range_end = 0.0
		elif nname.begins_with("Patna") or pname.begins_with("Patna") or nname.begins_with("MarineDrive") or pname.begins_with("MarineDrive"):
			# Preserve chunked visibility_range_end when already assigned; never cull road markings/surfaces
			if _is_road_marking_name(nname) or nname.begins_with("PatnaRoad") or nname.begins_with("PatnaJunction") or nname.begins_with("PatnaDust") or nname.begins_with("PatnaTerrain"):
				gi.visibility_range_end = 0.0
			elif gi.visibility_range_end <= 0.0 and not nname.contains("_C"):
				gi.visibility_range_end = 0.0
		elif _is_barrier_or_curb_name(pname) or _is_barrier_or_curb_name(nname):
			gi.visibility_range_end = 0.0
		elif nname.begins_with("Checkpoint_"):
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gi.visibility_range_end = 0.0
		elif node is MultiMeshInstance3D:
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Never distance-cull batched road markings/dashes from a single node origin
			gi.visibility_range_end = 0.0 if _is_road_marking_name(nname) else strip_cull_dist
		elif node is MeshInstance3D:
			var mi: MeshInstance3D = node as MeshInstance3D
			if mi.mesh is BoxMesh:
				var bm: BoxMesh = mi.mesh as BoxMesh
				# Thin painted road markings & edge strips never cast shadows and must never pop out
				if bm.size.y <= 0.06 and bm.size.x < 12.0 and bm.size.z < 60.0:
					gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					gi.visibility_range_end = 0.0
			elif pname.begins_with("GaliPothole_") or nname.contains("pothole") or nname.contains("speed_breaker"):
				gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				gi.visibility_range_end = small_cull_dist
			elif gi.visibility_range_end <= 0.0:
				if _is_small_prop_context(pname, nname):
					gi.visibility_range_end = small_cull_dist
				else:
					gi.visibility_range_end = prop_cull_dist

	for child: Node in node.get_children():
		_optimize_node_recursive(child, prop_cull_dist, small_cull_dist, strip_cull_dist)


func _is_ground_or_deck_name(node_name: String) -> bool:
	if node_name.is_empty():
		return false
	var prefixes: Array[String] = [
		"YardFloor", "RTOGround", "CityRoad", "GaliRoad", "HighwayDeck",
		"CrossRoad", "Sidewalk", "Shoulder", "GaliDust", "GravelTestStrip",
		"MedianDivider", "Guardrail", "HillRamp", "HillPlateau",
		"RTOSlope", "RTOBalancePlank", "EdgeDustDrift", "RumbleStrip",
		"FreeRoamCityToDaldaliBridge", "FreeRoamCityToHighwayBridge", "FreeRoamDaldaliTurnaround",
		"PatnaRoad", "PatnaJunction", "PatnaDust", "PatnaTerrain", "PatnaWhite", "PatnaYellow",
	]
	for p: String in prefixes:
		if node_name.begins_with(p):
			return true
	return false


func _is_barrier_or_curb_name(node_name: String) -> bool:
	if node_name.is_empty():
		return false
	var prefixes: Array[String] = [
		"YardCurb", "RTOCurb", "CityBarrier", "CrossBarrier",
		"HighwayBarrier", "EndOfGaliBarrier", "StartOfGaliBarrier",
		"FreeRoamBridgeCurb", "FreeRoamDaldaliEndCurb",
	]
	for p: String in prefixes:
		if node_name.begins_with(p):
			return true
	return false


func _is_road_marking_name(node_name: String) -> bool:
	if node_name.is_empty():
		return false
	var hints: Array[String] = ["Dash", "dash", "Crosswalk", "Stripe", "stripe", "Line", "line", "Arrow", "arrow", "Paint", "paint", "Reflector", "Marking"]
	for h: String in hints:
		if node_name.contains(h):
			return true
	return false


func _is_small_prop_context(parent_name: String, node_name: String) -> bool:
	var hints: Array[String] = ["cone", "Cone", "sensor", "Sensor", "Pothole", "pothole", "Breaker", "breaker"]
	for h: String in hints:
		if parent_name.contains(h) or node_name.contains(h):
			return true
	return false
