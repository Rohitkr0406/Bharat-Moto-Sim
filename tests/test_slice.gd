extends SceneTree

## Read-only regression check for the baked scene. Never bake headlessly.
func _initialize() -> void:
	var packed := load("res://scenes/worlds/daldali_slice.scn") as PackedScene
	var before := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var ok := true
	for cycle in 3:
		var street := packed.instantiate()
		var actors := street.get_node("SliceActors")
		var batches := street.find_children("*","MultiMeshInstance3D",true,false)
		ok = ok and actors.get_child_count()==12 and not batches.is_empty()
		for actor in actors.get_children():
			var rigs := actor.find_children("*","Skeleton3D",true,false)
			var players := actor.find_children("*","AnimationPlayer",true,false)
			if rigs.size()!=1 or players.size()!=1:
				push_error("Duplicate or missing rig in "+str(actor.name))
				ok = false
				continue
			var player := players[0] as AnimationPlayer
			ok = ok and player.autoplay!="" and player.has_animation(player.autoplay)
			ok = ok and rigs[0].find_children("*","MeshInstance3D",true,false).size()==1
		for item: MultiMeshInstance3D in batches:
			var mm := item.multimesh
			ok = ok and mm.instance_count>0
			if DisplayServer.get_name()!="headless":
				for i in mm.instance_count:
					ok = ok and absf(mm.get_instance_transform(i).basis.determinant())>0.000001
		print("Slice cycle ",cycle," actors ",actors.get_child_count()," batches ",batches.size())
		street.free()
		var leaked := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)-before
		if leaked!=0:
			push_error("Orphan count grew by "+str(leaked))
			ok = false
	quit(0 if ok else 1)
