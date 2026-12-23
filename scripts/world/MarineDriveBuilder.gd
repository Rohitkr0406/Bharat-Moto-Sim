class_name MarineDriveBuilder
extends RefCounted

## Builds the Patna Marine Drive (JP Ganga Path) + JP Setu (Digha Bridge) + Atal Path
## 3D expressway network from MarineDriveRoadGraph with:
## - Dual-tone Ganga river (deep teal-green near bank + olive-brown silty channel)
##   and pale tan-ochre diara sandbanks
## - Multi-span JP Setu grey steel Warren/Pratt through-truss road+rail bridge
## - Iconic ~65m 8-wedge green manicured Digha Rotary + curved bypass slip lanes
## - JP Ganga Path embankment (5m landscaped median, picket fence, palms, Y-shaped
##   LED poles, promenade railing, bamboo-tarp food stalls, south wetland belt)
## - Elevated concrete box-girder viaduct (Collectorate -> PMCH -> NIT Ghat) with
##   teal-blue noise panels, green delineators, PMCH T-spur gore & U-turn cuts
## - Atal Path 4-lane expressway (black/yellow striped median, parallel 2-lane concrete
##   service roads, landscaped trenches, yellow/black railings, Indrapuri flyover,
##   steel truss & VMS LED advisory gantry, 5-7 story beige/terracotta apartments)
## - Zero-culled road markings & CW upward normals (zero Z-fighting!)

const TEXTURE_ASPHALT := "res://assets/textures/asphalt_road.png"
const TEXTURE_ASPHALT_NRM := "res://assets/textures/pbr/asphalt_normal.png"
const TEXTURE_DUST := "res://assets/textures/gali_cobble_dust.png"
const TEXTURE_CONCRETE := "res://assets/textures/pbr/concrete_clean.png"
const TEXTURE_CONCRETE_NRM := "res://assets/textures/pbr/concrete_normal.png"
const TEXTURE_FACADE_APT := "res://assets/textures/pbr/facade_apartment.png"
const TEXTURE_FACADE_APT_NRM := "res://assets/textures/pbr/facade_apartment_normal.png"
const TEXTURE_MEDIAN_BW := "res://assets/textures/pbr/median_bw_stripe.png"
const TEXTURE_MEDIAN_BY := "res://assets/textures/pbr/median_by_stripe.png"
const TEXTURE_GRASS := "res://assets/textures/pbr/grass_mottled.png"
const TEXTURE_GRASS_NRM := "res://assets/textures/pbr/grass_normal.png"
const TEXTURE_SAND := "res://assets/textures/pbr/sand_diara.png"
const TEXTURE_SAND_NRM := "res://assets/textures/pbr/sand_normal.png"
const TEXTURE_WATER_NRM := "res://assets/textures/pbr/water_normal.png"
const TEXTURE_FOLIAGE := "res://assets/textures/pbr/foliage_leaf.png"
const TEXTURE_FOLIAGE_NRM := "res://assets/textures/pbr/foliage_normal.png"

const PALETTE_APARTMENTS: Array[Color] = [
	Color(0.84, 0.78, 0.68), # warm beige residential tower
	Color(0.74, 0.56, 0.44), # terracotta plaster
	Color(0.78, 0.78, 0.76), # off-white hospital/campus block
	Color(0.66, 0.69, 0.72), # modern concrete grey
	Color(0.72, 0.76, 0.70), # pale sage apartment
]


static func build(
	parent: Node3D,
	origin: Vector3,
	load_model_cb: Callable,
	bike: MotorcycleBody,
	traffic_dir: TrafficDirector,
	is_free_roam: bool = false
) -> Dictionary:
	var root := Node3D.new()
	root.name = "MarineDriveWorld" if not is_free_roam else "MarineDriveBranch"
	root.position = origin
	parent.add_child(root)

	var mats := _create_materials()
	var segs := _precompute_segments()

	# 1. Ganga dual-tone river, diara sandbanks, embankment ground & green wetland belt
	_build_river_and_terrain(root, mats)

	# 2. Road ribbons (3D sloped decks + collision slabs), hubs, roundabouts & U-turn cuts
	_build_roads_and_structures(root, mats, segs)

	# 3. JP Setu multi-span steel Warren/Pratt through-truss + parallel rail track deck
	_build_jp_setu_truss(root, mats, segs)

	# 4. Atal Path apartments, PMCH hospital/NIT buildings, food stalls & greenery
	_build_context_and_greenery(root, mats, segs)

	# 5. Overhead blue/green JP Ganga Path gantries, Atal VMS LED gantry & landmark boards
	_build_gantries_and_signs(root, mats)

	# 6. Circulating traffic loops (orbiting roundabouts cleanly) & shoulder/stall hazards
	_populate_traffic_and_hazards(root, load_model_cb, bike, traffic_dir)

	# 7. Living riverfront & expressway dressing: drifting Ganga boats, palm trees,
	#    bougainvillea shrubs, Kurji food stalls, chairs, streetlights & circling birds
	_populate_living_marine_drive(root, load_model_cb, segs)

	# 8. GTA-style live proximity population streaming (30 vehicles + 26 promenade walkers)
	var life_dir := CityLifeDirector.new()
	life_dir.name = "MarineDriveCityLifeDirector"
	root.add_child(life_dir)
	life_dir.setup(root, "marine_drive", origin, bike, traffic_dir, load_model_cb, WorldBuilder.get_density_scale())
	if WorldBuilder.time_of_day == "dusk":
		life_dir.set_dusk_mode(true)

	var spawn := MarineDriveRoadGraph.get_spawn_transform(origin)
	var checkpoints: Array[Vector3] = []
	var turn_zones: Array[Dictionary] = []
	if not is_free_roam:
		# Lesson 10: Marine Drive overtaking + PMCH U-turn route
		for nid: String in ["kurji_park", "lct_ghat", "collectorate_gm_link", "pmch_junction", "nit_ghat_loop"]:
			checkpoints.append(origin + MarineDriveRoadGraph.get_node_pos3(nid) + Vector3(0.0, 0.4, 0.0))
		var pmch_p := MarineDriveRoadGraph.get_node_pos3("pmch_junction")
		turn_zones.append({"pos": origin + pmch_p + Vector3(0.0, 0.4, 0.0), "dir": "right", "checked": false})

	return {
		"spawn": spawn,
		"checkpoints": checkpoints,
		"turn_zones": turn_zones,
	}


static func _precompute_segments() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in MarineDriveRoadGraph.EDGES:
		var a3 := MarineDriveRoadGraph.get_node_pos3(str(e["from"]))
		var b3 := MarineDriveRoadGraph.get_node_pos3(str(e["to"]))
		var a2 := Vector2(a3.x, a3.z)
		var b2 := Vector2(b3.x, b3.z)
		var ab2 := b2 - a2
		var len2 := ab2.length()
		if len2 < 1.0:
			continue
		var dir2 := ab2 / len2
		var right2 := Vector2(-dir2.y, dir2.x)
		out.append({
			"from": str(e["from"]),
			"to": str(e["to"]),
			"name": str(e["name"]),
			"width": float(e["width"]),
			"tier": str(e["tier"]),
			"divided": bool(e.get("divided", false)),
			"has_stalls": bool(e.get("has_stalls", false)),
			"noise_panel": bool(e.get("noise_panel", false)),
			"a3": a3,
			"b3": b3,
			"a2": a2,
			"b2": b2,
			"dir2": dir2,
			"right2": right2,
			"len2": len2,
		})
	return out


