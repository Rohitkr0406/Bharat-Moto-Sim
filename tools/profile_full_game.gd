extends SceneTree

## Step 1B.1 Full-Game Profiler & Screenshot Harness
## Runs the REAL res://scenes/Main.tscn and launches Lesson 8 (L08_daldali_squeeze,
## world = DaldaliGali), capturing FULL-GAME screenshots WITH HUD and measuring:
##   - Draw Calls (DC), Visible Primitives (PRIM), Video Memory (VRAM MB)
##   - Exact Mirror Cost (mirrors ON vs mirrors OFF, alternating-frame steady avg + peak)
##   - Life Gate within 30 m of the bike (moving actors + props)
##   - All 3 lighting moods: golden_hour (default), morning, dusk
##
## Usage:
##   godot --rendering-driver vulkan --rendering-method mobile --script res://tools/profile_full_game.gd -- --tag=before

const OUT_ROOT := "res://docs/phase1b1/"


func _init() -> void:
	call_deferred("_run")


func _get_tag() -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			return a.substr(6)
	return "before"


func _wait_frames(n: int = 12) -> void:
	for _i: int in range(n):
		await process_frame


func _find_l08_index() -> int:
	for i: int in range(LessonManager.LESSONS.size()):
		if str(LessonManager.LESSONS[i].get("id", "")) == "L08_daldali_squeeze":
			return i
	return 7


func _sample_stats(samples: int = 16) -> Dictionary:
	var sum_dc := 0
	var max_dc := 0
	var sum_prim := 0
	var max_prim := 0
	var max_vram := 0.0
	for _i: int in range(samples):
		await process_frame
		var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var prim := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var vram := float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / (1024.0 * 1024.0)
		sum_dc += dc
		sum_prim += prim
		if dc > max_dc: max_dc = dc
		if prim > max_prim: max_prim = prim
		if vram > max_vram: max_vram = vram
	return {
		"avg_dc": float(sum_dc) / float(samples),
		"max_dc": max_dc,
		"avg_prim": float(sum_prim) / float(samples),
		"max_prim": max_prim,
		"vram_mb": max_vram,
	}


func _count_life_within_30m(world_root: Node, bike_pos: Vector3) -> Dictionary:
	var actors := 0
	var actor_names: Array[String] = []
	var props := 0
	var prop_names: Array[String] = []
	var stack: Array[Node] = [world_root]
	var counted_nodes := {}
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c: Node in n.get_children():
			stack.append(c)
		if not (n is Node3D):
			continue
		var n3 := n as Node3D
		var nn := n3.name
		if nn.begins_with("RiggedPed_") or (n3 is TrafficAgent) or (n3 is GaliHazardAI):
			var d := n3.global_position.distance_to(bike_pos)
			if d <= 30.0:
				actors += 1
				if actor_names.size() < 12:
					actor_names.append("%s(%.1fm)" % [nn, d])
		elif nn.begins_with("PH_") and n3 is MultiMeshInstance3D:
			var mmi := n3 as MultiMeshInstance3D
			if mmi.multimesh != null:
				for i: int in range(mmi.multimesh.instance_count):
					var xf := mmi.multimesh.get_instance_transform(i)
					var wp := mmi.global_transform * xf.origin
					var d := wp.distance_to(bike_pos)
					if d <= 30.0:
						props += 1
						if prop_names.size() < 12:
							prop_names.append("%s#%d(%.1fm)" % [nn, i, d])
		elif nn.contains("chai_stall") or nn.contains("vegetable_thela") or nn.contains("parked_scooter") or nn.contains("sitting_cow") or nn.contains("plastic_chairs") or nn.contains("bunting_festoon") or nn.contains("flex_board") or nn.contains("street_light") or nn.contains("speed_breaker") or nn.contains("pothole"):
			if not counted_nodes.has(n3.get_instance_id()):
				var d := n3.global_position.distance_to(bike_pos)
				if d <= 30.0:
					counted_nodes[n3.get_instance_id()] = true
					props += 1
					if prop_names.size() < 12:
						prop_names.append("%s(%.1fm)" % [nn, d])
	return {
		"actors": actors,
		"actor_sample": actor_names,
		"props": props,
		"prop_sample": prop_names,
	}


