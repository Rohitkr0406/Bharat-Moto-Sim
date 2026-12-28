extends SceneTree

## Plan 0.1 connectivity test:
## Verifies that on every PatnaRoadGraph edge, EACH carriageway half (left & right)
## is drivable end to end without hitting static obstacles (layer 1 walls/curbs/medians/
## buildings) or layer-3 road barriers (mask = 4). Golambar central islands are excluded.
## Also tests FreeRoamWorld's CityArterial -> DaldaliGali -> Exhibition Rd west entry
## connector end to end on both halves (north & south carriageways).

const BIKE_HALF := 0.23 # matches MotorcycleBody width 0.46m
const PROBE_Y := 0.75   # height 0.85 -> bottom 0.325m (clears road & speed breakers)
const PROBE_H := 0.85
const SAMPLE_STEP := 1.0
const OBSTACLE_MASK := 1 | 4 # layer 1 static world obstacles + layer 3 road barriers


func _init() -> void:
	call_deferred("_run")


func _wait_phys(n: int) -> void:
	for _i: int in range(n):
		await physics_frame


var _prop_hits: int = 0


func _hit_summary(space: PhysicsDirectSpaceState3D, p2: Vector2, shape: Shape3D, params: PhysicsShapeQueryParameters3D) -> String:
	params.shape = shape
	params.transform = Transform3D(Basis.IDENTITY, Vector3(p2.x, PROBE_Y, p2.y))
	params.collision_mask = OBSTACLE_MASK
	var hits := space.intersect_shape(params, 4)
	if hits.is_empty():
		return ""
	for h: Dictionary in hits:
		var col: Object = h.get("collider")
		if col is Node:
			var nm := (col as Node).name
			# Count roadside clutter props (parked scooters / vegetable thelas) separately from structural road blockers
			if nm == "PatnaObstacleProp":
				_prop_hits += 1
				continue
			if nm.begins_with("GaliHazard") or nm.begins_with("PatnaDeco"):
				continue
			return "%s(layer=%d)" % [nm, (col as CollisionObject3D).collision_layer if col is CollisionObject3D else -1]
		return "unknown"
	return ""


func _check_lane_segment(
	space: PhysicsDirectSpaceState3D,
	shape: Shape3D,
	params: PhysicsShapeQueryParameters3D,
	label: String,
	a: Vector2,
	b: Vector2,
	offset_right: float
) -> String:
	var ab := b - a
	var length := ab.length()
	if length < 0.5:
		return ""
	var dir := ab / length
	var right := Vector2(-dir.y, dir.x)
	var steps := maxi(int(ceil(length / SAMPLE_STEP)), 1)
	for i: int in range(steps + 1):
		var t := float(i) / float(steps)
		var p := a.lerp(b, t) + right * offset_right
		var hit := _hit_summary(space, p, shape, params)
		if not hit.is_empty():
			return "%s blocked at (%.1f, %.1f) t=%.2f by %s" % [label, p.x, p.y, t, hit]
	return ""


func _check_all_edges(
	space: PhysicsDirectSpaceState3D,
	origin2: Vector2,
	label_prefix: String
) -> Array[String]:
	var fails: Array[String] = []
	var shape := CylinderShape3D.new()
	shape.radius = BIKE_HALF
	shape.height = PROBE_H
	var params := PhysicsShapeQueryParameters3D.new()
	params.collide_with_areas = false
	params.collide_with_bodies = true

	for e: Dictionary in PatnaRoadGraph.EDGES:
		var fn := str(e["from"])
		var tn := str(e["to"])
		var a := origin2 + PatnaRoadGraph.get_node_pos(fn)
		var b := origin2 + PatnaRoadGraph.get_node_pos(tn)
		var ab := b - a
		var length := ab.length()
		if length < 2.0:
			continue
		var dir := ab / length
		var w := float(e["width"])
		var hw := w * 0.5
		var is_divided := bool(e.get("divided", false))
		var from_rb := str(PatnaRoadGraph.NODES[fn].get("kind", "")) == "roundabout"
		var to_rb := str(PatnaRoadGraph.NODES[tn].get("kind", "")) == "roundabout"
		var m_start := float(PatnaRoadGraph.NODES[fn].get("radius", 20.0)) + 0.5 if from_rb else minf(hw + 1.0, length * 0.25)
		var m_end := float(PatnaRoadGraph.NODES[tn].get("radius", 20.0)) + 0.5 if to_rb else minf(hw + 1.0, length * 0.25)
		if length <= m_start + m_end + 1.5:
			continue

		var pa := a + dir * m_start
		var pb := b - dir * m_end
		# Median half-width is 0.375m on divided roads; stay cleanly inside each carriageway half
		var lane_off := (0.375 + (hw - 0.375) * 0.5) if is_divided else (hw * 0.45)

		for side: Array in [["L", -lane_off], ["R", lane_off]]:
			var lbl := "%s %s (%s->%s)[%s]" % [label_prefix, str(e["name"]), fn, tn, str(side[0])]
			var err := _check_lane_segment(space, shape, params, lbl, pa, pb, float(side[1]))
			if not err.is_empty():
				fails.append(err)
	return fails


