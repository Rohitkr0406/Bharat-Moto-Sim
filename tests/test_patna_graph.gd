extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	print("[TEST] PatnaRoadGraph integrity check...")
	assert(PatnaRoadGraph.NODES.size() >= 45, "Expected >= 45 nodes")
	assert(PatnaRoadGraph.EDGES.size() >= 55, "Expected >= 55 edges")
	assert(PatnaRoadGraph.is_strongly_connected_core(), "Core Patna road network must be strongly connected (loopable without dead-end traps)!")

	for e: Dictionary in PatnaRoadGraph.EDGES:
		var a := str(e["from"])
		var b := str(e["to"])
		assert(PatnaRoadGraph.NODES.has(a), "Missing node: " + a)
		assert(PatnaRoadGraph.NODES.has(b), "Missing node: " + b)
		var pa := PatnaRoadGraph.get_node_pos(a)
		var pb := PatnaRoadGraph.get_node_pos(b)
		assert(pa.distance_to(pb) > 8.0, "Edge too short: %s->%s" % [a, b])

	var dead_cnt := 0
	for nid: String in PatnaRoadGraph.NODES.keys():
		if str(PatnaRoadGraph.NODES[nid].get("kind", "")) == "dead_end":
			dead_cnt += 1
	assert(dead_cnt >= 5, "Expected >= 5 authentic palta-gali dead-end spurs")

	var near := PatnaRoadGraph.get_nearest_edge_info(Vector2(2.0, 0.0))
	assert(str(near["street_name"]).contains("Daldali") or str(near["street_name"]).contains("Janak") or str(near["street_name"]).contains("Gali"), "Nearest edge at origin should be Daldali hub, got: " + str(near["street_name"]))
	print("  [OK] %d nodes (%d dead-end spurs), %d edges, strongly connected core=true" % [PatnaRoadGraph.NODES.size(), dead_cnt, PatnaRoadGraph.EDGES.size()])

	print("[TEST] Verifying zero road-marking visibility culling & Daldali world build...")
	var wb := WorldBuilder.new()
	root.add_child(wb)
	var bike := MotorcycleBody.new()
	bike.config = BikeConfig.new()
	root.add_child(bike)
	var td := TrafficDirector.new()
	td.bike_body = bike
	root.add_child(td)
	var lm := LessonManager.new()
	root.add_child(lm)

	var built := wb.build_world("FreeRoamWorld", bike, td, lm, "DaldaliGali")
	var wr: Node3D = built["root"]
	root.add_child(wr)
	var culled_markings: Array[String] = []
	var unculled_bldg_chunks: Array[String] = []
	_check_markings(wr, culled_markings, unculled_bldg_chunks)
	if not culled_markings.is_empty():
		printerr("Found culled road markings: " + str(culled_markings))
		quit(1)
		return
	if not unculled_bldg_chunks.is_empty():
		printerr("Found unculled legacy Patna building chunks: " + str(unculled_bldg_chunks))
		quit(1)
		return

	var sp: Transform3D = built["spawn"]
	var zone := WorldBuilder.get_zone_for_position(sp.origin)
	if zone != "DaldaliGali":
		printerr("Expected DaldaliGali zone at Patna spawn, got: " + zone)
		quit(1)
		return

	print("[PASS] PatnaRoadGraph + PatnaMapBuilder + zero-cull markings verified!")
	quit(0)

func _check_markings(n: Node, bad_marks: Array[String], bad_bldgs: Array[String]) -> void:
	if n is GeometryInstance3D:
		var gi := n as GeometryInstance3D
		var nm := str(n.name)
		if nm.contains("Dash") or nm.contains("PatnaWhite") or nm.contains("PatnaYellow") or nm.contains("Crosswalk"):
			if gi.visibility_range_end > 0.0:
				bad_marks.append("%s(end=%.1f)" % [nm, gi.visibility_range_end])
		elif nm.begins_with("PatnaBuildingsMM_C"):
			if gi.visibility_range_end <= 0.0 or gi.visibility_range_end > 220.0:
				bad_bldgs.append("%s(end=%.1f)" % [nm, gi.visibility_range_end])
	for c: Node in n.get_children():
		_check_markings(c, bad_marks, bad_bldgs)
