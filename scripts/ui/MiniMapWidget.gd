class_name MiniMapWidget
extends PanelContainer

## Sleek matte-charcoal 2D vector minimap + tap-to-expand full Patna map overlay.
## Displays the real PatnaRoadGraph interconnected network, parks (Subhash Park,
## Samaddar Park, Shahi Qabrastan), JP Golambar roundabout, dead-end palta-galis,
## live player heading chevron, and current street name readout.

signal landmark_warp_requested(node_id: String, world_pos: Vector3)

const COL_BG := Color(0.055, 0.063, 0.078, 0.86)
const COL_HAIRLINE := Color(0.173, 0.196, 0.231, 1.0)
const COL_SAFFRON := Color(0.961, 0.620, 0.043, 1.0)
const COL_WHITE := Color(0.973, 0.980, 0.988, 1.0)
const COL_MUTED := Color(0.580, 0.639, 0.722, 1.0)
const COL_PARK := Color(0.17, 0.44, 0.20, 0.85)
const COL_ARTERIAL := Color(0.76, 0.78, 0.82, 0.95)
const COL_MARKET := Color(0.62, 0.65, 0.70, 0.92)
const COL_GALI := Color(0.96, 0.68, 0.22, 0.88)
const COL_DEAD := Color(0.94, 0.30, 0.26, 0.90)

var bike_body: MotorcycleBody = null
var map_origin: Vector3 = Vector3.ZERO
var map_mode: String = "patna" # "patna" | "marine_drive"
var map_active: bool = false
var allow_warp: bool = false

var _font_bold: Font
var _font_semi: Font
var _mini_canvas: Control
var _street_lbl: Label
var _expand_btn: Button
var _full_overlay: Control
var _full_canvas: Control
var _full_title_lbl: Label
var _last_street: String = "Daldali Rd"


func _ready() -> void:
	_font_bold = load("res://assets/fonts/ChakraPetch-Bold.ttf") as Font if ResourceLoader.exists("res://assets/fonts/ChakraPetch-Bold.ttf") else ThemeDB.fallback_font
	_font_semi = load("res://assets/fonts/ChakraPetch-SemiBold.ttf") as Font if ResourceLoader.exists("res://assets/fonts/ChakraPetch-SemiBold.ttf") else _font_bold

	custom_minimum_size = Vector2(168, 126)
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_BG
	sb.border_color = COL_HAIRLINE
	sb.set_border_width_all(1)
	sb.border_width_top = 2
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	add_theme_stylebox_override("panel", sb)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	add_child(v)

	_mini_canvas = Control.new()
	_mini_canvas.custom_minimum_size = Vector2(158, 92)
	_mini_canvas.clip_contents = true
	_mini_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mini_canvas.draw.connect(_draw_minimap)
	v.add_child(_mini_canvas)

	_street_lbl = Label.new()
	_street_lbl.text = "Daldali Rd"
	_street_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_street_lbl.clip_text = true
	_street_lbl.add_theme_font_override("font", _font_bold)
	_street_lbl.add_theme_font_size_override("font_size", 12)
	_street_lbl.add_theme_color_override("font_color", COL_SAFFRON)
	_street_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_street_lbl)

	# Transparent hit-button to open full-screen map
	_expand_btn = Button.new()
	_expand_btn.set_anchors_preset(Control.PRESET_FULL_RECT)
	_expand_btn.flat = true
	_expand_btn.focus_mode = Control.FOCUS_NONE
	_expand_btn.pressed.connect(func(): set_full_map_visible(true))
	add_child(_expand_btn)

	_build_full_overlay()


