class_name CityLifeDirector
extends Node

## GTA-style proximity streaming population manager for living city worlds.
## Keeps a dense, chaotic bubble of AI vehicles (with riders, paint variety,
## headlights & headway queueing), multi-outfit walking pedestrians, and
## stray cows/dogs continuously active right around the player motorcycle.
## Strictly NEVER enabled on TrainingYard or RTO_TestTrack.

@export var city_mode: String = "patna" # "patna" | "marine_drive" | "city_arterial"
@export var world_origin: Vector3 = Vector3.ZERO
@export var bike_ref: MotorcycleBody
@export var traffic_director: TrafficDirector

var _load_model_cb: Callable
var _parent_root: Node3D
var _update_timer: float = 0.0
var _spawned_vehicles: Array[TrafficAgent] = []
var _spawned_walkers: Array[Dictionary] = [] # {node: Node3D, a: Vector3, b: Vector3, t: float, dir: float, speed: float, phase: float, legs: Array, arms: Array}
var _target_vehicles: int = 34
var _target_walkers: int = 28
var _rng := RandomNumberGenerator.new()
var _dusk_mode: bool = false
var _density_scale: float = 1.0 # Low=0.45, Medium=0.72, High=1.0
var _district_min_xz: Vector2 = Vector2.ZERO
var _district_max_xz: Vector2 = Vector2.ZERO
var _has_district_bounds: bool = false

var _ped_models: Array[String] = [
	"props/ped_kurta.glb",
	"props/ped_saree.glb",
	"props/ped_shirt.glb",
	"props/ped_student.glb",
]


func setup(parent_root: Node3D, mode: String, origin: Vector3, bike: MotorcycleBody, td: TrafficDirector, load_cb: Callable, density_scale: float = 1.0) -> void:
	_parent_root = parent_root
	city_mode = mode
	world_origin = origin
	bike_ref = bike
	traffic_director = td
	_load_model_cb = load_cb
	_density_scale = clampf(density_scale, 0.35, 1.25)
	_rng.seed = 918273

	match city_mode:
		"patna":
			_target_vehicles = int(roundf(34.0 * _density_scale))
			_target_walkers = int(roundf(30.0 * _density_scale))
		"marine_drive":
			_target_vehicles = int(roundf(30.0 * _density_scale))
			_target_walkers = int(roundf(26.0 * _density_scale))
		"city_arterial":
			_target_vehicles = int(roundf(14.0 * _density_scale))
			_target_walkers = int(roundf(16.0 * _density_scale))
		_:
			_target_vehicles = 0
			_target_walkers = 0

	# Compute exact district road-network XZ bounds so sleeping checks never guess magic offsets
	_compute_district_bounds()

	# Populate initial dense living bubble immediately on frame 0
	if _target_vehicles > 0:
		_populate_initial_traffic()
	if _target_walkers > 0:
		_populate_initial_walkers()


func _compute_district_bounds() -> void:
	_has_district_bounds = false
	var pts: Array[Vector2] = []
	if city_mode == "patna":
		for nid: String in PatnaRoadGraph.NODES.keys():
			var p2 := PatnaRoadGraph.get_node_pos(nid)
			pts.append(Vector2(world_origin.x + p2.x, world_origin.z + p2.y))
	elif city_mode == "marine_drive":
		for nid: String in MarineDriveRoadGraph.NODES.keys():
			var p3 := MarineDriveRoadGraph.get_node_pos3(nid)
			pts.append(Vector2(world_origin.x + p3.x, world_origin.z + p3.z))
	elif city_mode == "city_arterial":
		pts.append(Vector2(world_origin.x - 16.0, world_origin.z - 270.0))
		pts.append(Vector2(world_origin.x + 16.0, world_origin.z + 10.0))
	if pts.is_empty():
		return
	var mn := pts[0]
	var mx := pts[0]
	for p: Vector2 in pts:
		mn.x = minf(mn.x, p.x)
		mn.y = minf(mn.y, p.y)
		mx.x = maxf(mx.x, p.x)
		mx.y = maxf(mx.y, p.y)
	_district_min_xz = mn
	_district_max_xz = mx
	_has_district_bounds = true