static func _create_materials() -> Dictionary:
	var asphalt := _pbr_mat(TEXTURE_ASPHALT, TEXTURE_ASPHALT_NRM, Color(0.74, 0.76, 0.80), 0.76, Vector3.ONE, false, 0.15)
	var dust := _pbr_mat(TEXTURE_SAND, "", Color(0.56, 0.53, 0.46), 0.96, Vector3(0.03, 0.03, 0.03), true, 0.0)

	var noise_mat := _mat(Color(0.10, 0.58, 0.70, 0.62), 0.22)
	noise_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	noise_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var vms_mat := _mat(Color(0.08, 0.09, 0.11), 0.42)

	var ganga_near := _pbr_mat("", TEXTURE_WATER_NRM, Color(0.05, 0.30, 0.36), 0.09, Vector3(0.035, 0.035, 0.035), true, 0.42)
	ganga_near.metallic = 0.26
	var ganga_main := _pbr_mat("", TEXTURE_WATER_NRM, Color(0.24, 0.26, 0.18), 0.12, Vector3(0.025, 0.025, 0.025), true, 0.36)
	ganga_main.metallic = 0.20

	var steel_truss := _mat(Color(0.52, 0.56, 0.60), 0.34)
	steel_truss.metallic = 0.64

	var bldg_apt_mm := _pbr_mat(TEXTURE_FACADE_APT, TEXTURE_FACADE_APT_NRM, Color(1.0, 1.0, 1.0), 0.84, Vector3(0.075, 0.075, 0.075), true, 0.35)
	bldg_apt_mm.vertex_color_use_as_albedo = true

	var win_mat := _mat(Color(0.10, 0.17, 0.26), 0.08)
	win_mat.metallic = 0.84

	return {
		"asphalt": asphalt,
		"service_concrete": _pbr_mat(TEXTURE_CONCRETE, TEXTURE_CONCRETE_NRM, Color(0.70, 0.68, 0.64), 0.88, Vector3(0.16, 0.16, 0.16), true, 0.20),
		"dust": dust,
		"white_paint": _mat(Color(0.96, 0.96, 0.94), 0.68),
		"yellow_paint": _mat(Color(0.96, 0.78, 0.10), 0.62),
		"concrete": _pbr_mat(TEXTURE_CONCRETE, TEXTURE_CONCRETE_NRM, Color(0.80, 0.79, 0.76), 0.84, Vector3(0.18, 0.18, 0.18), true, 0.22),
		"concrete_dark": _pbr_mat(TEXTURE_CONCRETE, TEXTURE_CONCRETE_NRM, Color(0.54, 0.55, 0.56), 0.86, Vector3(0.18, 0.18, 0.18), true, 0.22),
		"median_bw": _pbr_mat(TEXTURE_MEDIAN_BW, TEXTURE_CONCRETE_NRM, Color(0.94, 0.94, 0.94), 0.82, Vector3(0.35, 0.35, 0.35), true, 0.18),
		"median_by": _pbr_mat(TEXTURE_MEDIAN_BY, TEXTURE_CONCRETE_NRM, Color(0.94, 0.92, 0.88), 0.82, Vector3(0.35, 0.35, 0.35), true, 0.18),
		"steel_truss": steel_truss,
		"rail_bed": _mat(Color(0.28, 0.26, 0.24), 0.94),
		"railing_blue": _mat(Color(0.22, 0.44, 0.66), 0.42),
		"railing_yellow": _mat(Color(0.94, 0.74, 0.08), 0.42),
		"fence_slate": _mat(Color(0.22, 0.25, 0.29), 0.48),
		"pole_silver": _mat(Color(0.70, 0.73, 0.76), 0.34),
		"led_glow": _emissive_mat(Color(1.0, 0.94, 0.76), 2.4),
		"delineator_green": _mat(Color(0.14, 0.74, 0.36), 0.46),
		"noise_teal": noise_mat,
		"ganga_near": ganga_near, # sunlit deep teal-green near bank
		"ganga_main": ganga_main, # sunlit silty olive-brown main channel
		"diara_sand": _pbr_mat(TEXTURE_SAND, TEXTURE_SAND_NRM, Color(0.84, 0.76, 0.60), 0.94, Vector3(0.035, 0.035, 0.035), true, 0.18),
		"wetland_grass": _pbr_mat(TEXTURE_GRASS, TEXTURE_GRASS_NRM, Color(0.68, 0.80, 0.60), 0.92, Vector3(0.05, 0.05, 0.05), true, 0.22),
		"turf_dark": _pbr_mat(TEXTURE_GRASS, TEXTURE_GRASS_NRM, Color(0.58, 0.78, 0.52), 0.90, Vector3(0.08, 0.08, 0.08), true, 0.22),
		"turf_light": _pbr_mat(TEXTURE_GRASS, TEXTURE_GRASS_NRM, Color(0.80, 0.90, 0.66), 0.90, Vector3(0.08, 0.08, 0.08), true, 0.22),
		"tree_trunk": _mat(Color(0.32, 0.22, 0.14), 0.92),
		"tree_leaf": _pbr_mat(TEXTURE_FOLIAGE, TEXTURE_FOLIAGE_NRM, Color(0.68, 0.86, 0.58), 0.86, Vector3(0.38, 0.38, 0.38), true, 0.28),
		"sign_blue": _mat(Color(0.08, 0.30, 0.66), 0.46), # JP Ganga Path blue gantry
		"sign_green": _mat(Color(0.06, 0.42, 0.22), 0.46), # exit directional gantry
		"vms_black": vms_mat,
		"stall_tarp_orange": _mat(Color(0.86, 0.44, 0.12), 0.78),
		"stall_tarp_blue": _mat(Color(0.16, 0.44, 0.74), 0.78),
		"bamboo": _mat(Color(0.58, 0.45, 0.26), 0.88),
		"bldg_white": _mat(Color(1.0, 1.0, 1.0), 0.84),
		"bldg_apt_mm": bldg_apt_mm,
		"win_dark": win_mat,
	}


