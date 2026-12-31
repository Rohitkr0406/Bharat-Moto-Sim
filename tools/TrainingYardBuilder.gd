class_name TrainingYardBuilder
extends RefCounted

## Builds the enriched Motorcycle Training Yard environment:
## - Clutch crawl cone alley
## - Main & dedicated 70/30 braking distance lanes
## - Cornering apex cones & low-speed U-turn practice loop
## - Gravel & speed-breaker surface strip
## - 12-degree Hill-Start slope ramp with stop line & plateau


static func author(parent: Node3D, origin: Vector3, load_model_cb: Callable, _lesson_mgr: RideCoach = null) -> Dictionary:
	# Main asphalt yard (110m x 140m)
	_make_box_static(parent, "YardFloor", Vector3(110.0, 0.5, 140.0), origin + Vector3(0.0, -0.25, -55.0), Color(0.18, 0.19, 0.21))

	# Perimeter boundary curbs (world_obstacle) so riders cannot leave the yard into the void
	_build_perimeter_curbs(parent, origin)

	# 1. Clutch Crawl Alley (X = 0, Z = -10..-42)
	_add_paint_strip(parent, Vector3(2.8, 0.02, 0.35), origin + Vector3(0.0, 0.02, -4.0), Color(0.95, 0.95, 0.95))
	_add_paint_strip(parent, Vector3(0.12, 0.02, 34.0), origin + Vector3(-1.35, 0.02, -26.0), Color(0.90, 0.90, 0.90))
	_add_paint_strip(parent, Vector3(0.12, 0.02, 34.0), origin + Vector3(1.35, 0.02, -26.0), Color(0.90, 0.90, 0.90))
	for i in range(8):
		var z := -10.0 - i * 4.5
		_place_prop(parent, load_model_cb, "props/rto_cone.glb", origin + Vector3(-1.35, 0.0, z))
		_place_prop(parent, load_model_cb, "props/rto_cone.glb", origin + Vector3(1.35, 0.0, z))

	# 2. Main Straight Braking Distance Markers & Corridor (X = 0, Z = -52..-90)
	_add_paint_strip(parent, Vector3(0.12, 0.02, 38.0), origin + Vector3(-2.25, 0.02, -71.0), Color(0.95, 0.85, 0.20))
	_add_paint_strip(parent, Vector3(0.12, 0.02, 38.0), origin + Vector3(2.25, 0.02, -71.0), Color(0.95, 0.85, 0.20))
	_add_paint_strip(parent, Vector3(4.5, 0.02, 0.35), origin + Vector3(0.0, 0.02, -52.0), Color(0.96, 0.55, 0.10))
	for d in [55.0, 72.0, 88.0]:
		var strip_col := Color(0.95, 0.85, 0.20) if d < 85.0 else Color(0.92, 0.24, 0.18)
		_add_paint_strip(parent, Vector3(4.5, 0.02, 0.38), origin + Vector3(0.0, 0.02, -d), strip_col)
		_place_prop(parent, load_model_cb, "props/rto_cone.glb", origin + Vector3(-2.35, 0.0, -d))
		_place_prop(parent, load_model_cb, "props/rto_cone.glb", origin + Vector3(2.35, 0.0, -d))

	# Dedicated Parallel 70/30 Braking Distance Lane (X = +7.5, Z = -12..-85)
	_add_paint_strip(parent, Vector3(0.12, 0.02, 74.0), origin + Vector3(5.7, 0.02, -49.0), Color(0.95, 0.95, 0.95))
	_add_paint_strip(parent, Vector3(0.12, 0.02, 74.0), origin + Vector3(9.3, 0.02, -49.0), Color(0.95, 0.95, 0.95))
	# Entry brake-trigger line at Z=-40 + 10m/20m/30m/40m distance boxes
	_add_paint_strip(parent, Vector3(3.6, 0.02, 0.45), origin + Vector3(7.5, 0.02, -40.0), Color(0.96, 0.52, 0.08))
	_place_prop(parent, load_model_cb, "props/rto_cone.glb", origin + Vector3(5.5, 0.0, -40.0))
	_place_prop(parent, load_model_cb, "props/rto_cone.glb", origin + Vector3(9.5, 0.0, -40.0))
	for step_idx in range(1, 5):
		var z_mark := -40.0 - float(step_idx) * 10.0
		var col_mark := Color(0.95, 0.85, 0.20) if step_idx < 4 else Color(0.92, 0.22, 0.16)
		_add_paint_strip(parent, Vector3(3.4, 0.02, 0.30), origin + Vector3(7.5, 0.02, z_mark), col_mark)

	# 3. Cornering Apex Cones & Low-Speed U-Turn Zone (Left Side, X = -22..-38)
	_build_cornering_zone(parent, origin, load_model_cb)

	# 4. Gravel & Speed-breaker Test Strip (X = -14.0, Z = -25..-60)
	_make_box_static(parent, "GravelTestStrip", Vector3(4.6, 0.06, 30.0), origin + Vector3(-14.0, 0.01, -45.0), Color(0.48, 0.42, 0.32), "surface_gravel")
	_place_prop(parent, load_model_cb, "props/speed_breaker.glb", origin + Vector3(-14.0, 0.0, -25.0), 0.0, "surface_speed_breaker")

	# 5. 12-Degree Hill-Start Slope Ramp (X = +16.0, Z = -23..-80)
	_make_box_static(parent, "HillRampUp", Vector3(6.5, 0.4, 24.0), origin + Vector3(16.0, 2.35, -35.0), Color(0.24, 0.25, 0.27), "", Vector3(12.0, 0.0, 0.0))
	_make_box_static(parent, "HillPlateau", Vector3(6.5, 0.4, 10.0), origin + Vector3(16.0, 4.82, -51.5), Color(0.24, 0.25, 0.27))
	_make_box_static(parent, "HillRampDown", Vector3(6.5, 0.4, 24.0), origin + Vector3(16.0, 2.35, -68.0), Color(0.24, 0.25, 0.27), "", Vector3(-12.0, 0.0, 0.0))

	# Enriched slope stop line, tilted edge stripes, and base guide cones
	_add_tilted_paint_strip(parent, Vector3(5.8, 0.03, 0.50), origin + Vector3(16.0, 2.57, -35.0), Color(0.95, 0.85, 0.14), Vector3(12.0, 0.0, 0.0))
	_add_tilted_paint_strip(parent, Vector3(0.14, 0.03, 23.0), origin + Vector3(13.1, 2.57, -35.0), Color(0.92, 0.92, 0.92), Vector3(12.0, 0.0, 0.0))
	_add_tilted_paint_strip(parent, Vector3(0.14, 0.03, 23.0), origin + Vector3(18.9, 2.57, -35.0), Color(0.92, 0.92, 0.92), Vector3(12.0, 0.0, 0.0))
	_place_prop(parent, load_model_cb, "props/rto_cone.glb", origin + Vector3(13.0, 0.0, -22.5))
	_place_prop(parent, load_model_cb, "props/rto_cone.glb", origin + Vector3(19.0, 0.0, -22.5))
	_place_prop(parent, load_model_cb, "props/rto_cone.glb", origin + Vector3(13.0, 0.0, -80.5))
	_place_prop(parent, load_model_cb, "props/rto_cone.glb", origin + Vector3(19.0, 0.0, -80.5))

	var cps: Array[Vector3] = [
		origin + Vector3(0.0, 0.4, -26.0),
		origin + Vector3(0.0, 0.4, -78.0),
		origin + Vector3(16.0, 5.2, -51.5),
	]
	var turn_zones: Array[Dictionary] = []
	return {
		"spawn": Transform3D(Basis.IDENTITY, origin + Vector3(0.0, 0.35, 0.0)),
		"checkpoints": cps,
		"turn_zones": turn_zones,
	}