func _build_full_overlay() -> void:
	_full_overlay = Control.new()
	_full_overlay.name = "FullPatnaMapOverlay"
	_full_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_full_overlay.visible = false
	_full_overlay.z_index = 40

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.04, 0.06, 0.88)
	_full_overlay.add_child(dim)

	var frame := PanelContainer.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = 36
	frame.offset_right = -36
	frame.offset_top = 64
	frame.offset_bottom = -24
	var fsb := StyleBoxFlat.new()
	fsb.bg_color = Color(0.071, 0.078, 0.094, 0.98)
	fsb.border_color = COL_SAFFRON
	fsb.border_width_top = 4
	fsb.border_width_left = 1
	fsb.border_width_right = 1
	fsb.border_width_bottom = 1
	fsb.set_corner_radius_all(4)
	fsb.content_margin_left = 14
	fsb.content_margin_right = 14
	fsb.content_margin_top = 12
	fsb.content_margin_bottom = 12
	frame.add_theme_stylebox_override("panel", fsb)
	_full_overlay.add_child(frame)

	var fv := VBoxContainer.new()
	fv.add_theme_constant_override("separation", 8)
	frame.add_child(fv)

	var hdr := HBoxContainer.new()
	fv.add_child(hdr)
	_full_title_lbl = Label.new()
	_full_title_lbl.text = "PATNA KADAMKUAN / DALDALI ROAD MAP"
	_full_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_full_title_lbl.add_theme_font_override("font", _font_bold)
	_full_title_lbl.add_theme_font_size_override("font_size", 22)
	_full_title_lbl.add_theme_color_override("font_color", COL_WHITE)
	hdr.add_child(_full_title_lbl)

	var legend := Label.new()
	legend.text = "■ Arterial  ■ Market  ■ Narrow Gali  ■ Dead-End  ■ Park"
	legend.add_theme_font_override("font", _font_semi)
	legend.add_theme_font_size_override("font_size", 13)
	legend.add_theme_color_override("font_color", COL_MUTED)
	hdr.add_child(legend)

	var close_btn := Button.new()
	close_btn.text = "CLOSE"
	close_btn.custom_minimum_size = Vector2(96, 36)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_override("font", _font_bold)
	close_btn.add_theme_font_size_override("font_size", 14)
	var csb := StyleBoxFlat.new()
	csb.bg_color = COL_SAFFRON
	csb.set_corner_radius_all(3)
	close_btn.add_theme_stylebox_override("normal", csb)
	close_btn.add_theme_color_override("font_color", Color(0.06, 0.07, 0.09))
	close_btn.pressed.connect(func(): set_full_map_visible(false))
	hdr.add_child(close_btn)

	_full_canvas = Control.new()
	_full_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_full_canvas.draw.connect(_draw_full_map)
	_full_canvas.gui_input.connect(_on_full_map_input)
	fv.add_child(_full_canvas)

	var parent_hud := get_parent()
	if parent_hud != null:
		parent_hud.add_child.call_deferred(_full_overlay)
	else:
		call_deferred("_attach_overlay_to_parent")


func _attach_overlay_to_parent() -> void:
	if _full_overlay != null and _full_overlay.get_parent() == null and get_parent() != null:
		get_parent().add_child(_full_overlay)


func set_map_context(p_origin: Vector3, p_active: bool, p_allow_warp: bool = false, p_mode: String = "patna") -> void:
	map_origin = p_origin
	map_mode = p_mode
	map_active = p_active
	allow_warp = p_allow_warp
	visible = p_active
	if _full_title_lbl != null:
		_full_title_lbl.text = "MARINE DRIVE · JP SETU · ATAL PATH" if map_mode == "marine_drive" else "PATNA KADAMKUAN / DALDALI ROAD MAP"
	if not p_active and _full_overlay != null:
		_full_overlay.visible = false


func set_full_map_visible(show_flag: bool) -> void:
	if _full_overlay != null:
		_full_overlay.visible = show_flag
		if show_flag and _full_canvas != null:
			_full_canvas.queue_redraw()


func _process(_delta: float) -> void:
	if not map_active or bike_body == null:
		return
	var rel_xz := Vector2(bike_body.global_position.x - map_origin.x, bike_body.global_position.z - map_origin.z)
	var info := MarineDriveRoadGraph.get_nearest_edge_info(rel_xz) if map_mode == "marine_drive" else PatnaRoadGraph.get_nearest_edge_info(rel_xz)
	var st_name: String = str(info.get("street_name", "Marine Drive" if map_mode == "marine_drive" else "Daldali Rd"))
	if st_name != _last_street:
		_last_street = st_name
		_street_lbl.text = st_name
	_mini_canvas.queue_redraw()
	if _full_overlay != null and _full_overlay.visible:
		_full_canvas.queue_redraw()


