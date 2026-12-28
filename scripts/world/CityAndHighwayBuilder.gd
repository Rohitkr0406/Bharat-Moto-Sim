class_name CityAndHighwayBuilder
extends RefCounted

## Builds the enriched CityArterial and IndianHighway 3D environments with
## cycling traffic signals & red-light violation sensors, cross-street traffic,
## crosswalks, bus blind-spot pedestrians, sudden car-door hazards, 4-lane
## divided National Highway geometry, rumble strips, police barricade chicanes,
## wrong-side shoulder two-wheelers, and standalone end-of-road barriers.

const TEXTURE_ASPHALT := "res://assets/textures/asphalt_road.png"
const TEXTURE_HIGHWAY_SIGN := "res://assets/textures/highway_nh_sign.png"


class TrafficSignalController extends Node3D:
	const GREEN_SEC := 8.0
	const AMBER_SEC := 2.0
	const RED_SEC := 7.0
	const CYCLE_SEC := GREEN_SEC + AMBER_SEC + RED_SEC

	var current_phase: String = "green"
	var lesson_mgr: LessonManager = null
	var intersection_origin: Vector3 = Vector3.ZERO
	var _elapsed: float = 0.0
	var _triggered_this_red: bool = false
	var _lamp_mats: Array[Dictionary] = []
	var _cross_agents: Array[Dictionary] = []

	func configure(p_origin: Vector3, p_phase_offset: float, p_lesson_mgr: LessonManager) -> void:
		intersection_origin = p_origin
		_elapsed = fposmod(p_phase_offset, CYCLE_SEC)
		lesson_mgr = p_lesson_mgr
		_update_phase(false)

	func is_red() -> bool:
		return current_phase == "red"

	func register_signal_prop(sig_node: Node3D) -> void:
		if sig_node == null:
			return
		var red_mi := sig_node.find_child("LampRed", true, false) as MeshInstance3D
		var amber_mi := sig_node.find_child("LampAmber", true, false) as MeshInstance3D
		var green_mi := sig_node.find_child("LampGreen", true, false) as MeshInstance3D
		var entry := {
			"red": _ensure_lamp_material(red_mi, Color(0.95, 0.12, 0.10)),
			"amber": _ensure_lamp_material(amber_mi, Color(0.95, 0.65, 0.05)),
			"green": _ensure_lamp_material(green_mi, Color(0.10, 0.92, 0.25)),
		}
		_lamp_mats.append(entry)
		_apply_lamp_visuals()

	func register_cross_agent(agent: TrafficAgent, base_speed: float) -> void:
		if agent == null:
			return
		_cross_agents.append({"agent": agent, "base_speed": base_speed})

	func attach_red_light_sensor(local_pos: Vector3, box_size: Vector3) -> void:
		var area := Area3D.new()
		area.name = "RedLightSensor"
		area.position = local_pos
		area.collision_layer = 0
		area.collision_mask = 1
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = box_size
		col.shape = box
		area.add_child(col)
		area.body_entered.connect(_on_sensor_body_entered)
		add_child(area)

	func _process(delta: float) -> void:
		if delta > 0.0:
			_elapsed = fposmod(_elapsed + delta, CYCLE_SEC)
			_update_phase(true)
		_update_cross_traffic()

	func _update_phase(apply_visuals: bool) -> void:
		var next_phase := "green"
		if _elapsed >= GREEN_SEC + AMBER_SEC:
			next_phase = "red"
		elif _elapsed >= GREEN_SEC:
			next_phase = "amber"
		if next_phase != current_phase:
			current_phase = next_phase
			if current_phase != "red":
				_triggered_this_red = false
			if apply_visuals:
				_apply_lamp_visuals()
		elif not apply_visuals:
			_apply_lamp_visuals()

	func _update_cross_traffic() -> void:
		var cross_has_green := (current_phase == "red")
		for item: Dictionary in _cross_agents:
			var ag := item["agent"] as TrafficAgent
			if ag == null or not is_instance_valid(ag):
				continue
			var base_spd := float(item["base_speed"])
			if cross_has_green:
				ag.cruise_speed_mps = base_spd
				continue
			var dx := ag.position.x - intersection_origin.x
			var fwd := ag.get_forward_dir()
			var approaching_center := (fwd.x * (-dx)) > 0.2
			if approaching_center and absf(dx) > 6.8 and absf(dx) < 12.2:
				ag.cruise_speed_mps = 0.0
			else:
				ag.cruise_speed_mps = base_spd

	func _on_sensor_body_entered(body: Node) -> void:
		if current_phase != "red" or _triggered_this_red:
			return
		if body is MotorcycleBody:
			_triggered_this_red = true
			if lesson_mgr != null and lesson_mgr.has_method("notify_red_light_run"):
				lesson_mgr.call("notify_red_light_run")
			else:
				var bike := body as MotorcycleBody
				bike.coach_feedback.emit("red_light_violation", "Ran a RED traffic signal! Stop behind the white stop line.")

	func _ensure_lamp_material(mi: MeshInstance3D, base_color: Color) -> StandardMaterial3D:
		if mi == null:
			return null
		var mat: StandardMaterial3D = null
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			var src := mi.mesh.surface_get_material(0)
			if src is StandardMaterial3D:
				mat = (src as StandardMaterial3D).duplicate() as StandardMaterial3D
		if mat == null:
			mat = StandardMaterial3D.new()
			mat.albedo_color = base_color
		mat.emission_enabled = true
		mat.emission = base_color
		mi.material_override = mat
		return mat

	func _apply_lamp_visuals() -> void:
		for entry: Dictionary in _lamp_mats:
			_set_lamp_state(entry.get("red") as StandardMaterial3D, current_phase == "red", Color(0.98, 0.12, 0.10))
			_set_lamp_state(entry.get("amber") as StandardMaterial3D, current_phase == "amber", Color(0.98, 0.68, 0.06))
			_set_lamp_state(entry.get("green") as StandardMaterial3D, current_phase == "green", Color(0.12, 0.94, 0.28))

	func _set_lamp_state(mat: StandardMaterial3D, lit: bool, base_color: Color) -> void:
		if mat == null:
			return
		mat.albedo_color = base_color if lit else base_color * 0.22
		mat.emission = base_color
		mat.emission_energy_multiplier = 3.2 if lit else 0.06