static func _build_cornering_zone(parent: Node3D, origin: Vector3, load_model_cb: Callable) -> void:
	# Entry braking cue before S-bend
	_add_paint_strip(parent, Vector3(3.6, 0.02, 0.40), origin + Vector3(-26.0, 0.02, -16.0), Color(0.96, 0.55, 0.12))

	# S-bend slalom apex cone clusters (inside apexes marked by 3-cone clusters)
	var apexes: Array[Vector3] = [
		Vector3(-23.5, 0.0, -27.5),
		Vector3(-34.5, 0.0, -43.5),
		Vector3(-23.5, 0.0, -59.5),
	]
	for ap in apexes:
		_place_prop(parent, load_model_cb, "props/rto_cone.glb", origin + ap)
		_place_prop(parent, load_model_cb, "props/rto_cone.glb", origin + ap + Vector3(0.0, 0.0, -1.6))
		_place_prop(parent, load_model_cb, "props/rto_cone.glb", origin + ap + Vector3(0.0, 0.0, 1.6))
		# Outer lane reference cone
		var outer_x := -31.5 if ap.x > -29.0 else -26.5
		_place_prop(parent, load_model_cb, "props/rto_cone.glb", origin + Vector3(outer_x, 0.0, ap.z))

	# Sweeping U-Turn / Cornering Practice Loop centered at (-30, -76), lane radius 6.0m
	var loop_c := origin + Vector3(-30.0, 0.02, -76.0)
	var r_mid := 6.0
	var segs := 20
	for seg in range(segs):
		var ang := (float(seg) / float(segs)) * TAU
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var p_in := loop_c + dir * (r_mid - 1.25)
		var p_out := loop_c + dir * (r_mid + 1.25)
		# Leave entry opening on the +Z side (north toward the S-bend)
		if dir.z > 0.85 and absf(dir.x) < 0.45:
			continue
		_add_paint_strip(parent, Vector3(0.12, 0.02, 1.45), p_in, Color(0.95, 0.95, 0.95), -rad_to_deg(ang))
		_add_paint_strip(parent, Vector3(0.12, 0.02, 2.25), p_out, Color(0.95, 0.78, 0.12), -rad_to_deg(ang))
		if seg % 5 == 0:
			_place_prop(parent, load_model_cb, "props/rto_cone.glb", loop_c + dir * (r_mid - 1.55))
			_place_prop(parent, load_model_cb, "props/rto_cone.glb", loop_c + dir * (r_mid + 1.55))


