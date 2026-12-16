class_name CockpitHUD
extends CanvasLayer

## Full mobile motorcycle HUD: Analog Clutch (with Biting Zone highlight),
## 1-N-2-3-4-5 Gears, Analog Throttle/Front-Brake, Rear Brake Pedal,
## Interactive Kick-Start Swipe, Switchgear (Horn, Indicators, Pass, Ignition,
## Kill Switch, Side Stand), Live Instrument Overlay, Riding Coach Toast,
## 4-Finger Claw / Dual-Thumb / Tilt mode switching, and Drag+Resize HUD Editor.

signal open_settings_requested()
signal exit_to_menu_requested()
signal camera_toggle_requested()
signal shoulder_check_changed(dir: int)
signal mode_changed(new_mode: int)

@export var bike_body: MotorcycleBody
@export var input_ctrl: InputController

var customizer: HUDCustomizer = HUDCustomizer.new()
var widgets: Dictionary = {} # widget_id -> Control
var edit_mode: bool = false
var selected_widget_id: String = ""
var _dragging_widget_id: String = ""
var _drag_offset: Vector2 = Vector2.ZERO

# Interactive control references
var _clutch_slider: VSlider
var _throttle_slider: VSlider
var _fbrake_slider: VSlider
var _gear_lbl: Label
var _speed_lbl: Label
var _rpm_bar: ProgressBar
var _bite_badge: Label
var _coach_panel: PanelContainer
var _coach_lbl: Label
var _coach_timer: float = 0.0

# Status telltales
var _ind_l_btn: Button
var _ind_r_btn: Button
var _ign_btn: Button
var _kill_btn: Button
var _stand_btn: Button
var _start_btn: Button
var _kick_panel: PanelContainer
var _kick_track: Control
var _kick_bar: ProgressBar
var _kick_hint: Label
var _kick_drag_start_y: float = 0.0
var _kick_drag_start_ms: int = 0
var _kick_dragging: bool = false

# Editor overlay
var _editor_bar: PanelContainer
var _editor_sel_lbl: Label
var _editor_scale_slider: HSlider
var _editor_opacity_slider: HSlider

# Lesson / RTO status strip
var _lesson_banner: PanelContainer
var _lesson_title_lbl: Label
var _lesson_objective_lbl: Label

var _root: Control
var _throttle_touch_active: bool = false
var _fbrake_touch_active: bool = false


func _ready() -> void:
	layer = 10
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_build_top_cluster_and_coach()
	_build_widgets()
	_build_editor_bar()

	if bike_body != null:
		bike_body.coach_feedback.connect(_on_coach_feedback)

	for mode in [InputController.ControlMode.TILT_GYRO, InputController.ControlMode.DUAL_THUMB, InputController.ControlMode.CLAW_4F]:
		customizer.load_mode(mode)

	get_viewport().size_changed.connect(_apply_current_layout)
	call_deferred("_apply_current_layout")


func set_coach_visible(visible_flag: bool) -> void:
	if _coach_panel != null:
		_coach_panel.visible = visible_flag and _coach_timer > 0.0


func set_lesson_status(title: String, objective: String) -> void:
	if _lesson_banner == null:
		return
	_lesson_banner.visible = not title.is_empty()
	_lesson_title_lbl.text = title
	_lesson_objective_lbl.text = objective


