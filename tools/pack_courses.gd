extends SceneTree

func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Use a real renderer for packing course scenes")
		quit(1)
		return
	call_deferred("_pack_courses")


func _model(path: String) -> PackedScene:
	return load("res://assets/models/" + path) as PackedScene


func _assign(parent: Node, scene: Node) -> void:
	for child in parent.get_children():
		child.owner = scene
		if child.scene_file_path.is_empty():
			_assign(child, scene)


func _pack_courses() -> void:
	for rto in [false, true]:
		var course := Node3D.new()
		course.name = "RTOCourse" if rto else "TrainingCourse"
		var author := RTOTrackBuilder.author if rto else TrainingYardBuilder.author
		var plan: Dictionary = author.call(course, Vector3.ZERO, _model)
		course.set_meta("course_plan", plan)
		_assign(course, course)
		var packed := PackedScene.new()
		var result := packed.pack(course)
		if result == OK:
			result = ResourceSaver.save(packed, "res://scenes/worlds/%s.scn" % course.name, ResourceSaver.FLAG_COMPRESS)
		print("Packed ", course.name, " nodes ", packed.get_state().get_node_count(), " result ", result)
		course.free()
		if result != OK:
			quit(result)
			return
	quit()