static func build_city(
	parent: Node3D,
	origin: Vector3,
	load_model_cb: Callable,
	bike: MotorcycleBody,
	traffic_dir: TrafficDirector,
	lesson_mgr: LessonManager = null,
	standalone: bool = true
) -> Dictionary:
	var city_root := Node3D.new()
	city_root.name = "CityArterialEnv"
	parent.add_child(city_root)

	var is_standalone := standalone and origin.is_equal_approx(Vector3.ZERO)
	var cross_width := 64.0 if is_standalone else 29.0
	var mats := _create_shared_materials(280.0, 520.0)

	# Main arterial asphalt (11.6m wide x 280m long along -Z)
	_make_box_static(city_root, "CityRoad", Vector3(11.6, 0.5, 280.0), origin + Vector3(0.0, -0.25, -130.0), mats["asphalt_city"])

	# Sidewalks split cleanly around intersections (-90, -195) and FreeRoam Daldali mouth (-130 on +X)
	_build_city_sidewalks(city_root, origin, mats)

	# Solid yellow outer lane-edge lines (skipping intersection openings)
	var edge_ranges: Array[Vector2] = [
		Vector2(-4.0, -82.0),
		Vector2(-98.0, -187.0),
		Vector2(-203.0, -266.0),
	]
	for seg_range: Vector2 in edge_ranges:
		var z_mid: float = (seg_range.x + seg_range.y) * 0.5
		var seg_len: float = absf(seg_range.y - seg_range.x)
		_add_paint_strip(city_root, Vector3(0.14, 0.02, seg_len), origin + Vector3(-5.3, 0.02, z_mid), mats["yellow_paint"])
		if is_equal_approx(seg_range.x, -98.0):
			# Keep right edge open around Z=-130 for FreeRoam DaldaliGali branch
			_add_paint_strip(city_root, Vector3(0.14, 0.02, 24.0), origin + Vector3(5.3, 0.02, -110.0), mats["yellow_paint"])
			_add_paint_strip(city_root, Vector3(0.14, 0.02, 48.0), origin + Vector3(5.3, 0.02, -163.0), mats["yellow_paint"])
		else:
			_add_paint_strip(city_root, Vector3(0.14, 0.02, seg_len), origin + Vector3(5.3, 0.02, z_mid), mats["yellow_paint"])

	# Batched MultiMesh center dashed lane divider (skipping intersection boxes)
	var dash_positions: Array[Vector3] = []
	for i in range(36):
		var z: float = -float(i) * 7.5
		if (z < -81.0 and z > -99.0) or (z < -186.0 and z > -204.0):
			continue
		dash_positions.append(origin + Vector3(0.0, 0.02, z))
	_build_multimesh_boxes(city_root, "CityCenterDashes", Vector3(0.18, 0.02, 3.0), mats["white_paint"], dash_positions)

	# Right-turn road arrow cue before Intersection 2 (Z = -195)
	_build_right_turn_arrow(city_root, origin + Vector3(2.4, 0.02, -181.5), mats["white_paint"])

	# Two signalized 4-way intersections at Z = -90 and Z = -195 with cycling signals & cross traffic
	var sig_ctrl_1 := _build_city_intersection(city_root, origin, -90.0, 0.0, cross_width, load_model_cb, lesson_mgr, mats)
	var sig_ctrl_2 := _build_city_intersection(city_root, origin, -195.0, 8.0, cross_width, load_model_cb, lesson_mgr, mats)

	# Cross-street TrafficAgent vehicles crossing intersections (coordinated with signal phase)
	var cross_span := 24.0 if is_standalone else 12.5
	var cross_car_wps: Array = [
		origin + Vector3(-cross_span, 0.0, -92.8),
		origin + Vector3(cross_span, 0.0, -92.8),
		origin + Vector3(cross_span, 0.0, -87.2),
		origin + Vector3(-cross_span, 0.0, -87.2),
	]
	var cross_car := _spawn_traffic(city_root, load_model_cb, "vehicles/indian_car.glb", "indian_car", cross_car_wps, 8.0, bike, traffic_dir)
	sig_ctrl_1.register_cross_agent(cross_car, 8.0)

	var cross_auto_wps: Array = [
		origin + Vector3(cross_span, 0.0, -192.6),
		origin + Vector3(-cross_span, 0.0, -192.6),
		origin + Vector3(-cross_span, 0.0, -197.4),
		origin + Vector3(cross_span, 0.0, -197.4),
	]
	var cross_auto := _spawn_traffic(city_root, load_model_cb, "vehicles/auto_rickshaw.glb", "auto_rickshaw", cross_auto_wps, 6.8, bike, traffic_dir)
	sig_ctrl_2.register_cross_agent(cross_auto, 6.8)

	# Roadside shopfronts with OccluderInstance3D (leaving intersections & Z=-130 +X mouth clear)
	for i in range(14):
		var z: float = -15.0 - float(i) * 18.0
		if absf(z - (-90.0)) < 11.0 or absf(z - (-195.0)) < 11.0:
			continue
		_place_prop(city_root, load_model_cb, "props/shopfront_gali.glb", origin + Vector3(-10.2, 0.0, z), 0.0, "", true)
		if absf(z - (-130.0)) >= 10.0:
			_place_prop(city_root, load_model_cb, "props/shopfront_gali.glb", origin + Vector3(10.2, 0.0, z), 180.0, "", true)

	# City bus stop shelter & stopped city bus on player's lane (+X) with blind-spot pedestrian
	_build_bus_shelter(city_root, origin + Vector3(6.8, 0.16, -112.0), mats)
	_place_prop(city_root, load_model_cb, "vehicles/indian_bus.glb", origin + Vector3(4.2, 0.0, -114.0), 0.0, "world_obstacle")
	_spawn_hazard(city_root, load_model_cb, "props/pedestrian.glb", GaliHazardAI.HazardKind.PEDESTRIAN, origin + Vector3(4.9, 0.0, -119.5), Vector3.LEFT, bike, traffic_dir)

	# Opposite-lane stopped bus + blind-spot pedestrian
	_place_prop(city_root, load_model_cb, "vehicles/indian_bus.glb", origin + Vector3(-3.6, 0.0, -128.0), 0.0, "world_obstacle")
	_spawn_hazard(city_root, load_model_cb, "props/pedestrian.glb", GaliHazardAI.HazardKind.PEDESTRIAN, origin + Vector3(-4.5, 0.0, -135.0), Vector3.RIGHT, bike, traffic_dir)

	# Sudden car-door opening hazards on both sides of the arterial
	_spawn_hazard(city_root, load_model_cb, "vehicles/indian_car.glb", GaliHazardAI.HazardKind.CAR_DOOR, origin + Vector3(-4.1, 0.0, -58.0), Vector3.RIGHT, bike, traffic_dir)
	var right_door_hz: GaliHazardAI = _spawn_hazard(city_root, load_model_cb, "vehicles/indian_car.glb", GaliHazardAI.HazardKind.CAR_DOOR, origin + Vector3(4.6, 0.0, -158.0), Vector3.LEFT, bike, traffic_dir)
	right_door_hz.rotation_degrees.y = 180.0

	# Crosswalk pedestrian stepping off curb before Intersection 2
	_spawn_hazard(city_root, load_model_cb, "props/pedestrian.glb", GaliHazardAI.HazardKind.PEDESTRIAN, origin + Vector3(5.0, 0.0, -189.0), Vector3.LEFT, bike, traffic_dir)

	# Moving city arterial traffic (2-way)
	_spawn_traffic(city_root, load_model_cb, "vehicles/auto_rickshaw.glb", "auto_rickshaw", [origin + Vector3(-2.4, 0.0, -20.0), origin + Vector3(-2.4, 0.0, -245.0), origin + Vector3(2.4, 0.0, -245.0), origin + Vector3(2.4, 0.0, -20.0)], 7.2, bike, traffic_dir)
	_spawn_traffic(city_root, load_model_cb, "vehicles/e_rickshaw.glb", "e_rickshaw", [origin + Vector3(-3.8, 0.0, -45.0), origin + Vector3(-3.8, 0.0, -240.0), origin + Vector3(3.8, 0.0, -240.0), origin + Vector3(3.8, 0.0, -45.0)], 5.4, bike, traffic_dir)
	_spawn_traffic(city_root, load_model_cb, "vehicles/indian_car.glb", "indian_car", [origin + Vector3(2.6, 0.0, -235.0), origin + Vector3(2.6, 0.0, -15.0), origin + Vector3(-2.6, 0.0, -15.0), origin + Vector3(-2.6, 0.0, -235.0)], 9.5, bike, traffic_dir)
	_spawn_traffic(city_root, load_model_cb, "vehicles/indian_bus.glb", "indian_bus", [origin + Vector3(2.8, 0.0, -175.0), origin + Vector3(2.8, 0.0, -12.0), origin + Vector3(-2.8, 0.0, -12.0), origin + Vector3(-2.8, 0.0, -175.0)], 8.0, bike, traffic_dir)

	# Living CityArterial street dressing: chai stalls, plastic chairs, bus-stop crowd,
	# sitting cow, parked scooters, neem trees, coaching flex boards & street lights
	for z_stall: float in [-42.0, -108.0, -170.0]:
		_place_prop(city_root, load_model_cb, "props/chai_stall.glb", origin + Vector3(8.1, 0.0, z_stall), -90.0)
		_place_prop(city_root, load_model_cb, "props/plastic_chairs_table.glb", origin + Vector3(8.2, 0.0, z_stall - 2.3), 0.0)
	_place_prop(city_root, load_model_cb, "props/sitting_cow.glb", origin + Vector3(-6.2, 0.0, -76.0), 40.0)
	for z_tr: float in [-28.0, -68.0, -138.0, -212.0]:
		_place_prop(city_root, load_model_cb, "props/neem_tree.glb", origin + Vector3(-8.8, 0.0, z_tr), z_tr * 2.0)
		_place_prop(city_root, load_model_cb, "props/palm_tree.glb", origin + Vector3(9.4, 0.0, z_tr - 12.0), z_tr)
		_place_prop(city_root, load_model_cb, "props/street_light_modern.glb", origin + Vector3(-7.0, 0.0, z_tr + 14.0), 0.0)
		_place_prop(city_root, load_model_cb, "props/street_light_modern.glb", origin + Vector3(7.0, 0.0, z_tr + 14.0), 180.0)
	for z_fb: float in [-55.0, -155.0]:
		_place_prop(city_root, load_model_cb, "props/flex_board_coaching.glb", origin + Vector3(9.2, 0.0, z_fb), -90.0)
	for z_sc: float in [-34.0, -35.8, -116.0, -148.0]:
		_place_prop(city_root, load_model_cb, "vehicles/parked_scooter.glb", origin + Vector3(5.6, 0.0, z_sc), 12.0, "world_obstacle")
	# Waiting bus-stop crowd beside shelter
	for p_off: Vector3 in [Vector3(7.4, 0.0, -109.5), Vector3(7.8, 0.0, -111.0), Vector3(7.2, 0.0, -112.4)]:
		var p_model: String = "props/ped_saree.glb" if p_off.z < -111.5 else ("props/ped_student.glb" if p_off.z < -110.2 else "props/ped_kurta.glb")
		_place_prop(city_root, load_model_cb, p_model, origin + p_off, -90.0)

	# GTA-style streaming city population for CityArterial
	var life_dir := CityLifeDirector.new()
	life_dir.name = "CityArterialLifeDirector"
	city_root.add_child(life_dir)
	life_dir.setup(city_root, "city_arterial", origin, bike, traffic_dir, load_model_cb, WorldBuilder.get_density_scale())
	if WorldBuilder.time_of_day == "dusk":
		life_dir.set_dusk_mode(true)

	# Standalone end-of-road barriers (Bug E1)
	if is_standalone:
		_build_end_barrier(city_root, "CityBarrierStart", Vector3(12.2, 1.3, 0.9), origin + Vector3(0.0, 0.65, 9.2), load_model_cb, mats)
		_build_end_barrier(city_root, "CityBarrierEnd", Vector3(12.2, 1.3, 0.9), origin + Vector3(0.0, 0.65, -269.2), load_model_cb, mats)
		for iz: float in [-90.0, -195.0]:
			_build_end_barrier(city_root, "CrossBarrierW_%d" % int(absf(iz)), Vector3(0.9, 1.3, 13.4), origin + Vector3(-31.2, 0.65, iz), Callable(), mats)
			_build_end_barrier(city_root, "CrossBarrierE_%d" % int(absf(iz)), Vector3(0.9, 1.3, 13.4), origin + Vector3(31.2, 0.65, iz), Callable(), mats)

	# T2: invisible layer-3 low-friction road barriers around drivable city deck + cross-streets
	var c_pm := PhysicsMaterial.new()
	c_pm.friction = 0.02
	c_pm.bounce = 0.0
	var c_sb := StaticBody3D.new()
	c_sb.name = "CityRoadBarriers"
	c_sb.collision_layer = 4
	c_sb.collision_mask = 0
	c_sb.physics_material_override = c_pm
	c_sb.add_to_group("road_barrier")
	var x_edge := 6.0
	var cross_hw := cross_width * 0.5
	var c_walls: Array = [
		# West side edges split around Z=-90 and Z=-195 cross streets (width ~12m)
		[Vector3(0.36, 1.5, 94.4), origin + Vector3(-x_edge, 0.75, -36.8)],
		[Vector3(0.36, 1.5, 93.4), origin + Vector3(-x_edge, 0.75, -142.5)],
		[Vector3(0.36, 1.5, 69.4), origin + Vector3(-x_edge, 0.75, -235.7)],
	]
	if is_standalone:
		# East side edges split around Z=-90 and Z=-195
		c_walls.append([Vector3(0.36, 1.5, 94.4), origin + Vector3(x_edge, 0.75, -36.8)])
		c_walls.append([Vector3(0.36, 1.5, 93.4), origin + Vector3(x_edge, 0.75, -142.5)])
		c_walls.append([Vector3(0.36, 1.5, 69.4), origin + Vector3(x_edge, 0.75, -235.7)])
		c_walls.append([Vector3(12.6, 1.5, 0.36), origin + Vector3(0.0, 0.75, 9.2)])
		c_walls.append([Vector3(12.6, 1.5, 0.36), origin + Vector3(0.0, 0.75, -269.2)])
	else:
		# Leave Z in [-136, -124] open on +X for FreeRoam Daldali mouth
		c_walls.append([Vector3(0.36, 1.5, 94.4), origin + Vector3(x_edge, 0.75, -36.8)])
		c_walls.append([Vector3(0.36, 1.5, 28.4), origin + Vector3(x_edge, 0.75, -110.0)])
		c_walls.append([Vector3(0.36, 1.5, 53.4), origin + Vector3(x_edge, 0.75, -162.5)])
		c_walls.append([Vector3(0.36, 1.5, 69.4), origin + Vector3(x_edge, 0.75, -235.7)])
	for iz: float in [-90.0, -195.0]:
		var arm_len := maxf(cross_hw - x_edge + 0.4, 2.0)
		var arm_cx := (cross_hw + x_edge) * 0.5
		c_walls.append([Vector3(arm_len, 1.5, 0.36), origin + Vector3(-arm_cx, 0.75, iz - 6.0)])
		c_walls.append([Vector3(arm_len, 1.5, 0.36), origin + Vector3(-arm_cx, 0.75, iz + 6.0)])
		c_walls.append([Vector3(arm_len, 1.5, 0.36), origin + Vector3(arm_cx, 0.75, iz - 6.0)])
		c_walls.append([Vector3(arm_len, 1.5, 0.36), origin + Vector3(arm_cx, 0.75, iz + 6.0)])
		c_walls.append([Vector3(0.36, 1.5, 12.8), origin + Vector3(-cross_hw, 0.75, iz)])
		c_walls.append([Vector3(0.36, 1.5, 12.8), origin + Vector3(cross_hw, 0.75, iz)])
	for w: Array in c_walls:
		var col := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = w[0] as Vector3
		col.shape = bx
		col.position = w[1] as Vector3
		c_sb.add_child(col)
	city_root.add_child(c_sb)

	var cps: Array[Vector3] = [
		origin + Vector3(2.4, 0.4, -100.0),
		origin + Vector3(2.4, 0.4, -172.0),
		origin + Vector3(22.0, 0.4, -195.0),
	]
	var tz: Array[Dictionary] = [
		{"pos": origin + Vector3(2.4, 0.4, -191.0), "dir": "right", "checked": false},
	]
	return {
		"spawn": Transform3D(Basis.IDENTITY, origin + Vector3(2.4, 0.35, -2.0)),
		"checkpoints": cps,
		"turn_zones": tz,
	}