func _build_top_cluster_and_coach() -> void:
	# Compact Digital/Analog Instrument Strip at Top Center
	var dash := PanelContainer.new()
	dash.set_anchors_preset(Control.PRESET_CENTER_TOP)
	dash.position = Vector2(-210, 8)
	dash.custom_minimum_size = Vector2(420, 64)
	dash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.08, 0.11, 0.82)
	style.set_corner_radius_all(10)
	dash.add_theme_stylebox_override("panel", style)
	_root.add_child(dash)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 18)
	dash.add_child(hbox)

	_speed_lbl = Label.new()
	_speed_lbl.text = "0 km/h"
	_speed_lbl.add_theme_font_size_override("font_size", 22)
	hbox.add_child(_speed_lbl)

	_gear_lbl = Label.new()
	_gear_lbl.text = "N"
	_gear_lbl.add_theme_font_size_override("font_size", 26)
	_gear_lbl.add_theme_color_override("font_color", Color(0.25, 0.95, 0.45))
	hbox.add_child(_gear_lbl)

	var rpm_box := VBoxContainer.new()
	rpm_box.custom_minimum_size = Vector2(140, 40)
	hbox.add_child(rpm_box)
	_rpm_bar = ProgressBar.new()
	_rpm_bar.max_value = 9200.0
	_rpm_bar.custom_minimum_size = Vector2(140, 18)
	_rpm_bar.show_percentage = false
	rpm_box.add_child(_rpm_bar)

	_bite_badge = Label.new()
	_bite_badge.text = "IDLE"
	_bite_badge.add_theme_font_size_override("font_size", 12)
	_bite_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rpm_box.add_child(_bite_badge)

	# Lesson Objective Banner (Top Left)
	_lesson_banner = PanelContainer.new()
	_lesson_banner.position = Vector2(14, 10)
	_lesson_banner.custom_minimum_size = Vector2(280, 56)
	_lesson_banner.visible = false
	_lesson_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lesson_banner.add_theme_stylebox_override("panel", style)
	_root.add_child(_lesson_banner)

	var l_vbox := VBoxContainer.new()
	_lesson_banner.add_child(l_vbox)
	_lesson_title_lbl = Label.new()
	_lesson_title_lbl.add_theme_font_size_override("font_size", 13)
	_lesson_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.82, 0.25))
	l_vbox.add_child(_lesson_title_lbl)
	_lesson_objective_lbl = Label.new()
	_lesson_objective_lbl.add_theme_font_size_override("font_size", 12)
	_lesson_objective_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l_vbox.add_child(_lesson_objective_lbl)

	# Riding Coach Toast (below Instrument Strip)
	_coach_panel = PanelContainer.new()
	_coach_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_coach_panel.position = Vector2(-260, 80)
	_coach_panel.custom_minimum_size = Vector2(520, 48)
	_coach_panel.visible = false
	_coach_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cstyle := StyleBoxFlat.new()
	cstyle.bg_color = Color(0.58, 0.14, 0.08, 0.90)
	cstyle.set_corner_radius_all(8)
	_coach_panel.add_theme_stylebox_override("panel", cstyle)
	_root.add_child(_coach_panel)

	_coach_lbl = Label.new()
	_coach_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_coach_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_coach_lbl.add_theme_font_size_override("font_size", 15)
	_coach_panel.add_child(_coach_lbl)


func _make_widget_box(id: String, min_size: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = id
	p.size = min_size
	p.custom_minimum_size = min_size
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.10, 0.14, 0.72)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(0.35, 0.42, 0.52, 0.55)
	sb.set_corner_radius_all(10)
	p.add_theme_stylebox_override("panel", sb)
	p.gui_input.connect(_on_widget_gui_input.bind(id))
	_root.add_child(p)
	widgets[id] = p
	return p


