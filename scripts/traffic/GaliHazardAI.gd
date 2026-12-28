class_name GaliHazardAI
extends CharacterBody3D

## Blind-spot & sudden pop-out hazard for Daldali Road (Patna) & City Arterial roads:
## pedestrians, stray cows, stray dogs, and parked car doors.
## Features a 'peek-then-dart' phase for blind-corner pedestrians/dogs,
## persistent-horn reaction for stubborn stray cows blocking half a gali,
## and optional subtle visual hazard ring hints when Beginner Coach is active.

signal hazard_evaded_safely(hazard_name: String)
signal hazard_surprise_triggered(hazard_name: String)

enum HazardKind {
	PEDESTRIAN,
	STRAY_COW,
	STRAY_DOG,
	CAR_DOOR,
}

enum HazardPhase {
	IDLE,
	PEEKING,
	BLOCKING,
	DARTING,
	YIELDING,
	HOLDING,
	COMPLETED,
}

@export var kind: HazardKind = HazardKind.PEDESTRIAN
@export var trigger_distance_m: float = 12.5
@export var peek_distance_m: float = 22.0
@export var peek_offset_m: float = 0.52
@export var cross_direction: Vector3 = Vector3.RIGHT
@export var cross_distance_m: float = 2.6
@export var cow_block_distance_m: float = 1.45
@export var cow_block_start_m: float = 21.0
@export var cow_persistent_horn_sec: float = 0.95
@export var beginner_coach_active: bool = true

var alerted_by_horn: bool = false
var triggered: bool = false
var completed: bool = false
var bike_ref: MotorcycleBody
var phase: HazardPhase = HazardPhase.IDLE
var horn_persistence_progress: float = 0.0
var is_sleeping: bool = false

var _start_pos: Vector3
var _start_rot: Vector3
var _moved_dist: float = 0.0
var _door_pivot: Node3D
var _model_root: Node3D
var _hint_ring: MeshInstance3D
var _hint_ring_mat: StandardMaterial3D
var _hint_pulse_t: float = 0.0
var _base_ring_radius: float = 0.85
var _leg_l: Node3D
var _leg_r: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _head_node: Node3D
var _walk_phase: float = 0.0
var _contact_shadow: MeshInstance3D

var _horn_feed_timer: float = 0.0
var _cow_horn_accum: float = 0.0
var _cow_yielded: bool = false
var _coach_cow_hint_sent: bool = false
var _coach_yield_hint_sent: bool = false


func _ready() -> void:
	add_to_group("gali_hazard")
	collision_layer = 2
	collision_mask = 1
	_start_pos = global_position
	_start_rot = global_rotation


func reset_to_start() -> void:
	if is_inside_tree():
		global_position = _start_pos
		global_rotation = _start_rot
	else:
		position = _start_pos
		rotation = _start_rot
	velocity = Vector3.ZERO
	alerted_by_horn = false
	triggered = false
	completed = false
	phase = HazardPhase.IDLE
	horn_persistence_progress = 0.0
	_moved_dist = 0.0
	_horn_feed_timer = 0.0
	_cow_horn_accum = 0.0
	_cow_yielded = false
	_coach_cow_hint_sent = false
	_coach_yield_hint_sent = false
	_walk_phase = 0.0
	_hint_pulse_t = 0.0
	if _door_pivot != null:
		_door_pivot.rotation.y = 0.0
	if _model_root != null:
		_model_root.rotation.y = 0.0
	if _leg_l != null: _leg_l.rotation.x = 0.0
	if _leg_r != null: _leg_r.rotation.x = 0.0
	if _arm_l != null: _arm_l.rotation.x = 0.0
	if _arm_r != null: _arm_r.rotation.x = 0.0
	if _head_node != null: _head_node.rotation.y = 0.0
	if _hint_ring != null:
		_hint_ring.visible = false


