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

	# Every free-roam hazard must sit inside its district's XZ road bounds (no double-offset!)
	var bad_hazards := _check_free_roam_hazards(wr, td)
	if not bad_hazards.is_empty():
		printerr("Found out-of-district free-roam hazards: " + str(bad_hazards))
		quit(1)
		return

	print("[PASS] PatnaRoadGraph + PatnaMapBuilder + zero-cull markings + %d free-roam hazards verified!" % td.hazards.size())
	quit(0)

func _check_free_roam_hazards(wr: Node3D, td: TrafficDirector) -> Array[String]:
	var bad: Array[String] = []
	var patna_orig := WorldBuilder.FREE_ROAM_DALDALI_ORIGIN
	var md_orig := WorldBuilder.FREE_ROAM_MARINE_DRIVE_ORIGIN
	var city_orig := WorldBuilder.FREE_ROAM_CITY_ORIGIN
	var patna_node := wr.get_node_or_null("DaldaliGaliBranch") as Node3D
	var md_node := wr.get_node_or_null("MarineDriveRoad") as Node3D
	if md_node == null:
		md_node = wr.get_node_or_null("MarineDriveWorld") as Node3D
	for h: GaliHazardAI in td.hazards:
		if not is_instance_valid(h):
			continue
		var p := h.global_position
		var p_node: Node = h.get_parent()
		var pname: String = p_node.name if p_node != null else ""
		var ok := false
		if pname == "DaldaliGaliBranch":
			ok = (p.x >= patna_orig.x + PatnaMapBuilder.WORLD_MIN_X - 20.0 and p.x <= patna_orig.x + PatnaMapBuilder.WORLD_MAX_X + 20.0 and p.z >= patna_orig.z + PatnaMapBuilder.WORLD_MIN_Z - 20.0 and p.z <= patna_orig.z + PatnaMapBuilder.WORLD_MAX_Z + 20.0)
		elif pname.contains("MarineDrive"):
			ok = (p.x >= md_orig.x - 100.0 and p.x <= md_orig.x + 1500.0 and p.z >= md_orig.z - 600.0 and p.z <= md_orig.z + 1000.0)
		elif pname.contains("City"):
			ok = (p.x >= city_orig.x - 30.0 and p.x <= city_orig.x + 30.0 and p.z >= city_orig.z - 320.0 and p.z <= city_orig.z + 40.0)
		else:
			ok = (p.x >= -150.0 and p.x <= 150.0 and p.z >= -420.0 and p.z <= 80.0)
		if not ok:
			bad.append("%s@%s(parent=%s)" % [h.name, str(p), pname])
	var _unused_p := patna_node
	var _unused_m := md_node
	return bad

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
