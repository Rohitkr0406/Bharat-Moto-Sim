extends SceneTree

func _initialize() -> void:
	call_deferred("test")

func test() -> void:
	var rider := MotorcycleBody.new()
	rider.freeze = true
	root.add_child(rider)
	var start := Time.get_ticks_msec()
	rider.position = Vector3(18,0,-96)
	var chunks := preload("res://scripts/world/PatnaChunks.gd").new()
	root.add_child(chunks)
	chunks.setup(false,rider,true)
	print("Street startup ms=",Time.get_ticks_msec()-start," chunks=",chunks.active.size())
	for i in 121:
		rider.position = Vector3(18,0,-96).lerp(Vector3(-26,0,108),i/120.0)
		await process_frame
	print("Street loaded ",chunks.active.size(),"/",chunks.records.size())
	var ok := chunks.active.size()==chunks.records.size() and chunks.active.size()>0
	quit(0 if ok else 1)
