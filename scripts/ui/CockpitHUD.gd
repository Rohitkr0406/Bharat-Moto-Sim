class_name CockpitHUD
extends CanvasLayer

## Full mobile motorcycle HUD with Motorsport / PUBG Mobile tactical ergonomics:
## - Floating MotoGP translucent telemetry ribbon (44px speed, 38px saffron gear,
##   segmented 0-9k horizontal RPM bar, 13px 1·N·2·3·4·5 gear ladder, turn & warning icons)
## - Calm matte charcoal circular/pill icon pads (zero idle neon halos, crisp #F59E0B active rim)
## - Custom _draw() vertical racing telemetry bars for Clutch (with 30%-65% Biting-Point
##   marker & live needle), Throttle, and Front Brake (zero clunky white VSlider balls)
## - Collapsible Pre-Ride Pill (Stand/Key/Run/Start) that tucks cleanly while riding
## - Free Roam district badge + quick Zone Warp drawer
## - ChakraPetch typography (>= 12-13px micro-labels, 15px+ banners/pills).

signal open_settings_requested()
signal exit_to_menu_requested()
signal camera_toggle_requested()
signal shoulder_check_changed(dir: int)
signal mode_changed(new_mode: int)
signal zone_warp_requested(zone_id: String)

const ICON_BASE_DIR := "res://assets/textures/icons/"
const FONT_BOLD: Font = preload("res://assets/fonts/ChakraPetch-Bold.ttf")
const FONT_SEMI: Font = preload("res://assets/fonts/ChakraPetch-SemiBold.ttf")
const FONT_MED: Font = preload("res://assets/fonts/ChakraPetch-Medium.ttf")

const COL_RIBBON_BG := Color(0.055, 0.063, 0.078, 0.72)  # rgba(14,16,20,0.72)
const COL_MATTE_BG := Color(0.075, 0.082, 0.102, 0.90)   # #13151A 90%
const COL_PAD_BG := Color(0.059, 0.067, 0.082, 0.58)     # rgba(15,17,21,0.58)
const COL_PAD_RIM := Color(1.0, 1.0, 1.0, 0.22)          # #FFFFFF38
const COL_HAIRLINE := Color(0.173, 0.196, 0.231, 0.90)   # #2C323B
const COL_SAFFRON := Color(0.961, 0.620, 0.043, 1.0)     # #F59E0B
const COL_TEXT := Color(0.973, 0.980, 0.988, 1.0)        # #F8FAFC
const COL_MUTED := Color(0.620, 0.667, 0.737, 1.0)
const COL_GREEN := Color(0.133, 0.773, 0.369, 1.0)       # #22C55E
const COL_RED := Color(0.937, 0.267, 0.267, 1.0)         # #EF4444
const COL_BLUE := Color(0.231, 0.510, 0.965, 1.0)        # #3B82F6

@export var bike_body: MotorcycleBody
@export var input_ctrl: InputController

var customizer: HUDCustomizer = HUDCustomizer.new()
var widgets: Dictionary = {} # widget_id -> Control
var edit_mode: bool = false
var selected_widget_id: String = ""
var _dragging_widget_id: String = ""
var _drag_offset: Vector2 = Vector2.ZERO
var _widget_styles: Dictionary = {} # widget_id -> StyleBoxFlat
var _icon_cache: Dictionary = {} # icon_name -> Texture2D

# Top-center floating MotoGP telemetry ribbon
var _dash_panel: Control
var _dash_canvas: Control
var _dash_rpm: float = 0.0
var _dash_max_rpm: float = 9200.0
var _dash_stall_rpm: float = 820.0
var _dash_stall_risk: float = 0.0
var _dash_speed_kmh: float = 0.0
var _dash_gear_label: String = "N"
var _dash_gear_num: int = 0
var _dash_engine_running: bool = false
var _dash_ignition_on: bool = false
var _dash_kill_run: bool = true
var _dash_stand_down: bool = true
var _dash_in_bite: bool = false
var _dash_ind_left: bool = false
var _dash_ind_right: bool = false
var _dash_high_beam: bool = false
var _dash_mode_short: String = "TILT"

# Coach toast, Lesson chip, Free Roam Zone Warp, FPS overlay
var _coach_panel: PanelContainer
var _coach_lbl: Label
var _coach_timer: float = 0.0

var _lesson_banner: PanelContainer
var _lesson_tag_lbl: Label
var _lesson_title_lbl: Label
var _lesson_objective_lbl: Label
var _free_roam_active: bool = false
var _free_roam_zone_id: String = "CityArterial"
var _zone_warp_btn: Button
var _zone_warp_drawer: PanelContainer
var _zone_warp_buttons: Dictionary = {} # zone_id -> Button
var _minimap: MiniMapWidget

var _fps_panel: PanelContainer
var _fps_lbl: Label
var fps_overlay_enabled: bool = false

# Interactive control references (sliders backed by invisible VSliders + custom _draw() telemetry bars)
var _clutch_slider: VSlider
var _clutch_bar_canvas: Control
var _clutch_zone_lbl: Label
var _clutch_pull_btn: Button
var _clutch_release_val: float = 0.0
var _clutch_free_end: float = 0.30
var _clutch_bite_end: float = 0.65
var _clutch_in_gear_bite: bool = false

var _throttle_slider: VSlider
var _throttle_bar_canvas: Control
var _fbrake_slider: VSlider
var _fbrake_bar_canvas: Control

var _g_up_btn: Button
var _g_dn_btn: Button
var _gear_ladder_labels: Dictionary = {} # gear_int -> Label
var _btn_steer_l: Button
var _btn_steer_r: Button
var _rbrk_btn: Button
var _horn_btn: Button
var _rev_walk_btn: Button
var _recenter_btn: Button
var _recenter_feedback_timer: float = 0.0

# Status telltales & collapsible Pre-Ride Pill
var _ind_l_btn: Button
var _pass_btn: Button
var _ind_r_btn: Button
var _ign_btn: Button
var _kill_btn: Button
var _stand_btn: Button
var _start_btn: Button
var _preride_toggle_btn: Button
var _preride_buttons_box: HBoxContainer
var _preride_collapsed: bool = false
var _preride_manual_override: int = 0 # 0=auto, 1=force expanded, -1=force tucked
var _preride_collapse_timer: float = 0.0
var _preride_expand_timer: float = 0.0
var _slider_border_cache: Dictionary = {} # slider_id -> Color
var _last_drawn_clutch: float = -1.0
var _last_drawn_clutch_bite: bool = false
var _last_drawn_throttle: float = -1.0
var _last_drawn_fbrake: float = -1.0

var _sc_l_btn: Button
var _cam_btn: Button
var _sc_r_btn: Button
var _cfg_btn: Button

var _kick_panel: PanelContainer
var _kick_unfold_btn: Button
var _kick_track: Control
var _kick_bar: ProgressBar
var _kick_hint: Label
var _kick_drag_start_y: float = 0.0
var _kick_drag_start_ms: int = 0
var _kick_dragging: bool = false
var _kick_touch_index: int = -999

# Editor overlay
var _editor_grid_overlay: Control
var _editor_bar: PanelContainer
var _editor_sel_lbl: Label
var _editor_scale_slider: HSlider
var _editor_opacity_slider: HSlider
var _editor_snap_btn: CheckButton
var _edit_pulse_t: float = 0.0

var _root: Control
var _connected_input_ctrl: InputController
var _cached_chase_cam: Camera3D
var _last_chase_cam_active: bool = false
var _active_slider_touches: Dictionary = {} # touch_index (int) -> slider_id (String)
var _active_hold_touches: Dictionary = {} # touch_index (int) -> hold_action (String)
var _last_shoulder_dir: int = 0
var _emulate_touch_from_mouse: bool = false
var _secondary_tap_buttons: Array[Button] = []
var _btn_glow_cache: Dictionary = {} # int(instance_id) -> bool