static func _pbr_mat(albedo_path: String, normal_path: String, tint: Color, rough: float, uv_scale: Vector3, triplanar: bool, normal_scale: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = rough
	if not albedo_path.is_empty() and ResourceLoader.exists(albedo_path):
		m.albedo_texture = load(albedo_path) as Texture2D
	if not normal_path.is_empty() and ResourceLoader.exists(normal_path):
		m.normal_enabled = true
		m.normal_texture = load(normal_path) as Texture2D
		m.normal_scale = normal_scale
	m.uv1_scale = uv_scale
	m.uv1_triplanar = triplanar
	if triplanar:
		m.uv1_world_triplanar = true
		m.uv1_triplanar_sharpness = 6.0
	return m


static func _mat(col: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	return m


static func _emissive_mat(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.roughness = 0.25
	return m


static func _build_river_and_terrain(parent: Node3D, mats: Dictionary) -> void:
	# 1. South city embankment & Atal Path base terrain collider (top EXACTLY at Y=0.0)
	var sb := StaticBody3D.new()
	sb.name = "MarineDriveGroundCollider"
	sb.position = Vector3(760.0, -0.5, 620.0)
	sb.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(2600.0, 1.0, 1480.0)
	cs.shape = bx
	sb.add_child(cs)
	parent.add_child(sb)

	# Visual dusty urban south ground (-0.09m below roads)
	_make_plane(parent, "MarineDriveSouthTerrain", Vector2(2600.0, 1480.0), Vector3(760.0, -0.09, 620.0), mats["dust"])

	# Wide green wetland/scrub belt between Kurji/LCT embankment & Bankipur-Danapur Marg
	_make_plane(parent, "MarineDriveWetlandBelt", Vector2(960.0, 260.0), Vector3(540.0, -0.04, 340.0), mats["wetland_grass"])

	# 2. Ganga River dual-tone animated shader water north of Marine Drive (Y = -5.5m)
	var ganga_mat: Material = mats["ganga_near"]
	if ResourceLoader.exists("res://assets/shaders/ganga_water.gdshader"):
		var sm := ShaderMaterial.new()
		sm.shader = load("res://assets/shaders/ganga_water.gdshader") as Shader
		if ResourceLoader.exists(TEXTURE_WATER_NRM):
			sm.set_shader_parameter("water_normal", load(TEXTURE_WATER_NRM) as Texture2D)
		if WorldBuilder.time_of_day == "dusk":
			sm.set_shader_parameter("sky_tint", Color(0.92, 0.48, 0.28, 1.0))
			sm.set_shader_parameter("shallow_color", Color(0.06, 0.16, 0.24, 1.0))
			sm.set_shader_parameter("deep_color", Color(0.14, 0.12, 0.14, 1.0))
		ganga_mat = sm
	_make_plane(parent, "MarineDriveGangaNear", Vector2(2900.0, 900.0), Vector3(740.0, -5.5, -420.0), ganga_mat)

	# Broad pale tan-ochre diara sandbanks north of channel & beneath JP Setu
	_make_plane(parent, "MarineDriveDiaraWest", Vector2(460.0, 210.0), Vector3(-240.0, -4.95, -420.0), mats["diara_sand"])
	_make_plane(parent, "MarineDriveDiaraMid", Vector2(580.0, 180.0), Vector3(680.0, -4.95, -240.0), mats["diara_sand"])
	_make_plane(parent, "MarineDriveDiaraEast", Vector2(520.0, 195.0), Vector3(1480.0, -4.95, -180.0), mats["diara_sand"])


static func _make_plane(parent: Node3D, pname: String, sz: Vector2, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = pname
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 0.0
	var pm := PlaneMesh.new()
	pm.size = sz
	pm.material = mat
	mi.mesh = pm
	parent.add_child(mi)


static func _build_roads_and_structures(parent: Node3D, mats: Dictionary, segs: Array[Dictionary]) -> void:
	var st_road := SurfaceTool.new(); st_road.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_service := SurfaceTool.new(); st_service.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_white := SurfaceTool.new(); st_white.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_yellow := SurfaceTool.new(); st_yellow.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_median_grass := SurfaceTool.new(); st_median_grass.begin(Mesh.PRIMITIVE_TRIANGLES)

	var concrete_xforms: Array[Transform3D] = []
	var rail_blue_xforms: Array[Transform3D] = []
	var rail_yellow_xforms: Array[Transform3D] = []
	var fence_xforms: Array[Transform3D] = []
	var delineator_xforms: Array[Transform3D] = []
	var pole_xforms: Array[Transform3D] = []
	var lamp_xforms: Array[Transform3D] = []
	var noise_xforms: Array[Transform3D] = []
	var pier_xforms: Array[Transform3D] = []
	var stripe_yellow_xforms: Array[Transform3D] = []
	var palm_trunk_xforms: Array[Transform3D] = []
	var palm_leaf_xforms: Array[Transform3D] = []

	for s: Dictionary in segs:
		var a3: Vector3 = s["a3"]
		var b3: Vector3 = s["b3"]
		var a2: Vector2 = s["a2"]
		var b2: Vector2 = s["b2"]
		var dir2: Vector2 = s["dir2"]
		var right2: Vector2 = s["right2"]
		var w: float = float(s["width"])
		var hw: float = w * 0.5
		var seg_len: float = float(s["len2"])
		var tier: String = str(s["tier"])
		var is_div: bool = bool(s["divided"])
		var is_elev: bool = (a3.y > 0.2 or b3.y > 0.2)
		var is_svc: bool = (tier == MarineDriveRoadGraph.TIER_SERVICE)
		var yaw: float = atan2(dir2.x, dir2.y)
		var dy: float = b3.y - a3.y
		var slope_pitch: float = -atan2(dy, seg_len)
		var basis_slope := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, slope_pitch)

		var from_kind := str(MarineDriveRoadGraph.NODES[s["from"]].get("kind", ""))
		var to_kind := str(MarineDriveRoadGraph.NODES[s["to"]].get("kind", ""))
		var trim_a: float = float(MarineDriveRoadGraph.NODES[s["from"]].get("radius", 22.0)) if from_kind in ["roundabout", "loop"] else (12.0 if from_kind == "uturn" else 2.0)
		var trim_b: float = float(MarineDriveRoadGraph.NODES[s["to"]].get("radius", 22.0)) if to_kind in ["roundabout", "loop"] else (12.0 if to_kind == "uturn" else 2.0)

		# Sloped or elevated asphalt/concrete ribbon
		var target_st := st_service if is_svc else st_road
		_add_sloped_quad(target_st, a3, b3, right2, hw, 0.0, 0.16, 0.12)

		# Solid tilted physics collision slab for elevated bridges, viaducts, flyovers & ramps!
		if is_elev:
			var full_len: float = a3.distance_to(b3)
			var mid3: Vector3 = (a3 + b3) * 0.5
			var sb := StaticBody3D.new()
			sb.collision_layer = 1
			sb.position = mid3 + Vector3(0.0, -0.45, 0.0)
			sb.transform.basis = basis_slope
			var col := CollisionShape3D.new()
			var bx := BoxShape3D.new()
			bx.size = Vector3(w + 1.0, 0.9, full_len)
			col.shape = bx
			sb.add_child(col)
			parent.add_child(sb)

			# Concrete box-girder underside beam
			concrete_xforms.append(Transform3D(basis_slope * Basis.from_scale(Vector3(w + 0.4, 0.85, full_len)), mid3 + Vector3(0.0, -0.44, 0.0)))

			# Supporting viaduct / bridge concrete piers
			var pd: float = 28.0
			while pd < seg_len - 18.0:
				var pf: float = pd / seg_len
				var pp := a3.lerp(b3, pf)
				var pier_base := -5.8 if tier == MarineDriveRoadGraph.TIER_BRIDGE else -0.2
				var pier_h: float = maxf(pp.y - pier_base, 1.0)
				if tier == MarineDriveRoadGraph.TIER_BRIDGE:
					pier_xforms.append(Transform3D(Basis.from_scale(Vector3(2.2, pier_h, 2.2)), Vector3(pp.x, pier_base + pier_h * 0.5, pp.z)))
				else:
					pier_xforms.append(Transform3D(Basis.from_scale(Vector3(1.6, pier_h, 1.6)), Vector3(pp.x, pier_base + pier_h * 0.5, pp.z)))
				pd += 36.0

		# Lane markings (+0.028m strictly clear of deck — zero Z-fighting!)
		var edge_off: float = hw - 0.30
		if seg_len > trim_a + trim_b + 4.0:
			var ma3 := a3.lerp(b3, trim_a / seg_len)
			var mb3 := a3.lerp(b3, 1.0 - trim_b / seg_len)
			_add_sloped_strip(st_white, ma3, mb3, right2, edge_off, 0.16, 0.028)
			_add_sloped_strip(st_white, ma3, mb3, right2, -edge_off, 0.16, 0.028)

			if is_div:
				var med_hw: float = 2.5 if tier == MarineDriveRoadGraph.TIER_EXPRESSWAY else 0.55
				_add_sloped_strip(st_yellow, ma3, mb3, right2, med_hw + 0.15, 0.15, 0.028)
				_add_sloped_strip(st_yellow, ma3, mb3, right2, -(med_hw + 0.15), 0.15, 0.028)
				# Dashed lane dividers on each 2-lane carriageway
				var lane_off: float = med_hw + (hw - med_hw) * 0.5
				var dp: float = trim_a + 4.0
				while dp + 4.0 < seg_len - trim_b - 4.0:
					var d0 := a3.lerp(b3, dp / seg_len)
					var d1 := a3.lerp(b3, (dp + 3.8) / seg_len)
					_add_sloped_strip(st_white, d0, d1, right2, lane_off, 0.15, 0.028)
					_add_sloped_strip(st_white, d0, d1, right2, -lane_off, 0.15, 0.028)
					dp += 10.5

		# Divided medians, fences, delineators, Y-shaped LED poles & guardrails (with open U-turn gaps!)
		if is_div and seg_len > trim_a + trim_b + 12.0:
			var d_start: float = trim_a + 2.0
			var d_end: float = trim_b + 2.0
			var div_len: float = seg_len - d_start - d_end
			var dm0 := a3.lerp(b3, d_start / seg_len)
			var dm1 := a3.lerp(b3, (seg_len - d_end) / seg_len)
			var dm_mid := (dm0 + dm1) * 0.5

			if tier == MarineDriveRoadGraph.TIER_EXPRESSWAY:
				# 5m wide landscaped central median + black/white curb + picket fence + young palms
				_add_sloped_quad(st_median_grass, dm0, dm1, right2, 2.35, 0.18, 0.2, 0.2)
				concrete_xforms.append(Transform3D(basis_slope * Basis.from_scale(Vector3(0.28, 0.34, div_len)), dm_mid + Vector3(right2.x * 2.4, 0.17, right2.y * 2.4)))
				concrete_xforms.append(Transform3D(basis_slope * Basis.from_scale(Vector3(0.28, 0.34, div_len)), dm_mid + Vector3(-right2.x * 2.4, 0.17, -right2.y * 2.4)))
				fence_xforms.append(Transform3D(basis_slope * Basis.from_scale(Vector3(0.08, 0.95, div_len)), dm_mid + Vector3(0.0, 0.72, 0.0)))
				_add_solid_median_box(parent, dm_mid + Vector3(0.0, 0.45, 0.0), Vector3(4.9, 0.9, div_len), basis_slope)
				var pt_d: float = d_start + 14.0
				while pt_d < seg_len - d_end - 12.0:
					var pp := a3.lerp(b3, pt_d / seg_len)
					palm_trunk_xforms.append(Transform3D(Basis.from_scale(Vector3(0.18, 2.8, 0.18)), pp + Vector3(0.0, 1.5, 0.0)))
					palm_leaf_xforms.append(Transform3D(Basis.from_scale(Vector3(1.5, 1.1, 1.5)), pp + Vector3(0.0, 3.1, 0.0)))
					pt_d += 28.0
			else:
				# Narrow ~1m concrete New Jersey median barrier (Viaduct / JP Setu / Atal Path)
				concrete_xforms.append(Transform3D(basis_slope * Basis.from_scale(Vector3(0.85, 0.85, div_len)), dm_mid + Vector3(0.0, 0.42, 0.0)))
				_add_solid_median_box(parent, dm_mid + Vector3(0.0, 0.42, 0.0), Vector3(0.85, 0.85, div_len), basis_slope)
				if tier == MarineDriveRoadGraph.TIER_ATAL_MAIN or tier == MarineDriveRoadGraph.TIER_ATAL_FLYOVER:
					stripe_yellow_xforms.append(Transform3D(basis_slope * Basis.from_scale(Vector3(0.90, 0.22, div_len)), dm_mid + Vector3(0.0, 0.56, 0.0)))
				# Green flexible delineator posts along median
				var dd: float = d_start + 8.0
				while dd < seg_len - d_end - 8.0:
					var dp3 := a3.lerp(b3, dd / seg_len)
					delineator_xforms.append(Transform3D(Basis.from_scale(Vector3(0.10, 0.72, 0.10)), dp3 + Vector3(0.0, 1.18, 0.0)))
					dd += 18.0

			# Tall Y-shaped double-arm curved LED poles down center median
			var ld: float = d_start + 18.0
			while ld < seg_len - d_end - 14.0:
				var lp3 := a3.lerp(b3, ld / seg_len)
				pole_xforms.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(0.16, 8.2, 0.16)), lp3 + Vector3(0.0, 4.1, 0.0)))
				pole_xforms.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(3.4, 0.14, 0.16)), lp3 + Vector3(0.0, 8.15, 0.0)))
				lamp_xforms.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(0.55, 0.10, 0.30)), lp3 + Vector3(-right2.x * 1.55, 8.08, -right2.y * 1.55)))
				lamp_xforms.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(0.55, 0.10, 0.30)), lp3 + Vector3(right2.x * 1.55, 8.08, right2.y * 1.55)))
				ld += 44.0

		# Outer railings, parapets & teal translucent PMCH noise panels
		if tier == MarineDriveRoadGraph.TIER_EXPRESSWAY or tier == MarineDriveRoadGraph.TIER_VIADUCT or tier == MarineDriveRoadGraph.TIER_BRIDGE:
			var full_len_o: float = a3.distance_to(b3)
			var mid_o := (a3 + b3) * 0.5
			# North side (-right2 or +right2 facing Ganga): blue-grey steel/cable promenade railing
			rail_blue_xforms.append(Transform3D(basis_slope * Basis.from_scale(Vector3(0.16, 1.05, full_len_o)), mid_o + Vector3(-right2.x * (hw + 0.15), 0.52, -right2.y * (hw + 0.15))))
			# South side parapet
			concrete_xforms.append(Transform3D(basis_slope * Basis.from_scale(Vector3(0.32, 0.90, full_len_o)), mid_o + Vector3(right2.x * (hw + 0.18), 0.45, right2.y * (hw + 0.18))))
			if bool(s["noise_panel"]):
				noise_xforms.append(Transform3D(basis_slope * Basis.from_scale(Vector3(0.10, 2.25, full_len_o)), mid_o + Vector3(right2.x * (hw + 0.18), 2.02, right2.y * (hw + 0.18))))
		elif is_svc:
			var full_len_s: float = a3.distance_to(b3)
			var mid_s := (a3 + b3) * 0.5
			rail_yellow_xforms.append(Transform3D(basis_slope * Basis.from_scale(Vector3(0.12, 0.95, full_len_s)), mid_s + Vector3(right2.x * (hw + 0.25), 0.48, right2.y * (hw + 0.25))))
			rail_yellow_xforms.append(Transform3D(basis_slope * Basis.from_scale(Vector3(0.12, 0.95, full_len_s)), mid_s + Vector3(-right2.x * (hw + 0.25), 0.48, -right2.y * (hw + 0.25))))

	# Roundabouts & turnaround loops (ZERO dead-end brick walls!)
	for nid: String in MarineDriveRoadGraph.NODES.keys():
		var nd: Dictionary = MarineDriveRoadGraph.NODES[nid]
		var kind := str(nd.get("kind", ""))
		if kind == "roundabout" or kind == "loop":
			var np3 := MarineDriveRoadGraph.get_node_pos3(nid)
			var np2 := Vector2(np3.x, np3.z)
			var r_out := float(nd.get("radius", 24.0))
			_add_disc_xz(st_road, np2, r_out, np3.y + 0.010, 32)
			_add_ring_xz(st_white, np2, r_out - 0.5, r_out - 0.2, np3.y + 0.032, 32)
			var r_in := r_out * 0.46
			_add_ring_xz(st_yellow, np2, r_in + 0.2, r_in + 0.5, np3.y + 0.032, 28)
			if np3.y > 0.2:
				# Elevated loop deck support collar + concrete collider
				_add_solid_disc(parent, np3 + Vector3(0.0, -0.45, 0.0), r_out + 0.5, 0.9)
				pier_xforms.append(Transform3D(Basis.from_scale(Vector3(3.2, np3.y + 5.8, 3.2)), Vector3(np3.x, (np3.y - 5.8) * 0.5, np3.z)))
			if nid == "digha_rotary":
				_build_digha_8wedge_island(parent, mats, np3, r_in)
			else:
				_build_simple_island(parent, mats, np3, r_in)

	# U-turn painted crossing pads at all 6 U-turn cuts
	for ut_nid: String in MarineDriveRoadGraph.UTURN_NODES:
		var up3 := MarineDriveRoadGraph.get_node_pos3(ut_nid)
		_add_disc_xz(st_road, Vector2(up3.x, up3.z), 12.2, up3.y + 0.014, 18)
		_add_ring_xz(st_yellow, Vector2(up3.x, up3.z), 4.8, 5.25, up3.y + 0.034, 16)

	_commit_mesh(parent, "MarineDriveAsphalt", st_road, mats["asphalt"])
	_commit_mesh(parent, "MarineDriveServiceConcrete", st_service, mats["service_concrete"])
	_commit_mesh(parent, "MarineDriveWhiteMarkings", st_white, mats["white_paint"])
	_commit_mesh(parent, "MarineDriveYellowMarkings", st_yellow, mats["yellow_paint"])
	_commit_mesh(parent, "MarineDriveMedianGrass", st_median_grass, mats["turf_dark"])

	_add_mm(parent, "MarineDriveConcreteMM", _box_mesh(mats["concrete"]), concrete_xforms)
	_add_mm(parent, "MarineDriveBlueRailingsMM", _box_mesh(mats["railing_blue"]), rail_blue_xforms)
	_add_mm(parent, "MarineDriveYellowRailingsMM", _box_mesh(mats["railing_yellow"]), rail_yellow_xforms)
	_add_mm(parent, "MarineDriveMedianFenceMM", _box_mesh(mats["fence_slate"]), fence_xforms)
	_add_mm(parent, "MarineDriveDelineatorsMM", _cyl_mesh(0.5, 0.5, 1.0, 6, mats["delineator_green"]), delineator_xforms)
	_add_mm(parent, "MarineDriveLightPolesMM", _box_mesh(mats["pole_silver"]), pole_xforms)
	_add_mm(parent, "MarineDriveLedLampsMM", _box_mesh(mats["led_glow"]), lamp_xforms)
	_add_mm(parent, "MarineDriveNoisePanelsMM", _box_mesh(mats["noise_teal"]), noise_xforms)
	_add_mm(parent, "MarineDrivePiersMM", _cyl_mesh(0.5, 0.58, 1.0, 10, mats["concrete_dark"]), pier_xforms)
	_add_mm(parent, "MarineDriveAtalStripesMM", _box_mesh(mats["yellow_paint"]), stripe_yellow_xforms)
	_add_mm(parent, "MarineDrivePalmTrunksMM", _cyl_mesh(0.5, 0.65, 1.0, 6, mats["tree_trunk"]), palm_trunk_xforms)
	_add_mm(parent, "MarineDrivePalmLeavesMM", _sphere_mesh(1.0, 0.85, mats["turf_light"]), palm_leaf_xforms)


