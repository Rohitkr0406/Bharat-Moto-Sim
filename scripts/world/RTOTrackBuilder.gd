class_name RTOTrackBuilder
extends RefCounted

## Builds the Official Indian RTO ADTT (Automated Driving Test Track):
## 1. 1.4m-wide Figure-8 ADTT loop with inner & outer boundary line Area3D sensors
## 2. 10m Balance Plank with flank drop-off sensors
## 3. Slope Stop-and-Go gradient with rollback Area3D trigger calling lesson_mgr.notify_rto_slope_rollback()
## 4. T-Junction Signal with right-turn indicator zone


class SlopeRollbackDetector extends Area3D:
	var lesson_mgr: LessonManager = null
	var uphill_dir: Vector3 = Vector3(0.0, 0.199, -0.980)
	var _bike: MotorcycleBody = null
	var _peak_proj: float = 0.0
	var _triggered: bool = false

	func _ready() -> void:
		uphill_dir = Vector3(0.0, sin(deg_to_rad(11.5)), -cos(deg_to_rad(11.5))).normalized()
		body_entered.connect(_on_body_entered)
		body_exited.connect(_on_body_exited)

	func _on_body_entered(b: Node) -> void:
		if b is MotorcycleBody:
			_bike = b as MotorcycleBody
			_peak_proj = _bike.global_position.dot(uphill_dir)
			_triggered = false

	func _on_body_exited(b: Node) -> void:
		if b == _bike:
			_bike = null
			_triggered = false

	func _physics_process(_delta: float) -> void:
		if _bike == null or _triggered or lesson_mgr == null:
			return
		var proj := _bike.global_position.dot(uphill_dir)
		if proj > _peak_proj:
			_peak_proj = proj
		# Official RTO ADTT rule: rolling back > 30cm on slope fails the test
		if (_peak_proj - proj) > 0.32 and _bike.forward_speed_mps < -0.25:
			_triggered = true
			lesson_mgr.notify_rto_slope_rollback()


