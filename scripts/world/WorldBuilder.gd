class_name WorldBuilder
extends Node

## Procedurally assembles mobile-optimized 3D environments (TrainingYard,
## RTO_TestTrack, CityArterial, DaldaliGali, IndianHighway, FreeRoamWorld)
## using Blender GLB assets, MultiMesh batching, Occlusion Culling, and
## real RTO/surface physics colliders.

var _model_cache: Dictionary = {}


func _load_model(rel_path: String) -> PackedScene:
	if _model_cache.has(rel_path):
		return _model_cache[rel_path]
	var full := "res://assets/models/" + rel_path
	if ResourceLoader.exists(full):
		var ps := load(full) as PackedScene
		_model_cache[rel_path] = ps
		return ps
	return null


func build_world(world_name: String, bike: MotorcycleBody, traffic_dir: TrafficDirector, lesson_mgr: LessonManager) -> Dictionary:
	var root := Node3D.new()
	root.name = world_name

	# Mobile-friendly lighting + sky
	_add_environment(root, world_name)

	var spawn := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.35, 0.0))
	var checkpoints: Array[Vector3] = []
	var turn_zones: Array[Dictionary] = []

	match world_name:
		"TrainingYard":
			var res := _build_training_yard(root, Vector3.ZERO)
			spawn = res["spawn"]
			checkpoints = res["checkpoints"]
		"RTO_TestTrack":
			var res := _build_rto_track(root, Vector3.ZERO, lesson_mgr)
			spawn = res["spawn"]
			checkpoints = res["checkpoints"]
			turn_zones = res["turn_zones"]
		"CityArterial":
			var res := _build_city_arterial(root, Vector3.ZERO, bike, traffic_dir)
			spawn = res["spawn"]
			checkpoints = res["checkpoints"]
			turn_zones = res["turn_zones"]
		"DaldaliGali":
			var res := _build_daldali_gali(root, Vector3.ZERO, bike, traffic_dir)
			spawn = res["spawn"]
			checkpoints = res["checkpoints"]
		"IndianHighway":
			var res := _build_indian_highway(root, Vector3.ZERO, bike, traffic_dir)
			spawn = res["spawn"]
			checkpoints = res["checkpoints"]
		"FreeRoamWorld":
			var ty := _build_training_yard(root, Vector3(0, 0, 0))
			_build_rto_track(root, Vector3(65, 0, -25), lesson_mgr)
			_build_city_arterial(root, Vector3(0, 0, -110), bike, traffic_dir)
			_build_daldali_gali(root, Vector3(22, 0, -240), bike, traffic_dir, true)
			_build_indian_highway(root, Vector3(0, 0, -440), bike, traffic_dir)
			spawn = ty["spawn"]
			checkpoints = [Vector3(0, 0.5, -180), Vector3(0, 0.5, -520)]

	# Visual checkpoint rings
	for i in range(checkpoints.size()):
		_add_checkpoint_marker(root, checkpoints[i], i + 1)

	return {
		"root": root,
		"spawn": spawn,
		"checkpoints": checkpoints,
		"turn_zones": turn_zones,
	}


func _add_environment(parent: Node3D, world_name: String) -> void:
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	if world_name == "DaldaliGali":
		sky_mat.sky_top_color = Color(0.38, 0.58, 0.82)
		sky_mat.sky_horizon_color = Color(0.82, 0.78, 0.70)
	else:
		sky_mat.sky_top_color = Color(0.24, 0.52, 0.86)
		sky_mat.sky_horizon_color = Color(0.75, 0.84, 0.92)
	sky.sky_material = sky_mat
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.65
	env.fog_enabled = true
	env.fog_density = 0.0022
	env_node.environment = env
	parent.add_child(env_node)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, 32.0, 0.0)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 85.0
	parent.add_child(sun)


