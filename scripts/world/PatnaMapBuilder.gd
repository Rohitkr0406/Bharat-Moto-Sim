class_name PatnaMapBuilder
extends RefCounted

## Builds the real-scale (~1.0 km x 0.56 km) interconnected Patna Kadamkuan /
## Daldali Road 3D environment from PatnaRoadGraph:
## - Single flat invisible terrain collision plane (smooth tire grip, zero snagging)
## - Clean vertically separated road hierarchy (zero Z-fighting):
##     terrain base (-0.08m) < gravel/sidewalk (-0.035m) < asphalt (0.00m)
##     < junction hubs (+0.008m) < lane stripes (+0.026m)
## - Dense MultiMesh-batched 2-4 story brick/concrete urban canyon with awnings,
##   shutters, rooftop water tanks, and blind-corner intersection sightline gaps
## - Satellite-accurate green parks (Subhash Park, Samaddar Park, Shahi Qabrastan,
##   Gandhi Maidan Lawn, JP Golambar roundabout island) with layered trees
## - Authentic Daldali street clutter: speed breakers, potholes, vegetable thelas,
##   parked scooters, overhead cables, festive banners & Indian street-name boards

const TEXTURE_ASPHALT := "res://assets/textures/asphalt_road.png"
const TEXTURE_ASPHALT_NRM := "res://assets/textures/pbr/asphalt_normal.png"
const TEXTURE_DUST := "res://assets/textures/gali_cobble_dust.png"
const TEXTURE_CONCRETE := "res://assets/textures/pbr/concrete_clean.png"
const TEXTURE_CONCRETE_NRM := "res://assets/textures/pbr/concrete_normal.png"
const TEXTURE_FACADE_SHOP := "res://assets/textures/pbr/facade_patna_shop.png"
const TEXTURE_FACADE_SHOP_NRM := "res://assets/textures/pbr/facade_patna_shop_normal.png"
const TEXTURE_SHUTTER := "res://assets/textures/pbr/shutter_corrugated.png"
const TEXTURE_SHUTTER_NRM := "res://assets/textures/pbr/shutter_normal.png"
const TEXTURE_MEDIAN_BY := "res://assets/textures/pbr/median_by_stripe.png"
const TEXTURE_GRASS := "res://assets/textures/pbr/grass_mottled.png"
const TEXTURE_GRASS_NRM := "res://assets/textures/pbr/grass_normal.png"
const TEXTURE_SAND_NRM := "res://assets/textures/pbr/sand_normal.png"
const TEXTURE_FOLIAGE := "res://assets/textures/pbr/foliage_leaf.png"
const TEXTURE_FOLIAGE_NRM := "res://assets/textures/pbr/foliage_normal.png"

const WORLD_MIN_X := -520.0
const WORLD_MAX_X := 490.0
const WORLD_MIN_Z := -320.0
const WORLD_MAX_Z := 310.0

const PALETTE_FACADES: Array[Color] = [
	# Verified from Oct 2025 Patna Street View (Daldali, Janak Kishore, Thakurbari, Kadamkuan)
	Color(0.84, 0.81, 0.75), # off-white weathered cream plaster
	Color(0.74, 0.60, 0.44), # dusty ochre
	Color(0.68, 0.40, 0.31), # exposed Patna terracotta red brick
	Color(0.64, 0.64, 0.63), # raw weathered concrete gray
	Color(0.66, 0.76, 0.70), # pale Patna mint green
	Color(0.78, 0.61, 0.62), # muted dusty pink
	Color(0.78, 0.72, 0.58), # pale sandstone
]

const PALETTE_AWNINGS: Array[Color] = [
	Color(0.90, 0.72, 0.14), # yellow plastic tarp awning (Daldali Rd)
	Color(0.14, 0.38, 0.66), # blue tarp stall awning (Janak Kishore Rd)
	Color(0.76, 0.22, 0.18), # shop red
	Color(0.18, 0.52, 0.30), # market green
	Color(0.46, 0.48, 0.52), # corrugated tin gray
]

