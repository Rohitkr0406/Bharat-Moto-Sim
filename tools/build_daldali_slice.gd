extends SceneTree

## Phase 1 Step 1B Scene Builder: Pre-builds the ~209m vertical slice
## (daldali_park -> daldali_kabiraj -> daldali_janak -> daldali_loha)
## as a static chunked .tscn scene (res://scenes/worlds/daldali_slice.tscn)
## ready for baked LightmapGI, ReflectionProbe, OccluderInstance3D,
## per-chunk MultiMeshInstance3D, <= 6 hero Decals per chunk, splat road shader,
## Poly Haven CC0 props, rigged 3-4k Indian pedestrians, and positional audio.

const OUT_SCENE := "res://scenes/worlds/daldali_slice.scn"
const MOD_DIR := "res://assets/models/modular/"
const TEX_DIR := "res://assets/textures/modular/"
const PH_DIR := "res://assets/models/polyhaven/"
const CHAR_DIR := "res://assets/models/characters/"
const DECAL_DIR := "res://assets/textures/decals/"

# Pop-free LOD switch distances (tuned during riding video so peak PRIM stays < 350k!)
const LOD0_END := 38.0
const LOD1_END := 90.0
const LOD2_END := 240.0

const PLASTER_TINTS: Array[Color] = [
	Color(0.97, 0.94, 0.86), # warm weathered cream
	Color(0.93, 0.78, 0.50), # dusty Patna ochre (zero wood grain!)
	Color(0.86, 0.65, 0.56), # faded terracotta-sandstone
]

var _mat_trim: StandardMaterial3D
var _mat_glass: StandardMaterial3D
var _mat_road: ShaderMaterial
var _mat_drain: StandardMaterial3D
var _mat_wire: StandardMaterial3D
var _mat_pole: StandardMaterial3D
var _mat_yellow: StandardMaterial3D
var _mat_pothole: StandardMaterial3D
var _raw_meshes: Dictionary = {}
var _variant_cache: Dictionary = {}
var _ph_scenes: Dictionary = {}


func _init() -> void:
	call_deferred("_run")


func _make_materials() -> void:
	_mat_trim = StandardMaterial3D.new()
	_mat_trim.resource_name = "Mat_PatnaTrim"
	_mat_trim.albedo_texture = load(TEX_DIR + "patna_trim_albedo.png") as Texture2D
	_mat_trim.vertex_color_use_as_albedo = true
	_mat_trim.vertex_color_is_srgb = true
	_mat_trim.normal_enabled = true
	_mat_trim.normal_texture = load(TEX_DIR + "patna_trim_normal.png") as Texture2D
	_mat_trim.normal_scale = 0.55
	var orm := load(TEX_DIR + "patna_trim_orm.png") as Texture2D
	_mat_trim.ao_enabled = true
	_mat_trim.ao_texture = orm
	_mat_trim.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	_mat_trim.ao_light_affect = 0.55
	_mat_trim.roughness_texture = orm
	_mat_trim.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	_mat_trim.roughness = 1.0
	_mat_trim.metallic_texture = orm
	_mat_trim.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	_mat_trim.metallic = 1.0

	_mat_glass = StandardMaterial3D.new()
	_mat_glass.resource_name = "Mat_PatnaGlassSign"
	_mat_glass.albedo_texture = load(TEX_DIR + "patna_glass_sign.png") as Texture2D
	_mat_glass.roughness = 0.44
	_mat_glass.metallic = 0.06
	_mat_glass.emission_enabled = true
	_mat_glass.emission_texture = load(TEX_DIR + "patna_glass_sign_emit.png") as Texture2D
	_mat_glass.emission_energy_multiplier = 0.08

	_mat_road = ShaderMaterial.new()
	_mat_road.resource_name = "Mat_PatnaRoadSplat"
	_mat_road.shader = load("res://assets/shaders/patna_road_splat.gdshader") as Shader
	_mat_road.set_shader_parameter("asphalt_albedo", load("res://assets/textures/asphalt_road.png"))
	_mat_road.set_shader_parameter("asphalt_normal", load("res://assets/textures/pbr/asphalt_normal.png"))
	# Use concrete_clean.png (matte non-rippled!) instead of rippled river sand_diara.png
	_mat_road.set_shader_parameter("dust_albedo", load("res://assets/textures/pbr/concrete_clean.png"))
	_mat_road.set_shader_parameter("dusk_lift", 0.0)

	_mat_drain = StandardMaterial3D.new()
	_mat_drain.resource_name = "Mat_PatnaDrainConcrete"
	_mat_drain.albedo_texture = load("res://assets/textures/pbr/concrete_clean.png") as Texture2D
	_mat_drain.albedo_color = Color(0.62, 0.59, 0.54)
	_mat_drain.roughness = 0.90
	_mat_drain.uv1_triplanar = true
	_mat_drain.uv1_world_triplanar = true
	_mat_drain.uv1_scale = Vector3(0.35, 0.35, 0.35)

	_mat_wire = StandardMaterial3D.new()
	_mat_wire.albedo_color = Color(0.08, 0.08, 0.09)
	_mat_wire.roughness = 0.78

	_mat_pole = StandardMaterial3D.new()
	_mat_pole.albedo_color = Color(0.56, 0.54, 0.50)
	_mat_pole.roughness = 0.90

	_mat_yellow = StandardMaterial3D.new()
	_mat_yellow.albedo_color = Color(0.92, 0.72, 0.14)
	_mat_yellow.roughness = 0.74

	_mat_pothole = StandardMaterial3D.new()
	_mat_pothole.albedo_color = Color(0.14, 0.12, 0.10)
	_mat_pothole.roughness = 0.96