static func build_highway(
	parent: Node3D,
	origin: Vector3,
	load_model_cb: Callable,
	bike: MotorcycleBody,
	traffic_dir: TrafficDirector,
	standalone: bool = true
) -> Dictionary:
	var hw_root := Node3D.new()
	hw_root.name = "IndianHighwayEnv"
	parent.add_child(hw_root)

	var is_standalone := standalone and origin.is_equal_approx(Vector3.ZERO)
	var hw_len: float = 520.0
	var hw_center_z: float = -hw_len * 0.5 + 10.0
	var mats := _create_shared_materials(280.0, hw_len)

	# 4-lane divided National Highway deck (20m wide: -10..+10)
	_make_box_static(hw_root, "HighwayDeck", Vector3(20.0, 0.5, hw_len), origin + Vector3(0.0, -0.25, hw_center_z), mats["asphalt_hw"])

	# Central concrete New Jersey median divider + batched reflective posts
	_make_box_static(hw_root, "MedianDivider", Vector3(0.9, 0.75, hw_len), origin + Vector3(0.0, 0.35, hw_center_z), mats["concrete_median"], "world_obstacle")
	var reflector_positions: Array[Vector3] = []
	for i in range(20):
		var mz: float = -float(i) * 25.0 - 5.0
		reflector_positions.append(origin + Vector3(0.0, 0.90, mz))
	_build_multimesh_boxes(hw_root, "MedianReflectors", Vector3(0.18, 0.35, 0.18), mats["yellow_paint"], reflector_positions)

	# Gravel shoulders on both outer edges + steel crash guardrails
	_make_box_static(hw_root, "ShoulderR", Vector3(2.6, 0.06, hw_len), origin + Vector3(11.2, 0.01, hw_center_z), mats["gravel"], "surface_gravel")
	_make_box_static(hw_root, "ShoulderL", Vector3(2.6, 0.06, hw_len), origin + Vector3(-11.2, 0.01, hw_center_z), mats["gravel"], "surface_gravel")
	_make_box_static(hw_root, "GuardrailR", Vector3(0.22, 0.72, hw_len), origin + Vector3(12.6, 0.36, hw_center_z), mats["steel_rail"], "world_obstacle")
	_make_box_static(hw_root, "GuardrailL", Vector3(0.22, 0.72, hw_len), origin + Vector3(-12.6, 0.36, hw_center_z), mats["steel_rail"], "world_obstacle")

	# Continuous yellow median edge lines & white shoulder lines
	_add_paint_strip(hw_root, Vector3(0.15, 0.02, hw_len), origin + Vector3(0.75, 0.02, hw_center_z), mats["yellow_paint"])
	_add_paint_strip(hw_root, Vector3(0.15, 0.02, hw_len), origin + Vector3(-0.75, 0.02, hw_center_z), mats["yellow_paint"])
	_add_paint_strip(hw_root, Vector3(0.18, 0.02, hw_len), origin + Vector3(9.65, 0.02, hw_center_z), mats["white_paint"])
	_add_paint_strip(hw_root, Vector3(0.18, 0.02, hw_len), origin + Vector3(-9.65, 0.02, hw_center_z), mats["white_paint"])

	# Batched MultiMesh 4-lane dashed dividers (+5.0 and -5.0)
	var hw_dash_positions: Array[Vector3] = []
	for i in range(52):
		var z: float = -float(i) * 10.0
		hw_dash_positions.append(origin + Vector3(5.0, 0.02, z))
		hw_dash_positions.append(origin + Vector3(-5.0, 0.02, z))
	_build_multimesh_boxes(hw_root, "HighwayLaneDashes", Vector3(0.16, 0.02, 4.0), mats["white_paint"], hw_dash_positions)

	# Overhead NHAI green highway sign gantries & roadside NH directional/speed signs
	_build_highway_gantry(hw_root, origin + Vector3(5.25, 0.0, -120.0), mats)
	_build_highway_gantry(hw_root, origin + Vector3(5.25, 0.0, -310.0), mats)
	_place_prop(hw_root, load_model_cb, "props/highway_sign.glb", origin + Vector3(11.2, 0.0, -25.0), 0.0)
	_place_prop(hw_root, load_model_cb, "props/highway_sign.glb", origin + Vector3(11.2, 0.0, -295.0), 0.0)

	# Rumble strips before speed-check / barricade zones & highway exit
	_build_rumble_strip_cluster(hw_root, origin + Vector3(5.1, 0.0, -108.0), 4, mats)
	_build_rumble_strip_cluster(hw_root, origin + Vector3(5.1, 0.0, -320.0), 5, mats)
	_build_rumble_strip_cluster(hw_root, origin + Vector3(5.1, 0.0, -456.0), 4, mats)

	# Police barricade chicane + warning cones + checkpoint booth around Z = -340..-365
	_place_prop(hw_root, load_model_cb, "props/rto_cone.glb", origin + Vector3(1.6, 0.0, -331.0))
	_place_prop(hw_root, load_model_cb, "props/rto_cone.glb", origin + Vector3(2.3, 0.0, -335.5))
	_place_prop(hw_root, load_model_cb, "props/highway_barricade.glb", origin + Vector3(2.8, 0.0, -340.0), 0.0, "world_obstacle")
	_place_prop(hw_root, load_model_cb, "props/rto_cone.glb", origin + Vector3(7.9, 0.0, -357.0))
	_place_prop(hw_root, load_model_cb, "props/rto_cone.glb", origin + Vector3(7.5, 0.0, -361.0))
	_place_prop(hw_root, load_model_cb, "props/highway_barricade.glb", origin + Vector3(7.2, 0.0, -365.0), 0.0, "world_obstacle")
	_build_police_checkpost(hw_root, origin + Vector3(11.1, 0.0, -352.0), mats)

	# Heavy trucks, buses & fast cars in player's 2 lanes (+X)
	_spawn_traffic(hw_root, load_model_cb, "vehicles/indian_truck.glb", "indian_truck", [origin + Vector3(-7.2, 0.0, -65.0), origin + Vector3(-7.2, 0.0, -480.0), origin + Vector3(7.2, 0.0, -480.0), origin + Vector3(7.2, 0.0, -65.0)], 12.5, bike, traffic_dir)
	_spawn_traffic(hw_root, load_model_cb, "vehicles/indian_bus.glb", "indian_bus", [origin + Vector3(-7.2, 0.0, -140.0), origin + Vector3(-7.2, 0.0, -490.0), origin + Vector3(7.2, 0.0, -490.0), origin + Vector3(7.2, 0.0, -140.0)], 17.5, bike, traffic_dir)
	_spawn_traffic(hw_root, load_model_cb, "vehicles/indian_truck.glb", "indian_truck", [origin + Vector3(-3.1, 0.0, -195.0), origin + Vector3(-3.1, 0.0, -485.0), origin + Vector3(3.1, 0.0, -485.0), origin + Vector3(3.1, 0.0, -195.0)], 14.5, bike, traffic_dir)
	_spawn_traffic(hw_root, load_model_cb, "vehicles/indian_car.glb", "indian_car", [origin + Vector3(-3.0, 0.0, -240.0), origin + Vector3(-3.0, 0.0, -495.0), origin + Vector3(3.0, 0.0, -495.0), origin + Vector3(3.0, 0.0, -240.0)], 22.0, bike, traffic_dir)

	# Opposite carriageway (+X) trucks & buses moving +Z (left-hand traffic)
	_spawn_traffic(hw_root, load_model_cb, "vehicles/indian_truck.glb", "indian_truck", [origin + Vector3(7.2, 0.0, -470.0), origin + Vector3(7.2, 0.0, -25.0), origin + Vector3(-7.2, 0.0, -25.0), origin + Vector3(-7.2, 0.0, -470.0)], 14.0, bike, traffic_dir)
	_spawn_traffic(hw_root, load_model_cb, "vehicles/indian_bus.glb", "indian_bus", [origin + Vector3(3.2, 0.0, -420.0), origin + Vector3(3.2, 0.0, -20.0), origin + Vector3(-3.2, 0.0, -20.0), origin + Vector3(-3.2, 0.0, -420.0)], 19.0, bike, traffic_dir)

	# Wrong-side oncoming two-wheelers riding on the +X highway shoulder (with flashing headlight)
	_spawn_traffic(hw_root, load_model_cb, "vehicles/parked_scooter.glb", "wrong_side_scooter", [origin + Vector3(9.1, 0.0, -300.0), origin + Vector3(9.1, 0.0, -40.0)], 8.5, bike, traffic_dir, true)
	_spawn_traffic(hw_root, load_model_cb, "vehicles/parked_scooter.glb", "wrong_side_scooter", [origin + Vector3(9.3, 0.0, -490.0), origin + Vector3(9.3, 0.0, -380.0)], 8.0, bike, traffic_dir, true)

	# End-of-highway barriers (Bug E1: always cap far end; cap behind-spawn only when standalone)
	if is_standalone:
		_build_end_barrier(hw_root, "HighwayBarrierStart", Vector3(25.2, 1.4, 1.0), origin + Vector3(0.0, 0.70, 9.2), load_model_cb, mats)
	_build_end_barrier(hw_root, "HighwayBarrierEnd", Vector3(25.2, 1.4, 1.0), origin + Vector3(0.0, 0.70, -509.2), load_model_cb, mats)

	# T2: invisible layer-3 low-friction road barriers around highway deck + gravel shoulders
	var h_pm := PhysicsMaterial.new()
	h_pm.friction = 0.02
	h_pm.bounce = 0.0
	var h_sb := StaticBody3D.new()
	h_sb.name = "HighwayRoadBarriers"
	h_sb.collision_layer = 4
	h_sb.collision_mask = 0
	h_sb.physics_material_override = h_pm
	h_sb.add_to_group("road_barrier")
	var h_walls: Array = [
		[Vector3(0.36, 1.5, hw_len + 0.8), origin + Vector3(12.5, 0.75, hw_center_z)],
		[Vector3(0.36, 1.5, hw_len + 0.8), origin + Vector3(-12.5, 0.75, hw_center_z)],
		[Vector3(25.8, 1.5, 0.36), origin + Vector3(0.0, 0.75, -509.2)],
	]
	if is_standalone:
		h_walls.append([Vector3(25.8, 1.5, 0.36), origin + Vector3(0.0, 0.75, 9.2)])
	for w: Array in h_walls:
		var col := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = w[0] as Vector3
		col.shape = bx
		col.position = w[1] as Vector3
		h_sb.add_child(col)
	hw_root.add_child(h_sb)

	var cps: Array[Vector3] = [
		origin + Vector3(5.0, 0.4, -160.0),
		origin + Vector3(5.0, 0.4, -352.0),
		origin + Vector3(5.0, 0.4, -470.0),
	]
	var tz: Array[Dictionary] = []
	return {
		"spawn": Transform3D(Basis.IDENTITY, origin + Vector3(3.2, 0.35, 0.0)),
		"checkpoints": cps,
		"turn_zones": tz,
	}