const PALETTE_FASCIAS: Array[Color] = [
	Color(0.10, 0.20, 0.48), # dark blue commercial fascia (Thakurbari Rd)
	Color(0.76, 0.14, 0.14), # red Muthoot/post-office style fascia (Kadamkuan)
	Color(0.90, 0.68, 0.10), # yellow/amber kirana & coaching board
	Color(0.88, 0.90, 0.92), # white medical/clinic signboard (Janak Kishore)
	Color(0.14, 0.46, 0.28), # green pharmacy / Amul fascia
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
	root.name = "PatnaDaldaliWorld" if not is_free_roam else "DaldaliGaliBranch"
	root.position = origin
	parent.add_child(root)

	var perf_t := Time.get_ticks_usec()
	var mats := _create_materials()
	var edge_segments := _precompute_edge_segments()
	perf_t = WorldBuilder.perf_mark("  daldali_materials_edges", perf_t)

	# 1. Build single unified road union first (T4 bounds & <=25m road-serving filter)
	var drivable := PatnaDrivable.build_from_graph(edge_segments, is_free_roam)
	root.set_meta("patna_drivable", drivable)

	# Unified invisible physics ground plane at Y=0.0 + visual dusty city base at Y=-0.08, shrunk to road_bounds + 28m
	_build_base_terrain(root, mats, drivable)

	perf_t = WorldBuilder.perf_mark("  daldali_terrain", perf_t)

	# 2. Road tiles, kerbs, footpaths/drains, golambars, markings & layer-3 kerb barriers
	_build_roads_and_junctions(root, origin, mats, edge_segments, drivable)
	_build_kerb_barriers(root, drivable, is_free_roam)

	perf_t = WorldBuilder.perf_mark("  daldali_roads", perf_t)

	# 3. Road-touching parks only (isolated parks removed) & trees within <=25m of road
	_build_parks_and_greenery(root, mats, edge_segments, drivable)

	perf_t = WorldBuilder.perf_mark("  daldali_parks", perf_t)

	# 4. Dense MultiMesh urban canyon along unified kerb outline (T4: NO off-road backrow!)
	_build_urban_canyon(root, mats, edge_segments, drivable)

	perf_t = WorldBuilder.perf_mark("  daldali_buildings", perf_t)

	# 5. Perimeter boundary walls shrunk tightly around road_bounds + 28m
	_build_perimeter_walls(root, mats, is_free_roam, drivable)

	perf_t = WorldBuilder.perf_mark("  daldali_walls", perf_t)

	# 6. Hero close-up props along Daldali Rd, Janak Kishore Rd, Chudi Gali, Kadamkuan & Pirmohani
	_build_street_details(root, load_model_cb, mats, edge_segments)

	perf_t = WorldBuilder.perf_mark("  daldali_street_props", perf_t)

	# 7. Crisp green/white Indian street-name boards at major chaurahas & junctions
	_build_landmark_signboards(root, mats)

	perf_t = WorldBuilder.perf_mark("  daldali_signboards", perf_t)

	# 8. Initial graph-driven traffic & blind-corner gali hazards
	var graph_traffic := _populate_graph_traffic_and_hazards(root, load_model_cb, bike, traffic_dir)

	perf_t = WorldBuilder.perf_mark("  daldali_traffic", perf_t)

	# 9. Dense living city assets within <=25m of road
	_populate_living_patna_props(root, load_model_cb, edge_segments, drivable)

	perf_t = WorldBuilder.perf_mark("  daldali_living_props", perf_t)

	# 10. GTA-style live proximity population streaming (34 vehicles + 30 animated walkers)
	var life_dir := CityLifeDirector.new()
	life_dir.name = "PatnaCityLifeDirector"
	root.add_child(life_dir)
	life_dir.setup(root, "patna", origin, bike, traffic_dir, load_model_cb, WorldBuilder.get_density_scale())
	if WorldBuilder.time_of_day == "dusk":
		life_dir.set_dusk_mode(true)

	perf_t = WorldBuilder.perf_mark("  daldali_city_life", perf_t)

	# 11. Pre-built Phase 1 Step 1B vertical slice (daldali_park -> daldali_loha, ~209m)
	#     with chunked MultiMesh, LOD0/1/2, occluders, <=5 decals/chunk,
	#     Poly Haven CC0 props, rigged 3-4k Indian pedestrians & dusk shop lights!
	const SLICE_PATH := "res://scenes/worlds/daldali_slice.scn"
	if ResourceLoader.exists(SLICE_PATH):
		var slice_ps := load(SLICE_PATH) as PackedScene
		if slice_ps != null:
			var slice_inst := slice_ps.instantiate() as Node3D
			slice_inst.name = "DaldaliVerticalSlice"
			root.add_child(slice_inst)
			var is_dusk := (WorldBuilder.time_of_day == "dusk")
			PatnaModularKit.set_dusk_mode(is_dusk)
			var d_lights := slice_inst.get_node_or_null("SliceDuskShopLights")
			if d_lights != null:
				d_lights.visible = is_dusk
			for sn: Node in slice_inst.find_children("*", "MeshInstance3D", true, false):
				var smi := sn as MeshInstance3D
				# Hide slice's separate road strip so the unified PatnaDrivable road blends seamlessly with zero z-fighting.
				if smi.name.begins_with("RoadMesh_"):
					smi.visible = false
					continue
				if smi.material_override is ShaderMaterial:
					(smi.material_override as ShaderMaterial).set_shader_parameter("dusk_lift", 1.0 if is_dusk else 0.0)
			for mn: Node in slice_inst.find_children("*", "MultiMeshInstance3D", true, false):
				var mmi := mn as MultiMeshInstance3D
				if mmi.multimesh != null and mmi.multimesh.mesh != null:
					for si: int in range(mmi.multimesh.mesh.get_surface_count()):
						var mat := mmi.multimesh.mesh.surface_get_material(si)
						if mat is StandardMaterial3D and mat.resource_name == "Mat_PatnaGlassSign":
							(mat as StandardMaterial3D).emission_energy_multiplier = 1.35 if is_dusk else 0.08

	perf_t = WorldBuilder.perf_mark("  daldali_slice_scene", perf_t)

	var spawn := PatnaRoadGraph.get_spawn_transform(origin, "daldali_park", "daldali_kabiraj")
	var checkpoints: Array[Vector3] = []
	var turn_zones: Array[Dictionary] = []
	if not is_free_roam:
		# Multi-turn Patna exploration loop for standalone DaldaliGali / L08 / L09
		var cp_nodes := ["daldali_janak", "janak_mid", "rajendra_janak", "kadamkuan_chauraha", "daldali_loha", "pirmohani_chowk"]
		for nid: String in cp_nodes:
			var np := PatnaRoadGraph.get_node_pos(nid)
			checkpoints.append(origin + Vector3(np.x, 0.4, np.y))
		turn_zones.append({"pos": origin + Vector3(PatnaRoadGraph.get_node_pos("daldali_janak").x, 0.4, PatnaRoadGraph.get_node_pos("daldali_janak").y), "dir": "left", "checked": false})
		turn_zones.append({"pos": origin + Vector3(PatnaRoadGraph.get_node_pos("rajendra_janak").x, 0.4, PatnaRoadGraph.get_node_pos("rajendra_janak").y), "dir": "right", "checked": false})

	return {
		"spawn": spawn,
		"checkpoints": checkpoints,
		"turn_zones": turn_zones,
		"graph_traffic": graph_traffic,
	}


static func _precompute_edge_segments() -> Array[Dictionary]:
	var segs: Array[Dictionary] = []
	for e: Dictionary in PatnaRoadGraph.EDGES:
		var a := PatnaRoadGraph.get_node_pos(str(e["from"]))
		var b := PatnaRoadGraph.get_node_pos(str(e["to"]))
		var ab := b - a
		var length := ab.length()
		if length < 1.0:
			continue
		var dir := ab / length
		var right := Vector2(-dir.y, dir.x)
		segs.append({
			"from": str(e["from"]),
			"to": str(e["to"]),
			"name": str(e["name"]),
			"width": float(e["width"]),
			"tier": str(e["tier"]),
			"divided": bool(e.get("divided", false)),
			"has_shops": bool(e.get("has_shops", false)),
			"dead_end": bool(e.get("dead_end", false)),
			"a": a,
			"b": b,
			"dir": dir,
			"right": right,
			"len": length,
			"mid": (a + b) * 0.5,
		})
	return segs


static func _create_materials() -> Dictionary:
	# Splat-blended weathered Patna road shader (dust at both edges, patches, cracks, tire tracks; zero Decals!)
	var asphalt_mat: Material = null
	var road_sh_path := "res://assets/shaders/patna_road_splat.gdshader"
	if ResourceLoader.exists(road_sh_path):
		var sh := load(road_sh_path) as Shader
		var sm := ShaderMaterial.new()
		sm.shader = sh
		sm.set_shader_parameter("asphalt_albedo", load(TEXTURE_ASPHALT) as Texture2D)
		sm.set_shader_parameter("asphalt_normal", load(TEXTURE_ASPHALT_NRM) as Texture2D)
		# Matte non-rippled concrete_clean.png kills the striped sand-plank look across all roads!
		sm.set_shader_parameter("dust_albedo", load(TEXTURE_CONCRETE) as Texture2D)
		sm.set_shader_parameter("shoulder_width", 0.22)
		sm.set_shader_parameter("normal_strength", 0.30)
		sm.set_shader_parameter("base_roughness", 0.90)
		asphalt_mat = sm
	else:
		var fb := _pbr_mat(TEXTURE_ASPHALT, TEXTURE_ASPHALT_NRM, Color(0.86, 0.82, 0.75), 0.91, Vector3.ONE, false, 0.16)
		fb.metallic = 0.0
		fb.metallic_specular = 0.24
		asphalt_mat = fb

	# Anti-tiling dual-scale rotated world-space ground shader (eliminates striped plank look!)
	var terrain_mat: Material = null
	var gnd_sh_path := "res://assets/shaders/patna_ground_terrain.gdshader"
	if ResourceLoader.exists(gnd_sh_path):
		var gsh := load(gnd_sh_path) as Shader
		var gsm := ShaderMaterial.new()
		gsm.shader = gsh
		gsm.set_shader_parameter("base_tex", load(TEXTURE_CONCRETE) as Texture2D)
		terrain_mat = gsm
	else:
		terrain_mat = _pbr_mat(TEXTURE_CONCRETE, "", Color(0.42, 0.39, 0.35), 0.96, Vector3(0.04, 0.04, 0.04), true, 0.0)

	var dust_mat := _pbr_mat(TEXTURE_CONCRETE, TEXTURE_CONCRETE_NRM, Color(0.58, 0.54, 0.48), 0.94, Vector3(0.28, 0.28, 0.28), true, 0.12)
	var footpath_mat := _pbr_mat(TEXTURE_CONCRETE, TEXTURE_CONCRETE_NRM, Color(0.68, 0.65, 0.60), 0.89, Vector3(0.42, 0.42, 0.42), true, 0.24)
	var facade_mm_mat := _pbr_mat(TEXTURE_FACADE_SHOP, TEXTURE_FACADE_SHOP_NRM, Color(1.0, 1.0, 1.0), 0.86, Vector3(0.085, 0.085, 0.085), true, 0.38)
	facade_mm_mat.vertex_color_use_as_albedo = true
	var win_mat := _simple_mat(Color(0.10, 0.15, 0.24), 0.08)
	win_mat.metallic = 0.80

	var asphalt_hub_mat: Material = asphalt_mat
	if asphalt_mat is ShaderMaterial:
		var hsm := (asphalt_mat as ShaderMaterial).duplicate() as ShaderMaterial
		hsm.set_shader_parameter("shoulder_width", -0.20)
		asphalt_hub_mat = hsm

	return {
		"asphalt": asphalt_mat,
		"asphalt_hub": asphalt_hub_mat,
		"dust": dust_mat,
		"footpath": footpath_mat,
		"terrain": terrain_mat,
		"curb": _pbr_mat(TEXTURE_CONCRETE, TEXTURE_CONCRETE_NRM, Color(0.70, 0.67, 0.62), 0.88, Vector3(0.30, 0.30, 0.30), true, 0.22),
		"median": _pbr_mat(TEXTURE_MEDIAN_BY, TEXTURE_CONCRETE_NRM, Color(0.92, 0.90, 0.86), 0.84, Vector3(0.42, 0.42, 0.42), true, 0.20),
		"white_paint": _simple_mat(Color(0.95, 0.95, 0.93), 0.68),
		"yellow_paint": _simple_mat(Color(0.96, 0.76, 0.12), 0.64),
		"park_grass": _pbr_mat(TEXTURE_GRASS, TEXTURE_GRASS_NRM, Color(0.76, 0.88, 0.68), 0.92, Vector3(0.11, 0.11, 0.11), true, 0.26),
		"park_wall": _pbr_mat(TEXTURE_CONCRETE, TEXTURE_CONCRETE_NRM, Color(0.76, 0.74, 0.70), 0.88, Vector3(0.28, 0.28, 0.28), true, 0.22),
		"park_wall_base": _pbr_mat(TEXTURE_CONCRETE, TEXTURE_CONCRETE_NRM, Color(0.72, 0.38, 0.20), 0.90, Vector3(0.30, 0.30, 0.30), true, 0.22), # damp-stained orange lower band (Samaddar Park)
		"median_guardrail": _simple_mat(Color(0.94, 0.74, 0.08), 0.44), # yellow tubular railing (Kadamkuan Chauraha)
		"pole_concrete": _pbr_mat(TEXTURE_CONCRETE, TEXTURE_CONCRETE_NRM, Color(0.62, 0.62, 0.60), 0.88, Vector3(0.35, 0.35, 0.35), true, 0.20),
		"transformer_green": _simple_mat(Color(0.14, 0.42, 0.24), 0.52),
		"solar_panel": _simple_mat(Color(0.10, 0.18, 0.34), 0.22),
		"chhajja": _pbr_mat(TEXTURE_CONCRETE, TEXTURE_CONCRETE_NRM, Color(0.68, 0.66, 0.63), 0.88, Vector3(0.32, 0.32, 0.32), true, 0.20),
		"drain_slab": _pbr_mat(TEXTURE_CONCRETE, TEXTURE_CONCRETE_NRM, Color(0.56, 0.54, 0.52), 0.90, Vector3(0.40, 0.40, 0.40), true, 0.20),
		"pillar_orange": _simple_mat(Color(0.82, 0.35, 0.13), 0.76),
		"tree_trunk": _simple_mat(Color(0.32, 0.22, 0.14), 0.92),
		"tree_leaf_dark": _pbr_mat(TEXTURE_FOLIAGE, TEXTURE_FOLIAGE_NRM, Color(0.56, 0.76, 0.50), 0.88, Vector3(0.40, 0.40, 0.40), true, 0.30),
		"tree_leaf_light": _pbr_mat(TEXTURE_FOLIAGE, TEXTURE_FOLIAGE_NRM, Color(0.74, 0.90, 0.62), 0.86, Vector3(0.40, 0.40, 0.40), true, 0.30),
		"building_white": _simple_mat(Color(1.0, 1.0, 1.0), 0.84), # fallback for awnings/fascias
		"building_facade_mm": facade_mm_mat,
		"shutter": _pbr_mat(TEXTURE_SHUTTER, TEXTURE_SHUTTER_NRM, Color(0.52, 0.56, 0.62), 0.66, Vector3(0.30, 0.65, 0.30), true, 0.22),
		"window_dark": win_mat,
		"tank_blue": _simple_mat(Color(0.12, 0.36, 0.66), 0.42),
		"wire": _simple_mat(Color(0.09, 0.09, 0.11), 0.76),
		"sign_green": _simple_mat(Color(0.06, 0.40, 0.20), 0.46),
		"sign_post": _simple_mat(Color(0.36, 0.39, 0.43), 0.48),
		"banner_orange": _simple_mat(Color(0.92, 0.44, 0.12), 0.80),
		"banner_yellow": _simple_mat(Color(0.90, 0.72, 0.12), 0.80),
		"banner_green": _simple_mat(Color(0.16, 0.58, 0.34), 0.80),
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


static func _simple_mat(col: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	return m


static func _build_base_terrain(parent: Node3D, mats: Dictionary, drivable: PatnaDrivable) -> void:
	var tb := drivable.road_bounds.grow(28.0) if drivable != null and drivable.road_bounds.size.x > 1.0 else Rect2(WORLD_MIN_X, WORLD_MIN_Z, WORLD_MAX_X - WORLD_MIN_X, WORLD_MAX_Z - WORLD_MIN_Z)
	var w: float = tb.size.x
	var d: float = tb.size.y
	var cx: float = tb.position.x + w * 0.5
	var cz: float = tb.position.y + d * 0.5
	parent.set_meta("patna_world_bounds", tb)

	# Invisible continuous physics ground plane with exact top at Y = 0.0
	var sb := StaticBody3D.new()
	sb.name = "PatnaGroundCollider"
	sb.position = Vector3(cx, -0.5, cz)
	sb.collision_layer = 1
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(w, 1.0, d)
	col.shape = box
	sb.add_child(col)
	parent.add_child(sb)

	# Visual dusty urban ground base strictly below roads (Y = -0.08m)
	var mi := MeshInstance3D.new()
	mi.name = "PatnaTerrainVisual"
	mi.position = Vector3(cx, -0.08, cz)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := PlaneMesh.new()
	pm.size = Vector2(w, d)
	pm.material = mats["terrain"]
	mi.mesh = pm
	parent.add_child(mi)


static func _bake_kerb_distance_texture(drivable: PatnaDrivable, tex_w: int = 512, tex_h: int = 352) -> ImageTexture:
	var b := drivable.road_bounds.grow(4.0)
	var n_px := tex_w * tex_h
	var dists := PackedFloat32Array()
	dists.resize(n_px)
	var max_d := 2.4
	dists.fill(max_d)
	var inv_sx := float(tex_w) / maxf(b.size.x, 1.0)
	var inv_sz := float(tex_h) / maxf(b.size.y, 1.0)
	var sx := b.size.x / float(tex_w)
	var sz := b.size.y / float(tex_h)
	var pad := max_d + 1.5
	for kseg: Dictionary in drivable.kerb_segments:
		var a: Vector2 = kseg["a"]
		var bb: Vector2 = kseg["b"]
		var x0 := clampi(int(floor((minf(a.x, bb.x) - pad - b.position.x) * inv_sx)), 0, tex_w - 1)
		var x1 := clampi(int(ceil((maxf(a.x, bb.x) + pad - b.position.x) * inv_sx)), 0, tex_w - 1)
		var z0 := clampi(int(floor((minf(a.y, bb.y) - pad - b.position.y) * inv_sz)), 0, tex_h - 1)
		var z1 := clampi(int(ceil((maxf(a.y, bb.y) + pad - b.position.y) * inv_sz)), 0, tex_h - 1)
		for py: int in range(z0, z1 + 1):
			var wz: float = b.position.y + (float(py) + 0.5) * sz
			var row_off := py * tex_w
			for px: int in range(x0, x1 + 1):
				var wx: float = b.position.x + (float(px) + 0.5) * sx
				var cp := Geometry2D.get_closest_point_to_segment(Vector2(wx, wz), a, bb)
				var d: float = cp.distance_to(Vector2(wx, wz))
				var idx := row_off + px
				if d < dists[idx]:
					dists[idx] = d
	var data := PackedByteArray()
	data.resize(n_px)
	var inv_max := 255.0 / max_d
	for i: int in range(n_px):
		data[i] = int(clampf(dists[i] * inv_max, 0.0, 255.0))
	var img := Image.create_from_data(tex_w, tex_h, false, Image.FORMAT_L8, data)
	return ImageTexture.create_from_image(img)


static func _append_tri_up_xz(st: SurfaceTool, p0: Vector2, p1: Vector2, p2: Vector2, y: float, uv_scale: float) -> void:
	var v0 := Vector3(p0.x, y, p0.y)
	var v1 := Vector3(p1.x, y, p1.y)
	var v2 := Vector3(p2.x, y, p2.y)
	st.set_normal(Vector3.UP)
	# Godot front-face winding is CLOCKWISE: (v1 - v0).cross(v2 - v0).y <= 0 points toward +Y.
	if (v1 - v0).cross(v2 - v0).y <= 0.0:
		st.set_uv(p0 * uv_scale); st.add_vertex(v0)
		st.set_uv(p1 * uv_scale); st.add_vertex(v1)
		st.set_uv(p2 * uv_scale); st.add_vertex(v2)
	else:
		st.set_uv(p0 * uv_scale); st.add_vertex(v0)
		st.set_uv(p2 * uv_scale); st.add_vertex(v2)
		st.set_uv(p1 * uv_scale); st.add_vertex(v1)


static func _append_simple_poly_xz(st: SurfaceTool, poly: PackedVector2Array, y: float, uv_scale: float) -> void:
	if poly.size() < 3:
		return
	var tris := Geometry2D.triangulate_polygon(poly)
	if tris.is_empty():
		return
	var i := 0
	while i + 2 < tris.size():
		_append_tri_up_xz(st, poly[tris[i]], poly[tris[i + 1]], poly[tris[i + 2]], y, uv_scale)
		i += 3


static func _append_kerb_extrusion(st: SurfaceTool, seg: Dictionary, kerb_w: float, kerb_h: float, base_y: float) -> void:
	var a: Vector2 = seg["a"]
	var b: Vector2 = seg["b"]
	var n: Vector2 = seg["normal_out"]
	var a_out := a + n * kerb_w
	var b_out := b + n * kerb_w
	var top_y := base_y + kerb_h
	# Top cap facing UP
	_append_tri_up_xz(st, a, b, b_out, top_y, 0.45)
	_append_tri_up_xz(st, a, b_out, a_out, top_y, 0.45)
	# Inner vertical face facing asphalt (-n), CW winding
	var v0 := Vector3(a.x, base_y, a.y)
	var v1 := Vector3(b.x, base_y, b.y)
	var v2 := Vector3(b.x, top_y, b.y)
	var v3 := Vector3(a.x, top_y, a.y)
	var fn := Vector3(-n.x, 0.0, -n.y)
	st.set_normal(fn)
	if (v1 - v0).cross(v2 - v0).dot(fn) <= 0.0:
		st.set_uv(Vector2(0, 0)); st.add_vertex(v0)
		st.set_uv(Vector2(1, 0)); st.add_vertex(v1)
		st.set_uv(Vector2(1, 0.3)); st.add_vertex(v2)
		st.set_uv(Vector2(0, 0)); st.add_vertex(v0)
		st.set_uv(Vector2(1, 0.3)); st.add_vertex(v2)
		st.set_uv(Vector2(0, 0.3)); st.add_vertex(v3)
	else:
		st.set_uv(Vector2(0, 0)); st.add_vertex(v0)
		st.set_uv(Vector2(1, 0.3)); st.add_vertex(v2)
		st.set_uv(Vector2(1, 0)); st.add_vertex(v1)
		st.set_uv(Vector2(0, 0)); st.add_vertex(v0)
		st.set_uv(Vector2(0, 0.3)); st.add_vertex(v3)
		st.set_uv(Vector2(1, 0.3)); st.add_vertex(v2)


static func _build_roads_and_junctions(parent: Node3D, origin: Vector3, mats: Dictionary, segs: Array[Dictionary], drivable: PatnaDrivable) -> void:
	# 1. Bake organic world-space kerb-distance map so dust hugs every curved kerb, fillet & golambar rim (zero stripes!)
	var road_mat: Material = mats["asphalt"]
	if road_mat is ShaderMaterial:
		var k_tex := _bake_kerb_distance_texture(drivable, 512, 352)
		var kb := drivable.road_bounds.grow(4.0)
		var rsm := (road_mat as ShaderMaterial).duplicate() as ShaderMaterial
		rsm.set_shader_parameter("use_kerb_map", true)
		rsm.set_shader_parameter("kerb_dist_tex", k_tex)
		rsm.set_shader_parameter("kerb_bounds", Vector4(origin.x + kb.position.x, origin.z + kb.position.y, kb.size.x, kb.size.y))
		road_mat = rsm

	# 2. ONE unified road surface per tile (zero overlapping discs, hexagons, or z-fighting!)
	var tile_sts: Dictionary = {} # Vector2i -> SurfaceTool
	for entry: Dictionary in drivable.get_tiled_simple_road_polys(PatnaDrivable.TILE_SZ):
		var tid: Vector2i = entry["tile"]
		if not tile_sts.has(tid):
			var tst := SurfaceTool.new()
			tst.begin(Mesh.PRIMITIVE_TRIANGLES)
			tile_sts[tid] = tst
		_append_simple_poly_xz(tile_sts[tid] as SurfaceTool, entry["poly"] as PackedVector2Array, 0.000, 0.16)
	for tid: Vector2i in tile_sts.keys():
		_commit_surface_mesh(parent, "PatnaRoadTile_%d_%d" % [tid.x, tid.y], tile_sts[tid] as SurfaceTool, road_mat, false)

	# 3. Unified concrete drain band (narrow galis & all outer road margins) + raised footpaths on wide roads
	var st_drain := SurfaceTool.new()
	st_drain.begin(Mesh.PRIMITIVE_TRIANGLES)
	for entry: Dictionary in drivable.get_tiled_simple_band_polys(drivable.footpath_outer_polys, PatnaDrivable.TILE_SZ):
		_append_simple_poly_xz(st_drain, entry["poly"] as PackedVector2Array, 0.055, 0.30)
	_commit_surface_mesh(parent, "PatnaDrainBand", st_drain, mats["drain_slab"], false)

	var st_fp := SurfaceTool.new()
	st_fp.begin(Mesh.PRIMITIVE_TRIANGLES)
	for entry: Dictionary in drivable.get_tiled_simple_band_polys(drivable.wide_footpath_polys, PatnaDrivable.TILE_SZ):
		_append_simple_poly_xz(st_fp, entry["poly"] as PackedVector2Array, 0.115, 0.38)
	_commit_surface_mesh(parent, "PatnaFootpaths", st_fp, mats["footpath"], false)

	# 4. Continuous raised concrete kerb along every kerb segment (including junction corners & golambar islands)
	var st_kerb := SurfaceTool.new()
	st_kerb.begin(Mesh.PRIMITIVE_TRIANGLES)
	for kseg: Dictionary in drivable.kerb_segments:
		_append_kerb_extrusion(st_kerb, kseg, 0.24, 0.145, -0.02)
	_commit_surface_mesh(parent, "PatnaRoadKerbs", st_kerb, mats["curb"], false)

	# 5. Clean painted lane markings (+0.020m above unified asphalt) & arterial medians
	var st_white := SurfaceTool.new()
	st_white.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_yellow := SurfaceTool.new()
	st_yellow.begin(Mesh.PRIMITIVE_TRIANGLES)
	var median_transforms: Array[Transform3D] = []

	for s: Dictionary in segs:
		var a: Vector2 = s["a"]
		var b: Vector2 = s["b"]
		var right: Vector2 = s["right"]
		var dir: Vector2 = s["dir"]
		var w: float = float(s["width"])
		var hw: float = w * 0.5
		var seg_len: float = float(s["len"])
		var is_divided: bool = bool(s["divided"])
		var tier: String = str(s["tier"])
		var from_rb: bool = str(PatnaRoadGraph.NODES[s["from"]].get("kind", "")) == "roundabout"
		var to_rb: bool = str(PatnaRoadGraph.NODES[s["to"]].get("kind", "")) == "roundabout"
		var m_start: float = float(PatnaRoadGraph.NODES[s["from"]].get("radius", 20.0)) + 0.5 if from_rb else (hw + 2.0)
		var m_end: float = float(PatnaRoadGraph.NODES[s["to"]].get("radius", 20.0)) + 0.5 if to_rb else (hw + 2.0)
		if _is_slice_edge(s):
			continue

		var edge_inset: float = hw - 0.26
		if tier == PatnaRoadGraph.TIER_ARTERIAL or tier == PatnaRoadGraph.TIER_MARKET:
			if seg_len > m_start + m_end + 1.0:
				_add_line_strip_xz(st_white, a + dir * m_start, b - dir * m_end, right, edge_inset, 0.14, 0.020)
				_add_line_strip_xz(st_white, a + dir * m_start, b - dir * m_end, right, -edge_inset, 0.14, 0.020)
			if is_divided:
				if seg_len > m_start + m_end + 1.0:
					_add_line_strip_xz(st_yellow, a + dir * m_start, b - dir * m_end, right, 0.55, 0.14, 0.020)
					_add_line_strip_xz(st_yellow, a + dir * m_start, b - dir * m_end, right, -0.55, 0.14, 0.020)
				var d_start: float = maxf(m_start + 2.0, 9.5)
				var d_end: float = maxf(m_end + 2.0, 9.5)
				if seg_len > d_start + d_end + 8.0:
					var div_len: float = seg_len - d_start - d_end
					var mid2: Vector2 = a + dir * (d_start + div_len * 0.5)
					var yaw: float = atan2(dir.x, dir.y)
					median_transforms.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(0.75, 0.62, div_len)), Vector3(mid2.x, 0.31, mid2.y)))
			else:
				var d_pos: float = m_start + 2.0
				while d_pos + 3.2 < seg_len - m_end - 2.0:
					_add_line_strip_xz(st_white, a + dir * d_pos, a + dir * (d_pos + 3.0), right, 0.0, 0.14, 0.020)
					d_pos += 7.5
		else:
			if w >= 4.4 and seg_len > m_start + m_end + 8.0:
				var gp: float = m_start + 1.5
				while gp + 2.5 < seg_len - m_end - 1.5:
					_add_line_strip_xz(st_yellow, a + dir * gp, a + dir * (gp + 2.2), right, 0.0, 0.10, 0.020)
					gp += 9.5

	# 6. Golambar roundabouts: clean concentric lane markings + raised kerbed green island
	for isl: Dictionary in drivable.get_roundabout_islands():
		var np: Vector2 = isl["center"]
		var r_in: float = float(isl["radius"])
		var r_out: float = float(isl["r_out"])
		var r_mid: float = (r_in + r_out) * 0.5
		_add_ring_xz(st_white, np, r_out - 0.55, r_out - 0.35, 0.020, 40)
		_add_ring_xz(st_yellow, np, r_in + 0.35, r_in + 0.55, 0.020, 36)
		# Dashed white mid-carriageway lane guide around the annulus
		for i: int in range(18):
			var a0 := (float(i) / 18.0) * TAU
			var a1 := a0 + (TAU / 36.0)
			var p0 := np + Vector2(cos(a0), sin(a0)) * r_mid
			var p1 := np + Vector2(cos(a1), sin(a1)) * r_mid
			var rt := Vector2(-(p1 - p0).normalized().y, (p1 - p0).normalized().x)
			_add_line_strip_xz(st_white, p0, p1, rt, 0.0, 0.14, 0.020)
		_build_roundabout_island(parent, mats, np, r_in)

	_commit_surface_mesh(parent, "PatnaWhiteMarkings", st_white, mats["white_paint"], false)
	_commit_surface_mesh(parent, "PatnaYellowMarkings", st_yellow, mats["yellow_paint"], false)

	# Concrete medians with yellow tubular guardrails (Kadamkuan Chauraha / Rajendra Path / Exhibition Rd)
	if not median_transforms.is_empty():
		var med_mesh := BoxMesh.new()
		med_mesh.size = Vector3.ONE
		med_mesh.material = mats["median"]
		_add_multimesh(parent, "PatnaArterialMediansMM", med_mesh, median_transforms, false)

		var rail_xforms: Array[Transform3D] = []
		var stripe_xforms: Array[Transform3D] = []
		for mt: Transform3D in median_transforms:
			var sb := StaticBody3D.new()
			sb.collision_layer = 1
			sb.add_to_group("world_obstacle")
			sb.position = mt.origin
			var m_w := mt.basis.x.length()
			var m_h := mt.basis.y.length()
			var m_l := mt.basis.z.length()
			var bx := BoxShape3D.new()
			bx.size = Vector3(m_w, m_h, m_l)
			var col := CollisionShape3D.new()
			col.shape = bx
			sb.rotation.y = atan2(mt.basis.z.x, mt.basis.z.z)
			sb.add_child(col)
			parent.add_child(sb)

			var yaw_m := atan2(mt.basis.z.x, mt.basis.z.z)
			rail_xforms.append(Transform3D(Basis(Vector3.UP, yaw_m) * Basis.from_scale(Vector3(0.10, 0.10, m_l)), Vector3(mt.origin.x, 0.98, mt.origin.z)))
			stripe_xforms.append(Transform3D(Basis(Vector3.UP, yaw_m) * Basis.from_scale(Vector3(m_w + 0.04, 0.24, 1.4)), Vector3(mt.origin.x, 0.36, mt.origin.z) + mt.basis.z.normalized() * (m_l * 0.5 - 0.7)))
			stripe_xforms.append(Transform3D(Basis(Vector3.UP, yaw_m) * Basis.from_scale(Vector3(m_w + 0.04, 0.24, 1.4)), Vector3(mt.origin.x, 0.36, mt.origin.z) - mt.basis.z.normalized() * (m_l * 0.5 - 0.7)))

		var rail_m := BoxMesh.new(); rail_m.size = Vector3.ONE; rail_m.material = mats["median_guardrail"]
		_add_multimesh(parent, "PatnaMedianGuardrailsMM", rail_m, rail_xforms, false)
		var st_m := BoxMesh.new(); st_m.size = Vector3.ONE; st_m.material = mats["yellow_paint"]
		_add_multimesh(parent, "PatnaMedianStripesMM", st_m, stripe_xforms, false)


