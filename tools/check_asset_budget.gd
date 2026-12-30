extends SceneTree

## Run with no arguments for the fleet, or -- building 0 res://path.glb
## after import. Counts authored triangles per instance across the whole scene.
const LIMITS := {"vehicle": [5000,1200,200], "building": [2500,600], "prop": [600,150]}
var failed := false
var peaks := [0,0,0]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		var fleet := preload("res://scripts/traffic/Fleet.gd")
		if fleet.catalog.is_empty():
			quit(1)
			return
		for id in fleet.catalog:
			for lod in 3:
				check("vehicle", lod, fleet.DIR + fleet.catalog[id].model + "_%d.glb" % lod)
		print("FLEET models=", fleet.catalog.size(), " peak triangles by LOD=", peaks)
	elif args.size() == 3 and LIMITS.has(args[0]) and args[1].is_valid_int() and int(args[1]) >= 0 and int(args[1]) < LIMITS[args[0]].size():
		check(args[0], int(args[1]), args[2])
	else:
		printerr("Expected vehicle 0..2, building 0..1 or prop 0..1 followed by res://model.glb")
		failed = true
	quit(1 if failed else 0)

func check(kind: String, lod: int, path: String) -> void:
	var scene := load(path) as PackedScene
	if scene == null:
		failed = true
		return
	var node := scene.instantiate()
	var meshes := node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		meshes.append(node)
	var triangles := 0
	var surfaces := 0
	for part: MeshInstance3D in meshes:
		var mesh := part.mesh as ArrayMesh
		if mesh == null:
			failed = true
			continue
		for i in mesh.get_surface_count():
			surfaces += 1
			if mesh.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES:
				failed = true
				continue
			var count := mesh.surface_get_array_index_len(i)
			if count <= 0:
				count = mesh.surface_get_array_len(i)
			triangles += floori(count / 3.0)
	node.free()
	var limit: int = LIMITS[kind][lod]
	peaks[lod] = maxi(peaks[lod], triangles)
	print(path, " triangles=", triangles, "/", limit, " surfaces=", surfaces)
	if triangles == 0 or triangles > limit:
		failed = true