func _build_widgets() -> void:
	# 1. Analog Clutch Slider (with green Biting Zone band)
	var clutch_box := _make_widget_box("ClutchSlider", Vector2(78, 220))
	var c_v := VBoxContainer.new()
	c_v.alignment = BoxContainer.ALIGNMENT_CENTER
	clutch_box.add_child(c_v)
	var c_lbl := Label.new()
	c_lbl.text = "CLUTCH"
	c_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c_lbl.add_theme_font_size_override("font_size", 11)
	c_v.add_child(c_lbl)

	var c_row := HBoxContainer.new()
	c_row.alignment = BoxContainer.ALIGNMENT_CENTER
	c_v.add_child(c_row)
	# Visual Biting Zone guide strip beside slider
	var zone_bar := ColorRect.new()
	zone_bar.custom_minimum_size = Vector2(10, 150)
	zone_bar.color = Color(0.18, 0.18, 0.22, 0.9)
	c_row.add_child(zone_bar)
	var bite_band := ColorRect.new()
	bite_band.color = Color(0.18, 0.88, 0.35, 0.92)
	bite_band.position = Vector2(0, 52) # 30%-65% release window
	bite_band.size = Vector2(10, 52)
	zone_bar.add_child(bite_band)

	_clutch_slider = VSlider.new()
	_clutch_slider.min_value = 0.0
	_clutch_slider.max_value = 1.0
	_clutch_slider.step = 0.01
	_clutch_slider.value = 1.0 # Start pulled in safely
	_clutch_slider.custom_minimum_size = Vector2(46, 150)
	_clutch_slider.value_changed.connect(func(v: float):
		if not edit_mode and input_ctrl != null:
			input_ctrl.hud_clutch_pulled = v
	)
	c_row.add_child(_clutch_slider)

	var quick_pull := Button.new()
	quick_pull.text = "PULL"
	quick_pull.add_theme_font_size_override("font_size", 11)
	quick_pull.pressed.connect(func():
		if not edit_mode:
			_clutch_slider.value = 1.0
	)
	c_v.add_child(quick_pull)

	# 2. Gear Up / Down Buttons
	var gear_box := _make_widget_box("GearButtons", Vector2(74, 150))
	var g_v := VBoxContainer.new()
	g_v.alignment = BoxContainer.ALIGNMENT_CENTER
	gear_box.add_child(g_v)
	var g_up := Button.new()
	g_up.text = "GEAR +"
	g_up.custom_minimum_size = Vector2(64, 58)
	g_up.pressed.connect(func():
		if not edit_mode and bike_body != null:
			bike_body.drivetrain.shift_up()
	)
	g_v.add_child(g_up)
	var g_dn := Button.new()
	g_dn.text = "GEAR -"
	g_dn.custom_minimum_size = Vector2(64, 58)
	g_dn.pressed.connect(func():
		if not edit_mode and bike_body != null:
			bike_body.drivetrain.shift_down()
	)
	g_v.add_child(g_dn)

	# 3. Touch / Claw Steering Pad
	var steer_box := _make_widget_box("SteerButtons", Vector2(184, 86))
	var s_h := HBoxContainer.new()
	s_h.alignment = BoxContainer.ALIGNMENT_CENTER
	s_h.add_theme_constant_override("separation", 12)
	steer_box.add_child(s_h)
	var btn_l := Button.new()
	btn_l.text = "◄ L"
	btn_l.custom_minimum_size = Vector2(80, 70)
	btn_l.button_down.connect(func(): if not edit_mode and input_ctrl: input_ctrl.touch_steer_left = true)
	btn_l.button_up.connect(func(): if input_ctrl: input_ctrl.touch_steer_left = false)
	s_h.add_child(btn_l)
	var btn_r := Button.new()
	btn_r.text = "R ►"
	btn_r.custom_minimum_size = Vector2(80, 70)
	btn_r.button_down.connect(func(): if not edit_mode and input_ctrl: input_ctrl.touch_steer_right = true)
	btn_r.button_up.connect(func(): if input_ctrl: input_ctrl.touch_steer_right = false)
	s_h.add_child(btn_r)

	# 4. Analog Throttle Slider (spring-returns when released)
	var throt_box := _make_widget_box("ThrottleSlider", Vector2(78, 200))
	var t_v := VBoxContainer.new()
	throt_box.add_child(t_v)
	var t_lbl := Label.new()
	t_lbl.text = "GAS"
	t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t_lbl.add_theme_font_size_override("font_size", 11)
	t_v.add_child(t_lbl)
	_throttle_slider = VSlider.new()
	_throttle_slider.min_value = 0.0
	_throttle_slider.max_value = 1.0
	_throttle_slider.step = 0.01
	_throttle_slider.custom_minimum_size = Vector2(56, 162)
	_throttle_slider.drag_started.connect(func(): _throttle_touch_active = true)
	_throttle_slider.drag_ended.connect(func(_c): _throttle_touch_active = false; _throttle_slider.value = 0.0)
	_throttle_slider.value_changed.connect(func(v: float):
		if not edit_mode and input_ctrl != null:
			input_ctrl.hud_throttle = v
	)
	t_v.add_child(_throttle_slider)

	# 5. Analog Front Brake Slider (spring-returns when released)
	var fbrk_box := _make_widget_box("FrontBrakeSlider", Vector2(78, 170))
	var fb_v := VBoxContainer.new()
	fbrk_box.add_child(fb_v)
	var fb_lbl := Label.new()
	fb_lbl.text = "F.BRK"
	fb_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fb_lbl.add_theme_font_size_override("font_size", 11)
	fb_v.add_child(fb_lbl)
	_fbrake_slider = VSlider.new()
	_fbrake_slider.min_value = 0.0
	_fbrake_slider.max_value = 1.0
	_fbrake_slider.step = 0.01
	_fbrake_slider.custom_minimum_size = Vector2(56, 134)
	_fbrake_slider.drag_started.connect(func(): _fbrake_touch_active = true)
	_fbrake_slider.drag_ended.connect(func(_c): _fbrake_touch_active = false; _fbrake_slider.value = 0.0)
	_fbrake_slider.value_changed.connect(func(v: float):
		if not edit_mode and input_ctrl != null:
			input_ctrl.hud_front_brake = v
	)
	fb_v.add_child(_fbrake_slider)

	# 6. Rear Brake Foot Pedal
	var rbrk_box := _make_widget_box("RearBrakePedal", Vector2(88, 66))
	var rbrk_btn := Button.new()
	rbrk_btn.text = "REAR BRK"
	rbrk_btn.custom_minimum_size = Vector2(78, 54)
	rbrk_btn.button_down.connect(func(): if not edit_mode and input_ctrl: input_ctrl.hud_rear_brake = 1.0)
	rbrk_btn.button_up.connect(func(): if input_ctrl: input_ctrl.hud_rear_brake = 0.0)
	rbrk_box.add_child(rbrk_btn)

	# 7. Horn Button
	var horn_box := _make_widget_box("HornBtn", Vector2(76, 66))
	var hbtn := Button.new()
	hbtn.text = "HORN"
	hbtn.custom_minimum_size = Vector2(66, 54)
	hbtn.button_down.connect(func(): if not edit_mode and input_ctrl: input_ctrl.hud_horn = true)
	hbtn.button_up.connect(func(): if input_ctrl: input_ctrl.hud_horn = false)
	horn_box.add_child(hbtn)

	# 8. Switchgear Cluster (Indicators + Headlight Pass)
	var sw_box := _make_widget_box("SwitchCluster", Vector2(180, 58))
	var sw_h := HBoxContainer.new()
	sw_h.alignment = BoxContainer.ALIGNMENT_CENTER
	sw_box.add_child(sw_h)
	_ind_l_btn = Button.new()
	_ind_l_btn.text = "◄ IND"
	_ind_l_btn.pressed.connect(func():
		if not edit_mode and bike_body != null:
			bike_body.left_indicator_on = not bike_body.left_indicator_on
			if bike_body.left_indicator_on: bike_body.right_indicator_on = false
	)
	sw_h.add_child(_ind_l_btn)
	var pass_btn := Button.new()
	pass_btn.text = "PASS"
	pass_btn.pressed.connect(func():
		if not edit_mode and bike_body != null:
			bike_body.headlight_high_beam = not bike_body.headlight_high_beam
	)
	sw_h.add_child(pass_btn)
	_ind_r_btn = Button.new()
	_ind_r_btn.text = "IND ►"
	_ind_r_btn.pressed.connect(func():
		if not edit_mode and bike_body != null:
			bike_body.right_indicator_on = not bike_body.right_indicator_on
			if bike_body.right_indicator_on: bike_body.left_indicator_on = false
	)
	sw_h.add_child(_ind_r_btn)

	# 9. Ignition / Kill Switch / Side Stand / Self Start Cluster
	var ign_box := _make_widget_box("IgnitionCluster", Vector2(280, 56))
	var ig_h := HBoxContainer.new()
	ig_h.alignment = BoxContainer.ALIGNMENT_CENTER
	ign_box.add_child(ig_h)
	_stand_btn = Button.new()
	_stand_btn.text = "STAND:DN"
	_stand_btn.pressed.connect(func():
		if not edit_mode and bike_body != null:
			bike_body.drivetrain.set_side_stand(not bike_body.drivetrain.side_stand_down)
	)
	ig_h.add_child(_stand_btn)
	_ign_btn = Button.new()
	_ign_btn.text = "KEY:OFF"
	_ign_btn.pressed.connect(func():
		if not edit_mode and bike_body != null:
			bike_body.drivetrain.set_ignition(not bike_body.drivetrain.ignition_on)
	)
	ig_h.add_child(_ign_btn)
	_kill_btn = Button.new()
	_kill_btn.text = "RUN"
	_kill_btn.pressed.connect(func():
		if not edit_mode and bike_body != null:
			bike_body.drivetrain.set_kill_switch(not bike_body.drivetrain.kill_switch_run)
	)
	ig_h.add_child(_kill_btn)
	_start_btn = Button.new()
	_start_btn.text = "START"
	_start_btn.button_down.connect(func(): if not edit_mode and input_ctrl: input_ctrl.hud_self_start = true)
	_start_btn.button_up.connect(func(): if input_ctrl: input_ctrl.hud_self_start = false)
	ig_h.add_child(_start_btn)

	# 10. Interactive Kick-Start Widget (Unfold + Swipe Down)
	_kick_panel = _make_widget_box("KickStartWidget", Vector2(104, 118))
	var k_v := VBoxContainer.new()
	_kick_panel.add_child(k_v)
	var k_unfold := Button.new()
	k_unfold.text = "KICK LEVER"
	k_unfold.add_theme_font_size_override("font_size", 11)
	k_unfold.pressed.connect(func():
		if not edit_mode and bike_body != null:
			bike_body.drivetrain.unfold_kick_lever(not bike_body.drivetrain.kick_lever_unfolded)
	)
	k_v.add_child(k_unfold)

	_kick_track = Panel.new()
	_kick_track.custom_minimum_size = Vector2(92, 62)
	_kick_track.gui_input.connect(_on_kick_swipe_input)
	k_v.add_child(_kick_track)

	_kick_bar = ProgressBar.new()
	_kick_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_kick_bar.max_value = 1.0
	_kick_bar.show_percentage = false
	_kick_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_kick_track.add_child(_kick_bar)

	_kick_hint = Label.new()
	_kick_hint.text = "SWIPE ↓"
	_kick_hint.set_anchors_preset(Control.PRESET_CENTER)
	_kick_hint.position = Vector2(-34, -10)
	_kick_hint.add_theme_font_size_override("font_size", 12)
	_kick_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_kick_track.add_child(_kick_hint)

	# 11. View / Shoulder Check / Edit / Menu Cluster
	var view_box := _make_widget_box("ViewCluster", Vector2(236, 54))
	var vw_h := HBoxContainer.new()
	vw_h.alignment = BoxContainer.ALIGNMENT_CENTER
	view_box.add_child(vw_h)

	var sc_l := Button.new()
	sc_l.text = "LOOK L"
	sc_l.button_down.connect(func(): if not edit_mode: shoulder_check_changed.emit(-1))
	sc_l.button_up.connect(func(): shoulder_check_changed.emit(0))
	vw_h.add_child(sc_l)

	var cam_btn := Button.new()
	cam_btn.text = "CAM"
	cam_btn.pressed.connect(func(): if not edit_mode: camera_toggle_requested.emit())
	vw_h.add_child(cam_btn)

	var sc_r := Button.new()
	sc_r.text = "LOOK R"
	sc_r.button_down.connect(func(): if not edit_mode: shoulder_check_changed.emit(1))
	sc_r.button_up.connect(func(): shoulder_check_changed.emit(0))
	vw_h.add_child(sc_r)

	var cfg_btn := Button.new()
	cfg_btn.text = "⚙"
	cfg_btn.pressed.connect(func(): open_settings_requested.emit())
	vw_h.add_child(cfg_btn)