func _capture_mood(main: Node, lesson_idx: int, mood: String, abs_out: String, tag: String) -> Dictionary:
	WorldBuilder.time_of_day = mood
	main.call("_start_session", lesson_idx)
	await _wait_frames(22)

	var bike: Node3D = main.get("_bike") as Node3D
	var cockpit: Node = main.get("_cockpit")
	var wc: Node = main.get("_world_container")
	var res := {}

	# Ensure FPP first (with mirrors ON)
	if cockpit != null:
		cockpit.set("use_first_person", true)
		cockpit.call("apply_camera_mode")
		cockpit.set("mirrors_enabled", true)
	await _wait_frames(18)

	var st_on := _sample_stats_sync()
	# Sample properly over 16 frames (mirrors alternate left/right!)
	st_on = await _sample_stats(16)
	res["fpp_mirrors_on"] = st_on

	var fname_fpp := "%s_daldali_%s_fpp_hud.png" % [tag, mood]
	root.get_texture().get_image().save_png(abs_out.path_join(fname_fpp))

	# Also measure golden_hour with mirrors OFF and capture TPP
	if mood == "golden_hour" and cockpit != null:
		cockpit.set("mirrors_enabled", false)
		await _wait_frames(14)
		var st_off := await _sample_stats(16)
		res["fpp_mirrors_off"] = st_off
		cockpit.set("mirrors_enabled", true)

		# Switch to TPP chase view so rider & full street/mirrors context are clear
		cockpit.set("use_first_person", false)
		cockpit.call("apply_camera_mode")
		await _wait_frames(16)
		var st_tpp := await _sample_stats(12)
		res["tpp"] = st_tpp
		var fname_tpp := "%s_daldali_%s_tpp_hud.png" % [tag, mood]
		root.get_texture().get_image().save_png(abs_out.path_join(fname_tpp))

		# Life gate check around spawn bike position
		if wc != null and bike != null:
			res["life_30m"] = _count_life_within_30m(wc, bike.global_position)

	return res


func _sample_stats_sync() -> Dictionary:
	return {}


func _run() -> void:
	var tag := _get_tag()
	root.size = Vector2i(1280, 720)
	var abs_out := ProjectSettings.globalize_path(OUT_ROOT)
	DirAccess.make_dir_recursive_absolute(abs_out)

	var main_ps := load("res://scenes/Main.tscn") as PackedScene
	if main_ps == null:
		printerr("FAILED to load res://scenes/Main.tscn")
		quit(1); return

	var main := main_ps.instantiate()
	root.add_child(main)
	await _wait_frames(14)

	var l08 := _find_l08_index()
	print("=== FULL GAME PROFILE [%s] | Main.tscn | Lesson #%d (L08_daldali_squeeze) ===" % [tag.to_upper(), l08])

	var report := {"tag": tag, "lesson_idx": l08, "moods": {}}
	for mood: String in ["golden_hour", "morning", "dusk"]:
		var r := await _capture_mood(main, l08, mood, abs_out, tag)
		report["moods"][mood] = r
		var s: Dictionary = r["fpp_mirrors_on"]
		print("[%s | %s | FPP mirrors=ON]  avg_DC=%.1f max_DC=%d | avg_PRIM=%.0f max_PRIM=%d | VRAM=%.1f MB" % [
			tag, mood, s["avg_dc"], s["max_dc"], s["avg_prim"], s["max_prim"], s["vram_mb"]
		])
		if r.has("fpp_mirrors_off"):
			var so: Dictionary = r["fpp_mirrors_off"]
			print("[%s | %s | FPP mirrors=OFF] avg_DC=%.1f max_DC=%d | avg_PRIM=%.0f max_PRIM=%d | VRAM=%.1f MB" % [
				tag, mood, so["avg_dc"], so["max_dc"], so["avg_prim"], so["max_prim"], so["vram_mb"]
			])
			print("[MIRROR COST (%s)] delta_avg_DC=%.1f | delta_max_DC=%d | delta_avg_PRIM=%.0f | delta_VRAM=%.1f MB" % [
				tag,
				float(s["avg_dc"]) - float(so["avg_dc"]),
				int(s["max_dc"]) - int(so["max_dc"]),
				float(s["avg_prim"]) - float(so["avg_prim"]),
				float(s["vram_mb"]) - float(so["vram_mb"]),
			])
		if r.has("tpp"):
			var st: Dictionary = r["tpp"]
			print("[%s | %s | TPP]             avg_DC=%.1f max_DC=%d | avg_PRIM=%.0f max_PRIM=%d | VRAM=%.1f MB" % [
				tag, mood, st["avg_dc"], st["max_dc"], st["avg_prim"], st["max_prim"], st["vram_mb"]
			])
		if r.has("life_30m"):
			var lf: Dictionary = r["life_30m"]
			print("[LIFE GATE <=30m (%s)] moving_actors=%d (need >=3) | props=%d (need >=10)" % [
				tag, int(lf["actors"]), int(lf["props"])
			])
			print("  actors sample: %s" % str(lf["actor_sample"]))
			print("  props sample:  %s" % str(lf["prop_sample"]))

	var f := FileAccess.open(abs_out.path_join("%s_metrics.json" % tag), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "\t"))
		f.close()

	main.queue_free()
	await _wait_frames(4)
	print("=== FULL GAME PROFILE [%s] COMPLETE ===" % tag.to_upper())
	quit(0)