static func _build_digha_8wedge_island(parent: Node3D, mats: Dictionary, center: Vector3, radius: float) -> void:
	# Iconic 8-wedge alternating turf/shrub manicured central island at Digha Rotary!
	var curb := MeshInstance3D.new()
	curb.position = center + Vector3(0.0, 0.25, 0.0)
	curb.mesh = _cyl_mesh(radius, radius + 0.35, 0.50, 28, mats["concrete"])
	parent.add_child(curb)

	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.add_to_group("world_obstacle")
	sb.position = center + Vector3(0.0, 0.4, 0.0)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new(); sh.radius = radius; sh.height = 0.8
	cs.shape = sh; sb.add_child(cs); parent.add_child(sb)

	for i: int in range(8):
		var a0: float = (float(i) / 8.0) * TAU
		var a1: float = (float(i + 1) / 8.0) * TAU
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c := Vector3(center.x, center.y + 0.52, center.z)
		var p0 := Vector3(center.x + cos(a0) * (radius - 0.5), center.y + 0.52, center.z + sin(a0) * (radius - 0.5))
		var p1 := Vector3(center.x + cos(a1) * (radius - 0.5), center.y + 0.52, center.z + sin(a1) * (radius - 0.5))
		st.set_normal(Vector3.UP)
		st.add_vertex(c); st.add_vertex(p0); st.add_vertex(p1)
		_commit_mesh(parent, "MarineDriveDighaWedge_%d" % i, st, mats["turf_dark"] if i % 2 == 0 else mats["turf_light"])

	# Central landmark pedestal & palm accent
	var ped := MeshInstance3D.new()
	ped.position = center + Vector3(0.0, 1.8, 0.0)
	ped.mesh = _cyl_mesh(2.2, 3.2, 2.8, 12, mats["concrete_dark"])
	parent.add_child(ped)


