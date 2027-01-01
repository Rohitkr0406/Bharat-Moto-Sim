extends SceneTree

## Desktop / VM real-renderer spot shooter for T0..T10 comparisons.
## Usage:
##   xvfb-run -a godot --path . -s res://tools/shot_spots.gd -- --out=docs/shots_baseline --md=docs/baseline_1227.md
## Never run with --headless (dummy renderer gives blank images and 0 draw/tri counts).

const SPOTS: Array[Dictionary] = [
	{"id": "S01_gali_entrance", "pos": Vector3(11.0, 2.2, -51.6), "look": Vector3(45.0, 1.5, -48.8), "note": "Kabiraj D N Roy Rd entrance from Daldali"},
	{"id": "S02_shop_street", "pos": Vector3(44.0, 2.2, -48.8), "look": Vector3(84.0, 1.5, -45.5), "note": "Kabiraj D N Roy Rd mid shop stretch"},
	{"id": "S03_daldali_slice", "pos": Vector3(13.8, 2.2, -80.6), "look": Vector3(6.0, 1.5, -52.0), "note": "Daldali Rd hero slice reference"},
	{"id": "S04_kabiraj_park", "pos": Vector3(96.0, 2.4, -44.5), "look": Vector3(106.0, 1.2, -68.0), "note": "Kabiraj Rd by Samaddar Park"},
	{"id": "S05_jp_golambar", "pos": Vector3(-390.0, 2.5, -236.0), "look": Vector3(-420.0, 1.2, -245.0), "note": "JP Golambar roundabout"},
	{"id": "S06_bakarganj_void", "pos": Vector3(150.0, 2.4, -244.0), "look": Vector3(150.0, 1.5, -290.0), "note": "Bakarganj Rd facing north off-road area"},
	{"id": "S07_gali_reverse", "pos": Vector3(32.0, 2.0, -50.0), "look": Vector3(32.0, 1.5, -57.0), "note": "Gali facing close wall / reverse cam test"},
	{"id": "S08_samaddar_wall", "pos": Vector3(84.0, 2.2, -50.0), "look": Vector3(106.0, 1.2, -68.0), "note": "Samaddar Park boundary wall"},
	{"id": "S09_ex_ambedkar_jn", "pos": Vector3(-374.0, 2.4, -112.0), "look": Vector3(-310.0, 1.5, -109.0), "note": "Exhibition x Ambedkar Link junction"},
	{"id": "S10_top_subhash", "pos": Vector3(-80.0, 240.0, -160.0), "look": Vector3(-80.0, 0.0, -160.0), "ortho": 210.0, "note": "Top view A2 Subhash Park / Gandhi Maidan"},
	{"id": "S11_top_bakarganj", "pos": Vector3(330.0, 240.0, -150.0), "look": Vector3(330.0, 0.0, -150.0), "ortho": 240.0, "note": "Top view A4 Bakarganj / Bari Path / Dariyapur"},
	{"id": "S12_top_ayurvedic", "pos": Vector3(120.0, 240.0, 180.0), "look": Vector3(120.0, 0.0, 180.0), "ortho": 260.0, "note": "Top view C3 Ayurvedic Campus / Lohanipur"},
	{"id": "S13_top_golambar", "pos": Vector3(-390.0, 240.0, -220.0), "look": Vector3(-390.0, 0.0, -220.0), "ortho": 200.0, "note": "Top view A1 JP Golambar"},
	{"id": "E01_ex_south_rb", "pos": Vector3(-458.0, 2.5, 240.0), "look": Vector3(-458.0, 1.5, 195.0), "note": "Exhibition Rd Chouraha roundabout"},
	{"id": "E02_kadamkuan_jn", "pos": Vector3(106.0, 2.4, 128.0), "look": Vector3(175.0, 1.5, 134.0), "note": "Kadamkuan Chauraha"},
	{"id": "E03_thakurbari_jn", "pos": Vector3(206.0, 2.4, -92.0), "look": Vector3(198.0, 1.5, -34.0), "note": "Thakurbari x Park Rd junction"},
	{"id": "E04_chudi_gali", "pos": Vector3(226.0, 2.2, -28.0), "look": Vector3(218.0, 1.5, 32.0), "note": "Chudi Gali tight lane"},
	{"id": "E05_kabari_end", "pos": Vector3(-348.0, 2.2, -23.0), "look": Vector3(-312.0, 1.5, -24.0), "note": "Kabari Gali dead-end spur"},
	{"id": "E06_gali3_jn", "pos": Vector3(-116.0, 2.2, -4.0), "look": Vector3(-185.0, 1.5, -2.0), "note": "Gali No 3 / 1 chauraha"},
]


func _init() -> void:
	call_deferred("_run")


func _wait(n: int) -> void:
	for _i: int in range(n):
		await process_frame


func _count_nodes(n: Node) -> int:
	var c := 1
	for ch: Node in n.get_children():
		c += _count_nodes(ch)
	return c