func _is_district_within_range(max_dist: float) -> bool:
	if not _has_district_bounds or bike_ref == null or not is_instance_valid(bike_ref):
		return true
	var bp := bike_ref.global_position
	var dx := maxf(_district_min_xz.x - bp.x, maxf(0.0, bp.x - _district_max_xz.x))
	var dz := maxf(_district_min_xz.y - bp.z, maxf(0.0, bp.z - _district_max_xz.y))
	return (dx * dx + dz * dz) <= (max_dist * max_dist)


func get_active_vehicle_count() -> int:
	var n := 0
	for a: TrafficAgent in _spawned_vehicles:
		if is_instance_valid(a):
			n += 1
	return n


func get_active_walker_count() -> int:
	var n := 0
	for w: Dictionary in _spawned_walkers:
		var node := w.get("node") as Node3D
		if is_instance_valid(node):
			n += 1
	return n


func set_dusk_mode(is_dusk: bool) -> void:
	_dusk_mode = is_dusk
	for a: TrafficAgent in _spawned_vehicles:
		if is_instance_valid(a):
			a.set_dusk_lights(is_dusk)


func _process(delta: float) -> void:
	if _parent_root == null or bike_ref == null or _target_vehicles == 0:
		return
	if not _is_district_within_range(TrafficDirector.SLEEP_DIST_M):
		return
	# Animate sidewalk walkers smoothly every frame (zero physics cost!)
	_step_walkers(delta)

	# Recycle/stream distant vehicles at 2 Hz for zero mobile overhead
	_update_timer += delta
	if _update_timer >= 0.5:
		_update_timer = 0.0
		_recycle_far_vehicles()


func _load_scene(rel_path: String) -> PackedScene:
	if _load_model_cb.is_valid():
		var loaded: Variant = _load_model_cb.call(rel_path)
		if loaded is PackedScene:
			return loaded as PackedScene
	var full := "res://assets/models/" + rel_path
	if ResourceLoader.exists(full):
		return load(full) as PackedScene
	return null


func _populate_initial_traffic() -> void:
	var need := maxi(0, _target_vehicles - _spawned_vehicles.size())
	for i: int in range(need):
		_spawn_vehicle_on_random_edge(i)


