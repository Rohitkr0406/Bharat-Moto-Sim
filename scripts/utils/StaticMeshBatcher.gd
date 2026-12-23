class_name StaticMeshBatcher
extends RefCounted

## Merges multi-part procedural/Blender static GLBs (e.g. auto_rickshaw,
## e_rickshaw, parked_scooter, vegetable_thela, indian_car, indian_bus —
## each having 21..57 separate MeshInstance3D nodes!) into a single cached
## vertex-colored ArrayMesh (1 draw call per vehicle/prop instead of 57!).
## Preserves Skeleton3D/skinned meshes untouched.

static var _cache: Dictionary = {} # key -> ArrayMesh
static var _mat_opaque: StandardMaterial3D = null


static func _get_shared_material() -> StandardMaterial3D:
	if _mat_opaque == null:
		_mat_opaque = StandardMaterial3D.new()
		_mat_opaque.resource_name = "Mat_BatchedActorShared"
		_mat_opaque.vertex_color_use_as_albedo = true
		_mat_opaque.vertex_color_is_srgb = false
		_mat_opaque.roughness = 0.62
		_mat_opaque.metallic = 0.08
	return _mat_opaque


static func merge_subtree_into_single_mesh(root: Node3D, cache_key: String, cast_shadow: bool = false, vis_end: float = 0.0, render_layer: int = 1) -> MeshInstance3D:
	if root == null:
		return null
	# Never flatten skinned characters (Skeleton3D / AnimationPlayer)
	if not root.find_children("*", "Skeleton3D", true, false).is_empty():
		return null

	var merged: ArrayMesh = null
	if not cache_key.is_empty() and _cache.has(cache_key):
		merged = _cache[cache_key] as ArrayMesh
	else:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var inv_root := root.transform.affine_inverse()
		var had_any := false
		var meshes := root.find_children("*", "MeshInstance3D", true, false)
		for mn: Node in meshes:
			var mi := mn as MeshInstance3D
			if mi == null or mi.mesh == null or not mi.visible:
				continue
			# Compute transform relative to root
			var rel_xf := Transform3D.IDENTITY
			var cur: Node = mi
			while cur != null and cur != root:
				if cur is Node3D:
					rel_xf = (cur as Node3D).transform * rel_xf
				cur = cur.get_parent()
			var m := mi.mesh
			for si: int in range(m.get_surface_count()):
				var mat := mi.get_surface_override_material(si)
				if mat == null:
					mat = m.surface_get_material(si)
				var base_col := Color(0.75, 0.75, 0.75, 1.0)
				if mat is BaseMaterial3D:
					base_col = (mat as BaseMaterial3D).albedo_color
				var arr := m.surface_get_arrays(si)
				if arr.is_empty():
					continue
				var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				if verts.is_empty():
					continue
				var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr.size() > Mesh.ARRAY_NORMAL and arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
				var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR] if arr.size() > Mesh.ARRAY_COLOR and arr[Mesh.ARRAY_COLOR] != null else PackedColorArray()
				var indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
				var n_basis := rel_xf.basis.inverse().transposed()
				var count := indices.size() if not indices.is_empty() else verts.size()
				for ii: int in range(count):
					var vi := indices[ii] if not indices.is_empty() else ii
					var vcol := base_col
					if vi < cols.size():
						vcol = Color(base_col.r * cols[vi].r, base_col.g * cols[vi].g, base_col.b * cols[vi].b, 1.0)
					st.set_color(vcol.srgb_to_linear())
					if vi < norms.size():
						st.set_normal((n_basis * norms[vi]).normalized())
					else:
						st.set_normal(Vector3.UP)
					st.add_vertex(rel_xf * verts[vi])
				had_any = true
		if not had_any:
			return null
		merged = st.commit()
		merged.surface_set_material(0, _get_shared_material())
		if not cache_key.is_empty():
			_cache[cache_key] = merged
		var _unused := inv_root

	# Remove all old unmerged MeshInstance3Ds and attach 1 single batched MeshInstance3D!
	for mn: Node in root.find_children("*", "MeshInstance3D", true, false):
		var p := mn.get_parent()
		if p != null:
			p.remove_child(mn)
		mn.queue_free()

	var out_mi := MeshInstance3D.new()
	out_mi.name = "BatchedMesh"
	out_mi.mesh = merged
	out_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out_mi.visibility_range_end = vis_end
	out_mi.layers = render_layer
	root.add_child(out_mi)
	return out_mi