static func _build_city_sidewalks(parent: Node3D, origin: Vector3, mats: Dictionary) -> void:
	# Left sidewalk segments (X = -7.3)
	_make_box_static(parent, "SidewalkL_1", Vector3(3.0, 0.16, 92.0), origin + Vector3(-7.3, 0.08, -36.0), mats["sidewalk"])
	_make_box_static(parent, "SidewalkL_2", Vector3(3.0, 0.16, 89.0), origin + Vector3(-7.3, 0.08, -142.5), mats["sidewalk"])
	_make_box_static(parent, "SidewalkL_3", Vector3(3.0, 0.16, 67.0), origin + Vector3(-7.3, 0.08, -236.5), mats["sidewalk"])
	# Right sidewalk segments (X = +7.3), keeping Z=-130 open for FreeRoam DaldaliGali entry
	_make_box_static(parent, "SidewalkR_1", Vector3(3.0, 0.16, 92.0), origin + Vector3(7.3, 0.08, -36.0), mats["sidewalk"])
	_make_box_static(parent, "SidewalkR_2a", Vector3(3.0, 0.16, 24.0), origin + Vector3(7.3, 0.08, -110.0), mats["sidewalk"])
	_make_box_static(parent, "SidewalkR_2b", Vector3(3.0, 0.16, 48.0), origin + Vector3(7.3, 0.08, -163.0), mats["sidewalk"])
	_make_box_static(parent, "SidewalkR_3", Vector3(3.0, 0.16, 67.0), origin + Vector3(7.3, 0.08, -236.5), mats["sidewalk"])


