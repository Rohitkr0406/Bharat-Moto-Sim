class_name PatnaDrivable
extends RefCounted

static var _patna_map := StreetMap.patna()

## Single source of truth for Patna / Daldali drivable road geometry (T1-T5, T8).
## Builds the exact 2D union of all road segments (rounded ends for smooth junction
## fillets), dead-end turnaround pads, and roundabout annuli using Geometry2D.
## Exposes:
##   - outer_rings / hole_rings: merged drivable polygon boundary
##   - kerb_segments: oriented segments with outward normal pointing away from asphalt
##   - distance_to_drivable(p): 0.0 inside road, >0.0 meters outside nearest kerb
##   - road_bounds: tight Rect2 enclosing all drivable roads
##   - Hole-free tiled triangulation helper for road, footpath, and ground meshes

const TILE_SZ := 80.0
const CELL_SZ := 20.0
const FOOTPATH_OUTER_W := 1.65
const GALI_DRAIN_W := 0.72
const MAX_SPLIT_DEPTH := 7

# Single source of truth for the FreeRoam CityArterial <-> DaldaliGali (Exhibition Rd) west connector.
# In Patna local coordinates; joins FreeRoamCityToDaldaliBridge east end (world X=120, Z=-240) to ex_mid.
const WEST_ENTRY_A := Vector2(-520.0, 100.0)
const WEST_ENTRY_B := Vector2(-432.0, 92.0)
const WEST_ENTRY_HALF_W := 6.5
const WEST_ENTRY_CORRIDOR_X := -428.0
const WEST_ENTRY_CORRIDOR_Z := 96.0
const WEST_ENTRY_CORRIDOR_HALF_Z := 13.0


static func is_in_west_entry_corridor(p: Vector2) -> bool:
	return p.x < WEST_ENTRY_CORRIDOR_X and absf(p.y - WEST_ENTRY_CORRIDOR_Z) < WEST_ENTRY_CORRIDOR_HALF_Z


static func is_west_entry_mouth(kseg: Dictionary) -> bool:
	var mid: Vector2 = kseg["mid"]
	var n_out: Vector2 = kseg["normal_out"]
	return (
		mid.x <= WEST_ENTRY_A.x + 0.5
		and absf(mid.y - WEST_ENTRY_A.y) <= WEST_ENTRY_HALF_W + 0.6
		and n_out.x < -0.3
	)

var outer_rings: Array[PackedVector2Array] = []
var hole_rings: Array[PackedVector2Array] = []
var kerb_segments: Array[Dictionary] = []
var road_bounds: Rect2 = Rect2()
var footpath_outer_polys: Array[PackedVector2Array] = []
var wide_footpath_polys: Array[PackedVector2Array] = []

var _all_rings: Array[Dictionary] = [] # {"poly": PackedVector2Array, "is_hole": bool}
var _seg_grid: Dictionary = {} # Vector2i -> Array[int] (indices into kerb_segments)
var _poly_grid: Dictionary = {} # Vector2i -> Array[int] (indices into outer_rings)
var _roundabout_islands: Array[Dictionary] = [] # {"center": Vector2, "radius": float, "r_out": float}


