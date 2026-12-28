extends SceneTree

## Verifies India keep-left traffic rule across Patna (DaldaliGali), MarineDrive,
## and CityArterial: samples every non-wrong_side vehicle once per simulated second
## for 60 s (excluding 8 m around junctions) and asserts wrong-side samples < 2%.

func _init() -> void:
	call_deferred("_run")


func _nearest_edge_side(pos: Vector2, fwd2: Vector2, edges: Array) -> Dictionary:
	var best_d := 1e9
	var best_signed := 0.0
	var near_junc := false
	for e_v in edges:
		var e: Dictionary = e_v
		var a: Vector2 = e["a"]
		var b: Vector2 = e["b"]
		var ab := b - a
		var len2 := ab.length_squared()
		if len2 < 1.0:
			continue
		var t := clampf((pos - a).dot(ab) / len2, 0.0, 1.0)
		var closest := a + ab * t
		var d := pos.distance_to(closest)
		if d < best_d:
			best_d = d
			var edge_d := ab.normalized()
			var aligned_d := edge_d if edge_d.dot(fwd2) >= 0.0 else -edge_d
			var seg_right := Vector2(-aligned_d.y, aligned_d.x)
			best_signed = (pos - closest).dot(seg_right)
			near_junc = (pos.distance_to(a) < 8.0 or pos.distance_to(b) < 8.0)
	return {"dist": best_d, "signed_right": best_signed, "near_junc": near_junc}


func _check_district(world_name: String, edges: Array) -> Dictionary:
	var td := TrafficDirector.new()
	root.add_child(td)
	var bike := MotorcycleBody.new()
	bike.config = BikeConfig.new()
	root.add_child(bike)
	var wb := WorldBuilder.new()
	root.add_child(wb)
	var built: Dictionary = wb.build_world(world_name, bike, td, null)
	var wroot := built["root"] as Node3D
	root.add_child(wroot)
	bike.reset_bike(built["spawn"] as Transform3D)
	td.bike_body = bike
	td.update_sleep_states(true)
	await physics_frame

	# Wake all vehicles in this standalone district so we test every single one
	for a in td.agents:
		if is_instance_valid(a):
			a.set_sleeping(false)

	var total_samples := 0
	var wrong_samples := 0
	var origin: Vector3 = wroot.position

	for sec in range(60):
		for _step in range(15):
			var dt := 1.0 / 15.0
			td.rebuild_spatial_grid()
			for a in td.agents:
				if is_instance_valid(a) and not a.is_sleeping and a.is_inside_tree():
					a._physics_process(dt)
		for a in td.agents:
			if not is_instance_valid(a) or a.is_sleeping or a.wrong_side or a.reached_path_end or a.vehicle_type == "parked_scooter":
				continue
			var fwd3 := a.get_forward_dir()
			var fwd2 := Vector2(fwd3.x, fwd3.z)
			if fwd2.length_squared() < 0.01:
				continue
			fwd2 = fwd2.normalized()
			var p2 := Vector2(a.global_position.x - origin.x, a.global_position.z - origin.z)
			var res := _nearest_edge_side(p2, fwd2, edges)
			if bool(res["near_junc"]) or float(res["dist"]) > 12.0:
				continue
			total_samples += 1
			if float(res["signed_right"]) >= 0.0:
				wrong_samples += 1
				if wrong_samples <= 8:
					print("  WRONG %s sec=%d type=%s pos=(%.1f,%.1f) fwd=(%.2f,%.2f) right=%.2f wps=%d wp0=(%.0f,%.0f)" % [
						world_name, sec, a.vehicle_type, p2.x, p2.y, fwd2.x, fwd2.y, float(res["signed_right"]),
						a.waypoints.size(), a.waypoints[0].x, a.waypoints[0].z
					])

	wroot.queue_free()
	wb.queue_free()
	bike.queue_free()
	td.queue_free()
	await process_frame
	var pct := (100.0 * float(wrong_samples) / float(maxi(total_samples, 1)))
	return {"world": world_name, "total": total_samples, "wrong": wrong_samples, "pct": pct}


func _run() -> void:
	var patna_edges: Array = []
	for e in PatnaRoadGraph.EDGES:
		patna_edges.append({"a": PatnaRoadGraph.get_node_pos(str(e["from"])), "b": PatnaRoadGraph.get_node_pos(str(e["to"]))})

	var md_edges: Array = []
	for e in MarineDriveRoadGraph.EDGES:
		var a3 := MarineDriveRoadGraph.get_node_pos3(str(e["from"]))
		var b3 := MarineDriveRoadGraph.get_node_pos3(str(e["to"]))
		md_edges.append({"a": Vector2(a3.x, a3.z), "b": Vector2(b3.x, b3.z)})

	var city_edges: Array = [
		{"a": Vector2(0.0, 0.0), "b": Vector2(0.0, -90.0)},
		{"a": Vector2(0.0, -90.0), "b": Vector2(0.0, -195.0)},
		{"a": Vector2(0.0, -195.0), "b": Vector2(0.0, -270.0)},
		{"a": Vector2(-30.0, -90.0), "b": Vector2(0.0, -90.0)},
		{"a": Vector2(0.0, -90.0), "b": Vector2(30.0, -90.0)},
		{"a": Vector2(-30.0, -195.0), "b": Vector2(0.0, -195.0)},
		{"a": Vector2(0.0, -195.0), "b": Vector2(30.0, -195.0)},
	]

	var ok := true
	for cfg in [
		["DaldaliGali", patna_edges],
		["MarineDrive", md_edges],
		["CityArterial", city_edges],
	]:
		var r: Dictionary = await _check_district(str(cfg[0]), cfg[1] as Array)
		var passed := float(r["pct"]) < 2.0 and int(r["total"]) > 0
		if not passed:
			ok = false
		print("[KEEP-LEFT] %s %s samples=%d wrong=%d wrong_pct=%.2f%%" % [
			str(r["world"]), "PASS" if passed else "FAIL", int(r["total"]), int(r["wrong"]), float(r["pct"])
		])

	print("[TEST KEEP-LEFT] %s" % ["PASS" if ok else "FAIL"])
	quit(0 if ok else 1)