func _draw_minimap() -> void:
	var sz := _mini_canvas.size
	if sz.x < 10.0 or sz.y < 10.0:
		return
	_mini_canvas.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.08, 0.09, 0.11, 0.92), true)
	if bike_body == null:
		return
	var rel_xz := Vector2(bike_body.global_position.x - map_origin.x, bike_body.global_position.z - map_origin.z)
	var center := sz * 0.5

	if map_mode == "marine_drive":
		var md_sc := 0.18 # wide expressway zoom (~880m x 510m)
		# Ganga water north band
		var gy := center.y + (-10.0 - rel_xz.y) * md_sc
		_mini_canvas.draw_rect(Rect2(0.0, 0.0, sz.x, clampf(gy, 0.0, sz.y)), Color(0.08, 0.30, 0.34, 0.85), true)
		for e: Dictionary in MarineDriveRoadGraph.EDGES:
			var p0: Vector2 = center + (MarineDriveRoadGraph.get_node_pos(str(e["from"])) - rel_xz) * md_sc
			var p1: Vector2 = center + (MarineDriveRoadGraph.get_node_pos(str(e["to"])) - rel_xz) * md_sc
			_mini_canvas.draw_line(p0, p1, _md_edge_color(e), clampf(float(e["width"]) * 0.18, 1.8, 4.2))
		var dr := center + (MarineDriveRoadGraph.get_node_pos("digha_rotary") - rel_xz) * md_sc
		_mini_canvas.draw_circle(dr, 5.5, COL_PARK)
		_mini_canvas.draw_arc(dr, 7.0, 0.0, TAU, 16, COL_ARTERIAL, 1.8)
	else:
		var view_scale := 0.55 # ~285m wide x 167m tall zoom window around the bike!
		for pk: Dictionary in PatnaRoadGraph.PARKS:
			var pc: Vector2 = center + ((pk["center"] as Vector2) - rel_xz) * view_scale
			var ps: Vector2 = (pk["size"] as Vector2) * view_scale
			_mini_canvas.draw_rect(Rect2(pc - ps * 0.5, ps), COL_PARK, true)
		for e: Dictionary in PatnaRoadGraph.EDGES:
			var p0: Vector2 = center + (PatnaRoadGraph.get_node_pos(str(e["from"])) - rel_xz) * view_scale
			var p1: Vector2 = center + (PatnaRoadGraph.get_node_pos(str(e["to"])) - rel_xz) * view_scale
			var col := _edge_color(e)
			var lw := clampf(float(e["width"]) * 0.42, 1.8, 5.2)
			_mini_canvas.draw_line(p0, p1, col, lw)
		var jpg := center + (PatnaRoadGraph.get_node_pos("jp_golambar") - rel_xz) * view_scale
		_mini_canvas.draw_arc(jpg, 12.0, 0.0, TAU, 16, COL_ARTERIAL, 2.2)

	# Bike heading arrow at center
	var fwd := -bike_body.global_transform.basis.z
	var heading := atan2(fwd.z, fwd.x)
	var dir := Vector2(cos(heading), sin(heading))
	var right := Vector2(-dir.y, dir.x)
	var tri := PackedVector2Array([
		center + dir * 7.0,
		center - dir * 5.0 + right * 4.5,
		center - dir * 5.0 - right * 4.5,
	])
	_mini_canvas.draw_colored_polygon(tri, COL_WHITE)
	_mini_canvas.draw_circle(center, 2.0, COL_SAFFRON)


