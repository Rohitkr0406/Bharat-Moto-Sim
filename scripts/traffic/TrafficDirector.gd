class_name TrafficDirector
extends Node

## Coordinates traffic agents and blind-spot hazards, broadcasting player horn
## and pass-beam signals, checking overtaking clearance, monitoring truck
## blindspot dwell, and reporting safety feedback to the Riding Coach.

signal blindspot_warning(agent: TrafficAgent, zone: String)
signal overtake_clearance_changed(is_clear: bool, details: Dictionary)

const SLEEP_DIST_M: float = 400.0
const WAKE_DIST_M: float = 350.0
const SLEEP_DIST_SQ: float = SLEEP_DIST_M * SLEEP_DIST_M
const WAKE_DIST_SQ: float = WAKE_DIST_M * WAKE_DIST_M
const GRID_CELL_SIZE: float = 24.0
const GRID_INV_CELL: float = 1.0 / GRID_CELL_SIZE

@export var bike_body: MotorcycleBody

var agents: Array[TrafficAgent] = []
var hazards: Array[GaliHazardAI] = []
var use_spatial_grid: bool = true

# Per-tick spatial hash grid (rebuilt once at physics priority -10; zero alloc for cell buckets via pool)
var _grid_cells: Dictionary = {} # Vector2i -> Array[TrafficAgent]
var _grid_bucket_pool: Array = []
var _grid_active_keys: Array[Vector2i] = []
var _grid_dirty: bool = true
var _grid_built_frame: int = -1

var _horn_cooldown: float = 0.0
var _beam_cooldown: float = 0.0
var _prev_high_beam: bool = false
var _last_signal_time: float = -10.0

var _blindspot_warn_cooldown: float = 0.0
var _overtake_warn_cooldown: float = 0.0
var _wrong_side_warn_cooldown: float = 0.0
var _clean_overtake_cooldown: float = 0.0
var _sleep_check_timer: float = 0.0

var _overtake_candidate: TrafficAgent = null
var _overtake_signaled: bool = false

# Enable in release only during a recorded ride.
static var profile_ride := false
static var prof_veh_us: int = 0
static var prof_veh_ticks: int = 0
static var prof_veh_aware_us: int = 0
static var prof_veh_lat_us: int = 0
static var prof_veh_move_us: int = 0
static var prof_veh_sep_us: int = 0
static var prof_haz_us: int = 0
static var prof_haz_ticks: int = 0
static var prof_td_us: int = 0
static var prof_td_frames: int = 0
static var prof_cld_us: int = 0
static var prof_cld_frames: int = 0
static var prof_walkers_us: int = 0
static var prof_recycle_us: int = 0


static func reset_prof_counters() -> void:
	prof_veh_us = 0
	prof_veh_ticks = 0
	prof_veh_aware_us = 0
	prof_veh_lat_us = 0
	prof_veh_move_us = 0
	prof_veh_sep_us = 0
	prof_haz_us = 0
	prof_haz_ticks = 0
	prof_td_us = 0
	prof_td_frames = 0
	prof_cld_us = 0
	prof_cld_frames = 0
	prof_walkers_us = 0
	prof_recycle_us = 0


func _ready() -> void:
	# Rebuild cached peer list & spatial grid before any TrafficAgent._physics_process runs
	process_physics_priority = -10


func _physics_process(_delta: float) -> void:
	if use_spatial_grid:
		rebuild_spatial_grid()


func register_agent(a: TrafficAgent) -> void:
	if a == null:
		return
	if not agents.has(a):
		agents.append(a)
	a.set_director(self)
	_grid_dirty = true


func unregister_agent(a: TrafficAgent) -> void:
	if a == null:
		return
	agents.erase(a)
	if _overtake_candidate == a:
		_overtake_candidate = null
		_overtake_signaled = false
	a.set_director(null)
	_grid_dirty = true


func register_hazard(h: GaliHazardAI) -> void:
	if h == null:
		return
	if not hazards.has(h):
		hazards.append(h)
		h.hazard_evaded_safely.connect(_on_hazard_evaded)
		h.hazard_surprise_triggered.connect(_on_hazard_surprise)


