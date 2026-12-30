extends SceneTree

## Release-quality stationary cockpit comparisons. Use a Vulkan renderer.
## godot --path . --resolution 1600x720 -s res://tools/profile_patna_roads.gd
const ROADS := [
	["daldali_park","daldali_kabiraj"],
	["daldali_kabiraj","kabiraj_mid"],
	["ex_north","sgm_1"],
	["egm_bakarganj","bak_bajaja"],
	["ex_mid","ex_south"],
	["bak_east","dariyapur_mid"],
	["daldali_janak","janak_mid"],
	["chudi_gali_mid","thakurbari_park"],
	["shanti_n","subhash_w"],
	["gali3_mid","gali1_s"],
	["pirmohani_chowk","chura_gali_end"],
]

func _initialize() -> void:
	if DisplayServer.get_name()=="headless":
		push_error("A real renderer is required")
		quit(1)
		return
	call_deferred("_run")

func _run() -> void:
	var main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._start_session(LessonManager.get_free_roam_lesson_index(),"DaldaliGali")
	while not main._session_active or main._loading_in_progress:
		await process_frame
	var chunks = main._world_container.find_child("PatnaChunks",true,false)
	var bike: MotorcycleBody = main._bike
	var folder := ProjectSettings.globalize_path("res://build/roads")
	DirAccess.make_dir_recursive_absolute(folder)
	for pair in ROADS:
		var edge := PatnaRoadGraph.get_edge_between(pair[0],pair[1])
		if edge.is_empty():
			push_error("Missing Patna segment "+str(pair))
			quit(1)
			return
		var spawn := PatnaRoadGraph.get_spawn_transform(WorldBuilder.FREE_ROAM_DALDALI_ORIGIN,pair[0],pair[1])
		bike.reset_bike(spawn)
		main._traffic.update_sleep_states(true)
		for i in 16:
			await process_frame
		var deadline := Time.get_ticks_msec()+30000
		while chunks.attaching!=null or chunks.task!=-1 or not chunks.queue.is_empty():
			if Time.get_ticks_msec()>=deadline:
				push_error("Chunk stream timeout")
				quit(1)
				return
			await process_frame
		var draws := 0.0
		var tris := 0.0
		var start := Time.get_ticks_usec()
		for i in 120:
			await process_frame
			draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			tris += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		var fps := 120000000.0 / (Time.get_ticks_usec()-start)
		print("ROAD %s fps=%.1f draws=%.0f tris=%.0f live=%d" % [edge.name,fps,draws/120,tris/120,chunks.active.size()])
		if root.get_texture().get_image().save_jpg(folder+"/"+pair[0]+".jpg",0.92)!=OK:
			quit(1)
			return
	main._teardown_session()
	for i in 5:
		await process_frame
	quit(0)
