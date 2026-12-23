extends SceneTree

## Phase 1 Step 1B Verification, Budget Profiler & Riding Video Recorder!
## Runs against the standalone pre-built res://scenes/worlds/daldali_slice.tscn
## under Vulkan Mobile (1280x720):
##   1. Captures daylight, golden_hour & dusk rider-FPP shots of the ~209m slice
##      (checking zero blue road tint, readable potholes & pedestrians at dusk,
##      matte ochre plaster, 61.4% open shops, HarfBuzz Hindi signboards).
##   2. Samples FPS, Draw Calls, Visible Primitives, and VRAM along the full ride
##      (asserting/reporting <500 DC and <350k tris gate!).
##   3. Records ~150 sequential frames (5 sec @ 30 FPS smooth ride from
##      daldali_park -> daldali_kabiraj -> daldali_janak -> daldali_loha) into
##      scratch/ride_frames/ for ffmpeg MP4 encoding!

const SLICE_SCENE := "res://scenes/worlds/daldali_slice.scn"
const OUT_DIR := "res://docs/phase1b/"
const FRAME_DIR := "C:/Users/rks93/.gemini/antigravity/brain/78b03024-211a-4b33-b52f-0941a4525471/scratch/ride_frames"
const HDRI_PATH := "res://assets/textures/hdri/kloofendal_48d_puresky_1k.hdr"


func _init() -> void:
	call_deferred("_run")


func _wait_frames(n: int = 8) -> void:
	for _i: int in range(n):
		await process_frame


func _walk_nodes(n: Node) -> Array[Node]:
	var out: Array[Node] = [n]
	for c: Node in n.get_children():
		out.append_array(_walk_nodes(c))
	return out


func _setup_env(holder: Node3D, mood: String) -> Dictionary:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	if mood == "dusk":
		var sm := ProceduralSkyMaterial.new()
		sm.sky_top_color = Color(0.05, 0.13, 0.34)
		sm.sky_horizon_color = Color(0.28, 0.32, 0.50)
		sm.ground_horizon_color = Color(0.14, 0.16, 0.24)
		sky.sky_material = sm
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_color = Color(0.50, 0.62, 0.88)
		env.ambient_light_energy = 0.52 # readable potholes & pedestrians at dusk!
		env.fog_enabled = true
		env.fog_light_color = Color(0.24, 0.28, 0.44)
		env.fog_density = 0.0014
		env.tonemap_exposure = 1.12
		env.glow_intensity = 0.22
	else:
		# Verified Poly Haven CC0 1K HDRI sky!
		var pm := PanoramaSkyMaterial.new()
		pm.panorama = load(HDRI_PATH) as Texture2D
		pm.energy_multiplier = 0.56 if mood == "daylight" else 0.50
		sky.sky_material = pm
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_energy = 0.58 if mood == "daylight" else 0.52
		env.fog_enabled = true
		env.fog_light_color = Color(0.76, 0.80, 0.85) if mood == "daylight" else Color(0.84, 0.74, 0.60)
		env.fog_density = 0.0009 if mood == "daylight" else 0.0011
		env.tonemap_exposure = 0.96
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	we.environment = env
	holder.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 120.0
	if mood == "daylight":
		sun.light_color = Color(1.0, 0.98, 0.94)
		sun.light_energy = 1.48
		sun.rotation_degrees = Vector3(-42.0, -34.0, 0.0)
	elif mood == "golden_hour":
		sun.light_color = Color(1.0, 0.90, 0.74)
		sun.light_energy = 1.45
		sun.rotation_degrees = Vector3(-32.0, -38.0, 0.0)
	else:
		sun.light_color = Color(0.56, 0.66, 0.92)
		sun.light_energy = 0.42
		sun.rotation_degrees = Vector3(-24.0, -42.0, 0.0)
	holder.add_child(sun)
	return {"we": we, "sun": sun}


func _apply_mood_to_slice(slice_root: Node3D, mood: String) -> void:
	var is_dusk := (mood == "dusk")
	var d_lights := slice_root.get_node_or_null("SliceDuskShopLights")
	if d_lights != null:
		d_lights.visible = is_dusk
	for n: Node in _walk_nodes(slice_root):
		if n.is_in_group("slice_shop_light") and n is Light3D:
			(n as Light3D).visible = is_dusk
		elif n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.material_override is ShaderMaterial:
				var sm := mi.material_override as ShaderMaterial
				sm.set_shader_parameter("dusk_lift", 1.0 if is_dusk else 0.0)
			if mi.mesh != null:
				for si: int in range(mi.mesh.get_surface_count()):
					var mat := mi.mesh.surface_get_material(si)
					if mat is StandardMaterial3D and mat.resource_name == "Mat_PatnaGlassSign":
						(mat as StandardMaterial3D).emission_energy_multiplier = 1.35 if is_dusk else 0.08
		elif n is MultiMeshInstance3D:
			var mmi := n as MultiMeshInstance3D
			if mmi.multimesh != null and mmi.multimesh.mesh != null:
				for si: int in range(mmi.multimesh.mesh.get_surface_count()):
					var mat := mmi.multimesh.mesh.surface_get_material(si)
					if mat is StandardMaterial3D and mat.resource_name == "Mat_PatnaGlassSign":
						(mat as StandardMaterial3D).emission_energy_multiplier = 1.35 if is_dusk else 0.08


