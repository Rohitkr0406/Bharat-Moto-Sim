class_name PatnaModularKit
extends RefCounted

## Shared loader, variant cache & chunked MultiMesh batcher for the 10-module
## x 3-LOD Blender Patna building kit (UV2, <=2 shared VRAM-compressed materials).
## Used across the ENTIRE Patna / Daldali road graph so every gali, chauraha,
## and arterial street shares the same modular quality as the spawn area.

const MOD_DIR := "res://assets/models/modular/"
const TEX_DIR := "res://assets/textures/modular/"

const SHOP_OPEN_KEYS: Array[String] = ["patna_shopfront_open_a", "patna_shopfront_open_b"]
const SHOP_CLOSED_KEYS: Array[String] = ["patna_shopfront_a", "patna_shopfront_closed_b"]
const NARROW_SHOP_KEYS: Array[String] = ["patna_narrow_shop_a"]
const NARROW_HOUSE_KEYS: Array[String] = ["patna_narrow_house_a"]
const FILLER_KEYS: Array[String] = [
	"patna_filler_wall_gate", "patna_filler_side_gate",
	"patna_filler_stairs_meter", "patna_filler_planter_pump",
]
const UPPER_KEYS: Array[String] = ["patna_upper_balcony_a", "patna_upper_window_a", "patna_upper_arch_a"]
const ROOF_KEYS: Array[String] = ["patna_rooftop_tank_a", "patna_rooftop_flat_b", "patna_rooftop_terrace_c"]

const PLASTER_TINTS: Array[Color] = [
	Color(0.97, 0.94, 0.86), # warm weathered cream
	Color(0.93, 0.78, 0.50), # dusty Patna ochre (non-woody)
	Color(0.86, 0.65, 0.56), # faded terracotta-sandstone
]

# Tight mobile LOD bands so the entire 1km x 0.56km city stays fast & <350k tris
const LOD0_END := 28.0
const LOD1_END := 78.0
const LOD2_END := 190.0
const CHUNK_SZ := 64.0

static var _initialized := false
static var _mat_trim: ShaderMaterial = null
static var _mat_glass: StandardMaterial3D = null
static var _raw_meshes: Dictionary = {}
static var _variant_cache: Dictionary = {}


static func ensure_loaded() -> void:
	if _initialized:
		return
	_initialized = true

	_mat_trim = ShaderMaterial.new()
	_mat_trim.resource_name = "Mat_PatnaTrim"
	_mat_trim.shader = load("res://assets/shaders/patna_trim_shutter.gdshader") as Shader
	_mat_trim.set_shader_parameter("trim_albedo", load(TEX_DIR + "patna_trim_albedo.png") as Texture2D)
	_mat_trim.set_shader_parameter("trim_normal", load(TEX_DIR + "patna_trim_normal.png") as Texture2D)
	_mat_trim.set_shader_parameter("trim_orm", load(TEX_DIR + "patna_trim_orm.png") as Texture2D)
	_mat_trim.set_shader_parameter("shutter_atlas", load(TEX_DIR + "patna_shutter_atlas.png") as Texture2D)
	_mat_trim.set_shader_parameter("normal_scale", 0.55)
	_mat_trim.set_shader_parameter("ao_light_affect", 0.60)

	_mat_glass = StandardMaterial3D.new()
	_mat_glass.resource_name = "Mat_PatnaGlassSign"
	_mat_glass.albedo_texture = load(TEX_DIR + "patna_glass_sign.png") as Texture2D
	_mat_glass.roughness = 0.44
	_mat_glass.metallic = 0.06
	_mat_glass.emission_enabled = true
	_mat_glass.emission_texture = load(TEX_DIR + "patna_glass_sign_emit.png") as Texture2D
	_mat_glass.emission_energy_multiplier = 0.08

	for key in mesh_keys():
		var full := MOD_DIR + key + ".glb"
		if not ResourceLoader.exists(full):
			continue
		var ps := load(full) as PackedScene
		if ps == null:
			continue
		var inst := ps.instantiate()
		var mesh_found := _find_first_mesh(inst)
		if mesh_found != null:
			var m := mesh_found.duplicate() as Mesh
			for si: int in range(m.get_surface_count()):
				var om := m.surface_get_material(si)
				var mn := om.resource_name if om != null else ""
				m.surface_set_material(si, _mat_glass if ("Glass" in mn or "Sign" in mn) else _mat_trim)
			_raw_meshes[key] = m
		inst.free()