func _make_box_static(parent: Node3D, bname: String, size: Vector3, pos: Vector3, color: Color, group_tag: String = "", rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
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
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	bm.material = mat
	mi.mesh = bm
	sb.add_child(mi)

	parent.add_child(sb)
	return sb


func _add_paint_strip(parent: Node3D, size: Vector3, pos: Vector3, color: Color, rot_y_deg: float = 0.0) -> void:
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


func _place_prop(parent: Node3D, rel: String, pos: Vector3, rot_y_deg: float = 0.0, group_tag: String = "", add_occluder: bool = false) -> Node3D:
	var ps := _load_model(rel)
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation_degrees.y = rot_y_deg
	if ps != null:
		var inst := ps.instantiate()
		holder.add_child(inst)
	if not group_tag.is_empty():
		var sb := StaticBody3D.new()
		sb.add_to_group(group_tag)
		var col := CollisionShape3D.new()
		var b := BoxShape3D.new()
		if group_tag == "surface_speed_breaker":
			b.size = Vector3(3.6, 0.14, 0.55)
		else:
			b.size = Vector3(1.1, 1.2, 1.8)
		col.shape = b
		col.position = Vector3(0, b.size.y * 0.5, 0)
		sb.add_child(col)
		holder.add_child(sb)
	if add_occluder:
		var occ := OccluderInstance3D.new()
		var box_occ := BoxOccluder3D.new()
		box_occ.size = Vector3(3.8, 5.8, 5.8)
		occ.occluder = box_occ
		occ.position = Vector3(0, 2.9, 0)
		holder.add_child(occ)
	parent.add_child(holder)
	return holder


func _add_checkpoint_marker(parent: Node3D, pos: Vector3, idx: int) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Checkpoint_%d" % idx
	mi.position = pos + Vector3(0, 1.4, 0)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.6
	cyl.bottom_radius = 1.6
	cyl.height = 0.12
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.15, 0.92, 0.40, 0.45)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.15, 0.92, 0.40)
	mat.emission_energy_multiplier = 1.4
	cyl.material = mat
	mi.mesh = cyl
	parent.add_child(mi)


func _build_training_yard(parent: Node3D, origin: Vector3) -> Dictionary:
	# Main asphalt yard (110m x 140m)
	_make_box_static(parent, "YardFloor", Vector3(110, 0.5, 140), origin + Vector3(0, -0.25, -55), Color(0.18, 0.19, 0.21))

	# Clutch Crawl Alley (cones on left & right)
	for i in range(8):
		var z := -10.0 - i * 4.5
		_place_prop(parent, "props/rto_cone.glb", origin + Vector3(-1.3, 0, z))
		_place_prop(parent, "props/rto_cone.glb", origin + Vector3(1.3, 0, z))

	# Braking Distance Box Markers
	for d in [55.0, 72.0, 88.0]:
		_add_paint_strip(parent, Vector3(4.5, 0.02, 0.35), origin + Vector3(0, 0.02, -d), Color(0.95, 0.85, 0.2))

	# 12-degree Hill-Start Slope Ramp on the right side (X = +16)
	_make_box_static(parent, "HillRampUp", Vector3(6.5, 0.4, 24.0), origin + Vector3(16.0, 2.35, -35.0), Color(0.24, 0.25, 0.27), "", Vector3(12.0, 0, 0))
	_make_box_static(parent, "HillPlateau", Vector3(6.5, 0.4, 10.0), origin + Vector3(16.0, 4.82, -51.5), Color(0.24, 0.25, 0.27))
	_make_box_static(parent, "HillRampDown", Vector3(6.5, 0.4, 24.0), origin + Vector3(16.0, 2.35, -68.0), Color(0.24, 0.25, 0.27), "", Vector3(-12.0, 0, 0))

	# Gravel & Speed-breaker test strip on left side (X = -16)
	_make_box_static(parent, "GravelTestStrip", Vector3(5.0, 0.06, 30.0), origin + Vector3(-16.0, 0.01, -45.0), Color(0.48, 0.42, 0.32), "surface_gravel")
	_place_prop(parent, "props/speed_breaker.glb", origin + Vector3(-16.0, 0.0, -25.0), 0.0, "surface_speed_breaker")

	var cps: Array[Vector3] = [
		origin + Vector3(0, 0.4, -26.0),
		origin + Vector3(0, 0.4, -78.0),
		origin + Vector3(16.0, 5.2, -51.5),
	]
	return {
		"spawn": Transform3D(Basis.IDENTITY, origin + Vector3(0, 0.35, 0)),
		"checkpoints": cps,
	}