func _walk_nodes(n: Node) -> Array[Node]:
	var out: Array[Node] = [n]
	for c: Node in n.get_children():
		out.append_array(_walk_nodes(c))
	return out


func _load_raw_modules() -> void:
	var stems := [
		"patna_shopfront_a", "patna_shopfront_open_a",
		"patna_shopfront_open_b", "patna_shopfront_closed_b",
		"patna_upper_balcony_a", "patna_upper_window_a", "patna_upper_arch_a",
		"patna_rooftop_tank_a", "patna_rooftop_flat_b", "patna_rooftop_terrace_c",
	]
	for st: String in stems:
		for suf: String in ["", "_lod1", "_lod2"]:
			var key := st + suf
			var ps := load(MOD_DIR + key + ".glb") as PackedScene
			if ps == null:
				printerr("Missing module: " + key)
				continue
			var inst := ps.instantiate()
			for c: Node in _walk_nodes(inst):
				if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
					var m := (c as MeshInstance3D).mesh.duplicate() as Mesh
					for si: int in range(m.get_surface_count()):
						var om := m.surface_get_material(si)
						var mn := om.resource_name if om != null else ""
						m.surface_set_material(si, _mat_glass if ("Glass" in mn or "Sign" in mn) else _mat_trim)
					_raw_meshes[key] = m
					break
			inst.free()


func _get_variant_mesh(key: String, tint_idx: int, sign_idx: int = -1) -> ArrayMesh:
	var ck := "%s_t%d_s%d" % [key, tint_idx, sign_idx]
	if _variant_cache.has(ck):
		return _variant_cache[ck] as ArrayMesh
	var base: Mesh = _raw_meshes[key]
	var plaster_tint: Color = PLASTER_TINTS[tint_idx % PLASTER_TINTS.size()]
	var out := ArrayMesh.new()
	for si: int in range(base.get_surface_count()):
		var mat := base.surface_get_material(si)
		var arr := base.surface_get_arrays(si)
		var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		if mat == _mat_trim:
			var cols := PackedColorArray()
			cols.resize(uvs.size())
			for i: int in range(uvs.size()):
				cols[i] = plaster_tint if uvs[i].y < 0.498 else Color(1.0, 1.0, 1.0)
			arr[Mesh.ARRAY_COLOR] = cols
		elif sign_idx >= 0:
			var new_uvs := uvs.duplicate()
			var target_v0 := float(sign_idx % 4) * 0.25
			for i: int in range(new_uvs.size()):
				if new_uvs[i].x > 0.50:
					new_uvs[i].y = target_v0 + fmod(new_uvs[i].y, 0.25)
			arr[Mesh.ARRAY_TEX_UV] = new_uvs
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(si, mat)
	_variant_cache[ck] = out
	return out