func clear_all() -> void:
	agents.clear()
	hazards.clear()
	_overtake_candidate = null
	_overtake_signaled = false
	_grid_cells.clear()
	_grid_active_keys.clear()
	_grid_dirty = true
	_grid_built_frame = -1


## Reset every registered TrafficAgent and GaliHazardAI (including sleeping ones)
## back to its initial spawn state. Call after resetting the bike, then follow
## with update_sleep_states(true).
func reset_all() -> void:
	_horn_cooldown = 0.0
	_beam_cooldown = 0.0
	_prev_high_beam = false
	_last_signal_time = -10.0
	_blindspot_warn_cooldown = 0.0
	_overtake_warn_cooldown = 0.0
	_wrong_side_warn_cooldown = 0.0
	_clean_overtake_cooldown = 0.0
	_sleep_check_timer = 0.0
	_overtake_candidate = null
	_overtake_signaled = false

	var alive_agents: Array[TrafficAgent] = []
	for a in agents:
		if not is_instance_valid(a):
			continue
		alive_agents.append(a)
		a.reset_to_start()
	agents = alive_agents

	var alive_hazards: Array[GaliHazardAI] = []
	for h in hazards:
		if not is_instance_valid(h):
			continue
		alive_hazards.append(h)
		h.reset_to_start()
	hazards = alive_hazards


func get_sleep_counts() -> Dictionary:
	var a_tot := 0
	var a_slp := 0
	for a in agents:
		if is_instance_valid(a):
			a_tot += 1
			if a.is_sleeping:
				a_slp += 1
	var h_tot := 0
	var h_slp := 0
	for h in hazards:
		if is_instance_valid(h):
			h_tot += 1
			if h.is_sleeping:
				h_slp += 1
	return {
		"agents_total": a_tot,
		"agents_sleeping": a_slp,
		"hazards_total": h_tot,
		"hazards_sleeping": h_slp,
	}


func get_active_agents() -> Array[TrafficAgent]:
	# Prune in-place only when an entry has been freed (zero heap allocations in the hot path!)
	var i := agents.size() - 1
	while i >= 0:
		if not is_instance_valid(agents[i]):
			agents.remove_at(i)
			_grid_dirty = true
		i -= 1
	return agents


func rebuild_spatial_grid() -> void:
	var pf := Engine.get_physics_frames()
	# Return previously used bucket arrays to pool (zero per-tick Array allocations)
	for k: Vector2i in _grid_active_keys:
		var bucket: Array = _grid_cells[k]
		bucket.clear()
		_grid_bucket_pool.append(bucket)
	_grid_cells.clear()
	_grid_active_keys.clear()

	# Prune in-place and insert every valid in-tree registered agent
	var i := agents.size() - 1
	while i >= 0:
		var a := agents[i]
		if not is_instance_valid(a):
			agents.remove_at(i)
			i -= 1
			continue
		if a.is_inside_tree():
			var p := a.global_position
			var cell := Vector2i(int(floor(p.x * GRID_INV_CELL)), int(floor(p.z * GRID_INV_CELL)))
			if _grid_cells.has(cell):
				(_grid_cells[cell] as Array).append(a)
			else:
				var nb: Array
				if not _grid_bucket_pool.is_empty():
					nb = _grid_bucket_pool.pop_back()
				else:
					nb = []
				nb.append(a)
				_grid_cells[cell] = nb
				_grid_active_keys.append(cell)
		i -= 1

	_grid_dirty = false
	_grid_built_frame = pf


func fill_peers_in_radius(pos: Vector3, radius: float, out: Array[TrafficAgent]) -> void:
	out.clear()
	if not use_spatial_grid:
		for a: TrafficAgent in get_active_agents():
			out.append(a)
		return
	if _grid_dirty or _grid_built_frame != Engine.get_physics_frames():
		rebuild_spatial_grid()
	var x0 := int(floor((pos.x - radius) * GRID_INV_CELL))
	var x1 := int(floor((pos.x + radius) * GRID_INV_CELL))
	var z0 := int(floor((pos.z - radius) * GRID_INV_CELL))
	var z1 := int(floor((pos.z + radius) * GRID_INV_CELL))
	for cx: int in range(x0, x1 + 1):
		for cz: int in range(z0, z1 + 1):
			var key := Vector2i(cx, cz)
			if not _grid_cells.has(key):
				continue
			var bucket: Array = _grid_cells[key]
			for b_item in bucket:
				out.append(b_item as TrafficAgent)


