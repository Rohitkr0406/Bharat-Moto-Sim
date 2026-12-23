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

	print("[PASS] MarineDriveRoadGraph (%d nodes, %d edges, %d U-turns, 2 Gandhi Maidan anchors) + MarineDriveBuilder verified!" % [
		MarineDriveRoadGraph.NODES.size(),
		MarineDriveRoadGraph.EDGES.size(),
		MarineDriveRoadGraph.UTURN_NODES.size(),
	])
	quit(0)

func _check_cull(n: Node, bad: Array[String]) -> void:
	if n is GeometryInstance3D and str(n.name).begins_with("MarineDrive"):
		if (n as GeometryInstance3D).visibility_range_end > 0.0:
			bad.append(str(n.name))
	for c: Node in n.get_children():
		_check_cull(c, bad)