static func _build_perimeter_curbs(parent: Node3D, origin: Vector3) -> void:
	var curb_col := Color(0.72, 0.68, 0.62)
	var is_free_roam := (parent.name == "FreeRoamWorld")
	# West & South perimeter curbs
	_make_box_static(parent, "YardCurbWest", Vector3(0.5, 0.8, 140.0), origin + Vector3(-54.75, 0.4, -55.0), curb_col, "world_obstacle")
	_make_box_static(parent, "YardCurbSouth", Vector3(110.0, 0.8, 0.5), origin + Vector3(0.0, 0.4, 14.75), curb_col, "world_obstacle")
	if is_free_roam:
		# Leave X in [-7.5, +7.5] open for CityArterial and East edge open toward RTO_TestTrack
		_make_box_static(parent, "YardCurbNorthL", Vector3(47.5, 0.8, 0.5), origin + Vector3(-31.25, 0.4, -124.75), curb_col, "world_obstacle")
		_make_box_static(parent, "YardCurbNorthR", Vector3(31.5, 0.8, 0.5), origin + Vector3(23.25, 0.4, -124.75), curb_col, "world_obstacle")
	else:
		_make_box_static(parent, "YardCurbEast", Vector3(0.5, 0.8, 140.0), origin + Vector3(54.75, 0.4, -55.0), curb_col, "world_obstacle")
		_make_box_static(parent, "YardCurbNorth", Vector3(110.0, 0.8, 0.5), origin + Vector3(0.0, 0.4, -124.75), curb_col, "world_obstacle")

	# T2: invisible layer-3 low-friction barrier (traffic/camera ignore layer 3)
	var pm := PhysicsMaterial.new()
	pm.friction = 0.02
	pm.bounce = 0.0
	var sb := StaticBody3D.new()
	sb.name = "YardRoadBarriers"
	sb.collision_layer = 4
	sb.collision_mask = 0
	sb.physics_material_override = pm
	sb.add_to_group("road_barrier", true)
	var walls: Array = [
		[Vector3(0.36, 1.5, 140.8), origin + Vector3(-54.75, 0.75, -55.0)],
		[Vector3(110.8, 1.5, 0.36), origin + Vector3(0.0, 0.75, 14.75)],
	]
	if is_free_roam:
		walls.append([Vector3(47.9, 1.5, 0.36), origin + Vector3(-31.25, 0.75, -124.75)])
		walls.append([Vector3(31.9, 1.5, 0.36), origin + Vector3(23.25, 0.75, -124.75)])
	else:
		walls.append([Vector3(0.36, 1.5, 140.8), origin + Vector3(54.75, 0.75, -55.0)])
		walls.append([Vector3(110.8, 1.5, 0.36), origin + Vector3(0.0, 0.75, -124.75)])
	for w: Array in walls:
		var col := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = w[0] as Vector3
		col.shape = bx
		col.position = w[1] as Vector3
		sb.add_child(col)
	parent.add_child(sb)


