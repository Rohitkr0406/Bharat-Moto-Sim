class_name MiniMapWidget
extends PanelContainer

## Sleek matte-charcoal 2D vector minimap + tap-to-expand full Patna map overlay.
## Displays the real PatnaRoadGraph interconnected network, parks (Subhash Park,
## Samaddar Park, Shahi Qabrastan), JP Golambar roundabout, dead-end palta-galis,
## live player heading chevron, and current street name readout.

signal landmark_warp_requested(node_id: String, world_pos: Vector3)

const COL_BG := Color(0.055, 0.063, 0.078, 0.86)
const COL_HAIRLINE := Color("#34486b")
const COL_SAFFRON := Color("#45f5d2")
const COL_WHITE := Color(0.973, 0.980, 0.988, 1.0)
const COL_MUTED := Color("#acbcda")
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
	_font_bold = load("res://assets/fonts/race-BarlowCondensed-ExtraBoldItalic.ttf") as Font if ResourceLoader.exists("res://assets/fonts/race-BarlowCondensed-ExtraBoldItalic.ttf") else ThemeDB.fallback_font
	_font_semi = load("res://assets/fonts/race-Barlow-SemiBold.ttf") as Font if ResourceLoader.exists("res://assets/fonts/race-Barlow-SemiBold.ttf") else _font_bold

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


func _street_map() -> StreetMap:
	return MarineDriveRoadGraph.streets if map_mode == "marine_drive" else PatnaRoadGraph.streets


func _draw_minimap() -> void:
	_street_map().paint(_mini_canvas, bike_body, map_origin, false, _font_bold, _font_semi)


func _get_full_map_xform(sz: Vector2) -> Dictionary:
	return _street_map().full_transform(sz)


func _draw_full_map() -> void:
	_street_map().paint(_full_canvas, bike_body, map_origin, true, _font_bold, _font_semi)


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
