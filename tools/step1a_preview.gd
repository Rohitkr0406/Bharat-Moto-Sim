extends SceneTree

## Phase 1 Step 1A.1 Preview & Verification Harness (Vulkan Mobile, 1280x720).
## Renders to docs/phase1a/:
##   - closeup_shopfront.png       (same camera as 1A)
##   - closeup_shopfront_open.png  (NEW open-shop variant w/ shelves, goods, counter, LED tube)
##   - closeup_upper_balcony.png   (same camera as 1A)
##   - closeup_rooftop_tank.png    (same camera as 1A)
##   - closeup_stack_seam.png      (same camera as 1A)
##   - closeup_lod_compare.png     (same camera as 1A)
##   - daldali_fpp_daylight.png    (NEW neutral daylight comparison)
##   - daldali_fpp_golden.png      (same camera as 1A, softer golden hour)
##   - daldali_fpp_dusk.png        (same camera as 1A, cool blue sky + warm shop lights)
## Prints UV2 confirmation, LOD switch distances, rider-view triangles, and draw calls.

const OUT_DIR := "res://docs/phase1a/"
const TEX_DIR := "res://assets/textures/modular/"
const MOD_DIR := "res://assets/models/modular/"

# Explicit LOD switch distances (applied to visibility_range_begin/end in Step 1B!)
const LOD0_END := 28.0
const LOD1_END := 75.0
const LOD2_END := 220.0

# 3 authentic Patna weathered plaster tints (applied ONLY to plaster UVs, leaving brick/tank/iron pure!)
const PLASTER_TINTS: Array[Color] = [
	Color(0.97, 0.94, 0.86), # 0: warm weathered cream
	Color(0.93, 0.78, 0.50), # 1: dusty Patna ochre
	Color(0.86, 0.65, 0.56), # 2: faded terracotta-sandstone
]

var _mat_trim: StandardMaterial3D
var _mat_glass: StandardMaterial3D


func _init() -> void:
	call_deferred("_run")


func _wait_frames(n: int = 8) -> void:
	for _i: int in range(n):
		await process_frame


func _make_shared_materials() -> void:
	_mat_trim = StandardMaterial3D.new()
	_mat_trim.resource_name = "Mat_PatnaTrim"
	_mat_trim.albedo_texture = load(TEX_DIR + "patna_trim_albedo.png") as Texture2D
	_mat_trim.vertex_color_use_as_albedo = true
	_mat_trim.vertex_color_is_srgb = true
	_mat_trim.normal_enabled = true
	_mat_trim.normal_texture = load(TEX_DIR + "patna_trim_normal.png") as Texture2D
	_mat_trim.normal_scale = 0.68
	var orm := load(TEX_DIR + "patna_trim_orm.png") as Texture2D
	_mat_trim.ao_enabled = true
	_mat_trim.ao_texture = orm
	_mat_trim.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	_mat_trim.ao_light_affect = 0.60
	_mat_trim.roughness_texture = orm
	_mat_trim.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	_mat_trim.roughness = 1.0
	_mat_trim.metallic_texture = orm
	_mat_trim.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	_mat_trim.metallic = 1.0

	_mat_glass = StandardMaterial3D.new()
	_mat_glass.resource_name = "Mat_PatnaGlassSign"
	_mat_glass.albedo_texture = load(TEX_DIR + "patna_glass_sign.png") as Texture2D
	_mat_glass.roughness = 0.44
	_mat_glass.metallic = 0.06
	_mat_glass.emission_enabled = true
	_mat_glass.emission_texture = load(TEX_DIR + "patna_glass_sign_emit.png") as Texture2D
	_mat_glass.emission_energy_multiplier = 0.14


func _load_module_mesh(file_stem: String) -> Mesh:
	var ps := load(MOD_DIR + file_stem + ".glb") as PackedScene
	if ps == null:
		printerr("FAILED to load module: " + file_stem)
		return null
	var tmp := ps.instantiate()
	var found: Mesh = null
	for c: Node in _walk_nodes(tmp):
		if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
			found = (c as MeshInstance3D).mesh.duplicate() as Mesh
			break
	tmp.free()
	if found == null:
		return null
	for si: int in range(found.get_surface_count()):
		var old_mat := found.surface_get_material(si)
		var mname := old_mat.resource_name if old_mat != null else ""
		if "Glass" in mname or "Sign" in mname:
			found.surface_set_material(si, _mat_glass)
		else:
			found.surface_set_material(si, _mat_trim)
	return found