static func _build_kerb_barriers(parent: Node3D, drivable: PatnaDrivable, is_free_roam: bool = false) -> void:
	var pm := PhysicsMaterial.new()
	pm.friction = 0.02
	pm.bounce = 0.0
	var tile_bodies: Dictionary = {} # Vector2i -> StaticBody3D
	var barrier_h := 1.5
	var thick := 0.36
	var overlap := 0.18
	for kseg: Dictionary in drivable.kerb_segments:
		# Leave the FreeRoam west entry mouth open where PatnaDrivable joins the CityArterial bridge
		if is_free_roam and PatnaDrivable.is_west_entry_mouth(kseg):
			continue
		var a: Vector2 = kseg["a"]
		var b: Vector2 = kseg["b"]
		var n_out: Vector2 = kseg["normal_out"]
		var ab := b - a
		var seg_len := ab.length()
		if seg_len < 0.04:
			continue
		var mid := (a + b) * 0.5
		var tid := Vector2i(int(floor(mid.x / PatnaDrivable.TILE_SZ)), int(floor(mid.y / PatnaDrivable.TILE_SZ)))
		if not tile_bodies.has(tid):
			var sb := StaticBody3D.new()
			sb.name = "PatnaKerbBarriers_%d_%d" % [tid.x, tid.y]
			sb.collision_layer = 4 # layer 3 only: player mask includes it; traffic/camera ignore it
			sb.collision_mask = 0
			sb.physics_material_override = pm
			sb.add_to_group("road_barrier")
			tile_bodies[tid] = sb
		var body := tile_bodies[tid] as StaticBody3D
		var t_dir := ab / seg_len
		var bx_axis := Vector3(t_dir.x, 0.0, t_dir.y)
		var bz_axis := Vector3(n_out.x, 0.0, n_out.y)
		# Keep right-handed orthonormal basis (det > 0)
		if bx_axis.cross(Vector3.UP).dot(bz_axis) < 0.0:
			bx_axis = -bx_axis
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(seg_len + overlap * 2.0, barrier_h, thick)
		col.shape = box
		var center2 := mid + n_out * (thick * 0.5)
		col.transform = Transform3D(Basis(bx_axis, Vector3.UP, bz_axis), Vector3(center2.x, barrier_h * 0.5, center2.y))
		body.add_child(col)
	for tid: Vector2i in tile_bodies.keys():
		parent.add_child(tile_bodies[tid] as StaticBody3D)