func _check_west_entry_connector(space: PhysicsDirectSpaceState3D, origin2: Vector2) -> Array[String]:
	var fails: Array[String] = []
	var shape := CylinderShape3D.new()
	shape.radius = BIKE_HALF
	shape.height = PROBE_H
	var params := PhysicsShapeQueryParameters3D.new()
	params.collide_with_areas = false
	params.collide_with_bodies = true

	# World X=10..120 (bridge) into Patna local (-520, 100) -> ex_mid (-432, 92)
	var bridge_a := Vector2(10.0, -240.0)
	var bridge_b := origin2 + Vector2(-520.0, 100.0)
	var entry_b := origin2 + Vector2(-432.0, 92.0)

	# Check both north and south carriageways across bridge AND into Exhibition Rd center (full width +-5.6m)
	for lane_off: float in [-5.6, -3.2, 0.0, 3.2, 5.6]:
		var err1 := _check_lane_segment(space, shape, params, "FreeRoam Bridge[off=%.1f]" % lane_off, bridge_a, bridge_b, lane_off)
		if not err1.is_empty():
			fails.append(err1)
		var err2 := _check_lane_segment(space, shape, params, "FreeRoam WestEntry[off=%.1f]" % lane_off, bridge_b, entry_b, lane_off)
		if not err2.is_empty():
			fails.append(err2)

	# Also sweep north/south along Exhibition Rd past the west entry mouth (west & east carriageways)
	var ex_n := origin2 + Vector2(-404.0, -22.0) # ex_kabari
	var ex_m := origin2 + Vector2(-432.0, 92.0)  # ex_mid
	var ex_s := origin2 + Vector2(-458.0, 212.0) # ex_south
	var ex_s_stop := ex_m.lerp(ex_s, 0.80)
	for side: Array in [["W", -3.4], ["E", 3.4]]:
		var err_a := _check_lane_segment(space, shape, params, "FreeRoam ExRd_kab_mid[%s]" % str(side[0]), ex_n, ex_m, float(side[1]))
		if not err_a.is_empty():
			fails.append(err_a)
		var err_b := _check_lane_segment(space, shape, params, "FreeRoam ExRd_mid_s[%s]" % str(side[0]), ex_m, ex_s_stop, float(side[1]))
		if not err_b.is_empty():
			fails.append(err_b)

	return fails


func _check_west_corridor_containment(fr_root: Node3D, space: PhysicsDirectSpaceState3D, d_origin2: Vector2) -> Array[String]:
	var fails: Array[String] = []
	for legacy_name: String in ["PatnaEntryCurbN", "PatnaEntryCurbS", "FreeRoamCityDaldaliCurbN", "FreeRoamCityDaldaliCurbS"]:
		if fr_root.find_child(legacy_name, true, false) != null:
			fails.append("Legacy curb node still exists: " + legacy_name)

	var patna_root := fr_root.get_node_or_null("DaldaliGaliBranch") as Node3D
	var drivable: PatnaDrivable = patna_root.get_meta("patna_drivable") as PatnaDrivable if patna_root != null else null
	if drivable == null:
		fails.append("Missing patna_drivable metadata on DaldaliGaliBranch")
		return fails

	# Flood-fill on 0.5m grid across the bridge + west entry corridor (layer 3 barriers only)
	var step := 0.5
	var shape := CylinderShape3D.new()
	shape.radius = BIKE_HALF
	shape.height = PROBE_H
	var params := PhysicsShapeQueryParameters3D.new()
	params.collide_with_areas = false
	params.collide_with_bodies = true
	params.collision_mask = 4

	var bridge_end_x := d_origin2.x + PatnaDrivable.WEST_ENTRY_A.x
	var bridge_cz := d_origin2.y + PatnaDrivable.WEST_ENTRY_A.y
	var bridge_hw := PatnaDrivable.WEST_ENTRY_HALF_W
	var start_w := Vector2(bridge_end_x - 20.0, bridge_cz)
	var sc := Vector2i(int(round(start_w.x / step)), int(round(start_w.y / step)))
	var visited: Dictionary = {sc: true}
	var queue: Array[Vector2i] = [sc]
	var head := 0
	var box_w := Rect2(bridge_end_x - 40.0, bridge_cz - 30.0, 140.0, 60.0)
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while head < queue.size() and visited.size() < 40000:
		var c := queue[head]
		head += 1
		var pw := Vector2(c.x * step, c.y * step)
		for d: Vector2i in dirs:
			var nc := c + d
			if visited.has(nc):
				continue
			var npw := Vector2(nc.x * step, nc.y * step)
			if not box_w.has_point(npw):
				continue
			var mid := (pw + npw) * 0.5
			params.shape = shape
			params.transform = Transform3D(Basis.IDENTITY, Vector3(mid.x, PROBE_Y, mid.y))
			if not space.intersect_shape(params, 1).is_empty():
				continue
			params.transform = Transform3D(Basis.IDENTITY, Vector3(npw.x, PROBE_Y, npw.y))
			if not space.intersect_shape(params, 1).is_empty():
				continue
			visited[nc] = true
			var on_bridge := (npw.x >= 5.8 and npw.x <= bridge_end_x + 0.5 and absf(npw.y - bridge_cz) <= bridge_hw + 0.5)
			var local_p := npw - d_origin2
			var on_patna := (drivable.distance_to_drivable(local_p) <= 0.5)
			if not on_bridge and not on_patna:
				fails.append("West entry corridor barrier leak at world (%.1f, %.1f) local (%.1f, %.1f)" % [npw.x, npw.y, local_p.x, local_p.y])
				if fails.size() >= 6:
					return fails
			queue.append(nc)
	print("[CONNECTIVITY] West corridor flood-fill checked ", visited.size(), " cells, leaks=", fails.size())
	return fails