static func _build_city_intersection(
	parent: Node3D,
	origin: Vector3,
	z_center: float,
	phase_offset: float,
	cross_width: float,
	load_model_cb: Callable,
	lesson_mgr: LessonManager,
	mats: Dictionary
) -> TrafficSignalController:
	var id_num: int = int(absf(z_center))
	# Cross-street asphalt decks split flush at CityRoad edges (X = ±5.8) so nothing overlaps/Z-fights
	var side_w: float = maxf((cross_width - 11.6) * 0.5, 1.0)
	var side_cx: float = 5.8 + side_w * 0.5
	_make_box_static(parent, "CrossRoad_%d_W" % id_num, Vector3(side_w, 0.50, 13.0), origin + Vector3(-side_cx, -0.25, z_center), mats["asphalt_city"])
	_make_box_static(parent, "CrossRoad_%d_E" % id_num, Vector3(side_w, 0.50, 13.0), origin + Vector3(side_cx, -0.25, z_center), mats["asphalt_city"])

	# Cross-street dashed center divider outside the intersection box
	var cross_dash_positions: Array[Vector3] = []
	var half_steps: int = int((cross_width * 0.5 - 7.5) / 5.0)
	for s in range(half_steps):
		var cx: float = 9.0 + float(s) * 5.0
		cross_dash_positions.append(origin + Vector3(cx, 0.015, z_center))
		cross_dash_positions.append(origin + Vector3(-cx, 0.015, z_center))
	_build_multimesh_boxes(parent, "CrossDashes_%d" % id_num, Vector3(2.4, 0.02, 0.16), mats["white_paint"], cross_dash_positions)

	# Stop lines for both directions
	_add_paint_strip(parent, Vector3(5.0, 0.02, 0.35), origin + Vector3(2.8, 0.02, z_center + 7.6), mats["white_paint"])
	_add_paint_strip(parent, Vector3(5.0, 0.02, 0.35), origin + Vector3(-2.8, 0.02, z_center - 7.6), mats["white_paint"])

	# Zebra crosswalk stripes batched via MultiMesh
	var zebra_positions: Array[Vector3] = []
	var zebra_xs: Array[float] = [-4.0, -2.4, -0.8, 0.8, 2.4, 4.0]
	for sx: float in zebra_xs:
		zebra_positions.append(origin + Vector3(sx, 0.02, z_center + 5.8))
		zebra_positions.append(origin + Vector3(sx, 0.02, z_center - 5.8))
	_build_multimesh_boxes(parent, "Crosswalk_%d" % id_num, Vector3(0.65, 0.02, 2.2), mats["white_paint"], zebra_positions)

	# Cycling traffic signal controller + signals + red-light violation sensor
	var ctrl := TrafficSignalController.new()
	ctrl.name = "TrafficSignalController_%d" % id_num
	ctrl.position = origin + Vector3(0.0, 0.0, z_center)
	parent.add_child(ctrl)

	var sig_n := _place_prop(parent, load_model_cb, "props/traffic_signal.glb", origin + Vector3(5.9, 0.0, z_center + 6.5), 0.0)
	var sig_s := _place_prop(parent, load_model_cb, "props/traffic_signal.glb", origin + Vector3(-5.9, 0.0, z_center - 6.5), 180.0)
	ctrl.register_signal_prop(sig_n)
	ctrl.register_signal_prop(sig_s)
	ctrl.attach_red_light_sensor(Vector3(2.8, 1.0, 4.8), Vector3(5.6, 2.4, 2.2))
	ctrl.configure(origin + Vector3(0.0, 0.0, z_center), phase_offset, lesson_mgr)
	return ctrl