static func _build_roundabout_island(parent: Node3D, mats: Dictionary, center: Vector2, radius: float) -> void:
	var curb := MeshInstance3D.new()
	curb.name = "PatnaRoundaboutCurb"
	curb.position = Vector3(center.x, 0.25, center.y)
	var cc := CylinderMesh.new()
	cc.top_radius = radius
	cc.bottom_radius = radius + 0.3
	cc.height = 0.50
	cc.radial_segments = 24
	cc.material = mats["curb"]
	curb.mesh = cc
	parent.add_child(curb)

	var sb := StaticBody3D.new()
	sb.name = "PatnaRoundaboutCollider"
	sb.collision_layer = 1
	sb.add_to_group("world_obstacle")
	sb.position = Vector3(center.x, 0.35, center.y)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = radius
	sh.height = 0.70
	cs.shape = sh
	sb.add_child(cs)
	parent.add_child(sb)

	var lawn := MeshInstance3D.new()
	lawn.name = "PatnaRoundaboutLawn"
	lawn.position = Vector3(center.x, 0.52, center.y)
	var lc := CylinderMesh.new()
	lc.top_radius = radius - 0.5
	lc.bottom_radius = radius - 0.5
	lc.height = 0.08
	lc.radial_segments = 24
	lc.material = mats["park_grass"]
	lawn.mesh = lc
	parent.add_child(lawn)

	# Central monument pillar + ring of leafy trees
	var pillar := MeshInstance3D.new()
	pillar.name = "PatnaRoundaboutPillar"
	pillar.position = Vector3(center.x, 2.8, center.y)
	var pm := CylinderMesh.new()
	pm.top_radius = 1.2
	pm.bottom_radius = 2.0
	pm.height = 4.6
	pm.material = mats["park_wall"]
	pillar.mesh = pm
	parent.add_child(pillar)


static func _park_touches_road(c: Vector2, sz: Vector2, drivable: PatnaDrivable, max_dist: float = 16.0) -> bool:
	var hx := sz.x * 0.5
	var hz := sz.y * 0.5
	var samples: Array[Vector2] = [
		c,
		c + Vector2(-hx, -hz), c + Vector2(hx, -hz), c + Vector2(-hx, hz), c + Vector2(hx, hz),
		c + Vector2(0.0, -hz), c + Vector2(0.0, hz), c + Vector2(-hx, 0.0), c + Vector2(hx, 0.0),
	]
	for sp: Vector2 in samples:
		if drivable.distance_to_drivable(sp) <= max_dist:
			return true
	return false


static func _build_parks_and_greenery(parent: Node3D, mats: Dictionary, segs: Array[Dictionary], drivable: PatnaDrivable) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 800001 # Patna pincode seed for deterministic greenery!

	var trunk_xforms: Array[Transform3D] = []
	var canopy_dark_xforms: Array[Transform3D] = []
	var canopy_light_xforms: Array[Transform3D] = []
	var kept_parks: Array[String] = []
	var dropped_parks: Array[String] = []

	for pk: Dictionary in PatnaRoadGraph.PARKS:
		var c: Vector2 = pk["center"]
		var sz: Vector2 = pk["size"]
		var pname := str(pk["name"])
		if not _park_touches_road(c, sz, drivable, 16.0):
			dropped_parks.append(pname)
			continue
		kept_parks.append(pname)
		var tree_cnt: int = int(pk["trees"])

		var lawn := MeshInstance3D.new()
		lawn.name = "Park_%s" % pname.replace(" ", "_")
		lawn.position = Vector3(c.x, 0.02, c.y)
		lawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var pm := BoxMesh.new()
		pm.size = Vector3(sz.x, 0.05, sz.y)
		pm.material = mats["park_grass"]
		lawn.mesh = pm
		parent.add_child(lawn)

		# Low weathered gray plaster boundary wall with orange damp-stained base (Samaddar Park / Subhash / Shahi)
		if pname != "Gandhi Maidan Lawn":
			var wall_h := 1.05
			for side_info: Array in [
				[Vector3(c.x, wall_h * 0.5, c.y - sz.y * 0.5), Vector3(sz.x, wall_h, 0.45), Vector3(c.x, 0.22, c.y - sz.y * 0.5), Vector3(sz.x + 0.04, 0.44, 0.49)],
				[Vector3(c.x, wall_h * 0.5, c.y + sz.y * 0.5), Vector3(sz.x, wall_h, 0.45), Vector3(c.x, 0.22, c.y + sz.y * 0.5), Vector3(sz.x + 0.04, 0.44, 0.49)],
				[Vector3(c.x - sz.x * 0.5, wall_h * 0.5, c.y), Vector3(0.45, wall_h, sz.y), Vector3(c.x - sz.x * 0.5, 0.22, c.y), Vector3(0.49, 0.44, sz.y + 0.04)],
				[Vector3(c.x + sz.x * 0.5, wall_h * 0.5, c.y), Vector3(0.45, wall_h, sz.y), Vector3(c.x + sz.x * 0.5, 0.22, c.y), Vector3(0.49, 0.44, sz.y + 0.04)],
			]:
				var wmi := MeshInstance3D.new()
				wmi.position = side_info[0] as Vector3
				var wbm := BoxMesh.new()
				wbm.size = side_info[1] as Vector3
				wbm.material = mats["park_wall"]
				wmi.mesh = wbm
				parent.add_child(wmi)

				var bmi := MeshInstance3D.new()
				bmi.position = side_info[2] as Vector3
				var bbm := BoxMesh.new()
				bbm.size = side_info[3] as Vector3
				bbm.material = mats["park_wall_base"]
				bmi.mesh = bbm
				parent.add_child(bmi)

		for _ti: int in range(tree_cnt):
			var tx: float = c.x + rng.randf_range(-sz.x * 0.42, sz.x * 0.42)
			var tz: float = c.y + rng.randf_range(-sz.y * 0.42, sz.y * 0.42)
			var rad: float = rng.randf_range(2.6, 4.4)
			var tp2 := Vector2(tx, tz)
			if _min_dist_to_roads(tp2, segs) <= rad + 0.25 or drivable.distance_to_drivable(tp2) > 25.0:
				continue
			_append_tree(trunk_xforms, canopy_dark_xforms, canopy_light_xforms, tx, tz, rng, 1.0, rad)

	parent.set_meta("patna_kept_parks", kept_parks)
	parent.set_meta("patna_dropped_parks", dropped_parks)

	# Roadside avenue trees along S Gandhi Maidan Rd & Exhibition Rd
	for s: Dictionary in segs:
		if str(s["tier"]) == PatnaRoadGraph.TIER_ARTERIAL:
			var a: Vector2 = s["a"]
			var dir: Vector2 = s["dir"]
			var right: Vector2 = s["right"]
			var hw: float = float(s["width"]) * 0.5
			var seg_len: float = float(s["len"])
			var step_t: float = 16.0
			while step_t < seg_len - 12.0:
				for side: float in [-1.0, 1.0]:
					var sc_m: float = 0.85
					var rad: float = rng.randf_range(2.4, 3.6) * sc_m
					var p2: Vector2 = a + dir * step_t + right * (side * (hw + rad + 0.8))
					if _min_dist_to_roads(p2, segs) > rad + 0.25:
						_append_tree(trunk_xforms, canopy_dark_xforms, canopy_light_xforms, p2.x, p2.y, rng, sc_m, rad)
				step_t += 22.0

	# Scattered neem & peepal corner trees overhanging Daldali, Janak Kishore, Gali No 3, Kadamkuan & Thakurbari
	for tc_node: String in ["daldali_park", "daldali_janak", "janak_mid", "kadamkuan_chauraha", "gali3_mid", "thakurbari_park", "pirmohani_chowk"]:
		var np: Vector2 = PatnaRoadGraph.get_node_pos(tc_node)
		for _k: int in range(3):
			var tx: float = np.x + rng.randf_range(-16.0, 16.0)
			var tz: float = np.y + rng.randf_range(-16.0, 16.0)
			var sc_m: float = 0.92
			var rad: float = rng.randf_range(2.4, 3.8) * sc_m
			if _min_dist_to_roads(Vector2(tx, tz), segs) > rad + 0.25:
				_append_tree(trunk_xforms, canopy_dark_xforms, canopy_light_xforms, tx, tz, rng, sc_m, rad)

	if not trunk_xforms.is_empty():
		var trunk_m := CylinderMesh.new()
		trunk_m.top_radius = 0.24
		trunk_m.bottom_radius = 0.36
		trunk_m.height = 1.0
		trunk_m.radial_segments = 6
		trunk_m.material = mats["tree_trunk"]
		_add_multimesh(parent, "PatnaTreeTrunks", trunk_m, trunk_xforms, false)

	if not canopy_dark_xforms.is_empty():
		var leaf_d := SphereMesh.new()
		leaf_d.radius = 1.0
		leaf_d.height = 1.65
		leaf_d.radial_segments = 8
		leaf_d.rings = 5
		leaf_d.material = mats["tree_leaf_dark"]
		_add_multimesh(parent, "PatnaTreeCanopyDark", leaf_d, canopy_dark_xforms, false)

	if not canopy_light_xforms.is_empty():
		var leaf_l := SphereMesh.new()
		leaf_l.radius = 1.0
		leaf_l.height = 1.55
		leaf_l.radial_segments = 8
		leaf_l.rings = 5
		leaf_l.material = mats["tree_leaf_light"]
		_add_multimesh(parent, "PatnaTreeCanopyLight", leaf_l, canopy_light_xforms, false)


static func _append_tree(
	trunks: Array[Transform3D],
	darks: Array[Transform3D],
	lights: Array[Transform3D],
	x: float,
	z: float,
	rng: RandomNumberGenerator,
	scale_mult: float = 1.0,
	forced_rad: float = -1.0
) -> void:
	var th: float = rng.randf_range(3.2, 5.2) * scale_mult
	var rad: float = forced_rad if forced_rad > 0.0 else rng.randf_range(2.6, 4.4) * scale_mult
	# Extend trunk firmly up INTO the canopy so it never appears detached
	var trunk_top := th + rad * 0.55
	trunks.append(Transform3D(Basis.from_scale(Vector3(1.0, trunk_top, 1.0)), Vector3(x, trunk_top * 0.5, z)))
	# 3 angled main branches radiating from upper trunk into canopy lobes (zero extra draw calls!)
	var base_y := th * 0.68
	var br_len := maxf(rad * 0.85, 1.6)
	var b_ang0 := rng.randf() * TAU
	for bi: int in range(3):
		var ang := b_ang0 + float(bi) * (TAU / 3.0) + rng.randf_range(-0.25, 0.25)
		var tilt := rng.randf_range(0.55, 0.82)
		var br_dir := Vector3(cos(ang) * sin(tilt), cos(tilt), sin(ang) * sin(tilt)).normalized()
		var br_mid := Vector3(x, base_y, z) + br_dir * (br_len * 0.5)
		var up_axis := Vector3.UP
		var rot_axis := up_axis.cross(br_dir)
		var br_basis := Basis.IDENTITY
		if rot_axis.length_squared() > 0.0001:
			br_basis = Basis(rot_axis.normalized(), acos(clampf(up_axis.dot(br_dir), -1.0, 1.0)))
		br_basis = br_basis * Basis.from_scale(Vector3(0.45, br_len, 0.45))
		trunks.append(Transform3D(br_basis, br_mid))
	darks.append(Transform3D(Basis.from_scale(Vector3(rad, rad * 0.85, rad)), Vector3(x, th + rad * 0.45, z)))
	lights.append(Transform3D(Basis.from_scale(Vector3(rad * 0.72, rad * 0.65, rad * 0.72)), Vector3(x + rng.randf_range(-0.9, 0.9), th + rad * 0.85, z + rng.randf_range(-0.9, 0.9))))


