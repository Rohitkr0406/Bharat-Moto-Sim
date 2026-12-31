class_name GaliHazardAI
extends CharacterBody3D

## Blind-spot & sudden pop-out hazard for Daldali Road (Patna) & City Arterial roads:
## pedestrians, stray cows, stray dogs, and parked car doors.
## Features a 'peek-then-dart' phase for blind-corner pedestrians/dogs,
## persistent-horn reaction for stubborn stray cows blocking half a gali,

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
var _hint_pulse_t: float = 0.0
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
		HazardKind.STRAY_DOG:
			box.size = Vector3(0.35, 0.55, 0.75)
		HazardKind.CAR_DOOR:
			box.size = Vector3(0.85, 1.25, 1.0)
		_:
			box.size = Vector3(0.45, 1.65, 0.45)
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


func set_sleeping(sleep: bool) -> void:
	if is_sleeping == sleep and is_physics_processing() == (not sleep) and is_processing() == (not sleep):
		return
	is_sleeping = sleep
	set_physics_process(not sleep)
	set_process(not sleep)
	if sleep:
		velocity = Vector3.ZERO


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
		return
	var _prof := TrafficDirector.profile_ride or OS.is_debug_build()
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
		return

	_process_pedestrian_or_dog(delta, dist)
	_animate_limbs(delta)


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
	var motion := RideRules.crossing(phase, kind == HazardKind.STRAY_DOG, delta, dist, trigger_distance_m,
		triggered, _moved_dist, cross_distance_m, peek_offset_m)
	_moved_dist = motion[1]
	phase = int(motion[2]) as HazardPhase
	velocity = cross_direction * motion[0]
	if phase == HazardPhase.COMPLETED:
		completed = true
	elif motion[0] != 0.0:
		_safe_look_along(cross_direction)
		move_and_slide()
	elif phase == HazardPhase.PEEKING:
		var to_bike := bike_ref.global_position - global_position
		to_bike.y = 0.0
		if to_bike.length_squared() > 0.04:
			_safe_look_along(to_bike.normalized())


func _process_cow_horn_persistence(delta: float) -> void:
	if _cow_yielded or (_horn_feed_timer <= 0.0 and _cow_horn_accum <= 0.0):
		return
	var state := RideRules.horn(_horn_feed_timer, _cow_horn_accum, cow_persistent_horn_sec, delta)
	_horn_feed_timer = state[0]
	_cow_horn_accum = state[1]
	horn_persistence_progress = state[2]
	if state[3] != 0:
		_cow_yielded = true
		alerted_by_horn = true
		phase = HazardPhase.YIELDING
		if _is_beginner_coach_active() and not _coach_yield_hint_sent:
			_coach_yield_hint_sent = true
			bike_ref.coach_feedback.emit("cow_horn_yield", "Persistent horn worked! Stray cow is clearing the gali.")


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

	var motion := RideRules.cow(phase, delta, dist, trigger_distance_m, triggered, _moved_dist,
		minf(cow_block_distance_m, cross_distance_m))
	if _model_root != null:
		if phase == HazardPhase.YIELDING or phase == HazardPhase.HOLDING:
			_model_root.rotation.y = lerpf(_model_root.rotation.y, 0.0, 6.0 * delta)
		elif phase == HazardPhase.BLOCKING and motion[0] == 0.0:
			if horn_persistence_progress > 0.05:
				_model_root.rotation.y = sin(_hint_pulse_t * 14.0) * 0.10
			else:
				_model_root.rotation.y = lerpf(_model_root.rotation.y, 0.0, 6.0 * delta)
	phase = int(motion[2]) as HazardPhase
	completed = phase == HazardPhase.COMPLETED
	_moved_dist = motion[1]
	velocity = cross_direction * motion[0]
	if motion[0] != 0.0:
		_safe_look_along(-cross_direction if motion[0] < 0.0 else cross_direction)
		move_and_slide()


func _safe_look_along(dir: Vector3) -> void:
	if not is_inside_tree():
		return
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001:
		return
	look_at(global_position + flat.normalized(), Vector3.UP)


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