func _ready() -> void:
	layer = 10
	_emulate_touch_from_mouse = bool(ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse", false))

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_editor_grid_overlay = Control.new()
	_editor_grid_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_editor_grid_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_editor_grid_overlay.visible = false
	_editor_grid_overlay.draw.connect(_draw_editor_grid)
	_root.add_child(_editor_grid_overlay)

	_build_top_cluster_and_coach()
	_build_widgets()
	_build_editor_bar()

	if bike_body != null:
		bike_body.coach_feedback.connect(_on_coach_feedback)
	_ensure_input_signals()

	for mode: int in [InputController.ControlMode.TILT_GYRO, InputController.ControlMode.DUAL_THUMB, InputController.ControlMode.CLAW_4F]:
		customizer.load_mode(mode)

	get_viewport().size_changed.connect(_apply_current_layout)
	visibility_changed.connect(func():
		if not visible:
			_reset_all_touch_inputs()
	)
	call_deferred("_apply_current_layout")


func _exit_tree() -> void:
	_reset_all_touch_inputs()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_reset_all_touch_inputs()


func _load_icon(icon_name: String) -> Texture2D:
	if _icon_cache.has(icon_name):
		return _icon_cache[icon_name] as Texture2D
	var full: String = ICON_BASE_DIR + icon_name
	var tex: Texture2D = null
	if ResourceLoader.exists(full):
		tex = load(full) as Texture2D
	elif FileAccess.file_exists(full):
		var img := Image.load_from_file(ProjectSettings.globalize_path(full))
		if img != null and not img.is_empty():
			tex = ImageTexture.create_from_image(img)
	_icon_cache[icon_name] = tex
	return tex


func _apply_lbl_font(ctrl: Control, sz: int, col: Color = COL_TEXT, use_bold: bool = false) -> void:
	ctrl.add_theme_font_override("font", FONT_BOLD if use_bold else FONT_SEMI)
	ctrl.add_theme_font_size_override("font_size", maxi(sz, 12))
	ctrl.add_theme_color_override("font_color", col)


func _make_matte_style(bg_col: Color, border_col: Color, radius: int, border_w: int = 1, accent_left: int = -1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_width_left = accent_left if accent_left >= 0 else border_w
	sb.border_width_right = border_w
	sb.border_width_top = border_w
	sb.border_width_bottom = border_w
	sb.border_color = border_col
	sb.set_corner_radius_all(radius)
	sb.shadow_size = 0
	return sb


func _style_tactical_button(btn: Button, is_circle: bool = true, radius_override: int = -1) -> void:
	var rad: int = 999 if is_circle else (radius_override if radius_override >= 0 else 6)
	var norm := _make_matte_style(COL_PAD_BG, COL_PAD_RIM, rad, 2)
	var hov := _make_matte_style(Color(0.09, 0.10, 0.13, 0.72), Color(1.0, 1.0, 1.0, 0.42), rad, 2)
	var prs := _make_matte_style(Color(0.16, 0.13, 0.08, 0.85), COL_SAFFRON, rad, 2)
	var dis := _make_matte_style(Color(0.05, 0.06, 0.08, 0.35), Color(0.30, 0.33, 0.38, 0.25), rad, 1)
	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", prs)
	btn.add_theme_stylebox_override("focus", norm)
	btn.add_theme_stylebox_override("disabled", dis)
	btn.set_meta("is_circle", is_circle)
	btn.set_meta("rad", rad)
	btn.set_meta("norm_style", norm)


func _set_btn_active(btn: Button, active: bool, active_col: Color = COL_SAFFRON) -> void:
	if btn == null:
		return
	var bid: int = btn.get_instance_id()
	var prev: bool = bool(_btn_glow_cache.get(bid, false))
	var prev_col: Color = btn.get_meta("last_active_col", Color.TRANSPARENT) as Color
	if prev == active and (not active or prev_col.is_equal_approx(active_col)):
		return
	_btn_glow_cache[bid] = active
	btn.set_meta("last_active_col", active_col)

	var rad: int = int(btn.get_meta("rad", 999))
	if active:
		var act_sb := _make_matte_style(
			Color(active_col.r * 0.22 + 0.05, active_col.g * 0.22 + 0.05, active_col.b * 0.22 + 0.05, 0.84),
			active_col,
			rad,
			2
		)
		btn.add_theme_stylebox_override("normal", act_sb)
		btn.add_theme_stylebox_override("hover", act_sb)
	else:
		var norm: StyleBoxFlat = btn.get_meta("norm_style", null) as StyleBoxFlat
		if norm != null:
			btn.add_theme_stylebox_override("normal", norm)
			btn.add_theme_stylebox_override("hover", norm)

	var icon_rect := btn.find_child("IconTex", true, false) as TextureRect
	if icon_rect != null:
		icon_rect.modulate = active_col.lightened(0.20) if active else Color(0.95, 0.97, 0.99, 0.92)


func _create_icon_button(icon_name: String, sub_text: String, btn_size: Vector2, is_circle: bool = true, icon_px: float = 34.0) -> Button:
	var btn := Button.new()
	btn.text = ""
	btn.custom_minimum_size = btn_size
	btn.size = btn_size
	_style_tactical_button(btn, is_circle)

	var tex := _load_icon(icon_name)
	if sub_text.is_empty():
		if tex != null:
			var tr := TextureRect.new()
			tr.name = "IconTex"
			tr.texture = tex
			tr.custom_minimum_size = Vector2(icon_px, icon_px)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tr.modulate = Color(0.95, 0.97, 0.99, 0.92)
			tr.set_anchors_preset(Control.PRESET_CENTER)
			tr.offset_left = -icon_px * 0.5
			tr.offset_right = icon_px * 0.5
			tr.offset_top = -icon_px * 0.5
			tr.offset_bottom = icon_px * 0.5
			btn.add_child(tr)
	else:
		# Non-overlapping VBox layout: icon cleanly stacked above >= 12px caption
		var vb := VBoxContainer.new()
		vb.set_anchors_preset(Control.PRESET_FULL_RECT)
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_theme_constant_override("separation", 1)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(vb)

		if tex != null:
			var tr := TextureRect.new()
			tr.name = "IconTex"
			tr.texture = tex
			tr.custom_minimum_size = Vector2(icon_px, icon_px)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tr.modulate = Color(0.95, 0.97, 0.99, 0.92)
			vb.add_child(tr)

		var lbl := Label.new()
		lbl.name = "SubLbl"
		lbl.text = sub_text
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_apply_lbl_font(lbl, 12, COL_TEXT, false)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(lbl)

	return btn


func _create_pill_icon_button(icon_name: String, label_text: String, btn_size: Vector2, font_sz: int = 13) -> Button:
	var btn := Button.new()
	btn.text = ""
	btn.custom_minimum_size = btn_size
	btn.size = btn_size
	_style_tactical_button(btn, false, 6)

	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(h)

	var tex := _load_icon(icon_name)
	if tex != null:
		var tr := TextureRect.new()
		tr.name = "IconTex"
		tr.texture = tex
		tr.custom_minimum_size = Vector2(18, 18)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.modulate = Color(0.95, 0.97, 0.99, 0.92)
		h.add_child(tr)

	var lbl := Label.new()
	lbl.name = "PillLbl"
	lbl.text = label_text
	_apply_lbl_font(lbl, maxi(font_sz, 12), COL_TEXT, false)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(lbl)
	return btn


func _ensure_input_signals() -> void:
	if input_ctrl == _connected_input_ctrl:
		return
	if _connected_input_ctrl != null and is_instance_valid(_connected_input_ctrl):
		if _connected_input_ctrl.has_signal("control_mode_changed") and _connected_input_ctrl.control_mode_changed.is_connected(_on_input_mode_changed):
			_connected_input_ctrl.control_mode_changed.disconnect(_on_input_mode_changed)
		if _connected_input_ctrl.has_signal("tilt_recentered") and _connected_input_ctrl.tilt_recentered.is_connected(_on_tilt_recentered):
			_connected_input_ctrl.tilt_recentered.disconnect(_on_tilt_recentered)
	_connected_input_ctrl = input_ctrl
	if _connected_input_ctrl != null:
		if _connected_input_ctrl.has_signal("control_mode_changed"):
			_connected_input_ctrl.control_mode_changed.connect(_on_input_mode_changed)
		if _connected_input_ctrl.has_signal("tilt_recentered"):
			_connected_input_ctrl.tilt_recentered.connect(_on_tilt_recentered)


func _on_input_mode_changed(new_mode: int, _mode_name: String) -> void:
	_reset_all_touch_inputs()
	_apply_current_layout()
	mode_changed.emit(new_mode)


func _on_tilt_recentered(_zero_roll: float) -> void:
	_recenter_feedback_timer = 0.9
	if _recenter_btn != null:
		var lbl := _recenter_btn.get_node_or_null("PillLbl") as Label
		if lbl != null:
			lbl.text = "ZEROED"
		_set_btn_active(_recenter_btn, true, COL_GREEN)


func set_coach_visible(visible_flag: bool) -> void:
	if _coach_panel != null:
		_coach_panel.visible = visible_flag and _coach_timer > 0.0


func set_lesson_status(title: String, objective: String) -> void:
	var is_fr := title.to_lower().contains("free roam")
	set_free_roam_mode(is_fr, _free_roam_zone_id)
	if _lesson_banner == null:
		return
	_lesson_banner.visible = not title.is_empty()
	if is_fr:
		_lesson_tag_lbl.text = "FREE ROAM"
		_lesson_tag_lbl.add_theme_color_override("font_color", COL_SAFFRON)
		_lesson_title_lbl.text = _format_zone_title(_free_roam_zone_id)
		_lesson_objective_lbl.text = "Open roads • 5 districts"
	else:
		_lesson_tag_lbl.text = "OBJECTIVE"
		_lesson_tag_lbl.add_theme_color_override("font_color", COL_SAFFRON)
		_lesson_title_lbl.text = title
		_lesson_objective_lbl.text = objective


func set_free_roam_mode(enabled: bool, current_zone: String = "CityArterial") -> void:
	_free_roam_active = enabled
	if not current_zone.is_empty():
		_free_roam_zone_id = current_zone
	if _zone_warp_btn != null:
		_zone_warp_btn.visible = enabled
	if _zone_warp_drawer != null and not enabled:
		_zone_warp_drawer.visible = false


func set_fps_overlay_visible(visible_flag: bool) -> void:
	fps_overlay_enabled = visible_flag
	if _fps_panel != null:
		_fps_panel.visible = visible_flag


func _format_zone_title(zone_id: String) -> String:
	for z: Dictionary in LessonManager.FREE_ROAM_ZONES:
		if str(z.get("id", "")) == zone_id:
			return str(z.get("title", zone_id))
	return zone_id


func _build_top_cluster_and_coach() -> void:
	# 1. Floating MotoGP-style Translucent Telemetry Ribbon (Top Center)
	_dash_panel = Control.new()
	_dash_panel.custom_minimum_size = Vector2(468, 88)
	_dash_panel.size = Vector2(468, 88)
	_dash_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_dash_panel)

	_dash_canvas = Control.new()
	_dash_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dash_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dash_canvas.draw.connect(_draw_moto_dash)
	_dash_panel.add_child(_dash_canvas)

	# 2. Clean Minimal Top-Left Zone / Objective Chip
	_lesson_banner = PanelContainer.new()
	_lesson_banner.custom_minimum_size = Vector2(246, 52)
	_lesson_banner.visible = false
	_lesson_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lstyle := _make_matte_style(COL_MATTE_BG, COL_SAFFRON, 4, 1, 3)
	lstyle.content_margin_left = 10
	lstyle.content_margin_right = 10
	lstyle.content_margin_top = 6
	lstyle.content_margin_bottom = 6
	_lesson_banner.add_theme_stylebox_override("panel", lstyle)
	_root.add_child(_lesson_banner)

	var l_vbox := VBoxContainer.new()
	l_vbox.add_theme_constant_override("separation", 2)
	l_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lesson_banner.add_child(l_vbox)

	var l_hdr := HBoxContainer.new()
	l_hdr.add_theme_constant_override("separation", 8)
	l_hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l_vbox.add_child(l_hdr)

	_lesson_tag_lbl = Label.new()
	_lesson_tag_lbl.text = "OBJECTIVE"
	_apply_lbl_font(_lesson_tag_lbl, 13, COL_SAFFRON, true)
	l_hdr.add_child(_lesson_tag_lbl)

	_zone_warp_btn = _create_pill_icon_button("free_roam.png", "WARP ▾", Vector2(96, 26), 13)
	_zone_warp_btn.visible = false
	_zone_warp_btn.pressed.connect(_toggle_zone_warp_drawer)
	l_hdr.add_child(_zone_warp_btn)

	_lesson_title_lbl = Label.new()
	_apply_lbl_font(_lesson_title_lbl, 15, COL_TEXT, true)
	l_vbox.add_child(_lesson_title_lbl)

	_lesson_objective_lbl = Label.new()
	_apply_lbl_font(_lesson_objective_lbl, 13, COL_MUTED, false)
	_lesson_objective_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l_vbox.add_child(_lesson_objective_lbl)

	# District Zone Warp Drawer
	_zone_warp_drawer = PanelContainer.new()
	_zone_warp_drawer.visible = false
	_zone_warp_drawer.custom_minimum_size = Vector2(224, 186)
	var zw_sb := _make_matte_style(COL_MATTE_BG, COL_HAIRLINE, 4, 1, 3)
	zw_sb.border_color = COL_SAFFRON
	zw_sb.content_margin_left = 8
	zw_sb.content_margin_right = 8
	zw_sb.content_margin_top = 8
	zw_sb.content_margin_bottom = 8
	_zone_warp_drawer.add_theme_stylebox_override("panel", zw_sb)
	_root.add_child(_zone_warp_drawer)

	var zw_v := VBoxContainer.new()
	zw_v.add_theme_constant_override("separation", 5)
	_zone_warp_drawer.add_child(zw_v)
	for z: Dictionary in LessonManager.FREE_ROAM_ZONES:
		var zid: String = str(z.get("id", ""))
		var ztitle: String = str(z.get("title", zid))
		var zb := _create_pill_icon_button("free_roam.png", ztitle, Vector2(204, 30), 13)
		zb.pressed.connect(_trigger_zone_warp.bind(zid))
		zw_v.add_child(zb)
		_zone_warp_buttons[zid] = zb

	# 2b. Live Patna Kadamkuan / Daldali 2D Vector MiniMap (tap to expand full map)
	_minimap = MiniMapWidget.new()
	_minimap.name = "PatnaMiniMap"
	_minimap.visible = false
	_minimap.landmark_warp_requested.connect(func(_nid: String, wpos: Vector3):
		if bike_body != null and _free_roam_active:
			bike_body.reset_bike(Transform3D(bike_body.global_transform.basis, wpos))
	)
	_root.add_child(_minimap)

	# 3. Optional Live FPS Overlay (Top Right beside dash)
	_fps_panel = PanelContainer.new()
	_fps_panel.custom_minimum_size = Vector2(82, 30)
	_fps_panel.visible = fps_overlay_enabled
	_fps_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fps_panel.add_theme_stylebox_override("panel", _make_matte_style(COL_RIBBON_BG, COL_HAIRLINE, 4, 1))
	_root.add_child(_fps_panel)

	_fps_lbl = Label.new()
	_fps_lbl.text = "60 FPS"
	_fps_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fps_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_apply_lbl_font(_fps_lbl, 13, COL_GREEN, true)
	_fps_panel.add_child(_fps_lbl)

	# 4. Crisp Matte Riding Coach Toast (below Telemetry Ribbon)
	_coach_panel = PanelContainer.new()
	_coach_panel.custom_minimum_size = Vector2(460, 44)
	_coach_panel.visible = false
	_coach_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cstyle := _make_matte_style(COL_MATTE_BG, COL_SAFFRON, 4, 1, 4)
	cstyle.content_margin_left = 12
	cstyle.content_margin_right = 12
	cstyle.content_margin_top = 8
	cstyle.content_margin_bottom = 8
	_coach_panel.add_theme_stylebox_override("panel", cstyle)
	_root.add_child(_coach_panel)

	var c_row := HBoxContainer.new()
	c_row.alignment = BoxContainer.ALIGNMENT_CENTER
	c_row.add_theme_constant_override("separation", 10)
	c_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_coach_panel.add_child(c_row)

	var coach_pill := Label.new()
	coach_pill.text = "COACH"
	_apply_lbl_font(coach_pill, 13, COL_SAFFRON, true)
	c_row.add_child(coach_pill)

	_coach_lbl = Label.new()
	_coach_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_coach_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_coach_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_lbl_font(_coach_lbl, 15, COL_TEXT, false)
	c_row.add_child(_coach_lbl)


func _draw_moto_dash() -> void:
	if _dash_canvas == null:
		return
	var w: float = _dash_canvas.size.x
	var h: float = _dash_canvas.size.y
	if w < 10.0 or h < 10.0:
		return

	# Clean floating MotoGP translucent telemetry ribbon (rgba(14,16,20,0.72), zero neon halo)
	var bg_rect := Rect2(0.0, 0.0, w, h)
	_dash_canvas.draw_rect(bg_rect, COL_RIBBON_BG, true)
	_dash_canvas.draw_rect(bg_rect, COL_HAIRLINE, false, 1.0)
	# Subtle 2px saffron motorsport top stripe over center telemetry
	_dash_canvas.draw_rect(Rect2(0.0, 0.0, w, 2.0), Color(COL_SAFFRON.r, COL_SAFFRON.g, COL_SAFFRON.b, 0.75), true)

	# Left flank: Turn L chevron + High-Beam icon
	var l_col := COL_SAFFRON if _dash_ind_left else Color(0.42, 0.46, 0.54, 0.28)
	var l_arrow := PackedVector2Array([Vector2(14.0, 32.0), Vector2(28.0, 22.0), Vector2(28.0, 28.0), Vector2(38.0, 28.0), Vector2(38.0, 36.0), Vector2(28.0, 36.0), Vector2(28.0, 42.0)])
	_dash_canvas.draw_colored_polygon(l_arrow, l_col)
	var hb_tex := _load_icon("headlight.png")
	if hb_tex != null:
		var hb_col := COL_BLUE if _dash_high_beam else Color(0.42, 0.46, 0.54, 0.28)
		_dash_canvas.draw_texture_rect(hb_tex, Rect2(16.0, 52.0, 22.0, 22.0), false, hb_col)

	# Large 44px Digital Speed Readout + 13px KM/H + Mode tag
	var spd_str := "%d" % int(roundf(_dash_speed_kmh))
	_dash_canvas.draw_string(FONT_BOLD, Vector2(46.0, 52.0), spd_str, HORIZONTAL_ALIGNMENT_RIGHT, 96.0, 44, COL_TEXT)
	_dash_canvas.draw_string(FONT_SEMI, Vector2(46.0, 74.0), "%s · KM/H" % _dash_mode_short, HORIZONTAL_ALIGNMENT_RIGHT, 96.0, 13, COL_MUTED)

	# Vertical hairline separator
	_dash_canvas.draw_line(Vector2(154.0, 12.0), Vector2(154.0, h - 12.0), COL_HAIRLINE, 1.0)

	# 38px Saffron Gear Display Box
	var gear_rect := Rect2(164.0, 14.0, 50.0, 52.0)
	var gear_col := COL_GREEN if _dash_gear_num == 0 else COL_SAFFRON
	_dash_canvas.draw_rect(gear_rect, Color(0.05, 0.06, 0.08, 0.85), true)
	_dash_canvas.draw_rect(gear_rect, Color(gear_col.r, gear_col.g, gear_col.b, 0.72), false, 1.5)
	_dash_canvas.draw_string(FONT_BOLD, Vector2(gear_rect.position.x, 54.0), _dash_gear_label, HORIZONTAL_ALIGNMENT_CENTER, gear_rect.size.x, 38, gear_col)

	var status_txt := "GEAR"
	var status_col := COL_MUTED
	if not _dash_engine_running:
		status_txt = "OFF" if _dash_ignition_on else "KEY"
		status_col = COL_RED
	elif _dash_in_bite and _dash_gear_num != 0:
		status_txt = "BITE"
		status_col = COL_GREEN
	elif _dash_stall_risk > 0.45:
		status_txt = "STALL"
		status_col = COL_RED
	_dash_canvas.draw_string(FONT_SEMI, Vector2(gear_rect.position.x, 81.0), status_txt, HORIZONTAL_ALIGNMENT_CENTER, gear_rect.size.x, 12, status_col)

	# Segmented Horizontal RPM Bar (0-9k across 18 segments)
	var rpm_x0: float = 226.0
	var rpm_w: float = 186.0
	var seg_count: int = 18
	var seg_gap: float = 2.5
	var seg_w: float = (rpm_w - seg_gap * float(seg_count - 1)) / float(seg_count)
	var rpm_frac: float = clampf(_dash_rpm / maxf(_dash_max_rpm, 1.0), 0.0, 1.0)
	var lit_count: int = int(ceilf(rpm_frac * float(seg_count))) if (_dash_engine_running and _dash_rpm > 50.0) else 0

	for si: int in range(seg_count):
		var sx: float = rpm_x0 + float(si) * (seg_w + seg_gap)
		var sf: float = float(si + 1) / float(seg_count)
		var seg_h: float = 16.0 if si < 14 else 19.0
		var sy: float = 34.0 - seg_h
		var seg_col := Color(0.13, 0.15, 0.19, 0.90)
		if si < lit_count:
			if _dash_stall_risk > 0.45 or _dash_rpm < _dash_stall_rpm + 220.0:
				seg_col = COL_RED
			elif sf >= 0.82:
				seg_col = COL_RED
			elif sf >= 0.56:
				seg_col = COL_SAFFRON
			else:
				seg_col = Color(0.88, 0.92, 0.96, 1.0)
		_dash_canvas.draw_rect(Rect2(sx, sy, seg_w, seg_h), seg_col, true)

	# Scale numbers (0  3  6  9k) in 12px
	_dash_canvas.draw_string(FONT_SEMI, Vector2(rpm_x0, 48.0), "0", HORIZONTAL_ALIGNMENT_LEFT, 24.0, 12, COL_MUTED)
	_dash_canvas.draw_string(FONT_SEMI, Vector2(rpm_x0 + rpm_w * 0.31, 48.0), "3", HORIZONTAL_ALIGNMENT_CENTER, 20.0, 12, COL_MUTED)
	_dash_canvas.draw_string(FONT_SEMI, Vector2(rpm_x0 + rpm_w * 0.64, 48.0), "6", HORIZONTAL_ALIGNMENT_CENTER, 20.0, 12, COL_MUTED)
	_dash_canvas.draw_string(FONT_SEMI, Vector2(rpm_x0 + rpm_w - 22.0, 48.0), "9k", HORIZONTAL_ALIGNMENT_RIGHT, 22.0, 12, COL_RED)

	# Crisp 13px readable 1 · N · 2 · 3 · 4 · 5 gear ladder
	var ladder_gears: Array[int] = [1, 0, 2, 3, 4, 5]
	var ladder_labels: Array[String] = ["1", "N", "2", "3", "4", "5"]
	var cell_w: float = rpm_w / 6.0
	for gi: int in range(6):
		var gx: float = rpm_x0 + float(gi) * cell_w
		var is_cur: bool = (ladder_gears[gi] == _dash_gear_num)
		var g_col: Color = (COL_GREEN if ladder_gears[gi] == 0 else COL_SAFFRON) if is_cur else Color(0.48, 0.52, 0.60, 0.85)
		if is_cur:
			_dash_canvas.draw_rect(Rect2(gx + 2.0, 56.0, cell_w - 4.0, 22.0), Color(g_col.r, g_col.g, g_col.b, 0.18), true)
			_dash_canvas.draw_rect(Rect2(gx + 2.0, 76.0, cell_w - 4.0, 2.0), g_col, true)
		_dash_canvas.draw_string(FONT_BOLD if is_cur else FONT_SEMI, Vector2(gx, 72.0), ladder_labels[gi], HORIZONTAL_ALIGNMENT_CENTER, cell_w, 13, g_col)

	# Right flank: Turn R chevron + Stand / Key warning icons
	var r_col := COL_SAFFRON if _dash_ind_right else Color(0.42, 0.46, 0.54, 0.28)
	var r_arrow := PackedVector2Array([Vector2(w - 14.0, 32.0), Vector2(w - 28.0, 22.0), Vector2(w - 28.0, 28.0), Vector2(w - 38.0, 28.0), Vector2(w - 38.0, 36.0), Vector2(w - 28.0, 36.0), Vector2(w - 28.0, 42.0)])
	_dash_canvas.draw_colored_polygon(r_arrow, r_col)

	var stand_tex := _load_icon("side_stand.png")
	if stand_tex != null:
		var st_col := COL_RED if _dash_stand_down else Color(0.42, 0.46, 0.54, 0.24)
		_dash_canvas.draw_texture_rect(stand_tex, Rect2(w - 44.0, 48.0, 18.0, 18.0), false, st_col)

	var key_tex := _load_icon("key_ign.png")
	if key_tex != null:
		var key_warn: bool = (not _dash_ignition_on) or (not _dash_kill_run)
		var kw_col := COL_RED if key_warn else Color(COL_GREEN.r, COL_GREEN.g, COL_GREEN.b, 0.72)
		_dash_canvas.draw_texture_rect(key_tex, Rect2(w - 24.0, 48.0, 18.0, 18.0), false, kw_col)


func _make_widget_box(id: String, min_size: Vector2, corner_rad: int = 8) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = id
	p.size = min_size
	p.custom_minimum_size = min_size
	var sb := _make_matte_style(COL_PAD_BG, Color(1.0, 1.0, 1.0, 0.14), corner_rad, 1)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	p.add_theme_stylebox_override("panel", sb)
	p.gui_input.connect(_on_widget_gui_input.bind(id))
	_root.add_child(p)
	widgets[id] = p
	_widget_styles[id] = sb
	p.set_meta("base_bg", sb.bg_color)
	p.set_meta("base_border", sb.border_color)
	return p


func _create_hidden_vslider(min_size: Vector2, init_val: float) -> VSlider:
	var s := VSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.01
	s.value = init_val
	s.custom_minimum_size = min_size
	s.set_anchors_preset(Control.PRESET_FULL_RECT)
	s.modulate = Color(1.0, 1.0, 1.0, 0.0) # Hidden clunky white-ball visual; telemetry bar draws crisp graphics
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return s


func _draw_clutch_telemetry() -> void:
	if _clutch_bar_canvas == null:
		return
	var w: float = _clutch_bar_canvas.size.x
	var h: float = _clutch_bar_canvas.size.y
	if w < 6.0 or h < 10.0:
		return

	# Recessed matte telemetry channel
	_clutch_bar_canvas.draw_rect(Rect2(0.0, 0.0, w, h), Color(0.045, 0.052, 0.068, 0.92), true)
	_clutch_bar_canvas.draw_rect(Rect2(0.0, 0.0, w, h), COL_HAIRLINE, false, 1.0)

	# 30%-65% Biting-Point zone marker (saffron #F59E0B, shifts to green when actively biting in gear)
	var y_bite_top: float = _clutch_free_end * h
	var y_bite_bot: float = _clutch_bite_end * h
	var in_bite: bool = (_clutch_release_val > _clutch_free_end and _clutch_release_val < _clutch_bite_end)
	var zone_col := COL_GREEN if _clutch_in_gear_bite else COL_SAFFRON
	_clutch_bar_canvas.draw_rect(Rect2(2.0, y_bite_top, w - 4.0, y_bite_bot - y_bite_top), Color(zone_col.r, zone_col.g, zone_col.b, 0.24 if in_bite else 0.14), true)
	_clutch_bar_canvas.draw_rect(Rect2(2.0, y_bite_top, 4.0, y_bite_bot - y_bite_top), zone_col, true)
	_clutch_bar_canvas.draw_rect(Rect2(w - 6.0, y_bite_top, 4.0, y_bite_bot - y_bite_top), zone_col, true)
	_clutch_bar_canvas.draw_line(Vector2(2.0, y_bite_top), Vector2(w - 2.0, y_bite_top), Color(zone_col.r, zone_col.g, zone_col.b, 0.65), 1.0)
	_clutch_bar_canvas.draw_line(Vector2(2.0, y_bite_bot), Vector2(w - 2.0, y_bite_bot), Color(zone_col.r, zone_col.g, zone_col.b, 0.65), 1.0)

	# Progressive fill showing lever release from top
	var fill_h: float = clampf(_clutch_release_val, 0.0, 1.0) * h
	var fill_col := Color(0.55, 0.68, 0.82, 0.35)
	var cursor_col := COL_TEXT
	if in_bite:
		fill_col = Color(zone_col.r, zone_col.g, zone_col.b, 0.50)
		cursor_col = zone_col
	elif _clutch_release_val >= _clutch_bite_end:
		fill_col = Color(COL_SAFFRON.r, COL_SAFFRON.g, COL_SAFFRON.b, 0.42)
		cursor_col = COL_SAFFRON

	if fill_h > 1.0:
		_clutch_bar_canvas.draw_rect(Rect2(8.0, 1.0, w - 16.0, fill_h - 1.0), fill_col, true)

	# Subtle tick notches
	for ti: int in [1, 2, 3]:
		var ty: float = (float(ti) * 0.25) * h
		_clutch_bar_canvas.draw_line(Vector2(w * 0.30, ty), Vector2(w * 0.70, ty), Color(1, 1, 1, 0.14), 1.0)

	# Flat horizontal motorsport cursor bar (no white ball)
	var cy: float = clampf(_clutch_release_val * (h - 5.0), 1.0, h - 6.0)
	_clutch_bar_canvas.draw_rect(Rect2(2.0, cy, w - 4.0, 5.0), cursor_col, true)


func _draw_analog_telemetry(canvas: Control, val: float, low_col: Color, high_col: Color) -> void:
	if canvas == null:
		return
	var w: float = canvas.size.x
	var h: float = canvas.size.y
	if w < 6.0 or h < 10.0:
		return

	canvas.draw_rect(Rect2(0.0, 0.0, w, h), Color(0.045, 0.052, 0.068, 0.92), true)
	canvas.draw_rect(Rect2(0.0, 0.0, w, h), COL_HAIRLINE, false, 1.0)

	# Segmented racing ticks
	var segs: int = 10
	var gap: float = 3.0
	var seg_h: float = (h - 6.0 - gap * float(segs - 1)) / float(segs)
	var norm: float = clampf(val, 0.0, 1.0)
	var active_segs: int = int(ceilf(norm * float(segs))) if norm > 0.01 else 0
	for si: int in range(segs):
		var idx_from_bot: int = si
		var sy: float = h - 3.0 - float(idx_from_bot + 1) * seg_h - float(idx_from_bot) * gap
		var frac: float = float(idx_from_bot + 1) / float(segs)
		var c: Color = Color(0.13, 0.15, 0.19, 0.85)
		if idx_from_bot < active_segs:
			c = low_col.lerp(high_col, frac)
		canvas.draw_rect(Rect2(4.0, sy, w - 8.0, seg_h), c, true)

	# Crisp horizontal flat cursor bar
	var cy: float = clampf((1.0 - norm) * (h - 5.0), 1.0, h - 6.0)
	var cur_c: Color = low_col.lerp(high_col, norm) if norm > 0.01 else Color(0.55, 0.60, 0.68, 0.85)
	canvas.draw_rect(Rect2(2.0, cy, w - 4.0, 4.5), cur_c, true)


func _build_widgets() -> void:
	# 1. Analog Clutch Telemetry Bar (with 30%-65% Biting-Point marker & PULL button)
	var clutch_box := _make_widget_box("ClutchSlider", Vector2(84, 224), 8)
	var c_v := VBoxContainer.new()
	c_v.alignment = BoxContainer.ALIGNMENT_CENTER
	c_v.add_theme_constant_override("separation", 4)
	c_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clutch_box.add_child(c_v)

	_clutch_zone_lbl = Label.new()
	_clutch_zone_lbl.text = "CLUTCH"
	_clutch_zone_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_lbl_font(_clutch_zone_lbl, 12, COL_TEXT, true)
	c_v.add_child(_clutch_zone_lbl)

	var c_track_wrap := Control.new()
	c_track_wrap.custom_minimum_size = Vector2(58, 146)
	c_track_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c_v.add_child(c_track_wrap)

	_clutch_bar_canvas = Control.new()
	_clutch_bar_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_clutch_bar_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clutch_bar_canvas.draw.connect(_draw_clutch_telemetry)
	c_track_wrap.add_child(_clutch_bar_canvas)

	_clutch_slider = _create_hidden_vslider(Vector2(58, 146), 1.0)
	_clutch_slider.value_changed.connect(func(v: float):
		if not edit_mode and input_ctrl != null:
			input_ctrl.hud_clutch_pulled = v
	)
	c_track_wrap.add_child(_clutch_slider)

	_clutch_pull_btn = Button.new()
	_clutch_pull_btn.text = "PULL"
	_clutch_pull_btn.custom_minimum_size = Vector2(68, 28)
	_apply_lbl_font(_clutch_pull_btn, 12, COL_TEXT, true)
	_style_tactical_button(_clutch_pull_btn, false, 4)
	_clutch_pull_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c_v.add_child(_clutch_pull_btn)

	# 2. Gear Up / Down Circular Icon Pads + compact 13px 1-N-2-3-4-5 ladder
	var gear_box := _make_widget_box("GearButtons", Vector2(102, 154), 10)
	var g_h := HBoxContainer.new()
	g_h.alignment = BoxContainer.ALIGNMENT_CENTER
	g_h.add_theme_constant_override("separation", 5)
	g_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gear_box.add_child(g_h)

	var ladder_col := VBoxContainer.new()
	ladder_col.alignment = BoxContainer.ALIGNMENT_CENTER
	ladder_col.add_theme_constant_override("separation", 1)
	ladder_col.custom_minimum_size = Vector2(22, 138)
	ladder_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g_h.add_child(ladder_col)

	_gear_ladder_labels.clear()
	for pair: Array in [[5, "5"], [4, "4"], [3, "3"], [2, "2"], [0, "N"], [1, "1"]]:
		var g_num: int = int(pair[0])
		var g_txt: String = str(pair[1])
		var gl := Label.new()
		gl.text = g_txt
		gl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		gl.custom_minimum_size = Vector2(20, 20)
		_apply_lbl_font(gl, 13, COL_MUTED, true)
		gl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ladder_col.add_child(gl)
		_gear_ladder_labels[g_num] = gl

	var g_v := VBoxContainer.new()
	g_v.alignment = BoxContainer.ALIGNMENT_CENTER
	g_v.add_theme_constant_override("separation", 8)
	g_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g_h.add_child(g_v)

	# Unmistakable 34x34 icons with zero overlapping SubLbl
	_g_up_btn = _create_icon_button("gear_up.png", "", Vector2(60, 60), true, 34.0)
	_g_up_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g_v.add_child(_g_up_btn)

	_g_dn_btn = _create_icon_button("gear_down.png", "", Vector2(60, 60), true, 34.0)
	_g_dn_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g_v.add_child(_g_dn_btn)

	# 3. Touch / Claw Circular Steering Pads
	var steer_box := _make_widget_box("SteerButtons", Vector2(174, 86), 44)
	var s_h := HBoxContainer.new()
	s_h.alignment = BoxContainer.ALIGNMENT_CENTER
	s_h.add_theme_constant_override("separation", 14)
	s_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	steer_box.add_child(s_h)

	_btn_steer_l = _create_icon_button("steer_left.png", "", Vector2(72, 72), true, 38.0)
	_btn_steer_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s_h.add_child(_btn_steer_l)

	_btn_steer_r = _create_icon_button("steer_right.png", "", Vector2(72, 72), true, 38.0)
	_btn_steer_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s_h.add_child(_btn_steer_r)

	# 4. Analog Throttle Telemetry Bar (multi-touch spring-return)
	var throt_box := _make_widget_box("ThrottleSlider", Vector2(78, 200), 8)
	var t_v := VBoxContainer.new()
	t_v.alignment = BoxContainer.ALIGNMENT_CENTER
	t_v.add_theme_constant_override("separation", 4)
	t_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	throt_box.add_child(t_v)

	var t_lbl := Label.new()
	t_lbl.text = "GAS"
	t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_lbl_font(t_lbl, 12, COL_TEXT, true)
	t_v.add_child(t_lbl)

	var t_wrap := Control.new()
	t_wrap.custom_minimum_size = Vector2(56, 160)
	t_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t_v.add_child(t_wrap)

	_throttle_bar_canvas = Control.new()
	_throttle_bar_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_throttle_bar_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_throttle_bar_canvas.draw.connect(func():
		var tv: float = _throttle_slider.value if _throttle_slider != null else 0.0
		_draw_analog_telemetry(_throttle_bar_canvas, tv, COL_GREEN, COL_SAFFRON)
	)
	t_wrap.add_child(_throttle_bar_canvas)

	_throttle_slider = _create_hidden_vslider(Vector2(56, 160), 0.0)
	_throttle_slider.value_changed.connect(func(v: float):
		if not edit_mode and input_ctrl != null:
			input_ctrl.hud_throttle = v
	)
	t_wrap.add_child(_throttle_slider)

	# 5. Analog Front Brake Telemetry Bar (multi-touch spring-return)
	var fbrk_box := _make_widget_box("FrontBrakeSlider", Vector2(78, 172), 8)
	var fb_v := VBoxContainer.new()
	fb_v.alignment = BoxContainer.ALIGNMENT_CENTER
	fb_v.add_theme_constant_override("separation", 4)
	fb_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fbrk_box.add_child(fb_v)

	var fb_lbl := Label.new()
	fb_lbl.text = "F.BRK"
	fb_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_lbl_font(fb_lbl, 12, COL_TEXT, true)
	fb_v.add_child(fb_lbl)

	var fb_wrap := Control.new()
	fb_wrap.custom_minimum_size = Vector2(56, 132)
	fb_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fb_v.add_child(fb_wrap)

	_fbrake_bar_canvas = Control.new()
	_fbrake_bar_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fbrake_bar_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fbrake_bar_canvas.draw.connect(func():
		var bv: float = _fbrake_slider.value if _fbrake_slider != null else 0.0
		_draw_analog_telemetry(_fbrake_bar_canvas, bv, COL_SAFFRON, COL_RED)
	)
	fb_wrap.add_child(_fbrake_bar_canvas)

	_fbrake_slider = _create_hidden_vslider(Vector2(56, 132), 0.0)
	_fbrake_slider.value_changed.connect(func(v: float):
		if not edit_mode and input_ctrl != null:
			input_ctrl.hud_front_brake = v
	)
	fb_wrap.add_child(_fbrake_slider)

	# 6. Rear Brake Circular Foot Pedal (icon cleanly stacked above 12px caption)
	var rbrk_box := _make_widget_box("RearBrakePedal", Vector2(78, 78), 999)
	_rbrk_btn = _create_icon_button("brake_rear.png", "R.BRK", Vector2(68, 68), true, 26.0)
	_rbrk_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rbrk_box.add_child(_rbrk_btn)

	# 7. Horn Circular Pad (unmistakable 36x36 horn icon, zero overlapping label)
	var horn_box := _make_widget_box("HornBtn", Vector2(74, 74), 999)
	_horn_btn = _create_icon_button("horn.png", "", Vector2(64, 64), true, 36.0)
	_horn_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	horn_box.add_child(_horn_btn)

	# 7b. Foot-Walk Reverse / Push-Back Circular Pad (works stalled / crashed / off)
	var rev_box := _make_widget_box("ReverseWalkBtn", Vector2(76, 76), 999)
	_rev_walk_btn = Button.new()
	_rev_walk_btn.text = ""
	_rev_walk_btn.custom_minimum_size = Vector2(66, 66)
	_rev_walk_btn.size = Vector2(66, 66)
	_style_tactical_button(_rev_walk_btn, true)
	_rev_walk_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rev_v := VBoxContainer.new()
	rev_v.set_anchors_preset(Control.PRESET_FULL_RECT)
	rev_v.alignment = BoxContainer.ALIGNMENT_CENTER
	rev_v.add_theme_constant_override("separation", 1)
	rev_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rev_walk_btn.add_child(rev_v)
	var rev_ico := Control.new()
	rev_ico.custom_minimum_size = Vector2(28, 22)
	rev_ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rev_ico.draw.connect(func():
		var col := Color(0.95, 0.97, 0.99, 0.94)
		# Crisp double backward chevron pointing down/back
		var p1 := PackedVector2Array([Vector2(6, 3), Vector2(14, 10), Vector2(22, 3)])
		var p2 := PackedVector2Array([Vector2(6, 11), Vector2(14, 18), Vector2(22, 11)])
		rev_ico.draw_polyline(p1, col, 2.6, true)
		rev_ico.draw_polyline(p2, COL_SAFFRON, 2.6, true)
	)
	rev_v.add_child(rev_ico)
	var rev_lbl := Label.new()
	rev_lbl.name = "SubLbl"
	rev_lbl.text = "REV"
	rev_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_lbl_font(rev_lbl, 12, COL_TEXT, true)
	rev_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rev_v.add_child(rev_lbl)
	rev_box.add_child(_rev_walk_btn)

	# 8. Switchgear Pill Cluster (Indicators + Headlight Pass)
	var sw_box := _make_widget_box("SwitchCluster", Vector2(180, 60), 30)
	var sw_h := HBoxContainer.new()
	sw_h.alignment = BoxContainer.ALIGNMENT_CENTER
	sw_h.add_theme_constant_override("separation", 6)
	sw_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sw_box.add_child(sw_h)

	_ind_l_btn = _create_icon_button("ind_left.png", "", Vector2(48, 48), true, 28.0)
	_ind_l_btn.pressed.connect(func():
		if not edit_mode and bike_body != null:
			bike_body.left_indicator_on = not bike_body.left_indicator_on
			if bike_body.left_indicator_on: bike_body.right_indicator_on = false
	)
	sw_h.add_child(_ind_l_btn)

	_pass_btn = _create_icon_button("headlight.png", "", Vector2(48, 48), true, 30.0)
	_pass_btn.pressed.connect(func():
		if not edit_mode and bike_body != null:
			bike_body.headlight_high_beam = not bike_body.headlight_high_beam
	)
	sw_h.add_child(_pass_btn)

	_ind_r_btn = _create_icon_button("ind_right.png", "", Vector2(48, 48), true, 28.0)
	_ind_r_btn.pressed.connect(func():
		if not edit_mode and bike_body != null:
			bike_body.right_indicator_on = not bike_body.right_indicator_on
			if bike_body.right_indicator_on: bike_body.left_indicator_on = false
	)
	sw_h.add_child(_ind_r_btn)

	# 9. Collapsible Pre-Ride Pill (Stand / Key / Run / Start Hold — zero icon/text overlap!)
	var ign_box := _make_widget_box("IgnitionCluster", Vector2(296, 62), 14)
	var ig_root := HBoxContainer.new()
	ig_root.alignment = BoxContainer.ALIGNMENT_CENTER
	ig_root.add_theme_constant_override("separation", 6)
	ig_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ign_box.add_child(ig_root)

	_preride_toggle_btn = Button.new()
	_preride_toggle_btn.text = "▾"
	_preride_toggle_btn.custom_minimum_size = Vector2(30, 48)
	_apply_lbl_font(_preride_toggle_btn, 13, COL_TEXT, true)
	_style_tactical_button(_preride_toggle_btn, false, 6)
	_preride_toggle_btn.pressed.connect(func():
		if edit_mode:
			return
		_preride_manual_override = 1 if _preride_collapsed else -1
		_set_preride_collapsed(not _preride_collapsed)
	)
	ig_root.add_child(_preride_toggle_btn)

	_preride_buttons_box = HBoxContainer.new()
	_preride_buttons_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_preride_buttons_box.add_theme_constant_override("separation", 6)
	_preride_buttons_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ig_root.add_child(_preride_buttons_box)

	_stand_btn = _create_icon_button("side_stand.png", "DN", Vector2(56, 50), false, 22.0)
	_style_tactical_button(_stand_btn, false, 6)
	_stand_btn.pressed.connect(func():
		if not edit_mode and bike_body != null:
			bike_body.drivetrain.set_side_stand(not bike_body.drivetrain.side_stand_down)
	)
	_preride_buttons_box.add_child(_stand_btn)

	_ign_btn = _create_icon_button("key_ign.png", "OFF", Vector2(56, 50), false, 22.0)
	_style_tactical_button(_ign_btn, false, 6)
	_ign_btn.pressed.connect(func():
		if not edit_mode and bike_body != null:
			bike_body.drivetrain.set_ignition(not bike_body.drivetrain.ignition_on)
	)
	_preride_buttons_box.add_child(_ign_btn)

	_kill_btn = _create_icon_button("kill_switch.png", "RUN", Vector2(56, 50), false, 22.0)
	_style_tactical_button(_kill_btn, false, 6)
	_kill_btn.pressed.connect(func():
		if not edit_mode and bike_body != null:
			bike_body.drivetrain.set_kill_switch(not bike_body.drivetrain.kill_switch_run)
	)
	_preride_buttons_box.add_child(_kill_btn)

	_start_btn = _create_icon_button("self_start.png", "HOLD", Vector2(58, 50), false, 22.0)
	_style_tactical_button(_start_btn, false, 6)
	_start_btn.text = "START\nHOLD"
	_start_btn.add_theme_color_override("font_color", Color(0, 0, 0, 0))
	_start_btn.add_theme_color_override("font_pressed_color", Color(0, 0, 0, 0))
	_start_btn.add_theme_color_override("font_hover_color", Color(0, 0, 0, 0))
	_start_btn.add_theme_color_override("font_disabled_color", Color(0, 0, 0, 0))
	_start_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preride_buttons_box.add_child(_start_btn)

	# 10. Interactive Kick-Start Capsule (Unfold + Swipe Down)
	_kick_panel = _make_widget_box("KickStartWidget", Vector2(106, 122), 10)
	var k_v := VBoxContainer.new()
	k_v.add_theme_constant_override("separation", 4)
	k_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_kick_panel.add_child(k_v)

	_kick_unfold_btn = _create_pill_icon_button("kick_start.png", "KICK", Vector2(92, 30), 12)
	_kick_unfold_btn.pressed.connect(func():
		if not edit_mode and bike_body != null:
			bike_body.drivetrain.unfold_kick_lever(not bike_body.drivetrain.kick_lever_unfolded)
	)
	k_v.add_child(_kick_unfold_btn)

	_kick_track = Panel.new()
	_kick_track.custom_minimum_size = Vector2(92, 72)
	_kick_track.add_theme_stylebox_override("panel", _make_matte_style(Color(0.05, 0.06, 0.08, 0.88), COL_HAIRLINE, 6, 1))
	_kick_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	k_v.add_child(_kick_track)

	_kick_bar = ProgressBar.new()
	_kick_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_kick_bar.max_value = 1.0
	_kick_bar.show_percentage = false
	_kick_bar.add_theme_stylebox_override("background", _make_matte_style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 6, 0))
	_kick_bar.add_theme_stylebox_override("fill", _make_matte_style(Color(COL_SAFFRON.r, COL_SAFFRON.g, COL_SAFFRON.b, 0.68), COL_SAFFRON, 6, 1))
	_kick_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_kick_track.add_child(_kick_bar)

	_kick_hint = Label.new()
	_kick_hint.text = "SWIPE ↓"
	_kick_hint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_kick_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_kick_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_apply_lbl_font(_kick_hint, 13, COL_TEXT, true)
	_kick_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_kick_track.add_child(_kick_hint)

	# 11. View / Shoulder Check / Camera / Settings Tactile Bar
	var view_box := _make_widget_box("ViewCluster", Vector2(216, 56), 28)
	var vw_h := HBoxContainer.new()
	vw_h.alignment = BoxContainer.ALIGNMENT_CENTER
	vw_h.add_theme_constant_override("separation", 6)
	vw_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view_box.add_child(vw_h)

	_sc_l_btn = _create_icon_button("look_left.png", "", Vector2(46, 44), true, 28.0)
	_sc_l_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vw_h.add_child(_sc_l_btn)

	_cam_btn = _create_icon_button("camera.png", "", Vector2(46, 44), true, 28.0)
	_cam_btn.pressed.connect(func(): if not edit_mode: camera_toggle_requested.emit())
	vw_h.add_child(_cam_btn)

	_sc_r_btn = _create_icon_button("look_right.png", "", Vector2(46, 44), true, 28.0)
	_sc_r_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vw_h.add_child(_sc_r_btn)

	_cfg_btn = _create_icon_button("settings.png", "", Vector2(46, 44), true, 28.0)
	_cfg_btn.pressed.connect(func(): open_settings_requested.emit())
	vw_h.add_child(_cfg_btn)

	# 12. Recenter Tilt Top-Right Chip (Tilt / Gyro Mode only, clear of 3D speedo)
	var recenter_box := _make_widget_box("RecenterTiltBtn", Vector2(150, 44), 6)
	_recenter_btn = _create_pill_icon_button("recenter.png", "RECENTER", Vector2(138, 34), 13)
	_recenter_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	recenter_box.add_child(_recenter_btn)

	_secondary_tap_buttons = [_ind_l_btn, _pass_btn, _ind_r_btn, _stand_btn, _ign_btn, _kill_btn, _kick_unfold_btn, _cam_btn, _cfg_btn, _preride_toggle_btn]