static func _obb_overlap_2d(a: Dictionary, b: Dictionary, shrink: float = 0.08) -> bool:
	var dc := Vector2(float(b["cx"]) - float(a["cx"]), float(b["cz"]) - float(a["cz"]))
	var ahw := maxf(float(a["hw"]) - shrink, 0.05)
	var ahd := maxf(float(a["hd"]) - shrink, 0.05)
	var bhw := maxf(float(b["hw"]) - shrink, 0.05)
	var bhd := maxf(float(b["hd"]) - shrink, 0.05)
	var ax := Vector2(float(a["ux"]), float(a["uz"]))
	var az := Vector2(-ax.y, ax.x)
	var bx := Vector2(float(b["ux"]), float(b["uz"]))
	var bz := Vector2(-bx.y, bx.x)
	var axes: Array[Vector2] = [ax, az, bx, bz]
	for axis: Vector2 in axes:
		var ra := absf(axis.dot(ax)) * ahw + absf(axis.dot(az)) * ahd
		var rb := absf(axis.dot(bx)) * bhw + absf(axis.dot(bz)) * bhd
		if absf(dc.dot(axis)) >= ra + rb:
			return false
	return true


static func _fp_grid_overlaps(grid: Dictionary, placed: Array[Dictionary], obb: Dictionary, shrink: float = 0.08) -> bool:
	var r := sqrt(float(obb["hw"]) * float(obb["hw"]) + float(obb["hd"]) * float(obb["hd"])) + 4.5
	var cs := 16.0
	var x0 := int(floor((float(obb["cx"]) - r) / cs))
	var x1 := int(floor((float(obb["cx"]) + r) / cs))
	var z0 := int(floor((float(obb["cz"]) - r) / cs))
	var z1 := int(floor((float(obb["cz"]) + r) / cs))
	for gx: int in range(x0, x1 + 1):
		for gz: int in range(z0, z1 + 1):
			var ck := Vector2i(gx, gz)
			if not grid.has(ck):
				continue
			for idx: int in (grid[ck] as Array[int]):
				if _obb_overlap_2d(obb, placed[idx], shrink):
					return true
	return false


static func _fp_grid_insert(grid: Dictionary, placed: Array[Dictionary], obb: Dictionary) -> void:
	var idx := placed.size()
	placed.append(obb)
	var cs := 16.0
	var r := sqrt(float(obb["hw"]) * float(obb["hw"]) + float(obb["hd"]) * float(obb["hd"]))
	var x0 := int(floor((float(obb["cx"]) - r) / cs))
	var x1 := int(floor((float(obb["cx"]) + r) / cs))
	var z0 := int(floor((float(obb["cz"]) - r) / cs))
	var z1 := int(floor((float(obb["cz"]) + r) / cs))
	for gx: int in range(x0, x1 + 1):
		for gz: int in range(z0, z1 + 1):
			var ck := Vector2i(gx, gz)
			if not grid.has(ck):
				var arr: Array[int] = []
				grid[ck] = arr
			(grid[ck] as Array[int]).append(idx)


static func _nearest_road_edge(p: Vector2, segs: Array[Dictionary]) -> Dictionary:
	var best: Dictionary = {}
	var best_d := 1e18
	for s: Dictionary in segs:
		var cp := Geometry2D.get_closest_point_to_segment(p, s["a"] as Vector2, s["b"] as Vector2)
		var d := p.distance_squared_to(cp)
		if d < best_d:
			best_d = d
			best = s
	return best


static func _is_on_roundabout_island(p: Vector2, drivable: PatnaDrivable) -> bool:
	for isl: Dictionary in drivable.get_roundabout_islands():
		var c: Vector2 = isl["center"]
		if p.distance_to(c) < float(isl["radius"]) + 1.5:
			return true
	return false


static func _is_near_slice_frontage(p: Vector2, segs: Array[Dictionary]) -> bool:
	for s: Dictionary in segs:
		if not _is_slice_edge(s):
			continue
		var cp := Geometry2D.get_closest_point_to_segment(p, s["a"] as Vector2, s["b"] as Vector2)
		if p.distance_to(cp) <= float(s["width"]) * 0.5 + 4.2:
			return true
	return false


static func _build_urban_canyon(parent: Node3D, mats: Dictionary, segs: Array[Dictionary], drivable: PatnaDrivable) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 202612

	var b_xforms: Array[Transform3D] = []
	var b_colors: Array[Color] = []
	var awn_xforms: Array[Transform3D] = []
	var awn_colors: Array[Color] = []
	var fascia_xforms: Array[Transform3D] = []
	var fascia_colors: Array[Color] = []
	var chhajja_xforms: Array[Transform3D] = []
	var shutter_xforms: Array[Transform3D] = []
	var tank_xforms: Array[Transform3D] = []
	var solar_xforms: Array[Transform3D] = []
	var win_xforms: Array[Transform3D] = []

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

	# Single shared StaticBody3D for all modular building/filler wall colliders (1 Jolt body instead of 5,500+!)
	var mod_col_body := StaticBody3D.new()
	mod_col_body.name = "PatnaModBuildingColliders"
	mod_col_body.collision_layer = 1
	mod_col_body.add_to_group("world_obstacle")

	var shop_stats: Dictionary = {}
	var shutter_stats: Dictionary = {"total_closed": 0, "adjacent_same": 0, "counts": [0, 0, 0, 0, 0, 0, 0, 0]}
	var closed_streak_by_road: Dictionary = {}
	var last_shutter_by_road: Dictionary = {}
	var is_free_roam := (parent.name == "DaldaliGaliBranch")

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

				var col := CollisionShape3D.new()
				var bx := BoxShape3D.new()
				bx.size = Vector3(cw, col_h, cd)
				col.shape = bx
				col.position = Vector3(cc2.x, col_h * 0.5, cc2.y)
				col.rotation.y = face_yaw
				mod_col_body.add_child(col)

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

	parent.add_child(mod_col_body)
	PatnaModularKit.commit_chunks(parent, mod_chunk_batches)

	# T4: off-road 22m back-row building grid REMOVED completely (zero uncollided off-road buildings).

	if not shutter_xforms.is_empty():
		var shm := BoxMesh.new()
		shm.size = Vector3.ONE
		shm.material = mats["shutter"]
		_add_multimesh(parent, "PatnaShopShuttersMM", shm, shutter_xforms, false)

	if not win_xforms.is_empty():
		var wm := BoxMesh.new()
		wm.size = Vector3.ONE
		wm.material = mats["window_dark"]
		_add_multimesh(parent, "PatnaWindowsMM", wm, win_xforms, false)

	if not awn_xforms.is_empty():
		var am := BoxMesh.new()
		am.size = Vector3.ONE
		am.material = mats["building_white"]
		_add_colored_multimesh(parent, "PatnaShopAwningsMM", am, awn_xforms, awn_colors, false)

	if not fascia_xforms.is_empty():
		var fm := BoxMesh.new()
		fm.size = Vector3.ONE
		fm.material = mats["building_white"]
		_add_colored_multimesh(parent, "PatnaShopFasciasMM", fm, fascia_xforms, fascia_colors, false)

	if not chhajja_xforms.is_empty():
		var cm := BoxMesh.new()
		cm.size = Vector3.ONE
		cm.material = mats["chhajja"]
		_add_multimesh(parent, "PatnaChhajjasMM", cm, chhajja_xforms, false)

	if not solar_xforms.is_empty():
		var sm := BoxMesh.new()
		sm.size = Vector3.ONE
		sm.material = mats["solar_panel"]
		_add_multimesh(parent, "PatnaSolarPanelsMM", sm, solar_xforms, false)

	if not tank_xforms.is_empty():
		var tm := CylinderMesh.new()
		tm.top_radius = 0.72
		tm.bottom_radius = 0.72
		tm.height = 1.0
		tm.radial_segments = 8
		tm.material = mats["tank_blue"]
		_add_multimesh(parent, "PatnaWaterTanksMM", tm, tank_xforms, false)


static func _build_street_details(parent: Node3D, load_model_cb: Callable, mats: Dictionary, segs: Array[Dictionary]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242

	var wire_xforms: Array[Transform3D] = []
	var pole_xforms: Array[Transform3D] = []
	var tx_xforms: Array[Transform3D] = []
	var banner_orange: Array[Transform3D] = []
	var banner_yellow: Array[Transform3D] = []
	var banner_green: Array[Transform3D] = []

	for s: Dictionary in segs:
		if _is_slice_edge(s):
			continue # Provided cleanly by daldali_slice.scn!
		var a: Vector2 = s["a"]
		var dir: Vector2 = s["dir"]
		var right: Vector2 = s["right"]
		var w: float = float(s["width"])
		var seg_len: float = float(s["len"])
		var tier: String = str(s["tier"])
		var sname: String = str(s["name"])
		var yaw: float = atan2(dir.x, dir.y)
		var yaw_deg: float = rad_to_deg(yaw)

		# Overhead sagging electric wires, concrete utility poles & green transformer inside narrow galis
		if tier == PatnaRoadGraph.TIER_GALI or tier == PatnaRoadGraph.TIER_TIGHT_GALI:
			var wd: float = 10.0
			var bi: int = 0
			while wd < seg_len - 10.0:
				var p2: Vector2 = a + dir * wd
				var span_sc := Basis.from_scale(Vector3(w + 2.6, 0.04, 0.04))
				wire_xforms.append(Transform3D(Basis(Vector3.UP, yaw) * span_sc, Vector3(p2.x, 5.1, p2.y)))
				# Concrete utility pole alternating sides cleanly outside carriageway + awning setback
				var pole_side := -1.0 if bi % 2 == 0 else 1.0
				var pole_p := p2 + right * (pole_side * (w * 0.5 + 1.15))
				if p2.distance_to(Vector2(2.0, -24.0)) > 10.0: # keep hero spawn sightline unobstructed
					pole_xforms.append(Transform3D(Basis.from_scale(Vector3(0.18, 6.0, 0.18)), Vector3(pole_p.x, 3.0, pole_p.y)))
				if sname.contains("Daldali") and bi == 1:
					var tx_p := pole_p + right * (pole_side * 0.35)
					tx_xforms.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(0.85, 1.05, 0.62)), Vector3(tx_p.x, 3.6, tx_p.y)))
				if bool(s["has_shops"]) and bi % 3 == 1:
					var bsc := Basis.from_scale(Vector3(w + 2.2, 0.42, 0.06))
					var bt := Transform3D(Basis(Vector3.UP, yaw + rng.randf_range(-0.08, 0.08)) * bsc, Vector3(p2.x, 4.7, p2.y))
					match bi % 3:
						0: banner_orange.append(bt)
						1: banner_yellow.append(bt)
						_: banner_green.append(bt)
				wd += 22.0
				bi += 1

		# Speed breakers on busy galis (Daldali Rd, Janak Kishore, Park Rd, Loha Singh, Thakurbari)
		if seg_len > 36.0 and (sname.contains("Daldali") or sname.contains("Janak") or sname.contains("Park Rd") or sname.contains("Loha Singh")):
			var bpos2: Vector2 = a + dir * (seg_len * 0.5)
			_place_speed_breaker(parent, load_model_cb, Vector3(bpos2.x, 0.0, bpos2.y), yaw_deg, w)

		# Potholes scattered on worn lanes
		if (tier == PatnaRoadGraph.TIER_GALI or tier == PatnaRoadGraph.TIER_TIGHT_GALI) and seg_len > 28.0:
			var p2: Vector2 = a + dir * rng.randf_range(12.0, seg_len - 12.0) + right * rng.randf_range(-w * 0.24, w * 0.24)
			_place_pothole(parent, load_model_cb, Vector3(p2.x, 0.0, p2.y), rng.randf_range(0.0, 180.0))

		# Roadside vegetable thelas & parked scooters (tucked strictly on edge so >=2.9m stays clear!)
		if bool(s["has_shops"]) and seg_len > 28.0:
			var side_t: float = -1.0 if rng.randf() < 0.5 else 1.0
			var edge_off: float = maxf(w * 0.5 - 0.35, 1.35)
			var tpos2: Vector2 = a + dir * (seg_len * 0.34) + right * (side_t * edge_off)
			_place_obstacle_prop(parent, load_model_cb, "props/vegetable_thela.glb", Vector3(tpos2.x, 0.0, tpos2.y), yaw_deg, Vector3(0.92, 1.25, 1.72))

			if seg_len > 42.0:
				var spos2: Vector2 = a + dir * (seg_len * 0.72) + right * (-side_t * edge_off)
				_place_obstacle_prop(parent, load_model_cb, "vehicles/parked_scooter.glb", Vector3(spos2.x, 0.0, spos2.y), yaw_deg + 14.0, Vector3(0.62, 1.08, 1.55))

	if not wire_xforms.is_empty():
		var wm := BoxMesh.new()
		wm.size = Vector3.ONE
		wm.material = mats["wire"]
		_add_multimesh(parent, "PatnaGaliWiresMM", wm, wire_xforms, false)
	if not pole_xforms.is_empty():
		var pm := BoxMesh.new()
		pm.size = Vector3.ONE
		pm.material = mats["pole_concrete"]
		_add_multimesh(parent, "PatnaUtilityPolesMM", pm, pole_xforms, false)
	if not tx_xforms.is_empty():
		var tm := BoxMesh.new()
		tm.size = Vector3.ONE
		tm.material = mats["transformer_green"]
		_add_multimesh(parent, "PatnaTransformersMM", tm, tx_xforms, false)
	if not banner_orange.is_empty():
		var bo := BoxMesh.new(); bo.size = Vector3.ONE; bo.material = mats["banner_orange"]
		_add_multimesh(parent, "PatnaBannersOrangeMM", bo, banner_orange, false)
	if not banner_yellow.is_empty():
		var by := BoxMesh.new(); by.size = Vector3.ONE; by.material = mats["banner_yellow"]
		_add_multimesh(parent, "PatnaBannersYellowMM", by, banner_yellow, false)
	if not banner_green.is_empty():
		var bg := BoxMesh.new(); bg.size = Vector3.ONE; bg.material = mats["banner_green"]
		_add_multimesh(parent, "PatnaBannersGreenMM", bg, banner_green, false)