## Per-node distance sleep/wake with hysteresis (>400m sleeps, <350m wakes).
## Pass force_immediate=true after spawn, restart, or HUD zone warp so no far
## node executes even a single physics tick.
func update_sleep_states(force_immediate: bool = false) -> void:
	if bike_body == null or not is_instance_valid(bike_body):
		return
	var bike_pos := bike_body.global_position
	var alive_agents: Array[TrafficAgent] = []
	for a in agents:
		if not is_instance_valid(a):
			continue
		alive_agents.append(a)
		if not a.is_inside_tree():
			continue
		var d_sq := a.global_position.distance_squared_to(bike_pos)
		if is_instance_valid(a.stream):
			var pos := a.position
			var key := Vector2i(floori(pos.x / PatnaModularKit.CHUNK_SZ),floori(pos.z / PatnaModularKit.CHUNK_SZ))
			if a.stream.records.has(key) and not a.stream.active.has(key):
				a.set_sleeping(true)
				continue
		if force_immediate:
			a.set_sleeping(d_sq > SLEEP_DIST_SQ)
		elif a.is_sleeping and d_sq < WAKE_DIST_SQ:
			a.set_sleeping(false)
		elif not a.is_sleeping and d_sq > SLEEP_DIST_SQ:
			a.set_sleeping(true)
	if alive_agents.size() != agents.size():
		agents = alive_agents

	var alive_hazards: Array[GaliHazardAI] = []
	for h in hazards:
		if not is_instance_valid(h):
			continue
		alive_hazards.append(h)
		if not h.is_inside_tree():
			continue
		var d_sq := h.global_position.distance_squared_to(bike_pos)
		if force_immediate:
			h.set_sleeping(d_sq > SLEEP_DIST_SQ)
		elif h.is_sleeping and d_sq < WAKE_DIST_SQ:
			h.set_sleeping(false)
		elif not h.is_sleeping and d_sq > SLEEP_DIST_SQ:
			h.set_sleeping(true)
	if alive_hazards.size() != hazards.size():
		hazards = alive_hazards

	if _overtake_candidate != null and (not is_instance_valid(_overtake_candidate) or _overtake_candidate.is_sleeping):
		_overtake_candidate = null
		_overtake_signaled = false


func check_overtaking_clearance(from_pos: Vector3, forward_dir: Vector3, overtake_side: float = 1.0, check_distance: float = 45.0, lane_width: float = 2.6) -> Dictionary:
	var fwd := Vector3(forward_dir.x, 0.0, forward_dir.z)
	if fwd.length_squared() < 0.001:
		fwd = Vector3.FORWARD
	else:
		fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var side_sign := 1.0 if overtake_side >= 0.0 else -1.0
	var corridor_center := side_sign * lane_width

	var closest_dist := check_distance + 20.0
	var closest_blocker: TrafficAgent = null
	var closest_oncoming := false
	var closest_reason := "ok"

	for a in get_active_agents():
		if a.is_sleeping or a.vehicle_type == "parked_scooter":
			continue
		var rel := Vector3(a.global_position.x - from_pos.x, 0.0, a.global_position.z - from_pos.z)
		var long_d := rel.dot(fwd)
		var lat_d := rel.dot(right)
		var a_fwd := a.get_forward_dir()
		var is_oncoming := a.wrong_side or a_fwd.dot(fwd) < -0.45
		var effective_range := check_distance + (14.0 if is_oncoming else 0.0)

		if long_d < -(a.get_half_length() + 3.0) or long_d > effective_range:
			continue
		if absf(lat_d - corridor_center) < (a.get_half_width() + 1.15):
			if long_d < closest_dist:
				closest_dist = long_d
				closest_blocker = a
				closest_oncoming = is_oncoming
				closest_reason = "Oncoming %s" % a.vehicle_type.replace("_", " ") if is_oncoming else "Vehicle (%s)" % a.vehicle_type.replace("_", " ")

	if closest_blocker != null:
		return {
			"clear": false,
			"blocker": closest_blocker,
			"distance": closest_dist,
			"is_oncoming": closest_oncoming,
			"reason": closest_reason,
		}

	return {
		"clear": true,
		"blocker": null,
		"distance": check_distance,
		"is_oncoming": false,
		"reason": "ok",
	}