static func _build_simple_island(parent: Node3D, mats: Dictionary, center: Vector3, radius: float) -> void:
	var curb := MeshInstance3D.new()
	curb.position = center + Vector3(0.0, 0.25, 0.0)
	curb.mesh = _cyl_mesh(radius, radius + 0.25, 0.50, 20, mats["concrete"])
	parent.add_child(curb)
	var lawn := MeshInstance3D.new()
	lawn.position = center + Vector3(0.0, 0.52, 0.0)
	lawn.mesh = _cyl_mesh(radius - 0.4, radius - 0.4, 0.08, 20, mats["turf_dark"])
	parent.add_child(lawn)
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.add_to_group("world_obstacle")
	sb.position = center + Vector3(0.0, 0.4, 0.0)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new(); sh.radius = radius; sh.height = 0.8
	cs.shape = sh; sb.add_child(cs); parent.add_child(sb)


static func _build_jp_setu_truss(parent: Node3D, mats: Dictionary, segs: Array[Dictionary]) -> void:
	# Iconic multi-span grey steel Warren/Pratt through-truss superstructure + parallel rail deck!
	var steel_xforms: Array[Transform3D] = []
	var rail_bed_xforms: Array[Transform3D] = []

	for s: Dictionary in segs:
		if str(s["tier"]) != MarineDriveRoadGraph.TIER_BRIDGE:
			continue
		var a3: Vector3 = s["a3"]
		var b3: Vector3 = s["b3"]
		var dir2: Vector2 = s["dir2"]
		var right2: Vector2 = s["right2"]
		var w: float = float(s["width"])
		var seg_len: float = float(s["len2"])
		var yaw: float = atan2(dir2.x, dir2.y)
		var slope_pitch: float = -atan2(b3.y - a3.y, seg_len)
		var basis_slope := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, slope_pitch)
		var truss_h: float = 9.2
		var bay_len: float = 20.0
		var bays: int = maxi(int(seg_len / bay_len), 1)
		var full_len: float = a3.distance_to(b3)
		var mid3 := (a3 + b3) * 0.5

		# Top longitudinal chords & overhead wind-bracing along both sides of road deck
		for side: float in [-1.0, 1.0]:
			var sx := right2.x * side * (w * 0.5 + 0.35)
			var sz := right2.y * side * (w * 0.5 + 0.35)
			steel_xforms.append(Transform3D(basis_slope * Basis.from_scale(Vector3(0.45, 0.45, full_len)), mid3 + Vector3(sx, truss_h, sz)))
			steel_xforms.append(Transform3D(basis_slope * Basis.from_scale(Vector3(0.48, 0.48, full_len)), mid3 + Vector3(sx, 0.35, sz)))

		# Parallel lower railway track deck beside JP Setu road deck
		rail_bed_xforms.append(Transform3D(basis_slope * Basis.from_scale(Vector3(6.5, 0.55, full_len)), mid3 + Vector3(right2.x * (w * 0.5 + 4.2), -2.4, right2.y * (w * 0.5 + 4.2))))

		for bi: int in range(bays + 1):
			var t: float = float(bi) / float(bays)
			var p := a3.lerp(b3, t)
			# Vertical truss posts & overhead cross-portal beam
			for side: float in [-1.0, 1.0]:
				var sx := right2.x * side * (w * 0.5 + 0.35)
				var sz := right2.y * side * (w * 0.5 + 0.35)
				steel_xforms.append(Transform3D(Basis.from_scale(Vector3(0.42, truss_h, 0.42)), p + Vector3(sx, truss_h * 0.5, sz)))
			steel_xforms.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(w + 1.1, 0.42, 0.42)), p + Vector3(0.0, truss_h, 0.0)))

			# Warren diagonals between bays
			if bi < bays:
				var p_next := a3.lerp(b3, float(bi + 1) / float(bays))
				var diag_mid := (p + p_next) * 0.5
				var diag_len := sqrt(bay_len * bay_len + truss_h * truss_h)
				var d_ang := atan2(truss_h, bay_len) * (1.0 if bi % 2 == 0 else -1.0)
				var b_diag := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, d_ang)
				for side: float in [-1.0, 1.0]:
					var sx := right2.x * side * (w * 0.5 + 0.35)
					var sz := right2.y * side * (w * 0.5 + 0.35)
					steel_xforms.append(Transform3D(b_diag * Basis.from_scale(Vector3(0.32, 0.32, diag_len)), diag_mid + Vector3(sx, truss_h * 0.5, sz)))

	_add_mm(parent, "MarineDriveJPSetuTrussMM", _box_mesh(mats["steel_truss"]), steel_xforms)
	_add_mm(parent, "MarineDriveJPSetuRailDeckMM", _box_mesh(mats["rail_bed"]), rail_bed_xforms)


