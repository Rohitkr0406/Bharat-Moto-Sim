class_name GaliHazardAI
extends CharacterBody3D

## Blind-spot & sudden pop-out hazard for Daldali Road (Patna) & City Arterial roads:
## pedestrians, stray cows, stray dogs, and parked car doors.
## Responds realistically to preventive Horn blasts within 10-26m!

signal hazard_evaded_safely(hazard_name: String)
signal hazard_surprise_triggered(hazard_name: String)

enum HazardKind {
	PEDESTRIAN,
	STRAY_COW,
	STRAY_DOG,
	CAR_DOOR,
}

@export var kind: HazardKind = HazardKind.PEDESTRIAN
@export var trigger_distance_m: float = 12.5
@export var cross_direction: Vector3 = Vector3.RIGHT
@export var cross_distance_m: float = 2.6

var alerted_by_horn: bool = false
var triggered: bool = false
var completed: bool = false
var bike_ref: MotorcycleBody

var _start_pos: Vector3
var _moved_dist: float = 0.0
var _door_pivot: Node3D


func _ready() -> void:
	add_to_group("gali_hazard")
	collision_layer = 2
	collision_mask = 1
	_start_pos = global_position


func setup_hazard(model_scene: PackedScene, p_kind: HazardKind, p_cross_dir: Vector3, p_bike: MotorcycleBody) -> void:
	kind = p_kind
	cross_direction = p_cross_dir.normalized()
	bike_ref = p_bike
	_start_pos = global_position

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
		if kind == HazardKind.CAR_DOOR:
			_door_pivot = inst.find_child("RightFrontDoor", true, false) as Node3D


func notify_horn(bike_pos: Vector3) -> bool:
	if triggered or completed:
		return false
	var d := global_position.distance_to(bike_pos)
	if d <= 26.0 and d >= 5.0:
		alerted_by_horn = true
		return true
	return false


func _physics_process(delta: float) -> void:
	if bike_ref == null or completed:
		return

	# Check horn actively
	if bike_ref.horn_pressed:
		notify_horn(bike_ref.global_position)

	var dist := global_position.distance_to(bike_ref.global_position)
	if not triggered and dist <= trigger_distance_m:
		triggered = true
		if alerted_by_horn:
			hazard_evaded_safely.emit(name)
		else:
			hazard_surprise_triggered.emit(name)

	if not triggered:
		return

	if kind == HazardKind.CAR_DOOR:
		if _door_pivot != null:
			var target_ang := 0.25 if alerted_by_horn else 1.15
			_door_pivot.rotation.y = lerpf(_door_pivot.rotation.y, target_ang, 6.5 * delta)
		return

	# Alerted pedestrians/dogs pause safely at the edge; cows drift slower
	var move_speed := 0.0
	if alerted_by_horn:
		move_speed = 0.25 if kind == HazardKind.STRAY_COW else 0.0
	else:
		match kind:
			HazardKind.STRAY_DOG:
				move_speed = 4.2
			HazardKind.STRAY_COW:
				move_speed = 1.2
			_:
				move_speed = 2.4

	if move_speed > 0.0 and _moved_dist < cross_distance_m:
		var step_dist := move_speed * delta
		_moved_dist += step_dist
		velocity = cross_direction * move_speed
		look_at(global_position + cross_direction, Vector3.UP)
		move_and_slide()
	else:
		velocity = Vector3.ZERO
		if _moved_dist >= cross_distance_m:
			completed = true
