class_name DaldaliGaliBuilder
extends RefCounted

## Builds the Patna Daldali Road narrow market lane ("DaldaliGali"):
## - 4.8m narrow carriageway flanked by dusty gravel edges (surface_gravel)
## - Dense shopfronts with BoxOccluder3D occlusion culling & blind side-alley gaps
## - Vegetable thelas & parked scooters (world_obstacle)
## - Potholes (surface_pothole) & yellow-black speed breakers (surface_speed_breaker)
## - Oncoming e-rickshaws & auto-rickshaws squeezing through narrow lanes
## - Blind-corner pedestrians, stray cows & stray dogs reacting to horn blasts

const GALI_LENGTH := 225.0
const ROAD_WIDTH := 4.8
const DUST_EDGE_WIDTH := 1.25

const TEXTURE_ASPHALT := "res://assets/textures/asphalt_road.png"
const TEXTURE_DUST_COBBLE := "res://assets/textures/gali_cobble_dust.png"


static func build(
	parent: Node3D,
	origin: Vector3,
	load_model_cb: Callable,
	bike: MotorcycleBody,
	traffic_dir: TrafficDirector,
	rotated_branch: bool = false
) -> Dictionary:
	var gali_root := Node3D.new()
	gali_root.name = "DaldaliGaliBranch" if rotated_branch else "DaldaliGaliCore"
	parent.add_child(gali_root)

	var road_center_z := -GALI_LENGTH * 0.5 + 5.0
	var road_mat := _make_surface_material(Color(0.21, 0.20, 0.19), TEXTURE_ASPHALT, Vector3(2.0, GALI_LENGTH * 0.18, 1.0), 0.88)
	var dust_mat := _make_surface_material(Color(0.46, 0.39, 0.29), TEXTURE_DUST_COBBLE, Vector3(1.0, GALI_LENGTH * 0.25, 1.0), 0.95)

	# Main 4.8m narrow market carriageway
	_make_box_static(
		gali_root,
		"GaliRoad",
		Vector3(ROAD_WIDTH, 0.5, GALI_LENGTH),
		origin + Vector3(0.0, -0.25, road_center_z),
		Color(0.21, 0.20, 0.19),
		"",
		Vector3.ZERO,
		road_mat
	)

	# Dusty uneven gravel edges strictly outside road carriageway (zero Z-fighting overlap with GaliRoad)
	var dust_x := ROAD_WIDTH * 0.5 + DUST_EDGE_WIDTH * 0.5
	var dust_z_offset := 0.0
	var dust_len := GALI_LENGTH
	if rotated_branch:
		# Keep west dust strip clear of FreeRoamCityToDaldaliBridge mouth (Z=-233.5..-246.5 in world -> local Z=+6.5..-6.5)
		dust_z_offset = -6.5
		dust_len = GALI_LENGTH - 13.0
	_make_box_static(
		gali_root,
		"GaliDustL",
		Vector3(DUST_EDGE_WIDTH, 0.04, dust_len),
		origin + Vector3(-dust_x, -0.005, road_center_z + dust_z_offset),
		Color(0.46, 0.39, 0.29),
		"surface_gravel",
		Vector3.ZERO,
		dust_mat
	)
	_make_box_static(
		gali_root,
		"GaliDustR",
		Vector3(DUST_EDGE_WIDTH, 0.04, GALI_LENGTH),
		origin + Vector3(dust_x, -0.005, road_center_z),
		Color(0.46, 0.39, 0.29),
		"surface_gravel",
		Vector3.ZERO,
		dust_mat
	)

	# Subtle sandy/dusty encroachments resting cleanly on top of GaliRoad (top=0.0 -> drift bottom=0.016, top=0.028)
	var edge_drifts := [-32.0, -68.0, -108.0, -154.0, -188.0]
	for idx in range(edge_drifts.size()):
		var side := -1.0 if idx % 2 == 0 else 1.0
		_make_box_static(
			gali_root,
			"EdgeDustDrift_%d" % idx,
			Vector3(0.70, 0.012, 5.5),
			origin + Vector3(side * 2.02, 0.022, edge_drifts[idx]),
			Color(0.49, 0.41, 0.31),
			"surface_gravel",
			Vector3.ZERO,
			dust_mat
		)

	# Blind-alley coordinates where a shopfront gap is left on the emerging side
	var left_alley_zs := [-48.0, -142.0, -192.0]
	var right_alley_zs := [-96.0, -176.0]

	# Dense Patna shopfronts with BoxOccluder3D occlusion boxes
	var shop_step := 8.5
	var shop_count := int(GALI_LENGTH / shop_step)
	for i in range(shop_count):
		var z := -float(i) * shop_step
		if not _near_any(z, left_alley_zs, 3.2):
			_place_shopfront(gali_root, load_model_cb, origin + Vector3(-5.2, 0.0, z), 0.0, i)
		if not _near_any(z, right_alley_zs, 3.2):
			_place_shopfront(gali_root, load_model_cb, origin + Vector3(5.2, 0.0, z), 180.0, i + 100)

	# Overhead market buntings & hanging electric wire ambience (no collision)
	_add_overhead_gali_ambience(gali_root, origin)

	# Roadside vegetable thelas (kept near dusty edges so oncoming traffic + bike can squeeze past)
	var thela_spots := [
		{"pos": Vector3(-2.05, 0.0, -18.0), "rot": 6.0},
		{"pos": Vector3(-2.08, 0.0, -58.0), "rot": -5.0},
		{"pos": Vector3(2.05, 0.0, -82.0), "rot": 174.0},
		{"pos": Vector3(-2.02, 0.0, -118.0), "rot": 8.0},
		{"pos": Vector3(-2.06, 0.0, -158.0), "rot": -4.0},
		{"pos": Vector3(2.06, 0.0, -198.0), "rot": 185.0},
	]
	for t in thela_spots:
		_place_obstacle_prop(
			gali_root,
			load_model_cb,
			"props/vegetable_thela.glb",
			origin + (t["pos"] as Vector3),
			float(t["rot"]),
			Vector3(1.02, 1.25, 1.82)
		)

	# Parked scooters angled along shop shutters
	var scooter_spots := [
		{"pos": Vector3(2.12, 0.0, -24.0), "rot": -18.0},
		{"pos": Vector3(2.10, 0.0, -64.0), "rot": -22.0},
		{"pos": Vector3(-2.14, 0.0, -86.0), "rot": 162.0},
		{"pos": Vector3(2.14, 0.0, -124.0), "rot": -15.0},
		{"pos": Vector3(2.10, 0.0, -152.0), "rot": -20.0},
		{"pos": Vector3(-2.12, 0.0, -182.0), "rot": 165.0},
	]
	for s in scooter_spots:
		_place_obstacle_prop(
			gali_root,
			load_model_cb,
			"vehicles/parked_scooter.glb",
			origin + (s["pos"] as Vector3),
			float(s["rot"]),
			Vector3(0.68, 1.10, 1.65)
		)

	# Yellow-black speed breakers (surface_speed_breaker) with advance paint warnings
	var breaker_zs := [-28.0, -72.0, -116.0, -162.0, -200.0]
	for bz in breaker_zs:
		_place_speed_breaker(gali_root, load_model_cb, origin + Vector3(0.0, 0.0, bz))

	# Potholes (surface_pothole) scattered across worn asphalt
	var pothole_spots := [
		Vector3(0.95, 0.0, -36.0),
		Vector3(-0.75, 0.0, -54.0),
		Vector3(0.40, 0.0, -88.0),
		Vector3(-1.05, 0.0, -104.0),
		Vector3(1.10, 0.0, -132.0),
		Vector3(-0.35, 0.0, -149.0),
		Vector3(0.85, 0.0, -186.0),
	]
	for idx in range(pothole_spots.size()):
		_place_pothole(gali_root, load_model_cb, origin + pothole_spots[idx], idx)

	# Oncoming Patna E-Rickshaws & weaving Auto-Rickshaws
	var erick_wps_1: Array[Vector3] = [
		origin + Vector3(-0.88, 0.0, -112.0),
		origin + Vector3(-0.88, 0.0, -12.0),
	]
	_spawn_traffic(gali_root, load_model_cb, "vehicles/e_rickshaw.glb", "e_rickshaw", erick_wps_1, 4.7, bike, traffic_dir)

	var erick_wps_2: Array[Vector3] = [
		origin + Vector3(-0.90, 0.0, -208.0),
		origin + Vector3(-0.90, 0.0, -122.0),
	]
	_spawn_traffic(gali_root, load_model_cb, "vehicles/e_rickshaw.glb", "e_rickshaw", erick_wps_2, 4.9, bike, traffic_dir)

	var auto_wps: Array[Vector3] = [
		origin + Vector3(0.85, 0.0, -22.0),
		origin + Vector3(0.85, 0.0, -205.0),
	]
	_spawn_traffic(gali_root, load_model_cb, "vehicles/auto_rickshaw.glb", "auto_rickshaw", auto_wps, 4.3, bike, traffic_dir)

	# Blind-corner pop-out hazards emerging from alley gaps & reacting to horn
	_spawn_hazard(gali_root, load_model_cb, "props/pedestrian.glb", GaliHazardAI.HazardKind.PEDESTRIAN, origin + Vector3(-2.35, 0.0, -48.0), Vector3.RIGHT, bike, traffic_dir)
	_spawn_hazard(gali_root, load_model_cb, "props/stray_cow.glb", GaliHazardAI.HazardKind.STRAY_COW, origin + Vector3(2.25, 0.0, -96.0), Vector3.LEFT, bike, traffic_dir)
	_spawn_hazard(gali_root, load_model_cb, "props/stray_dog.glb", GaliHazardAI.HazardKind.STRAY_DOG, origin + Vector3(-2.30, 0.0, -142.0), Vector3.RIGHT, bike, traffic_dir)
	_spawn_hazard(gali_root, load_model_cb, "props/pedestrian.glb", GaliHazardAI.HazardKind.PEDESTRIAN, origin + Vector3(2.35, 0.0, -176.0), Vector3.LEFT, bike, traffic_dir)
	_spawn_hazard(gali_root, load_model_cb, "props/stray_cow.glb", GaliHazardAI.HazardKind.STRAY_COW, origin + Vector3(-2.25, 0.0, -192.0), Vector3.RIGHT, bike, traffic_dir)

	var spawn_pos := origin + Vector3(0.9, 0.35, 0.0)
	var checkpoints: Array[Vector3] = []
	var turn_zones: Array[Dictionary] = []
	if not rotated_branch:
		_place_gali_boundary_barriers(gali_root, load_model_cb, origin)
		checkpoints.append(origin + Vector3(0.5, 0.4, -70.0))
		checkpoints.append(origin + Vector3(0.5, 0.4, -140.0))
		checkpoints.append(origin + Vector3(0.5, 0.4, -205.0))

	return {
		"spawn": Transform3D(Basis.IDENTITY, spawn_pos),
		"checkpoints": checkpoints,
		"turn_zones": turn_zones,
	}