func _set_preride_collapsed(collapsed: bool) -> void:
	if _preride_collapsed == collapsed:
		return
	_preride_collapsed = collapsed
	if _preride_buttons_box != null:
		_preride_buttons_box.visible = not collapsed
	if _preride_toggle_btn != null:
		_preride_toggle_btn.text = "IGN ▸" if collapsed else "▾"
		_preride_toggle_btn.custom_minimum_size = Vector2(68, 38) if collapsed else Vector2(30, 48)
	var ign_box := widgets.get("IgnitionCluster") as Control
	if ign_box != null:
		var target_sz := Vector2(82, 48) if collapsed else Vector2(296, 62)
		ign_box.custom_minimum_size = target_sz
		ign_box.size = target_sz
		if is_inside_tree():
			var vp_size := get_viewport().get_visible_rect().size
			if vp_size.x > 10.0:
				customizer.apply_to_controls(_current_mode(), {"IgnitionCluster": ign_box}, vp_size)


func _build_editor_bar() -> void:
	_editor_bar = PanelContainer.new()
	_editor_bar.custom_minimum_size = Vector2(540, 128)
	_editor_bar.visible = false
	var sb := _make_matte_style(COL_MATTE_BG, COL_HAIRLINE, 4, 1, 3)
	sb.border_color = COL_SAFFRON
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	_editor_bar.add_theme_stylebox_override("panel", sb)
	_root.add_child(_editor_bar)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_editor_bar.add_child(v)

	var hdr := HBoxContainer.new()
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr.add_theme_constant_override("separation", 8)
	v.add_child(hdr)
	var ed_tex := _load_icon("edit_hud.png")
	if ed_tex != null:
		var ed_ico := TextureRect.new()
		ed_ico.texture = ed_tex
		ed_ico.custom_minimum_size = Vector2(20, 20)
		ed_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ed_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hdr.add_child(ed_ico)
	_editor_sel_lbl = Label.new()
	_editor_sel_lbl.text = "HUD EDIT MODE — Tap any control to move or resize"
	_editor_sel_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_lbl_font(_editor_sel_lbl, 15, COL_TEXT, true)
	hdr.add_child(_editor_sel_lbl)

	var sliders := HBoxContainer.new()
	sliders.alignment = BoxContainer.ALIGNMENT_CENTER
	sliders.add_theme_constant_override("separation", 12)
	v.add_child(sliders)
	var sz_lbl := Label.new()
	sz_lbl.text = "SIZE:"
	_apply_lbl_font(sz_lbl, 13, COL_MUTED, true)
	sliders.add_child(sz_lbl)
	_editor_scale_slider = HSlider.new()
	_editor_scale_slider.min_value = HUDCustomizer.MIN_SCALE
	_editor_scale_slider.max_value = HUDCustomizer.MAX_SCALE
	_editor_scale_slider.step = 0.05
	_editor_scale_slider.custom_minimum_size = Vector2(140, 24)
	_editor_scale_slider.value_changed.connect(_on_editor_scale_changed)
	sliders.add_child(_editor_scale_slider)

	var op_lbl := Label.new()
	op_lbl.text = "OPACITY:"
	_apply_lbl_font(op_lbl, 13, COL_MUTED, true)
	sliders.add_child(op_lbl)
	_editor_opacity_slider = HSlider.new()
	_editor_opacity_slider.min_value = HUDCustomizer.MIN_OPACITY
	_editor_opacity_slider.max_value = HUDCustomizer.MAX_OPACITY
	_editor_opacity_slider.step = 0.05
	_editor_opacity_slider.custom_minimum_size = Vector2(140, 24)
	_editor_opacity_slider.value_changed.connect(_on_editor_opacity_changed)
	sliders.add_child(_editor_opacity_slider)

	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 12)
	v.add_child(btns)

	_editor_snap_btn = CheckButton.new()
	_editor_snap_btn.text = "Snap Grid"
	_editor_snap_btn.add_theme_font_override("font", FONT_SEMI)
	_editor_snap_btn.add_theme_font_size_override("font_size", 14)
	_editor_snap_btn.button_pressed = customizer.grid_snap_enabled
	_editor_snap_btn.toggled.connect(func(on: bool):
		customizer.grid_snap_enabled = on
		_editor_grid_overlay.queue_redraw()
	)
	btns.add_child(_editor_snap_btn)

	var reset_btn := Button.new()
	reset_btn.text = "RESET"
	reset_btn.custom_minimum_size = Vector2(110, 32)
	_apply_lbl_font(reset_btn, 14, COL_TEXT, true)
	_style_tactical_button(reset_btn, false, 4)
	reset_btn.pressed.connect(func():
		var m := _current_mode()
		customizer.reset_mode_default(m)
		selected_widget_id = ""
		_editor_sel_lbl.text = "HUD EDIT MODE — Tap any control to move or resize"
		_apply_current_layout()
		_update_widget_edit_styles(1.0)
	)
	btns.add_child(reset_btn)

	var done_btn := Button.new()
	done_btn.text = "SAVE & EXIT"
	done_btn.custom_minimum_size = Vector2(130, 32)
	done_btn.add_theme_font_override("font", FONT_BOLD)
	done_btn.add_theme_font_size_override("font_size", 14)
	done_btn.add_theme_color_override("font_color", Color(0.05, 0.06, 0.08))
	var save_sb := _make_matte_style(COL_SAFFRON, COL_SAFFRON, 4, 1)
	done_btn.add_theme_stylebox_override("normal", save_sb)
	done_btn.add_theme_stylebox_override("hover", _make_matte_style(COL_SAFFRON.lightened(0.12), COL_SAFFRON, 4, 1))
	done_btn.add_theme_stylebox_override("pressed", _make_matte_style(COL_SAFFRON.darkened(0.12), COL_SAFFRON, 4, 1))
	done_btn.pressed.connect(func(): set_edit_mode(false))
	btns.add_child(done_btn)