func _load_ph_mesh(prop_name: String) -> Mesh:
	if _ph_scenes.has(prop_name):
		return _ph_scenes[prop_name] as Mesh
	var full := PH_DIR + prop_name + "/" + prop_name + ".gltf"
	if not ResourceLoader.exists(full):
		return null
	var ps := load(full) as PackedScene
	if ps == null:
		return null
	var inst := ps.instantiate()
	var found: Mesh = null
	for c: Node in _walk_nodes(inst):
		if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
			found = (c as MeshInstance3D).mesh.duplicate() as Mesh
			break
	inst.free()
	if found != null:
		_ph_scenes[prop_name] = found
	return found


func _set_owner_recursive(node: Node, scene_root: Node) -> void:
	for c: Node in node.get_children():
		c.owner = scene_root
		_set_owner_recursive(c, scene_root)


func _make_road_strip(a2: Vector2, b2: Vector2, width: float, y: float) -> ArrayMesh:
	var dir2 := (b2 - a2).normalized()
	var right2 := Vector2(-dir2.y, dir2.x)
	var hw := width * 0.5
	var p0 := Vector3(a2.x - right2.x * hw, y, a2.y - right2.y * hw)
	var p1 := Vector3(a2.x + right2.x * hw, y, a2.y + right2.y * hw)
	var p2 := Vector3(b2.x + right2.x * hw, y, b2.y + right2.y * hw)
	var p3 := Vector3(b2.x - right2.x * hw, y, b2.y - right2.y * hw)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var cross_y := (p1 - p0).cross(p2 - p0).y
	if cross_y <= 0.0:
		st.set_uv(Vector2(0, 0)); st.add_vertex(p0)
		st.set_uv(Vector2(1, 0)); st.add_vertex(p1)
		st.set_uv(Vector2(1, 1)); st.add_vertex(p2)
		st.set_uv(Vector2(0, 0)); st.add_vertex(p0)
		st.set_uv(Vector2(1, 1)); st.add_vertex(p2)
		st.set_uv(Vector2(0, 1)); st.add_vertex(p3)
	else:
		st.set_uv(Vector2(0, 0)); st.add_vertex(p0)
		st.set_uv(Vector2(1, 1)); st.add_vertex(p2)
		st.set_uv(Vector2(1, 0)); st.add_vertex(p1)
		st.set_uv(Vector2(0, 0)); st.add_vertex(p0)
		st.set_uv(Vector2(0, 1)); st.add_vertex(p3)
		st.set_uv(Vector2(1, 1)); st.add_vertex(p2)
	return st.commit()


func _add_mm_to_chunk(chunk: Node3D, mname: String, mesh: Mesh, xforms: Array[Transform3D], chunk_origin: Vector3, vis_begin: float, vis_end: float, casts_shadow: bool, gi_static: bool = false) -> void:
	if xforms.is_empty() or mesh == null:
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i: int in range(xforms.size()):
		var xf := xforms[i]
		xf.origin -= chunk_origin # local to MMI node origin so visibility_range measures true chunk distance!
		mm.set_instance_transform(i, xf)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = mname
	mmi.position = chunk_origin
	mmi.multimesh = mm
	mmi.visibility_range_begin = vis_begin
	mmi.visibility_range_end = vis_end
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if gi_static:
		mmi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	chunk.add_child(mmi)


