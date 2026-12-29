extends SceneTree

func _initialize():
	for free in [false,true]:
		var road := PatnaDrivable.build_from_graph(PatnaMapBuilder._precompute_edge_segments(),free)
		var file := FileAccess.open_compressed("res://assets/patna_%d.bin" % int(free),FileAccess.READ,FileAccess.COMPRESSION_ZSTD)
		var records: Dictionary = file.get_var().chunks
		var samples := 0
		for pk in PatnaRoadGraph.PARKS:
			if not PatnaMapBuilder._park_touches_road(pk.center,pk.size,road):
				continue
			var land := PatnaMapBuilder.park_land(Rect2(pk.center-pk.size*0.5,pk.size),road,records)
			print(pk.name," pieces ",land.size())
			if land.is_empty():
				quit(1)
				return
			for p in land:
				var rect := PatnaDrivable._poly_bounds(p)
				for x in range(floori(rect.position.x),ceili(rect.end.x)):
					for z in range(floori(rect.position.y),ceili(rect.end.y)):
						var point := Vector2(x,z)
						if not Geometry2D.is_point_in_polygon(point,p):
							continue
						samples += 1
						if road.is_inside_drivable(point) or road.distance_to_kerb(point)<0.4:
							push_error(str(point))
							quit(1)
							return
		print("safe samples ",samples)
		if samples==0:
			quit(1)
			return
	quit(0)