func _spawn_vehicle_on_random_edge(seed_idx: int) -> void:
	var wps: Array[Vector3] = []
	var model_path := "vehicles/auto_rickshaw.glb"
	var v_type := "auto_rickshaw"
	var speed_mps := 7.0
	var wrong_side := false

	if city_mode == "patna":
		var edges := PatnaRoadGraph.EDGES
		if edges.is_empty():
			return
		var e: Dictionary = edges[(seed_idx * 7 + _rng.randi()) % edges.size()]
		var tier := str(e["tier"])
		var a2 := PatnaRoadGraph.get_node_pos(str(e["from"]))
		var b2 := PatnaRoadGraph.get_node_pos(str(e["to"]))
		var w := float(e["width"])
		if a2.distance_to(b2) < 12.0:
			return
		var d2 := (b2 - a2).normalized()
		var r2 := Vector2(-d2.y, d2.x)
		var lane_side := -1.0 if _rng.randf() < 0.5 else 1.0
		var lat := lane_side * clampf(w * 0.24, 0.75, 2.5)
		var p_a := a2 + r2 * lat
		var p_b := b2 + r2 * lat
		wps = [
			world_origin + Vector3(p_a.x, 0.0, p_a.y),
			world_origin + Vector3(p_b.x, 0.0, p_b.y),
		]
		var roll := _rng.randf()
		if tier == PatnaRoadGraph.TIER_ARTERIAL:
			if roll < 0.30: model_path = "vehicles/indian_car.glb"; v_type = "indian_car"; speed_mps = _rng.randf_range(8.5, 12.5)
			elif roll < 0.55: model_path = "vehicles/auto_rickshaw.glb"; v_type = "auto_rickshaw"; speed_mps = _rng.randf_range(6.0, 8.5)
			elif roll < 0.78: model_path = "vehicles/moving_scooter_with_rider.glb"; v_type = "moving_scooter"; speed_mps = _rng.randf_range(7.0, 10.5)
			elif roll < 0.90: model_path = "vehicles/indian_bus.glb"; v_type = "indian_bus"; speed_mps = _rng.randf_range(6.5, 9.0)
			else: model_path = "vehicles/e_rickshaw.glb"; v_type = "e_rickshaw"; speed_mps = _rng.randf_range(4.5, 6.2)
		else:
			if roll < 0.34: model_path = "vehicles/e_rickshaw.glb"; v_type = "e_rickshaw"; speed_mps = _rng.randf_range(4.0, 5.8)
			elif roll < 0.62: model_path = "vehicles/moving_scooter_with_rider.glb"; v_type = "moving_scooter"; speed_mps = _rng.randf_range(5.5, 8.2)
			elif roll < 0.84: model_path = "vehicles/auto_rickshaw.glb"; v_type = "auto_rickshaw"; speed_mps = _rng.randf_range(5.2, 7.2)
			else: model_path = "vehicles/cycle_rickshaw.glb"; v_type = "cycle_rickshaw"; speed_mps = _rng.randf_range(2.8, 3.8)
		if lane_side < 0.0:
			wps.reverse()

	elif city_mode == "marine_drive":
		var edges := MarineDriveRoadGraph.EDGES
		if edges.is_empty():
			return
		var e: Dictionary = edges[(seed_idx * 5 + _rng.randi()) % edges.size()]
		var tier := str(e["tier"])
		var a3 := MarineDriveRoadGraph.get_node_pos3(str(e["from"]))
		var b3 := MarineDriveRoadGraph.get_node_pos3(str(e["to"]))
		var w := float(e["width"])
		if a3.distance_to(b3) < 20.0:
			return
		var d2 := Vector2(b3.x - a3.x, b3.z - a3.z).normalized()
		var r2 := Vector2(-d2.y, d2.x)
		var lane_side := -1.0 if _rng.randf() < 0.5 else 1.0
		var lat := lane_side * clampf(w * 0.28, 1.5, 5.5)
		wps = [
			world_origin + Vector3(a3.x + r2.x * lat, a3.y, a3.z + r2.y * lat),
			world_origin + Vector3(b3.x + r2.x * lat, b3.y, b3.z + r2.y * lat),
		]
		var roll := _rng.randf()
		if tier == MarineDriveRoadGraph.TIER_SERVICE:
			if roll < 0.45: model_path = "vehicles/auto_rickshaw.glb"; v_type = "auto_rickshaw"; speed_mps = _rng.randf_range(7.0, 10.0)
			elif roll < 0.80: model_path = "vehicles/moving_scooter_with_rider.glb"; v_type = "moving_scooter"; speed_mps = _rng.randf_range(8.5, 11.5)
			else: model_path = "vehicles/e_rickshaw.glb"; v_type = "e_rickshaw"; speed_mps = _rng.randf_range(5.0, 6.8)
		else:
			if roll < 0.42: model_path = "vehicles/indian_car.glb"; v_type = "indian_car"; speed_mps = _rng.randf_range(15.0, 22.0)
			elif roll < 0.65: model_path = "vehicles/moving_scooter_with_rider.glb"; v_type = "moving_scooter"; speed_mps = _rng.randf_range(12.0, 17.5)
			elif roll < 0.82: model_path = "vehicles/indian_bus.glb"; v_type = "indian_bus"; speed_mps = _rng.randf_range(12.5, 16.5)
			else: model_path = "vehicles/indian_truck.glb"; v_type = "indian_truck"; speed_mps = _rng.randf_range(10.5, 14.5)
		if lane_side < 0.0:
			wps.reverse()

	elif city_mode == "city_arterial":
		var lane_side := -1.0 if _rng.randf() < 0.5 else 1.0
		var lx := lane_side * _rng.randf_range(2.2, 4.0)
		var z_a := -18.0
		var z_b := -255.0
		if lane_side < 0.0:
			wps = [world_origin + Vector3(lx, 0.0, z_b), world_origin + Vector3(lx, 0.0, z_a)]
		else:
			wps = [world_origin + Vector3(lx, 0.0, z_a), world_origin + Vector3(lx, 0.0, z_b)]
		var roll := _rng.randf()
		if roll < 0.32: model_path = "vehicles/moving_scooter_with_rider.glb"; v_type = "moving_scooter"; speed_mps = _rng.randf_range(7.0, 10.5)
		elif roll < 0.58: model_path = "vehicles/auto_rickshaw.glb"; v_type = "auto_rickshaw"; speed_mps = _rng.randf_range(6.2, 8.2)
		elif roll < 0.80: model_path = "vehicles/indian_car.glb"; v_type = "indian_car"; speed_mps = _rng.randf_range(8.5, 12.0)
		else: model_path = "vehicles/e_rickshaw.glb"; v_type = "e_rickshaw"; speed_mps = _rng.randf_range(4.5, 6.0)

	# Place along a random progress t on the edge so map feels instantly populated
	var start_t := _rng.randf_range(0.08, 0.90)
	var start_p := wps[0].lerp(wps[1], start_t)
	if bike_ref != null and start_p.distance_to(bike_ref.global_position) < 9.5:
		return

	var ag := TrafficAgent.new()
	_parent_root.add_child(ag)
	ag.setup_vehicle(_load_scene(model_path), v_type, wps, speed_mps, bike_ref, wrong_side)
	ag.global_position = start_p
	ag.capture_start_state()
	if _dusk_mode:
		ag.set_dusk_lights(true)
	if traffic_director != null:
		traffic_director.register_agent(ag)
	_spawned_vehicles.append(ag)