static func _build_landmark_signboards(parent: Node3D, mats: Dictionary) -> void:
	for lb: Dictionary in PatnaRoadGraph.LANDMARK_BOARDS:
		var np: Vector2 = PatnaRoadGraph.get_node_pos(str(lb["node"]))
		var holder := Node3D.new()
		holder.name = "Sign_%s" % str(lb["node"])
		holder.position = Vector3(np.x + 3.4, 0.0, np.y - 3.4)

		var post := MeshInstance3D.new()
		post.position = Vector3(0.0, 2.2, 0.0)
		var pm := CylinderMesh.new()
		pm.top_radius = 0.07; pm.bottom_radius = 0.08; pm.height = 4.4
		pm.material = mats["sign_post"]
		post.mesh = pm
		holder.add_child(post)

		var board := MeshInstance3D.new()
		board.position = Vector3(0.0, 4.1, 0.0)
		var bm := BoxMesh.new()
		bm.size = Vector3(3.4, 1.15, 0.14)
		bm.material = mats["sign_green"]
		board.mesh = bm
		holder.add_child(board)

		var lbl := Label3D.new()
		lbl.text = "%s\n%s" % [str(lb["title"]), str(lb["sub"])]
		lbl.font_size = 42
		lbl.pixel_size = 0.008
		lbl.modulate = Color(0.98, 0.98, 0.96)
		lbl.position = Vector3(0.0, 4.1, 0.10)
		lbl.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		holder.add_child(lbl)

		parent.add_child(holder)


static func _build_perimeter_walls(parent: Node3D, mats: Dictionary, is_free_roam: bool, drivable: PatnaDrivable) -> void:
	var tb := drivable.road_bounds.grow(28.0) if drivable != null and drivable.road_bounds.size.x > 1.0 else Rect2(WORLD_MIN_X, WORLD_MIN_Z, WORLD_MAX_X - WORLD_MIN_X, WORLD_MAX_Z - WORLD_MIN_Z)
	var min_x := tb.position.x
	var max_x := tb.end.x
	var min_z := tb.position.y
	var max_z := tb.end.y
	var w: float = tb.size.x
	var d: float = tb.size.y
	var cx: float = min_x + w * 0.5
	var cz: float = min_z + d * 0.5

	for info: Array in [
		["PatnaWallN", Vector3(cx, 1.0, min_z + 1.0), Vector3(w, 2.0, 2.0)],
		["PatnaWallS", Vector3(cx, 1.0, max_z - 1.0), Vector3(w, 2.0, 2.0)],
		["PatnaWallE", Vector3(max_x - 1.0, 1.0, cz), Vector3(2.0, 2.0, d)],
	]:
		_make_wall(parent, str(info[0]), info[1] as Vector3, info[2] as Vector3, mats["park_wall"])

	if not is_free_roam:
		_make_wall(parent, "PatnaWallW", Vector3(min_x + 1.0, 1.0, cz), Vector3(2.0, 2.0, d), mats["park_wall"])
	else:
		# Leave full west opening around PatnaDrivable.WEST_ENTRY_A (with 0.5m clearance) for CityArterial bridge!
		var gap_min_z := PatnaDrivable.WEST_ENTRY_A.y - PatnaDrivable.WEST_ENTRY_HALF_W - 0.5
		var gap_max_z := PatnaDrivable.WEST_ENTRY_A.y + PatnaDrivable.WEST_ENTRY_HALF_W + 0.5
		var north_h := maxf(gap_min_z - min_z, 2.0)
		var south_h := maxf(max_z - gap_max_z, 2.0)
		_make_wall(parent, "PatnaWallW_N", Vector3(min_x + 1.0, 1.0, min_z + north_h * 0.5), Vector3(2.0, 2.0, north_h), mats["park_wall"])
		_make_wall(parent, "PatnaWallW_S", Vector3(min_x + 1.0, 1.0, gap_max_z + south_h * 0.5), Vector3(2.0, 2.0, south_h), mats["park_wall"])


static func _make_wall(parent: Node3D, wname: String, pos: Vector3, sz: Vector3, mat: StandardMaterial3D) -> void:
	var sb := StaticBody3D.new()
	sb.name = wname
	sb.position = pos
	sb.collision_layer = 1
	sb.add_to_group("world_obstacle")
	var col := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = sz
	col.shape = bx
	sb.add_child(col)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	sb.add_child(mi)
	parent.add_child(sb)


static func _populate_graph_traffic_and_hazards(
	parent: Node3D,
	load_model_cb: Callable,
	bike: MotorcycleBody,
	traffic_dir: TrafficDirector
) -> Dictionary:
	# Loop routes circulating cleanly across real Patna loops (zero straight-line boring traps!)
	var loops: Array[Dictionary] = [
		{
			"model": "vehicles/e_rickshaw.glb",
			"type": "e_rickshaw",
			"speed": 4.8,
			"offset": -0.9,
			"nodes": ["daldali_park", "daldali_kabiraj", "daldali_janak", "janak_mid", "rajendra_janak", "thakurbari_kabiraj", "thakurbari_park", "park_mid"],
		},
		{
			"model": "vehicles/auto_rickshaw.glb",
			"type": "auto_rickshaw",
			"speed": 6.4,
			"offset": 0.9,
			"nodes": ["daldali_janak", "daldali_loha", "daldali_pahli", "pirmohani_chowk", "rajendra_s", "kadamkuan_chauraha", "rajendra_janak", "janak_mid"],
		},
		{
			"model": "vehicles/e_rickshaw.glb",
			"type": "e_rickshaw",
			"speed": 4.6,
			"offset": 0.8,
			"nodes": ["daldali_pahli", "lane2_s", "gali1_s", "gali3_mid", "lane2_n", "daldali_janak", "daldali_loha"],
		},
		{
			"model": "vehicles/indian_car.glb",
			"type": "indian_car",
			"speed": 9.2,
			"offset": 2.4,
			"nodes": ["ex_north", "sgm_1", "sgm_2", "sgm_3", "egm_north", "egm_bakarganj", "bak_thakurbari", "thakurbari_park", "thakurbari_kabiraj", "rajendra_janak", "kadamkuan_chauraha", "rajendra_s", "pirmohani_chowk", "shahi_s", "ex_mid", "ex_kabari", "ex_ambedkar", "ex_north"],
		},
		{
			"model": "vehicles/indian_bus.glb",
			"type": "indian_bus",
			"speed": 8.0,
			"offset": -2.8,
			"nodes": ["ex_north", "ex_ambedkar", "ex_kabari", "ex_mid", "shahi_s", "pirmohani_chowk", "rajendra_s", "kadamkuan_chauraha", "congress_s", "congress_rk", "dariyapur_mid", "bak_east", "bak_rajendra_ne", "bak_thakurbari", "bak_bajaja", "egm_bakarganj", "egm_north", "sgm_3", "sgm_2", "sgm_1"],
		},
		{
			"model": "vehicles/auto_rickshaw.glb",
			"type": "auto_rickshaw",
			"speed": 5.8,
			"offset": -1.2,
			"nodes": ["rajendra_janak", "chudi_gali_n", "congress_rk", "dariyapur_mid", "bak_east", "bak_rajendra_ne", "rajendra_mid_ne"],
		},
		{
			"model": "vehicles/indian_car.glb",
			"type": "indian_car",
			"speed": 7.4,
			"offset": 1.6,
			"nodes": ["kadamkuan_chauraha", "congress_s", "khaderan_mid", "rajendra_janak", "thakurbari_kabiraj", "thakurbari_park", "bak_thakurbari", "bak_rajendra_ne", "rajendra_mid_ne", "rajendra_janak"],
		},
	]

	var spawned_agents: Array[TrafficAgent] = []
	for lp: Dictionary in loops:
		var wps: Array[Vector3] = []
		var node_ids: Array = lp["nodes"]
		var lat_abs: float = maxf(absf(float(lp["offset"])), 1.0)
		var count: int = node_ids.size()
		for i: int in range(count):
			var prev_p: Vector2 = PatnaRoadGraph.get_node_pos(str(node_ids[(i - 1 + count) % count]))
			var cur_p: Vector2 = PatnaRoadGraph.get_node_pos(str(node_ids[i]))
			var nxt_p: Vector2 = PatnaRoadGraph.get_node_pos(str(node_ids[(i + 1) % count]))
			var in_v := cur_p - prev_p
			var out_v := nxt_p - cur_p
			var in_d := in_v.normalized() if in_v.length_squared() > 0.01 else Vector2.RIGHT
			var out_d := out_v.normalized() if out_v.length_squared() > 0.01 else in_d
			var in_r := Vector2(-in_d.y, in_d.x)
			var out_r := Vector2(-out_d.y, out_d.x)
			var avg_r := in_r + out_r
			if avg_r.length_squared() < 0.01:
				avg_r = out_r
			else:
				avg_r = avg_r.normalized()
			var miter := clampf(1.0 / maxf(avg_r.dot(out_r), 0.55), 1.0, 1.45)
			var p2 := cur_p - avg_r * (lat_abs * miter)
			wps.append(parent.position + Vector3(p2.x, 0.0, p2.y))
		var ag := TrafficAgent.new()
		ag.lane_offset_from_center = lat_abs
		parent.add_child(ag)
		ag.setup_vehicle(_load_scene(load_model_cb, str(lp["model"])), str(lp["type"]), wps, float(lp["speed"]), bike)
		if traffic_dir != null:
			traffic_dir.register_agent(ag)
		spawned_agents.append(ag)

	# Blind-corner pedestrians, stray cows & stray dogs at key Patna gali junctions
	var hazard_specs: Array[Dictionary] = [
		{"node": "daldali_kabiraj", "off": Vector2(-1.8, -4.0), "model": "props/pedestrian.glb", "kind": GaliHazardAI.HazardKind.PEDESTRIAN, "dir": Vector3.RIGHT},
		{"node": "daldali_janak", "off": Vector2(1.9, 6.0), "model": "props/stray_cow.glb", "kind": GaliHazardAI.HazardKind.STRAY_COW, "dir": Vector3.LEFT},
		{"node": "daldali_loha", "off": Vector2(-1.8, -5.0), "model": "props/stray_dog.glb", "kind": GaliHazardAI.HazardKind.STRAY_DOG, "dir": Vector3.RIGHT},
		{"node": "janak_mid", "off": Vector2(0.0, -2.1), "model": "props/pedestrian.glb", "kind": GaliHazardAI.HazardKind.PEDESTRIAN, "dir": Vector3.BACK},
		{"node": "chudi_gali_mid", "off": Vector2(-1.5, 0.0), "model": "props/pedestrian.glb", "kind": GaliHazardAI.HazardKind.PEDESTRIAN, "dir": Vector3.RIGHT},
		{"node": "kadamkuan_chauraha", "off": Vector2(-3.2, -2.5), "model": "props/stray_cow.glb", "kind": GaliHazardAI.HazardKind.STRAY_COW, "dir": Vector3.RIGHT},
		{"node": "pirmohani_chowk", "off": Vector2(3.0, -2.8), "model": "props/stray_dog.glb", "kind": GaliHazardAI.HazardKind.STRAY_DOG, "dir": Vector3.LEFT},
		{"node": "park_mid", "off": Vector2(0.0, 2.0), "model": "props/pedestrian.glb", "kind": GaliHazardAI.HazardKind.PEDESTRIAN, "dir": Vector3.FORWARD},
		{"node": "lane2_s", "off": Vector2(-1.4, -4.0), "model": "props/stray_dog.glb", "kind": GaliHazardAI.HazardKind.STRAY_DOG, "dir": Vector3.RIGHT},
	]
	for hs: Dictionary in hazard_specs:
		var np: Vector2 = PatnaRoadGraph.get_node_pos(str(hs["node"])) + (hs["off"] as Vector2)
		var hz := GaliHazardAI.new()
		hz.position = Vector3(np.x, 0.0, np.y)
		parent.add_child(hz)
		hz.setup_hazard(_load_scene(load_model_cb, str(hs["model"])), hs["kind"], hs["dir"] as Vector3, bike)
		if traffic_dir != null:
			traffic_dir.register_hazard(hz)

	return {"agents": spawned_agents}


