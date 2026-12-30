extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var life := CityLifeDirector.new()
	var world := Node3D.new()
	root.add_child(world)
	world.add_child(life)
	life.setup(world, "patna", Vector3.ZERO, null, null, Callable())
	TrafficDirector.reset_prof_counters()
	var cars := life._all_vehicles
	print("Fleet ", life.fleet_counts.keys())
	var worst := 0.0
	var stops := {}
	var angle := 0.0
	var contacts := 0
	var rings := {}
	var dt := 1.0 / 30
	for tick in 9000:
		for car in cars:
			var prev := car.position
			car._physics_process(dt)
			var step := car.position - prev
			if step.length() > 0.005:
				if rad_to_deg(step.angle_to(car.get_forward_dir())) > maxf(10, angle): print("heading ",car.vehicle_type,car.position,step,car.get_forward_dir())
				angle = maxf(angle, rad_to_deg(step.angle_to(car.get_forward_dir())))
			stops[car] = stops.get(car, 0.0) + dt if step.length() < dt * 0.1 else 0.0
			if absf(stops[car] - 20) < 0.01: print("stop ",car.vehicle_type,car.position, car.get_forward_dir())
			worst = maxf(stops[car], worst)
			for node in ["ex_south", "jp_golambar"]:
				var info: Dictionary = PatnaRoadGraph.NODES[node]
				if Vector2(car.position.x,car.position.z).distance_to(info.pos) < info.radius * 0.8:
					rings[node] = true
		for i in cars.size():
			var a := cars[i]
			var p := a.position
			for j in range(i):
				var b := cars[j]
				if p.distance_squared_to(b.position) < 100 and overlap(a,b):
					if contacts % 10 == 0: print("touch ",tick," ",a.vehicle_type,a.position,b.vehicle_type,b.position)
					contacts += 1
	var edges: int = life.network.used_edges()
	print("5min cars=%d edges=%d rings=%d contact_ticks=%d max_stop=%.2f angle=%.2f" % [cars.size(),edges,rings.size(),contacts,worst,angle])
	quit(0 if TrafficDirector.prof_veh_ticks > 0 and TrafficDirector.prof_veh_us > 0 and life.fleet_counts.size() == Fleet.catalog.size() and edges == PatnaRoadGraph.EDGES.size() and rings.size() == 2 and contacts == 0 and angle <= 10 and worst <= 20 else 1)

func overlap(a: TrafficAgent,b: TrafficAgent) -> bool:
	var d := a.position-b.position
	for axis in [a.basis.x,a.basis.z,b.basis.x,b.basis.z]:
		var reach := 0.0
		for c in [a,b]:
			reach += absf(axis.dot(c.basis.x))*c.get_half_width()+absf(axis.dot(c.basis.z))*c.get_half_length()
		if absf(axis.dot(d)) >= reach:
			return false
	return true

