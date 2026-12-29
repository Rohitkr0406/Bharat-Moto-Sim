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
	var peak := 0
	var expected := -1
	var ok := true
	for pos in [Vector3(18,0,-96),Vector3(-421,0,-245),Vector3(1500,0,0),Vector3(18,0,-96)]:
		bike.global_position = pos
		await process_frame
		var deadline := Time.get_ticks_msec()+30000
		while (chunks.task!=-1 or not chunks.queue.is_empty()) and Time.get_ticks_msec()<deadline:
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
		ok = ok and chunks.task==-1 and chunks.queue.is_empty()
		for key in chunks.active:
			ok = ok and chunks.active[key].get_child_count()>1 and chunks.active[key].get_child(0) is MultiMeshInstance3D
			ok = ok and chunks.center(key).distance_to(Vector2(pos.x,pos.z))<=chunks.EVICT
	quit(0 if ok and peak<chunks.records.size() else 1)