static func _near_any(z: float, targets: Array, threshold: float) -> bool:
	for t in targets:
		if absf(z - float(t)) < threshold:
			return true
	return false


static func _load_scene(load_model_cb: Callable, rel_path: String) -> PackedScene:
	if load_model_cb.is_valid():
		var loaded: Variant = load_model_cb.call(rel_path)
		if loaded is PackedScene:
			return loaded as PackedScene
	var fallback_path := "res://assets/models/" + rel_path
	if ResourceLoader.exists(fallback_path):
		return load(fallback_path) as PackedScene
	return null


static func _make_surface_material(color: Color, tex_path: String, uv_scale: Vector3, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.roughness = roughness
	if ResourceLoader.exists(tex_path):
		var tex := load(tex_path) as Texture2D
		if tex != null:
			mat.albedo_texture = tex
			mat.uv1_scale = uv_scale
			mat.albedo_color = Color(0.92, 0.90, 0.88)
			return mat
	mat.albedo_color = color
	return mat


static func _make_box_static(
	parent: Node3D,
	bname: String,
	size: Vector3,
	pos: Vector3,
	color: Color,
	group_tag: String = "",
	rot_deg: Vector3 = Vector3.ZERO,
	override_mat: StandardMaterial3D = null
) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = bname
	sb.position = pos
	sb.rotation_degrees = rot_deg
	sb.collision_layer = 1
	if not group_tag.is_empty():
		sb.add_to_group(group_tag)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	sb.add_child(col)

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	if override_mat != null:
		bm.material = override_mat
	else:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.85
		bm.material = mat
	mi.mesh = bm
	sb.add_child(mi)

	parent.add_child(sb)
	return sb


static func _add_paint_strip(parent: Node3D, size: Vector3, pos: Vector3, color: Color, rot_y_deg: float = 0.0) -> void:
	var mi := MeshInstance3D.new()
	mi.position = pos
	mi.rotation_degrees.y = rot_y_deg
	var bm := BoxMesh.new()
	bm.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.7
	bm.material = mat
	mi.mesh = bm
	parent.add_child(mi)


static func _place_shopfront(parent: Node3D, load_model_cb: Callable, pos: Vector3, rot_y_deg: float, idx: int) -> void:
	var holder := Node3D.new()
	holder.name = "GaliShop_%d" % idx
	holder.position = pos
	holder.rotation_degrees.y = rot_y_deg

	var ps := _load_scene(load_model_cb, "props/shopfront_gali.glb")
	if ps != null:
		holder.add_child(ps.instantiate())
	else:
		# Fallback shop block if GLB is not yet exported
		var wall := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(4.0, 6.0, 6.2)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.72, 0.63, 0.50) if idx % 2 == 0 else Color(0.64, 0.58, 0.52)
		mat.roughness = 0.88
		bm.material = mat
		wall.mesh = bm
		wall.position = Vector3(0.0, 3.0, 0.0)
		holder.add_child(wall)

	# Solid building wall collider aligned with BuildingBlock (avoids overhanging awning)
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.add_to_group("world_obstacle")
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.9, 5.8, 6.0)
	col.shape = box
	col.position = Vector3(0.0, 2.9, 0.0)
	sb.add_child(col)
	holder.add_child(sb)

	# OccluderInstance3D box for mobile occlusion culling of far street geometry & blind-corner hazards
	var occ := OccluderInstance3D.new()
	var box_occ := BoxOccluder3D.new()
	box_occ.size = Vector3(3.8, 5.8, 5.8)
	occ.occluder = box_occ
	occ.position = Vector3(0.0, 2.9, 0.0)
	holder.add_child(occ)

	parent.add_child(holder)