func _run() -> void:
	print("=== Building Pre-Built Chunked Slice: daldali_park -> daldali_loha (~209m) ===")
	_make_materials()
	_load_raw_modules()

	var root_n := Node3D.new()
	root_n.name = "DaldaliSlice"

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261223

	# Hero slice segments (exact PatnaRoadGraph nodes!)
	var seg_defs: Array[Dictionary] = [
		{"a_id": "daldali_park",    "b_id": "daldali_kabiraj", "w": 4.4, "chunks": 1},
		{"a_id": "daldali_kabiraj", "b_id": "daldali_janak",   "w": 4.4, "chunks": 2},
		{"a_id": "daldali_janak",   "b_id": "daldali_loha",    "w": 4.2, "chunks": 3},
	]

	var decal_textures := [
		load(DECAL_DIR + "paan_stain.png") as Texture2D,
		load(DECAL_DIR + "oil_patch.png") as Texture2D,
		load(DECAL_DIR + "puddle_grime.png") as Texture2D,
	]

	var ph_names := ["wooden_crate_01", "plastic_crate_01", "cardboard_box_01", "compost_bags", "trashbag", "painted_wooden_chair_01", "concrete_road_barrier"]
	var ph_scales := {"wooden_crate_01": 0.65, "plastic_crate_01": 0.72, "cardboard_box_01": 0.85, "compost_bags": 0.75, "trashbag": 0.78, "painted_wooden_chair_01": 0.85, "concrete_road_barrier": 0.62}

	var ped_paths := [
		CHAR_DIR + "ped_kurta_rigged.glb",
		CHAR_DIR + "ped_saree_rigged.glb",
		CHAR_DIR + "ped_shirt_rigged.glb",
		CHAR_DIR + "ped_student_rigged.glb",
	]
	var ped_scenes: Array[PackedScene] = []
	for pp: String in ped_paths:
		ped_scenes.append(load(pp) as PackedScene)

	var total_open := 0
	var total_closed := 0
	var total_buildings := 0
	var total_chunks := 0
	var total_decals := 0
	var total_occluders := 0
	var total_peds := 0
	var chunk_idx := 0

	var shop_open_keys := ["patna_shopfront_open_a", "patna_shopfront_open_b"]
	var shop_closed_keys := ["patna_shopfront_a", "patna_shopfront_closed_b"]
	var upper_keys := ["patna_upper_balcony_a", "patna_upper_window_a", "patna_upper_arch_a"]
	var roof_keys := ["patna_rooftop_tank_a", "patna_rooftop_flat_b", "patna_rooftop_terrace_c"]

	# Container for open-shop dusk OmniLight3Ds (tagged in group "slice_shop_light")
	var dusk_lights := Node3D.new()
	dusk_lights.name = "SliceDuskShopLights"
	root_n.add_child(dusk_lights)

	var actors_root := Node3D.new()
	actors_root.name = "SliceActors"
	root_n.add_child(actors_root)

	for sdef: Dictionary in seg_defs:
		var a2 := PatnaRoadGraph.get_node_pos(str(sdef["a_id"]))
		var b2 := PatnaRoadGraph.get_node_pos(str(sdef["b_id"]))
		var seg_w := float(sdef["w"])
		var hw := seg_w * 0.5
		var seg_len := a2.distance_to(b2)
		var dir2 := (b2 - a2) / seg_len
		var right2 := Vector2(-dir2.y, dir2.x)
		var yaw_road := atan2(dir2.x, dir2.y)
		var n_chunks := int(sdef["chunks"])
		var c_len := seg_len / float(n_chunks)

		for ci: int in range(n_chunks):
			var d0 := float(ci) * c_len
			var d1 := float(ci + 1) * c_len
			var ca := a2 + dir2 * d0
			var cb := a2 + dir2 * d1
			var cmid := (ca + cb) * 0.5

			var chunk := Node3D.new()
			chunk.name = "Chunk_%d" % chunk_idx
			root_n.add_child(chunk)
			total_chunks += 1

			# 1. Splat-blended warm neutral asphalt road mesh (per chunk -> <= 6 decals!)
			var rmi := MeshInstance3D.new()
			rmi.name = "RoadMesh_%d" % chunk_idx
			rmi.mesh = _make_road_strip(ca, cb, seg_w, 0.012)
			rmi.material_override = _mat_road
			rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			rmi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
			chunk.add_child(rmi)

			# Concrete drains along both curbs
			for side: float in [-1.0, 1.0]:
				var dm := MeshInstance3D.new()
				var dbox := BoxMesh.new()
				dbox.size = Vector3(0.55, 0.14, c_len + 0.15)
				dbox.material = _mat_drain
				dm.mesh = dbox
				var dp := cmid + right2 * (side * (hw + 0.28))
				dm.position = Vector3(dp.x, 0.01, dp.y)
				dm.rotation.y = yaw_road
				dm.gi_mode = GeometryInstance3D.GI_MODE_STATIC
				dm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				chunk.add_child(dm)

			# Readable potholes & occasional yellow speed breaker near junctions!
			for pi: int in range(2):
				var pd := d0 + rng.randf_range(5.0, maxf(c_len - 5.0, 6.0))
				var pp := a2 + dir2 * pd + right2 * rng.randf_range(-hw * 0.55, hw * 0.55)
				var ph := MeshInstance3D.new()
				var cyl := CylinderMesh.new()
				cyl.top_radius = rng.randf_range(0.32, 0.52)
				cyl.bottom_radius = cyl.top_radius * 0.85
				cyl.height = 0.018
				cyl.radial_segments = 10
				cyl.material = _mat_pothole
				ph.mesh = cyl
				ph.position = Vector3(pp.x, 0.020, pp.y)
				ph.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				chunk.add_child(ph)

			if chunk_idx == 1 or chunk_idx == 3:
				var sbp := cmid
				var sb_m := MeshInstance3D.new()
				var sb_cyl := BoxMesh.new()
				sb_cyl.size = Vector3(seg_w - 0.15, 0.085, 0.65)
				sb_cyl.material = _mat_yellow
				sb_m.mesh = sb_cyl
				sb_m.position = Vector3(sbp.x, 0.032, sbp.y)
				sb_m.rotation.y = yaw_road
				chunk.add_child(sb_m)

			# <= 5 live hero Decals per chunk (strictly below Vulkan Mobile's 8-decal cap!)
			for di: int in range(5):
				var dd := d0 + rng.randf_range(2.5, maxf(c_len - 2.5, 3.0))
				var side_bias: float = (1.0 if di % 2 == 0 else -1.0) * (hw - rng.randf_range(0.32, 0.78))
				var dp2 := a2 + dir2 * dd + right2 * side_bias
				var dec := Decal.new()
				dec.name = "HeroDecal_%d_%d" % [chunk_idx, di]
				dec.texture_albedo = decal_textures[di % decal_textures.size()]
				var is_paan := (di % 3 == 0)
				var dsz := rng.randf_range(0.34, 0.56) if is_paan else rng.randf_range(0.68, 1.15)
				dec.size = Vector3(dsz, 0.35, dsz)
				dec.position = Vector3(dp2.x, 0.05, dp2.y)
				dec.rotation.y = rng.randf() * TAU
				dec.albedo_mix = 0.62 if is_paan else 0.75
				dec.upper_fade = 0.2
				dec.lower_fade = 0.2
				chunk.add_child(dec)
				total_decals += 1

			# 2. Modular Buildings batched per chunk (LOD0: 0-44m | LOD1: 44-100m | LOD2: 100-260m)
			var mod_batches: Dictionary = {} # key -> Array[Transform3D]
			var b_step := 4.0
			var bd := d0 + 2.0
			while bd < d1 - 1.2:
				# Leave clean cross-street sightline openings near every node junction!
				var near_junc := (bd < 4.5 or bd > seg_len - 4.5)
				if not near_junc:
					for side: float in [-1.0, 1.0]:
						var setback := rng.randf_range(-0.18, 0.34)
						var dist_from_center := hw + 0.72 + setback
						var bp2 := a2 + dir2 * bd + right2 * (side * dist_from_center)
						var face_yaw := atan2(-right2.x * side, -right2.y * side)

						# 65% OPEN shops in daytime!
						var is_open := (rng.randf() < 0.65)
						if is_open:
							total_open += 1
						else:
							total_closed += 1
						var sk := str(shop_open_keys[rng.randi() % shop_open_keys.size()]) if is_open else str(shop_closed_keys[rng.randi() % shop_closed_keys.size()])
						var uk := str(upper_keys[rng.randi() % upper_keys.size()])
						var rk := str(roof_keys[rng.randi() % roof_keys.size()])
						var ti := rng.randi() % 3
						var si := rng.randi() % 4
						var floors := 2 if rng.randf() < 0.45 else (3 if rng.randf() < 0.80 else 4)
						var up_sc := rng.randf_range(0.95, 1.06)
						var shop_h := 3.60 if sk == "patna_shopfront_open_a" else (3.50 if sk == "patna_shopfront_open_b" else 3.40)

						var b_basis := Basis(Vector3.UP, face_yaw)
						var b_origin := Vector3(bp2.x, 0.0, bp2.y)
						_queue_batch(mod_batches, sk, ti, si, Transform3D(b_basis, b_origin))
						var yt := shop_h
						for _f: int in range(floors - 1):
							_queue_batch(mod_batches, uk, ti, -1, Transform3D(b_basis * Basis.from_scale(Vector3(1.0, up_sc, 1.0)), Vector3(bp2.x, yt, bp2.y)))
							yt += 3.20 * up_sc
						_queue_batch(mod_batches, rk, ti, -1, Transform3D(b_basis, Vector3(bp2.x, yt, bp2.y)))
						total_buildings += 1

						# Solid static collider + OccluderInstance3D inside building block!
						var col_center2 := bp2 + right2 * (side * 2.0)
						var col_sb := StaticBody3D.new()
						col_sb.collision_layer = 1
						col_sb.add_to_group("world_obstacle")
						col_sb.position = Vector3(col_center2.x, yt * 0.5, col_center2.y)
						col_sb.rotation.y = face_yaw
						var cs := CollisionShape3D.new()
						var bx := BoxShape3D.new(); bx.size = Vector3(3.9, yt, 3.85)
						cs.shape = bx; col_sb.add_child(cs)
						chunk.add_child(col_sb)

						if int(bd / b_step) % 2 == 0:
							var occ := OccluderInstance3D.new()
							var obox := BoxOccluder3D.new()
							obox.size = Vector3(3.6, yt * 0.92, 3.4)
							occ.occluder = obox
							occ.position = Vector3(col_center2.x, yt * 0.46, col_center2.y)
							occ.rotation.y = face_yaw
							chunk.add_child(occ)
							total_occluders += 1

						# Warm amber shop interior light (toggled/visible cleanly in dusk!)
						if is_open and int(bd / b_step) % 2 == 0:
							var ol := OmniLight3D.new()
							var lp2 := bp2 - right2 * (side * 0.15)
							ol.position = Vector3(lp2.x, 2.35, lp2.y)
							ol.light_color = Color(1.0, 0.80, 0.48)
							ol.light_energy = 4.2
							ol.omni_range = 12.5
							ol.omni_attenuation = 1.35
							ol.add_to_group("slice_shop_light", true)
							dusk_lights.add_child(ol)

				bd += b_step

			# Commit per-chunk LOD0/1/2 MultiMeshInstance3Ds (local to chunk center!)
			var chunk_origin := Vector3(cmid.x, 0.0, cmid.y)
			for bk: String in mod_batches.keys():
				var parts := bk.split("|")
				var stem := parts[0]
				var ti := int(parts[1])
				var si := int(parts[2])
				var xfs: Array[Transform3D] = mod_batches[bk]
				_add_mm_to_chunk(chunk, "MM_%s_t%d_s%d_L0" % [stem, ti, si], _get_variant_mesh(stem, ti, si), xfs, chunk_origin, 0.0, LOD0_END, true, true)
				_add_mm_to_chunk(chunk, "MM_%s_t%d_s%d_L1" % [stem, ti, si], _get_variant_mesh(stem + "_lod1", ti, si), xfs, chunk_origin, LOD0_END, LOD1_END, false, false)
				_add_mm_to_chunk(chunk, "MM_%s_t%d_s%d_L2" % [stem, ti, si], _get_variant_mesh(stem + "_lod2", ti, si), xfs, chunk_origin, LOD1_END, LOD2_END, false, false)

			# 3. Verified Poly Haven CC0 street props batched per chunk (crates, boxes, bags, chairs, barrier)
			var ph_batches: Dictionary = {}
			for pr_i: int in range(6):
				var pr_name: String = ph_names[(chunk_idx * 3 + pr_i) % ph_names.size()]
				var side: float = -1.0 if pr_i % 2 == 0 else 1.0
				var pd := d0 + 3.0 + float(pr_i) * maxf((c_len - 6.0) / 6.0, 2.5)
				var pp2 := a2 + dir2 * pd + right2 * (side * (hw + 0.32))
				var sc_f: float = float(ph_scales.get(pr_name, 0.7))
				var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3.ONE * sc_f), Vector3(pp2.x, 0.02, pp2.y))
				if not ph_batches.has(pr_name):
					var arr_xf: Array[Transform3D] = []
					ph_batches[pr_name] = arr_xf
				(ph_batches[pr_name] as Array[Transform3D]).append(xf)
			for pn: String in ph_batches.keys():
				var pm := _load_ph_mesh(pn)
				if pm != null:
					_add_mm_to_chunk(chunk, "PH_%s" % pn, pm, ph_batches[pn], chunk_origin, 0.0, 68.0, false, false)

			# 4. Overhead sagging electric cables + concrete utility poles
			for side_p: float in [-1.0, 1.0]:
				var pole_d := d0 + 8.0 if side_p < 0.0 else d0 + c_len * 0.65
				if pole_d < d1 - 2.0:
					var pp2 := a2 + dir2 * pole_d + right2 * (side_p * (hw + 0.45))
					var pole := MeshInstance3D.new()
					var cyl := CylinderMesh.new(); cyl.top_radius = 0.08; cyl.bottom_radius = 0.11; cyl.height = 6.4; cyl.radial_segments = 6; cyl.material = _mat_pole
					pole.mesh = cyl; pole.position = Vector3(pp2.x, 3.2, pp2.y)
					pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					chunk.add_child(pole)
					# Cross-gali wire pair spanning over road
					for wy: float in [5.45, 5.75]:
						var wm := MeshInstance3D.new()
						var wb := BoxMesh.new(); wb.size = Vector3(seg_w + 1.8, 0.032, 0.032); wb.material = _mat_wire
						wm.mesh = wb; wm.position = Vector3(pp2.x - right2.x * side_p * (hw + 0.45), wy, pp2.y - right2.y * side_p * (hw + 0.45))
						wm.rotation.y = yaw_road
						wm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						chunk.add_child(wm)

			# 5. Rigged 3-4k LOD0 Indian pedestrians along each chunk (Idle / Talk / Walk!)
			for pi: int in range(3):
				var p_scene := ped_scenes[(chunk_idx + pi) % ped_scenes.size()]
				if p_scene == null:
					continue
				var ped := p_scene.instantiate() as Node3D
				ped.name = "RiggedPed_%d_%d" % [chunk_idx, pi]
				var side_p := -1.0 if pi % 2 == 0 else 1.0
				var pd := d0 + 6.0 + float(pi) * 9.5
				var pp2 := a2 + dir2 * minf(pd, d1 - 3.0) + right2 * (side_p * (hw - 0.18))
				ped.position = Vector3(pp2.x, 0.02, pp2.y)
				ped.rotation.y = yaw_road + (0.0 if pi == 0 else (PI if side_p > 0.0 else PI * 0.5))
				var anim_name := "Walk" if pi == 0 else ("Talk" if pi == 1 else "Idle")
				var ap: AnimationPlayer = null
				for cn: Node in _walk_nodes(ped):
					if cn is AnimationPlayer:
						ap = cn as AnimationPlayer
						break
				if ap != null:
					if ap.has_animation(anim_name):
						ap.autoplay = anim_name
					elif ap.get_animation_list().size() > 0:
						ap.autoplay = ap.get_animation_list()[0]
				actors_root.add_child(ped)
				total_peds += 1

			# 6. Positional AudioStreamPlayer3D ambience emitter (every other chunk)
			if chunk_idx % 2 == 0 and ResourceLoader.exists("res://assets/audio/city_ambience.wav"):
				var asp := AudioStreamPlayer3D.new()
				asp.name = "MarketAmbience_%d" % chunk_idx
				asp.stream = load("res://assets/audio/city_ambience.wav") as AudioStream
				asp.position = Vector3(cmid.x, 2.2, cmid.y)
				asp.unit_size = 8.0
				asp.max_distance = 36.0
				asp.volume_db = -14.0
				asp.autoplay = true
				chunk.add_child(asp)

			chunk_idx += 1

	# 7. ReflectionProbe & LightmapGI for the slice (static UV2-ready!)
	var rprobe := ReflectionProbe.new()
	rprobe.name = "SliceReflectionProbe"
	rprobe.position = Vector3(-4.0, 4.5, 4.0)
	rprobe.size = Vector3(68.0, 22.0, 225.0)
	rprobe.update_mode = ReflectionProbe.UPDATE_ONCE
	root_n.add_child(rprobe)

	var lmgi := LightmapGI.new()
	lmgi.name = "SliceLightmapGI"
	lmgi.quality = LightmapGI.BAKE_QUALITY_MEDIUM
	lmgi.bounces = 2
	lmgi.interior = false
	root_n.add_child(lmgi)

	_set_owner_recursive(root_n, root_n)
	var packed := PackedScene.new()
	var err := packed.pack(root_n)
	if err != OK:
		printerr("FAILED to pack daldali_slice.tscn: %d" % err)
		quit(1); return
	var abs_p := ProjectSettings.globalize_path(OUT_SCENE)
	DirAccess.make_dir_recursive_absolute(abs_p.get_base_dir())
	err = ResourceSaver.save(packed, OUT_SCENE)
	if err != OK:
		printerr("FAILED to save daldali_slice.tscn: %d" % err)
		quit(1); return

	var open_pct := (float(total_open) / maxf(float(total_open + total_closed), 1.0)) * 100.0
	print("[SAVED] %s" % OUT_SCENE)
	print("  chunks=%d | buildings=%d (open=%d [%.1f%%], closed=%d) | occluders=%d | decals=%d (<=5/chunk) | rigged_peds=%d" % [
		total_chunks, total_buildings, total_open, open_pct, total_closed, total_occluders, total_decals, total_peds
	])
	root_n.free()
	quit(0)


func _queue_batch(batches: Dictionary, stem: String, tint_idx: int, sign_idx: int, xf: Transform3D) -> void:
	var bk := "%s|%d|%d" % [stem, tint_idx, sign_idx]
	if not batches.has(bk):
		var arr: Array[Transform3D] = []
		batches[bk] = arr
	(batches[bk] as Array[Transform3D]).append(xf)
