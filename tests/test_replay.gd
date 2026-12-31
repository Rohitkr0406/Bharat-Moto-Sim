extends SceneTree

var inputs: Array[Vector4] = []
var trace: Array = []

func _initialize():
	Engine.physics_ticks_per_second = 60
	call_deferred("run")

func run():
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(shape)
	root.add_child(floor_body)
	await physics_frame
	var worst := Vector4.ZERO
	var peak_speed := 0.0
	var peak_lean := 0.0
	for native in [false, true]:
		var bike: MotorcycleBody = MotorcycleBody.new() if native else ReferenceBike.new()
		root.add_child(bike)
		bike.reset_bike(Transform3D(Basis.IDENTITY, Vector3.UP))
		bike.use_native = native
		var d := bike.drivetrain
		d.ignition_on = true
		d.side_stand_down = false
		d.engine_running = true
		d.engine_rpm = 3300
		d.current_gear = 1
		d.gear_order_idx = 0
		for i in 480:
			if not native:
				inputs.append(Vector4(0.62 if i < 370 else 0.0, clampf(1.0-i/140.0,0,1),
					0.32*sin(i/38.0) if i>125 else 0.0, 0.4 if i>390 else 0.0))
			bike.throttle_input = inputs[i].x
			bike.clutch_lever_input = inputs[i].y
			bike.steer_input = inputs[i].z
			bike.rear_brake_input = inputs[i].w
			await physics_frame
			if not native:
				trace.append([bike.position,bike.speed_mps,bike.lean_angle_deg,d.engine_rpm])
				peak_speed = maxf(peak_speed,bike.speed_mps)
				peak_lean = maxf(peak_lean,absf(bike.lean_angle_deg))
			else:
				var ref: Array = trace[i]
				worst = worst.max(Vector4(bike.position.distance_to(ref[0]), absf(bike.speed_mps-ref[1]),
					absf(bike.lean_angle_deg-ref[2]),absf(d.engine_rpm-ref[3])))
		bike.free()
		await physics_frame
	print("60Hz peak m/s ",peak_speed," lean ",peak_lean," errors m,m/s,deg,rpm ",worst)
	quit(0 if peak_speed>4 and peak_lean>1 and worst.x<0.01 and worst.y<0.005 and worst.z<0.01 and worst.w<1 else 1)