static func _place_obstacle_prop(
	parent: Node3D,
	load_model_cb: Callable,
	rel_path: String,
	pos: Vector3,
	rot_y_deg: float,
	col_size: Vector3
) -> void:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation_degrees.y = rot_y_deg

	var ps := _load_scene(load_model_cb, rel_path)
	if ps != null:
		holder.add_child(ps.instantiate())

	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.add_to_group("world_obstacle")
	var col := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = col_size
	col.shape = b
	col.position = Vector3(0.0, col_size.y * 0.5, 0.0)
	sb.add_child(col)
	holder.add_child(sb)

	parent.add_child(holder)


static func _place_gali_boundary_barriers(parent: Node3D, load_model_cb: Callable, origin: Vector3) -> void:
	# End-of-gali boundary barrier at Z = -216 (plus rear curb at Z = +4.2) so bikes cannot ride off into the void
	_make_box_static(
		parent,
		"EndOfGaliBarrier",
		Vector3(7.6, 1.35, 0.75),
		origin + Vector3(0.0, 0.675, -216.0),
		Color(0.84, 0.62, 0.12),
		"world_obstacle"
	)
	var bar_ps := _load_scene(load_model_cb, "props/highway_barricade.glb")
	if bar_ps != null:
		for bx in [-2.0, 0.0, 2.0]:
			var bar := bar_ps.instantiate() as Node3D
			if bar != null:
				bar.position = origin + Vector3(bx, 0.0, -215.4)
				parent.add_child(bar)

	_make_box_static(
		parent,
		"StartOfGaliBarrier",
		Vector3(7.6, 1.10, 0.60),
		origin + Vector3(0.0, 0.55, 4.2),
		Color(0.52, 0.48, 0.42),
		"world_obstacle"
	)