func setup_hazard(model_scene: PackedScene, p_kind: HazardKind, p_cross_dir: Vector3, p_bike: MotorcycleBody) -> void:
	kind = p_kind
	cross_direction = p_cross_dir.normalized() if p_cross_dir.length_squared() > 0.0001 else Vector3.RIGHT
	bike_ref = p_bike
	_start_pos = global_position if is_inside_tree() else position
	_start_rot = global_rotation if is_inside_tree() else rotation

	alerted_by_horn = false
	triggered = false
	completed = false
	phase = HazardPhase.IDLE
	horn_persistence_progress = 0.0
	_moved_dist = 0.0
	_horn_feed_timer = 0.0
	_cow_horn_accum = 0.0
	_cow_yielded = false
	_coach_cow_hint_sent = false
	_coach_yield_hint_sent = false

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	match kind:
		HazardKind.STRAY_COW:
			box.size = Vector3(0.7, 1.35, 1.65)
			_base_ring_radius = 1.28
		HazardKind.STRAY_DOG:
			box.size = Vector3(0.35, 0.55, 0.75)
			_base_ring_radius = 0.78
		HazardKind.CAR_DOOR:
			box.size = Vector3(0.85, 1.25, 1.0)
			_base_ring_radius = 1.10
		_:
			box.size = Vector3(0.45, 1.65, 0.45)
			_base_ring_radius = 0.88
	col.shape = box
	col.position = Vector3(0.0, box.size.y * 0.5, 0.0)
	add_child(col)

	if model_scene != null:
		var inst := model_scene.instantiate()
		add_child(inst)
		_model_root = inst as Node3D
		if kind == HazardKind.CAR_DOOR:
			_door_pivot = inst.find_child("RightFrontDoor", true, false) as Node3D
		elif StaticMeshBatcher.merge_subtree_into_single_mesh(inst as Node3D, "haz|%d" % int(kind), false, 85.0, 1) != null:
			_leg_l = null
			_leg_r = null
			_arm_l = null
			_arm_r = null
			_head_node = null
		else:
			_leg_l = inst.find_child("Leg_L", true, false) as Node3D
			_leg_r = inst.find_child("Leg_R", true, false) as Node3D
			_arm_l = inst.find_child("Arm_L", true, false) as Node3D
			_arm_r = inst.find_child("Arm_R", true, false) as Node3D
			_head_node = inst.find_child("Head", true, false) as Node3D

	if kind != HazardKind.CAR_DOOR:
		_ensure_contact_shadow(box.size)
	_ensure_hint_ring()


func _ensure_contact_shadow(box_size: Vector3) -> void:
	if _contact_shadow != null:
		return
	var tex_path := "res://assets/textures/pbr/contact_shadow.png"
	if not ResourceLoader.exists(tex_path):
		return
	var pm := PlaneMesh.new()
	pm.size = Vector2(maxf(box_size.x * 1.85, 0.85), maxf(box_size.z * 1.65, 0.85))
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(tex_path) as Texture2D
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	pm.material = mat
	_contact_shadow = MeshInstance3D.new()
	_contact_shadow.name = "ContactShadow"
	_contact_shadow.mesh = pm
	_contact_shadow.position = Vector3(0.0, 0.025, 0.0)
	_contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_contact_shadow)


func set_beginner_coach_active(active: bool) -> void:
	beginner_coach_active = active
	if not active and _hint_ring != null:
		_hint_ring.visible = false


func set_sleeping(sleep: bool) -> void:
	if is_sleeping == sleep and is_physics_processing() == (not sleep) and is_processing() == (not sleep):
		return
	is_sleeping = sleep
	set_physics_process(not sleep)
	set_process(not sleep)
	if sleep:
		velocity = Vector3.ZERO
		if _hint_ring != null:
			_hint_ring.visible = false


func notify_horn(bike_pos: Vector3) -> bool:
	if is_sleeping or completed:
		return false

	var d := global_position.distance_to(bike_pos)
	if kind == HazardKind.STRAY_COW:
		if _cow_yielded:
			return false
		# Stubborn stray cows react to horn within 2..26m, requiring sustained honking
		if d <= 26.0 and d >= 2.0:
			_horn_feed_timer = 0.28
			return _cow_yielded
		return false

	if triggered:
		return false
	if d <= 26.0 and d >= 5.0:
		alerted_by_horn = true
		if phase == HazardPhase.PEEKING or phase == HazardPhase.IDLE:
			phase = HazardPhase.HOLDING
		return true
	return false


