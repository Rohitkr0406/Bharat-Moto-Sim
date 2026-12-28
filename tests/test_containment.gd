extends SceneTree

## T2 containment test: flood-fills from spawn on a 0.5m grid using Jolt physics
## shape queries (mask = 4, layer 3 "road_barrier") with bike-sized geometry.
## FAILS if any reachable cell exits the drivable area by > 0.5m.

const STEP := 0.5
const BIKE_HALF := 0.23 # matches MotorcycleBody width 0.46m

func _init() -> void:
	call_deferred("_run")


func _wait_phys(n: int) -> void:
	for _i: int in range(n):
		await physics_frame


func _cell_blocked(space: PhysicsDirectSpaceState3D, p2: Vector2, y: float, shape: Shape3D, params: PhysicsShapeQueryParameters3D) -> bool:
	params.shape = shape
	params.transform = Transform3D(Basis.IDENTITY, Vector3(p2.x, y, p2.y))
	params.collision_mask = 4
	return not space.intersect_shape(params, 1).is_empty()


func _flood_check(
	label: String,
	spawn2: Vector2,
	y: float,
	space: PhysicsDirectSpaceState3D,
	max_cells: int,
	outside_fn: Callable,
	rect_limit: Rect2
) -> bool:
	var shape := CylinderShape3D.new()
	shape.radius = BIKE_HALF
	shape.height = 0.85
	var params := PhysicsShapeQueryParameters3D.new()
	params.collide_with_areas = false
	params.collide_with_bodies = true
	params.collision_mask = 4

	var s_cell := Vector2i(int(round(spawn2.x / STEP)), int(round(spawn2.y / STEP)))
	var s_pt := Vector2(s_cell.x * STEP, s_cell.y * STEP)
	if _cell_blocked(space, s_pt, y, shape, params):
		print("[CONTAINMENT] FAIL ", label, ": spawn is blocked by layer-3 barrier at ", s_pt)
		return false
	if float(outside_fn.call(s_pt)) > 0.5:
		print("[CONTAINMENT] FAIL ", label, ": spawn is outside drivable area at ", s_pt, " dist=", outside_fn.call(s_pt))
		return false

	var visited: Dictionary = {s_cell: true}
	var queue: Array[Vector2i] = [s_cell]
	var head := 0
	var leaks: Array[String] = []
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while head < queue.size() and visited.size() < max_cells:
		var c := queue[head]
		head += 1
		var p := Vector2(c.x * STEP, c.y * STEP)
		for d: Vector2i in dirs:
			var nc := c + d
			if visited.has(nc):
				continue
			var np := Vector2(nc.x * STEP, nc.y * STEP)
			if not rect_limit.has_point(np):
				leaks.append("(rect_exit %.1f, %.1f)" % [np.x, np.y])
				if leaks.size() >= 10:
					break
				continue
			var mid := (p + np) * 0.5
			if _cell_blocked(space, mid, y, shape, params) or _cell_blocked(space, np, y, shape, params):
				continue
			visited[nc] = true
			var od: float = float(outside_fn.call(np))
			if od > 0.5:
				leaks.append("(%.1f, %.1f d=%.2fm)" % [np.x, np.y, od])
				if leaks.size() >= 10:
					break
			queue.append(nc)
		if leaks.size() >= 10:
			break

	if not leaks.is_empty():
		print("[CONTAINMENT] FAIL ", label, ": ", leaks.size(), " leak(s) after ", visited.size(), " cells -> ", ", ".join(leaks))
		return false
	print("[CONTAINMENT] PASS ", label, ": visited=", visited.size(), " cells, leaks=0")
	return true


