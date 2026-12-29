extends SceneTree

func _initialize() -> void:
	call_deferred("check")

func check() -> void:
	var bike := MotorcycleBody.new()
	bike.freeze = true
	root.add_child(bike)
	var rig := CockpitAnimator.new()
	rig.bike_body = bike
	bike.add_child(rig)
	await process_frame
	await physics_frame
	rig.toggle_camera()
	bike.rotation.x = 0.4
	rig._update_cameras(0.1)
	var cam := rig.chase_cam
	if cam.get_parent() == bike or absf(cam.global_rotation.x + 0.22) > 0.001:
		quit(1)
		return
	var wall := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	box.shape.size = Vector3(5, 5, 0.2)
	wall.add_child(box)
	wall.position.z = 2.0
	root.add_child(wall)
	await physics_frame
	await physics_frame
	rig._update_cameras(0.1)
	if cam.global_position.z >= 1.9:
		quit(1)
		return
	rig.drag_view(Vector2(5000, 5000))
	rig._update_cameras(0.1)
	if not is_equal_approx(rig.look.x, deg_to_rad(-160)):
		quit(1)
		return
	print("PASS independent pitch, wall, orbit")
	quit()
