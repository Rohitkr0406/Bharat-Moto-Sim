extends SceneTree

func _initialize() -> void:
	call_deferred("check")

func check() -> void:
	var bike := MotorcycleBody.new()
	bike.freeze = true
	root.add_child(bike)
	bike.position = Vector3(18,0,-96)
	var chunks := preload("res://scripts/world/PatnaChunks.gd").new()
	root.add_child(chunks)
	chunks.setup(false,bike)
	var primed := PatnaModularKit._variant_cache.size()
	var peak := 0
	var tints := {}
	var expected := -1
	var ok := true
	for pos in [Vector3(18,0,-96),Vector3(-421,0,-245),Vector3(1500,0,0),Vector3(18,0,-96)]:
		bike.global_position = pos
		await process_frame
		var deadline := Time.get_ticks_msec()+30000
		while (chunks.attaching!=null or chunks.task!=-1 or not chunks.queue.is_empty()) and Time.get_ticks_msec()<deadline:
			await process_frame
		await process_frame
		var count := chunks.active.size()
		print("CHUNKS ",pos," live=",count," nodes=",get_node_count())
		peak = maxi(count,peak)
		if pos.x == 18:
			if expected<0:
				expected = get_node_count()
			ok = ok and get_node_count()==expected and count>0
		elif pos.x>1000:
			ok = ok and count==0
		else:
			ok = ok and count>0
		ok = ok and chunks.attaching==null and chunks.task==-1 and chunks.queue.is_empty()
		for key in chunks.active:
			ok = ok and chunks.active[key].get_child_count()>1 and chunks.active[key].get_child(0) is MultiMeshInstance3D
			ok = ok and chunks.center(key).distance_to(Vector2(pos.x,pos.z))<=chunks.EVICT
			var recipe: Dictionary = chunks.records[key]
			var body := chunks.active[key].get_node("PatnaModBuildingColliders") as StaticBody3D
			ok = ok and body != null and body.get_child_count() == recipe.boxes.size()
			var expected_meshes := 0
			var modules: Dictionary = recipe.modules.duplicate()
			modules.merge(recipe.props)
			for id: String in modules:
				expected_meshes += 3 if id.begins_with("patna_shopfront") or id.begins_with("patna_narrow_shop") else 2
			var actual_meshes := 0
			for child in chunks.active[key].get_children():
				if child is MultiMeshInstance3D:
					actual_meshes += 1
				if child is MultiMeshInstance3D and DisplayServer.get_name() != "headless":
					var mm: MultiMesh = child.multimesh
					ok = ok and mm.use_custom_data and mm.use_colors and mm.instance_count > 0
					# The same shader still handles baked meshes with zero tint ID.
					for i in mm.instance_count:
						var data := mm.get_instance_custom_data(i)
						var tint := roundi(data.g)-1
						tints[tint] = true
						ok = ok and tint>=0 and tint<PatnaModularKit.PLASTER_TINTS.size()
						ok = ok and data.r>=0 and data.r<1.0
			ok = ok and actual_meshes == expected_meshes
	# Warp away halfway through a cell. Discard the detached branch and
	# never register partial collision geometry in the new district.
	bike.global_position = Vector3(-421,0,-245)
	var timeout := Time.get_ticks_msec() + 10000
	while chunks.attaching == null and Time.get_ticks_msec() < timeout:
		await process_frame
	var abandoned := chunks.attaching
	ok = ok and is_instance_valid(abandoned) and not abandoned.is_inside_tree()
	bike.global_position = Vector3(1500,0,0)
	await process_frame
	await process_frame
	ok = ok and not is_instance_valid(abandoned) and chunks.active.is_empty()
	# The dummy renderer does not persist MultiMesh buffers. Check CPU data
	# before upload for every recipe in both headless and rendered tests.
	var cpu_tints := {}
	for key in chunks.records:
		chunks._build(key)
		for id: String in chunks.prepared:
			var entry: Dictionary = chunks.prepared[id]
			var tint := int(id.get_slice("|",1))
			var buffer: PackedFloat32Array = entry.buffer
			cpu_tints[tint] = true
			ok = ok and buffer.size()==entry.xfs.size()*20
			for i in entry.xfs.size():
				ok = ok and buffer[i*20+17]==tint+1
				var shutter := entry.shutters[i] as int if id.begins_with("patna_shopfront") or id.begins_with("patna_narrow_shop") else 0
				ok = ok and buffer[i*20+16]==(shutter+0.5)/8.0
	ok = ok and cpu_tints.size()==PatnaModularKit.PLASTER_TINTS.size()
	if DisplayServer.get_name() != "headless":
		ok = ok and tints.size()==PatnaModularKit.PLASTER_TINTS.size()
	ok = ok and chunks.peak_groups > 0 and chunks.peak_groups <= chunks.MAX_GROUPS
	print("CHUNKS primed=",primed," peak attach us=",chunks.peak_attach_us)
	ok = ok and primed>0 and PatnaModularKit._variant_cache.size()==primed
	print("CHUNKS streamed tint indices CPU ",cpu_tints.keys()," GPU ",tints.keys())
	quit(0 if ok and peak<chunks.records.size() else 1)