func _run() -> void:
	var all_ok := true

	# 1. Standalone DaldaliGali
	var p_holder := Node3D.new()
	root.add_child(p_holder)
	PatnaMapBuilder.build(p_holder, Vector3.ZERO, Callable(), null, null, false)
	await _wait_phys(4)
	_prop_hits = 0
	var p_fails := _check_all_edges(p_holder.get_world_3d().direct_space_state, Vector2.ZERO, "Standalone")
	print("[CONNECTIVITY] INFO Standalone roadside PatnaObstacleProp lane-probe hits=", _prop_hits)
	if not p_fails.is_empty():
		print("[CONNECTIVITY] FAIL Standalone (", p_fails.size(), "):")
		for f: String in p_fails:
			print("  - ", f)
		all_ok = false
	else:
		print("[CONNECTIVITY] PASS Standalone: all ", PatnaRoadGraph.EDGES.size(), " edges x 2 halves clear")
	p_holder.queue_free()
	await _wait_phys(3)

	# 2. FreeRoamWorld (includes CityArterial -> DaldaliGali west entry connector)
	var fr_holder := Node3D.new()
	root.add_child(fr_holder)
	var wb := WorldBuilder.new()
	fr_holder.add_child(wb)
	var fr_res: Dictionary = wb.build_world("FreeRoamWorld", null, null, null, "DaldaliGali")
	var fr_root: Node3D = fr_res["root"] as Node3D
	fr_holder.add_child(fr_root)
	await _wait_phys(5)
	var d_origin2 := Vector2(WorldBuilder.FREE_ROAM_DALDALI_ORIGIN.x, WorldBuilder.FREE_ROAM_DALDALI_ORIGIN.z)
	var fr_space := fr_holder.get_world_3d().direct_space_state
	_prop_hits = 0
	var fr_edge_fails := _check_all_edges(fr_space, d_origin2, "FreeRoam")
	var fr_conn_fails := _check_west_entry_connector(fr_space, d_origin2)
	var fr_leak_fails := _check_west_corridor_containment(fr_root, fr_space, d_origin2)
	print("[CONNECTIVITY] INFO FreeRoam roadside PatnaObstacleProp lane-probe hits=", _prop_hits)
	var fr_fails := fr_edge_fails + fr_conn_fails + fr_leak_fails
	if not fr_fails.is_empty():
		print("[CONNECTIVITY] FAIL FreeRoamWorld (", fr_fails.size(), "):")
		for f: String in fr_fails:
			print("  - ", f)
		all_ok = false
	else:
		print("[CONNECTIVITY] PASS FreeRoamWorld: all ", PatnaRoadGraph.EDGES.size(), " edges x 2 halves + west entry connector + corridor containment clear")
	fr_holder.queue_free()
	await _wait_phys(3)

	print("[TEST CONNECTIVITY] ", "PASS" if all_ok else "FAIL")
	quit(0 if all_ok else 1)