static func build_from_graph(segs: Array[Dictionary], include_west_entry: bool = false) -> PatnaDrivable:
	var d := PatnaDrivable.new()
	var pieces: Array[PackedVector2Array] = []
	var fp_pieces: Array[PackedVector2Array] = []
	var wide_fp_pieces: Array[PackedVector2Array] = []

	for s: Dictionary in segs:
		var a: Vector2 = s["a"]
		var b: Vector2 = s["b"]
		var hw: float = float(s["width"]) * 0.5
		var tier: String = str(s["tier"])
		var is_wide: bool = (tier == "arterial" or tier == "market" or float(s["width"]) >= 7.0)
		var pad: float = FOOTPATH_OUTER_W if is_wide else GALI_DRAIN_W

		pieces.append(_make_capsule(a, b, hw, 10))
		fp_pieces.append(_make_capsule(a, b, hw + pad, 10))
		if is_wide:
			wide_fp_pieces.append(_make_capsule(a, b, hw + FOOTPATH_OUTER_W, 10))

	if include_west_entry:
		pieces.append(_make_capsule(WEST_ENTRY_A, WEST_ENTRY_B, WEST_ENTRY_HALF_W, 10))
		fp_pieces.append(_make_capsule(WEST_ENTRY_A, WEST_ENTRY_B, WEST_ENTRY_HALF_W + FOOTPATH_OUTER_W, 10))
		wide_fp_pieces.append(_make_capsule(WEST_ENTRY_A, WEST_ENTRY_B, WEST_ENTRY_HALF_W + FOOTPATH_OUTER_W, 10))

	# Node turnaround pads & roundabout outer discs
	for nid: String in _patna_map.nodes_data().keys():
		var nd: Dictionary = _patna_map.nodes_data()[nid]
		var np: Vector2 = nd["pos"]
		var kind: String = str(nd.get("kind", "t_junc"))
		if kind == "roundabout":
			var r_out: float = float(nd.get("radius", 22.0))
			var r_in: float = 10.2 if nid == "jp_golambar" else 8.2
			pieces.append(_make_circle(np, r_out, 36))
			fp_pieces.append(_make_circle(np, r_out + FOOTPATH_OUTER_W, 36))
			wide_fp_pieces.append(_make_circle(np, r_out + FOOTPATH_OUTER_W, 36))
			d._roundabout_islands.append({"center": np, "radius": r_in, "r_out": r_out, "id": nid})
		elif kind == "dead_end":
			var max_w := 4.0
			for s: Dictionary in segs:
				if str(s["from"]) == nid or str(s["to"]) == nid:
					max_w = maxf(max_w, float(s["width"]))
			var r_pad := maxf(max_w * 0.62 + 2.6, 5.6)
			pieces.append(_make_circle(np, r_pad, 18))
			fp_pieces.append(_make_circle(np, r_pad + GALI_DRAIN_W, 18))

	# Binary-tree union of all road polygons (fast O(N log N))
	var merged := _merge_all(pieces)
	# Cut out roundabout central green islands as clean holes
	for isl: Dictionary in d._roundabout_islands:
		var island_poly := _make_circle(isl["center"] as Vector2, float(isl["radius"]), 32)
		var next_merged: Array[PackedVector2Array] = []
		for mp: PackedVector2Array in merged:
			if _poly_is_hole(mp):
				next_merged.append(mp)
			else:
				var clipped := Geometry2D.clip_polygons(mp, island_poly)
				for cp: PackedVector2Array in clipped:
					if cp.size() >= 3:
						next_merged.append(cp)
		merged = next_merged

	for mp: PackedVector2Array in merged:
		if mp.size() < 3 or absf(_signed_area(mp)) < 0.25:
			continue
		var is_h := _poly_is_hole(mp)
		if is_h:
			d.hole_rings.append(mp)
		else:
			d.outer_rings.append(mp)
		d._all_rings.append({"poly": mp, "is_hole": is_h})

	d.footpath_outer_polys = _merge_all(fp_pieces)
	d.wide_footpath_polys = _merge_all(wide_fp_pieces)
	d._build_kerb_segments()
	d._build_spatial_grids()
	return d


func get_roundabout_islands() -> Array[Dictionary]:
	return _roundabout_islands


func _build_kerb_segments() -> void:
	var min_p := Vector2(1e9, 1e9)
	var max_p := Vector2(-1e9, -1e9)
	for ri: int in range(_all_rings.size()):
		var ring: PackedVector2Array = _all_rings[ri]["poly"]
		var is_h: bool = bool(_all_rings[ri]["is_hole"])
		# Compute consistent outward normal (pointing AWAY from asphalt into land/island).
		# We orient using signed area: for CCW (area > 0), right-hand perp (dy, -dx) points out.
		# For CW (area < 0), left-hand perp (-dy, dx) points out.
		# Note: holes are CW relative to outer ring, so their outward normal (into the island) is
		# obtained by inverting the CCW test. Simply check with a tiny probe point!
		var n := ring.size()
		for i: int in range(n):
			var a := ring[i]
			var b := ring[(i + 1) % n]
			min_p.x = minf(min_p.x, a.x)
			min_p.y = minf(min_p.y, a.y)
			max_p.x = maxf(max_p.x, a.x)
			max_p.y = maxf(max_p.y, a.y)
			var ab := b - a
			var seg_len := ab.length()
			if seg_len < 0.05:
				continue
			var dir := ab / seg_len
			var nrm := Vector2(dir.y, -dir.x)
			var mid := (a + b) * 0.5
			# Verify nrm points OUTSIDE the drivable road area.
			if _raw_point_in_road(mid + nrm * 0.12) and not _raw_point_in_road(mid - nrm * 0.12):
				nrm = -nrm
			kerb_segments.append({
				"a": a,
				"b": b,
				"mid": mid,
				"dir": dir,
				"normal_out": nrm,
				"len": seg_len,
				"is_hole": is_h,
				"ring_id": ri,
			})
	if min_p.x < max_p.x:
		road_bounds = Rect2(min_p, max_p - min_p)