func _make_variant_mesh(base: Mesh, plaster_tint: Color, sign_idx: int = -1) -> ArrayMesh:
	## Creates a variant ArrayMesh with:
	##  - plaster_tint applied ONLY to vertices whose glTF UV lies in Band 0/1 (V < 0.50)!
	##    Brick, rolling shutter, concrete, iron, tank, awning & wood stay pure untinted white.
	##  - optional signboard swap (0..3) shifting right-half sign UVs vertically (zero extra mats!).
	var out := ArrayMesh.new()
	for si: int in range(base.get_surface_count()):
		var mat := base.surface_get_material(si)
		var arr := base.surface_get_arrays(si)
		var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var is_trim := (mat == _mat_trim)
		var cols := PackedColorArray()
		cols.resize(uvs.size())
		if is_trim:
			for i: int in range(uvs.size()):
				# glTF flips V from Blender: Band 0/1 plaster sit at V in [0.0, 0.50)!
				if uvs[i].y < 0.498:
					cols[i] = plaster_tint
				else:
					cols[i] = Color(1.0, 1.0, 1.0)
			arr[Mesh.ARRAY_COLOR] = cols
		else:
			if sign_idx >= 0:
				var new_uvs := uvs.duplicate()
				var target_v0 := float(sign_idx % 4) * 0.25
				for i: int in range(new_uvs.size()):
					if new_uvs[i].x > 0.50:
						var local_v := fmod(new_uvs[i].y, 0.25)
						new_uvs[i].y = target_v0 + local_v
				arr[Mesh.ARRAY_TEX_UV] = new_uvs
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(si, mat)
	return out


func _walk_nodes(n: Node) -> Array[Node]:
	var out: Array[Node] = [n]
	for c: Node in n.get_children():
		out.append_array(_walk_nodes(c))
	return out


func _spawn_mi(parent: Node3D, mesh: Mesh, pos: Vector3, rot_y: float = 0.0, sc: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation.y = rot_y
	mi.scale = sc
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


func _assemble_building(parent: Node3D, shop_m: Mesh, shop_h: float, upper_m: Mesh, upper_h_scale: float, roof_m: Mesh, pos: Vector3, rot_y: float, floors: int) -> void:
	var grp := Node3D.new()
	grp.position = pos
	grp.rotation.y = rot_y
	parent.add_child(grp)
	_spawn_mi(grp, shop_m, Vector3(0.0, 0.0, 0.0))
	var y_top := shop_h
	for _f: int in range(floors - 1):
		_spawn_mi(grp, upper_m, Vector3(0.0, y_top, 0.0), 0.0, Vector3(1.0, upper_h_scale, 1.0))
		y_top += 3.20 * upper_h_scale
	_spawn_mi(grp, roof_m, Vector3(0.0, y_top, 0.0))


func _add_studio_env(parent: Node3D) -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.18, 0.42, 0.78)
	sm.sky_horizon_color = Color(0.84, 0.86, 0.88)
	sm.ground_horizon_color = Color(0.54, 0.52, 0.48)
	env.ambient_light_energy = 0.62
	env.ambient_light_color = Color(0.94, 0.96, 1.0)
	env.fog_enabled = true
	env.fog_light_color = Color(0.80, 0.82, 0.84)
	env.fog_density = 0.0012
	sky.sky_material = sm
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.00
	we.environment = env
	parent.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.light_color = Color(1.0, 0.96, 0.90)
	sun.light_energy = 1.65
	sun.rotation_degrees = Vector3(-34.0, -38.0, 0.0)
	parent.add_child(sun)


func _save_shot(abs_dir: String, fname: String) -> void:
	await _wait_frames(10)
	var img := root.get_texture().get_image()
	var err := img.save_png(abs_dir.path_join(fname))
	var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var prim := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var vram := float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / (1024.0 * 1024.0)
	print("[SHOT] %s | err=%d | DC=%d | PRIM=%d | VRAM=%.1fMB" % [fname, err, dc, prim, vram])


func _count_mesh_tris(m: Mesh) -> int:
	var total := 0
	for si: int in range(m.get_surface_count()):
		var arr := m.surface_get_arrays(si)
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		if idx.size() > 0:
			total += idx.size() / 3
		else:
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			total += vs.size() / 3
	return total