func _draw_editor_grid() -> void:
	if not edit_mode:
		return
	var vp := get_viewport().get_visible_rect().size
	if vp.x <= 10.0 or vp.y <= 10.0:
		return
	var step := HUDCustomizer.GRID_STEP_NORM
	var steps_count := int(roundf(1.0 / step))
	var snap_on := customizer.grid_snap_enabled
	for i: int in range(1, steps_count):
		var norm := float(i) * step
		var is_center := absf(norm - 0.5) < 0.001
		var is_major := (i % 4 == 0)
		if not snap_on and not is_major and not is_center:
			continue
		var col: Color
		var width := 1.0
		if is_center:
			col = Color(COL_SAFFRON.r, COL_SAFFRON.g, COL_SAFFRON.b, 0.45 if snap_on else 0.24)
			width = 1.6
		elif is_major:
			col = Color(1.0, 1.0, 1.0, 0.22 if snap_on else 0.10)
			width = 1.1
		else:
			col = Color(1.0, 1.0, 1.0, 0.09)
		var x := norm * vp.x
		var y := norm * vp.y
		_editor_grid_overlay.draw_line(Vector2(x, 0.0), Vector2(x, vp.y), col, width)
		_editor_grid_overlay.draw_line(Vector2(0.0, y), Vector2(vp.x, y), col, width)


