extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	print("[TEST] MarineDriveRoadGraph integrity check...")
	if not MarineDriveRoadGraph.is_strongly_connected():
		printerr("MarineDriveRoadGraph is NOT strongly connected!")
		quit(1); return
	if MarineDriveRoadGraph.UTURN_NODES.size() < 5:
		printerr("Expected >= 5 U-turn cut nodes!")
		quit(1); return
	var anchors := MarineDriveRoadGraph.get_future_connector_anchors()
	if not anchors.has("collectorate_gm_link") or not anchors.has("atal_shivpuri_loop"):
		printerr("Missing reserved future Gandhi Maidan connector anchors!")
		quit(1); return

	for e: Dictionary in MarineDriveRoadGraph.EDGES:
		var a := str(e["from"]); var b := str(e["to"])
		if not MarineDriveRoadGraph.NODES.has(a) or not MarineDriveRoadGraph.NODES.has(b):
			printerr("Missing node in edge: %s->%s" % [a, b])
			quit(1); return
		if MarineDriveRoadGraph.get_node_pos(a).distance_to(MarineDriveRoadGraph.get_node_pos(b)) < 10.0:
			printerr("Edge too short: %s->%s" % [a, b])
			quit(1); return

	var wb := WorldBuilder.new(); root.add_child(wb)
	var bike := MotorcycleBody.new(); bike.config = BikeConfig.new(); root.add_child(bike)
	var td := TrafficDirector.new(); td.bike_body = bike; root.add_child(td)
	var lm := LessonManager.new(); root.add_child(lm)

	var built := wb.build_world("FreeRoamWorld", bike, td, lm, "MarineDrive")
	var wr: Node3D = built["root"]; root.add_child(wr)
	var sp: Transform3D = built["spawn"]
	var z := WorldBuilder.get_zone_for_position(sp.origin)
	if z != "MarineDrive":
		printerr("Expected MarineDrive zone at spawn, got: " + z)
		quit(1); return

	var bad: Array[String] = []
	_check_cull(wr, bad)
	if not bad.is_empty():
		printerr("Culled MarineDrive markings/structures: " + str(bad))
		quit(1); return

	var intrusions := _check_circle_and_road_intrusions(wr)
	if not intrusions.is_empty():
		printerr("Phase 0.5 intrusion check FAILED (%d violations):" % intrusions.size())
		for i: int in range(mini(intrusions.size(), 25)):
			printerr("  - " + intrusions[i])
		quit(1); return

	print("[PASS] MarineDriveRoadGraph (%d nodes, %d edges, %d U-turns, 2 Gandhi Maidan anchors) + MarineDriveBuilder + circle clearance verified!" % [
		MarineDriveRoadGraph.NODES.size(),
		MarineDriveRoadGraph.EDGES.size(),
		MarineDriveRoadGraph.UTURN_NODES.size(),
	])
	quit(0)