const STEMS: Array[String] = [
	"patna_shopfront_a", "patna_shopfront_open_a",
	"patna_shopfront_open_b", "patna_shopfront_closed_b",
	"patna_upper_balcony_a", "patna_upper_window_a", "patna_upper_arch_a",
	"patna_rooftop_tank_a", "patna_rooftop_flat_b", "patna_rooftop_terrace_c",
	"patna_narrow_house_a", "patna_narrow_shop_a",
	"patna_filler_wall_gate", "patna_filler_side_gate",
	"patna_filler_stairs_meter", "patna_filler_planter_pump",
]

static func mesh_keys() -> Array[String]:
	var keys: Array[String] = []
	for st in STEMS:
		if st.begins_with("patna_shopfront") or st.begins_with("patna_narrow_shop"):
			keys.append(st)
		keys.append(st+"_lod1")
		keys.append(st+"_lod2")
	return keys


static func set_dusk_mode(is_dusk: bool) -> void:
	ensure_loaded()
	if _mat_glass != null:
		_mat_glass.emission_energy_multiplier = 1.35 if is_dusk else 0.08


static func _find_first_mesh(node: Node) -> Mesh:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return (node as MeshInstance3D).mesh
	for c: Node in node.get_children():
		var m := _find_first_mesh(c)
		if m != null:
			return m
	return null


static func get_variant_mesh(key: String, tint_idx: int, sign_idx: int = -1) -> ArrayMesh:
	ensure_loaded()
	var ck := "%s_t%d_s%d" % [key, tint_idx, sign_idx]
	if _variant_cache.has(ck):
		return _variant_cache[ck] as ArrayMesh
	if not _raw_meshes.has(key):
		return null
	var base: Mesh = _raw_meshes[key]
	# Streamed meshes carry tint in INSTANCE_CUSTOM.y. Only remap shutter
	# bounds and sign rows here. Keep the old baked path for back rows.
	var streamed := tint_idx < 0
	var plaster_tint: Color = Color.WHITE if streamed else PLASTER_TINTS[tint_idx % PLASTER_TINTS.size()]
	var u_shift: float = float(tint_idx % 3) * 0.3333
	var is_closed_shutter_mesh: bool = key.begins_with("patna_shopfront_a") or key.begins_with("patna_shopfront_closed_b")
	if streamed and not is_closed_shutter_mesh and sign_idx<0:
		return base as ArrayMesh
	var out := ArrayMesh.new()
	for si: int in range(base.get_surface_count()):
		var mat := base.surface_get_material(si)
		var arr := base.surface_get_arrays(si)
		var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		if mat == _mat_trim and (not streamed or is_closed_shutter_mesh):
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var base_cols_v = arr[Mesh.ARRAY_COLOR]
			var has_base_cols: bool = (base_cols_v is PackedColorArray) and (base_cols_v as PackedColorArray).size() == uvs.size()
			var cols := PackedColorArray()
			cols.resize(uvs.size())
			var new_uvs := uvs.duplicate()
			# Compute continuous planar bounds for closed-shopfront shutter slats so ads do not repeat per slat.
			var sh_min_x := 1e9
			var sh_max_x := -1e9
			var sh_min_y := 1e9
			var sh_max_y := -1e9
			if is_closed_shutter_mesh:
				for i: int in range(uvs.size()):
					if uvs[i].y > 0.680 and uvs[i].y < 0.820:
						sh_min_x = minf(sh_min_x, verts[i].x)
						sh_max_x = maxf(sh_max_x, verts[i].x)
						sh_min_y = minf(sh_min_y, verts[i].y)
						sh_max_y = maxf(sh_max_y, verts[i].y)
			var has_sh_bounds := is_closed_shutter_mesh and (sh_max_x - sh_min_x > 0.2) and (sh_max_y - sh_min_y > 0.2)
			for i: int in range(uvs.size()):
				var uv_y := uvs[i].y
				var in_shutter := (uv_y > 0.680 and uv_y < 0.820)
				var base_c: Color = (base_cols_v as PackedColorArray)[i] if has_base_cols else Color(1.0, 1.0, 1.0)
				var tint_c: Color = plaster_tint if uv_y < 0.498 else Color(1.0, 1.0, 1.0)
				cols[i] = Color(base_c.r * tint_c.r, base_c.g * tint_c.g, base_c.b * tint_c.b, 1.0)
				if in_shutter and has_sh_bounds:
					new_uvs[i].x = clampf((verts[i].x - sh_min_x) / (sh_max_x - sh_min_x), 0.0, 1.0)
					new_uvs[i].y = lerpf(0.685, 0.815, clampf((sh_max_y - verts[i].y) / (sh_max_y - sh_min_y), 0.0, 1.0))
				elif not streamed and uv_y > 0.50 and not in_shutter:
					new_uvs[i].x = fposmod(uvs[i].x + u_shift, 1.0)
			arr[Mesh.ARRAY_TEX_UV] = new_uvs
			arr[Mesh.ARRAY_COLOR] = cols
		elif mat == _mat_glass and sign_idx >= 0:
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