static func _build_right_turn_arrow(parent: Node3D, pos: Vector3, mat: StandardMaterial3D) -> void:
	_add_paint_strip(parent, Vector3(0.28, 0.02, 2.4), pos, mat)
	_add_paint_strip(parent, Vector3(1.25, 0.02, 0.28), pos + Vector3(0.55, 0.0, -1.06), mat)
	_add_paint_strip(parent, Vector3(0.55, 0.02, 0.22), pos + Vector3(1.02, 0.0, -0.82), mat, 42.0)
	_add_paint_strip(parent, Vector3(0.55, 0.02, 0.22), pos + Vector3(1.02, 0.0, -1.30), mat, -42.0)


static func _build_end_barrier(
	parent: Node3D,
	bname: String,
	size: Vector3,
	pos: Vector3,
	load_model_cb: Callable,
	mats: Dictionary
) -> void:
	_make_box_static(parent, bname, size, pos, mats["concrete_median"], "world_obstacle")
	var stripe_size := Vector3(size.x * 0.96, 0.28, size.z + 0.04) if size.x > size.z else Vector3(size.x + 0.04, 0.28, size.z * 0.96)
	_add_paint_strip(parent, stripe_size, pos + Vector3(0.0, 0.25, 0.0), mats["yellow_paint"])
	if load_model_cb.is_valid():
		var count := int(maxf(size.x, size.z) / 4.5)
		for i in range(count):
			var offset_x: float = (float(i) - float(count - 1) * 0.5) * 3.8
			var prop_pos := Vector3(pos.x + offset_x, 0.0, pos.z + (-0.9 if pos.z > 0.0 else 0.9))
			_place_prop(parent, load_model_cb, "props/highway_barricade.glb", prop_pos, 0.0, "world_obstacle")