static func _build_context_and_greenery(parent: Node3D, mats: Dictionary, segs: Array[Dictionary]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 800010

	var bldg_xforms: Array[Transform3D] = []
	var bldg_cols: Array[Color] = []
	var win_xforms: Array[Transform3D] = []
	var stall_xforms: Array[Transform3D] = []
	var stall_o_xforms: Array[Transform3D] = []
	var stall_b_xforms: Array[Transform3D] = []
	var trunk_xforms: Array[Transform3D] = []
	var leaf_xforms: Array[Transform3D] = []

	for s: Dictionary in segs:
		var a3: Vector3 = s["a3"]
		var b3: Vector3 = s["b3"]
		var dir2: Vector2 = s["dir2"]
		var right2: Vector2 = s["right2"]
		var hw: float = float(s["width"]) * 0.5
		var seg_len: float = float(s["len2"])
		var tier: String = str(s["tier"])
		var yaw: float = atan2(dir2.x, dir2.y)

		# Bamboo & tarp food/tea stalls on Kurji / LCT Ghat pull-off south edge
		if bool(s["has_stalls"]):
			var sd: float = 28.0
			var si: int = 0
			while sd < seg_len - 28.0:
				var sp3 := a3.lerp(b3, sd / seg_len)
				var sp := sp3 + Vector3(right2.x * (hw + 3.2), 0.0, right2.y * (hw + 3.2))
				stall_xforms.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(3.2, 2.2, 4.6)), sp + Vector3(0.0, 1.1, 0.0)))
				if si % 2 == 0:
					stall_o_xforms.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(3.6, 0.16, 5.0)), sp + Vector3(0.0, 2.35, 0.0)))
				else:
					stall_b_xforms.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(3.6, 0.16, 5.0)), sp + Vector3(0.0, 2.35, 0.0)))
				sd += 42.0
				si += 1

		# 5-7 story beige/terracotta apartments flanking Atal Path & PMCH/NIT south waterfront
		if tier == MarineDriveRoadGraph.TIER_ATAL_MAIN or tier == MarineDriveRoadGraph.TIER_SERVICE or tier == MarineDriveRoadGraph.TIER_VIADUCT:
			var step_b: float = 32.0
			var bd: float = 20.0
			while bd < seg_len - 18.0:
				var bp3 := a3.lerp(b3, bd / seg_len)
				var sides: Array = [1.0] if tier == MarineDriveRoadGraph.TIER_VIADUCT else [-1.0, 1.0]
				for side_v: Variant in sides:
					var side: float = float(side_v)
					if tier == MarineDriveRoadGraph.TIER_SERVICE and side < 0.0:
						continue
					var bh: float = rng.randf_range(16.0, 25.0)
					var bw: float = rng.randf_range(14.0, 20.0)
					var bl: float = rng.randf_range(16.0, 24.0)
					var off_m: float = hw + (18.0 if tier == MarineDriveRoadGraph.TIER_VIADUCT else 22.0) + bw * 0.5
					var p := Vector3(bp3.x + right2.x * side * off_m, bh * 0.5, bp3.z + right2.y * side * off_m)
					if Vector2(p.x, p.z).length() < 78.0:
						continue
					bldg_xforms.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(bw, bh, bl)), p))
					bldg_cols.append(PALETTE_APARTMENTS[rng.randi() % PALETTE_APARTMENTS.size()])
					for fl: int in range(4):
						var wy: float = 4.5 + float(fl) * 4.0
						if wy + 1.2 < bh:
							win_xforms.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(0.2, 1.25, bl * 0.72)), Vector3(p.x - right2.x * side * (bw * 0.5 + 0.05), wy, p.z - right2.y * side * (bw * 0.5 + 0.05))))
				bd += step_b

		# Landscaped trench trees flanking Atal Path
		if tier == MarineDriveRoadGraph.TIER_ATAL_MAIN or tier == MarineDriveRoadGraph.TIER_ATAL_FLYOVER:
			var td: float = 16.0
			while td < seg_len - 16.0:
				var tp3 := a3.lerp(b3, td / seg_len)
				for side: float in [-1.0, 1.0]:
					var tx := tp3.x + right2.x * side * (hw + 4.8)
					var tz := tp3.z + right2.y * side * (hw + 4.8)
					trunk_xforms.append(Transform3D(Basis.from_scale(Vector3(0.26, 3.8, 0.26)), Vector3(tx, 1.9, tz)))
					leaf_xforms.append(Transform3D(Basis.from_scale(Vector3(2.8, 2.2, 2.8)), Vector3(tx, 4.6, tz)))
				td += 26.0

	# Scattered wetland scrub trees south of Kurji / LCT Ghat
	for _i: int in range(55):
		var tx := rng.randf_range(140.0, 960.0)
		var tz := rng.randf_range(290.0, 460.0)
		trunk_xforms.append(Transform3D(Basis.from_scale(Vector3(0.32, 4.4, 0.32)), Vector3(tx, 2.2, tz)))
		leaf_xforms.append(Transform3D(Basis.from_scale(Vector3(3.6, 2.8, 3.6)), Vector3(tx, 5.2, tz)))

	_add_colored_mm(parent, "MarineDriveBuildingsMM", _box_mesh(mats["bldg_white"]), bldg_xforms, bldg_cols, mats["bldg_apt_mm"] as StandardMaterial3D)
	if not bldg_xforms.is_empty():
		var roof_xforms: Array[Transform3D] = []
		for bt: Transform3D in bldg_xforms:
			var sc_x: float = bt.basis.x.length()
			var sc_y: float = bt.basis.y.length()
			var sc_z: float = bt.basis.z.length()
			var flat_b := Basis(bt.basis.x.normalized() * (sc_x + 0.22), Vector3.UP * 0.36, bt.basis.z.normalized() * (sc_z + 0.22))
			roof_xforms.append(Transform3D(flat_b, bt.origin + Vector3(0.0, sc_y * 0.5 + 0.18, 0.0)))
		_add_mm(parent, "MarineDriveRoofCapsMM", _box_mesh(mats["concrete_dark"]), roof_xforms)
	_add_mm(parent, "MarineDriveWindowsMM", _box_mesh(mats["win_dark"]), win_xforms)
	_add_mm(parent, "MarineDriveFoodStallsMM", _box_mesh(mats["bamboo"]), stall_xforms)
	_add_mm(parent, "MarineDriveStallTarpOrangeMM", _box_mesh(mats["stall_tarp_orange"]), stall_o_xforms)
	_add_mm(parent, "MarineDriveStallTarpBlueMM", _box_mesh(mats["stall_tarp_blue"]), stall_b_xforms)
	_add_mm(parent, "MarineDriveTreeTrunksMM", _cyl_mesh(0.5, 0.7, 1.0, 6, mats["tree_trunk"]), trunk_xforms)
	_add_mm(parent, "MarineDriveTreeLeavesMM", _sphere_mesh(1.0, 0.88, mats["tree_leaf"]), leaf_xforms)


static func _build_gantries_and_signs(parent: Node3D, mats: Dictionary) -> void:
	# Compute exact road-tangent yaw for every overhead gantry so legs ALWAYS straddle outer shoulders cleanly!
	var d_kurji := MarineDriveRoadGraph.get_node_pos("kurji_park") - MarineDriveRoadGraph.get_node_pos("digha_se_entry")
	_place_overhead_gantry(parent, mats, MarineDriveRoadGraph.get_node_pos3("digha_se_entry").lerp(MarineDriveRoadGraph.get_node_pos3("kurji_park"), 0.55), 24.0, "J.P. GANGA PATH\nDIGHA • KURJI • PMCH", mats["sign_blue"], atan2(d_kurji.x, d_kurji.y))

	var d_pmch := MarineDriveRoadGraph.get_node_pos("pmch_junction") - MarineDriveRoadGraph.get_node_pos("pmch_west")
	_place_overhead_gantry(parent, mats, MarineDriveRoadGraph.get_node_pos3("pmch_west").lerp(MarineDriveRoadGraph.get_node_pos3("pmch_junction"), 0.35), 21.0, "P.M.C.H. EXIT & U-TURN\nNIT GHAT AHEAD", mats["sign_green"], atan2(d_pmch.x, d_pmch.y))

	var d_atal := MarineDriveRoadGraph.get_node_pos("atal_shivpuri_loop") - MarineDriveRoadGraph.get_node_pos("atal_boring")
	_place_overhead_gantry(parent, mats, MarineDriveRoadGraph.get_node_pos3("atal_boring").lerp(MarineDriveRoadGraph.get_node_pos3("atal_shivpuri_loop"), 0.25), 21.5, "ATAL PATH • VMS\nDRIVE SAFE • 60 KM/H", mats["vms_black"], atan2(d_atal.x, d_atal.y))

	# Roadside landmark signboards
	for lb: Dictionary in MarineDriveRoadGraph.LANDMARK_BOARDS:
		var np3 := MarineDriveRoadGraph.get_node_pos3(str(lb["node"]))
		var holder := Node3D.new()
		holder.name = "MarineDriveSign_%s" % str(lb["node"])
		holder.position = np3 + Vector3(11.5, 0.0, -8.5)
		var post := MeshInstance3D.new()
		post.position = Vector3(0.0, 2.4, 0.0)
		post.mesh = _cyl_mesh(0.10, 0.12, 4.8, 8, mats["pole_silver"])
		holder.add_child(post)
		var board := MeshInstance3D.new()
		board.position = Vector3(0.0, 4.6, 0.0)
		board.mesh = _box_mesh(mats["sign_blue"], Vector3(4.6, 1.4, 0.16))
		holder.add_child(board)
		var lbl := Label3D.new()
		lbl.text = "%s\n%s" % [str(lb["title"]), str(lb["sub"])]
		lbl.font_size = 44
		lbl.pixel_size = 0.009
		lbl.modulate = Color(0.98, 0.98, 0.96)
		lbl.position = Vector3(0.0, 4.6, 0.12)
		lbl.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		holder.add_child(lbl)
		parent.add_child(holder)


