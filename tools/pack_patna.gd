extends SceneTree

func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Patna scenery must be built on a rendering device")
		quit(1)
		return
	call_deferred("_pack")


func _assign(parent: Node, scene: Node) -> void:
	for child in parent.get_children():
		child.owner = scene
		if child.scene_file_path.is_empty():
			_assign(child, scene)


func _pack() -> void:
	for free in [false, true]:
		var scene := Node3D.new()
		scene.name = "DaldaliGaliBranch" if free else "PatnaDaldaliWorld"
		PatnaMapBuilder.author(scene, free)
		var labels: Array[Dictionary] = []
		for label: Label3D in scene.find_children("*", "Label3D", true, false):
			label.get_parent().name = "PatnaBoard_%d" % label.get_parent().get_index()
			var row := {"parent": scene.get_path_to(label.get_parent())}
			for field in ["text", "font_size", "pixel_size", "modulate", "transform", "billboard"]:
				row[field] = label.get(field)
			labels.append(row)
			label.free()
		scene.set_meta("street_labels", labels)
		_assign(scene, scene)
		var packed := PackedScene.new()
		var result := packed.pack(scene)
		if result == OK:
			result = ResourceSaver.save(packed, "res://scenes/worlds/%s.scn" % scene.name, ResourceSaver.FLAG_COMPRESS)
		print("Packed ", scene.name, " nodes ", packed.get_state().get_node_count(), " result ", result)
		scene.free()
		if result != OK:
			quit(result)
			return
	quit()