func _build_spatial_grids() -> void:
	for si: int in range(kerb_segments.size()):
		var seg: Dictionary = kerb_segments[si]
		var a: Vector2 = seg["a"]
		var b: Vector2 = seg["b"]
		var x0 := int(floor((minf(a.x, b.x) - 2.0) / CELL_SZ))
		var x1 := int(floor((maxf(a.x, b.x) + 2.0) / CELL_SZ))
		var y0 := int(floor((minf(a.y, b.y) - 2.0) / CELL_SZ))
		var y1 := int(floor((maxf(a.y, b.y) + 2.0) / CELL_SZ))
		for gx: int in range(x0, x1 + 1):
			for gy: int in range(y0, y1 + 1):
				var ck := Vector2i(gx, gy)
				if not _seg_grid.has(ck):
					var arr: Array[int] = []
					_seg_grid[ck] = arr
				(_seg_grid[ck] as Array[int]).append(si)


static func _point_in_ring(p: Vector2, poly: PackedVector2Array) -> bool:
	var n := poly.size()
	if n < 3:
		return false
	var inside := false
	var j := n - 1
	for i: int in range(n):
		var a := poly[i]
		var b := poly[j]
		if ((a.y > p.y) != (b.y > p.y)):
			var ix := a.x + (p.y - a.y) * (b.x - a.x) / (b.y - a.y)
			if p.x < ix:
				inside = not inside
		j = i
	return inside


func _raw_point_in_road(p: Vector2) -> bool:
	var inside_outer := false
	for op: PackedVector2Array in outer_rings:
		if _point_in_ring(p, op):
			inside_outer = true
			break
	if not inside_outer:
		return false
	for hp: PackedVector2Array in hole_rings:
		if _point_in_ring(p, hp):
			return false
	return true


func is_inside_drivable(p: Vector2) -> bool:
	if not road_bounds.has_point(p):
		return false
	return _raw_point_in_road(p)


func distance_to_kerb(p: Vector2, search_radius: float = 20.0, exact_fallback: bool = true) -> float:
	var best_sq := search_radius * search_radius
	var r_cells := int(ceil(search_radius / CELL_SZ))
	var cx := int(floor(p.x / CELL_SZ))
	var cy := int(floor(p.y / CELL_SZ))
	var found := false
	for gx: int in range(cx - r_cells, cx + r_cells + 1):
		for gy: int in range(cy - r_cells, cy + r_cells + 1):
			var ck := Vector2i(gx, gy)
			if not _seg_grid.has(ck):
				continue
			for si: int in (_seg_grid[ck] as Array[int]):
				var seg: Dictionary = kerb_segments[si]
				var a: Vector2 = seg["a"]
				var b: Vector2 = seg["b"]
				var ab := b - a
				var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
				var d_sq := p.distance_squared_to(a + ab * t)
				if d_sq < best_sq:
					best_sq = d_sq
					found = true
	if found or not exact_fallback:
		return sqrt(best_sq)
	# Fallback exact scan across all kerb segments if outside search_radius
	var exact_sq := 1e18
	for seg: Dictionary in kerb_segments:
		var a: Vector2 = seg["a"]
		var b: Vector2 = seg["b"]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		var d_sq := p.distance_squared_to(a + ab * t)
		if d_sq < exact_sq:
			exact_sq = d_sq
	return sqrt(exact_sq)


func distance_to_drivable(p: Vector2) -> float:
	if is_inside_drivable(p):
		return 0.0
	return distance_to_kerb(p, 24.0)


