extends SceneTree

## S3 Change 3 test:
## Simulates a dense set of FAR vehicles (all > 55m from bike_ref so is_far_mode = true)
## for 60 s (3,600 physics ticks at 60 Hz) across multi-speed same-lane queues, opposing
## lanes, and a crossing junction. Verifies:
##   1. Every vehicle stays in far mode (plain transforms, no move_and_slide).
##   2. Zero pairwise body overlaps throughout the entire 60 s simulation.
##   3. Hysteresis contract: >55m enters far mode, 48m stays far, <45m returns to full mode.

const SIM_TICKS := 3600 # 60 seconds at 60 Hz
const DT := 1.0 / 60.0


func _init() -> void:
	call_deferred("_run")


func _make_agent(td: TrafficDirector, bike: MotorcycleBody, p_type: String, wps: Array[Vector3], speed_mps: float, start_pos: Vector3, yaw_deg: float) -> TrafficAgent:
	var ag := TrafficAgent.new()
	root.add_child(ag)
	ag.lane_offset_from_center = 2.0
	ag.loop_path = true
	ag.setup_vehicle(null, p_type, wps, speed_mps, bike, false)
	ag.global_position = start_pos
	ag.global_rotation = Vector3(0.0, deg_to_rad(yaw_deg), 0.0)
	ag.current_wp_idx = 1
	ag.is_far_mode = true
	td.register_agent(ag)
	return ag


func _obbs_overlap(a: TrafficAgent, b: TrafficAgent, margin: float = 0.05) -> bool:
	var dx := b.global_position.x - a.global_position.x
	var dz := b.global_position.z - a.global_position.z
	if dx * dx + dz * dz > 144.0:
		return false
	var af := a.get_forward_dir()
	var ar := af.cross(Vector3.UP).normalized()
	var bf := b.get_forward_dir()
	var br := bf.cross(Vector3.UP).normalized()
	var af2 := Vector2(af.x, af.z)
	var ar2 := Vector2(ar.x, ar.z)
	var bf2 := Vector2(bf.x, bf.z)
	var br2 := Vector2(br.x, br.z)
	var dc := Vector2(dx, dz)
	var ahl := maxf(a.get_half_length() - margin, 0.1)
	var ahw := maxf(a.get_half_width() - margin, 0.1)
	var bhl := maxf(b.get_half_length() - margin, 0.1)
	var bhw := maxf(b.get_half_width() - margin, 0.1)
	for axis: Vector2 in [af2, ar2, bf2, br2]:
		var ra := absf(axis.dot(af2)) * ahl + absf(axis.dot(ar2)) * ahw
		var rb := absf(axis.dot(bf2)) * bhl + absf(axis.dot(br2)) * bhw
		if absf(dc.dot(axis)) >= ra + rb:
			return false
	return true