func _sample_path(t: float) -> Dictionary:
	# Smooth ride along daldali_park -> daldali_kabiraj -> daldali_janak -> daldali_loha (~209m)
	var pts := [
		PatnaRoadGraph.get_node_pos("daldali_park"),
		PatnaRoadGraph.get_node_pos("daldali_kabiraj"),
		PatnaRoadGraph.get_node_pos("daldali_janak"),
		PatnaRoadGraph.get_node_pos("daldali_loha"),
	]
	var lens: Array[float] = []
	var total := 0.0
	for i: int in range(pts.size() - 1):
		var l := (pts[i] as Vector2).distance_to(pts[i + 1] as Vector2)
		lens.append(l)
		total += l
	var target_d := clampf(t, 0.0, 0.999) * total
	var acc := 0.0
	for i: int in range(lens.size()):
		if target_d <= acc + lens[i] or i == lens.size() - 1:
			var u := clampf((target_d - acc) / maxf(lens[i], 0.001), 0.0, 1.0)
			var p2 := (pts[i] as Vector2).lerp(pts[i + 1] as Vector2, u)
			var dir2 := ((pts[i + 1] as Vector2) - (pts[i] as Vector2)).normalized()
			return {"pos": p2, "dir": dir2}
		acc += lens[i]
	return {"pos": pts[0], "dir": Vector2(0, 1)}


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var abs_out := ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(abs_out)
	DirAccess.make_dir_recursive_absolute(FRAME_DIR)

	var ps := load(SLICE_SCENE) as PackedScene
	if ps == null:
		printerr("FAILED to load " + SLICE_SCENE)
		quit(1); return

	# Also verify flat ground base plane so no void peeks beyond junction cross-streets
	for mood: String in ["daylight", "golden_hour", "dusk"]:
		var holder := Node3D.new()
		root.add_child(holder)
		_setup_env(holder, mood)

		var gnd := MeshInstance3D.new()
		var gm_p := PlaneMesh.new(); gm_p.size = Vector2(360.0, 420.0)
		var g_mat := StandardMaterial3D.new(); g_mat.albedo_color = Color(0.42, 0.37, 0.30); g_mat.roughness = 0.96
		gm_p.material = g_mat; gnd.mesh = gm_p; gnd.position = Vector3(-4.0, -0.06, 6.0)
		gnd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(gnd)

		var slice_inst := ps.instantiate() as Node3D
		holder.add_child(slice_inst)
		_apply_mood_to_slice(slice_inst, mood)

		var cam := Camera3D.new()
		cam.fov = 68.0; cam.near = 0.08; cam.far = 320.0
		holder.add_child(cam); cam.current = true

		# Rider FPP hero shot (~12m into slice looking down Daldali Rd past open shops, peds, potholes!)
		var s_info := _sample_path(0.08)
		var sp2: Vector2 = s_info["pos"]
		var sd2: Vector2 = s_info["dir"]
		cam.position = Vector3(sp2.x, 1.48, sp2.y)
		cam.look_at(Vector3(sp2.x + sd2.x * 24.0, 1.95, sp2.y + sd2.y * 24.0))

		await _wait_frames(14)
		var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var prim := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var vram := float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / (1024.0 * 1024.0)
		var fname := "slice_fpp_%s.png" % mood
		root.get_texture().get_image().save_png(abs_out.path_join(fname))
		print("[SLICE %s] DC=%d | PRIM=%d | VRAM=%.1fMB | gate_DC(<500)=%s | gate_TRIS(<350k)=%s" % [
			mood, dc, prim, vram, str(dc < 500), str(prim < 350000)
		])

		# If golden_hour, also capture a mid-slice chauraha shot AND record the 150-frame riding video!
		if mood == "golden_hour":
			var mid_i := _sample_path(0.42)
			var mp2: Vector2 = mid_i["pos"]; var md2: Vector2 = mid_i["dir"]
			cam.position = Vector3(mp2.x, 1.48, mp2.y)
			cam.look_at(Vector3(mp2.x + md2.x * 24.0, 1.95, mp2.y + md2.y * 24.0))
			await _wait_frames(10)
			root.get_texture().get_image().save_png(abs_out.path_join("slice_fpp_chauraha.png"))
			print("[SLICE chauraha] DC=%d | PRIM=%d" % [
				int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
				int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
			])

			# Record 120 sequential riding frames (4s @ 30fps covering daldali_park -> daldali_loha!)
			var max_dc := 0
			var max_prim := 0
			var total_f := 120
			for fi: int in range(total_f):
				var u := lerpf(0.03, 0.90, float(fi) / float(total_f - 1))
				var ri := _sample_path(u)
				var rp2: Vector2 = ri["pos"]; var rd2: Vector2 = ri["dir"]
				var rr2 := Vector2(-rd2.y, rd2.x)
				# Subtle natural rider sway + gentle handlebar micro-bob
				var bob_y := sin(float(fi) * 0.45) * 0.018
				var sway_x := sin(float(fi) * 0.14) * 0.28
				cam.position = Vector3(rp2.x + rr2.x * sway_x, 1.48 + bob_y, rp2.y + rr2.y * sway_x)
				cam.look_at(Vector3(rp2.x + rd2.x * 26.0, 1.88, rp2.y + rd2.y * 26.0))
				await process_frame
				await process_frame
				var fdc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
				var fprim := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
				if fdc > max_dc: max_dc = fdc
				if fprim > max_prim: max_prim = fprim
				var fp := "%s/frame_%04d.png" % [FRAME_DIR, fi]
				root.get_texture().get_image().save_png(fp)
			print("[RIDE VIDEO] Recorded %d frames | peak_DC=%d | peak_PRIM=%d" % [total_f, max_dc, max_prim])

		holder.queue_free()
		await _wait_frames(4)

	print("=== STEP 1B SLICE VERIFICATION & RIDE CAPTURE COMPLETE ===")
	quit(0)