func get_nearest_kerb(p: Vector2, search_radius: float = 24.0) -> Dictionary:
	var best_sq := search_radius * search_radius
	var best_pt := p
	var best_seg: Dictionary = {}
	var r_cells := int(ceil(search_radius / CELL_SZ))
	var cx := int(floor(p.x / CELL_SZ))
	var cy := int(floor(p.y / CELL_SZ))
	for gx: int in range(cx - r_cells, cx + r_cells + 1):
		for gy: int in range(cy - r_cells, cy + r_cells + 1):
			var ck := Vector2i(gx, gy)
			if not _seg_grid.has(ck):
				continue
			for si: int in (_seg_grid[ck] as Array[int]):
				var seg: Dictionary = kerb_segments[si]
				var a: Vector2 = seg["a"]
				var b: Vector2 = seg["b"]
				var ab := b - a
				var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
				var cp := a + ab * t
				var d_sq := p.distance_squared_to(cp)
				if d_sq < best_sq:
					best_sq = d_sq
					best_pt = cp
					best_seg = seg
	return {"dist": sqrt(best_sq), "point": best_pt, "seg": best_seg}


## Returns simple (hole-free) polygons covering the drivable road union inside each tile.
## Each entry is {"tile": Vector2i, "poly": PackedVector2Array}.
func get_tiled_simple_road_polys(tile_size: float = TILE_SZ) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if road_bounds.size.x <= 0.1 or road_bounds.size.y <= 0.1:
		return out
	var tx0 := int(floor(road_bounds.position.x / tile_size))
	var ty0 := int(floor(road_bounds.position.y / tile_size))
	var tx1 := int(floor((road_bounds.position.x + road_bounds.size.x) / tile_size))
	var ty1 := int(floor((road_bounds.position.y + road_bounds.size.y) / tile_size))
	for tx: int in range(tx0, tx1 + 1):
		for ty: int in range(ty0, ty1 + 1):
			var rect := Rect2(float(tx) * tile_size, float(ty) * tile_size, tile_size, tile_size)
			var simple := _extract_simple_polys_in_rect(rect, outer_rings, hole_rings, 0)
			var tid := Vector2i(tx, ty)
			for sp: PackedVector2Array in simple:
				out.append({"tile": tid, "poly": sp})
	return out


## Returns simple (hole-free) polygons for the footpath/drain band (outer_polys MINUS road union)
## inside each tile so sidewalks never overlap asphalt or fill city-block interiors.
func get_tiled_simple_band_polys(outer_polys: Array[PackedVector2Array], tile_size: float = TILE_SZ) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if road_bounds.size.x <= 0.1 or road_bounds.size.y <= 0.1:
		return out
	var fp_outers: Array[PackedVector2Array] = []
	var fp_holes: Array[PackedVector2Array] = []
	for op: PackedVector2Array in outer_polys:
		if op.size() < 3 or absf(_signed_area(op)) < 0.1:
			continue
		if _poly_is_hole(op):
			fp_holes.append(op)
		else:
			fp_outers.append(op)

	var pad := FOOTPATH_OUTER_W + 1.0
	var b := road_bounds.grow(pad)
	var tx0 := int(floor(b.position.x / tile_size))
	var ty0 := int(floor(b.position.y / tile_size))
	var tx1 := int(floor((b.position.x + b.size.x) / tile_size))
	var ty1 := int(floor((b.position.y + b.size.y) / tile_size))
	for tx: int in range(tx0, tx1 + 1):
		for ty: int in range(ty0, ty1 + 1):
			var rect := Rect2(float(tx) * tile_size, float(ty) * tile_size, tile_size, tile_size)
			var band_in_rect := _extract_simple_polys_in_rect(rect, fp_outers, fp_holes, 0)
			if band_in_rect.is_empty():
				continue
			# Subtract every road piece inside this tile so footpath/drain strictly hugs outside the kerb.
			var road_in_rect := _extract_simple_polys_in_rect(rect, outer_rings, hole_rings, 0)
			if not road_in_rect.is_empty():
				band_in_rect = _extract_simple_polys_in_rect(rect, band_in_rect, road_in_rect, 0)
			var tid := Vector2i(tx, ty)
			for sp: PackedVector2Array in band_in_rect:
				out.append({"tile": tid, "poly": sp})
	return out