static func queue_instance(chunk_batches: Dictionary, pos: Vector3, stem: String, tint_idx: int, sign_idx: int, xf: Transform3D, shutter_idx: int = 0) -> void:
	var ck := Vector2i(int(floor(pos.x / CHUNK_SZ)), int(floor(pos.z / CHUNK_SZ)))
	if not chunk_batches.has(ck):
		chunk_batches[ck] = {}
	var cb: Dictionary = chunk_batches[ck]
	var bk := "%s|%d|%d" % [stem, tint_idx, sign_idx]
	if not cb.has(bk):
		var arr: Array[Transform3D] = []
		var shs: Array[int] = []
		cb[bk] = {"xfs": arr, "shutters": shs}
	var entry: Dictionary = cb[bk]
	(entry["xfs"] as Array[Transform3D]).append(xf)
	(entry["shutters"] as Array[int]).append(shutter_idx)


static func commit_chunks(parent: Node3D, chunk_batches: Dictionary) -> int:
	ensure_loaded()
	var total_mmis := 0
	for ck: Vector2i in chunk_batches.keys():
		var origin := Vector3((float(ck.x) + 0.5) * CHUNK_SZ, 0.0, (float(ck.y) + 0.5) * CHUNK_SZ)
		var cb: Dictionary = chunk_batches[ck]
		for bk: String in cb.keys():
			var parts := bk.split("|")
			var stem := parts[0]
			var ti := int(parts[1])
			var si := int(parts[2])
			var entry: Dictionary = cb[bk]
			var xfs: Array[Transform3D] = entry["xfs"]
			var shs: Array[int] = entry["shutters"]
			var is_shop: bool = stem.begins_with("patna_shopfront") or stem.begins_with("patna_narrow_shop")
			if is_shop:
				_emit_mm(parent, "PatnaMod_%s_t%d_s%d_C%d_%d_L0" % [stem, ti, si, ck.x, ck.y], get_variant_mesh(stem, -1, si), xfs, origin, 0.0, LOD0_END, shs, entry.buffer)
				_emit_mm(parent, "PatnaMod_%s_t%d_s%d_C%d_%d_L1" % [stem, ti, si, ck.x, ck.y], get_variant_mesh(stem + "_lod1", -1, si), xfs, origin, LOD0_END, LOD1_END, shs, entry.buffer)
				_emit_mm(parent, "PatnaMod_%s_t%d_s%d_C%d_%d_L2" % [stem, ti, si, ck.x, ck.y], get_variant_mesh(stem + "_lod2", -1, si), xfs, origin, LOD1_END, LOD2_END, shs, entry.buffer)
				total_mmis += 3
			elif stem.begins_with("patna_filler_"):
				_emit_mm(parent, "PatnaMod_%s_t%d_s%d_C%d_%d_L1" % [stem, ti, si, ck.x, ck.y], get_variant_mesh(stem + "_lod1", -1, si), xfs, origin, 0.0, LOD1_END, [], entry.buffer)
				_emit_mm(parent, "PatnaMod_%s_t%d_s%d_C%d_%d_L2" % [stem, ti, si, ck.x, ck.y], get_variant_mesh(stem + "_lod2", -1, si), xfs, origin, LOD1_END, LOD2_END, [], entry.buffer)
				total_mmis += 2
			else:
				# Upper floors & rooftops use lean LOD1/LOD2 across the outer 1km city (saves ~250k tris & ~1,000 MMIs!)
				_emit_mm(parent, "PatnaMod_%s_t%d_s%d_C%d_%d_L1" % [stem, ti, si, ck.x, ck.y], get_variant_mesh(stem + "_lod1", -1, si), xfs, origin, 0.0, LOD1_END, [], entry.buffer)
				_emit_mm(parent, "PatnaMod_%s_t%d_s%d_C%d_%d_L2" % [stem, ti, si, ck.x, ck.y], get_variant_mesh(stem + "_lod2", -1, si), xfs, origin, LOD1_END, LOD2_END, [], entry.buffer)
				total_mmis += 2
	return total_mmis


