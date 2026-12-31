extends SceneTree

# Recorded input samples are applied to the default path before the native path.
# The separate test_replay runs the complete rigid body through Jolt.
var failed := false

func check(ok: bool, label: String) -> void:
	if not ok and not failed:
		push_error("Native parity mismatch " + label)
		failed = true

func _initialize() -> void:
	call_deferred("compare")

func compare() -> void:
	var default_bike := MotorcycleBody.new()
	var native_bike := MotorcycleBody.new()
	check(not default_bike.use_native and not default_bike.drivetrain.use_native, "default")
	native_bike.use_native = true
	var a := InputController.new()
	var b := InputController.new()
	a.bike_body = default_bike
	b.bike_body = native_bike
	var ref := default_bike.drivetrain
	var port := native_bike.drivetrain
	check(port.use_native, "pre-physics ignition")
	var dt := 1.0/60.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 918273
	var cases := 0
	var peak := 0.0
	for mode in 64:
		for d in [ref, port]:
			d.reset()
			d.config.kick_only_mode = bool(mode & 32)
			d.set_ignition(bool(mode & 1))
			d.set_kill_switch(bool(mode & 2))
			d.set_side_stand(bool(mode & 4))
			if mode & 8:
				d.shift_down()
			d.set_clutch_lever(float(bool(mode & 16)))
		for i in 52:
			var gas := 0.95 if i < 30 else 0.1
			check(ref.update_electric_starter(dt, i > 0, gas) == port.update_electric_starter(dt, i > 0, gas), "starter")
			check(ref.last_event == port.last_event and ref.starter_cranking == port.starter_cranking and ref._crank_timer == port._crank_timer, "starter state")
		check(ref.attempt_kick_start(0.85,0.1) == port.attempt_kick_start(0.85,0.1), "kick")
	for gear in 6:
		for run in 16:
			for d in [ref, port]:
				d.reset()
				d.current_gear = gear
				d.side_stand_down = false
				d.engine_running = true
				d.engine_rpm = 1100.0 + run*450.0
				d._downshift_mismatch_armed = run % 2 == 1
			for frame in 100:
				var raw := rng.randf_range(-PI,PI)
				var gyro := rng.randf_range(-3,3)
				var speed := rng.randf_range(0,30) if run%3 else 0.1
				var lever := clampf(1.0-frame/70.0,0,1) if run%4 else 0.0
				var gas := rng.randf()
				var grade := rng.randf_range(-0.2,0.2)
				var wheel := speed / ref.config.wheel_radius_m
				var braking := frame>60
				check(absf(a.filter_gyro_roll(raw,dt,gyro)-b.filter_gyro_roll(raw,dt,gyro))<0.000001,"tilt")
				check(absf(a._apply_steer_response(raw,speed*3.6)-b._apply_steer_response(raw,speed*3.6))<0.000001,"steering")
				for d in [ref, port]:
					d.set_clutch_lever(lever)
					d.step(dt,gas,wheel,speed,braking,grade)
				peak = maxf(peak,absf(ref.engine_rpm-port.engine_rpm))
				check(absf(ref.output_wheel_torque_nm-port.output_wheel_torque_nm)<0.0001, "wheel torque")
				check(ref.last_event == port.last_event and ref.last_stall_reason == port.last_stall_reason and ref.rev_mismatch_chirp_count == port.rev_mismatch_chirp_count, "events")
				cases += 1
	var touch := 0.0
	for i in 360:
		var target := [-1.0, 0.0, 1.0, -1.0][(i / 30) % 4] as float
		var reversing := target != 0.0 and signf(touch) != signf(target) and absf(touch) > 0.05
		var next := move_toward(touch, target, (4.0 if target == 0.0 or reversing else 2.0) * dt)
		check(absf(RideRules.touch(target < 0.0, target > 0.0, touch, dt, 2.0, 4.0) - next) < 0.000001, "touch")
		touch = next
	check(peak<0.001,"RPM")
	var tracker := ViolationTracker.new()
	tracker.reset(true)
	tracker.set_rto_section("t_junction")
	tracker.record_fault("missed_indicator")
	tracker.set_rto_section("figure_8")
	tracker.record_fault("collision")
	tracker.record_fault("stall_new_reason")
	tracker.finalize_rto_sections()
	check(tracker.event_log.size() == 3 and tracker.rto_fail_reason == "collision", "first fatal fault")
	check(tracker.get_stall_count() == 1 and tracker.rto_sections.t_junction.score == 60, "RTO score")
	check(RideRules.cow(4,dt,2.0,3.0,true,0.04,2.0)[2] == 5.0, "cow yield")
	check(RideRules.cow(5,dt,10.0,3.0,true,0.04,2.0)[2] == 6.0, "cow clear")
	check(RideRules.sections(4,4)==12 and RideRules.sections(4,5)==132,"four and five CP exams")
	check(RideRules.riding_fault("collision",true,"Sensor_Pole3")=="cone_hit","cone")
	check(RideMath.turn(6.0,"left",false,true)==0 and RideMath.turn(5.9,"left",false,true)==-1,"turn boundary")
	check(RideMath.checkpoint(0,1,true,0.1)==0 and RideMath.checkpoint(0,1,false,4.49)==1,"free roam")
	check(RideRules.crossing(3,true,dt,0.0,3.0,true,0.0,2.0,0.5)[0]==4.2,"dog speed")
	check(RideRules.horn(0.1,0.99,1.0,dt)[3]==1.0,"persistent horn")
	for mode in 192:
		for d in [ref, port]:
			d.reset()
			d.gear_order_idx = mode % 6
			d.current_gear = Drivetrain.GEAR_ORDER[d.gear_order_idx]
			d.engine_running = bool(mode & 8)
			d.side_stand_down = bool(mode & 16)
			d._last_bike_speed_mps = 12.0
			d._last_wheel_angular_vel_rad = 40.0
			d.engine_rpm = 1600.0
			d.set_clutch_lever(1.0 if mode & 32 else 0.0)
			if mode & 64:
				d.shift_up()
			else:
				d.shift_down()
		check(ref.current_gear == port.current_gear and ref.last_event == port.last_event and
			ref.engine_running == port.engine_running and ref._downshift_mismatch_armed == port._downshift_mismatch_armed,
			"gear transition %d" % mode)
	var mix := RideRules.controls(0.1, 0.0, 0.0, 0.0, true, true, true, false, 0.6, 0.1, 0.1, 0.4)
	check(mix[3] == 0.6 and is_equal_approx(mix[4], 0.45) and mix[5] == 1.0 and mix[6] == 0.4, "combined controls")
	var route: Array[Vector3] = [Vector3.ZERO, Vector3(0, 0, -20), Vector3(20, 2, -20)]
	var seg := TrafficSpace.segment(route, 0, 1, Vector3.ZERO, false)
	var hill := PackedFloat64Array([0, 0.06, 0])
	var motion := TrafficSpace.advance_near(seg, Vector3.ZERO, Vector3.ZERO, 10, 10,
		0.1, 0, false, hill, 0, false, false, Vector3.ZERO, Vector2(1, 2))
	check(motion.velocity.is_equal_approx(Vector3(0, 0, -0.65)), "near acceleration")
	var stop := TrafficSpace.advance_near(seg, Vector3.ZERO, Vector3.FORWARD, 10, 10,
		0.1, 0, false, hill, 0, false, false, Vector3(0, 0, -3), Vector2(1, 2))
	check(stop.brake and stop.velocity == Vector3.ZERO, "player in lane")
	var bend := TrafficSpace.segment(route, 0, 1, route[1], false)
	check(bend.current == 2 and bend.previous == 1 and bend.fwd == Vector3.RIGHT, "corner")
	var far_step := TrafficSpace.advance_far(bend, Vector3.RIGHT * 10, 10, true, false, 0.1, 0, 0)
	check(far_step.position.is_equal_approx(Vector3(1, 0.1, -20)), "climbing lane")
	check(TrafficSpace.segment(route, 1, 2, route[2], false).finished, "path end")
	check(TrafficSpace.segment(route, 1, 2, route[2], true).current == 0, "path loop")
	var peers := PackedFloat64Array([0, -5, 1.6, 4, 1, 9, 0])
	for far in [false, true]:
		var decision := TrafficSpace.awareness(peers, Vector3.FORWARD, Vector3.RIGHT, 12, 9, false, INF, 36, far)
		check(decision.leader_cap == 0.0 and decision.hard == far and decision.has_close_peer, "leader stop")
	peers = PackedFloat64Array([0, -32, 1.6, 4, -1, 9, 0])
	check(not TrafficSpace.clear_path(peers, Vector3.FORWARD, Vector3.RIGHT, 0, 22, true), "oncoming passing range")
	check(TrafficSpace.clear_path(peers, Vector3.FORWARD, Vector3.RIGHT, 0, 22, false), "lateral range")
	var evicted: Array[Vector2i] = []
	var todo := RideMath.schedule_cells({Vector2i.ZERO:{},Vector2i.RIGHT:{},Vector2i.LEFT:{}},
		{Vector2i(4,0):true}, Vector2(5,5), 10, 10, 30, true, Vector2i.RIGHT, evicted)
	check(todo.size()==2 and todo[0]==Vector2i.ZERO and todo[1]==Vector2i.LEFT and evicted[0]==Vector2i(4,0), "stream order")
	check(tracker.get_rto_subscores().stalls == 1 and tracker.get_rto_counts().plank_offs == 0, "RTO report")
	var arterial := Population.route(Vector3.ZERO, Vector3(0,0,-18), Vector3(0,0,-255), 3, true, false)
	check(arterial.size() == 4 and arterial[0] == Vector3(3,0,-255) and arterial[2] == Vector3(-3,0,-18), "arterial lane")
	var divided := Population.route(Vector3.ZERO, Vector3.ZERO, Vector3(20,1,0), 2, false, true)
	check(divided.size() == 2 and divided[1] == Vector3(20,1,-2), "divided lane")
	check(Population.vehicle(false, false, 0.82).kind == "indian_truck", "highway vehicle")
	check(Population.vehicle(true, false, 0.31).path == "vehicles/moving_scooter_with_rider.glb", "scooter scene")
	var people: Array[Dictionary] = [{"a":Vector3.ZERO, "b":Vector3.RIGHT*10,
		"t":0.99, "dir":1.0, "speed":1.5, "phase":0.0}]
	Population.walk(people, 0.1, false, Vector3.ZERO, 0)
	check(people[0].dir == -1.0 and people[0].t == 1.0, "walker endpoint")
	Population.walk(people, dt, true, Vector3.RIGHT*10, 12)
	check(people[0].hit and people[0].crash and people[0].dir == 1.0, "pedestrian collision")
	Population.walk(people, dt, true, Vector3.RIGHT*10, 12)
	check(not people[0].hit and people[0].bump_cd > 1.5, "pedestrian cooldown")
	check(not Population.recycle(300, true, true, true, 230), "visible network vehicle")
	check(not Population.recycle(60, true, false, true, 230), "near vehicle")
	check(Population.recycle(61, true, false, true, 230), "finished vehicle")
	var hidden := Population.rank(Vector3.BACK*115, Vector3.ZERO, Vector3.FORWARD, true, 60, 200, 230)
	check(hidden[0] == 130 and hidden[1] == 1, "respawn band")
	check(Population.rank(Vector3.FORWARD*115, Vector3.ZERO, Vector3.FORWARD, true, 60, 200, 230)[0] == -INF, "visible spawn")
	check(Population.warning(2,true,false,false)==1 and Population.warning(4,false,false,false)==0, "horn distance")
	check(Population.hazard(0,false,false,false,false,false,9,15,10,16)==Vector2i(3,-1), "surprise")
	check(Population.hazard(0,false,false,false,true,false,9,15,10,16)==Vector2i(5,1), "prevented")
	check(Population.hazard(0,true,false,false,false,false,12,15,10,16)==Vector2i(2,0), "blocking")
	check(Population.pass_state(Vector3.BACK*8,Vector3.FORWARD,Vector3.RIGHT,23,false,false,false,false).y==1, "pass complete")
	check(Population.coach(Vector3.FORWARD*8,Vector3.FORWARD,Vector3.RIGHT,1,1,5,10,true,false,false,2,true,false)==5, "truck coach")
	print("PARITY starter cases=64 samples=",cases," peak rpm error=",peak)
	a.free()
	b.free()
	default_bike.free()
	native_bike.free()
	quit(1 if failed else 0)
