class_name TrafficAgent
extends CharacterBody3D

## AI vehicle agent for Indian city, Daldali gali, and national highway traffic.
## Supports lane-sharing offsets, sudden auto-rickshaw stops, wrong-side
## two-wheelers, and yielding slightly to the shoulder when the player honks.

@export var vehicle_type: String = "auto_rickshaw"
@export var cruise_speed_mps: float = 7.5
@export var wrong_side: bool = false
@export var loop_path: bool = true

var waypoints: Array[Vector3] = []
var current_wp_idx: int = 0
var lateral_offset: float = 0.0
var _yield_timer: float = 0.0
var _sudden_stop_timer: float = 0.0
var _next_stop_cooldown: float = 12.0
var bike_ref: MotorcycleBody


func _ready() -> void:
	add_to_group("traffic_vehicle")
	collision_layer = 2
	collision_mask = 1


func setup_vehicle(model_scene: PackedScene, p_type: String, p_waypoints: Array[Vector3], p_speed_mps: float, p_bike: MotorcycleBody) -> void:
	vehicle_type = p_type
	waypoints = p_waypoints
	cruise_speed_mps = p_speed_mps
	bike_ref = p_bike
	if waypoints.size() > 0:
		global_position = waypoints[0]
		if waypoints.size() > 1:
			look_at(waypoints[1], Vector3.UP)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	match vehicle_type:
		"indian_truck":
			box.size = Vector3(2.3, 2.8, 7.6)
		"indian_bus":
			box.size = Vector3(2.4, 2.8, 8.8)
		"indian_car":
			box.size = Vector3(1.7, 1.45, 3.8)
		"e_rickshaw":
			box.size = Vector3(1.05, 1.75, 2.4)
		"parked_scooter":
			box.size = Vector3(0.65, 1.1, 1.65)
		_:
			box.size = Vector3(1.28, 1.7, 2.55)
	col.shape = box
	col.position = Vector3(0.0, box.size.y * 0.5, 0.0)
	add_child(col)

	if model_scene != null:
		var inst := model_scene.instantiate()
		add_child(inst)


func notify_player_horn(bike_pos: Vector3) -> void:
	var d := global_position.distance_to(bike_pos)
	if d < 25.0:
		_yield_timer = 2.6


func _physics_process(delta: float) -> void:
	if waypoints.size() < 2 or vehicle_type == "parked_scooter":
		return

	# Auto-rickshaws occasionally pull over / stop unexpectedly in Indian traffic
	if vehicle_type in ["auto_rickshaw", "e_rickshaw"]:
		_next_stop_cooldown -= delta
		if _next_stop_cooldown <= 0.0:
			_sudden_stop_timer = 2.4
			_next_stop_cooldown = randf_range(14.0, 26.0)
	if _sudden_stop_timer > 0.0:
		_sudden_stop_timer -= delta
		velocity = velocity.move_toward(Vector3.ZERO, 12.0 * delta)
		move_and_slide()
		return

	if _yield_timer > 0.0:
		_yield_timer -= delta
		lateral_offset = lerpf(lateral_offset, 0.45, 4.0 * delta)
	else:
		lateral_offset = lerpf(lateral_offset, 0.0, 2.0 * delta)

	var target := waypoints[current_wp_idx]
	var flat_pos := Vector3(global_position.x, target.y, global_position.z)
	var dir := target - flat_pos
	if dir.length() < 1.8:
		current_wp_idx += 1
		if current_wp_idx >= waypoints.size():
			current_wp_idx = 0 if loop_path else waypoints.size() - 1
		target = waypoints[current_wp_idx]
		dir = target - flat_pos

	if dir.length_squared() < 0.01:
		return
	var fwd := dir.normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var desired_dir := (fwd + right * lateral_offset * 0.25).normalized()

	# Slow down if player is directly ahead
	var target_speed := cruise_speed_mps
	if bike_ref != null:
		var to_bike := bike_ref.global_position - global_position
		var dist := to_bike.length()
		if dist < 10.0 and to_bike.normalized().dot(fwd) > 0.78:
			target_speed = 0.0 if dist < 4.5 else cruise_speed_mps * 0.35

	velocity = velocity.move_toward(desired_dir * target_speed, 8.0 * delta)
	velocity.y = 0.0
	if velocity.length_squared() > 0.1:
		var look_target := global_position + desired_dir
		look_at(Vector3(look_target.x, global_position.y, look_target.z), Vector3.UP)
	move_and_slide()