func _set_widget_children_interactive(ctrl: Node, interactive: bool) -> void:
	for ch: Node in ctrl.get_children():
		if ch is Control:
			var c := ch as Control
			if c in [_clutch_slider, _clutch_pull_btn, _g_up_btn, _g_dn_btn, _btn_steer_l, _btn_steer_r, _throttle_slider, _fbrake_slider, _rbrk_btn, _horn_btn, _rev_walk_btn, _start_btn, _kick_track, _sc_l_btn, _sc_r_btn, _recenter_btn]:
				c.mouse_filter = Control.MOUSE_FILTER_IGNORE
			elif c is BaseButton or c is Slider:
				c.mouse_filter = Control.MOUSE_FILTER_STOP if interactive else Control.MOUSE_FILTER_IGNORE
		_set_widget_children_interactive(ch, interactive)


func _update_widget_edit_styles(pulse: float = 1.0) -> void:
	for wid: String in widgets.keys():
		var sb := _widget_styles.get(wid) as StyleBoxFlat
		var ctrl := widgets[wid] as Control
		if sb == null or ctrl == null:
			continue
		var base_bg: Color = ctrl.get_meta("base_bg", COL_PAD_BG) as Color
		var base_border: Color = ctrl.get_meta("base_border", Color(1.0, 1.0, 1.0, 0.14)) as Color
		if edit_mode and wid == selected_widget_id:
			sb.border_width_left = 3
			sb.border_width_right = 3
			sb.border_width_top = 3
			sb.border_width_bottom = 3
			sb.border_color = COL_SAFFRON.lerp(COL_TEXT, 0.25 * pulse)
			sb.shadow_size = 0
			sb.bg_color = Color(0.14, 0.12, 0.08, 0.86)
		elif edit_mode:
			sb.border_width_left = 2
			sb.border_width_right = 2
			sb.border_width_top = 2
			sb.border_width_bottom = 2
			sb.border_color = Color(1.0, 1.0, 1.0, 0.42)
			sb.shadow_size = 0
			sb.bg_color = Color(0.08, 0.09, 0.12, 0.72)
		else:
			sb.border_width_left = 1
			sb.border_width_right = 1
			sb.border_width_top = 1
			sb.border_width_bottom = 1
			sb.border_color = base_border
			sb.shadow_size = 0
			sb.bg_color = base_bg


