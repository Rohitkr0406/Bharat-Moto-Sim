extends SceneTree

## Verifies that the new modular Patna building kit appears across the ENTIRE
## Patna / Daldali map (far outside the spawn vertical slice), capturing full-game
## Main.tscn screenshots WITH HUD and reporting DC / PRIM / VRAM at each spot!

const OUT_DIR := "res://docs/phase1b1/"


func _init() -> void:
	call_deferred("_run")


func _wait_frames(n: int = 10) -> void:
	for _i: int in range(n):
		await process_frame


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var abs_out := ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(abs_out)

	WorldBuilder.time_of_day = "golden_hour"
	var main := (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await _wait_frames(10)
	main.call("_start_session", 7) # Lesson 8: DaldaliGali
	await _wait_frames(18)

	var bike: MotorcycleBody = main.get("_bike") as MotorcycleBody
	var cockpit: Node = main.get("_cockpit") as Node
	var wc: Node3D = main.get("_world_container") as Node3D
	var mod_nodes := wc.find_children("PatnaMod_*", "MultiMeshInstance3D", true, false)
	var total_mod_inst := 0
	for n: Node in mod_nodes:
		var mmi := n as MultiMeshInstance3D
		if mmi.multimesh != null:
			total_mod_inst += mmi.multimesh.instance_count
	print("[WHOLE MAP CHECK] PatnaMod_* MMIs=%d | total module instances=%d" % [mod_nodes.size(), total_mod_inst])

	var spots: Array[Dictionary] = [
		{"id": "spawn_daldali",      "a": "daldali_park",       "b": "daldali_kabiraj"},
		{"id": "janak_kishore",      "a": "janak_mid",          "b": "rajendra_janak"},
		{"id": "thakurbari_rd",      "a": "thakurbari_park",    "b": "thakurbari_kabiraj"},
		{"id": "kadamkuan_chauraha", "a": "kadamkuan_chauraha", "b": "rajendra_s"},
		{"id": "exhibition_rd",      "a": "ex_ambedkar",        "b": "ex_mid"},
	]

	for sp: Dictionary in spots:
		var xf := PatnaRoadGraph.get_spawn_transform(Vector3.ZERO, str(sp["a"]), str(sp["b"]))
		bike.reset_bike(xf)
		if cockpit != null:
			cockpit.set("use_first_person", false)
			cockpit.call("apply_camera_mode")
		await _wait_frames(14)
		var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var prim := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var vram := float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1048576.0
		print("[SPOT %-20s] DC=%4d | PRIM=%7d | VRAM=%.1f MB" % [str(sp["id"]), dc, prim, vram])
		root.get_texture().get_image().save_png(abs_out.path_join("wholemap_%s.png" % str(sp["id"])))

	# Also check FPP mirrors ON/OFF at spawn
	bike.reset_bike(PatnaRoadGraph.get_spawn_transform(Vector3.ZERO, "daldali_park", "daldali_kabiraj"))
	if cockpit != null:
		cockpit.set("use_first_person", true)
		cockpit.call("apply_camera_mode")
		cockpit.set("mirrors_enabled", true)
	await _wait_frames(12)
	var dc_on := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var pr_on := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var vr := float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1048576.0
	if cockpit != null:
		cockpit.set("mirrors_enabled", false)
	await _wait_frames(10)
	var dc_off := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var pr_off := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	print("[SPAWN FPP] mirrors=ON: DC=%d PRIM=%d | mirrors=OFF: DC=%d PRIM=%d | VRAM=%.1f MB" % [dc_on, pr_on, dc_off, pr_off, vr])

	main.queue_free()
	await _wait_frames(4)
	quit(0)