func _extract_simple_polys_in_rect(rect: Rect2, outers: Array[PackedVector2Array], holes: Array[PackedVector2Array], depth: int) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var rect_poly := _rect_to_poly(rect)
	var clipped_pieces: Array[PackedVector2Array] = []
	for op: PackedVector2Array in outers:
		if not _poly_bounds(op).intersects(rect):
			continue
		var inter := Geometry2D.intersect_polygons(op, rect_poly)
		for ip: PackedVector2Array in inter:
			if ip.size() >= 3 and absf(_signed_area(ip)) > 0.08:
				clipped_pieces.append(ip)
	if clipped_pieces.is_empty():
		return out

	# Subtract holes intersecting rect
	var active_holes: Array[PackedVector2Array] = []
	for hp: PackedVector2Array in holes:
		if _poly_bounds(hp).intersects(rect):
			active_holes.append(hp)

	for hp: PackedVector2Array in active_holes:
		var next_pieces: Array[PackedVector2Array] = []
		for cp: PackedVector2Array in clipped_pieces:
			if _poly_is_hole(cp):
				next_pieces.append(cp)
				continue
			if not _poly_bounds(cp).intersects(_poly_bounds(hp)):
				next_pieces.append(cp)
				continue
			# clip_polygons expects CCW hole to subtract properly
			var h_ccw := hp.duplicate()
			if _poly_is_hole(h_ccw):
				h_ccw.reverse()
			var res := Geometry2D.clip_polygons(cp, h_ccw)
			for rp: PackedVector2Array in res:
				if rp.size() >= 3 and absf(_signed_area(rp)) > 0.08:
					next_pieces.append(rp)
		clipped_pieces = next_pieces

	var has_hole := false
	var first_hole_rect := Rect2()
	for cp: PackedVector2Array in clipped_pieces:
		if _poly_is_hole(cp):
			has_hole = true
			first_hole_rect = _poly_bounds(cp)
			break

	if not has_hole or depth >= MAX_SPLIT_DEPTH:
		for cp: PackedVector2Array in clipped_pieces:
			if not _poly_is_hole(cp):
				out.append(cp)
		return out

	# Split rect right through the hole center so the hole opens into the boundary!
	var split_x := first_hole_rect.size.x <= first_hole_rect.size.y
	var r1: Rect2
	var r2: Rect2
	if split_x:
		var sx := clampf(first_hole_rect.get_center().x, rect.position.x + rect.size.x * 0.2, rect.position.x + rect.size.x * 0.8)
		r1 = Rect2(rect.position.x, rect.position.y, sx - rect.position.x, rect.size.y)
		r2 = Rect2(sx, rect.position.y, rect.end.x - sx, rect.size.y)
	else:
		var sy := clampf(first_hole_rect.get_center().y, rect.position.y + rect.size.y * 0.2, rect.position.y + rect.size.y * 0.8)
		r1 = Rect2(rect.position.x, rect.position.y, rect.size.x, sy - rect.position.y)
		r2 = Rect2(rect.position.x, sy, rect.size.x, rect.end.y - sy)

	out.append_array(_extract_simple_polys_in_rect(r1, outers, holes, depth + 1))
	out.append_array(_extract_simple_polys_in_rect(r2, outers, holes, depth + 1))
	return out


