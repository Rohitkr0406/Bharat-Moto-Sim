extends SceneTree

## S3 Change 1 equivalence test:
## Verifies that TrafficDirector's cached peer list + spatial hash grid returns
## identical awareness, overtake-corridor, lateral-clear, lateral-clamp, and
## separation results as the old full-list loop for the exact same vehicle positions.
## Covers cell boundaries (GRID_CELL_SIZE = 24m), negative coordinates, buses at max
## look-ahead (~45m), sleeping vs awake peers, oncoming, cross-traffic & tailgaters.

func _init() -> void:
	call_deferred("_run")


func _make_agent(td: TrafficDirector, p_type: String, pos: Vector3, yaw_deg: float, speed_mps: float, lane_off: float, sleeping: bool = false) -> TrafficAgent:
	var ag := TrafficAgent.new()
	root.add_child(ag)
	var fwd := Vector3(-sin(deg_to_rad(yaw_deg)), 0.0, -cos(deg_to_rad(yaw_deg)))
	var wps: Array[Vector3] = [pos, pos + fwd * 80.0]
	ag.lane_offset_from_center = lane_off
	ag.setup_vehicle(null, p_type, wps, speed_mps, null, false)
	ag.global_position = pos
	ag.global_rotation = Vector3(0.0, deg_to_rad(yaw_deg), 0.0)
	ag.velocity = fwd * speed_mps
	ag.set_sleeping(sleeping)
	td.register_agent(ag)
	return ag