func _build_editor_bar() -> void:
	_editor_bar = PanelContainer.new()
	_editor_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_editor_bar.position = Vector2(-240, 82)
	_editor_bar.custom_minimum_size = Vector2(480, 112)
	_editor_bar.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.14, 0.22, 0.95)
	sb.border_width_all = 2
	sb.border_color = Color(0.25, 0.78, 1.0, 0.9)
	sb.set_corner_radius_all(10)
	_editor_bar.add_theme_stylebox_override("panel", sb)
	_root.add_child(_editor_bar)

	var v := VBoxContainer.new()
	_editor_bar.add_child(v)
	_editor_sel_lbl = Label.new()
	_editor_sel_lbl.text = "HUD EDIT MODE: Tap any button/slider to drag or resize"
	_editor_sel_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_editor_sel_lbl)

	var sliders := HBoxContainer.new()
	v.add_child(sliders)
	var sz_lbl := Label.new()
	sz_lbl.text = "Size:"
	sliders.add_child(sz_lbl)
	_editor_scale_slider = HSlider.new()
	_editor_scale_slider.min_value = HUDCustomizer.MIN_SCALE
	_editor_scale_slider.max_value = HUDCustomizer.MAX_SCALE
	_editor_scale_slider.step = 0.05
	_editor_scale_slider.custom_minimum_size = Vector2(140, 24)
	_editor_scale_slider.value_changed.connect(_on_editor_scale_changed)
	sliders.add_child(_editor_scale_slider)

	var op_lbl := Label.new()
	op_lbl.text = "Opacity:"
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
	v.add_child(btns)
	var reset_btn := Button.new()
	reset_btn.text = "Reset Mode Default"
	reset_btn.pressed.connect(func():
		var m := _current_mode()
		customizer.reset_mode_default(m)
		_apply_current_layout()
	)
	btns.add_child(reset_btn)

	var done_btn := Button.new()
	done_btn.text = "Save & Exit Editor"
	done_btn.pressed.connect(func(): set_edit_mode(false))
	btns.add_child(done_btn)