static func _place_overhead_gantry(parent: Node3D, mats: Dictionary, pos: Vector3, span: float, text: String, panel_mat: StandardMaterial3D, yaw: float) -> void:
	var h := Node3D.new()
	h.position = pos
	h.rotation.y = yaw
	for side: float in [-1.0, 1.0]:
		var p := MeshInstance3D.new()
		p.position = Vector3(side * span * 0.5, 3.6, 0.0)
		p.mesh = _cyl_mesh(0.24, 0.28, 7.2, 8, mats["pole_silver"])
		h.add_child(p)
	var truss := MeshInstance3D.new()
	truss.position = Vector3(0.0, 6.8, 0.0)
	truss.mesh = _box_mesh(mats["steel_truss"], Vector3(span + 0.8, 0.45, 0.45))
	h.add_child(truss)
	var board := MeshInstance3D.new()
	board.position = Vector3(0.0, 6.9, 0.0)
	board.mesh = _box_mesh(panel_mat, Vector3(9.4, 2.2, 0.26))
	h.add_child(board)
	for face_z: float in [0.18, -0.18]:
		var lbl := Label3D.new()
		lbl.text = text
		lbl.font_size = 42
		lbl.pixel_size = 0.011
		lbl.modulate = Color(1.0, 0.28, 0.22) if panel_mat == mats["vms_black"] else Color(0.98, 0.98, 0.96)
		lbl.position = Vector3(0.0, 6.9, face_z)
		if face_z < 0.0:
			lbl.rotation.y = PI
		h.add_child(lbl)
	parent.add_child(h)


static func _populate_traffic_and_hazards(parent: Node3D, load_model_cb: Callable, bike: MotorcycleBody, traffic_dir: TrafficDirector) -> void:
	var loops: Array[Dictionary] = [
		{"model": "vehicles/indian_car.glb", "type": "indian_car", "speed": 18.0, "off": 5.2, "nodes": ["digha_se_entry", "kurji_park", "lct_ghat", "bans_ghat", "collectorate_gm_link", "viaduct_rise", "pmch_west", "pmch_junction", "krishna_ghat"]},
		{"model": "vehicles/indian_bus.glb", "type": "indian_bus", "speed": 15.0, "off": 6.2, "nodes": ["digha_se_entry", "kurji_park", "lct_ghat", "bans_ghat", "collectorate_gm_link"]},
		{"model": "vehicles/indian_truck.glb", "type": "indian_truck", "speed": 13.5, "off": -5.6, "nodes": ["krishna_ghat", "pmch_junction", "pmch_west", "viaduct_rise", "collectorate_gm_link", "bans_ghat", "lct_ghat", "kurji_park", "digha_se_entry"]},
		{"model": "vehicles/indian_car.glb", "type": "indian_car", "speed": 19.5, "off": 4.8, "nodes": ["atal_digha_exit", "atal_fci", "atal_durga_n", "atal_durga_flyover", "atal_durga_s", "atal_boring"]},
		{"model": "vehicles/indian_bus.glb", "type": "indian_bus", "speed": 14.0, "off": -4.8, "nodes": ["atal_boring", "atal_durga_s", "atal_durga_flyover", "atal_durga_n", "atal_fci", "atal_digha_exit"]},
		{"model": "vehicles/auto_rickshaw.glb", "type": "auto_rickshaw", "speed": 9.5, "off": 0.0, "nodes": ["svc_w_1", "svc_w_2", "svc_w_3", "svc_w_4", "svc_e_4", "svc_e_3", "svc_e_2", "svc_e_1"]},
		{"model": "vehicles/parked_scooter.glb", "type": "wrong_side_scooter", "speed": 8.5, "off": 8.8, "wrong_side": true, "nodes": ["lct_ghat", "kurji_park", "digha_se_entry"]},
	]
	for lp: Dictionary in loops:
		var wps: Array[Vector3] = []
		var nids: Array = lp["nodes"]
		var lat := float(lp["off"])
		for i: int in range(nids.size()):
			var c3 := MarineDriveRoadGraph.get_node_pos3(str(nids[i]))
			var n3 := MarineDriveRoadGraph.get_node_pos3(str(nids[(i + 1) % nids.size()]))
			var d2 := Vector2(n3.x - c3.x, n3.z - c3.z).normalized()
			var r2 := Vector2(-d2.y, d2.x)
			wps.append(parent.position + Vector3(c3.x + r2.x * lat, c3.y, c3.z + r2.y * lat))
		var ag := TrafficAgent.new()
		parent.add_child(ag)
		ag.setup_vehicle(_load_scene(load_model_cb, str(lp["model"])), str(lp["type"]), wps, float(lp["speed"]), bike, bool(lp.get("wrong_side", false)))
		if traffic_dir != null:
			traffic_dir.register_agent(ag)

	# Pedestrians near Kurji street-food stall pull-off
	for hz_spec: Array in [
		[MarineDriveRoadGraph.get_node_pos3("kurji_park") + Vector3(0.0, 0.0, 11.2), Vector3.FORWARD],
		[MarineDriveRoadGraph.get_node_pos3("lct_ghat") + Vector3(0.0, 0.0, 11.2), Vector3.FORWARD],
	]:
		var hz := GaliHazardAI.new()
		hz.position = parent.position + (hz_spec[0] as Vector3)
		parent.add_child(hz)
		hz.setup_hazard(_load_scene(load_model_cb, "props/ped_kurta.glb"), GaliHazardAI.HazardKind.PEDESTRIAN, hz_spec[1] as Vector3, bike)
		if traffic_dir != null:
			traffic_dir.register_hazard(hz)