func _check_uv2(m: Mesh) -> bool:
	for si: int in range(m.get_surface_count()):
		var arr := m.surface_get_arrays(si)
		var uv2: Variant = arr[Mesh.ARRAY_TEX_UV2]
		if uv2 == null or (uv2 as PackedVector2Array).size() == 0:
			return false
	return true


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var abs_dir := ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(abs_dir)

	_make_shared_materials()

	var names := [
		"patna_shopfront_a", "patna_shopfront_a_lod1", "patna_shopfront_a_lod2",
		"patna_shopfront_open_a", "patna_shopfront_open_a_lod1", "patna_shopfront_open_a_lod2",
		"patna_upper_balcony_a", "patna_upper_balcony_a_lod1", "patna_upper_balcony_a_lod2",
		"patna_rooftop_tank_a", "patna_rooftop_tank_a_lod1", "patna_rooftop_tank_a_lod2",
	]
	var raw_m: Dictionary = {}
	print("=== Per-Module Mesh Stats & UV2 Lightmap Check ===")
	print("LOD Switch Distances: LOD0 0-%.0fm | LOD1 %.0f-%.0fm | LOD2 %.0f-%.0fm" % [LOD0_END, LOD0_END, LOD1_END, LOD1_END, LOD2_END])
	for n: String in names:
		var m := _load_module_mesh(n)
		raw_m[n] = m
		print("  %-30s | tris=%4d | mats=%d | uv2=%s" % [n, _count_mesh_tris(m), m.get_surface_count(), str(_check_uv2(m))])

	# Default cream-tinted variants for clean neutral close-ups
	var shop_cream := _make_variant_mesh(raw_m["patna_shopfront_a"], PLASTER_TINTS[0], 0)
	var shop_open_ochre := _make_variant_mesh(raw_m["patna_shopfront_open_a"], PLASTER_TINTS[1], 1)
	var up_cream := _make_variant_mesh(raw_m["patna_upper_balcony_a"], PLASTER_TINTS[0])
	var up_ochre := _make_variant_mesh(raw_m["patna_upper_balcony_a"], PLASTER_TINTS[1])
	var up_rose := _make_variant_mesh(raw_m["patna_upper_balcony_a"], PLASTER_TINTS[2])
	var roof_cream := _make_variant_mesh(raw_m["patna_rooftop_tank_a"], PLASTER_TINTS[0])
	var roof_ochre := _make_variant_mesh(raw_m["patna_rooftop_tank_a"], PLASTER_TINTS[1])
	var roof_rose := _make_variant_mesh(raw_m["patna_rooftop_tank_a"], PLASTER_TINTS[2])

	# =====================================================================
	# PART 1: Neutral studio close-ups (EXACT same camera angles as Step 1A!)
	# =====================================================================
	var studio := Node3D.new()
	root.add_child(studio)
	_add_studio_env(studio)

	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(80.0, 80.0)
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color(0.36, 0.34, 0.31); gm.roughness = 0.94
	pm.material = gm; ground.mesh = pm
	studio.add_child(ground)

	var cam := Camera3D.new()
	cam.fov = 52.0; cam.near = 0.08; cam.far = 300.0
	studio.add_child(cam); cam.current = true

	var m1 := _spawn_mi(studio, shop_cream, Vector3.ZERO)
	cam.position = Vector3(2.9, 1.85, 4.9); cam.look_at(Vector3(0.0, 1.55, -0.3))
	await _save_shot(abs_dir, "closeup_shopfront.png")
	m1.queue_free(); await _wait_frames(2)

	# NEW Open-Shop Variant close-up (with gentle interior warm light!)
	var m1o := _spawn_mi(studio, shop_open_ochre, Vector3.ZERO)
	var shop_l := OmniLight3D.new()
	shop_l.position = Vector3(0.0, 2.25, -0.95)
	shop_l.light_color = Color(1.0, 0.84, 0.60)
	shop_l.light_energy = 2.6
	shop_l.omni_range = 6.5
	studio.add_child(shop_l)
	cam.position = Vector3(2.5, 1.72, 4.8); cam.look_at(Vector3(0.0, 1.55, -0.6))
	await _save_shot(abs_dir, "closeup_shopfront_open.png")
	m1o.queue_free(); shop_l.queue_free(); await _wait_frames(2)

	var m2 := _spawn_mi(studio, up_ochre, Vector3.ZERO)
	cam.position = Vector3(3.1, 1.85, 5.2); cam.look_at(Vector3(0.0, 1.60, -0.4))
	await _save_shot(abs_dir, "closeup_upper_balcony.png")
	m2.queue_free(); await _wait_frames(2)

	var m3 := _spawn_mi(studio, roof_cream, Vector3.ZERO)
	cam.position = Vector3(3.6, 3.6, 5.4); cam.look_at(Vector3(0.0, 1.05, -1.6))
	await _save_shot(abs_dir, "closeup_rooftop_tank.png")
	m3.queue_free(); await _wait_frames(2)

	# LOD0 / LOD1 / LOD2 compare + stack seam (3 tints!)
	var stack_grp := Node3D.new(); studio.add_child(stack_grp)
	_assemble_building(stack_grp, shop_cream, 3.40, up_cream, 1.0, roof_cream, Vector3(-5.2, 0.0, 0.0), 0.0, 2)
	_assemble_building(stack_grp, _make_variant_mesh(raw_m["patna_shopfront_a_lod1"], PLASTER_TINTS[1], 1), 3.40, _make_variant_mesh(raw_m["patna_upper_balcony_a_lod1"], PLASTER_TINTS[1]), 1.0, _make_variant_mesh(raw_m["patna_rooftop_tank_a_lod1"], PLASTER_TINTS[1]), Vector3(0.0, 0.0, 0.0), 0.0, 2)
	_assemble_building(stack_grp, _make_variant_mesh(raw_m["patna_shopfront_a_lod2"], PLASTER_TINTS[2], 2), 3.40, _make_variant_mesh(raw_m["patna_upper_balcony_a_lod2"], PLASTER_TINTS[2]), 1.0, _make_variant_mesh(raw_m["patna_rooftop_tank_a_lod2"], PLASTER_TINTS[2]), Vector3(5.2, 0.0, 0.0), 0.0, 2)
	cam.position = Vector3(0.0, 4.4, 15.5); cam.look_at(Vector3(0.0, 4.1, -0.5))
	await _save_shot(abs_dir, "closeup_lod_compare.png")

	cam.position = Vector3(3.4, 3.4, 5.0); cam.look_at(Vector3(-4.2, 3.6, 0.0))
	await _save_shot(abs_dir, "closeup_stack_seam.png")
	stack_grp.queue_free(); await _wait_frames(2)

	studio.queue_free(); await _wait_frames(4)

	# =====================================================================
	# PART 2: 5-Building Varied Test Row on Daldali Rd
	#   Mix of closed & open shops, all 4 Hindi/Hinglish signboards,
	#   3 plaster tints, varied floor heights, and small frontage setbacks!
	# =====================================================================
	var row_specs: Array[Dictionary] = [
		{"open": false, "sign": 0, "tint": 0, "floors": 2, "up_sc": 1.00, "setback":  0.00}, # Verma Kirana (cream)
		{"open": true,  "sign": 1, "tint": 1, "floors": 3, "up_sc": 0.96, "setback": -0.22}, # Sharma Hardware OPEN (ochre)
		{"open": false, "sign": 2, "tint": 2, "floors": 2, "up_sc": 1.06, "setback":  0.28}, # Kadamkuan Medical (terracotta)
		{"open": true,  "sign": 3, "tint": 0, "floors": 3, "up_sc": 1.02, "setback": -0.10}, # Gupta Stationers OPEN (cream)
		{"open": false, "sign": 0, "tint": 1, "floors": 2, "up_sc": 0.94, "setback":  0.34}, # Verma Kirana (ochre)
	]

	var row_tris_lod0 := 0
	var shop_up_roof_counts := [0, 0, 0, 0]
	for spec: Dictionary in row_specs:
		if bool(spec["open"]):
			row_tris_lod0 += _count_mesh_tris(raw_m["patna_shopfront_open_a"])
			shop_up_roof_counts[1] += 1
		else:
			row_tris_lod0 += _count_mesh_tris(raw_m["patna_shopfront_a"])
			shop_up_roof_counts[0] += 1
		var ups := int(spec["floors"]) - 1
		row_tris_lod0 += ups * _count_mesh_tris(raw_m["patna_upper_balcony_a"])
		shop_up_roof_counts[2] += ups
		row_tris_lod0 += _count_mesh_tris(raw_m["patna_rooftop_tank_a"])
		shop_up_roof_counts[3] += 1
	print("[TEST ROW EXACT] 5 buildings (%d closed + %d open + %d upper + %d roof) | LOD0_tris=%d | mats=2" % [
		shop_up_roof_counts[0], shop_up_roof_counts[1], shop_up_roof_counts[2], shop_up_roof_counts[3], row_tris_lod0
	])

	var p_park := PatnaRoadGraph.get_node_pos("daldali_park")
	var p_kab := PatnaRoadGraph.get_node_pos("daldali_kabiraj")
	var dir2 := (p_kab - p_park).normalized()
	var right2 := Vector2(-dir2.y, dir2.x)
	var face_east_yaw := atan2(-right2.x, -right2.y)
	var start_t := 10.5

	# Precompute exact rider-view triangles with our LOD switch distances!
	var cam_p2 := p_park + dir2 * 5.2 - right2 * 0.55
	var cam_pos3 := Vector3(cam_p2.x, 1.48, cam_p2.y)
	var vis_tris_lod := 0
	for bi: int in range(row_specs.size()):
		var sp := row_specs[bi]
		var bp2 := p_park + dir2 * (start_t + float(bi) * 4.0) + right2 * (2.55 + float(sp["setback"]))
		var dist := Vector2(bp2.x, bp2.y).distance_to(cam_p2)
		var suf := "" if dist < LOD0_END else ("_lod1" if dist < LOD1_END else "_lod2")
		var sk := ("patna_shopfront_open_a" if bool(sp["open"]) else "patna_shopfront_a") + suf
		var uk := "patna_upper_balcony_a" + suf
		var rk := "patna_rooftop_tank_a" + suf
		var bt := _count_mesh_tris(raw_m[sk]) + (int(sp["floors"]) - 1) * _count_mesh_tris(raw_m[uk]) + _count_mesh_tris(raw_m[rk])
		vis_tris_lod += bt
		print("  bldg[%d] dist=%.1fm -> LOD=%s -> %d tris" % [bi, dist, ("0" if suf == "" else suf.substr(4)), bt])
	print("[RIDER VIEW ROW TRIS] total=%d tris (LOD switch: 0-%.0fm / %.0f-%.0fm / %.0f-%.0fm)" % [vis_tris_lod, LOD0_END, LOD0_END, LOD1_END, LOD1_END, LOD2_END])

	# Render 3 lighting moods: Neutral Daylight, Softer Golden Hour, Cool-Sky Dusk w/ Warm Shop Lights!
	for tod_cfg: Dictionary in [
		{"key": "daylight",    "out": "daldali_fpp_daylight.png", "emit": 0.04},
		{"key": "golden_hour", "out": "daldali_fpp_golden.png",   "emit": 0.10},
		{"key": "dusk",        "out": "daldali_fpp_dusk.png",     "emit": 1.35},
	]:
		var key := str(tod_cfg["key"])
		WorldBuilder.time_of_day = "morning" if key == "daylight" else key
		_mat_glass.emission_energy_multiplier = float(tod_cfg["emit"])

		var holder := Node3D.new(); root.add_child(holder)
		var wb := WorldBuilder.new(); holder.add_child(wb)
		var bike := MotorcycleBody.new(); bike.config = BikeConfig.new(); holder.add_child(bike)
		var td := TrafficDirector.new(); td.bike_body = bike; holder.add_child(td)
		var lm := LessonManager.new(); holder.add_child(lm)
		var built := wb.build_world("DaldaliGali", bike, td, lm)
		var wr: Node3D = built["root"]; holder.add_child(wr)
		bike.global_position = Vector3(p_park.x, 0.35, p_park.y - 6.0)

		# Tune environment & sun cleanly for Step 1A.1 approved lighting targets!
		var we := wr.find_child("WorldEnvironment", true, false) as WorldEnvironment
		if we == null:
			for c: Node in _walk_nodes(wr):
				if c is WorldEnvironment: we = c as WorldEnvironment; break
		var sun: DirectionalLight3D = null
		for c: Node in _walk_nodes(wr):
			if c is DirectionalLight3D: sun = c as DirectionalLight3D; break

		if we != null and we.environment != null:
			var env := we.environment
			var sm := (env.sky.sky_material as ProceduralSkyMaterial) if env.sky != null else null
			if key == "daylight":
				if sm != null:
					sm.sky_top_color = Color(0.20, 0.48, 0.88)
					sm.sky_horizon_color = Color(0.84, 0.88, 0.92)
					sm.ground_horizon_color = Color(0.56, 0.54, 0.50)
				env.ambient_light_color = Color(0.95, 0.97, 1.0)
				env.ambient_light_energy = 0.68
				env.fog_light_color = Color(0.80, 0.84, 0.88)
				env.fog_density = 0.0010
				env.tonemap_exposure = 1.00
				if sun != null:
					sun.light_color = Color(1.0, 0.98, 0.94)
					sun.light_energy = 1.55
					sun.rotation_degrees = Vector3(-42.0, -32.0, 0.0)
			elif key == "golden_hour":
				if sm != null:
					sm.sky_top_color = Color(0.16, 0.40, 0.78)
					sm.sky_horizon_color = Color(0.88, 0.77, 0.62)
					sm.ground_horizon_color = Color(0.56, 0.49, 0.42)
				env.ambient_light_color = Color(0.96, 0.90, 0.82)
				env.ambient_light_energy = 0.62
				env.fog_light_color = Color(0.82, 0.74, 0.64)
				env.fog_density = 0.0012
				env.tonemap_exposure = 1.02
				if sun != null:
					sun.light_color = Color(1.0, 0.90, 0.74)
					sun.light_energy = 1.48
					sun.rotation_degrees = Vector3(-34.0, -38.0, 0.0)
			else: # dusk: cool blue twilight sky + warm shop lights!
				if sm != null:
					sm.sky_top_color = Color(0.05, 0.13, 0.34)
					sm.sky_horizon_color = Color(0.26, 0.30, 0.48)
					sm.ground_horizon_color = Color(0.12, 0.14, 0.22)
				env.ambient_light_color = Color(0.46, 0.58, 0.86)
				env.ambient_light_energy = 0.42
				env.fog_light_color = Color(0.22, 0.26, 0.42)
				env.fog_density = 0.0016
				env.tonemap_exposure = 1.08
				env.glow_intensity = 0.24
				if sun != null:
					sun.light_color = Color(0.52, 0.64, 0.90)
					sun.light_energy = 0.38
					sun.rotation_degrees = Vector3(-24.0, -45.0, 0.0)

		var mod_row := Node3D.new(); mod_row.name = "Step1A1ModularRow"; wr.add_child(mod_row)
		for bi: int in range(row_specs.size()):
			var sp := row_specs[bi]
			var is_open := bool(sp["open"])
			var ti := int(sp["tint"])
			var si := int(sp["sign"])
			var smesh := _make_variant_mesh(raw_m["patna_shopfront_open_a" if is_open else "patna_shopfront_a"], PLASTER_TINTS[ti], si)
			var umesh := _make_variant_mesh(raw_m["patna_upper_balcony_a"], PLASTER_TINTS[ti])
			var rmesh := _make_variant_mesh(raw_m["patna_rooftop_tank_a"], PLASTER_TINTS[ti])
			var bp2 := p_park + dir2 * (start_t + float(bi) * 4.0) + right2 * (2.55 + float(sp["setback"]))
			_assemble_building(mod_row, smesh, 3.60 if is_open else 3.40, umesh, float(sp["up_sc"]), rmesh, Vector3(bp2.x, 0.0, bp2.y), face_east_yaw, int(sp["floors"]))

			# Warm amber interior shop light spilling onto Daldali Rd from open shops at dusk!
			if key == "dusk" and is_open:
				var ol := OmniLight3D.new()
				var lp2 := bp2 - right2 * 0.25
				ol.position = Vector3(lp2.x, 2.35, lp2.y)
				ol.light_color = Color(1.0, 0.78, 0.46)
				ol.light_energy = 4.6
				ol.omni_range = 13.5
				ol.omni_attenuation = 1.4
				wr.add_child(ol)

		if key == "dusk":
			# Subtle distant street fill so left legacy buildings remain clearly visible against cool sky
			var sl := OmniLight3D.new()
			var sp2 := p_park + dir2 * 16.0 - right2 * 1.0
			sl.position = Vector3(sp2.x, 5.2, sp2.y)
			sl.light_color = Color(1.0, 0.76, 0.48)
			sl.light_energy = 2.0
			sl.omni_range = 22.0
			wr.add_child(sl)

		var fpp_cam := Camera3D.new()
		fpp_cam.fov = 68.0; fpp_cam.near = 0.08; fpp_cam.far = 360.0
		var look_p2 := p_park + dir2 * 24.5
		fpp_cam.position = cam_pos3
		wr.add_child(fpp_cam)
		fpp_cam.look_at(Vector3(look_p2.x, 2.75, look_p2.y))
		fpp_cam.current = true

		await _wait_frames(14)
		await _save_shot(abs_dir, str(tod_cfg["out"]))
		holder.queue_free()
		await _wait_frames(4)

	print("=== STEP 1A.1 PREVIEW & VERIFICATION COMPLETE ===")
	quit(0)