func set_edit_mode(enabled: bool) -> void:
	edit_mode = enabled
	_reset_all_touch_inputs()
	_dragging_widget_id = ""
	selected_widget_id = ""
	_editor_bar.visible = enabled
	_editor_grid_overlay.visible = enabled
	if enabled:
		_preride_manual_override = 0
		_set_preride_collapsed(false)
		if _zone_warp_drawer != null:
			_zone_warp_drawer.visible = false
		_editor_sel_lbl.text = "HUD EDIT MODE — Tap any control to move or resize"
		_editor_snap_btn.set_pressed_no_signal(customizer.grid_snap_enabled)
		_editor_grid_overlay.queue_redraw()
	else:
		customizer.save_mode(_current_mode())
	for wid: String in widgets.keys():
		var ctrl := widgets[wid] as Control
		ctrl.visible = _is_widget_visible(wid)
		_set_widget_children_interactive(ctrl, not enabled)
	_update_widget_edit_styles(1.0)


func _is_chase_camera_active() -> bool:
	if bike_body == null:
		return false
	if _cached_chase_cam == null or not is_instance_valid(_cached_chase_cam):
		_cached_chase_cam = bike_body.find_child("ChaseCam", true, false) as Camera3D
	return _cached_chase_cam != null and _cached_chase_cam.current


func _is_widget_visible(wid: String) -> bool:
	var mode := _current_mode()
	if wid == "RecenterTiltBtn" and mode != InputController.ControlMode.TILT_GYRO:
		return false
	if edit_mode:
		return true
	return _should_show_widget(wid)


func _should_show_widget(wid: String) -> bool:
	var mode := _current_mode()
	if wid == "SteerButtons" and mode == InputController.ControlMode.TILT_GYRO:
		return false
	if wid == "RecenterTiltBtn" and mode != InputController.ControlMode.TILT_GYRO:
		return false
	return true


func _current_mode() -> int:
	return input_ctrl.control_mode if input_ctrl != null else InputController.ControlMode.TILT_GYRO


func _layout_top_chrome(vp_size: Vector2) -> void:
	var ui_scale := HUDCustomizer.compute_responsive_scale(vp_size)
	var margin := clampf(minf(vp_size.x, vp_size.y) * 0.012, 8.0, 20.0)

	if _dash_panel != null:
		_dash_panel.scale = Vector2(ui_scale, ui_scale)
		var dash_w := maxf(_dash_panel.size.x, _dash_panel.custom_minimum_size.x) * ui_scale
		var dash_h := maxf(_dash_panel.size.y, _dash_panel.custom_minimum_size.y) * ui_scale
		_dash_panel.position = Vector2((vp_size.x - dash_w) * 0.5, margin * 0.8)

		if _lesson_banner != null:
			_lesson_banner.scale = Vector2(ui_scale, ui_scale)
			var left_space := _dash_panel.position.x - margin * 2.0
			if left_space >= 160.0:
				_lesson_banner.custom_minimum_size.x = minf(260.0, left_space / ui_scale)
				_lesson_banner.position = Vector2(margin, margin)
			else:
				_lesson_banner.custom_minimum_size.x = minf(246.0, (vp_size.x - margin * 2.0) / ui_scale)
				_lesson_banner.position = Vector2(margin, _dash_panel.position.y + dash_h + 6.0)
			if _zone_warp_drawer != null:
				_zone_warp_drawer.scale = Vector2(ui_scale, ui_scale)
				var lb_h := maxf(_lesson_banner.size.y, _lesson_banner.custom_minimum_size.y) * ui_scale
				_zone_warp_drawer.position = Vector2(_lesson_banner.position.x, _lesson_banner.position.y + lb_h + 6.0)
			if _minimap != null:
				_minimap.scale = Vector2(ui_scale, ui_scale)
				var lb_h2 := maxf(_lesson_banner.size.y, _lesson_banner.custom_minimum_size.y) * ui_scale
				_minimap.position = Vector2(_lesson_banner.position.x, _lesson_banner.position.y + lb_h2 + 8.0)

		if _fps_panel != null:
			_fps_panel.scale = Vector2(ui_scale, ui_scale)
			var fps_w := maxf(_fps_panel.size.x, _fps_panel.custom_minimum_size.x) * ui_scale
			_fps_panel.position = Vector2(minf(_dash_panel.position.x + dash_w + 8.0, vp_size.x - fps_w - margin), margin)

		if _coach_panel != null:
			_coach_panel.scale = Vector2(ui_scale, ui_scale)
			var max_cw := minf(480.0, (vp_size.x - margin * 4.0) / ui_scale)
			_coach_panel.custom_minimum_size.x = max_cw
			var coach_w := maxf(_coach_panel.size.x, max_cw) * ui_scale
			_coach_panel.position = Vector2((vp_size.x - coach_w) * 0.5, _dash_panel.position.y + dash_h + 8.0)

		if _editor_bar != null:
			_editor_bar.scale = Vector2(ui_scale, ui_scale)
			var max_ew := minf(540.0, (vp_size.x - margin * 2.0) / ui_scale)
			_editor_bar.custom_minimum_size.x = max_ew
			var ed_w := maxf(_editor_bar.size.x, max_ew) * ui_scale
			_editor_bar.position = Vector2((vp_size.x - ed_w) * 0.5, _dash_panel.position.y + dash_h + 8.0)


func _apply_current_layout() -> void:
	_ensure_input_signals()
	var mode := _current_mode()
	var vp_size := get_viewport().get_visible_rect().size
	if vp_size.x <= 10.0:
		return
	_layout_top_chrome(vp_size)
	customizer.apply_to_controls(mode, widgets, vp_size)

	# Keep RecenterTiltBtn in safe top-right chip if Chase Cam active and user dragged it over rear tire
	if not edit_mode and mode == InputController.ControlMode.TILT_GYRO and _is_chase_camera_active():
		var rc := widgets.get("RecenterTiltBtn") as Control
		if rc != null:
			var cfg: Dictionary = customizer.get_mode_layout(mode).get("RecenterTiltBtn", {"ny": 0.22, "scale": 0.92})
			if float(cfg.get("ny", 0.22)) > 0.50:
				var resp := HUDCustomizer.compute_responsive_scale(vp_size)
				var eff_sc := clampf(float(cfg.get("scale", 0.92)) * resp, 0.45, 2.25)
				var bw := maxf(rc.size.x, rc.custom_minimum_size.x) * eff_sc
				var bh := maxf(rc.size.y, rc.custom_minimum_size.y) * eff_sc
				var margin := clampf(minf(vp_size.x, vp_size.y) * 0.012, 8.0, 20.0)
				rc.position = Vector2(
					clampf(0.89 * vp_size.x - bw * 0.5, margin, maxf(margin, vp_size.x - bw - margin)),
					clampf(0.22 * vp_size.y - bh * 0.5, margin, maxf(margin, vp_size.y - bh - margin))
				)

	for wid: String in widgets.keys():
		widgets[wid].visible = _is_widget_visible(wid)
	if _editor_grid_overlay != null and edit_mode:
		_editor_grid_overlay.queue_redraw()


func _toggle_zone_warp_drawer() -> void:
	if edit_mode or not _free_roam_active or _zone_warp_drawer == null:
		return
	_zone_warp_drawer.visible = not _zone_warp_drawer.visible


func _trigger_zone_warp(zone_id: String) -> void:
	if _zone_warp_drawer != null:
		_zone_warp_drawer.visible = false
	_free_roam_zone_id = zone_id
	if bike_body != null:
		var spawn_tf: Transform3D = WorldBuilder.get_free_roam_spawn_for_zone(zone_id)
		bike_body.reset_bike(spawn_tf)
	var parent_node := get_parent()
	if parent_node != null:
		for ch: Node in parent_node.get_children():
			if ch is LessonManager and ch.has_method("set_free_roam_zone"):
				ch.call("set_free_roam_zone", zone_id)
	set_lesson_status("Free Roam", "")
	_on_coach_feedback("zone_warp", "Warped to %s" % _format_zone_title(zone_id))
	zone_warp_requested.emit(zone_id)


func _on_widget_gui_input(event: InputEvent, wid: String) -> void:
	if not edit_mode:
		return
	var ctrl := widgets[wid] as Control
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			selected_widget_id = wid
			_dragging_widget_id = wid
			_drag_offset = ctrl.position - event.global_position
			var cfg: Dictionary = customizer.get_mode_layout(_current_mode())[wid]
			var snap_txt := " [SNAP]" if customizer.grid_snap_enabled else ""
			_editor_sel_lbl.text = "EDITING: %s%s" % [wid, snap_txt]
			_editor_scale_slider.set_value_no_signal(float(cfg["scale"]))
			_editor_opacity_slider.set_value_no_signal(float(cfg["opacity"]))
			_update_widget_edit_styles(1.0)
		else:
			_dragging_widget_id = ""
	elif event is InputEventMouseMotion and _dragging_widget_id == wid:
		var vp := get_viewport().get_visible_rect().size
		var sc_x: float = ctrl.scale.x
		var sc_y: float = ctrl.scale.y
		var base_w := maxf(ctrl.size.x, ctrl.custom_minimum_size.x)
		var base_h := maxf(ctrl.size.y, ctrl.custom_minimum_size.y)
		var new_pos: Vector2 = event.global_position + _drag_offset
		var nx := (new_pos.x + base_w * sc_x * 0.5) / maxf(vp.x, 1.0)
		var ny := (new_pos.y + base_h * sc_y * 0.5) / maxf(vp.y, 1.0)
		var cur: Dictionary = customizer.get_mode_layout(_current_mode())[wid]
		customizer.set_widget_transform(_current_mode(), wid, nx, ny, float(cur["scale"]), float(cur["opacity"]))
		customizer.apply_to_controls(_current_mode(), {wid: ctrl}, vp)