func _process(delta: float) -> void:
	if bike_body == null:
		return
	var _pt0 := Time.get_ticks_usec() if profile_ride or OS.is_debug_build() else 0

	_horn_cooldown = maxf(0.0, _horn_cooldown - delta)
	_beam_cooldown = maxf(0.0, _beam_cooldown - delta)
	_blindspot_warn_cooldown = maxf(0.0, _blindspot_warn_cooldown - delta)
	_overtake_warn_cooldown = maxf(0.0, _overtake_warn_cooldown - delta)
	_wrong_side_warn_cooldown = maxf(0.0, _wrong_side_warn_cooldown - delta)
	_clean_overtake_cooldown = maxf(0.0, _clean_overtake_cooldown - delta)
	_sleep_check_timer += delta
	if _sleep_check_timer >= 0.25:
		_sleep_check_timer = 0.0
		update_sleep_states(false)

	var bike_pos := bike_body.global_position
	var bike_fwd := -bike_body.global_transform.basis.z
	bike_fwd.y = 0.0
	if bike_fwd.length_squared() < 0.001:
		bike_fwd = Vector3.FORWARD
	else:
		bike_fwd = bike_fwd.normalized()
	var bike_right := bike_fwd.cross(Vector3.UP).normalized()

	var now := Time.get_ticks_msec() * 0.001
	var beam_edge := bike_body.headlight_high_beam and not _prev_high_beam
	_prev_high_beam = bike_body.headlight_high_beam

	if bike_body.horn_pressed and _horn_cooldown <= 0.0:
		_horn_cooldown = 0.25
		_last_signal_time = now
		for a in get_active_agents():
			if not a.is_sleeping:
				a.notify_player_signal(bike_pos, bike_fwd, true, bike_body.headlight_high_beam)
		for h in hazards:
			if is_instance_valid(h) and not h.is_sleeping:
				h.notify_horn(bike_pos)
	elif (beam_edge or (bike_body.headlight_high_beam and _beam_cooldown <= 0.0)):
		_beam_cooldown = 0.45
		_last_signal_time = now
		for a in get_active_agents():
			if not a.is_sleeping:
				a.notify_player_signal(bike_pos, bike_fwd, false, true)

	_monitor_traffic_safety(bike_pos, bike_fwd, bike_right, now)
	if profile_ride or OS.is_debug_build():
		prof_td_us += Time.get_ticks_usec() - _pt0
		prof_td_frames += 1