static func _build_bus_shelter(parent: Node3D, pos: Vector3, mats: Dictionary) -> void:
	_make_box_static(parent, "BusShelterRoof", Vector3(1.8, 0.12, 4.6), pos + Vector3(0.0, 2.5, 0.0), mats["bus_shelter_blue"])
	_make_box_static(parent, "BusShelterBack", Vector3(0.12, 2.4, 4.4), pos + Vector3(0.85, 1.25, 0.0), mats["steel_rail"])
	_make_box_static(parent, "BusShelterBench", Vector3(0.45, 0.45, 3.2), pos + Vector3(0.45, 0.32, 0.0), mats["yellow_paint"])


static func _build_highway_gantry(parent: Node3D, pos: Vector3, mats: Dictionary) -> void:
	_make_box_static(parent, "GantryPillarL", Vector3(0.32, 5.4, 0.32), pos + Vector3(-4.85, 2.7, 0.0), mats["steel_rail"], "world_obstacle")
	_make_box_static(parent, "GantryPillarR", Vector3(0.32, 5.4, 0.32), pos + Vector3(4.85, 2.7, 0.0), mats["steel_rail"], "world_obstacle")
	_add_paint_strip(parent, Vector3(10.1, 0.28, 0.28), pos + Vector3(0.0, 5.35, 0.0), mats["steel_rail"])
	_add_paint_strip(parent, Vector3(6.8, 1.65, 0.14), pos + Vector3(0.0, 5.35, 0.18), mats["nh_sign"])


static func _build_rumble_strip_cluster(parent: Node3D, start_pos: Vector3, count: int, mats: Dictionary) -> void:
	for i in range(count):
		var strip_pos := start_pos + Vector3(0.0, 0.03, -float(i) * 1.6)
		_make_box_static(parent, "RumbleStrip_%d" % i, Vector3(8.6, 0.06, 0.32), strip_pos, mats["yellow_paint"], "surface_speed_breaker")


static func _build_police_checkpost(parent: Node3D, pos: Vector3, mats: Dictionary) -> void:
	_make_box_static(parent, "PoliceBoothBase", Vector3(1.8, 2.4, 2.4), pos + Vector3(0.0, 1.2, 0.0), mats["police_white"], "world_obstacle")
	_add_paint_strip(parent, Vector3(1.86, 0.35, 2.46), pos + Vector3(0.0, 1.85, 0.0), mats["bus_shelter_blue"])


