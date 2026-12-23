extends SceneTree

## Phase 1 Step 1A Preview & Measurement Harness (Vulkan Mobile, 1280x720).
## Renders to docs/phase1a/:
##   1. closeup_shopfront.png      - LOD0 shopfront close-up
##   2. closeup_upper_balcony.png  - LOD0 upper floor + recessed balcony + grille close-up
##   3. closeup_rooftop_tank.png   - LOD0 rooftop parapet + stairwell + 1000L tank close-up
##   4. closeup_stack_seam.png     - Stacked 3-story building seam/downpipe verification
##   5. closeup_lod_compare.png    - Side-by-side LOD0 / LOD1 / LOD2 stacked buildings
##   6. daldali_fpp_golden.png     - 5-building modular row on Daldali Rd (golden_hour) vs legacy boxes
##   7. daldali_fpp_dusk.png       - 5-building modular row on Daldali Rd (dusk) vs legacy boxes
## Prints exact triangle counts, material counts, and draw calls (isolated row unbatched & MultiMesh-batched).

const OUT_DIR := "res://docs/phase1a/"
const TEX_DIR := "res://assets/textures/modular/"
const MOD_DIR := "res://assets/models/modular/"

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
	_mat_trim.normal_enabled = true
	_mat_trim.normal_texture = load(TEX_DIR + "patna_trim_normal.png") as Texture2D
	_mat_trim.normal_scale = 1.0
	var orm := load(TEX_DIR + "patna_trim_orm.png") as Texture2D
	_mat_trim.ao_enabled = true
	_mat_trim.ao_texture = orm
	_mat_trim.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	_mat_trim.ao_light_affect = 0.65
	_mat_trim.roughness_texture = orm
	_mat_trim.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	_mat_trim.roughness = 1.0
	_mat_trim.metallic_texture = orm
	_mat_trim.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	_mat_trim.metallic = 1.0

	_mat_glass = StandardMaterial3D.new()
	_mat_glass.resource_name = "Mat_PatnaGlassSign"
	_mat_glass.albedo_texture = load(TEX_DIR + "patna_glass_sign.png") as Texture2D
	_mat_glass.roughness = 0.42
	_mat_glass.metallic = 0.08
	_mat_glass.emission_enabled = true
	_mat_glass.emission_texture = load(TEX_DIR + "patna_glass_sign_emit.png") as Texture2D
	_mat_glass.emission_energy_multiplier = 0.15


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
	# Bind our 2 shared GPU materials by exported material name (zero duplicate texture copies!)
	for si: int in range(found.get_surface_count()):
		var old_mat := found.surface_get_material(si)
		var mname := old_mat.resource_name if old_mat != null else ""
		if "Glass" in mname or "Sign" in mname:
			found.surface_set_material(si, _mat_glass)
		else:
			found.surface_set_material(si, _mat_trim)
	return found


func _walk_nodes(n: Node) -> Array[Node]:
	var out: Array[Node] = [n]
	for c: Node in n.get_children():
		out.append_array(_walk_nodes(c))
	return out


