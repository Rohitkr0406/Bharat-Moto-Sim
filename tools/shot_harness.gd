extends SceneTree

## Phase 0 Baseline Shot Harness & Performance Profiler for Bharat Moto Sim.
## Loads each map, captures 6 fixed camera angles (rider_fpp, rider_tpp,
## street_1, street_2, street_3, top_down) at 1280x720 Vulkan Mobile, and writes
## exact per-shot & summary stats (FPS, draw calls, visible primitives, VRAM,
## texture/buffer memory, scene nodes) to docs/baseline/baseline_stats.json.
##
## Usage:
##   godot --rendering-method mobile --path . -s tools/shot_harness.gd
##   godot --rendering-method mobile --path . -s tools/shot_harness.gd -- --maps=DaldaliGali,MarineDrive

const OUT_ROOT := "res://docs/baseline/"
const SETTLE_FRAMES := 16
const CAPTURE_WAIT_FRAMES := 8

var _target_maps: Array[String] = [
	"DaldaliGali",
	"MarineDrive",
	"CityArterial",
	"TrainingYard",
	"RTO_TestTrack",
	"FreeRoamWorld",
]


func _init() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--maps="):
			var raw := arg.substr(7)
			var parsed: Array[String] = []
			for part: String in raw.split(",", false):
				parsed.append(part.strip_edges())
			if not parsed.is_empty():
				_target_maps = parsed
	call_deferred("_run")


func _wait_frames(n: int) -> void:
	for _i: int in range(n):
		await process_frame


func _capture_and_measure(map_name: String, shot_name: String, abs_dir: String) -> Dictionary:
	await _wait_frames(CAPTURE_WAIT_FRAMES)
	var stats := DebugStatsOverlay.gather_stats(self)
	var file_path := abs_dir.path_join(shot_name + ".png")
	var img := root.get_texture().get_image()
	var err := -1
	if img != null and not img.is_empty():
		err = img.save_png(file_path)
	stats["shot"] = shot_name
	stats["file"] = "%s/%s.png" % [map_name, shot_name]
	stats["save_err"] = err
	print("[SHOT] %s/%s | FPS=%d DC=%d PRIM=%d VRAM=%.1fMB NODES=%d" % [
		map_name, shot_name,
		int(stats["fps"]), int(stats["draw_calls"]), int(stats["primitives"]),
		float(stats["vram_mb"]), int(stats["nodes"]),
	])
	return stats