func _get_full_map_xform(sz: Vector2) -> Dictionary:
	var min_x: float = -480.0 if map_mode == "marine_drive" else -485.0
	var max_x: float = 2020.0 if map_mode == "marine_drive" else 460.0
	var min_z: float = -610.0 if map_mode == "marine_drive" else -290.0
	var max_z: float = 1280.0 if map_mode == "marine_drive" else 285.0
	var sx: float = (sz.x - 48.0) / (max_x - min_x)
	var sy: float = (sz.y - 48.0) / (max_z - min_z)
	var sc: float = minf(sx, sy)
	var ox: float = (sz.x - (max_x - min_x) * sc) * 0.5 - min_x * sc
	var oy: float = (sz.y - (max_z - min_z) * sc) * 0.5 - min_z * sc
	return {"scale": sc, "offset": Vector2(ox, oy)}


func _draw_full_map() -> void:
	var sz := _full_canvas.size
	if sz.x < 40.0 or sz.y < 40.0:
		return
	_full_canvas.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.06, 0.07, 0.09, 1.0), true)
	var xf := _get_full_map_xform(sz)
	var sc: float = float(xf["scale"])
	var off: Vector2 = xf["offset"]

	if map_mode == "marine_drive":
		# Ganga north river strip & wetland green band
		var river_bot: float = off.y + 80.0 * sc
		_full_canvas.draw_rect(Rect2(0.0, 0.0, sz.x, clampf(river_bot, 0.0, sz.y)), Color(0.08, 0.30, 0.34, 0.72), true)
		_full_canvas.draw_string(_font_bold, Vector2(sz.x * 0.52, maxf(24.0, river_bot - 18.0)), "GANGA RIVER", HORIZONTAL_ALIGNMENT_CENTER, 160, 14, Color(0.76, 0.92, 0.94))
		for e: Dictionary in MarineDriveRoadGraph.EDGES:
			var p0: Vector2 = off + MarineDriveRoadGraph.get_node_pos(str(e["from"])) * sc
			var p1: Vector2 = off + MarineDriveRoadGraph.get_node_pos(str(e["to"])) * sc
			_full_canvas.draw_line(p0, p1, _md_edge_color(e), clampf(float(e["width"]) * 0.32, 2.2, 7.5))
		for nid: String in MarineDriveRoadGraph.NODES.keys():
			var nd: Dictionary = MarineDriveRoadGraph.NODES[nid]
			var np: Vector2 = off + (nd["pos"] as Vector2) * sc
			var k := str(nd.get("kind", ""))
			if k == "roundabout" or k == "loop":
				_full_canvas.draw_circle(np, 6.0, COL_PARK)
				_full_canvas.draw_arc(np, float(nd.get("radius", 22.0)) * sc + 3.0, 0.0, TAU, 24, COL_ARTERIAL, 2.5)
			elif k == "uturn":
				_full_canvas.draw_circle(np, 4.5, COL_SAFFRON)
		for lb: Dictionary in MarineDriveRoadGraph.LANDMARK_BOARDS:
			var lp: Vector2 = off + MarineDriveRoadGraph.get_node_pos(str(lb["node"])) * sc
			_full_canvas.draw_string(_font_bold, lp + Vector2(-72, -10), str(lb["title"]), HORIZONTAL_ALIGNMENT_CENTER, 144, 12, COL_WHITE)
	else:
		# Parks
		for pk: Dictionary in PatnaRoadGraph.PARKS:
			var pc: Vector2 = off + (pk["center"] as Vector2) * sc
			var ps: Vector2 = (pk["size"] as Vector2) * sc
			_full_canvas.draw_rect(Rect2(pc - ps * 0.5, ps), COL_PARK, true)
			_full_canvas.draw_string(_font_semi, pc + Vector2(-64, 4), str(pk["name"]), HORIZONTAL_ALIGNMENT_CENTER, 128, 12, Color(0.90, 0.98, 0.90))
		for e: Dictionary in PatnaRoadGraph.EDGES:
			var p0: Vector2 = off + PatnaRoadGraph.get_node_pos(str(e["from"])) * sc
			var p1: Vector2 = off + PatnaRoadGraph.get_node_pos(str(e["to"])) * sc
			var lw := clampf(float(e["width"]) * 0.65, 2.2, 8.5)
			_full_canvas.draw_line(p0, p1, _edge_color(e), lw)
		for nid: String in PatnaRoadGraph.NODES.keys():
			var nd: Dictionary = PatnaRoadGraph.NODES[nid]
			var np: Vector2 = off + (nd["pos"] as Vector2) * sc
			var kind := str(nd.get("kind", ""))
			if kind == "dead_end":
				_full_canvas.draw_circle(np, 4.5, COL_DEAD)
			elif kind == "roundabout":
				_full_canvas.draw_arc(np, float(nd.get("radius", 22.0)) * sc, 0.0, TAU, 24, COL_ARTERIAL, 4.0)
		for lb: Dictionary in PatnaRoadGraph.LANDMARK_BOARDS:
			var lp: Vector2 = off + PatnaRoadGraph.get_node_pos(str(lb["node"])) * sc
			_full_canvas.draw_circle(lp, 5.0, COL_SAFFRON)
			_full_canvas.draw_string(_font_bold, lp + Vector2(-56, -9), str(lb["title"]), HORIZONTAL_ALIGNMENT_CENTER, 112, 13, COL_WHITE)

	# Player position & heading
	if bike_body != null:
		var rel_xz := Vector2(bike_body.global_position.x - map_origin.x, bike_body.global_position.z - map_origin.z)
		var bp := off + rel_xz * sc
		var fwd := -bike_body.global_transform.basis.z
		var heading := atan2(fwd.z, fwd.x)
		var dir := Vector2(cos(heading), sin(heading))
		var right := Vector2(-dir.y, dir.x)
		var tri := PackedVector2Array([
			bp + dir * 12.0,
			bp - dir * 8.0 + right * 7.5,
			bp - dir * 8.0 - right * 7.5,
		])
		_full_canvas.draw_colored_polygon(tri, COL_WHITE)
		_full_canvas.draw_circle(bp, 3.0, COL_SAFFRON)