func _build_rto_track(parent: Node3D, origin: Vector3, lesson_mgr: LessonManager) -> Dictionary:
	# Official Indian ADTT Concrete Ground (50m x 75m)
	_make_box_static(parent, "RTOGround", Vector3(50, 0.5, 75), origin + Vector3(0, -0.25, -28), Color(0.26, 0.27, 0.29))

	# 1. Figure-8 Infinity Loop (2 tangent circles: center1 Z=-16, center2 Z=-25.5, lane radius = 4.75m, width = 1.4m)
	var c1 := origin + Vector3(0, 0.02, -14.0)
	var c2 := origin + Vector3(0, 0.02, -23.5)
	var radius := 4.75
	for c in [c1, c2]:
		for seg in range(20):
			var ang := (float(seg) / 20.0) * TAU
			var p_in := c + Vector3(cos(ang) * (radius - 0.75), 0.0, sin(ang) * (radius - 0.75))
			var p_out := c + Vector3(cos(ang) * (radius + 0.75), 0.0, sin(ang) * (radius + 0.75))
			_add_paint_strip(parent, Vector3(0.14, 0.02, 1.15), p_in, Color(0.95, 0.95, 0.95), -rad_to_deg(ang))
			_add_paint_strip(parent, Vector3(0.14, 0.02, 1.65), p_out, Color(0.95, 0.78, 0.12), -rad_to_deg(ang))
			if seg % 4 == 0:
				_place_prop(parent, "props/rto_sensor_pole.glb", p_out + Vector3(cos(ang) * 0.45, 0, sin(ang) * 0.45))
				# ADTT boundary touch sensor Area3D
				_add_rto_line_sensor(parent, p_out + Vector3(cos(ang) * 0.25, 0.3, sin(ang) * 0.25), Vector3(0.4, 0.6, 1.4), lesson_mgr)

	# 2. Straight Balance Plank (10m x 0.48m at Z=-34..-44, X=-8)
	_make_box_static(parent, "RTOBalancePlank", Vector3(0.50, 0.08, 11.0), origin + Vector3(-8.0, 0.04, -38.0), Color(0.92, 0.72, 0.12))

	# 3. Slope Stop-and-Go Gradient (at X=+9, Z=-32..-52)
	_make_box_static(parent, "RTOSlopeUp", Vector3(4.5, 0.4, 16.0), origin + Vector3(9.0, 1.5, -39.0), Color(0.22, 0.23, 0.25), "", Vector3(11.0, 0, 0))
	_make_box_static(parent, "RTOSlopeTop", Vector3(4.5, 0.4, 8.0), origin + Vector3(9.0, 3.05, -50.5), Color(0.22, 0.23, 0.25))
	_add_paint_strip(parent, Vector3(4.2, 0.03, 0.45), origin + Vector3(9.0, 1.88, -40.5), Color(0.95, 0.85, 0.12))

	# T-Junction Signal
	_place_prop(parent, "props/traffic_signal.glb", origin + Vector3(3.2, 0, -56.0), 0.0)

	var cps: Array[Vector3] = [
		c1 + Vector3(radius, 0.4, 0),
		c2 + Vector3(-radius, 0.4, 0),
		origin + Vector3(-8.0, 0.4, -42.0),
		origin + Vector3(9.0, 3.3, -50.5),
	]
	var tz := [{"pos": origin + Vector3(4.0, 0.4, -55.0), "dir": "right", "checked": false}]
	return {
		"spawn": Transform3D(Basis.IDENTITY, origin + Vector3(0, 0.35, -3.5)),
		"checkpoints": cps,
		"turn_zones": tz,
	}


