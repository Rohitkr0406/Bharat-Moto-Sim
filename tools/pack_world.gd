extends SceneTree

func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Use a rendering device to pack world resources.")
		quit(1)
		return
	call_deferred("_pack")


func _own(parent: Node, scene: Node) -> void:
	for child in parent.get_children():
		child.owner = scene
		for group in child.get_groups():
			if not str(group).begins_with("_"):
				child.remove_from_group(group)
				child.add_to_group(group, true)
		_own(child, scene)


func _save(scene: Node3D, key: String) -> int:
	scene.name = key
	_own(scene, scene)
	var packed := PackedScene.new()
	var err := packed.pack(scene)
	if err == OK:
		err = ResourceSaver.save(packed, "res://scenes/worlds/%s.scn" % key, ResourceSaver.FLAG_COMPRESS)
	print("Packed ", key, " nodes ", packed.get_state().get_node_count(), " result ", err)
	scene.free()
	return err


func _pack() -> void:
	var builder := WorldBuilder.new()
	root.add_child(builder)
	var err := OK
	for name in ["Links", "Marker", "Sign"]:
		var scene := Node3D.new()
		match name:
			"Links": builder._connect_free_roam_zones(scene)
			"Marker": builder._add_checkpoint_marker(scene, Vector3.ZERO, 1)
			"Sign": builder._add_rto_signboard(scene, Vector3.ZERO)
		if scene.get_child_count() == 0:
			push_error("No geometry for " + name)
			quit(1)
			return
		err |= _save(scene, name)
	for district in ["MarineDrive", "CityArterial"]:
		for mood in ["morning", "golden_hour", "dusk"]:
			var scene := Node3D.new()
			WorldBuilder.apply_shared_environment(scene, district, mood, "medium")
			var we := scene.get_child(0) as WorldEnvironment
			we.environment.resource_local_to_scene = true
			we.environment.sky.resource_local_to_scene = true
			we.environment.sky.sky_material.resource_local_to_scene = true
			err |= _save(scene, district + "_" + mood)
	builder.free()
	quit(err)
