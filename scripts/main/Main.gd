class_name Main
extends Node

## Top-level game coordinator: Main Menu, Lesson Select (including Official RTO
## License Test & Daldali Road Patna), Settings (Control Mode, Kick-Only Mode,
## HUD Layout Editor, Mirrors), Active Riding Session, and Debrief Scorecard.

var _menu_layer: CanvasLayer
var _settings_panel: PanelContainer
var _debrief_panel: PanelContainer
var _debrief_lbl: Label

var _world_container: Node3D
var _bike: MotorcycleBody
var _cockpit: CockpitAnimator
var _audio: BikeAudioController
var _input: InputController
var _hud: CockpitHUD
var _traffic: TrafficDirector
var _lessons: LessonManager
var _builder: WorldBuilder

var _selected_mode: int = InputController.ControlMode.TILT_GYRO
var _kick_only_override: bool = false
var _mirrors_enabled: bool = true
var _coach_enabled: bool = true
var _active_lesson_idx: int = 0


func _ready() -> void:
	_builder = WorldBuilder.new()
	add_child(_builder)

	_lessons = LessonManager.new()
	add_child(_lessons)
	_lessons.lesson_updated.connect(_on_lesson_updated)
	_lessons.lesson_completed.connect(_on_lesson_completed)

	_traffic = TrafficDirector.new()
	add_child(_traffic)

	_world_container = Node3D.new()
	_world_container.name = "ActiveWorld"
	add_child(_world_container)

	_build_menu_ui()
	_build_settings_panel()
	_build_debrief_panel()


func _build_menu_ui() -> void:
	_menu_layer = CanvasLayer.new()
	_menu_layer.layer = 20
	add_child(_menu_layer)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.06, 0.08, 0.12, 1.0)
	_menu_layer.add_child(bg)

	var center := VBoxContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.offset_left = 48
	center.offset_right = -48
	center.offset_top = 24
	center.offset_bottom = -24
	center.add_theme_constant_override("separation", 12)
	_menu_layer.add_child(center)

	var title := Label.new()
	title.text = "BHARAT MOTO SIM — Real-Life Motorcycle & Indian Traffic School"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(1.0, 0.80, 0.20))
	center.add_child(title)

	var sub := Label.new()
	sub.text = "Master Clutch Biting Point • Kick-Start • 1-N-2-3-4-5 Gears • 70/30 Braking • RTO Figure-8 • Patna Daldali Gali • Highway"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 14)
	center.add_child(sub)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.add_child(scroll)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(grid)

	for i in range(LessonManager.LESSONS.size()):
		var l: Dictionary = LessonManager.LESSONS[i]
		var btn := Button.new()
		btn.text = "%s\n%s" % [l["title"], l["objective"]]
		btn.custom_minimum_size = Vector2(360, 74)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(_start_session.bind(i))
		grid.add_child(btn)

	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 18)
	center.add_child(bottom)

	var cfg_btn := Button.new()
	cfg_btn.text = "Settings (Claw / Tilt / Kick-Only / Mirrors)"
	cfg_btn.custom_minimum_size = Vector2(320, 48)
	cfg_btn.pressed.connect(func(): _settings_panel.visible = true)
	bottom.add_child(cfg_btn)


func _build_settings_panel() -> void:
	_settings_panel = PanelContainer.new()
	_settings_panel.set_anchors_preset(Control.PRESET_CENTER)
	_settings_panel.position = Vector2(-260, -190)
	_settings_panel.custom_minimum_size = Vector2(520, 380)
	_settings_panel.visible = false
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	layer.add_child(_settings_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_settings_panel.add_child(v)

	var hdr := Label.new()
	hdr.text = "SIMULATOR & CONTROL SETTINGS"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 20)
	v.add_child(hdr)

	var mode_row := HBoxContainer.new()
	mode_row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(mode_row)
	for pair in [
		["Tilt / Gyro", InputController.ControlMode.TILT_GYRO],
		["Dual-Thumb", InputController.ControlMode.DUAL_THUMB],
		["4-Finger Claw", InputController.ControlMode.CLAW_4F],
	]:
		var b := Button.new()
		b.text = pair[0]
		b.pressed.connect(func():
			_selected_mode = pair[1]
			if _input != null:
				_input.set_control_mode(_selected_mode)
			if _hud != null:
				_hud._apply_current_layout()
		)
		mode_row.add_child(b)

	var kick_chk := CheckButton.new()
	kick_chk.text = "Classic Kick-Start Only Mode (Disables Electric Start)"
	kick_chk.toggled.connect(func(on: bool):
		_kick_only_override = on
		if _bike != null:
			_bike.config.kick_only_mode = on
	)
	v.add_child(kick_chk)

	var mir_chk := CheckButton.new()
	mir_chk.text = "Working Side Mirrors (SubViewport)"
	mir_chk.button_pressed = true
	mir_chk.toggled.connect(func(on: bool):
		_mirrors_enabled = on
		if _cockpit != null:
			_cockpit.mirrors_enabled = on
	)
	v.add_child(mir_chk)

	var coach_chk := CheckButton.new()
	coach_chk.text = "Live Riding Coach Feedback"
	coach_chk.button_pressed = true
	coach_chk.toggled.connect(func(on: bool):
		_coach_enabled = on
		if _hud != null:
			_hud.set_coach_visible(on)
	)
	v.add_child(coach_chk)

	var edit_hud_btn := Button.new()
	edit_hud_btn.text = "Customize HUD Layout (Drag & Resize Every Button)"
	edit_hud_btn.pressed.connect(func():
		_settings_panel.visible = false
		if _hud != null:
			_hud.set_edit_mode(true)
	)
	v.add_child(edit_hud_btn)

	var row_actions := HBoxContainer.new()
	row_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row_actions)

	var menu_btn := Button.new()
	menu_btn.text = "Back to Main Menu"
	menu_btn.pressed.connect(func():
		_settings_panel.visible = false
		_teardown_session()
		_menu_layer.visible = true
	)
	row_actions.add_child(menu_btn)

	var close_btn := Button.new()
	close_btn.text = "Resume"
	close_btn.pressed.connect(func(): _settings_panel.visible = false)
	row_actions.add_child(close_btn)