func _on_full_map_input(event: InputEvent) -> void:
	if not allow_warp:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var sz := _full_canvas.size
		var xf := _get_full_map_xform(sz)
		var sc: float = float(xf["scale"])
		var off: Vector2 = xf["offset"]
		var world_xz: Vector2 = (event.position - off) / maxf(sc, 0.001)
		if map_mode == "marine_drive":
			var nid := MarineDriveRoadGraph.get_nearest_node_id(world_xz)
			var np3 := MarineDriveRoadGraph.get_node_pos3(nid)
			landmark_warp_requested.emit(nid, map_origin + np3 + Vector3(0.0, 0.35, 0.0))
		else:
			var nid := PatnaRoadGraph.get_nearest_node_id(world_xz)
			var np := PatnaRoadGraph.get_node_pos(nid)
			landmark_warp_requested.emit(nid, map_origin + Vector3(np.x, 0.35, np.y))
		set_full_map_visible(false)


func _md_edge_color(e: Dictionary) -> Color:
	var t := str(e.get("tier", ""))
	match t:
		MarineDriveRoadGraph.TIER_BRIDGE:
			return Color(0.76, 0.80, 0.86, 0.96)
		MarineDriveRoadGraph.TIER_VIADUCT:
			return Color(0.24, 0.72, 0.84, 0.96)
		MarineDriveRoadGraph.TIER_ATAL_MAIN, MarineDriveRoadGraph.TIER_ATAL_FLYOVER:
			return COL_SAFFRON
		MarineDriveRoadGraph.TIER_SERVICE:
			return Color(0.60, 0.64, 0.70, 0.85)
		_:
			return COL_ARTERIAL


func _edge_color(e: Dictionary) -> Color:
	if bool(e.get("dead_end", false)):
		return COL_DEAD
	var tier := str(e.get("tier", ""))
	if tier == PatnaRoadGraph.TIER_ARTERIAL:
		return COL_ARTERIAL
	elif tier == PatnaRoadGraph.TIER_MARKET:
		return COL_MARKET
	return COL_GALI