func _add_rto_line_sensor(parent: Node3D, pos: Vector3, size: Vector3, lesson_mgr: LessonManager) -> void:
	if lesson_mgr == null:
		return
	var area := Area3D.new()
	area.position = pos
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	area.add_child(col)
	area.body_entered.connect(func(b: Node):
		if b is MotorcycleBody:
			lesson_mgr.notify_rto_line_touch()
	)
	parent.add_child(area)


func _build_city_arterial(parent: Node3D, origin: Vector3, bike: MotorcycleBody, traffic_dir: TrafficDirector) -> Dictionary:
	_make_box_static(parent, "CityRoad", Vector3(11.0, 0.5, 280.0), origin + Vector3(0, -0.25, -130.0), Color(0.17, 0.18, 0.20))
	# Center dashed lines
	for i in range(36):
		_add_paint_strip(parent, Vector3(0.18, 0.02, 3.0), origin + Vector3(0, 0.02, -i * 7.5), Color(0.95, 0.95, 0.95))

	# Shopfronts & signals along sides
	for i in range(14):
		var z := -15.0 - i * 18.0
		_place_prop(parent, "props/shopfront_gali.glb", origin + Vector3(-9.5, 0, z), 0.0, "", true)
		_place_prop(parent, "props/shopfront_gali.glb", origin + Vector3(9.5, 0, z), 180.0, "", true)
	_place_prop(parent, "props/traffic_signal.glb", origin + Vector3(5.6, 0, -90.0), 0.0)
	_place_prop(parent, "props/traffic_signal.glb", origin + Vector3(5.6, 0, -195.0), 0.0)

	# Sudden Door-Opening Car Hazard + Bus Blind-Spot Pedestrian
	_spawn_hazard(parent, "vehicles/indian_car.glb", GaliHazardAI.HazardKind.CAR_DOOR, origin + Vector3(-4.1, 0, -58.0), Vector3.RIGHT, bike, traffic_dir)
	_place_prop(parent, "vehicles/indian_bus.glb", origin + Vector3(-3.6, 0, -128.0), 0.0, "world_obstacle")
	_spawn_hazard(parent, "props/pedestrian.glb", GaliHazardAI.HazardKind.PEDESTRIAN, origin + Vector3(-4.5, 0, -135.0), Vector3.RIGHT, bike, traffic_dir)

	# Moving city traffic
	_spawn_traffic(parent, "vehicles/auto_rickshaw.glb", "auto_rickshaw", [origin + Vector3(2.4, 0, -20.0), origin + Vector3(2.4, 0, -240.0)], 7.2, bike, traffic_dir)
	_spawn_traffic(parent, "vehicles/indian_car.glb", "indian_car", [origin + Vector3(-2.6, 0, -230.0), origin + Vector3(-2.6, 0, -15.0)], 9.5, bike, traffic_dir)

	return {
		"spawn": Transform3D(Basis.IDENTITY, origin + Vector3(2.4, 0.35, -2.0)),
		"checkpoints": [origin + Vector3(2.4, 0.4, -100.0), origin + Vector3(2.4, 0.4, -235.0)],
		"turn_zones": [{"pos": origin + Vector3(2.4, 0.4, -90.0), "dir": "left", "checked": false}],
	}