static func _populate_living_patna_props(parent: Node3D, load_model_cb: Callable, segs: Array[Dictionary], drivable: PatnaDrivable) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 556677

	var chai_ps := _load_scene(load_model_cb, "props/chai_stall.glb")
	var chair_ps := _load_scene(load_model_cb, "props/plastic_chairs_table.glb")
	var sit_cow_ps := _load_scene(load_model_cb, "props/sitting_cow.glb")
	var bunting_ps := _load_scene(load_model_cb, "props/bunting_festoon.glb")
	var flex_ps := _load_scene(load_model_cb, "props/flex_board_coaching.glb")
	var lamp_ps := _load_scene(load_model_cb, "props/street_light_modern.glb")
	var neem_ps := _load_scene(load_model_cb, "props/neem_tree.glb")
	var peepal_ps := _load_scene(load_model_cb, "props/peepal_tree.glb")
	var palm_ps := _load_scene(load_model_cb, "props/palm_tree.glb")
	var scooter_ps := _load_scene(load_model_cb, "vehicles/parked_scooter.glb")
	var bird_ps := _load_scene(load_model_cb, "props/pigeon_bird.glb")

	var chai_count := 0
	var cow_count := 0
	var bunting_count := 0
	var flex_count := 0
	var lamp_count := 0
	var tree_count := 0

	# Single shared Jolt StaticBody3D for all ground-level deco props (add all shapes first, then add_child!)
	var deco_col_body := StaticBody3D.new()
	deco_col_body.name = "PatnaDecoColliders"
	deco_col_body.collision_layer = 1
	deco_col_body.collision_mask = 0
	deco_col_body.add_to_group("world_obstacle")
	var deco_box_chai := BoxShape3D.new(); deco_box_chai.size = Vector3(2.2, 2.1, 1.4)
	var deco_box_chair := BoxShape3D.new(); deco_box_chair.size = Vector3(1.2, 0.85, 1.2)
	var deco_box_scooter := BoxShape3D.new(); deco_box_scooter.size = Vector3(0.72, 1.15, 1.72)
	var deco_box_cow := BoxShape3D.new(); deco_box_cow.size = Vector3(0.95, 1.05, 1.75)
	var deco_box_flex := BoxShape3D.new(); deco_box_flex.size = Vector3(2.0, 2.2, 0.35)
	var deco_cap_pole := CylinderShape3D.new(); deco_cap_pole.radius = 0.16; deco_cap_pole.height = 5.0
	var deco_cap_tree := CylinderShape3D.new(); deco_cap_tree.radius = 0.36; deco_cap_tree.height = 4.2

	for s: Dictionary in segs:
		if _is_slice_edge(s):
			continue # Slice corridor dressed cleanly by daldali_slice.scn (zero overlapping legacy props!)
		var a: Vector2 = s["a"]
		var dir: Vector2 = s["dir"]
		var right: Vector2 = s["right"]
		var w: float = float(s["width"])
		var seg_len: float = float(s["len"])
		var tier: String = str(s["tier"])
		var yaw: float = atan2(dir.x, dir.y)

		# Busy market street dressing (kept strictly on curb edges so >=2.9m lane stays clear!)
		if bool(s["has_shops"]) and seg_len > 26.0:
			var edge_off: float = maxf(w * 0.5 + 0.55, 2.25)
			var side_a: float = -1.0 if rng.randf() < 0.5 else 1.0

			if chai_ps != null and chai_count < 24 and rng.randf() < 0.65:
				var cp2: Vector2 = a + dir * (seg_len * rng.randf_range(0.22, 0.44)) + right * (side_a * (edge_off + 0.55))
				if cp2.distance_to(Vector2(2.0, -24.0)) > 9.0:
					var cyaw := yaw + (PI * 0.5 if side_a > 0 else -PI * 0.5)
					_spawn_deco(parent, chai_ps, Vector3(cp2.x, 0.0, cp2.y), cyaw, 1.0, false, 68.0, 2)
					_add_deco_shape(deco_col_body, deco_box_chai, Vector3(cp2.x, 1.05, cp2.y), cyaw)
					chai_count += 1
					if chair_ps != null:
						var chp2: Vector2 = cp2 + dir * 2.1
						_spawn_deco(parent, chair_ps, Vector3(chp2.x, 0.0, chp2.y), yaw, 0.95, false, 56.0, 2)
						_add_deco_shape(deco_col_body, deco_box_chair, Vector3(chp2.x, 0.425, chp2.y), yaw)

			# Parked scooter (1 per longer shop segment to keep mobile draw calls lean)
			if scooter_ps != null and seg_len > 48.0:
				var spk: Vector2 = a + dir * (seg_len * 0.62) + right * (-side_a * maxf(w * 0.5 - 0.30, 1.55))
				var syaw := yaw + rng.randf_range(-0.35, 0.35)
				_spawn_deco(parent, scooter_ps, Vector3(spk.x, 0.0, spk.y), syaw, 1.0, false, 40.0, 2)
				_add_deco_shape(deco_col_body, deco_box_scooter, Vector3(spk.x, 0.575, spk.y), syaw)

			# Sitting cows calmly resting beside drains
			if sit_cow_ps != null and cow_count < 10 and rng.randf() < 0.32:
				var cowp: Vector2 = a + dir * (seg_len * rng.randf_range(0.30, 0.75)) + right * (side_a * maxf(w * 0.5 - 0.15, 1.65))
				if cowp.distance_to(Vector2(2.0, -24.0)) > 12.0:
					var cowyaw := yaw + rng.randf_range(-0.5, 0.5)
					_spawn_deco(parent, sit_cow_ps, Vector3(cowp.x, 0.0, cowp.y), cowyaw, 1.0, false, 68.0, 2)
					_add_deco_shape(deco_col_body, deco_box_cow, Vector3(cowp.x, 0.525, cowp.y), cowyaw)
					cow_count += 1

			# Colorful bunting festoons spanning narrow market galis
			if bunting_ps != null and (tier == PatnaRoadGraph.TIER_GALI or tier == PatnaRoadGraph.TIER_TIGHT_GALI) and bunting_count < 28:
				var bp: Vector2 = a + dir * (seg_len * 0.48)
				var b_inst := _spawn_deco(parent, bunting_ps, Vector3(bp.x, 4.95, bp.y), yaw, clampf(w / 5.2, 0.85, 1.45), false, 68.0, 2)
				if b_inst != null:
					bunting_count += 1

		# Coaching & commercial flex boards on main roads & chaurahas
		if flex_ps != null and flex_count < 18 and seg_len > 34.0 and (tier == PatnaRoadGraph.TIER_ARTERIAL or bool(s["has_shops"])):
			var fp: Vector2 = a + dir * (seg_len * 0.25) + right * ((w * 0.5 + 1.8) * (1.0 if flex_count % 2 == 0 else -1.0))
			var fyaw := yaw + (PI * 0.5 if flex_count % 2 == 0 else -PI * 0.5)
			_spawn_deco(parent, flex_ps, Vector3(fp.x, 0.0, fp.y), fyaw, 1.0, false, 88.0, 2)
			_add_deco_shape(deco_col_body, deco_box_flex, Vector3(fp.x, 1.1, fp.y), fyaw)
			flex_count += 1

		# Modern warm LED streetlights lining arterials & main connectors
		if lamp_ps != null and lamp_count < 32 and seg_len > 42.0:
			var lp: Vector2 = a + dir * (seg_len * 0.5) + right * (w * 0.5 + 0.9)
			_spawn_deco(parent, lamp_ps, Vector3(lp.x, 0.0, lp.y), yaw + PI, 1.0, false, 92.0, 2)
			_add_deco_shape(deco_col_body, deco_cap_pole, Vector3(lp.x, 2.5, lp.y), 0.0)
			lamp_count += 1

		# Multi-branch realistic neem / peepal / palm trees along corners & arterials
		if tree_count < 42 and seg_len > 32.0:
			var chosen_tree: PackedScene = neem_ps if tree_count % 3 == 0 else (peepal_ps if tree_count % 3 == 1 else palm_ps)
			if chosen_tree != null:
				var tsc := rng.randf_range(0.88, 1.22)
				var canopy_r := 3.6 * tsc
				var tp: Vector2 = a + dir * (seg_len * rng.randf_range(0.25, 0.78)) + right * ((w * 0.5 + canopy_r + 0.5) * (1.0 if tree_count % 2 == 0 else -1.0))
				if _min_dist_to_roads(tp, segs) > canopy_r and drivable.distance_to_drivable(tp) <= 25.0:
					_spawn_deco(parent, chosen_tree, Vector3(tp.x, 0.0, tp.y), rng.randf() * TAU, tsc, true, 115.0, 1)
					_add_deco_shape(deco_col_body, deco_cap_tree, Vector3(tp.x, 2.1, tp.y), 0.0)
					tree_count += 1

	# Rich multi-branch neem/peepal/palm clusters inside road-adjacent parks & JP Golambar (<=25m from road)
	for park_center: Vector2 in [Vector2(-102.0, -142.0), Vector2(128.0, -78.0), Vector2(-212.0, 212.0), Vector2(-460.0, -242.0)]:
		for k: int in range(6):
			var tp := park_center + Vector2(rng.randf_range(-16.0, 16.0), rng.randf_range(-16.0, 16.0))
			var chosen: PackedScene = palm_ps if k % 3 == 0 else (peepal_ps if k % 2 == 0 else neem_ps)
			var tsc := rng.randf_range(0.95, 1.30)
			var canopy_r := 3.6 * tsc
			if chosen != null and _min_dist_to_roads(tp, segs) > canopy_r and drivable.distance_to_drivable(tp) <= 25.0:
				_spawn_deco(parent, chosen, Vector3(tp.x, 0.0, tp.y), rng.randf() * TAU, tsc, true, 115.0, 1)
				_add_deco_shape(deco_col_body, deco_cap_tree, Vector3(tp.x, 2.1, tp.y), 0.0)

	parent.add_child(deco_col_body)

	# Circling pigeon flock high above Daldali / Subhash Park
	if bird_ps != null:
		var flock := Node3D.new()
		flock.name = "PatnaBirdFlock"
		flock.position = Vector3(-40.0, 22.0, -40.0)
		for bi: int in range(10):
			var ang := (float(bi) / 10.0) * TAU
			var b := bird_ps.instantiate() as Node3D
			b.position = Vector3(cos(ang) * rng.randf_range(14.0, 32.0), rng.randf_range(-3.0, 4.0), sin(ang) * rng.randf_range(14.0, 32.0))
			b.rotation.y = -ang + PI * 0.5
			b.scale = Vector3.ONE * rng.randf_range(0.9, 1.35)
			flock.add_child(b)
		parent.add_child(flock)


static func _add_deco_shape(body: StaticBody3D, shape: Shape3D, pos: Vector3, yaw: float) -> void:
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = pos
	cs.rotation.y = yaw
	body.add_child(cs)


static func _spawn_deco(parent: Node3D, ps: PackedScene, pos: Vector3, yaw: float, sc: float, cast_sh: bool, vis_end: float = 0.0, render_layer: int = 1) -> Node3D:
	if ps == null:
		return null
	var inst := ps.instantiate() as Node3D
	inst.position = pos
	inst.rotation.y = yaw
	inst.scale = Vector3.ONE * sc
	var ck := ps.resource_path
	if not ck.is_empty():
		var merged := StaticMeshBatcher.merge_subtree_into_single_mesh(inst, "deco|" + ck, cast_sh, vis_end, render_layer)
		if merged == null:
			for mi in inst.find_children("*", "GeometryInstance3D", true, false):
				var gi := mi as GeometryInstance3D
				if not cast_sh:
					gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if vis_end > 0.0:
					gi.visibility_range_end = vis_end
				gi.layers = render_layer
	parent.add_child(inst)
	return inst


static func _place_speed_breaker(parent: Node3D, load_model_cb: Callable, pos: Vector3, rot_y_deg: float, width_m: float) -> void:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation_degrees.y = rot_y_deg
	var ps := _load_scene(load_model_cb, "props/speed_breaker.glb")
	if ps != null:
		var inst := ps.instantiate() as Node3D
		inst.scale = Vector3(clampf(width_m / 4.2, 0.78, 1.35), 1.0, 1.0)
		for mi in inst.find_children("*", "GeometryInstance3D", true, false):
			var gi := mi as GeometryInstance3D
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gi.visibility_range_end = 68.0
			gi.layers = 2
		holder.add_child(inst)
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.add_to_group("surface_speed_breaker")
	var col := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(width_m * 0.9, 0.12, 0.55)
	col.shape = b
	col.position = Vector3(0.0, 0.06, 0.0)
	sb.add_child(col)
	holder.add_child(sb)
	parent.add_child(holder)


static func _place_pothole(parent: Node3D, load_model_cb: Callable, pos: Vector3, rot_y_deg: float) -> void:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation_degrees.y = rot_y_deg
	var ps := _load_scene(load_model_cb, "props/pothole_patch.glb")
	if ps != null:
		var inst := ps.instantiate() as Node3D
		for mi in inst.find_children("*", "GeometryInstance3D", true, false):
			var gi := mi as GeometryInstance3D
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gi.visibility_range_end = 58.0
			gi.layers = 2
		holder.add_child(inst)
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.add_to_group("surface_pothole")
	var col := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(1.25, 0.03, 1.25)
	col.shape = b
	col.position = Vector3(0.0, 0.015, 0.0)
	sb.add_child(col)
	holder.add_child(sb)
	parent.add_child(holder)