static func _merge_all(polys: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	if polys.is_empty():
		return []
	var outers: Array[PackedVector2Array] = []
	var holes: Array[PackedVector2Array] = []

	for raw_p: PackedVector2Array in polys:
		if raw_p.size() < 3 or absf(_signed_area(raw_p)) < 0.05:
			continue
		var p := raw_p.duplicate()
		if _poly_is_hole(p):
			p.reverse()
		var p_b := _poly_bounds(p)

		# 1. Carve p out of every existing hole (prevents interior streets from being swallowed!).
		if not holes.is_empty():
			var next_holes: Array[PackedVector2Array] = []
			for h: PackedVector2Array in holes:
				if not _poly_bounds(h).intersects(p_b.grow(0.05)):
					next_holes.append(h)
					continue
				var h_ccw := h.duplicate()
				if _poly_is_hole(h_ccw):
					h_ccw.reverse()
				var carved := Geometry2D.clip_polygons(h_ccw, p)
				for cp: PackedVector2Array in carved:
					if cp.size() < 3 or absf(_signed_area(cp)) < 0.15:
						continue
					if not _poly_is_hole(cp):
						cp.reverse()
					next_holes.append(cp)
			holes = next_holes

		# 2. Merge p with all overlapping existing outer rings (preserving newly formed holes).
		var pending := p
		var pending_b := p_b
		var next_outers: Array[PackedVector2Array] = []
		var merge_queue: Array[PackedVector2Array] = []
		for ex: PackedVector2Array in outers:
			if pending_b.intersects(_poly_bounds(ex).grow(0.05)):
				merge_queue.append(ex)
			else:
				next_outers.append(ex)
		var absorbed := true
		while absorbed and not merge_queue.is_empty():
			absorbed = false
			var remaining: Array[PackedVector2Array] = []
			for ex: PackedVector2Array in merge_queue:
				if not pending_b.intersects(_poly_bounds(ex).grow(0.05)):
					remaining.append(ex)
					continue
				var m := Geometry2D.merge_polygons(pending, ex)
				var m_out: Array[PackedVector2Array] = []
				for mp: PackedVector2Array in m:
					if mp.size() < 3 or absf(_signed_area(mp)) < 0.15:
						continue
					if _poly_is_hole(mp):
						holes.append(mp)
					else:
						m_out.append(mp)
				if m_out.size() == 1:
					pending = m_out[0]
					pending_b = _poly_bounds(pending)
					absorbed = true
				elif m_out.size() > 1:
					m_out.sort_custom(func(a: PackedVector2Array, b: PackedVector2Array) -> bool: return absf(_signed_area(a)) > absf(_signed_area(b)))
					pending = m_out[0]
					pending_b = _poly_bounds(pending)
					for k: int in range(1, m_out.size()):
						next_outers.append(m_out[k])
					absorbed = true
				else:
					remaining.append(ex)
			merge_queue = remaining
		for rem: PackedVector2Array in merge_queue:
			next_outers.append(rem)
		next_outers.append(pending)
		outers = next_outers

	var combined: Array[PackedVector2Array] = []
	combined.append_array(outers)
	combined.append_array(holes)
	return combined


static func _make_capsule(a: Vector2, b: Vector2, r: float, end_segs: int = 10) -> PackedVector2Array:
	var ab := b - a
	var l := ab.length()
	if l < 0.01:
		return _make_circle(a, r, end_segs * 2)
	var dir := ab / l
	var perp := Vector2(-dir.y, dir.x)
	var base_ang := atan2(perp.y, perp.x)
	var pts := PackedVector2Array()
	# Semicircle around b (from +perp through +dir to -perp -> CCW order)
	for i: int in range(end_segs + 1):
		var ang := base_ang - PI * (float(i) / float(end_segs))
		pts.append(b + Vector2(cos(ang), sin(ang)) * r)
	# Semicircle around a (from -perp through -dir to +perp -> CCW order)
	for i: int in range(end_segs + 1):
		var ang := base_ang - PI - PI * (float(i) / float(end_segs))
		pts.append(a + Vector2(cos(ang), sin(ang)) * r)
	# Ensure CCW orientation (positive signed area in standard math; check Godot's is_polygon_clockwise)
	if _poly_is_hole(pts):
		pts.reverse()
	return pts


static func _make_circle(c: Vector2, r: float, segs: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i: int in range(segs):
		var ang := (float(i) / float(segs)) * TAU
		pts.append(c + Vector2(cos(ang), sin(ang)) * r)
	if _poly_is_hole(pts):
		pts.reverse()
	return pts


static func _rect_to_poly(r: Rect2) -> PackedVector2Array:
	var pts := PackedVector2Array([
		Vector2(r.position.x, r.position.y),
		Vector2(r.end.x, r.position.y),
		Vector2(r.end.x, r.end.y),
		Vector2(r.position.x, r.end.y),
	])
	if _poly_is_hole(pts):
		pts.reverse()
	return pts


static func _poly_is_hole(poly: PackedVector2Array) -> bool:
	return Geometry2D.is_polygon_clockwise(poly)


static func _signed_area(poly: PackedVector2Array) -> float:
	var area := 0.0
	var n := poly.size()
	for i: int in range(n):
		var a := poly[i]
		var b := poly[(i + 1) % n]
		area += (a.x * b.y - b.x * a.y)
	return area * 0.5


static func _poly_bounds(poly: PackedVector2Array) -> Rect2:
	if poly.is_empty():
		return Rect2()
	var mn := poly[0]
	var mx := poly[0]
	for p: Vector2 in poly:
		mn.x = minf(mn.x, p.x)
		mn.y = minf(mn.y, p.y)
		mx.x = maxf(mx.x, p.x)
		mx.y = maxf(mx.y, p.y)
	return Rect2(mn, mx - mn)