func _on_editor_scale_changed(val: float) -> void:
	if selected_widget_id.is_empty():
		return
	var mode := _current_mode()
	var cur: Dictionary = customizer.get_mode_layout(mode)[selected_widget_id]
	customizer.set_widget_transform(mode, selected_widget_id, float(cur["nx"]), float(cur["ny"]), val, float(cur["opacity"]))
	customizer.apply_to_controls(mode, {selected_widget_id: widgets[selected_widget_id]}, get_viewport().get_visible_rect().size)


func _on_editor_opacity_changed(val: float) -> void:
	if selected_widget_id.is_empty():
		return
	var mode := _current_mode()
	var cur: Dictionary = customizer.get_mode_layout(mode)[selected_widget_id]
	customizer.set_widget_transform(mode, selected_widget_id, float(cur["nx"]), float(cur["ny"]), float(cur["scale"]), val)
	customizer.apply_to_controls(mode, {selected_widget_id: widgets[selected_widget_id]}, get_viewport().get_visible_rect().size)


func has_active_ride_touches() -> bool:
	return _kick_dragging or (not _active_slider_touches.is_empty()) or (not _active_hold_touches.is_empty())


var view_rig: CockpitAnimator
var look_touch := -1

func _unhandled_input(event: InputEvent) -> void:
	if edit_mode or not visible or not is_instance_valid(view_rig):
		return
	if event is InputEventScreenTouch and event.pressed and look_touch == -1:
		look_touch = event.index
		view_rig.looking = true

func _input(event: InputEvent) -> void:
	if edit_mode or not visible or (_root != null and not _root.is_visible_in_tree()):
		return

	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.index == look_touch and (not st.pressed or st.canceled):
			look_touch = -1
			view_rig.looking = false
		if st.canceled:
			if _handle_touch_release(st.index):
				get_viewport().set_input_as_handled()
		elif st.pressed:
			if _handle_touch_press(st.index, st.position):
				get_viewport().set_input_as_handled()
		else:
			if _handle_touch_release(st.index):
				get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == look_touch:
			view_rig.drag_view(sd.relative)
			get_viewport().set_input_as_handled()
		elif _handle_touch_drag(sd.index, sd.position):
			get_viewport().set_input_as_handled()
	elif not _emulate_touch_from_mouse:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			var mb := event as InputEventMouseButton
			if mb.pressed:
				if _handle_touch_press(-100, mb.position):
					get_viewport().set_input_as_handled()
			else:
				if _handle_touch_release(-100):
					get_viewport().set_input_as_handled()
		elif event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			if _handle_touch_drag(-100, mm.position):
				get_viewport().set_input_as_handled()


func _get_slider_for_id(slider_id: String) -> VSlider:
	match slider_id:
		"ClutchSlider":
			return _clutch_slider
		"ThrottleSlider":
			return _throttle_slider
		"FrontBrakeSlider":
			return _fbrake_slider
		_:
			return null


func _update_slider_from_y(slider_id: String, global_y: float) -> void:
	var slider := _get_slider_for_id(slider_id)
	if slider == null:
		return
	var rect := slider.get_global_rect()
	var pad := clampf(rect.size.y * 0.06, 4.0, 10.0)
	var val := 1.0 - clampf((global_y - (rect.position.y + pad)) / maxf(rect.size.y - 2.0 * pad, 1.0), 0.0, 1.0)
	slider.value = val


func _claim_slider_touch(touch_idx: int, slider_id: String, global_y: float) -> void:
	for existing_idx: int in _active_slider_touches.keys():
		if _active_slider_touches[existing_idx] == slider_id:
			_active_slider_touches.erase(existing_idx)
	_active_slider_touches[touch_idx] = slider_id
	_update_slider_from_y(slider_id, global_y)


func _handle_touch_press(touch_idx: int, pos: Vector2) -> bool:
	# 1. Kick-start swipe track
	if _kick_track != null and _kick_track.is_visible_in_tree() and bike_body != null:
		if _kick_track.get_global_rect().grow(6.0).has_point(pos):
			_kick_touch_index = touch_idx
			_kick_dragging = true
			_kick_drag_start_y = pos.y
			_kick_drag_start_ms = Time.get_ticks_msec()
			_kick_bar.value = 0.0
			return true

	# 2. Clutch quick PULL button (checked before ClutchSlider container)
	if _clutch_pull_btn != null and _clutch_pull_btn.is_visible_in_tree():
		if _clutch_pull_btn.get_global_rect().grow(4.0).has_point(pos):
			for existing_idx: int in _active_slider_touches.keys():
				if _active_slider_touches[existing_idx] == "ClutchSlider":
					_active_slider_touches.erase(existing_idx)
			_clutch_slider.value = 1.0
			return true

	# 3. Multi-touch analog sliders (full widget container bounds, excluding PULL button handled above)
	for sid: String in ["ClutchSlider", "ThrottleSlider", "FrontBrakeSlider"]:
		var box := widgets.get(sid) as Control
		if box != null and box.is_visible_in_tree():
			if box.get_global_rect().grow(3.0).has_point(pos):
				_claim_slider_touch(touch_idx, sid, pos.y)
				return true

	# 4. Multi-touch hold buttons (Steering, Rear Brake, Horn, Self Start, Shoulder Check)
	for pair: Array in [
		["steer_left", _btn_steer_l],
		["steer_right", _btn_steer_r],
		["rear_brake", _rbrk_btn],
		["horn", _horn_btn],
		["reverse_walk", _rev_walk_btn],
		["self_start", _start_btn],
		["look_left", _sc_l_btn],
		["look_right", _sc_r_btn],
	]:
		var action_id: String = str(pair[0])
		var btn: Button = pair[1] as Button
		if btn != null and btn.is_visible_in_tree() and not btn.disabled:
			if btn.get_global_rect().grow(6.0).has_point(pos):
				_active_hold_touches[touch_idx] = action_id
				_sync_hold_inputs()
				return true

	# 5. Multi-touch tap buttons (Gear +/-, Recenter Tilt)
	if _g_up_btn != null and _g_up_btn.is_visible_in_tree() and _g_up_btn.get_global_rect().grow(6.0).has_point(pos):
		if bike_body != null and bike_body.drivetrain != null:
			bike_body.drivetrain.shift_up()
		return true
	if _g_dn_btn != null and _g_dn_btn.is_visible_in_tree() and _g_dn_btn.get_global_rect().grow(6.0).has_point(pos):
		if bike_body != null and bike_body.drivetrain != null:
			bike_body.drivetrain.shift_down()
		return true
	if _recenter_btn != null and _recenter_btn.is_visible_in_tree() and _recenter_btn.get_global_rect().grow(6.0).has_point(pos):
		if input_ctrl != null:
			input_ctrl.recenter_tilt()
		return true

	# 6. Secondary-finger taps (touch_idx > 0) on switchgear / view / kick-unfold / warp buttons
	if touch_idx > 0:
		for btn: Button in _secondary_tap_buttons:
			if btn != null and btn.is_visible_in_tree() and not btn.disabled and btn.get_global_rect().grow(4.0).has_point(pos):
				btn.pressed.emit()
				return true
		if _zone_warp_btn != null and _zone_warp_btn.is_visible_in_tree() and _zone_warp_btn.get_global_rect().grow(4.0).has_point(pos):
			_zone_warp_btn.pressed.emit()
			return true
		if _zone_warp_drawer != null and _zone_warp_drawer.visible:
			for zb: Button in _zone_warp_buttons.values():
				if zb != null and zb.is_visible_in_tree() and zb.get_global_rect().grow(2.0).has_point(pos):
					zb.pressed.emit()
					return true

	return false


func _handle_touch_drag(touch_idx: int, pos: Vector2) -> bool:
	if _kick_dragging and touch_idx == _kick_touch_index:
		var dy: float = maxf(0.0, pos.y - _kick_drag_start_y)
		_kick_bar.value = clampf(dy / 48.0, 0.0, 1.0)
		return true

	if _active_slider_touches.has(touch_idx):
		var sid: String = str(_active_slider_touches[touch_idx])
		_update_slider_from_y(sid, pos.y)
		return true

	return false


func _handle_touch_release(touch_idx: int) -> bool:
	var handled := false
	if _kick_dragging and touch_idx == _kick_touch_index:
		_kick_dragging = false
		_kick_touch_index = -999
		_finish_kick_swipe_bar()
		handled = true

	if _active_slider_touches.has(touch_idx):
		var sid: String = str(_active_slider_touches[touch_idx])
		_active_slider_touches.erase(touch_idx)
		if sid == "ThrottleSlider" and _throttle_slider != null:
			_throttle_slider.value = 0.0
			if input_ctrl != null:
				input_ctrl.hud_throttle = 0.0
		elif sid == "FrontBrakeSlider" and _fbrake_slider != null:
			_fbrake_slider.value = 0.0
			if input_ctrl != null:
				input_ctrl.hud_front_brake = 0.0
		handled = true

	if _active_hold_touches.has(touch_idx):
		_active_hold_touches.erase(touch_idx)
		_sync_hold_inputs()
		handled = true

	return handled


func _sync_hold_inputs() -> void:
	var held := _active_hold_touches.values()
	var s_l := held.has("steer_left")
	var s_r := held.has("steer_right")
	var r_brk := held.has("rear_brake")
	var horn := held.has("horn")
	var rev_walk := held.has("reverse_walk")
	var start := held.has("self_start")
	var look_l := held.has("look_left")
	var look_r := held.has("look_right")

	if input_ctrl != null:
		input_ctrl.touch_steer_left = s_l
		input_ctrl.touch_steer_right = s_r
		input_ctrl.hud_rear_brake = 1.0 if r_brk else 0.0
		input_ctrl.hud_horn = horn
		input_ctrl.hud_reverse_walk = rev_walk
		input_ctrl.hud_self_start = start

	var sc_dir := (-1 if look_l else 0) + (1 if look_r else 0)
	if sc_dir != _last_shoulder_dir:
		_last_shoulder_dir = sc_dir
		shoulder_check_changed.emit(sc_dir)

	_set_btn_active(_btn_steer_l, s_l, COL_SAFFRON)
	_set_btn_active(_btn_steer_r, s_r, COL_SAFFRON)
	_set_btn_active(_rbrk_btn, r_brk, COL_RED)
	_set_btn_active(_horn_btn, horn, COL_SAFFRON)
	_set_btn_active(_rev_walk_btn, rev_walk, COL_SAFFRON)
	_set_btn_active(_start_btn, start, COL_GREEN)
	_set_btn_active(_sc_l_btn, look_l, COL_SAFFRON)
	_set_btn_active(_sc_r_btn, look_r, COL_SAFFRON)


func reset_for_restart() -> void:
	_reset_all_touch_inputs()
	if _clutch_slider != null:
		_clutch_slider.value = 1.0
	if input_ctrl != null:
		input_ctrl.hud_clutch_pulled = 1.0
		input_ctrl.hud_throttle = 0.0
		input_ctrl.hud_front_brake = 0.0
		input_ctrl.hud_rear_brake = 0.0
		input_ctrl.hud_horn = false
		input_ctrl.hud_self_start = false
		input_ctrl.hud_reverse_walk = false
	_coach_timer = 0.0
	if _coach_panel != null:
		_coach_panel.visible = false
	if _coach_lbl != null:
		_coach_lbl.text = ""
	if _zone_warp_drawer != null:
		_zone_warp_drawer.visible = false
	_preride_manual_override = 0
	_preride_collapse_timer = 0.0
	_preride_expand_timer = 0.0
	_set_preride_collapsed(false)
	_recenter_feedback_timer = 0.0
	_last_drawn_clutch = -1.0
	_last_drawn_throttle = -1.0
	_last_drawn_fbrake = -1.0


func _reset_all_touch_inputs() -> void:
	look_touch = -1
	if is_instance_valid(view_rig):
		view_rig.looking = false
	_active_slider_touches.clear()
	_active_hold_touches.clear()
	_kick_dragging = false
	_kick_touch_index = -999
	if _kick_bar != null:
		_kick_bar.value = 0.0
	if _throttle_slider != null:
		_throttle_slider.value = 0.0
	if _fbrake_slider != null:
		_fbrake_slider.value = 0.0
	if input_ctrl != null:
		input_ctrl.hud_throttle = 0.0
		input_ctrl.hud_front_brake = 0.0
	_sync_hold_inputs()


func _has_active_slider(slider_id: String) -> bool:
	return _active_slider_touches.values().has(slider_id)