func _build_daldali_gali(parent: Node3D, origin: Vector3, bike: MotorcycleBody, traffic_dir: TrafficDirector, rotated_branch: bool = false) -> Dictionary:
	# Daldali Road (Patna) narrow market lane: 4.8m width flanked by dense shops, thelas, scooters & speed breakers
	var gali_len := 220.0
	_make_box_static(parent, "GaliRoad", Vector3(4.8, 0.5, gali_len), origin + Vector3(0, -0.25, -gali_len * 0.5 + 5.0), Color(0.22, 0.21, 0.20))
	# Dusty uneven road edges (gravel)
	_make_box_static(parent, "GaliDustL", Vector3(1.1, 0.04, gali_len), origin + Vector3(-2.7, 0.01, -gali_len * 0.5 + 5.0), Color(0.45, 0.38, 0.28), "surface_gravel")
	_make_box_static(parent, "GaliDustR", Vector3(1.1, 0.04, gali_len), origin + Vector3(2.7, 0.01, -gali_len * 0.5 + 5.0), Color(0.45, 0.38, 0.28), "surface_gravel")

	for i in range(22):
		var z := -i * 9.5
		_place_prop(parent, "props/shopfront_gali.glb", origin + Vector3(-5.2, 0, z), 0.0, "", true)
		_place_prop(parent, "props/shopfront_gali.glb", origin + Vector3(5.2, 0, z), 180.0, "", true)
		if i % 3 == 1:
			_place_prop(parent, "props/vegetable_thela.glb", origin + Vector3(-1.85, 0, z - 2.0), 6.0, "world_obstacle")
		if i % 4 == 2:
			_place_prop(parent, "vehicles/parked_scooter.glb", origin + Vector3(1.90, 0, z + 1.5), -18.0, "world_obstacle")
		if i % 5 == 3:
			_place_prop(parent, "props/speed_breaker.glb", origin + Vector3(0.0, 0, z - 3.5), 0.0, "surface_speed_breaker")

	# Oncoming Patna E-Rickshaws & Auto squeezing through the narrow lane!
	_spawn_traffic(parent, "vehicles/e_rickshaw.glb", "e_rickshaw", [origin + Vector3(-0.95, 0, -195.0), origin + Vector3(-0.95, 0, -8.0)], 4.8, bike, traffic_dir)
	_spawn_traffic(parent, "vehicles/auto_rickshaw.glb", "auto_rickshaw", [origin + Vector3(0.85, 0, -25.0), origin + Vector3(0.85, 0, -190.0)], 4.4, bike, traffic_dir)

	# Blind-corner pop-out hazards reacting to player Horn!
	_spawn_hazard(parent, "props/pedestrian.glb", GaliHazardAI.HazardKind.PEDESTRIAN, origin + Vector3(-2.3, 0, -48.0), Vector3.RIGHT, bike, traffic_dir)
	_spawn_hazard(parent, "props/stray_cow.glb", GaliHazardAI.HazardKind.STRAY_COW, origin + Vector3(2.2, 0, -96.0), Vector3.LEFT, bike, traffic_dir)
	_spawn_hazard(parent, "props/stray_dog.glb", GaliHazardAI.HazardKind.STRAY_DOG, origin + Vector3(-2.2, 0, -142.0), Vector3.RIGHT, bike, traffic_dir)
	_spawn_hazard(parent, "props/pedestrian.glb", GaliHazardAI.HazardKind.PEDESTRIAN, origin + Vector3(2.3, 0, -176.0), Vector3.LEFT, bike, traffic_dir)

	var spawn_pos := origin + Vector3(0.9, 0.35, 0.0)
	if rotated_branch:
		return {"spawn": Transform3D(Basis.IDENTITY, spawn_pos), "checkpoints": []}
	return {
		"spawn": Transform3D(Basis.IDENTITY, spawn_pos),
		"checkpoints": [
			origin + Vector3(0.5, 0.4, -70.0),
			origin + Vector3(0.5, 0.4, -140.0),
			origin + Vector3(0.5, 0.4, -200.0),
		],
	}