func _spawn_mi(parent: Node3D, mesh: Mesh, pos: Vector3, rot_y: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation.y = rot_y
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


func _assemble_building(parent: Node3D, meshes: Dictionary, pos: Vector3, rot_y: float, floors: int, lod_suffix: String) -> void:
	var grp := Node3D.new()
	grp.position = pos
	grp.rotation.y = rot_y
	parent.add_child(grp)
	_spawn_mi(grp, meshes["shop" + lod_suffix], Vector3(0.0, 0.0, 0.0))
	var y_top := 3.40
	for _f: int in range(floors - 1):
		_spawn_mi(grp, meshes["upper" + lod_suffix], Vector3(0.0, y_top, 0.0))
		y_top += 3.20
	_spawn_mi(grp, meshes["roof" + lod_suffix], Vector3(0.0, y_top, 0.0))


func _add_studio_env(parent: Node3D, is_dusk: bool = false) -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	if is_dusk:
		sm.sky_top_color = Color(0.05, 0.10, 0.28)
		sm.sky_horizon_color = Color(0.92, 0.44, 0.22)
		sm.ground_horizon_color = Color(0.26, 0.16, 0.14)
		env.ambient_light_energy = 0.28
		env.fog_enabled = true
		env.fog_light_color = Color(0.52, 0.28, 0.20)
		env.fog_density = 0.0022
	else:
		sm.sky_top_color = Color(0.10, 0.30, 0.72)
		sm.sky_horizon_color = Color(0.84, 0.70, 0.52)
		sm.ground_horizon_color = Color(0.46, 0.40, 0.34)
		env.ambient_light_energy = 0.48
		env.fog_enabled = true
		env.fog_light_color = Color(0.76, 0.64, 0.50)
		env.fog_density = 0.0014
	sky.sky_material = sm
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.96
	we.environment = env
	parent.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	if is_dusk:
		sun.light_color = Color(1.0, 0.56, 0.32)
		sun.light_energy = 0.95
		sun.rotation_degrees = Vector3(-16.0, -52.0, 0.0)
	else:
		sun.light_color = Color(1.0, 0.87, 0.68)
		sun.light_energy = 2.05
		sun.rotation_degrees = Vector3(-30.0, -38.0, 0.0)
	parent.add_child(sun)


func _save_shot(abs_dir: String, fname: String) -> Dictionary:
	await _wait_frames(10)
	var img := root.get_texture().get_image()
	var err := img.save_png(abs_dir.path_join(fname))
	var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var prim := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var vram := float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / (1024.0 * 1024.0)
	print("[SHOT] %s | err=%d | DC=%d | PRIM=%d | VRAM=%.1fMB" % [fname, err, dc, prim, vram])
	return {"file": fname, "dc": dc, "prim": prim, "vram_mb": vram}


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


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var abs_dir := ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(abs_dir)

	_make_shared_materials()

	var meshes := {
		"shop": _load_module_mesh("patna_shopfront_a"),
		"shop_lod1": _load_module_mesh("patna_shopfront_a_lod1"),
		"shop_lod2": _load_module_mesh("patna_shopfront_a_lod2"),
		"upper": _load_module_mesh("patna_upper_balcony_a"),
		"upper_lod1": _load_module_mesh("patna_upper_balcony_a_lod1"),
		"upper_lod2": _load_module_mesh("patna_upper_balcony_a_lod2"),
		"roof": _load_module_mesh("patna_rooftop_tank_a"),
		"roof_lod1": _load_module_mesh("patna_rooftop_tank_a_lod1"),
		"roof_lod2": _load_module_mesh("patna_rooftop_tank_a_lod2"),
	}

	print("=== Per-Module Mesh Stats ===")
	for k: String in ["shop", "shop_lod1", "shop_lod2", "upper", "upper_lod1", "upper_lod2", "roof", "roof_lod1", "roof_lod2"]:
		var m: Mesh = meshes[k]
		print("  %-12s | tris=%4d | surfaces(mats)=%d" % [k, _count_mesh_tris(m), m.get_surface_count()])

	# =====================================================================
	# PART 1: Studio close-ups of each module + stack seam + LOD0/1/2 + isolated row perf!
	# =====================================================================
	var studio := Node3D.new()
	root.add_child(studio)
	_add_studio_env(studio, false)

	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(80.0, 80.0)
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color(0.32, 0.29, 0.25); gm.roughness = 0.94
	pm.material = gm; ground.mesh = pm
	studio.add_child(ground)

	var cam := Camera3D.new()
	cam.fov = 52.0
	cam.near = 0.08
	cam.far = 300.0
	studio.add_child(cam)
	cam.current = true

	# Isolated Module 1: Shopfront
	var m1 := _spawn_mi(studio, meshes["shop"], Vector3(0.0, 0.0, 0.0))
	cam.position = Vector3(2.9, 1.85, 4.9)
	cam.look_at(Vector3(0.0, 1.55, -0.3))
	await _save_shot(abs_dir, "closeup_shopfront.png")
	m1.queue_free(); await _wait_frames(2)

	# Isolated Module 2: Upper floor w/ balcony
	var m2 := _spawn_mi(studio, meshes["upper"], Vector3(0.0, 0.0, 0.0))
	cam.position = Vector3(3.1, 1.85, 5.2)
	cam.look_at(Vector3(0.0, 1.60, -0.4))
	await _save_shot(abs_dir, "closeup_upper_balcony.png")
	m2.queue_free(); await _wait_frames(2)

	# Isolated Module 3: Rooftop parapet + stairwell + tank
	var m3 := _spawn_mi(studio, meshes["roof"], Vector3(0.0, 0.0, 0.0))
	cam.position = Vector3(3.6, 3.6, 5.4)
	cam.look_at(Vector3(0.0, 1.05, -1.6))
	await _save_shot(abs_dir, "closeup_rooftop_tank.png")
	m3.queue_free(); await _wait_frames(2)

	# Stacked 3-story building seam verification + LOD0 / LOD1 / LOD2 side by side
	var stack_grp := Node3D.new()
	studio.add_child(stack_grp)
	_assemble_building(stack_grp, meshes, Vector3(-5.2, 0.0, 0.0), 0.0, 2, "")
	_assemble_building(stack_grp, meshes, Vector3(0.0, 0.0, 0.0), 0.0, 2, "_lod1")
	_assemble_building(stack_grp, meshes, Vector3(5.2, 0.0, 0.0), 0.0, 2, "_lod2")
	cam.position = Vector3(0.0, 4.4, 15.5)
	cam.look_at(Vector3(0.0, 4.1, -0.5))
	await _save_shot(abs_dir, "closeup_lod_compare.png")

	cam.position = Vector3(3.4, 3.4, 5.0)
	cam.look_at(Vector3(-4.2, 3.6, 0.0))
	await _save_shot(abs_dir, "closeup_stack_seam.png")
	stack_grp.queue_free(); await _wait_frames(2)

	# Isolated 5-building TEST ROW perf measurement (2, 3, 2, 3, 2 floors = 5 shops, 7 uppers, 5 roofs)
	var row_floors := [2, 3, 2, 3, 2]
	var row_unbatched := Node3D.new()
	studio.add_child(row_unbatched)
	for bi: int in range(row_floors.size()):
		_assemble_building(row_unbatched, meshes, Vector3((bi - 2) * 4.0, 0.0, 0.0), 0.0, row_floors[bi], "")
	cam.position = Vector3(-11.0, 1.55, 8.8)
	cam.look_at(Vector3(4.0, 3.8, -0.4))
	await _wait_frames(10)
	var unbatched_dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var unbatched_prim := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var row_tris_exact := 5 * _count_mesh_tris(meshes["shop"]) + 7 * _count_mesh_tris(meshes["upper"]) + 5 * _count_mesh_tris(meshes["roof"])
	print("[TEST ROW UNBATCHED] 5 buildings (5 shop + 7 upper + 5 roof) | exact_tris=%d | mats=2 | frame_DC=%d | frame_PRIM=%d (incl. ground+sky+shadow)" % [
		row_tris_exact, unbatched_dc, unbatched_prim
	])
	row_unbatched.queue_free(); await _wait_frames(2)

	# MultiMesh-batched 5-building row (exact Step 1B chunking pattern!)
	var row_mm := Node3D.new()
	studio.add_child(row_mm)
	var shop_xf: Array[Transform3D] = []
	var up_xf: Array[Transform3D] = []
	var rf_xf: Array[Transform3D] = []
	for bi: int in range(row_floors.size()):
		var bx := (bi - 2) * 4.0
		shop_xf.append(Transform3D(Basis.IDENTITY, Vector3(bx, 0.0, 0.0)))
		var yt := 3.40
		for _f: int in range(row_floors[bi] - 1):
			up_xf.append(Transform3D(Basis.IDENTITY, Vector3(bx, yt, 0.0)))
			yt += 3.20
		rf_xf.append(Transform3D(Basis.IDENTITY, Vector3(bx, yt, 0.0)))
	for spec: Array in [[meshes["shop"], shop_xf], [meshes["upper"], up_xf], [meshes["roof"], rf_xf]]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = spec[0]
		var xfs: Array[Transform3D] = spec[1]
		mm.instance_count = xfs.size()
		for i: int in range(xfs.size()):
			mm.set_instance_transform(i, xfs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		row_mm.add_child(mmi)
	await _wait_frames(10)
	var mm_dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var mm_prim := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	print("[TEST ROW MULTIMESH] 5 buildings (3 MMIs) | exact_tris=%d | mats=2 | frame_DC=%d | frame_PRIM=%d" % [
		row_tris_exact, mm_dc, mm_prim
	])
	studio.queue_free(); await _wait_frames(4)

	# =====================================================================
	# PART 2: Real Daldali Rd Placement (5 assembled buildings vs legacy boxes!)
	#         Rider FPP height (y=1.48m), BOTH golden_hour AND dusk!
	# =====================================================================
	var p_park := PatnaRoadGraph.get_node_pos("daldali_park")
	var p_kab := PatnaRoadGraph.get_node_pos("daldali_kabiraj")
	var dir2 := (p_kab - p_park).normalized()
	var right2 := Vector2(-dir2.y, dir2.x) # West side (+right2) vs East side (-right2)
	# Place the 5 modular buildings along the SUNLIT WEST side facing EAST directly across
	# Daldali Rd from the untouched legacy box buildings on the EAST side!
	var face_east_yaw := atan2(-right2.x, -right2.y) # glTF +Z front points toward road centerline!

	for tod: String in ["golden_hour", "dusk"]:
		WorldBuilder.time_of_day = tod
		_mat_glass.emission_energy_multiplier = 1.25 if tod == "dusk" else 0.08
		var holder := Node3D.new()
		root.add_child(holder)

		var wb := WorldBuilder.new(); holder.add_child(wb)
		var bike := MotorcycleBody.new(); bike.config = BikeConfig.new(); holder.add_child(bike)
		var td := TrafficDirector.new(); td.bike_body = bike; holder.add_child(td)
		var lm := LessonManager.new(); holder.add_child(lm)
		var built := wb.build_world("DaldaliGali", bike, td, lm)
		var wr: Node3D = built["root"]
		holder.add_child(wr)
		# Keep rider bike slightly behind camera so it doesn't clutter comparison frame
		bike.global_position = Vector3(p_park.x, 0.35, p_park.y - 6.0)

		var mod_row := Node3D.new()
		mod_row.name = "Step1AModularRow"
		wr.add_child(mod_row)
		var start_t := 10.5
		var row_f := [2, 3, 2, 3, 2]
		for bi: int in range(row_f.size()):
			var bpos2 := p_park + dir2 * (start_t + float(bi) * 4.0) + right2 * 2.55
			_assemble_building(mod_row, meshes, Vector3(bpos2.x, 0.0, bpos2.y), face_east_yaw, row_f[bi], "")

		# Gentle canyon sky-bounce / streetlight fill so damp bases & road remain legible (no pitch black)
		var fill := OmniLight3D.new()
		fill.position = Vector3((p_park + dir2 * 16.0).x, 5.2, (p_park + dir2 * 16.0).y)
		if tod == "dusk":
			fill.light_color = Color(1.0, 0.72, 0.42)
			fill.light_energy = 3.2
			fill.omni_range = 28.0
		else:
			fill.light_color = Color(0.95, 0.90, 0.80)
			fill.light_energy = 2.0
			fill.omni_range = 32.0
		wr.add_child(fill)

		var fpp_cam := Camera3D.new()
		fpp_cam.fov = 68.0
		fpp_cam.near = 0.08
		fpp_cam.far = 360.0
		# Rider FPP height (1.48m), standing on Daldali Rd just north of the modular row,
		# looking straight down the gali: LEGACY boxes on LEFT vs NEW modular kit on RIGHT (sunlit)!
		var cam_p2 := p_park + dir2 * 5.2 - right2 * 0.55
		var look_p2 := p_park + dir2 * 24.5
		fpp_cam.position = Vector3(cam_p2.x, 1.48, cam_p2.y)
		wr.add_child(fpp_cam)
		fpp_cam.look_at(Vector3(look_p2.x, 2.75, look_p2.y))
		fpp_cam.current = true

		await _wait_frames(14)
		var out_name := "daldali_fpp_golden.png" if tod == "golden_hour" else "daldali_fpp_dusk.png"
		await _save_shot(abs_dir, out_name)

		holder.queue_free()
		await _wait_frames(4)

	print("=== STEP 1A PREVIEW & BENCHMARK COMPLETE ===")
	quit(0)