func set_edit_mode(enabled: bool) -> void:
	edit_mode = enabled
	_editor_bar.visible = enabled
	selected_widget_id = ""
	if not enabled:
		customizer.save_mode(_current_mode())
	for wid in widgets.keys():
		var ctrl := widgets[wid] as Control
		ctrl.visible = true if enabled else _should_show_widget(wid)


func _should_show_widget(wid: String) -> bool:
	if wid == "SteerButtons" and _current_mode() == InputController.ControlMode.TILT_GYRO:
		return false
	return true


func _current_mode() -> int:
	return input_ctrl.control_mode if input_ctrl != null else InputController.ControlMode.TILT_GYRO


func _apply_current_layout() -> void:
	var mode := _current_mode()
	var vp_size := get_viewport().get_visible_rect().size
	if vp_size.x <= 10.0:
		return
	customizer.apply_to_controls(mode, widgets, vp_size)
	for wid in widgets.keys():
		widgets[wid].visible = true if edit_mode else _should_show_widget(wid)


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
			_editor_sel_lbl.text = "Editing: %s (Drag anywhere)" % wid
			_editor_scale_slider.set_value_no_signal(float(cfg["scale"]))
			_editor_opacity_slider.set_value_no_signal(float(cfg["opacity"]))
		else:
			_dragging_widget_id = ""
	elif event is InputEventMouseMotion and _dragging_widget_id == wid:
		var vp := get_viewport().get_visible_rect().size
		var sc: float = ctrl.scale.x
		var new_pos: Vector2 = event.global_position + _drag_offset
		var nx := (new_pos.x + ctrl.size.x * sc * 0.5) / maxf(vp.x, 1.0)
		var ny := (new_pos.y + ctrl.size.y * sc * 0.5) / maxf(vp.y, 1.0)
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