func _run() -> void:
	var all_ok := true
	var td := TrafficDirector.new()
	root.add_child(td)
	await physics_frame

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261228
	var types := ["auto_rickshaw", "e_rickshaw", "indian_car", "moving_scooter", "indian_bus", "indian_truck"]
	var agents: Array[TrafficAgent] = []

	# 1. Randomized cluster around origin + cell boundaries (+/- 24m)
	for i: int in range(42):
		var vt: String = types[i % types.size()]
		var pos := Vector3(rng.randf_range(-52.0, 52.0), 0.0, rng.randf_range(-52.0, 52.0))
		var yaw := rng.randf_range(-180.0, 180.0)
		agents.append(_make_agent(td, vt, pos, yaw, rng.randf_range(3.0, 15.0), 1.8, (i % 9 == 0)))

	# 2. Explicit edge cases: bus right at 44.5m look-ahead, oncoming at 38m, cell boundary straddle, tight overlap
	var hero := _make_agent(td, "indian_car", Vector3(23.9, 0.0, -23.9), 0.0, 12.0, 2.2, false)
	agents.append(hero)
	agents.append(_make_agent(td, "indian_bus", Vector3(24.1, 0.0, -23.9 - 44.5), 0.0, 6.0, 2.2, false))
	agents.append(_make_agent(td, "indian_bus", Vector3(23.0, 0.0, -23.9 - 38.0), 180.0, 10.0, 2.2, false))
	agents.append(_make_agent(td, "auto_rickshaw", Vector3(24.3, 0.0, -24.1), 0.0, 5.0, 1.5, false)) # 0.45m separation!
	agents.append(_make_agent(td, "e_rickshaw", Vector3(24.0, 0.0, -24.0 + 4.5), 0.0, 8.0, 1.5, false)) # tailgater
	agents.append(_make_agent(td, "moving_scooter", Vector3(25.2, 0.0, -24.0 - 3.0), 90.0, 7.0, 1.5, false)) # cross traffic
	agents.append(_make_agent(td, "auto_rickshaw", Vector3(24.1, 0.0, -24.2), 0.0, 5.0, 1.5, true)) # sleeping near peer!

	# 3. Negative-coordinate Patna/FreeRoam cluster (straddling multiple cells)
	for j: int in range(12):
		var pos := Vector3(-432.0 + rng.randf_range(-40.0, 40.0), 0.0, 92.0 + rng.randf_range(-40.0, 40.0))
		agents.append(_make_agent(td, types[j % types.size()], pos, rng.randf_range(-180.0, 180.0), rng.randf_range(3.0, 12.0), 1.6, false))

	await physics_frame

	# 4. Also verify superset property for query radius (45.0m awareness radius)
	var superset_ok := true
	var qbuf: Array[TrafficAgent] = []
	for ag: TrafficAgent in agents:
		td.use_spatial_grid = true
		td.fill_peers_in_radius(ag.global_position, 45.5, qbuf)
		for other: TrafficAgent in agents:
			var dx := other.global_position.x - ag.global_position.x
			var dz := other.global_position.z - ag.global_position.z
			if dx * dx + dz * dz <= 2025.0:
				if not qbuf.has(other):
					print("[GRID TEST] FAIL superset missing peer at dist=", sqrt(dx * dx + dz * dz))
					superset_ok = false
					all_ok = false

	# 5. Compare FULL LOOP (use_spatial_grid=false) vs SPATIAL GRID (use_spatial_grid=true)
	var mismatches := 0
	var checks_aware := 0
	var checks_overtake := 0
	var checks_lat := 0
	var checks_sep := 0

	for ag: TrafficAgent in agents:
		var seg_fwd := ag.get_forward_dir()
		var seg_right := seg_fwd.cross(Vector3.UP).normalized()

		# (a) _evaluate_traffic_awareness
		ag._overtake_timer = 0.0; ag._overtake_target_offset = 0.0; ag._yield_timer = 0.0
		td.use_spatial_grid = false
		var aw_full := ag._evaluate_traffic_awareness(seg_fwd, seg_right)
		var ot_t_full := ag._overtake_timer
		var ot_off_full := ag._overtake_target_offset

		ag._overtake_timer = 0.0; ag._overtake_target_offset = 0.0; ag._yield_timer = 0.0
		td.use_spatial_grid = true
		var aw_grid := ag._evaluate_traffic_awareness(seg_fwd, seg_right)
		var ot_t_grid := ag._overtake_timer
		var ot_off_grid := ag._overtake_target_offset
		checks_aware += 1

		if (
			absf(float(aw_full["leader_cap"]) - float(aw_grid["leader_cap"])) > 1e-4
			or bool(aw_full["has_tailgater"]) != bool(aw_grid["has_tailgater"])
			or absf(float(aw_full["oncoming_avoid"]) - float(aw_grid["oncoming_avoid"])) > 1e-4
			or absf(ot_t_full - ot_t_grid) > 1e-4
			or absf(ot_off_full - ot_off_grid) > 1e-4
		):
			# Only oncoming_avoid can differ if 2+ oncoming agents overlap in different bucket order;
			# print full details so any mismatch fails loudly.
			print("[GRID TEST] FAIL awareness mismatch on ", ag.vehicle_type, " full=", aw_full, " grid=", aw_grid, " ot=", [ot_t_full, ot_t_grid, ot_off_full, ot_off_grid])
			mismatches += 1

		# (b) _is_overtake_corridor_clear (both sides, 22m & 45m look-ahead)
		for fwd_r: float in [22.0, 45.0]:
			for cand_off: float in [-1.05, 0.0, 1.05]:
				td.use_spatial_grid = false
				var ov_full := ag._is_overtake_corridor_clear(cand_off, seg_fwd, seg_right, fwd_r)
				td.use_spatial_grid = true
				var ov_grid := ag._is_overtake_corridor_clear(cand_off, seg_fwd, seg_right, fwd_r)
				checks_overtake += 1
				if ov_full != ov_grid:
					print("[GRID TEST] FAIL overtake mismatch r=", fwd_r, " off=", cand_off, " full=", ov_full, " grid=", ov_grid)
					mismatches += 1

		# (c) _is_lateral_position_clear & _clamp_safe_lateral_offset
		for cand_off: float in [-1.15, -0.55, 0.0, 0.55, 1.15]:
			td.use_spatial_grid = false
			var lc_full := ag._is_lateral_position_clear(cand_off, seg_fwd, seg_right)
			var cl_full := ag._clamp_safe_lateral_offset(cand_off, seg_fwd, seg_right)
			td.use_spatial_grid = true
			var lc_grid := ag._is_lateral_position_clear(cand_off, seg_fwd, seg_right)
			var cl_grid := ag._clamp_safe_lateral_offset(cand_off, seg_fwd, seg_right)
			checks_lat += 1
			if lc_full != lc_grid or absf(cl_full - cl_grid) > 1e-4:
				print("[GRID TEST] FAIL lateral mismatch off=", cand_off, " full=", [lc_full, cl_full], " grid=", [lc_grid, cl_grid])
				mismatches += 1

		# (d) _compute_separation_push
		td.use_spatial_grid = false
		var sep_full := ag._compute_separation_push()
		td.use_spatial_grid = true
		var sep_grid := ag._compute_separation_push()
		checks_sep += 1
		if sep_full.distance_to(sep_grid) > 1e-4:
			print("[GRID TEST] FAIL separation mismatch full=", sep_full, " grid=", sep_grid)
			mismatches += 1

	# 6. Verify S3 Change 2 contract: <6m close peer detected live & decision cache cleared on sleep/wake/recycle/reset
	var cache_ok := true
	td.use_spatial_grid = true
	hero._cached_leader_cap = 9.0
	hero._has_cached_decision = true
	var close_res := hero._evaluate_close_peer_awareness(hero.get_forward_dir(), hero.get_forward_dir().cross(Vector3.UP).normalized())
	if not bool(close_res["has_close_peer"]):
		print("[GRID TEST] FAIL close-peer <6m check missed adjacent vehicle!")
		cache_ok = false
	hero.set_sleeping(true)
	if hero._has_cached_decision:
		print("[GRID TEST] FAIL decision cache not cleared on sleep!")
		cache_ok = false
	hero._has_cached_decision = true
	hero.set_sleeping(false)
	if hero._has_cached_decision:
		print("[GRID TEST] FAIL decision cache not cleared on wake!")
		cache_ok = false
	hero._has_cached_decision = true
	hero.set_pooled_inactive()
	if hero._has_cached_decision:
		print("[GRID TEST] FAIL decision cache not cleared on pool deactivate!")
		cache_ok = false
	hero._has_cached_decision = true
	hero.reconfigure_for_pool([hero.global_position, hero.global_position + Vector3(0, 0, -20)], 8.0, hero.global_position, false)
	if hero._has_cached_decision:
		print("[GRID TEST] FAIL decision cache not cleared on reconfigure_for_pool!")
		cache_ok = false
	hero._has_cached_decision = true
	hero.reset_to_start()
	if hero._has_cached_decision:
		print("[GRID TEST] FAIL decision cache not cleared on reset_to_start!")
		cache_ok = false

	for ag: TrafficAgent in agents:
		ag.queue_free()
	td.queue_free()
	await physics_frame

	if mismatches > 0 or not superset_ok or not cache_ok:
		all_ok = false
	print("[GRID TEST] agents=", agents.size(), " aware=", checks_aware, " overtake=", checks_overtake, " lateral=", checks_lat, " sep=", checks_sep, " mismatches=", mismatches, " superset_ok=", superset_ok, " cache_ok=", cache_ok)
	print("[TEST TRAFFIC GRID] ", "PASS" if all_ok else "FAIL")
	quit(0 if all_ok else 1)