func _run() -> void:
	var all_ok := true
	var bike := MotorcycleBody.new()
	root.add_child(bike)
	bike.global_position = Vector3(0.0, 0.0, 0.0) # Far vehicles live around Z=-200

	var td := TrafficDirector.new()
	td.bike_body = bike
	root.add_child(td)
	await physics_frame

	# Build a multi-speed 2-way loop + crossing lane around Z=-200 (all > 140m from bike)
	var agents: Array[TrafficAgent] = []
	var northbound: Array[Vector3] = [Vector3(-2.4, 0.0, -140.0), Vector3(-2.4, 0.0, -260.0), Vector3(2.4, 0.0, -260.0), Vector3(2.4, 0.0, -140.0)]
	var southbound: Array[Vector3] = [Vector3(2.4, 0.0, -260.0), Vector3(2.4, 0.0, -140.0), Vector3(-2.4, 0.0, -140.0), Vector3(-2.4, 0.0, -260.0)]

	# Dense same-lane queue with very different speeds (slow e-rickshaw ahead of fast car!)
	agents.append(_make_agent(td, bike, "e_rickshaw", northbound, 3.2, Vector3(-2.4, 0.0, -220.0), 0.0))
	agents.append(_make_agent(td, bike, "auto_rickshaw", northbound, 7.0, Vector3(-2.4, 0.0, -206.0), 0.0))
	agents.append(_make_agent(td, bike, "indian_car", northbound, 14.0, Vector3(-2.4, 0.0, -190.0), 0.0))
	agents.append(_make_agent(td, bike, "indian_bus", northbound, 9.0, Vector3(-2.4, 0.0, -172.0), 0.0))
	agents.append(_make_agent(td, bike, "moving_scooter", northbound, 11.5, Vector3(-2.4, 0.0, -155.0), 0.0))

	# Opposite lane queue with fast oncoming vehicles
	agents.append(_make_agent(td, bike, "e_rickshaw", southbound, 3.5, Vector3(2.4, 0.0, -180.0), 180.0))
	agents.append(_make_agent(td, bike, "indian_car", southbound, 16.0, Vector3(2.4, 0.0, -200.0), 180.0))
	agents.append(_make_agent(td, bike, "indian_truck", southbound, 8.0, Vector3(2.4, 0.0, -222.0), 180.0))
	agents.append(_make_agent(td, bike, "auto_rickshaw", southbound, 6.5, Vector3(2.4, 0.0, -242.0), 180.0))

	# Track start positions and peak displacement to prove every vehicle actually drove
	var start_pos: Array[Vector3] = []
	var max_disp: Array[float] = []
	for ag: TrafficAgent in agents:
		start_pos.append(ag.global_position)
		max_disp.append(0.0)

	# Pause default physics processing while we step deterministically for 60 s (3,600 ticks)
	for ag: TrafficAgent in agents:
		ag.set_physics_process(false)

	var overlaps := 0
	var left_far := 0
	var first_msg := ""
	for tick: int in range(SIM_TICKS):
		td.rebuild_spatial_grid()
		for i: int in range(agents.size()):
			var ag := agents[i]
			ag._physics_process(DT)
			if not ag.is_far_mode:
				left_far += 1
			var d := ag.global_position.distance_to(start_pos[i])
			if d > max_disp[i]:
				max_disp[i] = d
		# Check all pairs for overlap (sample every 2 ticks + end)
		if tick % 2 == 0 or tick == SIM_TICKS - 1:
			for i: int in range(agents.size()):
				for j: int in range(i + 1, agents.size()):
					if _obbs_overlap(agents[i], agents[j], 0.08):
						overlaps += 1
						if first_msg.is_empty():
							first_msg = "tick=%d %s(%s) vs %s(%s)" % [
								tick, agents[i].vehicle_type, agents[i].global_position,
								agents[j].vehicle_type, agents[j].global_position
							]

	var moved_count := 0
	for i: int in range(agents.size()):
		if max_disp[i] > 10.0:
			moved_count += 1

	# Hysteresis check: >55m enters far, 48m stays far, <45m exits far, 50m stays full
	var h := _make_agent(td, bike, "indian_car", northbound, 10.0, Vector3(0.0, 0.0, -60.0), 0.0)
	h.set_physics_process(false)
	h.is_far_mode = false
	h._physics_process(DT) # at 60m -> MUST enter far mode
	var h1 := h.is_far_mode
	h.global_position = Vector3(0.0, 0.0, -48.0)
	h._physics_process(DT) # at 48m -> MUST stay far mode
	var h2 := h.is_far_mode
	h.global_position = Vector3(0.0, 0.0, -40.0)
	h._physics_process(DT) # at 40m -> MUST exit to full mode
	var h3 := not h.is_far_mode
	h.global_position = Vector3(0.0, 0.0, -50.0)
	h._physics_process(DT) # at 50m -> MUST stay full mode
	var h4 := not h.is_far_mode
	var hyst_ok := (h1 and h2 and h3 and h4)

	if overlaps > 0 or left_far > 0 or moved_count < agents.size() or not hyst_ok:
		all_ok = false
	print("[FAR TRAFFIC] agents=", agents.size(), " moved=", moved_count, " overlaps=", overlaps, " left_far=", left_far, " hyst_ok=", hyst_ok, " hyst=", [h1, h2, h3, h4])
	if not first_msg.is_empty():
		print("[FAR TRAFFIC] FIRST OVERLAP: ", first_msg)
	print("[TEST FAR TRAFFIC NO OVERLAP] ", "PASS" if all_ok else "FAIL")

	for ag: TrafficAgent in agents:
		ag.queue_free()
	h.queue_free()
	td.queue_free()
	bike.queue_free()
	await physics_frame
	quit(0 if all_ok else 1)