func _on_kick_swipe_input(event: InputEvent) -> void:
	if edit_mode or bike_body == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_kick_dragging = true
			_kick_drag_start_y = event.position.y
			_kick_drag_start_ms = Time.get_ticks_msec()
			_kick_bar.value = 0.0
		elif _kick_dragging:
			_kick_dragging = false
			_finish_kick_swipe(event.position.y)
	elif event is InputEventMouseMotion and _kick_dragging:
		var dy: float = maxf(0.0, event.position.y - _kick_drag_start_y)
		_kick_bar.value = clampf(dy / 48.0, 0.0, 1.0)
	elif event is InputEventScreenTouch:
		if event.pressed:
			_kick_dragging = true
			_kick_drag_start_y = event.position.y
			_kick_drag_start_ms = Time.get_ticks_msec()
		elif _kick_dragging:
			_kick_dragging = false
			_finish_kick_swipe(event.position.y)


func _finish_kick_swipe(end_y: float) -> void:
	var dy: float = maxf(0.0, end_y - _kick_drag_start_y)
	var dt_s := maxf(0.04, (Time.get_ticks_msec() - _kick_drag_start_ms) * 0.001)
	var swipe_vel := clampf((dy / 48.0) / (dt_s * 1.6), 0.0, 1.2)
	if dy > 10.0:
		bike_body.drivetrain.unfold_kick_lever(true)
		bike_body.trigger_kick_start(swipe_vel)
	_kick_bar.value = 0.0