func _physics_process(delta: float) -> void:
	if is_sleeping or bike_ref == null or completed:
		if _hint_ring != null:
			_hint_ring.visible = false
		return
	var _prof := OS.is_debug_build()
	var _pt0 := Time.get_ticks_usec() if _prof else 0
	_physics_process_impl(delta)
	if _prof:
		TrafficDirector.prof_haz_us += Time.get_ticks_usec() - _pt0
		TrafficDirector.prof_haz_ticks += 1


func _physics_process_impl(delta: float) -> void:

	# Check horn actively
	if bike_ref.horn_pressed:
		notify_horn(bike_ref.global_position)

	var dist := global_position.distance_to(bike_ref.global_position)

	if kind == HazardKind.STRAY_COW:
		_process_cow_horn_persistence(delta)
		_process_stray_cow(delta, dist)
		_update_hint_ring(delta, dist)
		return

	# Early 'peek-then-dart' phase for blind-corner pedestrians & stray dogs
	if not triggered and (kind == HazardKind.PEDESTRIAN or kind == HazardKind.STRAY_DOG):
		if alerted_by_horn:
			phase = HazardPhase.HOLDING
		elif dist <= peek_distance_m and phase == HazardPhase.IDLE:
			phase = HazardPhase.PEEKING

	# Trigger threshold check (preserves preventive horn evasion vs surprise signals)
	if not triggered and dist <= trigger_distance_m:
		triggered = true
		if alerted_by_horn:
			hazard_evaded_safely.emit(name)
			phase = HazardPhase.HOLDING
		else:
			hazard_surprise_triggered.emit(name)
			phase = HazardPhase.DARTING

	if kind == HazardKind.CAR_DOOR:
		if triggered:
			if _door_pivot != null:
				var target_ang := 0.25 if alerted_by_horn else 1.15
				_door_pivot.rotation.y = lerpf(_door_pivot.rotation.y, target_ang, 6.5 * delta)
				if absf(_door_pivot.rotation.y - target_ang) < 0.03:
					phase = HazardPhase.COMPLETED
					completed = true
			elif dist > trigger_distance_m + 6.0:
				phase = HazardPhase.COMPLETED
				completed = true
		_update_hint_ring(delta, dist)
		return

	_process_pedestrian_or_dog(delta, dist)
	_animate_limbs(delta)
	_update_hint_ring(delta, dist)


func _animate_limbs(delta: float) -> void:
	var spd := Vector2(velocity.x, velocity.z).length()
	if spd > 0.15:
		_walk_phase += delta * clampf(spd * 3.8, 3.5, 11.0)
		var sw := sin(_walk_phase) * 0.48
		if _leg_l != null: _leg_l.rotation.x = sw
		if _leg_r != null: _leg_r.rotation.x = -sw
		if _arm_l != null: _arm_l.rotation.x = -sw * 0.72
		if _arm_r != null: _arm_r.rotation.x = sw * 0.72
	else:
		_walk_phase += delta * 1.8
		if _leg_l != null: _leg_l.rotation.x = lerpf(_leg_l.rotation.x, 0.0, 8.0 * delta)
		if _leg_r != null: _leg_r.rotation.x = lerpf(_leg_r.rotation.x, 0.0, 8.0 * delta)
		if _arm_l != null: _arm_l.rotation.x = lerpf(_arm_l.rotation.x, 0.0, 8.0 * delta)
		if _arm_r != null: _arm_r.rotation.x = lerpf(_arm_r.rotation.x, 0.0, 8.0 * delta)
		if _head_node != null:
			_head_node.rotation.y = sin(_walk_phase * 0.7) * 0.18