func _monitor_traffic_safety(bike_pos: Vector3, bike_fwd: Vector3, bike_right: Vector3, now: float) -> void:
	var active := get_active_agents()
	var recently_signaled := (now - _last_signal_time) <= 2.4

	for a in active:
		if a.is_sleeping:
			continue
		# 1. Heavy vehicle blindspot dwell coaching
		if a.is_heavy_vehicle() and a.current_blindspot_zone != "" and a.blindspot_dwell_sec >= 1.1:
			if bike_body.speed_kmh > 8.0 and _blindspot_warn_cooldown <= 0.0 and not recently_signaled:
				_blindspot_warn_cooldown = 6.5
				blindspot_warning.emit(a, a.current_blindspot_zone)
				if a.current_blindspot_zone == "rear":
					bike_body.coach_feedback.emit(
						"truck_blindspot",
						"Heavy vehicle rear blindspot! Drop back or shift to check mirrors before overtaking."
					)
				else:
					bike_body.coach_feedback.emit(
						"truck_blindspot",
						"Truck %s blindspot! Don't linger beside heavy vehicles — pass decisively or drop back." % a.current_blindspot_zone
					)

		var rel := Vector3(a.global_position.x - bike_pos.x, 0.0, a.global_position.z - bike_pos.z)
		var long_d := rel.dot(bike_fwd)
		var lat_d := rel.dot(bike_right)
		var same_dir := a.get_forward_dir().dot(bike_fwd) > 0.45

		# 2. Wrong-side shoulder two-wheeler warning
		if a.wrong_side and long_d > 3.0 and long_d < 34.0 and absf(lat_d) < 5.5:
			if bike_body.speed_kmh > 18.0 and _wrong_side_warn_cooldown <= 0.0:
				_wrong_side_warn_cooldown = 8.0
				bike_body.coach_feedback.emit(
					"wrong_side_ahead",
					"Wrong-side two-wheeler flashing headlights ahead! Ease throttle & keep safe clearance."
				)

		# 3. Track overtaking candidate ahead in player's lane
		if same_dir and a.vehicle_type != "parked_scooter" and long_d > 2.5 and long_d < 16.0 and absf(lat_d) < (a.get_half_width() + 0.9):
			var a_speed := Vector2(a.velocity.x, a.velocity.z).length()
			if bike_body.speed_mps > a_speed + 1.5 or a.is_heavy_vehicle():
				_overtake_candidate = a
				_overtake_signaled = bike_body.left_indicator_on or bike_body.right_indicator_on or bike_body.headlight_high_beam or recently_signaled

	# 4. Overtaking clearance check when player signals or begins passing
	if _overtake_candidate != null and is_instance_valid(_overtake_candidate):
		var cand_rel := Vector3(_overtake_candidate.global_position.x - bike_pos.x, 0.0, _overtake_candidate.global_position.z - bike_pos.z)
		var cand_long := cand_rel.dot(bike_fwd)
		var cand_lat := cand_rel.dot(bike_right)

		if bike_body.left_indicator_on or bike_body.right_indicator_on or bike_body.headlight_high_beam:
			_overtake_signaled = true
			if cand_long > 0.0 and cand_long < 18.0 and bike_body.speed_kmh > 20.0:
				var side := 1.0 if bike_body.right_indicator_on else (-1.0 if bike_body.left_indicator_on else (-1.0 if cand_lat >= 0.0 else 1.0))
				var clearance := check_overtaking_clearance(bike_pos, bike_fwd, side, 42.0, 2.6)
				if not bool(clearance["clear"]) and clearance["blocker"] != _overtake_candidate and _overtake_warn_cooldown <= 0.0:
					_overtake_warn_cooldown = 4.5
					overtake_clearance_changed.emit(false, clearance)
					bike_body.coach_feedback.emit(
						"unsafe_overtake",
						"Unsafe overtake! %s %.0fm ahead — hold lane & check mirrors." % [str(clearance["reason"]), maxf(float(clearance["distance"]), 1.0)]
					)

		# Recognize clean completed pass
		if cand_long < -7.0 and bike_body.speed_kmh > 22.0 and not bike_body.has_crashed:
			if _overtake_signaled and _clean_overtake_cooldown <= 0.0:
				_clean_overtake_cooldown = 8.0
				bike_body.coach_feedback.emit("overtake_clean", "Clean overtake with safe clearance & signal!")
			_overtake_candidate = null
			_overtake_signaled = false
		elif cand_rel.length() > 40.0:
			_overtake_candidate = null
			_overtake_signaled = false


func _on_hazard_evaded(_hname: String) -> void:
	if bike_body != null:
		bike_body.coach_feedback.emit("blind_spot_horn_ok", "Good defensive horn! Blind-spot hazard paused safely.")


func _on_hazard_surprise(_hname: String) -> void:
	if bike_body != null and bike_body.speed_kmh > 18.0:
		bike_body.coach_feedback.emit("blind_spot_surprise", "Sudden pop-out! Brake progressively (70% Front + 30% Rear) & pull Clutch!")
		bike_body.riding_fault.emit("blind_spot_no_horn", {"speed_kmh": bike_body.speed_kmh})