static func queue_backrow(chunk_batches: Dictionary, pos: Vector3, stem: String, tint_idx: int, xf: Transform3D) -> void:
	var bsz := CHUNK_SZ * 2.0
	var ck := Vector2i(int(floor(pos.x / bsz)), int(floor(pos.z / bsz)))
	if not chunk_batches.has(ck):
		chunk_batches[ck] = {}
	var cb: Dictionary = chunk_batches[ck]
	var bk := "%s|%d" % [stem, tint_idx]
	if not cb.has(bk):
		var arr: Array[Transform3D] = []
		cb[bk] = arr
	(cb[bk] as Array[Transform3D]).append(xf)


static func commit_backrow_lod2(parent: Node3D, chunk_batches: Dictionary) -> int:
	ensure_loaded()
	var bsz := CHUNK_SZ * 2.0
	var total_mmis := 0
	for ck: Vector2i in chunk_batches.keys():
		var origin := Vector3((float(ck.x) + 0.5) * bsz, 0.0, (float(ck.y) + 0.5) * bsz)
		var cb: Dictionary = chunk_batches[ck]
		for bk: String in cb.keys():
			var parts := bk.split("|")
			var stem := parts[0]
			var ti := int(parts[1])
			var xfs: Array[Transform3D] = cb[bk]
			_emit_mm(parent, "PatnaBackRow_%s_t%d_C%d_%d_L2" % [stem, ti, ck.x, ck.y], get_variant_mesh(stem + "_lod2", ti, -1), xfs, origin, 0.0, LOD2_END)
			total_mmis += 1
	return total_mmis


static func _emit_mm(parent: Node3D, mname: String, mesh: Mesh, xforms: Array[Transform3D], chunk_origin: Vector3, vis_begin: float, vis_end: float, shutters: Array[int] = [], buffer := PackedFloat32Array()) -> void:
	if xforms.is_empty() or mesh == null:
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var has_custom := not buffer.is_empty() or (shutters.size() == xforms.size() and not shutters.is_empty())
	if has_custom:
		mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	if not buffer.is_empty():
		mm.buffer = buffer
	for i: int in range(xforms.size() if buffer.is_empty() else 0):
		var xf := xforms[i]
		xf.origin -= chunk_origin
		mm.set_instance_transform(i, xf)
		var w := 0.89 + float((i * 37 + int(absf(xf.origin.z) * 13.0)) % 17) * 0.01
		mm.set_instance_color(i, Color(w, w * 0.99, w * 0.97))
		if has_custom:
			var s_idx := int(shutters[i]) % 8
			if s_idx < 0:
				s_idx += 8
			mm.set_instance_custom_data(i, Color((float(s_idx) + 0.5) / 8.0, 0.0, 0.0, 0.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = mname
	mmi.position = chunk_origin
	mmi.multimesh = mm
	mmi.visibility_range_begin = vis_begin
	mmi.visibility_range_end = vis_end
	mmi.layers = 1
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