func _run() -> void:
	var all_ok := true

	# 0. Verify MotorcycleBody mask & gentle barrier slide contract (no crash/fault)
	var bike := MotorcycleBody.new()
	root.add_child(bike)
	await _wait_phys(2)
	if (bike.collision_mask & 4) == 0:
		print("[CONTAINMENT] FAIL MotorcycleBody collision_mask missing layer 3 (4): ", bike.collision_mask)
		all_ok = false
	var fake_bar := StaticBody3D.new()
	fake_bar.add_to_group("road_barrier")
	bike.speed_kmh = 40.0
	bike._on_body_entered(fake_bar)
	if bike.has_crashed:
		print("[CONTAINMENT] FAIL road_barrier triggered has_crashed!")
		all_ok = false
	fake_bar.free()
	bike.queue_free()
	await _wait_phys(2)

	# 1. DaldaliGali (standalone)
	var patna_holder := Node3D.new()
	root.add_child(patna_holder)
	var p_res: Dictionary = PatnaMapBuilder.build(patna_holder, Vector3.ZERO, Callable(), null, null, false)
	await _wait_phys(4)
	var patna_root := patna_holder.get_node("PatnaDaldaliWorld")
	var drivable: PatnaDrivable = patna_root.get_meta("patna_drivable") as PatnaDrivable
	var p_spawn: Vector3 = (p_res["spawn"] as Transform3D).origin
	var space := patna_holder.get_world_3d().direct_space_state
	var ok_p := _flood_check(
		"DaldaliGali",
		Vector2(p_spawn.x, p_spawn.z),
		0.75,
		space,
		350000,
		func(pt: Vector2) -> float: return drivable.distance_to_drivable(pt),
		drivable.road_bounds.grow(20.0)
	)
	all_ok = all_ok and ok_p
	patna_holder.queue_free()
	await _wait_phys(3)

	# 2. TrainingYard (standalone)
	var ty_holder := Node3D.new()
	root.add_child(ty_holder)
	var ty_res: Dictionary = TrainingYardBuilder.build(ty_holder, Vector3.ZERO, Callable())
	await _wait_phys(3)
	var ty_sp: Vector3 = (ty_res["spawn"] as Transform3D).origin
	var ty_rect := Rect2(-54.8, -124.8, 109.6, 139.6)
	var ok_ty := _flood_check(
		"TrainingYard",
		Vector2(ty_sp.x, ty_sp.z),
		0.75,
		ty_holder.get_world_3d().direct_space_state,
		120000,
		func(pt: Vector2) -> float:
			var dx := maxf(maxf(ty_rect.position.x - pt.x, pt.x - ty_rect.end.x), 0.0)
			var dy := maxf(maxf(ty_rect.position.y - pt.y, pt.y - ty_rect.end.y), 0.0)
			return sqrt(dx * dx + dy * dy),
		ty_rect.grow(10.0)
	)
	all_ok = all_ok and ok_ty
	ty_holder.queue_free()
	await _wait_phys(3)

	# 3. RTOTrack (standalone)
	var rto_holder := Node3D.new()
	root.add_child(rto_holder)
	var rto_res: Dictionary = RTOTrackBuilder.build(rto_holder, Vector3.ZERO, Callable())
	await _wait_phys(3)
	var rto_sp: Vector3 = (rto_res["spawn"] as Transform3D).origin
	var rto_rect := Rect2(-25.8, -99.8, 51.6, 109.6)
	var ok_rto := _flood_check(
		"RTOTrack",
		Vector2(rto_sp.x, rto_sp.z),
		0.75,
		rto_holder.get_world_3d().direct_space_state,
		50000,
		func(pt: Vector2) -> float:
			var dx := maxf(maxf(rto_rect.position.x - pt.x, pt.x - rto_rect.end.x), 0.0)
			var dy := maxf(maxf(rto_rect.position.y - pt.y, pt.y - rto_rect.end.y), 0.0)
			return sqrt(dx * dx + dy * dy),
		rto_rect.grow(10.0)
	)
	all_ok = all_ok and ok_rto
	rto_holder.queue_free()
	await _wait_phys(3)

	# 4. CityArterial (standalone)
	var city_holder := Node3D.new()
	root.add_child(city_holder)
	var city_res: Dictionary = CityAndHighwayBuilder.build_city(city_holder, Vector3.ZERO, Callable(), null, null, null, true)
	await _wait_phys(3)
	var c_sp: Vector3 = (city_res["spawn"] as Transform3D).origin
	var ok_city := _flood_check(
		"CityArterial",
		Vector2(c_sp.x, c_sp.z),
		0.75,
		city_holder.get_world_3d().direct_space_state,
		50000,
		func(pt: Vector2) -> float:
			var in_main := absf(pt.x) <= 6.2 and pt.y >= -269.4 and pt.y <= 9.4
			var in_c1 := absf(pt.x) <= 32.2 and absf(pt.y + 90.0) <= 6.2
			var in_c2 := absf(pt.x) <= 32.2 and absf(pt.y + 195.0) <= 6.2
			return 0.0 if (in_main or in_c1 or in_c2) else 1.0,
		Rect2(-40.0, -280.0, 80.0, 300.0)
	)
	all_ok = all_ok and ok_city
	city_holder.queue_free()
	await _wait_phys(3)

	# 5. IndianHighway (standalone)
	var hw_holder := Node3D.new()
	root.add_child(hw_holder)
	var hw_res: Dictionary = CityAndHighwayBuilder.build_highway(hw_holder, Vector3.ZERO, Callable(), null, null, true)
	await _wait_phys(3)
	var h_sp: Vector3 = (hw_res["spawn"] as Transform3D).origin
	var ok_hw := _flood_check(
		"IndianHighway",
		Vector2(h_sp.x, h_sp.z),
		0.75,
		hw_holder.get_world_3d().direct_space_state,
		100000,
		func(pt: Vector2) -> float:
			var dx := maxf(absf(pt.x) - 12.6, 0.0)
			var dy := maxf(maxf(-509.4 - pt.y, pt.y - 9.4), 0.0)
			return sqrt(dx * dx + dy * dy),
		Rect2(-20.0, -520.0, 40.0, 540.0)
	)
	all_ok = all_ok and ok_hw
	hw_holder.queue_free()
	await _wait_phys(3)

	# 6. MarineDrive (verify road_barrier body exists, layer 4, spawn clear, lateral rays hit barrier)
	var md_holder := Node3D.new()
	root.add_child(md_holder)
	var md_res: Dictionary = MarineDriveBuilder.build(md_holder, Vector3.ZERO, Callable(), null, null, false)
	await _wait_phys(4)
	var md_bar := md_holder.find_child("MarineDriveRoadBarriers", true, false) as StaticBody3D
	if md_bar == null or md_bar.collision_layer != 4 or not md_bar.is_in_group("road_barrier"):
		print("[CONTAINMENT] FAIL MarineDriveRoadBarriers missing or wrong layer/group!")
		all_ok = false
	else:
		var md_xf: Transform3D = md_res["spawn"] as Transform3D
		var md_sp: Vector3 = md_xf.origin
		var md_right := Vector3(md_xf.basis.x.x, 0.0, md_xf.basis.x.z).normalized()
		var md_space := md_holder.get_world_3d().direct_space_state
		var hit_l := md_space.intersect_ray(PhysicsRayQueryParameters3D.create(md_sp + Vector3(0, 0.5, 0), md_sp - md_right * 35.0 + Vector3(0, 0.5, 0), 4))
		var hit_r := md_space.intersect_ray(PhysicsRayQueryParameters3D.create(md_sp + Vector3(0, 0.5, 0), md_sp + md_right * 35.0 + Vector3(0, 0.5, 0), 4))
		if hit_l.is_empty() or hit_r.is_empty():
			print("[CONTAINMENT] FAIL MarineDrive lateral ray missed layer-3 barrier at spawn! L=", not hit_l.is_empty(), " R=", not hit_r.is_empty())
			all_ok = false
		else:
			print("[CONTAINMENT] PASS MarineDrive: shapes=", md_bar.get_child_count(), " L_hit=", hit_l["position"], " R_hit=", hit_r["position"])
	md_holder.queue_free()
	await _wait_phys(2)

	print("[TEST CONTAINMENT] ", "PASS" if all_ok else "FAIL")
	quit(0 if all_ok else 1)