func _process_pedestrian_or_dog(delta: float, dist: float) -> void:
	if phase == HazardPhase.PEEKING:
		var peek_target := minf(peek_offset_m, cross_distance_m * 0.35)
		if kind == HazardKind.STRAY_DOG:
			peek_target = minf(0.45, cross_distance_m * 0.30)
		if _moved_dist < peek_target:
			var peek_speed := 1.45 if kind == HazardKind.STRAY_DOG else 1.05
			var step_dist := minf(peek_speed * delta, peek_target - _moved_dist)
			_moved_dist += step_dist
			velocity = cross_direction * (step_dist / maxf(delta, 0.0001))
			_safe_look_along(cross_direction)
			move_and_slide()
		else:
			velocity = Vector3.ZERO
			# Subtle attentive look toward oncoming rider while peeking from blind corner
			var to_bike := bike_ref.global_position - global_position
			to_bike.y = 0.0
			if to_bike.length_squared() > 0.04:
				_safe_look_along(to_bike.normalized())
		return

	if phase == HazardPhase.HOLDING:
		# If alerted after peeking out slightly, step back toward edge so rider has clear passage
		if _moved_dist > 0.12:
			var retreat_speed := 0.95
			var step_back := minf(retreat_speed * delta, _moved_dist - 0.10)
			_moved_dist -= step_back
			velocity = -cross_direction * (step_back / maxf(delta, 0.0001))
			_safe_look_along(cross_direction)
			move_and_slide()
		else:
			velocity = Vector3.ZERO
			if triggered and dist > trigger_distance_m + 6.0:
				phase = HazardPhase.COMPLETED
				completed = true
		return

	if phase == HazardPhase.DARTING:
		var dart_speed := 4.2 if kind == HazardKind.STRAY_DOG else 2.45
		if _moved_dist < cross_distance_m:
			var step_dist := minf(dart_speed * delta, cross_distance_m - _moved_dist)
			_moved_dist += step_dist
			velocity = cross_direction * dart_speed
			_safe_look_along(cross_direction)
			move_and_slide()
		else:
			velocity = Vector3.ZERO
			phase = HazardPhase.COMPLETED
			completed = true
		return

	velocity = Vector3.ZERO


func _process_cow_horn_persistence(delta: float) -> void:
	if _cow_yielded:
		return

	if _horn_feed_timer > 0.0:
		_horn_feed_timer = maxf(0.0, _horn_feed_timer - delta)
		_cow_horn_accum += delta
		horn_persistence_progress = clampf(_cow_horn_accum / cow_persistent_horn_sec, 0.0, 1.0)
		if _cow_horn_accum >= cow_persistent_horn_sec:
			_cow_yielded = true
			alerted_by_horn = true
			phase = HazardPhase.YIELDING
			if _is_beginner_coach_active() and not _coach_yield_hint_sent:
				_coach_yield_hint_sent = true
				bike_ref.coach_feedback.emit("cow_horn_yield", "Persistent horn worked! Stray cow is clearing the gali.")
	elif _cow_horn_accum > 0.0:
		# Brief single horn taps decay quickly so rider must hold horn persistently
		_cow_horn_accum = maxf(0.0, _cow_horn_accum - delta * 0.45)
		horn_persistence_progress = clampf(_cow_horn_accum / cow_persistent_horn_sec, 0.0, 1.0)


func _process_stray_cow(delta: float, dist: float) -> void:
	if not _cow_yielded and dist <= cow_block_start_m and phase == HazardPhase.IDLE:
		phase = HazardPhase.BLOCKING
		if _is_beginner_coach_active() and not _coach_cow_hint_sent:
			_coach_cow_hint_sent = true
			bike_ref.coach_feedback.emit("cow_blocking_gali", "Stray cow blocking half the gali! Hold Horn persistently to nudge it aside.")

	if not triggered and dist <= trigger_distance_m:
		triggered = true
		if alerted_by_horn or _cow_yielded:
			hazard_evaded_safely.emit(name)
		else:
			hazard_surprise_triggered.emit(name)

	if phase == HazardPhase.YIELDING:
		if _model_root != null:
			_model_root.rotation.y = lerpf(_model_root.rotation.y, 0.0, 6.0 * delta)
		# Retreat back toward the road shoulder (-cross_direction) to clear the blocked half-gali
		if _moved_dist > 0.08:
			var yield_speed := 1.05
			var step_back := minf(yield_speed * delta, _moved_dist)
			_moved_dist -= step_back
			velocity = -cross_direction * (step_back / maxf(delta, 0.0001))
			_safe_look_along(-cross_direction)
			move_and_slide()
		else:
			velocity = Vector3.ZERO
			phase = HazardPhase.HOLDING
		return

	if phase == HazardPhase.HOLDING:
		if _model_root != null:
			_model_root.rotation.y = lerpf(_model_root.rotation.y, 0.0, 6.0 * delta)
		velocity = Vector3.ZERO
		if triggered and dist > trigger_distance_m + 6.0:
			phase = HazardPhase.COMPLETED
			completed = true
		return

	if phase == HazardPhase.BLOCKING:
		var block_target := minf(cow_block_distance_m, cross_distance_m)
		if _moved_dist < block_target:
			var step_dist := minf(1.15 * delta, block_target - _moved_dist)
			_moved_dist += step_dist
			velocity = cross_direction * 1.15
			_safe_look_along(cross_direction)
			move_and_slide()
		else:
			velocity = Vector3.ZERO
			# Subtle stubborn head-sway when receiving insufficient short honks
			if _model_root != null:
				if horn_persistence_progress > 0.05:
					_model_root.rotation.y = sin(_hint_pulse_t * 14.0) * 0.10
				else:
					_model_root.rotation.y = lerpf(_model_root.rotation.y, 0.0, 6.0 * delta)
			if triggered and dist > trigger_distance_m + 8.0:
				phase = HazardPhase.COMPLETED
				completed = true
		return

	velocity = Vector3.ZERO