func _get_shot_cameras(map_name: String) -> Array[Dictionary]:
	match map_name:
		"DaldaliGali":
			var p_park := PatnaRoadGraph.get_node_pos("daldali_park")
			var p_janak := PatnaRoadGraph.get_node_pos("daldali_janak")
			var p_loha := PatnaRoadGraph.get_node_pos("daldali_loha")
			var p_kadam := PatnaRoadGraph.get_node_pos("kadamkuan_chauraha")
			return [
				{"name": "street_1", "pos": Vector3(p_park.x, 2.2, p_park.y + 8.0), "look": Vector3(p_janak.x, 1.8, p_janak.y)},
				{"name": "street_2", "pos": Vector3(p_janak.x, 2.4, p_janak.y + 10.0), "look": Vector3(p_loha.x, 1.8, p_loha.y)},
				{"name": "street_3", "pos": Vector3(p_kadam.x + 12.0, 3.0, p_kadam.y + 14.0), "look": Vector3(p_kadam.x - 4.0, 2.0, p_kadam.y - 8.0)},
				{"name": "top_down", "pos": Vector3(0.0, 220.0, 10.0), "look": Vector3(0.0, 0.0, 0.0)},
			]
		"MarineDrive":
			var kurji := MarineDriveRoadGraph.get_node_pos3("kurji_park")
			var pmch := MarineDriveRoadGraph.get_node_pos3("pmch_junction")
			var atal := MarineDriveRoadGraph.get_node_pos3("atal_fci")
			return [
				{"name": "street_1", "pos": Vector3(-55.0, 18.0, 62.0), "look": Vector3(0.0, 4.0, -90.0)},
				{"name": "street_2", "pos": kurji + Vector3(-28.0, 6.5, 16.0), "look": kurji + Vector3(55.0, 1.8, -12.0)},
				{"name": "street_3", "pos": pmch + Vector3(-36.0, 6.0, 12.0), "look": pmch + Vector3(45.0, 4.0, -6.0)},
				{"name": "top_down", "pos": Vector3(420.0, 380.0, 180.0), "look": Vector3(420.0, 0.0, 80.0)},
			]
		"CityArterial":
			return [
				{"name": "street_1", "pos": Vector3(2.4, 2.2, -16.0), "look": Vector3(2.4, 1.8, -80.0)},
				{"name": "street_2", "pos": Vector3(2.5, 3.4, -96.0), "look": Vector3(3.0, 1.6, -134.0)},
				{"name": "street_3", "pos": Vector3(-3.0, 3.0, -175.0), "look": Vector3(2.0, 1.6, -210.0)},
				{"name": "top_down", "pos": Vector3(0.0, 145.0, -125.0), "look": Vector3(0.0, 0.0, -125.0)},
			]
		"TrainingYard":
			return [
				{"name": "street_1", "pos": Vector3(0.0, 2.5, 10.0), "look": Vector3(0.0, 1.2, -25.0)},
				{"name": "street_2", "pos": Vector3(-16.0, 3.2, -10.0), "look": Vector3(10.0, 1.0, -35.0)},
				{"name": "street_3", "pos": Vector3(18.0, 4.0, -52.0), "look": Vector3(0.0, 1.0, -18.0)},
				{"name": "top_down", "pos": Vector3(0.0, 95.0, -24.0), "look": Vector3(0.0, 0.0, -24.0)},
			]
		"RTO_TestTrack":
			return [
				{"name": "street_1", "pos": Vector3(0.0, 2.6, 6.0), "look": Vector3(0.0, 1.2, -22.0)},
				{"name": "street_2", "pos": Vector3(14.0, 3.6, -14.0), "look": Vector3(-4.0, 1.0, -26.0)},
				{"name": "street_3", "pos": Vector3(-12.0, 4.0, -40.0), "look": Vector3(0.0, 1.2, -14.0)},
				{"name": "top_down", "pos": Vector3(0.0, 88.0, -26.0), "look": Vector3(0.0, 0.0, -26.0)},
			]
		_: # FreeRoamWorld
			var d_orig := WorldBuilder.FREE_ROAM_DALDALI_ORIGIN
			var m_orig := WorldBuilder.FREE_ROAM_MARINE_DRIVE_ORIGIN
			var c_orig := WorldBuilder.FREE_ROAM_CITY_ORIGIN
			return [
				{"name": "street_1", "pos": c_orig + Vector3(2.4, 3.2, -18.0), "look": c_orig + Vector3(2.4, 1.6, -80.0)},
				{"name": "street_2", "pos": d_orig + Vector3(14.0, 2.6, -78.0), "look": d_orig + Vector3(-2.0, 1.6, 0.0)},
				{"name": "street_3", "pos": m_orig + Vector3(-48.0, 20.0, 62.0), "look": m_orig + Vector3(0.0, 4.0, -90.0)},
				{"name": "top_down", "pos": Vector3(220.0, 680.0, -760.0), "look": Vector3(220.0, 0.0, -760.0)},
			]


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var abs_root := ProjectSettings.globalize_path(OUT_ROOT)
	DirAccess.make_dir_recursive_absolute(abs_root)

	var wb := WorldBuilder.new()
	root.add_child(wb)
	var td := TrafficDirector.new()
	root.add_child(td)
	var lm := LessonManager.new()
	root.add_child(lm)

	var report: Dictionary = {
		"generated_at": Time.get_datetime_string_from_system(false, true),
		"renderer": str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "")),
		"viewport": "1280x720",
		"graphics_quality": WorldBuilder.graphics_quality,
		"time_of_day": WorldBuilder.time_of_day,
		"maps": {},
	}

	var ext_cam := Camera3D.new()
	ext_cam.fov = 62.0
	ext_cam.near = 0.2
	ext_cam.far = 1600.0
	root.add_child(ext_cam)

	for map_name: String in _target_maps:
		print("=== SHOT HARNESS: ", map_name, " ===")
		var map_dir := abs_root.path_join(map_name)
		DirAccess.make_dir_recursive_absolute(map_dir)

		var bike := MotorcycleBody.new()
		var bike_sc := load("res://assets/models/commuter_bike.glb") as PackedScene
		var bike_model: Node3D = null
		if bike_sc != null:
			bike_model = bike_sc.instantiate() as Node3D
			bike.add_child(bike_model)
		var anim := CockpitAnimator.new()
		anim.bike_body = bike
		anim.bike_model_root = bike_model
		bike.add_child(anim)
		root.add_child(bike)
		td.bike_body = bike

		var res: Dictionary = wb.build_world(map_name, bike, td, lm, "DaldaliGali")
		var world_node := res["root"] as Node3D
		root.add_child(world_node)
		var spawn: Transform3D = res["spawn"] as Transform3D
		bike.reset_bike(spawn)
		await _wait_frames(SETTLE_FRAMES)

		var shots: Array[Dictionary] = []

		# 1. Rider FPP
		anim.use_first_person = true
		anim.apply_camera_mode()
		shots.append(await _capture_and_measure(map_name, "rider_fpp", map_dir))

		# 2. Rider TPP
		anim.use_first_person = false
		anim.apply_camera_mode()
		shots.append(await _capture_and_measure(map_name, "rider_tpp", map_dir))

		# 3-6. Fixed street & top-down angles
		ext_cam.current = true
		for spec: Dictionary in _get_shot_cameras(map_name):
			ext_cam.global_position = spec["pos"] as Vector3
			var look_p: Vector3 = spec["look"] as Vector3
			var up := Vector3.UP
			if absf((look_p - ext_cam.global_position).normalized().dot(Vector3.UP)) > 0.98:
				up = Vector3.FORWARD
			ext_cam.look_at(look_p, up)
			shots.append(await _capture_and_measure(map_name, str(spec["name"]), map_dir))

		var max_dc := 0
		var max_prim := 0
		var max_vram := 0.0
		var min_fps := 9999.0
		for sh: Dictionary in shots:
			max_dc = maxi(max_dc, int(sh["draw_calls"]))
			max_prim = maxi(max_prim, int(sh["primitives"]))
			max_vram = maxf(max_vram, float(sh["vram_mb"]))
			min_fps = minf(min_fps, float(sh["fps"]))

		report["maps"][map_name] = {
			"summary": {
				"min_fps": int(min_fps),
				"max_draw_calls": max_dc,
				"max_primitives": max_prim,
				"max_vram_mb": snappedf(max_vram, 0.1),
				"node_count": int(shots[0]["nodes"]) if not shots.is_empty() else 0,
			},
			"shots": shots,
		}

		td.clear_all()
		world_node.queue_free()
		bike.queue_free()
		await _wait_frames(4)

	var json_path := abs_root.path_join("baseline_stats.json")
	var f := FileAccess.open(json_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "\t"))
		f.close()
		print("[SAVED] ", json_path)
	else:
		printerr("FAILED writing baseline_stats.json")

	print("=== SHOT HARNESS COMPLETE ===")
	quit(0)