func _check_circle_and_road_intrusions(world_root: Node3D) -> Array[String]:
	var violations: Array[String] = []
	var md_branch := world_root.find_child("MarineDriveBranch", true, false) as Node3D
	if md_branch == null:
		md_branch = world_root.find_child("MarineDriveWorld", true, false) as Node3D
	if md_branch == null:
		return ["Missing MarineDriveBranch/MarineDriveWorld node!"]

	var circles: Array[Dictionary] = []
	for nid: String in MarineDriveRoadGraph.NODES.keys():
		var nd: Dictionary = MarineDriveRoadGraph.NODES[nid]
		var kind := str(nd.get("kind", ""))
		if kind == "roundabout" or kind == "loop":
			var np3 := MarineDriveRoadGraph.get_node_pos3(nid)
			circles.append({"id": nid, "c2": Vector2(np3.x, np3.z), "y": np3.y, "r_out": float(nd.get("radius", 24.0)), "kind": kind})
		elif kind == "uturn" or nid in MarineDriveRoadGraph.UTURN_NODES:
			var up3 := MarineDriveRoadGraph.get_node_pos3(nid)
			circles.append({"id": nid, "c2": Vector2(up3.x, up3.z), "y": up3.y, "r_out": 12.2, "kind": "uturn"})

	var mm_specs: Array[Dictionary] = [
		{"name": "MarineDriveBlueRailingsMM", "y_tol": 2.6, "skip_wide": 0.0, "sample_sides": false},
		{"name": "MarineDriveYellowRailingsMM", "y_tol": 2.6, "skip_wide": 0.0, "sample_sides": false},
		{"name": "MarineDriveConcreteMM", "y_tol": 2.6, "skip_wide": 4.0, "sample_sides": false},
		{"name": "MarineDriveNoisePanelsMM", "y_tol": 3.5, "skip_wide": 0.0, "sample_sides": false},
		{"name": "MarineDriveMedianFenceMM", "y_tol": 2.6, "skip_wide": 0.0, "sample_sides": false},
		{"name": "MarineDriveJPSetuTrussMM", "y_tol": 11.0, "skip_wide": 0.0, "sample_sides": false},
		{"name": "MarineDriveJPSetuRailDeckMM", "y_tol": 5.0, "skip_wide": 0.0, "sample_sides": true},
	]

	var checked_barriers := 0
	var checked_buildings := 0
	var checked_props := 0
	for spec: Dictionary in mm_specs:
		var mmi := md_branch.find_child(str(spec["name"]), true, false) as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null:
			continue
		var mm := mmi.multimesh
		var y_tol: float = float(spec["y_tol"])
		var skip_wide: float = float(spec["skip_wide"])
		var sample_sides: bool = bool(spec["sample_sides"])
		var x_offs: Array[float] = [0.0]
		if sample_sides:
			x_offs = [-0.48, 0.0, 0.48]
		var xforms := _get_mm_xforms(mmi)
		for idx: int in range(xforms.size()):
			var t: Transform3D = xforms[idx]
			var width_x := t.basis.x.length()
			if skip_wide > 0.0 and width_x > skip_wide:
				continue # underside box-girder beam (not a parapet/kerb/barrier)
			checked_barriers += 1
			var len_z := t.basis.z.length()
			var steps_z := maxi(int(ceil(len_z / 1.5)), 2)
			var hit_msg := ""
			for sz_i: int in range(steps_z + 1):
				var lz := lerpf(-0.49, 0.49, float(sz_i) / float(steps_z))
				for lx: float in x_offs:
					var wp := t * Vector3(lx, 0.0, lz)
					var wp2 := Vector2(wp.x, wp.z)
					for circ: Dictionary in circles:
						if absf(wp.y - float(circ["y"])) > y_tol:
							continue
						var r_lim: float = float(circ["r_out"]) - (0.35 if str(circ["kind"]) == "uturn" else 0.15)
						if wp2.distance_to(circ["c2"] as Vector2) < r_lim:
							hit_msg = "%s[%d] intrudes into %s (d=%.2f < %.2f, y=%.2f)" % [
								str(spec["name"]), idx, str(circ["id"]), wp2.distance_to(circ["c2"] as Vector2), r_lim, wp.y
							]
							break
					if not hit_msg.is_empty():
						break
				if not hit_msg.is_empty():
					break
			if not hit_msg.is_empty():
				violations.append(hit_msg)

	# Ensure ZERO buildings overlap any circle or road segment (including slip ramps & service roads!)
	var bldg_mm := md_branch.find_child("MarineDriveBuildingsMM", true, false) as MultiMeshInstance3D
	if bldg_mm != null and bldg_mm.multimesh != null:
		var bxforms := _get_mm_xforms(bldg_mm)
		for idx: int in range(bxforms.size()):
			var t: Transform3D = bxforms[idx]
			checked_buildings += 1
			var corners := [Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5), Vector3.ZERO]
			var bad_b := ""
			for c: Vector3 in corners:
				var wp := t * c
				var wp2 := Vector2(wp.x, wp.z)
				for e: Dictionary in MarineDriveRoadGraph.EDGES:
					var a := MarineDriveRoadGraph.get_node_pos(str(e["from"]))
					var b := MarineDriveRoadGraph.get_node_pos(str(e["to"]))
					var ab := b - a
					var tt := clampf((wp2 - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
					var d := wp2.distance_to(a + ab * tt)
					if d < float(e["width"]) * 0.5 + 0.5:
						bad_b = "Building[%d] overlaps edge %s (d=%.2f < hw=%.2f)" % [idx, str(e["name"]), d, float(e["width"]) * 0.5]
						break
				if not bad_b.is_empty():
					break
			if not bad_b.is_empty():
				violations.append(bad_b)

	# Ensure ZERO trees or food stalls sit inside any circle's drivable ring
	for prop_name: String in ["MarineDriveTreeTrunksMM", "MarineDriveFoodStallsMM"]:
		var pm := md_branch.find_child(prop_name, true, false) as MultiMeshInstance3D
		if pm == null or pm.multimesh == null:
			continue
		var pxforms := _get_mm_xforms(pm)
		for idx: int in range(pxforms.size()):
			var wp: Vector3 = pxforms[idx].origin
			checked_props += 1
			var wp2 := Vector2(wp.x, wp.z)
			for circ: Dictionary in circles:
				if absf(wp.y - float(circ["y"])) > 6.0:
					continue
				if wp2.distance_to(circ["c2"] as Vector2) < float(circ["r_out"]) + 0.4:
					violations.append("%s[%d] inside %s (d=%.2f < %.2f)" % [
						prop_name, idx, str(circ["id"]), wp2.distance_to(circ["c2"] as Vector2), float(circ["r_out"]) + 0.4
					])
					break

	print("  [OK] Circle/road intrusion check scanned %d circles, %d barrier/truss/rail members, %d buildings, %d trees/stalls -> %d violations" % [
		circles.size(), checked_barriers, checked_buildings, checked_props, violations.size()
	])
	return violations

func _get_mm_xforms(mmi: MultiMeshInstance3D) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	if mmi.has_meta("source_xforms"):
		# Binary scene export can strip the outer array type. Check every transform.
		for transform: Transform3D in mmi.get_meta("source_xforms"):
			out.append(transform)
		return out
	for i: int in range(mmi.multimesh.instance_count):
		out.append(mmi.multimesh.get_instance_transform(i))
	return out


func _check_cull(n: Node, bad: Array[String]) -> void:
	if n is GeometryInstance3D and str(n.name).begins_with("MarineDrive"):
		if (n as GeometryInstance3D).visibility_range_end > 0.0:
			bad.append(str(n.name))
	for c: Node in n.get_children():
		_check_cull(c, bad)