static func _make_box_static(parent: Node3D, bname: String, size: Vector3, pos: Vector3, color: Color, group_tag: String = "", rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = bname
	sb.position = pos
	sb.rotation_degrees = rot_deg
	sb.collision_layer = 1
	if not group_tag.is_empty():
		sb.add_to_group(group_tag, true)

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


static func _add_tilted_paint_strip(parent: Node3D, size: Vector3, pos: Vector3, color: Color, rot_deg: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.position = pos
	mi.rotation_degrees = rot_deg
	var bm := BoxMesh.new()
	bm.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.7
	bm.material = mat
	mi.mesh = bm
	parent.add_child(mi)


static func _place_prop(parent: Node3D, load_model_cb: Callable, rel: String, pos: Vector3, rot_y_deg: float = 0.0, group_tag: String = "") -> Node3D:
	var ps: PackedScene = null
	if load_model_cb.is_valid():
		ps = load_model_cb.call(rel) as PackedScene
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation_degrees.y = rot_y_deg
	if ps != null:
		var inst := ps.instantiate()
		holder.add_child(inst)
	var effective_tag := group_tag
	if effective_tag.is_empty() and (rel == "props/rto_cone.glb" or rel == "props/rto_sensor_pole.glb"):
		effective_tag = "world_obstacle"
	if not effective_tag.is_empty():
		var sb := StaticBody3D.new()
		sb.add_to_group(effective_tag, true)
		var col := CollisionShape3D.new()
		if rel == "props/rto_cone.glb":
			sb.name = "RTOConeObstacle"
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.16
			cyl.height = 0.54
			col.shape = cyl
			col.position = Vector3(0.0, 0.27, 0.0)
		elif rel == "props/rto_sensor_pole.glb":
			sb.name = "RTOSensorPoleObstacle"
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.10
			cyl.height = 2.45
			col.shape = cyl
			col.position = Vector3(0.0, 1.225, 0.0)
		else:
			var b := BoxShape3D.new()
			if effective_tag == "surface_speed_breaker":
				b.size = Vector3(3.6, 0.14, 0.55)
			else:
				b.size = Vector3(1.1, 1.2, 1.8)
			col.shape = b
			col.position = Vector3(0.0, b.size.y * 0.5, 0.0)
		sb.add_child(col)
		holder.add_child(sb)
	parent.add_child(holder)
	return holder


static func build(parent: Node3D, origin: Vector3, load_model: Callable, lessons: RideCoach = null) -> Dictionary:
	return RideWorld.yard(parent, origin, load_model, lessons)