static func _place_speed_breaker(parent: Node3D, load_model_cb: Callable, pos: Vector3) -> void:
	var holder := Node3D.new()
	holder.position = pos

	var ps := _load_scene(load_model_cb, "props/speed_breaker.glb")
	if ps != null:
		holder.add_child(ps.instantiate())
	else:
		# Fallback yellow-black speed breaker bars
		for seg in range(6):
			var bar := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.68, 0.11, 0.52)
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.95, 0.76, 0.08) if seg % 2 == 0 else Color(0.12, 0.12, 0.13)
			bm.material = mat
			bar.mesh = bm
			bar.position = Vector3(-1.75 + seg * 0.70, 0.055, 0.0)
			holder.add_child(bar)

	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.add_to_group("surface_speed_breaker")
	var col := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(4.2, 0.12, 0.55)
	col.shape = b
	col.position = Vector3(0.0, 0.06, 0.0)
	sb.add_child(col)
	holder.add_child(sb)

	# Yellow advance road-warning strip 1.4m before breaker
	_add_paint_strip(parent, Vector3(3.8, 0.018, 0.22), pos + Vector3(0.0, 0.01, 1.4), Color(0.94, 0.78, 0.12))
	parent.add_child(holder)


static func _place_pothole(parent: Node3D, load_model_cb: Callable, pos: Vector3, idx: int) -> void:
	var holder := Node3D.new()
	holder.name = "GaliPothole_%d" % idx
	holder.position = pos
	holder.rotation_degrees.y = float((idx * 37) % 180)

	var ps := _load_scene(load_model_cb, "props/pothole_patch.glb")
	if ps != null:
		holder.add_child(ps.instantiate())
	else:
		# Fallback broken asphalt + dark pothole rim
		var rim := MeshInstance3D.new()
		var rim_cyl := CylinderMesh.new()
		rim_cyl.top_radius = 0.68
		rim_cyl.bottom_radius = 0.76
		rim_cyl.height = 0.022
		var rim_mat := StandardMaterial3D.new()
		rim_mat.albedo_color = Color(0.28, 0.25, 0.21)
		rim_mat.roughness = 0.95
		rim_cyl.material = rim_mat
		rim.mesh = rim_cyl
		rim.position = Vector3(0.0, 0.006, 0.0)
		holder.add_child(rim)

		var pit := MeshInstance3D.new()
		var pit_cyl := CylinderMesh.new()
		pit_cyl.top_radius = 0.48
		pit_cyl.bottom_radius = 0.42
		pit_cyl.height = 0.026
		var pit_mat := StandardMaterial3D.new()
		pit_mat.albedo_color = Color(0.08, 0.07, 0.06)
		pit_mat.roughness = 0.98
		pit_cyl.material = pit_mat
		pit.mesh = pit_cyl
		pit.position = Vector3(0.0, 0.008, 0.0)
		holder.add_child(pit)

	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.add_to_group("surface_pothole")
	var col := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(1.35, 0.024, 1.40)
	col.shape = b
	col.position = Vector3(0.0, 0.012, 0.0)
	sb.add_child(col)
	holder.add_child(sb)

	parent.add_child(holder)


