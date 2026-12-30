extends Node3D

const SIDE := PatnaModularKit.CHUNK_SZ
const RADIUS := 245.0
const EVICT := 280.0
var records: Dictionary
var active := {}
var bike: MotorcycleBody
var task := -1
var pending := Vector2i.ZERO
var prepared := {}
var last := Vector2.INF
# Upload whole LOD groups together. Budget only the work beyond the startup
# ring. A group already in progress always finishes, even on a slow device.
const UPLOAD_US := 1400
var attaching: Node3D
var groups: Array = []
var peak_attach_us := 0
var queue: Array[Vector2i] = []

func setup(free: bool, target: MotorcycleBody, street_only := false, spawn := Vector3.INF) -> void:
	bike = target
	var file := FileAccess.open_compressed("res://assets/patna_%d.bin" % int(free),FileAccess.READ,FileAccess.COMPRESSION_ZSTD)
	var data: Dictionary = file.get_var()
	records = data.chunks
	for key in data.stats:
		get_parent().set_meta(key,data.stats[key])
	if street_only:
		for key in records.keys():
			var p := center(key)
			if absf(p.x)>64 or absf(p.y)>128:
				records.erase(key)
	PatnaModularKit.ensure_loaded()
	_prime_variants()
	var focus := PatnaRoadGraph.get_node_pos("daldali_park")
	if spawn.is_finite():
		var pos := spawn
		focus = Vector2(pos.x,pos.z)
	_refresh(focus)
	while not queue.is_empty() and center(queue[0]).distance_to(focus)<105:
		var key := queue.pop_front() as Vector2i
		_build(key)
		_attach(key)

# Building a variant reads mesh surfaces back from the renderer. Resolve each
# distinct recipe once before the ride, never at a street boundary.
func _prime_variants() -> void:
	var seen := {}
	for rec: Dictionary in records.values():
		for batches: Dictionary in [rec.modules, rec.props]:
			for id: String in batches:
				var stem := id.get_slice("|", 0)
				var sign_id := int(id.get_slice("|", 2))
				var key := "%s|%d" % [stem, sign_id]
				if seen.has(key):
					continue
				seen[key] = true
				if stem.begins_with("patna_shopfront") or stem.begins_with("patna_narrow_shop"):
					PatnaModularKit.get_variant_mesh(stem, -1, sign_id)
				PatnaModularKit.get_variant_mesh(stem + "_lod1", -1, sign_id)
				PatnaModularKit.get_variant_mesh(stem + "_lod2", -1, sign_id)

func center(key: Vector2i) -> Vector2:
	return (Vector2(key)+Vector2.ONE*0.5)*SIDE

func _refresh(focus: Vector2) -> void:
	last = focus
	queue.clear()
	for key in active.keys():
		if center(key).distance_to(focus)>EVICT:
			active[key].queue_free()
			active.erase(key)
	for key in records:
		if active.has(key) or ((task!=-1 or attaching!=null) and key==pending):
			continue
		if center(key).distance_to(focus)<=RADIUS:
			queue.append(key)
	queue.sort_custom(func(a,b): return center(a).distance_squared_to(focus)<center(b).distance_squared_to(focus))

func _build(key: Vector2i) -> void:
	# CPU data only. No rendering or physics server calls while the scene tree
	# might be waiting for this task during teardown.
	var rec: Dictionary = records[key]
	var modules: Dictionary = rec.modules.duplicate()
	modules.merge(rec.props)
	var origin := Vector3(center(key).x,0,center(key).y)
	for id: String in modules:
		var entry: Dictionary = modules[id].duplicate()
		var shop := id.begins_with("patna_shopfront") or id.begins_with("patna_narrow_shop")
		var tint := int(id.get_slice("|",1))
		var shutters: Array[int] = entry.shutters
		if not shop:
			shutters = []
			shutters.resize(entry.xfs.size())
		var buffer := RideMath.instances(entry.xfs,shutters,origin,true)
		for i in range(17,buffer.size(),20):
			buffer[i] = tint + 1
		entry.buffer = buffer
		modules[id] = entry
	prepared = modules

func _attach(key: Vector2i) -> void:
	var branch := _new_cell(key)
	PatnaModularKit.commit_chunks(branch,{key:prepared})
	prepared = {}
	_finish_cell(key, branch)

func _new_cell(key: Vector2i) -> Node3D:
	var branch := Node3D.new()
	branch.name = "Patna_%d_%d" % [key.x,key.y]
	return branch

func _finish_cell(key: Vector2i, branch: Node3D) -> void:
	var rec: Dictionary = records[key]
	var body := StaticBody3D.new()
	body.name = "PatnaModBuildingColliders"
	body.add_to_group("world_obstacle")
	for box in rec.boxes:
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = box[1]
		col.shape = shape
		col.position = box[0]
		col.rotation.y = box[2]
		body.add_child(col)
		if shape.size.y > 5.0 and shape.size.z>2.0:
			var occ := OccluderInstance3D.new()
			var volume := BoxOccluder3D.new()
			# All occupied modules have a solid rear core from depth
			# 1.90 m to at least 3.75 m. Leave the open shop and roof clear.
			# A floating occluder starting 3.4 m up missed street-level rays.
			volume.size = Vector3(shape.size.x*0.96,shape.size.y-0.55,1.4)
			occ.occluder = volume
			occ.transform = col.transform
			occ.position.y -= 0.225
			occ.position -= col.basis.z*(2.85-shape.size.z*0.5)
			branch.add_child(occ)
	branch.add_child(body)
	active[key] = branch
	add_child(branch)

func _process(_delta: float) -> void:
	var focus := last
	if is_instance_valid(bike) and bike.is_inside_tree():
		var p := to_local(bike.global_position)
		focus = Vector2(p.x,p.z)
	if last.distance_to(focus)>12.0:
		_refresh(focus)
	if task!=-1:
		if not WorkerThreadPool.is_task_completed(task):
			return
		WorkerThreadPool.wait_for_task_completion(task)
		task = -1
		attaching = _new_cell(pending)
		groups = prepared.keys()
	if attaching != null:
		if center(pending).distance_to(focus)>EVICT:
			attaching.free()
			groups.clear()
		else:
			var begin := Time.get_ticks_usec()
			while not groups.is_empty():
				var id: String = groups.pop_back()
				PatnaModularKit.commit_chunks(attaching, {pending: {id: prepared[id]}})
				if Time.get_ticks_usec() - begin >= UPLOAD_US:
					break
			if groups.is_empty():
				_finish_cell(pending, attaching)
			var elapsed := Time.get_ticks_usec() - begin
			peak_attach_us = maxi(peak_attach_us, elapsed)
			if elapsed >= 4000:
				print("PERF chunk cell=%s attach_us=%d" % [pending, elapsed])
			if not groups.is_empty():
				return
		attaching = null
		prepared = {}
	if not queue.is_empty():
		pending = queue.pop_front()
		task = WorkerThreadPool.add_task(_build.bind(pending))

func _exit_tree() -> void:
	if attaching != null:
		attaching.free()
		attaching = null
	if task!=-1:
		WorkerThreadPool.wait_for_task_completion(task)
		task = -1