static func build(parent: Node3D, origin: Vector3, load_model_cb: Callable, lesson_mgr: LessonManager = null) -> Dictionary:
	# Official Indian ADTT Concrete Ground (52m x 110m)
	_make_box_static(parent, "RTOGround", Vector3(52.0, 0.5, 110.0), origin + Vector3(0.0, -0.25, -45.0), Color(0.26, 0.27, 0.29))
	_build_rto_perimeter_curbs(parent, origin)

	# ADTT Start Gate Arch, Start Stop Line & Entry Directional Chevrons
	_place_prop(parent, load_model_cb, "props/rto_arch.glb", origin + Vector3(0.0, 0.0, -6.5), 0.0)
	_add_paint_strip(parent, Vector3(3.2, 0.02, 0.40), origin + Vector3(0.0, 0.02, -5.5), Color(0.95, 0.95, 0.95))
	_add_direction_arrow(parent, origin + Vector3(0.0, 0.022, -4.6), 0.0, Color(0.95, 0.85, 0.18))
	_add_direction_arrow(parent, origin + Vector3(0.0, 0.022, -8.2), 0.0, Color(0.95, 0.85, 0.18))

	# 1. 1.4m-wide Figure-8 ADTT Loop with Inner & Outer Line Sensors
	var c1 := origin + Vector3(0.0, 0.02, -14.0)
	var c2 := origin + Vector3(0.0, 0.02, -23.5)
	var radius := 4.75
	var half_width := 0.70 # exact 1.40m lane width
	var r_in := radius - half_width
	var r_out := radius + half_width
	var segs := 28

	for c_idx in range(2):
		var c: Vector3 = c1 if c_idx == 0 else c2
		for seg in range(segs):
			var ang := (float(seg) / float(segs)) * TAU
			var dir := Vector3(cos(ang), 0.0, sin(ang))
			var p_mid := c + dir * radius

			# Leave clean drive-through openings at Entry (+Z of c1), Crossover (tangent between c1 & c2), and Exit (-Z of c2)
			var is_entry := (c_idx == 0 and absf(p_mid.x - origin.x) < 1.35 and p_mid.z > origin.z - 10.8)
			var is_crossover := (absf(p_mid.x - origin.x) < 1.65 and absf(p_mid.z - (origin.z - 18.75)) < 1.85)
			var is_exit := (c_idx == 1 and absf(p_mid.x - origin.x) < 1.35 and p_mid.z < origin.z - 26.8)
			if is_entry or is_crossover or is_exit:
				continue

			var p_in := c + dir * r_in
			var p_out := c + dir * r_out
			var rot_y := -rad_to_deg(ang)

			_add_paint_strip(parent, Vector3(0.12, 0.02, 1.00), p_in, Color(0.95, 0.95, 0.95), rot_y)
			_add_paint_strip(parent, Vector3(0.14, 0.02, 1.30), p_out, Color(0.95, 0.78, 0.12), rot_y)

			# Inner & Outer ADTT boundary line touch sensors
			_add_rto_line_sensor(parent, c + dir * (r_in - 0.22) + Vector3(0.0, 0.28, 0.0), Vector3(0.28, 0.60, 0.95), lesson_mgr, rot_y)
			_add_rto_line_sensor(parent, c + dir * (r_out + 0.22) + Vector3(0.0, 0.28, 0.0), Vector3(0.28, 0.60, 1.25), lesson_mgr, rot_y)

			if seg % 4 == 0:
				_place_prop(parent, load_model_cb, "props/rto_sensor_pole.glb", p_out + dir * 0.50)

	# Loop directional chevrons inside Figure-8 entry & exit
	_add_direction_arrow(parent, c1 + Vector3(radius, 0.0, 0.0), 0.0, Color(0.95, 0.85, 0.18))
	_add_direction_arrow(parent, c2 + Vector3(-radius, 0.0, 0.0), 180.0, Color(0.95, 0.85, 0.18))

	# 2. 10m Straight Balance Plank (Z = -33..-43 at X = -8.0) with Flank Off-Plank Sensors
	_add_paint_strip(parent, Vector3(0.10, 0.02, 5.0), origin + Vector3(-6.4, 0.02, -30.5), Color(0.95, 0.95, 0.95), 32.0)
	_add_direction_arrow(parent, origin + Vector3(-8.0, 0.022, -31.5), 0.0, Color(0.95, 0.85, 0.18))
	_make_box_static(parent, "RTOBalancePlank", Vector3(0.50, 0.08, 10.0), origin + Vector3(-8.0, 0.04, -38.0), Color(0.92, 0.72, 0.12))
	_add_paint_strip(parent, Vector3(0.08, 0.015, 9.8), origin + Vector3(-8.0, 0.085, -38.0), Color(0.96, 0.96, 0.96))
	_add_rto_plank_off_sensor(parent, origin + Vector3(-8.56, 0.25, -38.0), Vector3(0.24, 0.50, 8.4), lesson_mgr, "RTOPlankOffSensor_L")
	_add_rto_plank_off_sensor(parent, origin + Vector3(-7.44, 0.25, -38.0), Vector3(0.24, 0.50, 8.4), lesson_mgr, "RTOPlankOffSensor_R")
	_place_prop(parent, load_model_cb, "props/rto_cone.glb", origin + Vector3(-9.2, 0.0, -44.0))
	_place_prop(parent, load_model_cb, "props/rto_cone.glb", origin + Vector3(-6.8, 0.0, -44.0))

	# Smooth forward connector lane from Balance Plank exit (-8, -43) -> Slope start (+8, -55) (zero backtracking!)
	_add_paint_strip(parent, Vector3(0.12, 0.02, 19.6), origin + Vector3(-1.3, 0.02, -49.5), Color(0.95, 0.95, 0.95), -53.0)
	_add_paint_strip(parent, Vector3(0.12, 0.02, 19.6), origin + Vector3(1.3, 0.02, -47.5), Color(0.95, 0.95, 0.95), -53.0)
	_add_direction_arrow(parent, origin + Vector3(-3.0, 0.022, -47.0), -53.0, Color(0.95, 0.85, 0.18))
	_add_direction_arrow(parent, origin + Vector3(3.0, 0.022, -50.8), -53.0, Color(0.95, 0.85, 0.18))
	_add_direction_arrow(parent, origin + Vector3(8.0, 0.022, -53.5), 0.0, Color(0.95, 0.85, 0.18))

	# 3. Slope Stop-and-Go Gradient (X = +8.0, Z = -55..-84) with Rollback Area3D Trigger
	_make_box_static(parent, "RTOSlopeUp", Vector3(4.5, 0.4, 12.0), origin + Vector3(8.0, 1.05, -60.9), Color(0.22, 0.23, 0.25), "", Vector3(11.5, 0.0, 0.0))
	_make_box_static(parent, "RTOSlopeTop", Vector3(4.5, 0.4, 5.5), origin + Vector3(8.0, 2.24, -69.5), Color(0.22, 0.23, 0.25))
	_make_box_static(parent, "RTOSlopeDown", Vector3(4.5, 0.4, 12.0), origin + Vector3(8.0, 1.05, -78.1), Color(0.22, 0.23, 0.25), "", Vector3(-11.5, 0.0, 0.0))

	# Mid-slope stop line painted at 11.5-deg pitch
	var stop_line := MeshInstance3D.new()
	stop_line.position = origin + Vector3(8.0, 1.24, -60.9)
	stop_line.rotation_degrees = Vector3(11.5, 0.0, 0.0)
	var stop_bm := BoxMesh.new()
	stop_bm.size = Vector3(4.2, 0.03, 0.45)
	var stop_mat := StandardMaterial3D.new()
	stop_mat.albedo_color = Color(0.95, 0.85, 0.12)
	stop_mat.roughness = 0.7
	stop_bm.material = stop_mat
	stop_line.mesh = stop_bm
	parent.add_child(stop_line)

	# Rollback Area3D Trigger on the ascending slope
	var rollback_area := SlopeRollbackDetector.new()
	rollback_area.name = "SlopeRollbackTrigger"
	rollback_area.lesson_mgr = lesson_mgr
	rollback_area.position = origin + Vector3(8.0, 1.90, -61.6)
	rollback_area.rotation_degrees = Vector3(11.5, 0.0, 0.0)
	var rb_col := CollisionShape3D.new()
	var rb_box := BoxShape3D.new()
	rb_box.size = Vector3(4.5, 2.2, 8.5)
	rb_col.shape = rb_box
	rollback_area.add_child(rb_col)
	parent.add_child(rollback_area)

	# 4. T-Junction Signal (Z = -85..-91)
	_add_paint_strip(parent, Vector3(4.2, 0.02, 0.40), origin + Vector3(8.0, 0.02, -85.5), Color(0.95, 0.95, 0.95))
	_add_paint_strip(parent, Vector3(32.0, 0.02, 0.14), origin + Vector3(6.0, 0.02, -87.0), Color(0.92, 0.92, 0.92))
	_add_paint_strip(parent, Vector3(32.0, 0.02, 0.14), origin + Vector3(6.0, 0.02, -91.5), Color(0.92, 0.92, 0.92))
	_place_prop(parent, load_model_cb, "props/traffic_signal.glb", origin + Vector3(5.2, 0.0, -89.8), 0.0)

	var cps: Array[Vector3] = [
		c1 + Vector3(radius, 0.4, 0.0),
		c2 + Vector3(-radius, 0.4, 0.0),
		origin + Vector3(-8.0, 0.4, -42.5),
		origin + Vector3(8.0, 2.75, -69.5),
		origin + Vector3(15.5, 0.4, -89.2),
	]
	var tz: Array[Dictionary] = [
		{"pos": origin + Vector3(8.0, 0.4, -87.0), "dir": "right", "checked": false},
	]
	return {
		"spawn": Transform3D(Basis.IDENTITY, origin + Vector3(0.0, 0.35, -3.5)),
		"checkpoints": cps,
		"turn_zones": tz,
	}