func _build_debrief_panel() -> void:
	_debrief_panel = PanelContainer.new()
	_debrief_panel.set_anchors_preset(Control.PRESET_CENTER)
	_debrief_panel.position = Vector2(-240, -160)
	_debrief_panel.custom_minimum_size = Vector2(480, 320)
	_debrief_panel.visible = false
	var layer := CanvasLayer.new()
	layer.layer = 35
	add_child(layer)
	layer.add_child(_debrief_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_debrief_panel.add_child(v)
	_debrief_lbl = Label.new()
	_debrief_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_debrief_lbl.add_theme_font_size_override("font_size", 16)
	v.add_child(_debrief_lbl)

	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(h)
	var retry := Button.new()
	retry.text = "Retry Lesson"
	retry.pressed.connect(func():
		_debrief_panel.visible = false
		_start_session(_active_lesson_idx)
	)
	h.add_child(retry)
	var menu := Button.new()
	menu.text = "Main Menu"
	menu.pressed.connect(func():
		_debrief_panel.visible = false
		_teardown_session()
		_menu_layer.visible = true
	)
	h.add_child(menu)


func _start_session(lesson_idx: int) -> void:
	_teardown_session()
	_active_lesson_idx = lesson_idx
	_menu_layer.visible = false
	_debrief_panel.visible = false

	var lesson: Dictionary = LessonManager.LESSONS[lesson_idx]

	# Spawn player MotorcycleBody + Blender GLB
	_bike = MotorcycleBody.new()
	_bike.config = BikeConfig.new()
	_bike.config.kick_only_mode = _kick_only_override or bool(lesson.get("kick_only", false))
	add_child(_bike)

	var model_ps := load("res://assets/models/commuter_bike.glb") as PackedScene
	var model_inst: Node3D = null
	if model_ps != null:
		model_inst = model_ps.instantiate() as Node3D
		_bike.add_child(model_inst)

	_cockpit = CockpitAnimator.new()
	_cockpit.bike_body = _bike
	_cockpit.bike_model_root = model_inst
	_cockpit.mirrors_enabled = _mirrors_enabled
	_bike.add_child(_cockpit)

	_audio = BikeAudioController.new()
	_audio.bike_body = _bike
	_bike.add_child(_audio)

	_input = InputController.new()
	_input.bike_body = _bike
	_input.control_mode = _selected_mode
	add_child(_input)

	_hud = CockpitHUD.new()
	_hud.bike_body = _bike
	_hud.input_ctrl = _input
	_hud.open_settings_requested.connect(func(): _settings_panel.visible = true)
	_hud.camera_toggle_requested.connect(func(): _cockpit.toggle_camera())
	_hud.shoulder_check_changed.connect(func(d: int): _cockpit.shoulder_check_dir = d)
	add_child(_hud)

	_traffic.bike_body = _bike
	var built := _builder.build_world(str(lesson["world"]), _bike, _traffic, _lessons)
	_world_container.add_child(built["root"])
	_bike.reset_bike(built["spawn"])

	_lessons.start_lesson(lesson_idx, _bike, built["checkpoints"], built.get("turn_zones", []))


func _teardown_session() -> void:
	_traffic.clear_all()
	for ch in _world_container.get_children():
		ch.queue_free()
	if _hud != null:
		_hud.queue_free()
		_hud = null
	if _input != null:
		_input.queue_free()
		_input = null
	if _bike != null:
		_bike.queue_free()
		_bike = null
	_cockpit = null
	_audio = null


func _on_lesson_updated(title: String, objective: String) -> void:
	if _hud != null:
		_hud.set_lesson_status(title, objective)


func _on_lesson_completed(summary: Dictionary) -> void:
	var txt := "%s\n\n" % str(summary.get("lesson_title", "Completed"))
	if bool(summary.get("rto_mode", false)):
		txt += "RTO RESULT: %s\n" % ("PASS (License Approved!)" if summary.get("rto_passed", false) else "FAIL (%s)" % str(summary.get("rto_fail_reason", "")))
	txt += "Rating: %d / 3 Stars\nTotal Faults: %d\n" % [int(summary.get("stars", 0)), int(summary.get("total_faults", 0))]
	var faults: Dictionary = summary.get("faults", {})
	if faults.size() > 0:
		txt += "\nFault Breakdown:\n"
		for k in faults.keys():
			txt += " - %s: %d\n" % [k, int(faults[k])]
	_debrief_lbl.text = txt
	_debrief_panel.visible = true