static func _populate_living_marine_drive(parent: Node3D, load_model_cb: Callable, segs: Array[Dictionary]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 334455

	var palm_ps := _load_scene(load_model_cb, "props/palm_tree.glb")
	var bush_ps := _load_scene(load_model_cb, "props/bougainvillea_bush.glb")
	var chai_ps := _load_scene(load_model_cb, "props/chai_stall.glb")
	var chair_ps := _load_scene(load_model_cb, "props/plastic_chairs_table.glb")
	var boat_ps := _load_scene(load_model_cb, "props/wooden_ganga_boat.glb")
	var lamp_ps := _load_scene(load_model_cb, "props/street_light_modern.glb")
	var bird_ps := _load_scene(load_model_cb, "props/pigeon_bird.glb")
	var scooter_ps := _load_scene(load_model_cb, "vehicles/parked_scooter.glb")

	# 14 traditional wooden boats moored / gliding along the Ganga north of Marine Drive
	if boat_ps != null:
		for bi: int in range(14):
			var bx := rng.randf_range(-160.0, 1520.0)
			var bz := rng.randf_range(-340.0, -55.0)
			var boat := boat_ps.instantiate() as Node3D
			boat.position = Vector3(bx, -5.45, bz)
			boat.rotation.y = rng.randf_range(-0.35, 0.35) + PI * 0.5
			boat.scale = Vector3.ONE * rng.randf_range(0.95, 1.45)
			parent.add_child(boat)

	# Kurji & LCT Ghat lively promenade stalls, chairs, palms, flowering median shrubs & parked bikes
	var lamp_n := 0
	for s: Dictionary in segs:
		var a3: Vector3 = s["a3"]
		var b3: Vector3 = s["b3"]
		var dir2: Vector2 = s["dir2"]
		var right2: Vector2 = s["right2"]
		var hw: float = float(s["width"]) * 0.5
		var seg_len: float = float(s["len2"])
		var tier: String = str(s["tier"])
		var yaw: float = atan2(dir2.x, dir2.y)

		if bool(s["has_stalls"]):
			var sd := 22.0
			while sd < seg_len - 22.0:
				var p3 := a3.lerp(b3, sd / seg_len)
				var sp := p3 + Vector3(right2.x * (hw + 2.8), 0.0, right2.y * (hw + 2.8))
				if chai_ps != null:
					var st := chai_ps.instantiate() as Node3D
					st.position = sp
					st.rotation.y = yaw + PI * 0.5
					parent.add_child(st)
				if chair_ps != null:
					var ch := chair_ps.instantiate() as Node3D
					ch.position = sp + Vector3(dir2.x * 2.6, 0.0, dir2.y * 2.6)
					ch.rotation.y = yaw
					parent.add_child(ch)
				if scooter_ps != null:
					var sc := scooter_ps.instantiate() as Node3D
					sc.position = p3 + Vector3(right2.x * (hw - 0.5), 0.0, right2.y * (hw - 0.5))
					sc.rotation.y = yaw + 0.45
					parent.add_child(sc)
				sd += 46.0

		if bool(s["divided"]) and seg_len > 60.0:
			var md := 28.0
			while md < seg_len - 28.0:
				var mp := a3.lerp(b3, md / seg_len)
				if Vector2(mp.x, mp.z).length() > 74.0:
					if palm_ps != null and tier == MarineDriveRoadGraph.TIER_ATAL_MAIN:
						var pm := palm_ps.instantiate() as Node3D
						pm.position = mp
						pm.rotation.y = rng.randf() * TAU
						pm.scale = Vector3.ONE * rng.randf_range(0.85, 1.15)
						parent.add_child(pm)
					elif bush_ps != null:
						var bb := bush_ps.instantiate() as Node3D
						bb.position = mp
						bb.rotation.y = rng.randf() * TAU
						bb.scale = Vector3.ONE * rng.randf_range(0.9, 1.3)
						parent.add_child(bb)
				md += 48.0

		if lamp_ps != null and lamp_n < 36 and seg_len > 65.0 and tier != MarineDriveRoadGraph.TIER_BRIDGE:
			var lp := a3.lerp(b3, 0.5) + Vector3(right2.x * (hw + 1.1), 0.0, right2.y * (hw + 1.1))
			var lm := lamp_ps.instantiate() as Node3D
			lm.position = lp
			lm.rotation.y = yaw + PI
			parent.add_child(lm)
			lamp_n += 1

	# Overhead circling river gulls/birds above JP Setu & Kurji Ghat
	if bird_ps != null:
		for fc: Vector3 in [Vector3(0.0, 26.0, -140.0), Vector3(420.0, 24.0, -60.0)]:
			var flock := Node3D.new()
			flock.position = fc
			for bi: int in range(8):
				var ang := (float(bi) / 8.0) * TAU
				var b := bird_ps.instantiate() as Node3D
				b.position = Vector3(cos(ang) * rng.randf_range(16.0, 36.0), rng.randf_range(-2.5, 4.0), sin(ang) * rng.randf_range(16.0, 36.0))
				b.rotation.y = -ang + PI * 0.5
				b.scale = Vector3.ONE * rng.randf_range(1.1, 1.6)
				flock.add_child(b)
			parent.add_child(flock)


# --- Geometry / MultiMesh helpers (CW upward winding!) ---

static func _add_sloped_quad(st: SurfaceTool, a3: Vector3, b3: Vector3, right2: Vector2, half_w: float, y_off: float, uv_sx: float, uv_sy: float) -> void:
	var p0 := Vector3(a3.x - right2.x * half_w, a3.y + y_off, a3.z - right2.y * half_w)
	var p1 := Vector3(a3.x + right2.x * half_w, a3.y + y_off, a3.z + right2.y * half_w)
	var p2 := Vector3(b3.x + right2.x * half_w, b3.y + y_off, b3.z + right2.y * half_w)
	var p3 := Vector3(b3.x - right2.x * half_w, b3.y + y_off, b3.z - right2.y * half_w)
	var u_len: float = half_w * 2.0 * uv_sx
	var v_len: float = a3.distance_to(b3) * uv_sy
	var cross_y: float = (p1 - p0).cross(p2 - p0).y
	st.set_normal(Vector3.UP)
	if cross_y <= 0.0:
		st.set_uv(Vector2(0, 0)); st.add_vertex(p0)
		st.set_uv(Vector2(u_len, 0)); st.add_vertex(p1)
		st.set_uv(Vector2(u_len, v_len)); st.add_vertex(p2)
		st.set_uv(Vector2(0, 0)); st.add_vertex(p0)
		st.set_uv(Vector2(u_len, v_len)); st.add_vertex(p2)
		st.set_uv(Vector2(0, v_len)); st.add_vertex(p3)
	else:
		st.set_uv(Vector2(0, 0)); st.add_vertex(p0)
		st.set_uv(Vector2(u_len, v_len)); st.add_vertex(p2)
		st.set_uv(Vector2(u_len, 0)); st.add_vertex(p1)
		st.set_uv(Vector2(0, 0)); st.add_vertex(p0)
		st.set_uv(Vector2(0, v_len)); st.add_vertex(p3)
		st.set_uv(Vector2(u_len, v_len)); st.add_vertex(p2)


static func _add_sloped_strip(st: SurfaceTool, a3: Vector3, b3: Vector3, right2: Vector2, off_r: float, width: float, y_off: float) -> void:
	var off := Vector3(right2.x * off_r, 0.0, right2.y * off_r)
	_add_sloped_quad(st, a3 + off, b3 + off, right2, width * 0.5, y_off, 1.0, 1.0)


static func _add_disc_xz(st: SurfaceTool, c2: Vector2, r: float, y: float, segs: int) -> void:
	st.set_normal(Vector3.UP)
	var c := Vector3(c2.x, y, c2.y)
	for i: int in range(segs):
		var a0: float = (float(i) / float(segs)) * TAU
		var a1: float = (float(i + 1) / float(segs)) * TAU
		st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(c)
		st.set_uv(Vector2(0.5 + cos(a0) * 0.5, 0.5 + sin(a0) * 0.5)); st.add_vertex(Vector3(c2.x + cos(a0) * r, y, c2.y + sin(a0) * r))
		st.set_uv(Vector2(0.5 + cos(a1) * 0.5, 0.5 + sin(a1) * 0.5)); st.add_vertex(Vector3(c2.x + cos(a1) * r, y, c2.y + sin(a1) * r))


static func _add_ring_xz(st: SurfaceTool, c2: Vector2, r_in: float, r_out: float, y: float, segs: int) -> void:
	st.set_normal(Vector3.UP)
	for i: int in range(segs):
		var a0: float = (float(i) / float(segs)) * TAU
		var a1: float = (float(i + 1) / float(segs)) * TAU
		var i0 := Vector3(c2.x + cos(a0) * r_in, y, c2.y + sin(a0) * r_in)
		var o0 := Vector3(c2.x + cos(a0) * r_out, y, c2.y + sin(a0) * r_out)
		var o1 := Vector3(c2.x + cos(a1) * r_out, y, c2.y + sin(a1) * r_out)
		var i1 := Vector3(c2.x + cos(a1) * r_in, y, c2.y + sin(a1) * r_in)
		st.add_vertex(i0); st.add_vertex(o0); st.add_vertex(o1)
		st.add_vertex(i0); st.add_vertex(o1); st.add_vertex(i1)


static func _add_solid_median_box(parent: Node3D, pos: Vector3, sz: Vector3, basis_rot: Basis) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.add_to_group("world_obstacle")
	sb.position = pos
	sb.transform.basis = basis_rot
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new(); bx.size = sz
	cs.shape = bx; sb.add_child(cs); parent.add_child(sb)


static func _add_solid_disc(parent: Node3D, pos: Vector3, r: float, h: float) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.position = pos
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new(); sh.radius = r; sh.height = h
	cs.shape = sh; sb.add_child(cs); parent.add_child(sb)


static func _box_mesh(mat: StandardMaterial3D, sz: Vector3 = Vector3.ONE) -> BoxMesh:
	var m := BoxMesh.new(); m.size = sz; m.material = mat; return m


static func _cyl_mesh(rt: float, rb: float, h: float, segs: int, mat: StandardMaterial3D) -> CylinderMesh:
	var m := CylinderMesh.new(); m.top_radius = rt; m.bottom_radius = rb; m.height = h; m.radial_segments = segs; m.material = mat; return m


static func _sphere_mesh(r: float, h_scale: float, mat: StandardMaterial3D) -> SphereMesh:
	var m := SphereMesh.new(); m.radius = r; m.height = r * 2.0 * h_scale; m.radial_segments = 8; m.rings = 5; m.material = mat; return m


static func _commit_mesh(parent: Node3D, mname: String, st: SurfaceTool, mat: StandardMaterial3D) -> void:
	var mesh := st.commit()
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var mi := MeshInstance3D.new()
	mi.name = mname
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 0.0
	parent.add_child(mi)


static func _add_mm(parent: Node3D, mm_name: String, mesh: Mesh, xforms: Array[Transform3D]) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i: int in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	var inst := MultiMeshInstance3D.new()
	inst.name = mm_name
	inst.multimesh = mm
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.visibility_range_end = 0.0
	parent.add_child(inst)


static func _add_colored_mm(parent: Node3D, mm_name: String, mesh: Mesh, xforms: Array[Transform3D], cols: Array[Color], mat_override: StandardMaterial3D = null) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i: int in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, cols[i])
	var mat := mat_override
	if mat == null:
		mat = StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.84
	var inst := MultiMeshInstance3D.new()
	inst.name = mm_name
	inst.multimesh = mm
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.visibility_range_end = 0.0
	parent.add_child(inst)


static func _load_scene(load_model_cb: Callable, rel_path: String) -> PackedScene:
	if load_model_cb.is_valid():
		var loaded: Variant = load_model_cb.call(rel_path)
		if loaded is PackedScene:
			return loaded as PackedScene
	var full := "res://assets/models/" + rel_path
	if ResourceLoader.exists(full):
		return load(full) as PackedScene
	return null