func _safe_look_along(dir: Vector3) -> void:
	if not is_inside_tree():
		return
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001:
		return
	look_at(global_position + flat.normalized(), Vector3.UP)


func _ensure_hint_ring() -> void:
	if _hint_ring != null:
		_hint_ring.scale = Vector3(_base_ring_radius, 0.07, _base_ring_radius)
		return
	_hint_ring = MeshInstance3D.new()
	_hint_ring.name = "CoachHintRing"
	_hint_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hint_ring.position = Vector3(0.0, 0.04, 0.0)

	var torus := TorusMesh.new()
	torus.inner_radius = 0.88
	torus.outer_radius = 1.0
	torus.rings = 20
	torus.ring_segments = 6

	_hint_ring_mat = StandardMaterial3D.new()
	_hint_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hint_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hint_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_hint_ring_mat.albedo_color = Color(1.0, 0.72, 0.15, 0.0)
	torus.material = _hint_ring_mat

	_hint_ring.mesh = torus
	_hint_ring.scale = Vector3(_base_ring_radius, 0.07, _base_ring_radius)
	_hint_ring.visible = false
	add_child(_hint_ring)


func _is_beginner_coach_active() -> bool:
	if not beginner_coach_active:
		return false
	if bike_ref != null and bike_ref.has_meta("beginner_coach_enabled"):
		return bool(bike_ref.get_meta("beginner_coach_enabled"))
	if is_inside_tree():
		var tree := get_tree()
		if tree != null and tree.current_scene != null and "_coach_enabled" in tree.current_scene:
			return bool(tree.current_scene.get("_coach_enabled"))
	return true


func _update_hint_ring(delta: float, dist: float) -> void:
	if _hint_ring == null or _hint_ring_mat == null:
		return
	if completed or bike_ref == null or not _is_beginner_coach_active() or dist > 26.0:
		_hint_ring.visible = false
		return

	_hint_ring.visible = true
	_hint_pulse_t += delta
	var pulse := 0.5 + 0.5 * sin(_hint_pulse_t * 3.8)
	var fade := clampf(1.0 - maxf(0.0, dist - 20.0) / 6.0, 0.15, 1.0)

	var col: Color
	if alerted_by_horn or _cow_yielded:
		# Soft mint green confirms hazard acknowledged the horn
		col = Color(0.25, 0.90, 0.45, (0.16 + 0.10 * pulse) * fade)
	elif kind == HazardKind.STRAY_COW and phase == HazardPhase.BLOCKING:
		# Transitions from amber toward green as persistent horn builds up
		var base := Color(1.0, 0.50, 0.12).lerp(Color(0.35, 0.92, 0.45), horn_persistence_progress)
		col = Color(base.r, base.g, base.b, (0.20 + 0.14 * pulse) * fade)
	elif phase == HazardPhase.DARTING:
		# Subtle coral alert during sudden pop-out
		col = Color(1.0, 0.34, 0.16, (0.24 + 0.14 * pulse) * fade)
	else:
		# Subtle warm amber ring while peeking / approaching blind spot
		col = Color(1.0, 0.74, 0.18, (0.16 + 0.12 * pulse) * fade)

	_hint_ring_mat.albedo_color = col
	var s := _base_ring_radius * (0.96 + 0.06 * pulse)
	_hint_ring.scale = Vector3(s, 0.07, s)
