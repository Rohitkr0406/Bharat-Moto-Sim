extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var city := CityLifeDirector.new()
	var td := TrafficDirector.new()
	var bike := MotorcycleBody.new()
	root.add_child(city)
	root.add_child(td)
	root.add_child(bike)
	city.traffic_director = td
	city.bike_ref = bike
	city.build_lanes()
	city._rng.seed = 918273
	for id in Fleet.catalog:
		city.fleet_counts[id] = true
	for i in 41:
		var a := TrafficAgent.new()
		root.add_child(a)
		a.position = Vector3(i % 7 * 32 - 96,0,i / 7 * 32 - 96)
		td.agents.append(a)
		city._spawned_vehicles.append(a)
	var trace := PackedInt32Array()
	var times := PackedInt64Array()
	for i in 400:
		bike.position = Vector3(350*sin(i*0.08),0,200*cos(i*0.075))
		var begin := Time.get_ticks_usec()
		for j in 4:
			var spec := city._pick_edge_spec(i+j,true)
			trace.append(spec.get("lane",-1))
		times.append(Time.get_ticks_usec()-begin)
	times.sort()
	print("PICKS count=",trace.size()," hash=",hash(trace)," median_us=", times[200]," p95_us=",times[380]," max_us=",times[-1])
	# Golden sequence from the pre-optimization selector. Timing is diagnostic.
	quit(0 if trace.size() == 1600 and hash(trace) == 943845712 else 1)