func _recycle_far_vehicles() -> void:
	if bike_ref == null or not _is_district_within_range(TrafficDirector.SLEEP_DIST_M):
		return
	var bpos := bike_ref.global_position
	var alive: Array[TrafficAgent] = []
	for ag: TrafficAgent in _spawned_vehicles:
		if not is_instance_valid(ag):
			continue
		if ag.global_position.distance_to(bpos) > 220.0:
			ag.queue_free()
		else:
			alive.append(ag)
	_spawned_vehicles = alive
	if alive.size() < _target_vehicles:
		for _k: int in range(mini(2, _target_vehicles - alive.size())):
			_spawn_vehicle_on_random_edge(_rng.randi())


func _populate_initial_walkers() -> void:
	for i: int in range(_target_walkers):
		var a3 := Vector3.ZERO
		var b3 := Vector3.ZERO
		if city_mode == "patna":
			var edges := PatnaRoadGraph.EDGES
			var e: Dictionary = edges[(i * 3 + _rng.randi()) % edges.size()]
			var a2 := PatnaRoadGraph.get_node_pos(str(e["from"]))
			var b2 := PatnaRoadGraph.get_node_pos(str(e["to"]))
			if a2.distance_to(b2) < 12.0:
				continue
			var d2 := (b2 - a2).normalized()
			var r2 := Vector2(-d2.y, d2.x)
			var side := -1.0 if i % 2 == 0 else 1.0
			var off := float(e["width"]) * 0.5 + _rng.randf_range(0.65, 1.35)
			a3 = world_origin + Vector3(a2.x + r2.x * side * off, 0.0, a2.y + r2.y * side * off)
			b3 = world_origin + Vector3(b2.x + r2.x * side * off, 0.0, b2.y + r2.y * side * off)
		elif city_mode == "marine_drive":
			# Packed promenade evening strollers along Kurji / LCT Ghat north & south edges!
			var base_x := _rng.randf_range(160.0, 960.0)
			var span := _rng.randf_range(40.0, 95.0)
			var side_z := 12.2 if i % 3 == 0 else -11.5 # South stalls & North Ganga railing!
			var p3 := MarineDriveRoadGraph.get_node_pos3("kurji_park")
			a3 = world_origin + Vector3(base_x, p3.y, p3.z + side_z + _rng.randf_range(-0.6, 0.6))
			b3 = world_origin + Vector3(base_x + span, p3.y, p3.z + side_z + _rng.randf_range(-0.6, 0.6))
		elif city_mode == "city_arterial":
			var side := -1.0 if i % 2 == 0 else 1.0
			var x_off := side * _rng.randf_range(6.4, 7.6)
			var z0 := _rng.randf_range(-14.0, -140.0)
			var z1 := z0 - _rng.randf_range(35.0, 90.0)
			a3 = world_origin + Vector3(x_off, 0.0, z0)
			b3 = world_origin + Vector3(x_off, 0.0, z1)
		else:
			continue

		var ps := _load_scene(_ped_models[i % _ped_models.size()])
		if ps == null:
			continue
		var holder := Node3D.new()
		holder.name = "CityWalker_%d" % i
		var inst := ps.instantiate() as Node3D
		holder.add_child(inst)
		# Soft contact shadow beneath every sidewalk walker
		var sh_path := "res://assets/textures/pbr/contact_shadow.png"
		if ResourceLoader.exists(sh_path):
			var pm := PlaneMesh.new()
			pm.size = Vector2(0.85, 0.85)
			var smat := StandardMaterial3D.new()
			smat.albedo_texture = load(sh_path) as Texture2D
			smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			pm.material = smat
			var smi := MeshInstance3D.new()
			smi.mesh = pm
			smi.position = Vector3(0.0, 0.025, 0.0)
			smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(smi)
		var t0 := _rng.randf()
		holder.position = a3.lerp(b3, t0)
		_parent_root.add_child(holder)

		_spawned_walkers.append({
			"node": holder,
			"a": a3,
			"b": b3,
			"t": t0,
			"dir": 1.0 if _rng.randf() < 0.5 else -1.0,
			"speed": _rng.randf_range(1.05, 1.65),
			"phase": _rng.randf() * TAU,
			"leg_l": inst.find_child("Leg_L", true, false) as Node3D,
			"leg_r": inst.find_child("Leg_R", true, false) as Node3D,
			"arm_l": inst.find_child("Arm_L", true, false) as Node3D,
			"arm_r": inst.find_child("Arm_R", true, false) as Node3D,
		})


