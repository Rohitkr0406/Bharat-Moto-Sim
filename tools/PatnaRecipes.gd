extends PatnaMapBuilder

static func bake(is_free_roam: bool) -> Dictionary:
	var parent := Node3D.new()
	var segs := _precompute_edge_segments()
	var drivable := PatnaDrivable.build_from_graph(segs, is_free_roam)
	var rng := RandomNumberGenerator.new()
	rng.seed = 202612

	# 1. T3 kerb-outline modular frontage placer:
	#    Walks EVERY unified kerb segment (including corners, dead-ends & golambar outer rims!).
	#    Fills by remaining gap width: >=4m main kit, 2-4m narrow modules, <2m textured fillers.
	#    PatnaGapWallsMM flat boxes are DELETED completely.
	var mod_chunk_batches: Dictionary = {}
	var backrow_batches: Dictionary = {}
	var mod_bldg_count := 0
	var narrow_count := 0
	var filler_count := 0
	var placed_obbs: Array[Dictionary] = []
	var fp_grid: Dictionary = {}

	var boxes := {}
	var shop_stats: Dictionary = {}
	var shutter_stats: Dictionary = {"total_closed": 0, "adjacent_same": 0, "counts": [0, 0, 0, 0, 0, 0, 0, 0]}
	var closed_streak_by_road: Dictionary = {}
	var last_shutter_by_road: Dictionary = {}


	# Process longer straight kerb segments first so main 4m bays align cleanly,
	# then curved corner/golambar/dead-end arcs fill smoothly with narrow/filler modules.
	var sorted_kerbs: Array[Dictionary] = drivable.kerb_segments.duplicate()
	sorted_kerbs.sort_custom(func(ka: Dictionary, kb: Dictionary) -> bool:
		return float(ka["len"]) > float(kb["len"])
	)

	for kseg: Dictionary in sorted_kerbs:
		var a: Vector2 = kseg["a"]
		var seg_len: float = float(kseg["len"])
		if seg_len < 0.72:
			continue
		var t_dir: Vector2 = kseg["dir"]
		var n_out: Vector2 = kseg["normal_out"]
		var k_mid: Vector2 = kseg["mid"]
		if _is_on_roundabout_island(k_mid, drivable):
			continue
		if is_free_roam and PatnaDrivable.is_in_west_entry_corridor(k_mid):
			continue

		var near_s := _nearest_road_edge(k_mid, segs)
		var has_shops: bool = bool(near_s.get("has_shops", true))
		var tier: String = str(near_s.get("tier", PatnaRoadGraph.TIER_GALI))
		var is_arterial: bool = (tier == PatnaRoadGraph.TIER_ARTERIAL)
		var is_wide: bool = (is_arterial or tier == PatnaRoadGraph.TIER_MARKET or float(near_s.get("width", 4.4)) >= 7.0)
		var pad: float = (PatnaDrivable.FOOTPATH_OUTER_W + 0.08) if is_wide else (PatnaDrivable.GALI_DRAIN_W + 0.08)
		var road_name := str(near_s.get("name", "Road"))
		var r_key := "%s_%d" % [road_name, int(kseg.get("ring_id", 0))]
		if not shop_stats.has(road_name):
			shop_stats[road_name] = {"has_shops": has_shops, "open": 0, "closed": 0, "residential": 0, "max_closed_streak": 0}
		if not closed_streak_by_road.has(r_key):
			closed_streak_by_road[r_key] = 0
			last_shutter_by_road[r_key] = -1
		var st_entry: Dictionary = shop_stats[road_name]

		var face_yaw := atan2(-n_out.x, -n_out.y)
		var b_basis := Basis(Vector3.UP, face_yaw)
		var ux_v := Vector2(-n_out.y, n_out.x).normalized()

		var cursor := 0.0
		while cursor < seg_len - 0.65:
			var rem := seg_len - cursor
			var candidates: Array = []
			if rem >= 3.85:
				candidates.append({"w": 4.0, "d": 3.85, "kind": "main", "sx": clampf(minf(rem, 4.05) / 4.0, 0.94, 1.03)})
				candidates.append({"w": 2.4, "d": 3.75, "kind": "narrow", "sx": 1.0})
				candidates.append({"w": 1.6, "d": 0.56, "kind": "filler", "sx": 1.0})
			elif rem >= 2.15:
				candidates.append({"w": 2.4, "d": 3.75, "kind": "narrow", "sx": clampf(rem / 2.4, 0.86, 1.15)})
				candidates.append({"w": 1.6, "d": 0.56, "kind": "filler", "sx": clampf(rem / 1.6, 0.90, 1.30)})
			else:
				candidates.append({"w": 1.6, "d": 0.56, "kind": "filler", "sx": clampf(rem / 1.6, 0.45, 1.32)})

			var placed_any := false
			for cand: Dictionary in candidates:
				var kind := str(cand["kind"])
				var sx := float(cand["sx"])
				var cw := float(cand["w"]) * sx
				var cd := float(cand["d"])
				var step_w := minf(cw, rem) if (kind == "filler" and rem < 2.15) else cw
				var bp2 := a + t_dir * (cursor + step_w * 0.5) + n_out * pad
				var cc2 := bp2 + n_out * (cd * 0.5)
				if is_free_roam and PatnaDrivable.is_in_west_entry_corridor(bp2):
					continue
				if _is_near_slice_frontage(bp2, segs):
					continue
				# Keep Samaddar / Subhash / Gandhi Maidan / Shahi parks clear for T5 clipped park walls!
				if _inside_any_park(cc2, 0.35 if kind != "filler" else 0.15):
					continue
				if _inside_any_park(bp2, 0.05):
					continue
				# Ensure zero overlap with drivable road surface at front/back corners
				var f_l := bp2 - t_dir * (cw * 0.44)
				var f_r := bp2 + t_dir * (cw * 0.44)
				var b_l := f_l + n_out * cd
				var b_r := f_r + n_out * cd
				if drivable.distance_to_drivable(bp2) < (pad - 0.18):
					continue
				if drivable.distance_to_drivable(f_l) < (pad - 0.22) or drivable.distance_to_drivable(f_r) < (pad - 0.22):
					continue
				if kind != "filler":
					if drivable.is_inside_drivable(cc2) or drivable.is_inside_drivable(b_l) or drivable.is_inside_drivable(b_r):
						continue
				else:
					if drivable.is_inside_drivable(b_l) or drivable.is_inside_drivable(b_r):
						continue

				var obb := {
					"cx": cc2.x, "cz": cc2.y,
					"ux": ux_v.x, "uz": ux_v.y,
					"hw": cw * 0.5, "hd": cd * 0.5,
					"kind": kind,
					"f_x": bp2.x, "f_z": bp2.y,
				}
				if _fp_grid_overlaps(fp_grid, placed_obbs, obb, 0.08):
					continue

				_fp_grid_insert(fp_grid, placed_obbs, obb)
				var b_origin := Vector3(bp2.x, 0.0, bp2.y)
				var ti: int = rng.randi() % 3
				var c_ix: int = int(floor(bp2.x / PatnaModularKit.CHUNK_SZ))
				var c_iz: int = int(floor(bp2.y / PatnaModularKit.CHUNK_SZ))
				var col_h := 3.0

				if kind == "main":
					var sk := ""
					var gf_scale_y := 1.0
					var shop_h := 3.40
					var si_use := -1
					var shutter_idx := 0
					if has_shops:
						var streak := int(closed_streak_by_road[r_key])
						var is_open := true if streak >= 2 else (rng.randf() < 0.80)
						if is_open:
							closed_streak_by_road[r_key] = 0
							st_entry["open"] = int(st_entry["open"]) + 1
							sk = str(PatnaModularKit.SHOP_OPEN_KEYS[rng.randi() % PatnaModularKit.SHOP_OPEN_KEYS.size()])
							shop_h = 3.60 if sk == "patna_shopfront_open_a" else 3.50
							shutter_idx = (rng.randi() % 4) * 2
						else:
							streak += 1
							closed_streak_by_road[r_key] = streak
							st_entry["closed"] = int(st_entry["closed"]) + 1
							if streak > int(st_entry["max_closed_streak"]):
								st_entry["max_closed_streak"] = streak
							sk = str(PatnaModularKit.SHOP_CLOSED_KEYS[rng.randi() % PatnaModularKit.SHOP_CLOSED_KEYS.size()])
							shop_h = 3.40
							var prev_sh := int(last_shutter_by_road[r_key])
							shutter_idx = rng.randi() % 8
							if shutter_idx == prev_sh:
								shutter_idx = (shutter_idx + 1 + (rng.randi() % 7)) % 8
							last_shutter_by_road[r_key] = shutter_idx
							shutter_stats["total_closed"] = int(shutter_stats["total_closed"]) + 1
							(shutter_stats["counts"] as Array)[shutter_idx] = int((shutter_stats["counts"] as Array)[shutter_idx]) + 1
						si_use = (ti + absi(c_ix) + absi(c_iz)) % 4
					else:
						st_entry["residential"] = int(st_entry["residential"]) + 1
						sk = "patna_upper_arch_a" if rng.randf() < 0.45 else "patna_upper_window_a"
						gf_scale_y = 1.06
						shop_h = 3.20 * gf_scale_y
					var uk := str(PatnaModularKit.UPPER_KEYS[rng.randi() % PatnaModularKit.UPPER_KEYS.size()])
					var rk := str(PatnaModularKit.ROOF_KEYS[rng.randi() % PatnaModularKit.ROOF_KEYS.size()])
					var floors: int = (3 if rng.randf() < 0.55 else 4) if is_arterial else (2 if rng.randf() < 0.45 else (3 if rng.randf() < 0.80 else 4))
					var up_sc := rng.randf_range(0.95, 1.06)
					PatnaModularKit.queue_instance(mod_chunk_batches, b_origin, sk, ti, si_use, Transform3D(b_basis * Basis.from_scale(Vector3(sx, gf_scale_y, 1.0)), b_origin), shutter_idx)
					var yt := shop_h
					for _f: int in range(floors - 1):
						PatnaModularKit.queue_instance(mod_chunk_batches, b_origin, uk, ti, -1, Transform3D(b_basis * Basis.from_scale(Vector3(sx, up_sc, 1.0)), Vector3(bp2.x, yt, bp2.y)))
						yt += 3.20 * up_sc
					PatnaModularKit.queue_instance(mod_chunk_batches, b_origin, rk, ti, -1, Transform3D(b_basis * Basis.from_scale(Vector3(sx, 1.0, 1.0)), Vector3(bp2.x, yt, bp2.y)))
					col_h = yt
					mod_bldg_count += 1
				elif kind == "narrow":
					var n_shop := has_shops and rng.randf() < 0.65
					var n_stem := "patna_narrow_shop_a" if n_shop else "patna_narrow_house_a"
					var n_si := ((ti + absi(c_ix) + absi(c_iz)) % 4) if n_shop else -1
					PatnaModularKit.queue_instance(mod_chunk_batches, b_origin, n_stem, ti, n_si, Transform3D(b_basis * Basis.from_scale(Vector3(sx, 1.0, 1.0)), b_origin))
					var n_floors := 2 if rng.randf() < 0.6 else 1
					var yt_n := 3.40
					var uk_n := "patna_upper_window_a" if rng.randf() < 0.6 else "patna_upper_arch_a"
					for _f: int in range(n_floors):
						PatnaModularKit.queue_instance(mod_chunk_batches, b_origin, uk_n, ti, -1, Transform3D(b_basis * Basis.from_scale(Vector3(0.60 * sx, 0.96, 0.96)), Vector3(bp2.x, yt_n, bp2.y)))
						yt_n += 3.20 * 0.96
					PatnaModularKit.queue_instance(mod_chunk_batches, b_origin, "patna_rooftop_flat_b", ti, -1, Transform3D(b_basis * Basis.from_scale(Vector3(0.60 * sx, 1.0, 0.96)), Vector3(bp2.x, yt_n, bp2.y)))
					col_h = yt_n
					narrow_count += 1
				else:
					var fk := str(PatnaModularKit.FILLER_KEYS[rng.randi() % PatnaModularKit.FILLER_KEYS.size()])
					PatnaModularKit.queue_instance(mod_chunk_batches, b_origin, fk, ti, -1, Transform3D(b_basis * Basis.from_scale(Vector3(sx, 1.0, 1.0)), b_origin))
					col_h = 2.75
					filler_count += 1

				var key := Vector2i((bp2 / PatnaModularKit.CHUNK_SZ).floor())
				if not boxes.has(key):
					boxes[key] = []
				boxes[key].append([Vector3(cc2.x, col_h * 0.5, cc2.y), Vector3(cw, col_h, cd), face_yaw])
				cursor += step_w
				placed_any = true
				break
			if not placed_any:
				cursor += 0.65

	# Automated T3 overlap check (0 overlaps with buildings or drivable road)
	var bldg_overlaps := 0
	var road_overlaps := 0
	for i: int in range(placed_obbs.size()):
		var oa: Dictionary = placed_obbs[i]
		if drivable.is_inside_drivable(Vector2(float(oa["f_x"]), float(oa["f_z"]))):
			road_overlaps += 1
	for ck_k: Vector2i in fp_grid.keys():
		var idxs: Array[int] = fp_grid[ck_k]
		for a_i: int in range(idxs.size()):
			for b_i: int in range(a_i + 1, idxs.size()):
				var ia := idxs[a_i]
				var ib := idxs[b_i]
				if _obb_overlap_2d(placed_obbs[ia], placed_obbs[ib], 0.14):
					bldg_overlaps += 1
	parent.set_meta("patna_t3_stats", {
		"main_bldgs": mod_bldg_count,
		"narrow": narrow_count,
		"fillers": filler_count,
		"overlaps_bldg": bldg_overlaps,
		"overlaps_road": road_overlaps,
		"gap_walls": 0,
	})
	parent.set_meta("patna_shop_stats", shop_stats)
	parent.set_meta("patna_shutter_stats", shutter_stats)

	var chunks := {}
	for key in mod_chunk_batches:
		var modules: Dictionary = mod_chunk_batches[key]
		var props := {}
		for id in modules.keys():
			if id.begins_with("patna_filler_") or id.begins_with("patna_rooftop_"):
				props[id] = modules[id]
				modules.erase(id)
		chunks[key] = {"seed": rng.seed, "modules": modules, "props": props, "boxes": boxes[key]}
	var stats := {}
	for id in parent.get_meta_list():
		stats[id] = parent.get_meta(id)
	parent.free()
	return {"chunks": chunks, "stats":stats}