func _build_indian_highway(parent: Node3D, origin: Vector3, bike: MotorcycleBody, traffic_dir: TrafficDirector) -> Dictionary:
	var hw_len := 520.0
	_make_box_static(parent, "HighwayDeck", Vector3(20.0, 0.5, hw_len), origin + Vector3(0, -0.25, -hw_len * 0.5 + 10.0), Color(0.14, 0.15, 0.17))
	# Central concrete median divider
	_make_box_static(parent, "MedianDivider", Vector3(0.9, 0.75, hw_len), origin + Vector3(0, 0.35, -hw_len * 0.5 + 10.0), Color(0.85, 0.85, 0.82), "world_obstacle")
	# Gravel shoulders
	_make_box_static(parent, "ShoulderR", Vector3(2.6, 0.06, hw_len), origin + Vector3(11.2, 0.01, -hw_len * 0.5 + 10.0), Color(0.46, 0.39, 0.28), "surface_gravel")

	for i in range(52):
		var z := -i * 10.0
		_add_paint_strip(parent, Vector3(0.16, 0.02, 4.0), origin + Vector3(5.0, 0.02, z), Color(0.95, 0.95, 0.95))
		_add_paint_strip(parent, Vector3(0.16, 0.02, 4.0), origin + Vector3(-5.0, 0.02, z), Color(0.95, 0.95, 0.95))

	# Police barricade chicane near Z=-340
	_place_prop(parent, "props/highway_barricade.glb", origin + Vector3(2.8, 0, -340.0), 0.0, "world_obstacle")
	_place_prop(parent, "props/highway_barricade.glb", origin + Vector3(7.2, 0, -365.0), 0.0, "world_obstacle")

	# Heavy trucks & buses + fast cars + wrong-side shoulder scooter
	_spawn_traffic(parent, "vehicles/indian_truck.glb", "indian_truck", [origin + Vector3(3.2, 0, -65.0), origin + Vector3(3.2, 0, -480.0)], 15.5, bike, traffic_dir)
	_spawn_traffic(parent, "vehicles/indian_bus.glb", "indian_bus", [origin + Vector3(7.2, 0, -140.0), origin + Vector3(7.2, 0, -490.0)], 18.0, bike, traffic_dir)
	_spawn_traffic(parent, "vehicles/indian_car.glb", "indian_car", [origin + Vector3(3.0, 0, -220.0), origin + Vector3(3.0, 0, -495.0)], 22.0, bike, traffic_dir)
	# Wrong-side oncoming commuter on shoulder!
	_spawn_traffic(parent, "vehicles/parked_scooter.glb", "auto_rickshaw", [origin + Vector3(9.0, 0, -300.0), origin + Vector3(9.0, 0, -40.0)], 8.5, bike, traffic_dir)

	return {
		"spawn": Transform3D(Basis.IDENTITY, origin + Vector3(3.2, 0.35, 0.0)),
		"checkpoints": [
			origin + Vector3(6.8, 0.4, -160.0),
			origin + Vector3(5.0, 0.4, -352.0),
			origin + Vector3(5.0, 0.4, -470.0),
		],
	}


func _spawn_traffic(parent: Node3D, rel_model: String, vtype: String, wps: Array[Vector3], speed_mps: float, bike: MotorcycleBody, traffic_dir: TrafficDirector) -> void:
	var ag := TrafficAgent.new()
	parent.add_child(ag)
	ag.setup_vehicle(_load_model(rel_model), vtype, wps, speed_mps, bike)
	if traffic_dir != null:
		traffic_dir.register_agent(ag)


func _spawn_hazard(parent: Node3D, rel_model: String, kind: GaliHazardAI.HazardKind, pos: Vector3, cross_dir: Vector3, bike: MotorcycleBody, traffic_dir: TrafficDirector) -> void:
	var hz := GaliHazardAI.new()
	hz.position = pos
	parent.add_child(hz)
	hz.setup_hazard(_load_model(rel_model), kind, cross_dir, bike)
	if traffic_dir != null:
		traffic_dir.register_hazard(hz)