func _run() -> void:
	var out_dir := "/tmp/bms_shots"
	var md_path := ""
	var skip_top := false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
		elif arg.begins_with("--md="):
			md_path = arg.trim_prefix("--md=")
		elif arg == "--no-top":
			skip_top = true

	DirAccess.make_dir_recursive_absolute(out_dir)
	var t0 := Time.get_ticks_usec()
	await _wait(3)
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await _wait(4)
	var lessons = load("res://tools/LessonManager.gd")
	var idx := -1
	for i: int in range(lessons.LESSONS.size()):
		if str(lessons.LESSONS[i].get("id", "")) == "FREE_ROAM":
			idx = i
	var build_t0 := Time.get_ticks_usec()
	main._start_session(idx, "DaldaliGali")
	while main._loading_in_progress:
		await process_frame
	var build_ms := float(Time.get_ticks_usec() - build_t0) / 1000.0
	await _wait(12)

	var origin: Vector3 = load("res://tools/WorldBuilder.gd").FREE_ROAM_DALDALI_ORIGIN
	var bike := main.get("_bike") as Node3D
	if bike != null:
		bike.process_mode = Node.PROCESS_MODE_DISABLED
	# Hide HUD layers for clean scene inspection (keep geometry/fog/lighting intact).
	var hidden_ui: Array[CanvasLayer] = []
	var stack: Array[Node] = [main]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		if nd is CanvasLayer and (nd as CanvasLayer).visible:
			(nd as CanvasLayer).visible = false
			hidden_ui.append(nd as CanvasLayer)
		for ch: Node in nd.get_children():
			stack.append(ch)

	var total_nodes := _count_nodes(root)
	var world_env: Environment = null
	var env_stack: Array[Node] = [main]
	while not env_stack.is_empty():
		var en: Node = env_stack.pop_back()
		if en is WorldEnvironment and (en as WorldEnvironment).environment != null:
			world_env = (en as WorldEnvironment).environment
			break
		for ch: Node in en.get_children():
			env_stack.append(ch)
	var orig_fog_enabled: bool = world_env.fog_enabled if world_env != null else false

	var cam := Camera3D.new()
	cam.near = 0.15
	cam.far = 1200.0
	cam.fov = 68.0
	root.add_child(cam)
	cam.current = true
	root.size = Vector2i(960, 540)

	var rows: Array[String] = []
	var max_dc := 0
	var max_tris := 0
	var sum_dc := 0
	var sum_tris := 0
	var rider_count := 0

	for sp: Dictionary in SPOTS:
		var sid := str(sp["id"])
		var is_ortho := sp.has("ortho")
		if is_ortho and skip_top:
			continue
		if world_env != null:
			world_env.fog_enabled = (not is_ortho) and orig_fog_enabled
		var p: Vector3 = origin + (sp["pos"] as Vector3)
		var lk: Vector3 = origin + (sp["look"] as Vector3)
		if is_ortho:
			cam.projection = Camera3D.PROJECTION_ORTHOGONAL
			cam.size = float(sp["ortho"])
			cam.global_position = p
			cam.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		else:
			cam.projection = Camera3D.PROJECTION_PERSPECTIVE
			cam.fov = 68.0
			cam.global_position = p
			cam.look_at(lk, Vector3.UP)
		await _wait(6)
		var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var tris := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var img := root.get_texture().get_image()
		var png_path := out_dir.path_join(sid + ".png")
		img.save_png(png_path)
		print("SPOT %s | draws=%d | tris=%d | saved=%s" % [sid, dc, tris, png_path])
		if not is_ortho:
			rider_count += 1
			sum_dc += dc
			sum_tris += tris
			max_dc = maxi(max_dc, dc)
			max_tris = maxi(max_tris, tris)
		rows.append("| `%s` | %s | %d | %d | %s |" % [sid, "top" if is_ortho else "rider", dc, tris, str(sp.get("note", ""))])

	var avg_dc := int(round(float(sum_dc) / maxf(float(rider_count), 1.0)))
	var avg_tris := int(round(float(sum_tris) / maxf(float(rider_count), 1.0)))
	var total_s := float(Time.get_ticks_usec() - t0) / 1000000.0
	print("SUMMARY build_ms=%.1f nodes=%d rider_avg_draws=%d rider_max_draws=%d rider_avg_tris=%d rider_max_tris=%d total_s=%.1f" % [
		build_ms, total_nodes, avg_dc, max_dc, avg_tris, max_tris, total_s
	])

	if not md_path.is_empty():
		var md := "# Baseline Measurements (2026-12-27, T0)\n\n"
		md += "- **Renderer**: `%s` (`%s`), `xvfb-run -a`, `960x540`\n" % [
			RenderingServer.get_current_rendering_method(),
			RenderingServer.get_video_adapter_name()
		]
		md += "- **Build time (`_start_session` DaldaliGali free roam)**: `%.1f ms`\n" % build_ms
		md += "- **Total scene nodes**: `%d`\n" % total_nodes
		md += "- **Rider-view avg / max draw calls**: `%d` / `%d` (budget `< 500`)\n" % [avg_dc, max_dc]
		md += "- **Rider-view avg / max triangles**: `%d` / `%d` (budget `< 350,000`)\n" % [avg_tris, max_tris]
		md += "- **Phone FPS**: not verified (VM uses software Vulkan Lavapipe)\n\n"
		md += "| Spot | View | Draw Calls | Triangles | Note |\n"
		md += "|------|------|-----------:|----------:|------|\n"
		for r: String in rows:
			md += r + "\n"
		var f := FileAccess.open(md_path, FileAccess.WRITE)
		if f != null:
			f.store_string(md)
			f.close()
			print("WROTE ", md_path)
	quit(0)