static func _add_overhead_gali_ambience(parent: Node3D, origin: Vector3) -> void:
	# Batched MultiMesh overhead market wires/banners (single draw call, no physics cost)
	var wire_mm := MultiMesh.new()
	wire_mm.transform_format = MultiMesh.TRANSFORM_3D
	var wire_mesh := BoxMesh.new()
	wire_mesh.size = Vector3(6.8, 0.035, 0.04)
	var wire_mat := StandardMaterial3D.new()
	wire_mat.albedo_color = Color(0.10, 0.10, 0.12)
	wire_mat.roughness = 0.7
	wire_mesh.material = wire_mat
	wire_mm.mesh = wire_mesh

	var wire_zs := [-15.0, -39.0, -63.0, -87.0, -111.0, -135.0, -159.0, -183.0, -207.0]
	wire_mm.instance_count = wire_zs.size()
	for i in range(wire_zs.size()):
		var t := Transform3D(Basis.IDENTITY, origin + Vector3(0.0, 4.95, wire_zs[i]))
		wire_mm.set_instance_transform(i, t)

	var wire_inst := MultiMeshInstance3D.new()
	wire_inst.name = "OverheadGaliWires"
	wire_inst.multimesh = wire_mm
	parent.add_child(wire_inst)

	# Festive / shop cloth banners stretched high over the gali
	var banner_colors := [Color(0.92, 0.42, 0.12), Color(0.88, 0.72, 0.12), Color(0.16, 0.62, 0.34)]
	var banner_zs := [-27.0, -75.0, -123.0, -171.0]
	for idx in range(banner_zs.size()):
		_add_paint_strip(
			parent,
			Vector3(6.4, 0.42, 0.05),
			origin + Vector3(0.0, 4.65, banner_zs[idx]),
			banner_colors[idx % banner_colors.size()],
			float((idx % 2) * 6 - 3)
		)


static func _spawn_traffic(
	parent: Node3D,
	load_model_cb: Callable,
	rel_model: String,
	vtype: String,
	wps: Array[Vector3],
	speed_mps: float,
	bike: MotorcycleBody,
	traffic_dir: TrafficDirector
) -> void:
	var ag := TrafficAgent.new()
	parent.add_child(ag)
	ag.setup_vehicle(_load_scene(load_model_cb, rel_model), vtype, wps, speed_mps, bike)
	if traffic_dir != null:
		traffic_dir.register_agent(ag)


static func _spawn_hazard(
	parent: Node3D,
	load_model_cb: Callable,
	rel_model: String,
	kind: GaliHazardAI.HazardKind,
	pos: Vector3,
	cross_dir: Vector3,
	bike: MotorcycleBody,
	traffic_dir: TrafficDirector
) -> void:
	var hz := GaliHazardAI.new()
	hz.position = pos
	parent.add_child(hz)
	hz.setup_hazard(_load_scene(load_model_cb, rel_model), kind, cross_dir, bike)
	if traffic_dir != null:
		traffic_dir.register_hazard(hz)