static func _create_shared_materials(city_len: float, hw_len: float) -> Dictionary:
	return {
		"asphalt_city": _make_textured_mat(Color(0.20, 0.21, 0.23), TEXTURE_ASPHALT, Vector3(3.0, city_len * 0.12, 1.0), 0.88),
		"asphalt_hw": _make_textured_mat(Color(0.17, 0.18, 0.20), TEXTURE_ASPHALT, Vector3(5.0, hw_len * 0.10, 1.0), 0.86),
		"sidewalk": _make_mat(Color(0.50, 0.50, 0.48), 0.90),
		"concrete_median": _make_mat(Color(0.84, 0.84, 0.80), 0.85),
		"gravel": _make_mat(Color(0.46, 0.39, 0.28), 0.94),
		"steel_rail": _make_mat(Color(0.56, 0.59, 0.63), 0.55),
		"white_paint": _make_mat(Color(0.95, 0.95, 0.95), 0.70),
		"yellow_paint": _make_mat(Color(0.95, 0.78, 0.10), 0.65),
		"nh_sign": _make_textured_mat(Color(1.0, 1.0, 1.0) if ResourceLoader.exists(TEXTURE_HIGHWAY_SIGN) else Color(0.08, 0.45, 0.20), TEXTURE_HIGHWAY_SIGN, Vector3.ONE, 0.55),
		"bus_shelter_blue": _make_mat(Color(0.14, 0.34, 0.62), 0.60),
		"police_white": _make_mat(Color(0.90, 0.90, 0.92), 0.75),
	}


static func _make_mat(color: Color, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	return mat


static func _make_textured_mat(color: Color, tex_path: String, uv_scale: Vector3, roughness: float) -> StandardMaterial3D:
	var mat := _make_mat(color, minf(roughness, 0.78) if tex_path == TEXTURE_ASPHALT else roughness)
	if not tex_path.is_empty() and ResourceLoader.exists(tex_path):
		var tex := load(tex_path) as Texture2D
		if tex != null:
			mat.albedo_texture = tex
			mat.uv1_scale = uv_scale
	if tex_path == TEXTURE_ASPHALT and ResourceLoader.exists("res://assets/textures/pbr/asphalt_normal.png"):
		mat.normal_enabled = true
		mat.normal_texture = load("res://assets/textures/pbr/asphalt_normal.png") as Texture2D
		mat.normal_scale = 0.18
	return mat


static func _build_multimesh_boxes(
	parent: Node3D,
	mm_name: String,
	box_size: Vector3,
	mat: StandardMaterial3D,
	positions: Array[Vector3]
) -> void:
	if positions.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var bm := BoxMesh.new()
	bm.size = box_size
	bm.material = mat
	mm.mesh = bm
	mm.instance_count = positions.size()
	for i in range(positions.size()):
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, positions[i]))
	var inst := MultiMeshInstance3D.new()
	inst.name = mm_name
	inst.multimesh = mm
	parent.add_child(inst)


static func _make_box_static(
	parent: Node3D,
	bname: String,
	size: Vector3,
	pos: Vector3,
	mat: StandardMaterial3D,
	group_tag: String = "",
	rot_deg: Vector3 = Vector3.ZERO
) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = bname
	sb.position = pos
	sb.rotation_degrees = rot_deg
	sb.collision_layer = 1
	if not group_tag.is_empty():
		sb.add_to_group(group_tag)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	sb.add_child(col)

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	sb.add_child(mi)

	parent.add_child(sb)
	return sb


static func _add_paint_strip(
	parent: Node3D,
	size: Vector3,
	pos: Vector3,
	mat: StandardMaterial3D,
	rot_y_deg: float = 0.0
) -> void:
	var mi := MeshInstance3D.new()
	mi.position = pos
	mi.rotation_degrees.y = rot_y_deg
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	parent.add_child(mi)


static func _resolve_model(load_model_cb: Callable, rel_path: String) -> PackedScene:
	if load_model_cb.is_valid():
		return load_model_cb.call(rel_path) as PackedScene
	var full := "res://assets/models/" + rel_path
	if ResourceLoader.exists(full):
		return load(full) as PackedScene
	return null


static func _place_prop(
	parent: Node3D,
	load_model_cb: Callable,
	rel: String,
	pos: Vector3,
	rot_y_deg: float = 0.0,
	group_tag: String = "",
	add_occluder: bool = false
) -> Node3D:
	var ps := _resolve_model(load_model_cb, rel)
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation_degrees.y = rot_y_deg
	if ps != null:
		var inst := ps.instantiate()
		holder.add_child(inst)
	if not group_tag.is_empty():
		var sb := StaticBody3D.new()
		sb.add_to_group(group_tag)
		var col := CollisionShape3D.new()
		var b := BoxShape3D.new()
		if group_tag == "surface_speed_breaker":
			b.size = Vector3(3.6, 0.14, 0.55)
		elif rel.ends_with("indian_bus.glb"):
			b.size = Vector3(2.4, 2.7, 8.6)
		elif rel.ends_with("highway_barricade.glb"):
			b.size = Vector3(1.6, 1.0, 0.55)
		else:
			b.size = Vector3(1.1, 1.2, 1.8)
		col.shape = b
		col.position = Vector3(0.0, b.size.y * 0.5, 0.0)
		sb.add_child(col)
		holder.add_child(sb)
	if add_occluder:
		var occ := OccluderInstance3D.new()
		var box_occ := BoxOccluder3D.new()
		box_occ.size = Vector3(3.8, 5.8, 5.8)
		occ.occluder = box_occ
		occ.position = Vector3(0.0, 2.9, 0.0)
		holder.add_child(occ)
	parent.add_child(holder)
	return holder


static func _spawn_traffic(
	parent: Node3D,
	load_model_cb: Callable,
	rel_model: String,
	vtype: String,
	wps: Array,
	speed_mps: float,
	bike: MotorcycleBody,
	traffic_dir: TrafficDirector,
	is_wrong_side: bool = false
) -> TrafficAgent:
	var typed_wps: Array[Vector3] = []
	for p: Variant in wps:
		typed_wps.append(p as Vector3)
	var ag := TrafficAgent.new()
	parent.add_child(ag)
	ag.setup_vehicle(_resolve_model(load_model_cb, rel_model), vtype, typed_wps, speed_mps, bike, is_wrong_side)
	if traffic_dir != null:
		traffic_dir.register_agent(ag)
	return ag


static func _spawn_hazard(
	parent: Node3D,
	load_model_cb: Callable,
	rel_model: String,
	kind: GaliHazardAI.HazardKind,
	pos: Vector3,
	cross_dir: Vector3,
	bike: MotorcycleBody,
	traffic_dir: TrafficDirector
) -> GaliHazardAI:
	var hz := GaliHazardAI.new()
	hz.position = pos
	parent.add_child(hz)
	hz.setup_hazard(_resolve_model(load_model_cb, rel_model), kind, cross_dir, bike)
	if traffic_dir != null:
		traffic_dir.register_hazard(hz)
	return hz