func _step_walkers(delta: float) -> void:
	for w: Dictionary in _spawned_walkers:
		var node := w.get("node") as Node3D
		if not is_instance_valid(node):
			continue
		var a: Vector3 = w["a"]
		var b: Vector3 = w["b"]
		var seg_len := maxf(a.distance_to(b), 1.0)
		var t: float = float(w["t"])
		var d: float = float(w["dir"])
		var spd: float = float(w["speed"])
		t += (spd / seg_len) * delta * d
		if t >= 1.0:
			t = 1.0
			d = -1.0
		elif t <= 0.0:
			t = 0.0
			d = 1.0
		w["t"] = t
		w["dir"] = d
		var pos := a.lerp(b, t)
		node.position = pos
		var look_dir := (b - a) * d
		if look_dir.length_squared() > 0.01:
			node.look_at(pos + look_dir, Vector3.UP)
		var ph: float = float(w["phase"]) + delta * spd * 4.4
		w["phase"] = ph
		var sw := sin(ph) * 0.44
		var ll := w["leg_l"] as Node3D
		var lr := w["leg_r"] as Node3D
		var al := w["arm_l"] as Node3D
		var ar := w["arm_r"] as Node3D
		if ll != null: ll.rotation.x = sw
		if lr != null: lr.rotation.x = -sw
		if al != null: al.rotation.x = -sw * 0.65
		if ar != null: ar.rotation.x = sw * 0.65