static func _add_rto_line_sensor(parent: Node3D, pos: Vector3, size: Vector3, lesson_mgr: LessonManager, rot_y_deg: float = 0.0) -> void:
	var area := Area3D.new()
	area.name = "RTOLineSensor_%d" % parent.get_child_count()
	area.position = pos
	area.rotation_degrees.y = rot_y_deg
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	area.add_child(col)
	if lesson_mgr != null:
		area.body_entered.connect(func(b: Node):
			if b is MotorcycleBody:
				lesson_mgr.notify_rto_line_touch()
		)
	parent.add_child(area)


static func _make_box_static(parent: Node3D, bname: String, size: Vector3, pos: Vector3, color: Color, group_tag: String = "", rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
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


static func _add_rto_plank_off_sensor(parent: Node3D, pos: Vector3, size: Vector3, lesson_mgr: LessonManager, sensor_name: String) -> void:
	var area := Area3D.new()
	area.name = sensor_name
	area.position = pos
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	area.add_child(col)
	if lesson_mgr != null:
		area.body_entered.connect(func(b: Node):
			if b is MotorcycleBody:
				if lesson_mgr.has_method("notify_rto_plank_off"):
					lesson_mgr.notify_rto_plank_off()
				else:
					lesson_mgr.notify_rto_line_touch()
		)
	parent.add_child(area)


static func _build_rto_perimeter_curbs(parent: Node3D, origin: Vector3) -> void:
	var curb_col := Color(0.72, 0.68, 0.62)
	var is_free_roam := (parent.name == "FreeRoamWorld")
	_make_box_static(parent, "RTOCurbEast", Vector3(0.5, 0.8, 110.0), origin + Vector3(25.75, 0.4, -45.0), curb_col, "world_obstacle")
	_make_box_static(parent, "RTOCurbNorth", Vector3(52.0, 0.8, 0.5), origin + Vector3(0.0, 0.4, -99.75), curb_col, "world_obstacle")
	_make_box_static(parent, "RTOCurbSouth", Vector3(52.0, 0.8, 0.5), origin + Vector3(0.0, 0.4, 9.75), curb_col, "world_obstacle")
	if not is_free_roam:
		_make_box_static(parent, "RTOCurbWest", Vector3(0.5, 0.8, 110.0), origin + Vector3(-25.75, 0.4, -45.0), curb_col, "world_obstacle")

	# T2: invisible layer-3 low-friction barrier (traffic/camera ignore layer 3)
	var pm := PhysicsMaterial.new()
	pm.friction = 0.02
	pm.bounce = 0.0
	var sb := StaticBody3D.new()
	sb.name = "RTORoadBarriers"
	sb.collision_layer = 4
	sb.collision_mask = 0
	sb.physics_material_override = pm
	sb.add_to_group("road_barrier")
	var walls: Array = [
		[Vector3(0.36, 1.5, 110.8), origin + Vector3(25.75, 0.75, -45.0)],
		[Vector3(52.8, 1.5, 0.36), origin + Vector3(0.0, 0.75, -99.75)],
		[Vector3(52.8, 1.5, 0.36), origin + Vector3(0.0, 0.75, 9.75)],
	]
	if not is_free_roam:
		walls.append([Vector3(0.36, 1.5, 110.8), origin + Vector3(-25.75, 0.75, -45.0)])
	for w: Array in walls:
		var col := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = w[0] as Vector3
		col.shape = bx
		col.position = w[1] as Vector3
		sb.add_child(col)
	parent.add_child(sb)


static func _add_direction_arrow(parent: Node3D, pos: Vector3, rot_y_deg: float, color: Color) -> void:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation_degrees.y = rot_y_deg
	_add_paint_strip(holder, Vector3(0.14, 0.02, 0.72), Vector3(-0.22, 0.0, 0.14), color, -38.0)
	_add_paint_strip(holder, Vector3(0.14, 0.02, 0.72), Vector3(0.22, 0.0, 0.14), color, 38.0)
	parent.add_child(holder)


static func _place_prop(parent: Node3D, load_model_cb: Callable, rel: String, pos: Vector3, rot_y_deg: float = 0.0) -> Node3D:
	var ps: PackedScene = null
	if load_model_cb.is_valid():
		ps = load_model_cb.call(rel) as PackedScene
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation_degrees.y = rot_y_deg
	if ps != null:
		var inst := ps.instantiate()
		holder.add_child(inst)
	if rel == "props/rto_cone.glb" or rel == "props/rto_sensor_pole.glb":
		var sb := StaticBody3D.new()
		sb.add_to_group("world_obstacle")
		var col := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		if rel == "props/rto_cone.glb":
			sb.name = "RTOConeObstacle"
			cyl.radius = 0.16
			cyl.height = 0.54
			col.position = Vector3(0.0, 0.27, 0.0)
		else:
			sb.name = "RTOSensorPoleObstacle"
			cyl.radius = 0.10
			cyl.height = 2.45
			col.position = Vector3(0.0, 1.225, 0.0)
		col.shape = cyl
		sb.add_child(col)
		holder.add_child(sb)
	parent.add_child(holder)
	return holder