func _finish_kick_swipe_bar() -> void:
	var progress: float = _kick_bar.value if _kick_bar != null else 0.0
	var dt_s := maxf(0.04, (Time.get_ticks_msec() - _kick_drag_start_ms) * 0.001)
	var swipe_vel := clampf(progress / (dt_s * 1.6), 0.0, 1.2)
	if progress > 0.20 and bike_body != null:
		bike_body.drivetrain.unfold_kick_lever(true)
		bike_body.trigger_kick_start(swipe_vel)
	if _kick_bar != null:
		_kick_bar.value = 0.0


func _on_coach_feedback(_code: String, message: String) -> void:
	_coach_lbl.text = message
	_coach_timer = 4.2
	_coach_panel.visible = true


func _update_clutch_needle_and_fills(dt: Drivetrain) -> void:
	_clutch_free_end = dt.config.clutch_free_play_end if dt != null and dt.config != null else 0.30
	_clutch_bite_end = dt.config.clutch_bite_end if dt != null and dt.config != null else 0.65
	var pulled := dt.clutch_lever_pulled if dt != null else (_clutch_slider.value if _clutch_slider != null else 1.0)
	_clutch_release_val = clampf(1.0 - pulled, 0.0, 1.0)
	var in_bite := (_clutch_release_val > _clutch_free_end and _clutch_release_val < _clutch_bite_end)
	_clutch_in_gear_bite = in_bite and dt != null and dt.current_gear != 0 and dt.engine_running

	if _clutch_zone_lbl != null:
		if in_bite:
			_clutch_zone_lbl.text = "BITE %d%%" % int(roundf(_clutch_release_val * 100.0))
			_clutch_zone_lbl.add_theme_color_override("font_color", COL_GREEN if _clutch_in_gear_bite else COL_SAFFRON)
		elif _clutch_release_val <= _clutch_free_end:
			_clutch_zone_lbl.text = "CLUTCH"
			_clutch_zone_lbl.add_theme_color_override("font_color", COL_TEXT)
		else:
			_clutch_zone_lbl.text = "ENG %d%%" % int(roundf(_clutch_release_val * 100.0))
			_clutch_zone_lbl.add_theme_color_override("font_color", COL_SAFFRON)

	if not edit_mode:
		var c_border := COL_GREEN if _clutch_in_gear_bite else (COL_SAFFRON if _has_active_slider("ClutchSlider") else Color(1.0, 1.0, 1.0, 0.14))
		if _slider_border_cache.get("ClutchSlider", Color(-1, -1, -1)) != c_border:
			_slider_border_cache["ClutchSlider"] = c_border
			var c_sb := _widget_styles.get("ClutchSlider") as StyleBoxFlat
			if c_sb != null:
				c_sb.border_color = c_border

		var t_border := COL_SAFFRON if _has_active_slider("ThrottleSlider") else Color(1.0, 1.0, 1.0, 0.14)
		if _slider_border_cache.get("ThrottleSlider", Color(-1, -1, -1)) != t_border:
			_slider_border_cache["ThrottleSlider"] = t_border
			var t_sb := _widget_styles.get("ThrottleSlider") as StyleBoxFlat
			if t_sb != null:
				t_sb.border_color = t_border

		var fb_border := COL_RED if _has_active_slider("FrontBrakeSlider") else Color(1.0, 1.0, 1.0, 0.14)
		if _slider_border_cache.get("FrontBrakeSlider", Color(-1, -1, -1)) != fb_border:
			_slider_border_cache["FrontBrakeSlider"] = fb_border
			var fb_sb := _widget_styles.get("FrontBrakeSlider") as StyleBoxFlat
			if fb_sb != null:
				fb_sb.border_color = fb_border

	# Redraw analog telemetry canvases only when values/state actually change
	var tv: float = _throttle_slider.value if _throttle_slider != null else 0.0
	var fbv: float = _fbrake_slider.value if _fbrake_slider != null else 0.0
	if _clutch_bar_canvas != null and (absf(_clutch_release_val - _last_drawn_clutch) > 0.004 or _clutch_in_gear_bite != _last_drawn_clutch_bite):
		_last_drawn_clutch = _clutch_release_val
		_last_drawn_clutch_bite = _clutch_in_gear_bite
		_clutch_bar_canvas.queue_redraw()
	if _throttle_bar_canvas != null and absf(tv - _last_drawn_throttle) > 0.004:
		_last_drawn_throttle = tv
		_throttle_bar_canvas.queue_redraw()
	if _fbrake_bar_canvas != null and absf(fbv - _last_drawn_fbrake) > 0.004:
		_last_drawn_fbrake = fbv
		_fbrake_bar_canvas.queue_redraw()


func _process(delta: float) -> void:
	_ensure_input_signals()

	var chase_active := _is_chase_camera_active()
	if chase_active != _last_chase_cam_active:
		_last_chase_cam_active = chase_active
		call_deferred("_apply_current_layout")

	if _fps_panel != null and _fps_panel.visible and _fps_lbl != null:
		var fps := int(Engine.get_frames_per_second())
		_fps_lbl.text = "%d FPS" % fps
		var fps_col := COL_GREEN if fps >= 50 else (COL_SAFFRON if fps >= 30 else COL_RED)
		_fps_lbl.add_theme_color_override("font_color", fps_col)

	if not edit_mode:
		if not _has_active_slider("ThrottleSlider") and _throttle_slider != null and _throttle_slider.value != 0.0:
			_throttle_slider.value = 0.0
			if input_ctrl != null:
				input_ctrl.hud_throttle = 0.0
		if not _has_active_slider("FrontBrakeSlider") and _fbrake_slider != null and _fbrake_slider.value != 0.0:
			_fbrake_slider.value = 0.0
			if input_ctrl != null:
				input_ctrl.hud_front_brake = 0.0
	else:
		if not selected_widget_id.is_empty():
			_edit_pulse_t += delta * 4.5
			_update_widget_edit_styles(0.5 + 0.5 * sin(_edit_pulse_t))

	if _recenter_feedback_timer > 0.0:
		_recenter_feedback_timer -= delta
		if _recenter_feedback_timer <= 0.0 and _recenter_btn != null:
			var lbl := _recenter_btn.get_node_or_null("PillLbl") as Label
			if lbl != null:
				lbl.text = "RECENTER"
			_set_btn_active(_recenter_btn, false, COL_SAFFRON)

	if input_ctrl != null:
		match int(input_ctrl.control_mode):
			InputController.ControlMode.TILT_GYRO:
				_dash_mode_short = "TILT"
			InputController.ControlMode.DUAL_THUMB:
				_dash_mode_short = "THUMB"
			_:
				_dash_mode_short = "CLAW"

	if _coach_timer > 0.0:
		_coach_timer -= delta
		if _coach_timer <= 0.0:
			_coach_panel.visible = false

	if bike_body == null or bike_body.drivetrain == null:
		_update_clutch_needle_and_fills(null)
		if _dash_canvas != null:
			_dash_canvas.queue_redraw()
		return
	var dt := bike_body.drivetrain

	if _free_roam_active:
		var live_zone: String = WorldBuilder.get_zone_for_position(bike_body.global_position)
		if live_zone != _free_roam_zone_id:
			_free_roam_zone_id = live_zone
			if _lesson_title_lbl != null:
				_lesson_title_lbl.text = _format_zone_title(live_zone)

	# Sync Patna & Marine Drive live MiniMap visibility, mode & coordinate origin
	if _minimap != null:
		var map_origin := Vector3.ZERO
		var show_mm := false
		var m_mode := "patna"
		if _free_roam_active and _free_roam_zone_id == "DaldaliGali":
			map_origin = WorldBuilder.FREE_ROAM_DALDALI_ORIGIN
			show_mm = true
			m_mode = "patna"
		elif _free_roam_active and (_free_roam_zone_id == "MarineDrive" or _free_roam_zone_id == "IndianHighway"):
			map_origin = WorldBuilder.FREE_ROAM_MARINE_DRIVE_ORIGIN
			show_mm = true
			m_mode = "marine_drive"
		elif not _free_roam_active and get_tree() != null:
			if get_tree().root.find_child("MarineDriveWorld", true, false) != null:
				map_origin = Vector3.ZERO
				show_mm = true
				m_mode = "marine_drive"
			elif get_tree().root.find_child("PatnaDaldaliWorld", true, false) != null:
				map_origin = Vector3.ZERO
				show_mm = true
				m_mode = "patna"
		if _minimap.bike_body != bike_body:
			_minimap.bike_body = bike_body
		if _minimap.map_active != show_mm or _minimap.map_origin != map_origin or _minimap.map_mode != m_mode:
			_minimap.set_map_context(map_origin, show_mm, _free_roam_active, m_mode)

	_dash_speed_kmh = bike_body.speed_kmh
	_dash_gear_label = dt.get_gear_label()
	_dash_gear_num = dt.current_gear
	_dash_rpm = dt.engine_rpm
	_dash_max_rpm = dt.config.max_rpm if dt.config != null else 9200.0
	_dash_stall_rpm = dt.config.stall_rpm if dt.config != null else 820.0
	_dash_stall_risk = dt.stall_risk
	_dash_engine_running = dt.engine_running
	_dash_ignition_on = dt.ignition_on
	_dash_kill_run = dt.kill_switch_run
	_dash_stand_down = dt.side_stand_down
	_dash_in_bite = dt.in_biting_zone
	_dash_ind_left = bike_body.left_indicator_on and bike_body.indicator_blink_state
	_dash_ind_right = bike_body.right_indicator_on and bike_body.indicator_blink_state
	_dash_high_beam = bike_body.headlight_high_beam
	if _dash_canvas != null:
		_dash_canvas.queue_redraw()

	for g_key: int in _gear_ladder_labels.keys():
		var gl := _gear_ladder_labels[g_key] as Label
		if gl == null:
			continue
		if g_key == dt.current_gear:
			gl.add_theme_color_override("font_color", COL_GREEN if dt.current_gear == 0 else COL_SAFFRON)
		else:
			gl.add_theme_color_override("font_color", Color(0.45, 0.49, 0.56, 0.78))

	_update_clutch_needle_and_fills(dt)

	# Defensive watchdog: never leave root hidden during active riding
	if _root != null and not _root.visible:
		push_warning("CockpitHUD: _root unexpectedly hidden; restoring visibility.")
		_root.visible = true

	# Pre-ride cluster hysteresis: prevents STAND/KEY/RUN/HOLD bar from flickering on/off during slow U-turns
	var systems_ready: bool = dt.engine_running and not dt.side_stand_down and dt.ignition_on and dt.kill_switch_run
	if not systems_ready:
		_preride_collapse_timer = 0.0
		_preride_expand_timer += delta
		if _preride_manual_override == -1:
			_preride_manual_override = 0
		if not edit_mode and _preride_manual_override == 0:
			_set_preride_collapsed(false)
	elif not edit_mode and _preride_manual_override == 0:
		if not _preride_collapsed:
			_preride_expand_timer = 0.0
			if bike_body.speed_kmh > 14.0:
				_preride_collapse_timer += delta
				if _preride_collapse_timer >= 1.5:
					_set_preride_collapsed(true)
			else:
				_preride_collapse_timer = maxf(0.0, _preride_collapse_timer - delta * 2.0)
		else:
			_preride_collapse_timer = 0.0
			if bike_body.speed_kmh < 1.5:
				_preride_expand_timer += delta
				if _preride_expand_timer >= 0.8:
					_set_preride_collapsed(false)
			else:
				_preride_expand_timer = 0.0

	_set_btn_active(_ind_l_btn, bike_body.left_indicator_on and bike_body.indicator_blink_state, COL_SAFFRON)
	_set_btn_active(_ind_r_btn, bike_body.right_indicator_on and bike_body.indicator_blink_state, COL_SAFFRON)
	_set_btn_active(_pass_btn, bike_body.headlight_high_beam, COL_BLUE)

	_set_btn_active(_stand_btn, dt.side_stand_down, COL_RED)
	_set_btn_active(_ign_btn, dt.ignition_on, COL_GREEN)
	_set_btn_active(_kill_btn, not dt.kill_switch_run, COL_RED)
	_set_btn_active(_kick_unfold_btn, dt.kick_lever_unfolded, COL_SAFFRON)

	var stand_lbl := _stand_btn.find_child("SubLbl", true, false) as Label
	if stand_lbl != null: stand_lbl.text = "DN" if dt.side_stand_down else "UP"
	var ign_lbl := _ign_btn.find_child("SubLbl", true, false) as Label
	if ign_lbl != null: ign_lbl.text = "ON" if dt.ignition_on else "OFF"
	var kill_lbl := _kill_btn.find_child("SubLbl", true, false) as Label
	if kill_lbl != null: kill_lbl.text = "RUN" if dt.kill_switch_run else "KILL"

	_start_btn.disabled = dt.config.kick_only_mode