static func _place_obstacle_prop(parent: Node3D, load_model_cb: Callable, rel_path: String, pos: Vector3, rot_y_deg: float, col_size: Vector3) -> void:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation_degrees.y = rot_y_deg
	var ps := _load_scene(load_model_cb, rel_path)
	if ps != null:
		var inst := ps.instantiate() as Node3D
		var is_scooter := rel_path.contains("scooter")
		var vis_e := 42.0 if is_scooter else 68.0
		var merged := StaticMeshBatcher.merge_subtree_into_single_mesh(inst, "prop|" + rel_path, false, vis_e, 2)
		if merged == null:
			for mi in inst.find_children("*", "GeometryInstance3D", true, false):
				var gi := mi as GeometryInstance3D
				gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				gi.visibility_range_end = vis_e
				gi.layers = 2
		holder.add_child(inst)
	var sb := StaticBody3D.new()
	sb.name = "PatnaObstacleProp"
	sb.collision_layer = 1
	sb.add_to_group("world_obstacle")
	var col := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = col_size
	col.shape = b
	col.position = Vector3(0.0, col_size.y * 0.5, 0.0)
	sb.add_child(col)
	holder.add_child(sb)
	parent.add_child(holder)


static func _load_scene(load_model_cb: Callable, rel_path: String) -> PackedScene:
	if load_model_cb.is_valid():
		var loaded: Variant = load_model_cb.call(rel_path)
		if loaded is PackedScene:
			return loaded as PackedScene
	var full := "res://assets/models/" + rel_path
	if ResourceLoader.exists(full):
		return load(full) as PackedScene
	return null


# --- Geometry helpers (Godot front-face winding is CLOCKWISE viewed from +Y!) ---

static func _add_quad_xz_norm_u(st: SurfaceTool, a: Vector2, b: Vector2, right: Vector2, half_w: float, y: float, uv_sy: float) -> void:
	var p0 := Vector3(a.x - right.x * half_w, y, a.y - right.y * half_w)
	var p1 := Vector3(a.x + right.x * half_w, y, a.y + right.y * half_w)
	var p2 := Vector3(b.x + right.x * half_w, y, b.y + right.y * half_w)
	var p3 := Vector3(b.x - right.x * half_w, y, b.y - right.y * half_w)
	var v_len: float = a.distance_to(b) * uv_sy
	var cross_y: float = (p1 - p0).cross(p2 - p0).y
	st.set_normal(Vector3.UP)
	if cross_y <= 0.0:
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p0)
		st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p1)
		st.set_uv(Vector2(1.0, v_len)); st.add_vertex(p2)
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p0)
		st.set_uv(Vector2(1.0, v_len)); st.add_vertex(p2)
		st.set_uv(Vector2(0.0, v_len)); st.add_vertex(p3)
	else:
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p0)
		st.set_uv(Vector2(1.0, v_len)); st.add_vertex(p2)
		st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p1)
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p0)
		st.set_uv(Vector2(0.0, v_len)); st.add_vertex(p3)
		st.set_uv(Vector2(1.0, v_len)); st.add_vertex(p2)


static func _add_quad_xz(st: SurfaceTool, a: Vector2, b: Vector2, right: Vector2, half_w: float, y: float, uv_sx: float, uv_sy: float) -> void:
	var p0 := Vector3(a.x - right.x * half_w, y, a.y - right.y * half_w)
	var p1 := Vector3(a.x + right.x * half_w, y, a.y + right.y * half_w)
	var p2 := Vector3(b.x + right.x * half_w, y, b.y + right.y * half_w)
	var p3 := Vector3(b.x - right.x * half_w, y, b.y - right.y * half_w)
	var u_len: float = half_w * 2.0 * uv_sx
	var v_len: float = a.distance_to(b) * uv_sy
	# In Godot right-handed coords, viewed from +Y looking down at XZ plane,
	# CLOCKWISE winding has (p1-p0)x(p2-p0).y < 0 (front-face normal points +Y).
	var cross_y: float = (p1 - p0).cross(p2 - p0).y
	st.set_normal(Vector3.UP)
	if cross_y <= 0.0:
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p0)
		st.set_uv(Vector2(u_len, 0.0)); st.add_vertex(p1)
		st.set_uv(Vector2(u_len, v_len)); st.add_vertex(p2)
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p0)
		st.set_uv(Vector2(u_len, v_len)); st.add_vertex(p2)
		st.set_uv(Vector2(0.0, v_len)); st.add_vertex(p3)
	else:
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p0)
		st.set_uv(Vector2(u_len, v_len)); st.add_vertex(p2)
		st.set_uv(Vector2(u_len, 0.0)); st.add_vertex(p1)
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p0)
		st.set_uv(Vector2(0.0, v_len)); st.add_vertex(p3)
		st.set_uv(Vector2(u_len, v_len)); st.add_vertex(p2)


static func _add_line_strip_xz(st: SurfaceTool, a: Vector2, b: Vector2, right: Vector2, offset_r: float, width: float, y: float) -> void:
	if a.distance_to(b) < 0.2:
		return
	_add_quad_xz(st, a + right * offset_r, b + right * offset_r, right, width * 0.5, y, 1.0, 1.0)


static func _add_disc_xz(st: SurfaceTool, center: Vector2, radius: float, y: float, segs: int) -> void:
	st.set_normal(Vector3.UP)
	var c3 := Vector3(center.x, y, center.y)
	for i: int in range(segs):
		var a0: float = (float(i) / float(segs)) * TAU
		var a1: float = (float(i + 1) / float(segs)) * TAU
		var p0 := Vector3(center.x + cos(a0) * radius, y, center.y + sin(a0) * radius)
		var p1 := Vector3(center.x + cos(a1) * radius, y, center.y + sin(a1) * radius)
		st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(c3)
		st.set_uv(Vector2(0.5 + cos(a0) * 0.5, 0.5 + sin(a0) * 0.5)); st.add_vertex(p0)
		st.set_uv(Vector2(0.5 + cos(a1) * 0.5, 0.5 + sin(a1) * 0.5)); st.add_vertex(p1)


static func _add_ring_xz(st: SurfaceTool, center: Vector2, r_in: float, r_out: float, y: float, segs: int) -> void:
	st.set_normal(Vector3.UP)
	for i: int in range(segs):
		var a0: float = (float(i) / float(segs)) * TAU
		var a1: float = (float(i + 1) / float(segs)) * TAU
		var i0 := Vector3(center.x + cos(a0) * r_in, y, center.y + sin(a0) * r_in)
		var o0 := Vector3(center.x + cos(a0) * r_out, y, center.y + sin(a0) * r_out)
		var o1 := Vector3(center.x + cos(a1) * r_out, y, center.y + sin(a1) * r_out)
		var i1 := Vector3(center.x + cos(a1) * r_in, y, center.y + sin(a1) * r_in)
		st.add_vertex(i0); st.add_vertex(o0); st.add_vertex(o1)
		st.add_vertex(i0); st.add_vertex(o1); st.add_vertex(i1)


static func _commit_surface_mesh(parent: Node3D, mname: String, st: SurfaceTool, mat: Material, cast_shadow: bool) -> void:
	var mesh := st.commit()
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var mi := MeshInstance3D.new()
	mi.name = mname
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 0.0
	parent.add_child(mi)


static func _is_slice_edge(s: Dictionary) -> bool:
	const SLICE_NODES := ["daldali_park", "daldali_kabiraj", "daldali_janak", "daldali_loha"]
	return str(s["from"]) in SLICE_NODES and str(s["to"]) in SLICE_NODES


static func _chunk_vis_end_for_name(mm_name: String) -> float:
	if mm_name.contains("Buildings") or mm_name.contains("RoofCaps"):
		return 165.0
	if mm_name.contains("Tree"):
		return 145.0
	if mm_name.contains("Median"):
		return 150.0
	return 105.0


static func _add_multimesh(parent: Node3D, mm_name: String, mesh: Mesh, xforms: Array[Transform3D], cast_shadow: bool) -> void:
	# Spatial 110m chunking so legacy Patna geometry frustum- & distance-culls cleanly!
	const CHUNK_SZ := 110.0
	var vis_end := _chunk_vis_end_for_name(mm_name)
	var render_layer := 1 if (mm_name.contains("Buildings") or mm_name.contains("RoofCaps") or mm_name.contains("Median")) else 2
	var buckets: Dictionary = {}
	for xf: Transform3D in xforms:
		var cx := int(floor(xf.origin.x / CHUNK_SZ))
		var cz := int(floor(xf.origin.z / CHUNK_SZ))
		var key := Vector2i(cx, cz)
		if not buckets.has(key):
			var arr: Array[Transform3D] = []
			buckets[key] = arr
		(buckets[key] as Array[Transform3D]).append(xf)
	for key: Vector2i in buckets.keys():
		var list: Array[Transform3D] = buckets[key]
		var origin := Vector3((float(key.x) + 0.5) * CHUNK_SZ, 0.0, (float(key.y) + 0.5) * CHUNK_SZ)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i: int in range(list.size()):
			var xf_l := list[i]
			xf_l.origin -= origin
			mm.set_instance_transform(i, xf_l)
		var inst := MultiMeshInstance3D.new()
		inst.name = "%s_C%d_%d" % [mm_name, key.x, key.y]
		inst.position = origin
		inst.multimesh = mm
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inst.visibility_range_end = vis_end
		inst.layers = render_layer
		parent.add_child(inst)


static func _add_colored_multimesh(parent: Node3D, mm_name: String, mesh: Mesh, xforms: Array[Transform3D], colors: Array[Color], cast_shadow: bool, mat_override: StandardMaterial3D = null) -> void:
	const CHUNK_SZ := 110.0
	var vis_end := _chunk_vis_end_for_name(mm_name)
	var render_layer := 1 if mm_name.contains("Buildings") else 2
	var mat := mat_override
	if mat == null:
		mat = StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.84
	var buckets_xf: Dictionary = {}
	var buckets_col: Dictionary = {}
	for i: int in range(xforms.size()):
		var xf := xforms[i]
		var key := Vector2i(int(floor(xf.origin.x / CHUNK_SZ)), int(floor(xf.origin.z / CHUNK_SZ)))
		if not buckets_xf.has(key):
			var ax: Array[Transform3D] = []
			var ac: Array[Color] = []
			buckets_xf[key] = ax
			buckets_col[key] = ac
		(buckets_xf[key] as Array[Transform3D]).append(xf)
		(buckets_col[key] as Array[Color]).append(colors[i])
	for key: Vector2i in buckets_xf.keys():
		var list_xf: Array[Transform3D] = buckets_xf[key]
		var list_col: Array[Color] = buckets_col[key]
		var origin := Vector3((float(key.x) + 0.5) * CHUNK_SZ, 0.0, (float(key.y) + 0.5) * CHUNK_SZ)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = list_xf.size()
		for i: int in range(list_xf.size()):
			var xf_l := list_xf[i]
			xf_l.origin -= origin
			mm.set_instance_transform(i, xf_l)
			mm.set_instance_color(i, list_col[i])
		var inst := MultiMeshInstance3D.new()
		inst.name = "%s_C%d_%d" % [mm_name, key.x, key.y]
		inst.position = origin
		inst.multimesh = mm
		inst.material_override = mat
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inst.visibility_range_end = vis_end
		inst.layers = render_layer
		parent.add_child(inst)


# --- Spatial clearance helpers ---

static func _min_dist_to_roads(p: Vector2, segs: Array[Dictionary]) -> float:
	var best: float = 1e9
	for s: Dictionary in segs:
		var a: Vector2 = s["a"]
		var b: Vector2 = s["b"]
		var ab := b - a
		var t: float = clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var cp := a + ab * t
		var d: float = p.distance_to(cp) - float(s["width"]) * 0.5
		if d < best:
			best = d
	return best


static func _is_too_close_to_other_road(p: Vector2, pad: float, segs: Array[Dictionary], own_seg: Dictionary) -> bool:
	for s: Dictionary in segs:
		if s == own_seg:
			continue
		var a: Vector2 = s["a"]
		var b: Vector2 = s["b"]
		var ab := b - a
		var t: float = clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var cp := a + ab * t
		if p.distance_to(cp) < (float(s["width"]) * 0.5 + pad):
			return true
	return false


static func _inside_any_park(p: Vector2, pad: float) -> bool:
	for pk: Dictionary in PatnaRoadGraph.PARKS:
		var c: Vector2 = pk["center"]
		var hs: Vector2 = (pk["size"] as Vector2) * 0.5 + Vector2(pad, pad)
		if absf(p.x - c.x) <= hs.x and absf(p.y - c.y) <= hs.y:
			return true
	return false


static func _near_roundabout(p: Vector2, radius: float) -> bool:
	for nid: String in ["jp_golambar", "ex_south"]:
		var rp := PatnaRoadGraph.get_node_pos(nid)
		if p.distance_to(rp) < radius:
			return true
	return false