func _on_coach_feedback(_code: String, message: String) -> void:
	_coach_lbl.text = message
	_coach_timer = 4.2
	_coach_panel.visible = true


func _process(delta: float) -> void:
	if _coach_timer > 0.0:
		_coach_timer -= delta
		if _coach_timer <= 0.0:
			_coach_panel.visible = false

	if bike_body == null or bike_body.drivetrain == null:
		return
	var dt := bike_body.drivetrain

	_speed_lbl.text = "%d km/h" % int(roundf(bike_body.speed_kmh))
	_gear_lbl.text = dt.get_gear_label()
	_gear_lbl.add_theme_color_override("font_color", Color(0.25, 0.95, 0.45) if dt.current_gear == 0 else Color(0.95, 0.95, 0.98))
	_rpm_bar.value = dt.engine_rpm

	if not dt.engine_running:
		_bite_badge.text = "ENGINE OFF" if dt.ignition_on else "KEY OFF"
		_bite_badge.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
	elif dt.in_biting_zone and dt.current_gear != 0:
		_bite_badge.text = "BITING POINT!"
		_bite_badge.add_theme_color_override("font_color", Color(0.25, 1.0, 0.45))
	elif dt.stall_risk > 0.45:
		_bite_badge.text = "STALL RISK!"
		_bite_badge.add_theme_color_override("font_color", Color(1.0, 0.55, 0.15))
	else:
		_bite_badge.text = "%d RPM" % int(dt.engine_rpm)
		_bite_badge.add_theme_color_override("font_color", Color(0.8, 0.85, 0.92))

	_stand_btn.text = "STAND:DN" if dt.side_stand_down else "STAND:UP"
	_ign_btn.text = "KEY:ON" if dt.ignition_on else "KEY:OFF"
	_kill_btn.text = "RUN" if dt.kill_switch_run else "KILL!"
	_start_btn.disabled = dt.config.kick_only_mode
	_ind_l_btn.modulate = Color(1.0, 0.72, 0.1) if (bike_body.left_indicator_on and bike_body.indicator_blink_state) else Color.WHITE
	_ind_r_btn.modulate = Color(1.0, 0.72, 0.1) if (bike_body.right_indicator_on and bike_body.indicator_blink_state) else Color.WHITE
