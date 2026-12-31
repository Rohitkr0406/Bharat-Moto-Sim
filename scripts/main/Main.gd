class_name Main
extends Node

## Top-level game coordinator:
## - Live 3D Concrete & Steel Motorsport Workshop Bay (GarageShowroom) behind Main Menu
## - Console/Mobile Motorsport Main Menu (Barlow typography, matte #13151A carbon,
##   sharp 3px chamfered corners, #F59E0B saffron accent, zero neon/glow halos)
## - Left vertical mode rail (FREE ROAM, ACADEMY, RTO EXAM) + compact bottom carousel
##   with illustrated 512x256 card art + bold saffron RIDE NOW CTA
## - Persistent career stars & RTO badges saved to user://career_progress.json
## - Illustrated Rider handbook, Matte Settings/Pause/Debrief modals

const PROGRESS_PATH := "user://career_progress.json"
const ICON_DIR := "res://assets/textures/icons/"
const CARD_DIR := "res://assets/textures/cards/"

const FONT_BOLD_PATH := "res://assets/fonts/race-BarlowCondensed-ExtraBoldItalic.ttf"
const FONT_SEMIBOLD_PATH := "res://assets/fonts/race-Barlow-SemiBold.ttf"
const FONT_MEDIUM_PATH := "res://assets/fonts/race-Barlow-Medium.ttf"

const COL_CARBON := Color("#101b34ef")
const COL_MODAL := Color("#0a1126f5")
const COL_SURFACE := Color("#1b2a48")
const COL_HAIRLINE := Color("#34486b")
const COL_SAFFRON := Color("#45f5d2")
const COL_WHITE := Color(0.973, 0.980, 0.988, 1.0) # #F8FAFC
const COL_MUTED := Color("#acbcda")
const COL_GREEN := Color("#57f3a7")
const COL_RED := Color("#ff526b")

const ZONE_CARDS := {
	"DaldaliGali": "card_daldali.png",
	"CityArterial": "card_city.png",
	"MarineDrive": "card_marine_drive.png",
	"TrainingYard": "card_yard.png",
	"RTO_TestTrack": "card_rto.png",
}

const HANDBOOK_TOPICS := [
	{
		"id": "kick_start",
		"tab": "1. Kick-Start",
		"icon": "kick_start.png",
		"title": "Kick-Start & Pre-Ride Sequence",
		"tips": [
			{"tag": "DO", "color": Color(0.133, 0.773, 0.369), "text": "Sequence: STAND UP → KEY ON → KILL RUN → NEUTRAL (N)."},
			{"tag": "SWIPE", "color": Color(0.961, 0.620, 0.043), "text": "Unfold Kick Lever, then swipe down briskly on the pad."},
			{"tag": "COLD", "color": Color(0.973, 0.980, 0.988), "text": "Cold engine? Add a light 15% throttle blip as you kick."},
			{"tag": "AVOID", "color": Color(0.937, 0.267, 0.267), "text": "Never hold >50% throttle while kicking — floods the plug!"},
		],
	},
	{
		"id": "clutch_bite",
		"tab": "2. Biting Point",
		"icon": "clutch.png",
		"title": "Clutch Biting Point & Half-Clutch",
		"tips": [
			{"tag": "LAUNCH", "color": Color(0.133, 0.773, 0.369), "text": "Pull Clutch (1.0), shift to 1st, ease into 30%–65% zone."},
			{"tag": "CREEP", "color": Color(0.961, 0.620, 0.043), "text": "Biting Zone gives smooth idle creep even at 0% throttle."},
			{"tag": "GALI", "color": Color(0.973, 0.980, 0.988), "text": "Feather half-clutch in Patna lanes and Figure-8 loops."},
			{"tag": "AVOID", "color": Color(0.937, 0.267, 0.267), "text": "Dumping clutch below 20% without revs stalls the engine."},
		],
	},
	{
		"id": "stopping",
		"tab": "3. 70/30 Stop",
		"icon": "brake_front.png",
		"title": "Stopping Without Stalling",
		"tips": [
			{"tag": "BRAKE", "color": Color(0.961, 0.620, 0.043), "text": "Apply progressive 70% Front + 30% Rear brake upright."},
			{"tag": "CLUTCH", "color": Color(0.133, 0.773, 0.369), "text": "Pull Clutch IN before speed drops below 10 km/h."},
			{"tag": "GEARS", "color": Color(0.973, 0.980, 0.988), "text": "Downshift 4 → 3 → 2 → 1st cleanly before releasing clutch."},
			{"tag": "AVOID", "color": Color(0.937, 0.267, 0.267), "text": "Relaunching in 2nd–5th gear causes a lurch and stall."},
		],
	},
	{
		"id": "cornering",
		"tab": "4. Cornering",
		"icon": "steer_right.png",
		"title": "Cornering & Low-Speed U-Turns",
		"tips": [
			{"tag": "ENTRY", "color": Color(0.133, 0.773, 0.369), "text": "Complete 70/30 braking BEFORE leaning into the turn."},
			{"tag": "U-TURN", "color": Color(0.961, 0.620, 0.043), "text": "Use steady gas + half-clutch + light Rear Brake drag."},
			{"tag": "STOP", "color": Color(0.973, 0.980, 0.988), "text": "Straighten bars (<12 deg) at 0 km/h to stay balanced."},
			{"tag": "AVOID", "color": Color(0.937, 0.267, 0.267), "text": "Hard Front Brake mid-lean causes washout or periscoping!"},
		],
	},
	{
		"id": "rto_figure8",
		"tab": "5. RTO ADTT",
		"icon": "rto_badge.png",
		"title": "Official Indian RTO MCWG ADTT",
		"tips": [
			{"tag": "STRICT", "color": Color(0.937, 0.267, 0.267), "text": "Zero tolerance: 0 Line Touches, 0 Foot-Downs, 0 Stalls."},
			{"tag": "FIG-8", "color": Color(0.961, 0.620, 0.043), "text": "Stay inside 1.4m boundary lines using half-clutch drag."},
			{"tag": "SLOPE", "color": Color(0.973, 0.980, 0.988), "text": "Hold 12 deg slope with Rear Brake, launch <30cm rollback."},
			{"tag": "T-JUNC", "color": Color(0.133, 0.773, 0.369), "text": "Signal L/R indicator before turning; obey Red signals."},
		],
	},
]

var _showroom: GarageShowroom
var _font_bold: Font
var _font_semibold: Font
var _font_medium: Font

var _menu_layer: CanvasLayer
var _ride_bar_layer: CanvasLayer
var _pause_layer: CanvasLayer
var _settings_layer: CanvasLayer
var _handbook_layer: CanvasLayer
var _debrief_layer: CanvasLayer
var _quit_confirm_layer: CanvasLayer
var _hud_preview_layer: CanvasLayer
var _loading_layer: CanvasLayer
var _loading_title_lbl: Label
var _loading_sub_lbl: Label
var _loading_in_progress: bool = false
var _debug_stats: DebugStatsOverlay

var _settings_panel: PanelContainer
var _pause_panel: PanelContainer
var _handbook_panel: PanelContainer
var _debrief_panel: PanelContainer
var _quit_confirm_panel: PanelContainer
var _debrief_lbl: Label

# Main Menu Motorsport UI references
var _career_stats_lbl: Label
var _rto_badge_lbl: Label
var _menu_tab_btns: Dictionary = {} # tab_id -> {btn, stripe, label}
var _menu_tab_views: Dictionary = {} # tab_id -> Control
var _active_menu_tab: String = "free_roam"
var _selected_free_roam_zone: String = "DaldaliGali"
var _selected_career_idx: int = 0
var _fr_zone_btns: Dictionary = {} # zone_id -> {btn, frame}
var _context_line_lbl: Label
var _ride_now_btn: Button
var _lesson_cards: Dictionary = {} # lesson_id -> Dictionary of card nodes
var _rto_exam_card_refs: Dictionary = {}

# Debrief visual widgets
var _debrief_star_rects: Array[TextureRect] = []
var _debrief_stamp_lbl: Label
var _debrief_title_lbl: Label
var _debrief_bars_box: VBoxContainer
var _debrief_chips_box: HFlowContainer

# Pause & Settings references
var _pause_lesson_lbl: Label
var _mode_buttons: Dictionary = {} # ControlMode -> Button
var _kick_chk: CheckButton
var _mir_chk: CheckButton
var _coach_chk: CheckButton
var _fps_chk: CheckButton
var _edit_hud_btn: Button
var _settings_menu_btn: Button
var _settings_close_btn: Button

# Handbook references
var _handbook_topic_btns: Array[Button] = []
var _handbook_title_lbl: Label
var _handbook_diagram: HandbookDiagram
var _handbook_tips_box: VBoxContainer
var _handbook_idx: int = 0
var _handbook_prev_btn: Button
var _handbook_next_btn: Button

var _world_container: Node3D
var _native_bike := false
var _rain := false
var _bike: MotorcycleBody
var _cockpit: CockpitAnimator
var _audio: BikeAudioController
var _input: InputController
var _hud: CockpitHUD
var _hud_preview: CockpitHUD
var _input_preview: InputController
var _traffic: TrafficDirector
var _lessons: LessonManager
var _builder: WorldBuilder

var _tilt_enabled := true
var _selected_mode: int = InputController.ControlMode.TILT_GYRO
var _kick_only_override: bool = false
var _mirrors_enabled: bool = true
var _coach_enabled: bool = true
var _fps_overlay_enabled: bool = false
var _city_ambience_enabled: bool = true
var _render_scale_3d: float = 0.75
var _scale_opt: OptionButton
var _quality_opt: OptionButton
var _active_lesson_idx: int = 0
var _session_active: bool = false
var _stored_spawn: Transform3D = Transform3D.IDENTITY
var _stored_checkpoints: Array[Vector3] = []
var _stored_turn_zones: Array[Dictionary] = []
var _stored_is_free_roam: bool = false
var _stored_zone_id: String = ""
var _progress: Dictionary = {}
var _icon_cache: Dictionary = {}
var _card_cache: Dictionary = {}
var _bench_snapshot: Dictionary = {}


func _ready() -> void:
	if ClassDB.class_exists("MotoNative"):
		add_child(ClassDB.instantiate("MotoNative") as Node)
	_debug_stats = DebugStatsOverlay.new()
	_debug_stats.bench_snapshot_cb = Callable(self, "_bench_take_snapshot")
	_debug_stats.bench_apply_cb = Callable(self, "_bench_apply_phase")
	_debug_stats.bench_restore_cb = Callable(self, "_bench_restore_snapshot")
	add_child(_debug_stats)
	if is_inside_tree():
		get_tree().set_auto_accept_quit(false)
		get_tree().set_quit_on_go_back(false)

	_load_fonts()
	load_progress()
	_apply_render_scale(_render_scale_3d)

	_showroom = GarageShowroom.new()
	_showroom.name = "GarageShowroom"
	add_child(_showroom)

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

	_build_hud_preview_backdrop()
	_build_menu_ui()
	_build_ride_bar()
	_build_pause_panel()
	_build_settings_panel()
	_build_handbook_panel()
	_build_debrief_panel()
	_build_quit_confirm_panel()
	_build_loading_overlay()
	_select_menu_tab("free_roam")
	_select_free_roam_zone(_selected_free_roam_zone)
	_select_career_lesson(_selected_career_idx)
	_refresh_menu_progress()
	if DisplayServer.get_name() != "headless":
		add_child(preload("res://scripts/world/RidePrefetch.gd").new())


var _perf_frames_left := 0
var _perf_last_usec := 0


var _load_start := 0
var _load_last := 0
var _smooth_frames := 0
var _load_action := ""

func _time_load(action: String) -> void:
	_load_start = Time.get_ticks_usec()
	_load_last = _load_start
	_load_action = action
	_smooth_frames = 0

func _process(_delta: float) -> void:
	if _load_action != "" and _session_active:
		var now := Time.get_ticks_usec()
		_smooth_frames = _smooth_frames + 1 if now - _load_last <= 50000 else 0
		_load_last = now
		if _smooth_frames >= 10:
			print("PERF load %s smooth10_ms=%.1f" % [_load_action, (now - _load_start) / 1000.0])
			_load_action = ""
	if _perf_frames_left > 0:
		_perf_last_usec = WorldBuilder.perf_mark("frame_%d" % (11 - _perf_frames_left), _perf_last_usec)
		_perf_frames_left -= 1
	if _hud_preview != null and not _hud_preview.edit_mode:
		_exit_menu_hud_preview()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if is_inside_tree():
			get_tree().quit()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		# Ignore accidental Android edge-swipe back gestures while fingers actively hold ride controls
		if _session_active and _hud != null and _hud.has_method("has_active_ride_touches") and bool(_hud.call("has_active_ride_touches")):
			return
		_handle_back_action()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		if _debug_stats != null:
			_debug_stats.toggle()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel"):
		if _handle_back_action():
			get_viewport().set_input_as_handled()


func _handle_back_action() -> bool:
	if _quit_confirm_layer != null and _quit_confirm_layer.visible:
		if is_inside_tree():
			get_tree().quit()
		return true
	if _handbook_layer != null and _handbook_layer.visible:
		_handbook_layer.visible = false
		return true
	if _settings_layer != null and _settings_layer.visible:
		_close_settings()
		return true
	if _hud_preview != null:
		_exit_menu_hud_preview()
		return true
	if _session_active:
		if _debrief_layer != null and _debrief_layer.visible:
			_return_to_main_menu()
			return true
		if _hud != null and _hud.edit_mode:
			_hud.set_edit_mode(false)
			return true
		_toggle_pause()
		return true
	if _menu_layer != null and _menu_layer.visible and _quit_confirm_layer != null:
		_quit_confirm_layer.visible = true
		return true
	return false


# ---------------------------------------------------------------------------
# Typography, Asset & Matte Motorsport Style Helpers
# ---------------------------------------------------------------------------

func _load_fonts() -> void:
	_font_bold = _load_font(FONT_BOLD_PATH)
	_font_semibold = _load_font(FONT_SEMIBOLD_PATH)
	_font_medium = _load_font(FONT_MEDIUM_PATH)


func _load_font(path: String) -> Font:
	if ResourceLoader.exists(path):
		var f := load(path) as Font
		if f != null:
			return f
	return ThemeDB.fallback_font


func _apply_font(ctrl: Control, font_res: Font, sz: int, col: Color = Color(-1, -1, -1)) -> void:
	var final_sz := maxi(sz + 1, 16)
	if font_res != null:
		ctrl.add_theme_font_override("font", font_res)
	ctrl.add_theme_font_size_override("font_size", final_sz)
	if col.r >= 0.0:
		ctrl.add_theme_color_override("font_color", col)


func _load_tex_from_dir(dir_path: String, file_name: String, cache: Dictionary) -> Texture2D:
	if file_name.is_empty():
		return null
	if cache.has(file_name):
		return cache[file_name] as Texture2D
	var full := dir_path + file_name
	var tex: Texture2D = null
	if ResourceLoader.exists(full):
		tex = load(full) as Texture2D
	elif FileAccess.file_exists(full):
		var img := Image.load_from_file(ProjectSettings.globalize_path(full))
		if img != null and not img.is_empty():
			tex = ImageTexture.create_from_image(img)
	cache[file_name] = tex
	return tex


func _load_icon(icon_name: String) -> Texture2D:
	return _load_tex_from_dir(ICON_DIR, icon_name, _icon_cache)


func _load_card_art(card_name: String) -> Texture2D:
	return _load_tex_from_dir(CARD_DIR, card_name, _card_cache)


func _make_icon_rect(icon_name: String, sz: Vector2, tint: Color = Color.WHITE) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = _load_icon(icon_name)
	tr.custom_minimum_size = sz
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.modulate = tint
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


func _make_panel_style(bg: Color, border: Color, radius: int = 3, border_w: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.shadow_size = 0
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


func _apply_button_style(btn: Button, bg: Color, border: Color, radius: int = 3, border_w: int = 1, text_col: Color = COL_WHITE) -> void:
	radius = maxi(radius, 8)
	var normal := _make_panel_style(bg, border, radius, border_w)
	normal.content_margin_left = 12
	normal.content_margin_right = 12
	normal.content_margin_top = 8
	normal.content_margin_bottom = 8
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.08)
	hover.border_color = border.lightened(0.18)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = bg.darkened(0.14)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", normal)
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", text_col)
	btn.add_theme_color_override("font_pressed_color", text_col)


func _create_modal_layer(layer_idx: int, dim_alpha: float = 0.72) -> Dictionary:
	var layer := CanvasLayer.new()
	layer.layer = layer_idx
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	layer.visible = false
	add_child(layer)

	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.04, 0.05, 0.06, dim_alpha)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(backdrop)

	return {"layer": layer, "backdrop": backdrop}


func _make_modal_panel(layer: CanvasLayer, l_a: float, t_a: float, r_a: float, b_a: float) -> VBoxContainer:
	var panel := preload("res://scenes/ui/MenuPanel.tscn").instantiate() as PanelContainer
	_set_responsive_rect(panel, l_a, t_a, r_a, b_a)
	var sb := _make_panel_style(COL_MODAL, COL_HAIRLINE, 3, 1)
	sb.content_margin_left = 0
	sb.content_margin_right = 0
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	panel.add_theme_stylebox_override("panel", sb)
	layer.add_child(panel)

	return panel.get_node("Stack/Pad/Body") as VBoxContainer


func _set_responsive_rect(ctrl: Control, left_a: float, top_a: float, right_a: float, bottom_a: float) -> void:
	ctrl.anchor_left = left_a
	ctrl.anchor_top = top_a
	ctrl.anchor_right = right_a
	ctrl.anchor_bottom = bottom_a
	ctrl.offset_left = 0.0
	ctrl.offset_top = 0.0
	ctrl.offset_right = 0.0
	ctrl.offset_bottom = 0.0


func _populate_star_row(container: HBoxContainer, stars: int, icon_sz: float = 16.0) -> void:
	for ch in container.get_children():
		container.remove_child(ch)
		ch.queue_free()
	var s := clampi(stars, 0, 3)
	for i in range(3):
		var earned := (i < s)
		var icon_name := "star_on.png" if earned else "star_off.png"
		var tint := COL_SAFFRON if earned else Color(0.42, 0.46, 0.54, 0.72)
		container.add_child(_make_icon_rect(icon_name, Vector2(icon_sz, icon_sz), tint))


# ---------------------------------------------------------------------------
# Career Progress Persistence (user://career_progress.json)
# ---------------------------------------------------------------------------

func _default_progress() -> Dictionary:
	return {
		"version": 1,
		"rto_license_earned": false,
		"lessons": {},
	}


func load_progress(path: String = PROGRESS_PATH) -> bool:
	_progress = _default_progress()
	if not FileAccess.file_exists(path):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return false

	var raw_lessons: Variant = parsed.get("lessons", {})
	var clean_lessons: Dictionary = {}
	var rto_earned := bool(parsed.get("rto_license_earned", false))
	if typeof(raw_lessons) == TYPE_DICTIONARY:
		for lid in raw_lessons.keys():
			var raw_entry: Variant = raw_lessons[lid]
			if typeof(raw_entry) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = {
				"best_stars": clampi(int(raw_entry.get("best_stars", 0)), 0, 3),
				"completed": bool(raw_entry.get("completed", false)),
				"rto_passed": bool(raw_entry.get("rto_passed", false)),
				"best_faults": int(raw_entry.get("best_faults", -1)),
				"attempts": maxi(0, int(raw_entry.get("attempts", 0))),
			}
			clean_lessons[str(lid)] = entry
			if entry["rto_passed"]:
				rto_earned = true

	_progress["lessons"] = clean_lessons
	_progress["rto_license_earned"] = rto_earned
	return true


func save_progress(path: String = PROGRESS_PATH) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(_progress, "\t"))
	f.close()
	return true


func get_lesson_progress(lesson_id: String) -> Dictionary:
	var lessons_map: Dictionary = _progress.get("lessons", {})
	if lessons_map.has(lesson_id) and typeof(lessons_map[lesson_id]) == TYPE_DICTIONARY:
		return lessons_map[lesson_id].duplicate()
	return {
		"best_stars": 0,
		"completed": false,
		"rto_passed": false,
		"best_faults": -1,
		"attempts": 0,
	}


func record_lesson_result(summary: Dictionary, path: String = PROGRESS_PATH) -> Dictionary:
	var lesson_id := str(summary.get("lesson_id", ""))
	if lesson_id.is_empty() or bool(summary.get("free_roam_mode", false)) or lesson_id == "FREE_ROAM":
		return {"is_new_best_stars": false, "is_new_rto_pass": false}

	if not _progress.has("lessons") or typeof(_progress["lessons"]) != TYPE_DICTIONARY:
		_progress["lessons"] = {}
	var lessons_map: Dictionary = _progress["lessons"]
	var entry := get_lesson_progress(lesson_id)

	var rto_mode := bool(summary.get("rto_mode", false))
	var passed := bool(summary.get("rto_passed", true)) if rto_mode else true
	var stars := clampi(int(summary.get("stars", 0)), 0, 3)
	if rto_mode and not passed:
		stars = 0
	var faults := maxi(0, int(summary.get("total_faults", 0)))

	var prev_stars := int(entry["best_stars"])
	var prev_rto := bool(entry["rto_passed"])

	entry["attempts"] = int(entry["attempts"]) + 1
	entry["best_stars"] = maxi(prev_stars, stars)
	if passed:
		entry["completed"] = true
		var prev_best_faults := int(entry["best_faults"])
		if prev_best_faults < 0 or faults < prev_best_faults:
			entry["best_faults"] = faults
	if rto_mode and passed:
		entry["rto_passed"] = true
		_progress["rto_license_earned"] = true

	lessons_map[lesson_id] = entry
	_progress["lessons"] = lessons_map
	save_progress(path)
	_refresh_menu_progress()

	return {
		"is_new_best_stars": stars > prev_stars,
		"is_new_rto_pass": (rto_mode and passed and not prev_rto),
	}


# ---------------------------------------------------------------------------
# Motorsport Main Menu UI (Over Concrete/Steel 3D GarageShowroom)
# ---------------------------------------------------------------------------

func _build_menu_ui() -> void:
	_menu_layer = preload("res://scenes/ui/GarageMenu.tscn").instantiate() as CanvasLayer
	_menu_layer.layer = 20
	_menu_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_menu_layer)

	# Full-screen drag pass-through for orbiting the 3D workshop camera
	var drag_area := _menu_layer.get_node("drag_area") as Control
	drag_area.theme = preload("res://scenes/ui/Moto.tres")
	drag_area.set_anchors_preset(Control.PRESET_FULL_RECT)
	drag_area.mouse_filter = Control.MOUSE_FILTER_PASS
	drag_area.gui_input.connect(func(ev: InputEvent):
		if _showroom == null:
			return
		if ev is InputEventScreenDrag:
			_showroom.add_orbit_drag(ev.relative.x)
		elif ev is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_showroom.add_orbit_drag(ev.relative.x)
	)

	# Borderless floating top-left wordmark
	var brand_v := _menu_layer.get_node("brand_v") as VBoxContainer
	brand_v.position = Vector2(24, 18)
	brand_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	brand_v.add_theme_constant_override("separation", 0)

	var brand_title := Label.new()
	brand_title.text = "BHARAT MOTO SIM"
	_apply_font(brand_title, _font_bold, 30, COL_WHITE)
	brand_title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.65))
	brand_title.add_theme_constant_override("shadow_offset_x", 1)
	brand_title.add_theme_constant_override("shadow_offset_y", 2)
	brand_v.add_child(brand_title)

	var brand_sub := Label.new()
	brand_sub.text = "150CC STREET & RTO TRAINER"
	_apply_font(brand_sub, _font_medium, 14, COL_MUTED)
	brand_v.add_child(brand_sub)

	# Compact matte top-right utility bar (Stars, RTO Badge, HANDBOOK, SETTINGS)
	var top_right := _menu_layer.get_node("top_right") as HBoxContainer
	top_right.anchor_left = 1.0
	top_right.anchor_right = 1.0
	top_right.anchor_top = 0.0
	top_right.anchor_bottom = 0.0
	top_right.offset_left = -630.0
	top_right.offset_right = -20.0
	top_right.offset_top = 18.0
	top_right.offset_bottom = 60.0
	top_right.alignment = BoxContainer.ALIGNMENT_END
	top_right.add_theme_constant_override("separation", 8)

	var stars_chip := PanelContainer.new()
	stars_chip.add_theme_stylebox_override("panel", _make_panel_style(COL_CARBON, COL_HAIRLINE, 3, 1))
	top_right.add_child(stars_chip)
	var stars_h := HBoxContainer.new()
	stars_h.add_theme_constant_override("separation", 6)
	stars_chip.add_child(stars_h)
	stars_h.add_child(_make_icon_rect("star_on.png", Vector2(18, 18), COL_SAFFRON))
	_career_stats_lbl = Label.new()
	_apply_font(_career_stats_lbl, _font_semibold, 14, COL_WHITE)
	stars_h.add_child(_career_stats_lbl)

	var rto_chip := PanelContainer.new()
	rto_chip.add_theme_stylebox_override("panel", _make_panel_style(COL_CARBON, COL_HAIRLINE, 3, 1))
	top_right.add_child(rto_chip)
	var rto_h := HBoxContainer.new()
	rto_h.add_theme_constant_override("separation", 6)
	rto_chip.add_child(rto_h)
	rto_h.add_child(_make_icon_rect("rto_badge.png", Vector2(18, 18), COL_SAFFRON))
	_rto_badge_lbl = Label.new()
	_apply_font(_rto_badge_lbl, _font_semibold, 14, COL_SAFFRON)
	rto_h.add_child(_rto_badge_lbl)

	var hb_btn := Button.new()
	hb_btn.text = "HANDBOOK"
	hb_btn.icon = _load_icon("handbook.png")
	hb_btn.expand_icon = true
	hb_btn.custom_minimum_size = Vector2(138, 42)
	_apply_font(hb_btn, _font_semibold, 14)
	_apply_button_style(hb_btn, COL_CARBON, COL_HAIRLINE, 3)
	hb_btn.pressed.connect(func(): _open_handbook(0))
	top_right.add_child(hb_btn)

	var cfg_btn := Button.new()
	cfg_btn.text = "SETTINGS"
	cfg_btn.icon = _load_icon("settings.png")
	cfg_btn.expand_icon = true
	cfg_btn.custom_minimum_size = Vector2(128, 42)
	_apply_font(cfg_btn, _font_semibold, 14)
	_apply_button_style(cfg_btn, COL_CARBON, COL_HAIRLINE, 3)
	cfg_btn.pressed.connect(_open_settings)
	top_right.add_child(cfg_btn)

	# LEFT vertical mode rail (FREE ROAM, ACADEMY, RTO EXAM) with 4px saffron active indicator bar
	var mode_rail := _menu_layer.get_node("mode_rail") as VBoxContainer
	mode_rail.anchor_left = 0.0
	mode_rail.anchor_top = 0.24
	mode_rail.anchor_bottom = 0.62
	mode_rail.offset_left = 24.0
	mode_rail.offset_right = 232.0
	mode_rail.offset_top = 0.0
	mode_rail.offset_bottom = 0.0
	mode_rail.add_theme_constant_override("separation", 8)

	_menu_tab_btns.clear()
	for tab_cfg in [
		{"id": "free_roam", "label": "FREE ROAM", "icon": "free_roam.png"},
		{"id": "career", "label": "ACADEMY", "icon": "star_on.png"},
		{"id": "rto", "label": "RTO EXAM", "icon": "rto_badge.png"},
	]:
		var tid := str(tab_cfg["id"])
		var tbtn := Button.new()
		tbtn.custom_minimum_size = Vector2(204, 48)
		tbtn.clip_contents = true
		tbtn.pressed.connect(_select_menu_tab.bind(tid))
		mode_rail.add_child(tbtn)

		var row := HBoxContainer.new()
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 10)
		tbtn.add_child(row)

		var stripe := ColorRect.new()
		stripe.custom_minimum_size = Vector2(4, 0)
		stripe.color = COL_SAFFRON
		stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(stripe)

		row.add_child(_make_icon_rect(str(tab_cfg["icon"]), Vector2(20, 20), COL_WHITE))

		var tlbl := Label.new()
		tlbl.text = str(tab_cfg["label"])
		tlbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tlbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_apply_font(tlbl, _font_bold, 16, COL_WHITE)
		row.add_child(tlbl)

		_menu_tab_btns[tid] = {"btn": tbtn, "stripe": stripe, "label": tlbl}

	# 1-line compact context pill above the bottom carousel
	var ctx_holder := _menu_layer.get_node("ctx_holder") as HBoxContainer
	ctx_holder.anchor_left = 0.0
	ctx_holder.anchor_right = 1.0
	ctx_holder.anchor_top = 1.0
	ctx_holder.anchor_bottom = 1.0
	ctx_holder.offset_left = 20.0
	ctx_holder.offset_right = -20.0
	ctx_holder.offset_top = -188.0
	ctx_holder.offset_bottom = -154.0
	ctx_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var ctx_pill := PanelContainer.new()
	ctx_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ctx_sb := _make_panel_style(Color(0.059, 0.067, 0.082, 0.84), COL_HAIRLINE, 3, 1)
	ctx_sb.content_margin_left = 12
	ctx_sb.content_margin_right = 12
	ctx_sb.content_margin_top = 4
	ctx_sb.content_margin_bottom = 4
	ctx_pill.add_theme_stylebox_override("panel", ctx_sb)
	ctx_holder.add_child(ctx_pill)

	_context_line_lbl = Label.new()
	_context_line_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_font(_context_line_lbl, _font_medium, 14, COL_WHITE)
	ctx_pill.add_child(_context_line_lbl)

	# COMPACT bottom stage carousel (height <= 148px) + bold matte saffron RIDE NOW CTA
	var bottom_strip := _menu_layer.get_node("bottom_strip") as HBoxContainer
	bottom_strip.anchor_left = 0.0
	bottom_strip.anchor_right = 1.0
	bottom_strip.anchor_top = 1.0
	bottom_strip.anchor_bottom = 1.0
	bottom_strip.offset_left = 20.0
	bottom_strip.offset_right = -20.0
	bottom_strip.offset_top = -148.0
	bottom_strip.offset_bottom = -12.0
	bottom_strip.add_theme_constant_override("separation", 12)

	var carousel_holder := Control.new()
	carousel_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	carousel_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottom_strip.add_child(carousel_holder)

	_menu_tab_views.clear()
	_menu_tab_views["free_roam"] = _build_free_roam_carousel(carousel_holder)
	_menu_tab_views["career"] = _build_career_carousel(carousel_holder)
	_menu_tab_views["rto"] = _build_rto_carousel(carousel_holder)

	# Bold matte saffron RIDE NOW CTA button
	_ride_now_btn = Button.new()
	_ride_now_btn.text = "RIDE NOW"
	_ride_now_btn.custom_minimum_size = Vector2(208, 122)
	_apply_font(_ride_now_btn, _font_bold, 24, Color(0.07, 0.08, 0.10))
	_apply_button_style(_ride_now_btn, COL_SAFFRON, COL_SAFFRON.lightened(0.18), 3, 2, Color(0.07, 0.08, 0.10))
	_ride_now_btn.pressed.connect(_on_ride_now_pressed)
	bottom_strip.add_child(_ride_now_btn)


func _make_illustrated_card(card_w: float, card_h: float, img_file: String, title_txt: String, tag_txt: String) -> Dictionary:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(card_w, card_h)
	btn.clip_contents = true
	_apply_button_style(btn, COL_CARBON, COL_HAIRLINE, 3, 1)

	var bg_img := TextureRect.new()
	bg_img.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_img.texture = _load_card_art(img_file)
	bg_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(bg_img)

	# Clean dark bottom scrim ensuring white text over illustrated art always pops
	var scrim := ColorRect.new()
	scrim.anchor_left = 0.0
	scrim.anchor_right = 1.0
	scrim.anchor_top = 0.44
	scrim.anchor_bottom = 1.0
	scrim.color = Color(0.05, 0.06, 0.08, 0.78)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(scrim)

	var pad := MarginContainer.new()
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", 10)
	pad.add_theme_constant_override("margin_right", 10)
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_theme_constant_override("margin_bottom", 8)
	btn.add_child(pad)

	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 2)
	pad.add_child(v)

	var top_r := HBoxContainer.new()
	top_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_r.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(top_r)

	var top_badge_pill := PanelContainer.new()
	top_badge_pill.visible = false
	top_badge_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tb_sb := _make_panel_style(Color(0.067, 0.075, 0.090, 0.84), COL_HAIRLINE, 2, 1)
	tb_sb.content_margin_left = 8
	tb_sb.content_margin_right = 8
	tb_sb.content_margin_top = 2
	tb_sb.content_margin_bottom = 2
	top_badge_pill.add_theme_stylebox_override("panel", tb_sb)
	top_r.add_child(top_badge_pill)

	var top_badge := Label.new()
	top_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_font(top_badge, _font_bold, 14, COL_SAFFRON)
	top_badge_pill.add_child(top_badge)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_r.add_child(spacer)

	var stars_h := HBoxContainer.new()
	stars_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stars_h.add_theme_constant_override("separation", 3)
	top_r.add_child(stars_h)

	var title_lbl := Label.new()
	title_lbl.text = title_txt
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_lbl.max_lines_visible = 2
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_font(title_lbl, _font_bold, 15, COL_WHITE)
	v.add_child(title_lbl)

	var tag_lbl := Label.new()
	tag_lbl.text = tag_txt
	tag_lbl.clip_text = true
	tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_font(tag_lbl, _font_medium, 14, COL_SAFFRON)
	v.add_child(tag_lbl)

	# Crisp border overlay drawn ABOVE the full-bleed card artwork
	var border_frame := Panel.new()
	border_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	border_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bf_sb := _make_panel_style(Color(0, 0, 0, 0), COL_HAIRLINE, 3, 1)
	bf_sb.content_margin_left = 0
	bf_sb.content_margin_right = 0
	bf_sb.content_margin_top = 0
	bf_sb.content_margin_bottom = 0
	border_frame.add_theme_stylebox_override("panel", bf_sb)
	btn.add_child(border_frame)

	return {
		"btn": btn,
		"bg_img": bg_img,
		"frame": border_frame,
		"top_badge_pill": top_badge_pill,
		"top_badge": top_badge,
		"stars_box": stars_h,
		"title_lbl": title_lbl,
		"tag_lbl": tag_lbl,
	}


func _build_free_roam_carousel(parent: Control) -> Control:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	parent.add_child(scroll)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(row)

	_fr_zone_btns.clear()
	for z: Dictionary in LessonManager.FREE_ROAM_ZONES:
		var zid := str(z.get("id", "CityArterial"))
		var card_file := str(ZONE_CARDS.get(zid, "card_city.png"))
		var card := _make_illustrated_card(240.0, 118.0, card_file, str(z.get("title", zid)), str(z.get("subtitle", "")))
		var zbtn: Button = card["btn"]
		zbtn.pressed.connect(func():
			if _selected_free_roam_zone == zid:
				start_free_roam(zid)
			else:
				_select_free_roam_zone(zid)
		)
		row.add_child(zbtn)
		_fr_zone_btns[zid] = {"btn": zbtn, "frame": card["frame"]}

	return scroll


func _build_career_carousel(parent: Control) -> Control:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.visible = false
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	parent.add_child(scroll)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(row)

	_lesson_cards.clear()
	for i in range(LessonManager.LESSONS.size()):
		var l: Dictionary = LessonManager.LESSONS[i]
		var lid := str(l.get("id", ""))
		if lid == "FREE_ROAM" or bool(l.get("rto", false)):
			continue

		var world_id := str(l.get("world", "TrainingYard"))
		var card_file := str(ZONE_CARDS.get(world_id, "card_yard.png"))
		var short_title := _short_lesson_title(str(l["title"]))
		var card := _make_illustrated_card(278.0, 118.0, card_file, short_title, "STAGE %02d" % (i + 1))
		var btn: Button = card["btn"]
		var badge: Label = card["top_badge"]
		badge.text = "L%02d" % (i + 1)
		(card["top_badge_pill"] as Control).visible = true

		var l_idx := i
		btn.pressed.connect(func():
			if _selected_career_idx == l_idx:
				_start_session(l_idx)
			else:
				_select_career_lesson(l_idx)
		)
		row.add_child(btn)

		_lesson_cards[lid] = {
			"idx": i,
			"button": btn,
			"frame": card["frame"],
			"stars_box": card["stars_box"],
			"tag_lbl": card["tag_lbl"],
		}

	return scroll


func _build_rto_carousel(parent: Control) -> Control:
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.visible = false
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)

	var rto_idx := _find_lesson_index("L06_rto_license")
	var card := _make_illustrated_card(300.0, 118.0, "card_rto.png", "RTO MCWG ADTT EXAM", "OFFICIAL LICENSE TEST")
	_set_card_frame_active(card["frame"], true)
	var rto_btn: Button = card["btn"]
	rto_btn.pressed.connect(_start_session.bind(rto_idx))
	row.add_child(rto_btn)

	# Compact ADTT stage summary strip beside the card
	var info_panel := PanelContainer.new()
	info_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_panel.custom_minimum_size = Vector2(280, 118)
	info_panel.add_theme_stylebox_override("panel", _make_panel_style(COL_CARBON, COL_HAIRLINE, 3, 1))
	row.add_child(info_panel)

	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 6)
	info_panel.add_child(iv)

	var status_lbl := Label.new()
	_apply_font(status_lbl, _font_bold, 16, COL_SAFFRON)
	iv.add_child(status_lbl)

	var stages_lbl := Label.new()
	stages_lbl.text = "1. Figure-8 (1.4m)   •   2. 10m Plank   •   3. 12 deg Slope   •   4. T-Junction"
	stages_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_font(stages_lbl, _font_medium, 14, COL_WHITE)
	iv.add_child(stages_lbl)

	var meta_lbl := Label.new()
	_apply_font(meta_lbl, _font_medium, 14, COL_MUTED)
	iv.add_child(meta_lbl)

	_rto_exam_card_refs = {
		"stars_box": card["stars_box"],
		"status_lbl": status_lbl,
		"meta_lbl": meta_lbl,
	}
	return row


func _short_lesson_title(full_title: String) -> String:
	var colon := full_title.find(":")
	if colon >= 0 and colon + 2 < full_title.length():
		return full_title.substr(colon + 2)
	return full_title


func _find_lesson_index(lesson_id: String) -> int:
	for i in range(LessonManager.LESSONS.size()):
		if str(LessonManager.LESSONS[i].get("id", "")) == lesson_id:
			return i
	return 0


func _on_ride_now_pressed() -> void:
	match _active_menu_tab:
		"free_roam":
			start_free_roam(_selected_free_roam_zone)
		"career":
			_start_session(_selected_career_idx)
		"rto":
			_start_session(_find_lesson_index("L06_rto_license"))


func _select_menu_tab(tab_id: String) -> void:
	_active_menu_tab = tab_id
	for tid_v in _menu_tab_views.keys():
		var tid := str(tid_v)
		(_menu_tab_views[tid] as Control).visible = (tid == tab_id)
	for tid_v in _menu_tab_btns.keys():
		var tid := str(tid_v)
		var entry: Dictionary = _menu_tab_btns[tid]
		var btn: Button = entry["btn"]
		var stripe: ColorRect = entry["stripe"]
		var lbl: Label = entry["label"]
		var active: bool = (tid == tab_id)
		stripe.color = COL_SAFFRON if active else Color(0, 0, 0, 0)
		_apply_button_style(
			btn,
			Color(0.11, 0.13, 0.16, 0.94) if active else Color(0.075, 0.082, 0.102, 0.78),
			COL_SAFFRON if active else COL_HAIRLINE,
			3,
			1
		)
		lbl.add_theme_color_override("font_color", COL_SAFFRON if active else COL_WHITE)
	if _showroom != null:
		_showroom.set_camera_preset(tab_id)
	_update_context_line()


func _set_card_frame_active(frame: Panel, active: bool) -> void:
	if frame == null:
		return
	var sb := _make_panel_style(Color(0, 0, 0, 0), COL_SAFFRON if active else COL_HAIRLINE, 3, 3 if active else 1)
	sb.content_margin_left = 0
	sb.content_margin_right = 0
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	frame.add_theme_stylebox_override("panel", sb)


func _select_free_roam_zone(zone_id: String) -> void:
	_selected_free_roam_zone = zone_id
	for zid_v in _fr_zone_btns.keys():
		var zid := str(zid_v)
		var entry: Dictionary = _fr_zone_btns[zid]
		var btn: Button = entry["btn"]
		var frame: Panel = entry["frame"]
		var active: bool = (zid == zone_id)
		_apply_button_style(btn, COL_CARBON, COL_SAFFRON if active else COL_HAIRLINE, 3, 3 if active else 1)
		_set_card_frame_active(frame, active)
	if _active_menu_tab == "free_roam":
		_update_context_line()


func _select_career_lesson(lesson_idx: int) -> void:
	_selected_career_idx = clampi(lesson_idx, 0, LessonManager.LESSONS.size() - 1)
	for lid_v in _lesson_cards.keys():
		var lid := str(lid_v)
		var card: Dictionary = _lesson_cards[lid]
		var btn: Button = card["button"]
		var frame: Panel = card["frame"]
		var active: bool = (int(card["idx"]) == _selected_career_idx)
		_apply_button_style(btn, COL_CARBON, COL_SAFFRON if active else COL_HAIRLINE, 3, 3 if active else 1)
		_set_card_frame_active(frame, active)
	if _active_menu_tab == "career":
		_update_context_line()


func _update_context_line() -> void:
	if _context_line_lbl == null:
		return
	match _active_menu_tab:
		"free_roam":
			var info := LessonManager.get_free_roam_zone_info(_selected_free_roam_zone)
			_context_line_lbl.text = "%s — %s" % [str(info.get("title", _selected_free_roam_zone)), str(info.get("description", ""))]
		"career":
			var l: Dictionary = LessonManager.LESSONS[_selected_career_idx]
			_context_line_lbl.text = "%s — %s" % [str(l["title"]), str(l["objective"])]
		"rto":
			_context_line_lbl.text = "Official Indian RTO ADTT — Zero-Tolerance: 0 Line Touches, 0 Foot-Downs, 0 Stalls."


func _refresh_menu_progress() -> void:
	if _career_stats_lbl == null:
		return

	var total_stars := 0
	var max_stars := 0
	var completed_count := 0
	var total_lessons := LessonManager.LESSONS.size()

	for i in range(LessonManager.LESSONS.size()):
		var l: Dictionary = LessonManager.LESSONS[i]
		var lid := str(l.get("id", ""))
		var p := get_lesson_progress(lid)
		var stars := int(p["best_stars"])
		var is_free := (lid == "FREE_ROAM")
		if not is_free:
			max_stars += 3
			total_stars += stars
			if bool(p["completed"]):
				completed_count += 1

		if _lesson_cards.has(lid):
			var card: Dictionary = _lesson_cards[lid]
			_populate_star_row(card["stars_box"] as HBoxContainer, stars, 16.0)
			var tag_lbl: Label = card["tag_lbl"]
			if bool(p["completed"]):
				tag_lbl.text = "CLEARED • %d FAULTS" % maxi(0, int(p["best_faults"]))
				tag_lbl.add_theme_color_override("font_color", COL_GREEN)
			else:
				tag_lbl.text = "STAGE %02d • READY" % (i + 1) if int(p["attempts"]) == 0 else "ATTEMPTS: %d" % int(p["attempts"])
				tag_lbl.add_theme_color_override("font_color", COL_SAFFRON)

	if not _rto_exam_card_refs.is_empty():
		var rp := get_lesson_progress("L06_rto_license")
		_populate_star_row(_rto_exam_card_refs["stars_box"] as HBoxContainer, int(rp["best_stars"]), 18.0)
		var rto_ok := bool(rp["rto_passed"])
		var st_lbl: Label = _rto_exam_card_refs["status_lbl"]
		var m_lbl: Label = _rto_exam_card_refs["meta_lbl"]
		if rto_ok:
			st_lbl.text = "STATUS: MCWG LICENSE APPROVED"
			st_lbl.add_theme_color_override("font_color", COL_GREEN)
			m_lbl.text = "Best Faults: %d  •  Attempts: %d" % [maxi(0, int(rp["best_faults"])), int(rp["attempts"])]
		else:
			st_lbl.text = "STATUS: EXAM PENDING"
			st_lbl.add_theme_color_override("font_color", COL_SAFFRON)
			m_lbl.text = "Attempts: %d  •  Zero faults required to pass" % int(rp["attempts"])

	var gradable_count := maxi(1, total_lessons - 1)
	_career_stats_lbl.text = "%d / %d ★ (%d/%d)" % [total_stars, max_stars, completed_count, gradable_count]

	var licensed := bool(_progress.get("rto_license_earned", false))
	if licensed:
		_rto_badge_lbl.text = "RTO PASSED"
		_rto_badge_lbl.add_theme_color_override("font_color", COL_GREEN)
	else:
		_rto_badge_lbl.text = "RTO PENDING"
		_rto_badge_lbl.add_theme_color_override("font_color", COL_SAFFRON)


# ---------------------------------------------------------------------------
# Active Ride Top-Right Matte Pause / Restart Bar & Pause Modal
# ---------------------------------------------------------------------------

func _build_ride_bar() -> void:
	_ride_bar_layer = CanvasLayer.new()
	_ride_bar_layer.layer = 25
	_ride_bar_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_ride_bar_layer.visible = false
	add_child(_ride_bar_layer)

	var bar := HBoxContainer.new()
	bar.anchor_left = 1.0
	bar.anchor_right = 1.0
	bar.anchor_top = 0.0
	bar.anchor_bottom = 0.0
	bar.offset_left = -150.0
	bar.offset_right = -14.0
	bar.offset_top = 10.0
	bar.offset_bottom = 64.0
	bar.add_theme_constant_override("separation", 8)
	_ride_bar_layer.add_child(bar)

	var restart_btn := Button.new()
	restart_btn.tooltip_text = "Restart"
	restart_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	restart_btn.icon = _load_icon("restart.png")
	restart_btn.expand_icon = true
	restart_btn.custom_minimum_size = Vector2(64, 54)
	restart_btn.focus_mode = Control.FOCUS_NONE
	_apply_font(restart_btn, _font_semibold, 14)
	_apply_button_style(restart_btn, COL_CARBON, COL_HAIRLINE, 3)
	restart_btn.pressed.connect(func():
		if _session_active:
			_restart_session()
	)
	bar.add_child(restart_btn)

	var pause_btn := Button.new()
	pause_btn.tooltip_text = "Pause"
	pause_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_btn.icon = _load_icon("pause.png")
	pause_btn.expand_icon = true
	pause_btn.custom_minimum_size = Vector2(64, 54)
	pause_btn.focus_mode = Control.FOCUS_NONE
	_apply_font(pause_btn, _font_semibold, 14)
	_apply_button_style(pause_btn, COL_CARBON, COL_SAFFRON, 3)
	pause_btn.pressed.connect(_toggle_pause)
	bar.add_child(pause_btn)


func _build_pause_panel() -> void:
	var modal := _create_modal_layer(32, 0.36)
	_pause_layer = modal["layer"]

	var inner := _make_modal_panel(_pause_layer, 0.045, 0.10, 0.46, 0.90)
	_pause_panel = inner.get_parent().get_parent().get_parent() as PanelContainer

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_child(scroll)

	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 10)
	scroll.add_child(v)

	var hdr_row := HBoxContainer.new()
	hdr_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr_row.add_theme_constant_override("separation", 10)
	v.add_child(hdr_row)
	hdr_row.add_child(_make_icon_rect("pause.png", Vector2(24, 24), COL_SAFFRON))
	var hdr := Label.new()
	hdr.text = "PAUSED"
	_apply_font(hdr, _font_bold, 38, COL_WHITE)
	hdr_row.add_child(hdr)

	_pause_lesson_lbl = Label.new()
	_pause_lesson_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_lesson_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_font(_pause_lesson_lbl, _font_medium, 15, COL_MUTED)
	v.add_child(_pause_lesson_lbl)

	var resume_btn := Button.new()
	resume_btn.text = "RESUME RIDE"
	resume_btn.custom_minimum_size = Vector2(300, 46)
	_apply_font(resume_btn, _font_bold, 16)
	_apply_button_style(resume_btn, COL_SAFFRON, COL_SAFFRON, 3, 1, Color(0.07, 0.08, 0.10))
	resume_btn.pressed.connect(func(): _set_paused(false))
	v.add_child(resume_btn)
	var camera := Button.new()
	camera.text = "Switch camera"
	camera.icon = _load_icon("camera.png")
	camera.expand_icon = true
	camera.custom_minimum_size.y = 48
	_apply_font(camera, _font_semibold, 18)
	_apply_button_style(camera,COL_SURFACE,COL_HAIRLINE,8)
	camera.pressed.connect(func():
		if is_instance_valid(_cockpit):
			_cockpit.toggle_camera()
		_set_paused(false)
	)
	v.add_child(camera)

	var restart_btn := Button.new()
	restart_btn.text = "Restart Session"
	restart_btn.icon = _load_icon("restart.png")
	restart_btn.expand_icon = true
	restart_btn.custom_minimum_size = Vector2(300, 44)
	_apply_font(restart_btn, _font_semibold, 15)
	_apply_button_style(restart_btn, COL_SURFACE, COL_HAIRLINE, 3)
	restart_btn.pressed.connect(func():
		_set_paused(false)
		_restart_session()
	)
	v.add_child(restart_btn)

	var handbook_btn := Button.new()
	handbook_btn.text = "Rider handbook"
	handbook_btn.icon = _load_icon("handbook.png")
	handbook_btn.expand_icon = true
	handbook_btn.custom_minimum_size = Vector2(300, 44)
	_apply_font(handbook_btn, _font_semibold, 15)
	_apply_button_style(handbook_btn, COL_SURFACE, COL_HAIRLINE, 3)
	handbook_btn.pressed.connect(func(): _open_handbook(0))
	v.add_child(handbook_btn)

	var settings_btn := Button.new()
	settings_btn.text = "Settings"
	settings_btn.icon = _load_icon("settings.png")
	settings_btn.expand_icon = true
	settings_btn.custom_minimum_size = Vector2(300, 44)
	_apply_font(settings_btn, _font_semibold, 15)
	_apply_button_style(settings_btn, COL_SURFACE, COL_HAIRLINE, 3)
	settings_btn.pressed.connect(_open_settings)
	v.add_child(settings_btn)

	var menu_btn := Button.new()
	menu_btn.text = "Exit to Garage Menu"
	menu_btn.custom_minimum_size = Vector2(300, 44)
	_apply_font(menu_btn, _font_semibold, 15)
	_apply_button_style(menu_btn, Color(0.22, 0.10, 0.10, 0.96), COL_RED, 3)
	menu_btn.pressed.connect(_return_to_main_menu)
	v.add_child(menu_btn)


func _hide_ride_controls(paused: bool) -> void:
	if is_instance_valid(_hud):
		if paused:
			_hud._reset_all_touch_inputs()
		_hud.visible = not paused
	if is_instance_valid(_ride_bar_layer):
		_ride_bar_layer.visible = _session_active and not paused
	if is_instance_valid(_debug_stats):
		_debug_stats.visible = not paused

func _set_paused(paused: bool) -> void:
	_hide_ride_controls(paused)
	if is_inside_tree():
		get_tree().paused = paused
	if _pause_layer != null:
		_pause_layer.visible = paused
	if paused and _pause_lesson_lbl != null and _active_lesson_idx < LessonManager.LESSONS.size():
		var l: Dictionary = LessonManager.LESSONS[_active_lesson_idx]
		if str(l.get("id", "")) == "FREE_ROAM":
			var zinfo := LessonManager.get_free_roam_zone_info(_selected_free_roam_zone)
			_pause_lesson_lbl.text = "FREE ROAM • %s — Explore all 5 districts freely" % str(zinfo.get("title", _selected_free_roam_zone))
		else:
			_pause_lesson_lbl.text = "%s\n%s" % [str(l["title"]), str(l["objective"])]


func _toggle_pause() -> void:
	if not _session_active:
		return
	var currently_paused := (_pause_layer != null and _pause_layer.visible)
	_set_paused(not currently_paused)


# ---------------------------------------------------------------------------
# Matte Settings Modal & HUD Preview (Bugs #2, #7, E6)
# ---------------------------------------------------------------------------

func _build_settings_panel() -> void:
	var modal := _create_modal_layer(34, 0.74)
	_settings_layer = modal["layer"]

	var inner := _make_modal_panel(_settings_layer, 0.09, 0.055, 0.91, 0.945)
	_settings_panel = inner.get_parent().get_parent().get_parent() as PanelContainer

	var settings_scroll := ScrollContainer.new()
	settings_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	settings_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_child(settings_scroll)

	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 12)
	settings_scroll.add_child(v)

	var hdr_row := HBoxContainer.new()
	hdr_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr_row.add_theme_constant_override("separation", 10)
	v.add_child(hdr_row)
	hdr_row.add_child(_make_icon_rect("settings.png", Vector2(24, 24), COL_SAFFRON))
	var hdr := Label.new()
	hdr.text = "SETTINGS"
	hdr.add_theme_font_size_override("font_size", 36)
	_apply_font(hdr, _font_bold, 38, COL_WHITE)
	hdr_row.add_child(hdr)

	var tabs := preload("res://scenes/ui/SettingsTabs.tscn").instantiate() as TabContainer
	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation",24)
	v.add_child(split)
	var rail := VBoxContainer.new()
	rail.custom_minimum_size.x = 196
	split.add_child(rail)
	tabs.tabs_visible = false
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	split.add_child(tabs)
	var options: Array[Button] = []
	for idx in tabs.get_tab_count():
		var item := Button.new()
		item.text = "  %02d    %s" % [idx+1,tabs.get_tab_title(idx).to_upper()]
		item.alignment = HORIZONTAL_ALIGNMENT_LEFT
		item.custom_minimum_size.y = 54
		item.pressed.connect(func(): tabs.current_tab = idx)
		rail.add_child(item)
		options.append(item)
	var highlight := func(index: int):
		for j in options.size():
			var active := j == index
			_apply_font(options[j],_font_semibold,18)
			_apply_button_style(options[j],COL_SAFFRON if active else COL_SURFACE,COL_SAFFRON if active else COL_SURFACE,7,1,COL_MODAL if active else COL_WHITE)
	tabs.tab_changed.connect(highlight)
	highlight.call(0)
	var mode_card := PanelContainer.new()
	mode_card.add_theme_stylebox_override("panel", _make_panel_style(COL_SURFACE, COL_HAIRLINE, 3, 1))
	tabs.custom_minimum_size.y = 364
	tabs.get_node("Controls").add_child(mode_card)
	var mode_v := VBoxContainer.new()
	mode_v.add_theme_constant_override("separation", 8)
	mode_card.add_child(mode_v)

	var mode_lbl := Label.new()
	mode_lbl.text = "CONTROL LAYOUT MODE"
	mode_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_font(mode_lbl, _font_semibold, 15, COL_MUTED)
	mode_v.add_child(mode_lbl)

	var mode_row := HBoxContainer.new()
	mode_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mode_row.add_theme_constant_override("separation", 10)
	mode_v.add_child(mode_row)
	_mode_buttons.clear()
	for pair in [
		["Classic", InputController.ControlMode.TILT_GYRO, "clutch.png"],
		["2-Finger", InputController.ControlMode.DUAL_THUMB, "steer_left.png"],
		["4-Finger Claw", InputController.ControlMode.CLAW_4F, "clutch.png"],
	]:
		var b := Button.new()
		b.text = pair[0]
		b.icon = _load_icon(str(pair[2]))
		b.expand_icon = true
		b.custom_minimum_size = Vector2(166, 52)
		_apply_font(b, _font_semibold, 15)
		var mode_val: int = pair[1]
		b.pressed.connect(func():
			_selected_mode = mode_val
			if _input != null:
				_input.set_control_mode(_selected_mode)
			if _hud != null:
				_hud._apply_current_layout()
			if _input_preview != null:
				_input_preview.set_control_mode(_selected_mode)
			if _hud_preview != null:
				_hud_preview._apply_current_layout()
			_refresh_settings_ui()
		)
		mode_row.add_child(b)
		_mode_buttons[mode_val] = b

	var tilt := preload("res://scenes/ui/Switch.tscn").instantiate() as CheckButton
	tilt.text = "Tilt / Gyro steering"
	tilt.button_pressed = _tilt_enabled
	tilt.toggled.connect(func(on: bool):
		_tilt_enabled = on
		for ctrl in [_input, _input_preview]:
			if is_instance_valid(ctrl):
				ctrl.set_tilt_enabled(on)
		for hud in [_hud, _hud_preview]:
			if is_instance_valid(hud):
				hud._reset_all_touch_inputs()
				hud._apply_current_layout()
	)
	tabs.get_node("Controls").add_child(tilt)
	var layout := Button.new()
	layout.text = "Customize layout"
	layout.icon = _load_icon("settings.png")
	layout.expand_icon = true
	_apply_button_style(layout, COL_SAFFRON, COL_SAFFRON, 6, 1, Color(0.07,0.08,0.10))
	layout.pressed.connect(func(): _edit_hud_btn.pressed.emit())
	tabs.get_node("Controls").add_child(layout)
	_kick_chk = preload("res://scenes/ui/Switch.tscn").instantiate() as CheckButton
	_kick_chk.text = "Classic Kick-Start Only Mode (Disables Electric Start)"
	_apply_font(_kick_chk, _font_medium, 15, COL_WHITE)
	_kick_chk.toggled.connect(func(on: bool):
		_kick_only_override = on
		if _bike != null:
			_bike.config.kick_only_mode = on
	)
	tabs.get_node("Controls").add_child(_kick_chk)

	_mir_chk = preload("res://scenes/ui/Switch.tscn").instantiate() as CheckButton
	_mir_chk.text = "Working Side Mirrors (SubViewport)"
	_mir_chk.button_pressed = true
	_apply_font(_mir_chk, _font_medium, 15, COL_WHITE)
	_mir_chk.toggled.connect(func(on: bool):
		_mirrors_enabled = on
		if _cockpit != null:
			_cockpit.mirrors_enabled = on
	)
	tabs.get_node("Graphics").add_child(_mir_chk)
	var center := preload("res://scenes/ui/Switch.tscn").instantiate() as CheckButton
	center.text = "Return view after 2 seconds while moving"
	center.button_pressed = CockpitAnimator.auto_center
	center.toggled.connect(func(on: bool): CockpitAnimator.auto_center = on)
	tabs.get_node("Camera").add_child(center)
	var gain := HSlider.new()
	gain.min_value = 0.5
	gain.max_value = 2.5
	gain.step = 0.1
	gain.value = CockpitAnimator.look_gain
	gain.value_changed.connect(func(v: float): CockpitAnimator.look_gain = v)
	var caption := Label.new()
	caption.text = "Look sensitivity"
	tabs.get_node("Camera").add_child(caption)
	tabs.get_node("Camera").add_child(gain)

	_coach_chk = preload("res://scenes/ui/Switch.tscn").instantiate() as CheckButton
	_coach_chk.text = "Live Riding Coach Feedback"
	_coach_chk.button_pressed = true
	_apply_font(_coach_chk, _font_medium, 15, COL_WHITE)
	_coach_chk.toggled.connect(func(on: bool):
		_coach_enabled = on
		if _bike != null:
			_bike.set_meta("beginner_coach_enabled", on)
		if _hud != null:
			_hud.set_coach_visible(on)
	)
	tabs.get_node("Gameplay").add_child(_coach_chk)

	_fps_chk = preload("res://scenes/ui/Switch.tscn").instantiate() as CheckButton
	_fps_chk.text = "Show Live FPS Overlay"
	_fps_chk.button_pressed = _fps_overlay_enabled
	_apply_font(_fps_chk, _font_medium, 15, COL_WHITE)
	_fps_chk.toggled.connect(func(on: bool):
		_fps_overlay_enabled = on
		if _hud != null and _hud.has_method("set_fps_overlay_visible"):
			_hud.call("set_fps_overlay_visible", on)
	)
	tabs.get_node("Gameplay").add_child(_fps_chk)

	var native := preload("res://scenes/ui/Switch.tscn").instantiate() as CheckButton
	native.text = "Experimental Rust bike (next ride)"
	native.button_pressed = _native_bike
	native.toggled.connect(func(enabled: bool): _native_bike = enabled)
	tabs.get_node("Gameplay").add_child(native)

	var dbg_chk := preload("res://scenes/ui/Switch.tscn").instantiate() as CheckButton
	dbg_chk.text = "Show Debug Perf Stats & BENCH (FPS / DC / Tris)"
	dbg_chk.button_pressed = false
	_apply_font(dbg_chk, _font_medium, 15, COL_WHITE)
	dbg_chk.toggled.connect(func(on: bool):
		if _debug_stats != null:
			_debug_stats.set_overlay_enabled(on)
	)
	tabs.get_node("Gameplay").add_child(dbg_chk)

	var bench_btn := Button.new()
	bench_btn.text = "Run Perf Bench (6x10s, On-Screen Table)"
	bench_btn.custom_minimum_size = Vector2(0, 38)
	_apply_font(bench_btn, _font_semibold, 14)
	_apply_button_style(bench_btn, COL_CARBON, COL_SAFFRON, 3)
	bench_btn.pressed.connect(func():
		if _settings_layer != null:
			_settings_layer.visible = false
		_set_paused(false)
		if _debug_stats != null:
			_debug_stats.set_overlay_enabled(true)
			dbg_chk.set_pressed_no_signal(true)
			_debug_stats.bench_context_label = "%s %.2f" % [WorldBuilder.quality_preset.to_upper(), _render_scale_3d]
			_debug_stats.start_bench(10.0)
	)
	tabs.get_node("Gameplay").add_child(bench_btn)

	var amb_chk := preload("res://scenes/ui/Switch.tscn").instantiate() as CheckButton
	amb_chk.text = "Ambient City Soundscape (Horns / Market / River)"
	amb_chk.button_pressed = _city_ambience_enabled
	_apply_font(amb_chk, _font_medium, 15, COL_WHITE)
	amb_chk.toggled.connect(func(on: bool):
		_city_ambience_enabled = on
		if _audio != null:
			_audio.city_ambience_enabled = on
	)
	tabs.get_node("Audio").add_child(amb_chk)

	var qual_row := HBoxContainer.new()
	qual_row.add_theme_constant_override("separation", 8)
	var qual_lbl := Label.new()
	qual_lbl.text = "Graphics Quality (Live):"
	_apply_font(qual_lbl, _font_medium, 14, COL_WHITE)
	qual_row.add_child(qual_lbl)
	_quality_opt = OptionButton.new()
	_quality_opt.add_item("Low (No Shadows)", 0)
	_quality_opt.add_item("Medium (Default)", 1)
	_quality_opt.add_item("High (Full Look)", 2)
	_quality_opt.select(0 if WorldBuilder.quality_preset == "low" else (2 if WorldBuilder.quality_preset == "high" else 1))
	_apply_font(_quality_opt, _font_semibold, 14, COL_WHITE)
	_quality_opt.item_selected.connect(func(idx: int):
		var preset := "low" if idx == 0 else ("high" if idx == 2 else "medium")
		_apply_quality_preset(preset)
	)
	qual_row.add_child(_quality_opt)
	tabs.get_node("Graphics").add_child(qual_row)

	var gfx_row := HBoxContainer.new()
	gfx_row.add_theme_constant_override("separation", 8)
	var gfx_lbl := Label.new()
	gfx_lbl.text = "Graphics Density:"
	_apply_font(gfx_lbl, _font_medium, 14, COL_WHITE)
	gfx_row.add_child(gfx_lbl)
	var gfx_opt := OptionButton.new()
	gfx_opt.add_item("Low", 0)
	gfx_opt.add_item("Medium", 1)
	gfx_opt.add_item("High (GTA)", 2)
	gfx_opt.select(2)
	_apply_font(gfx_opt, _font_semibold, 14, COL_WHITE)
	gfx_opt.item_selected.connect(func(idx: int):
		WorldBuilder.graphics_quality = "low" if idx == 0 else ("medium" if idx == 1 else "high")
	)
	gfx_row.add_child(gfx_opt)
	tabs.get_node("Graphics").add_child(gfx_row)

	var scale_row := HBoxContainer.new()
	scale_row.add_theme_constant_override("separation", 8)
	var scale_lbl := Label.new()
	scale_lbl.text = "3D Render Scale (HUD Native):"
	_apply_font(scale_lbl, _font_medium, 14, COL_WHITE)
	scale_row.add_child(scale_lbl)
	_scale_opt = OptionButton.new()
	_scale_opt.add_item("0.75 (Default)", 0)
	_scale_opt.add_item("1.0 (Native)", 1)
	_scale_opt.select(0 if _render_scale_3d < 0.99 else 1)
	_apply_font(_scale_opt, _font_semibold, 14, COL_WHITE)
	_scale_opt.item_selected.connect(func(idx: int):
		_apply_render_scale(0.75 if idx == 0 else 1.0)
	)
	scale_row.add_child(_scale_opt)
	tabs.get_node("Graphics").add_child(scale_row)

	var tod_row := HBoxContainer.new()
	tod_row.add_theme_constant_override("separation", 8)
	var tod_lbl := Label.new()
	tod_lbl.text = "Time of day (next ride)"
	_apply_font(tod_lbl, _font_medium, 14, COL_WHITE)
	tod_row.add_child(tod_lbl)
	var tod_opt := OptionButton.new()
	tod_opt.add_item("Morning", 0)
	tod_opt.add_item("Golden Hour", 1)
	tod_opt.add_item("Sunset Dusk", 2)
	tod_opt.add_item("Day / night cycle", 3)
	tod_opt.select(1)
	_apply_font(tod_opt, _font_semibold, 14, COL_WHITE)
	tod_opt.item_selected.connect(func(idx: int):
		WorldBuilder.time_of_day = ["morning", "golden_hour", "dusk", "cycle"][idx]
	)
	tod_row.add_child(tod_opt)
	tabs.get_node("Graphics").add_child(tod_row)
	var rain := preload("res://scenes/ui/Switch.tscn").instantiate() as CheckButton
	rain.text = "Rain (next ride)"
	rain.toggled.connect(func(enabled: bool): _rain = enabled)
	tabs.get_node("Graphics").add_child(rain)

	_edit_hud_btn = Button.new()
	_edit_hud_btn.text = "Customize HUD Layout (Drag & Resize Controls)"
	_edit_hud_btn.icon = _load_icon("edit_hud.png")
	_edit_hud_btn.expand_icon = true
	_edit_hud_btn.custom_minimum_size = Vector2(0, 46)
	_apply_font(_edit_hud_btn, _font_semibold, 15)
	_apply_button_style(_edit_hud_btn, COL_SURFACE, COL_SAFFRON, 3)
	_edit_hud_btn.pressed.connect(func():
		_settings_layer.visible = false
		_set_paused(false)
		if _hud != null:
			_hud.set_edit_mode(true)
		else:
			_enter_menu_hud_preview()
	)
	tabs.get_node("HUD layout").add_child(_edit_hud_btn)

	for tab in tabs.get_children():
		for control in tab.get_children():
			control.custom_minimum_size.y = maxf(control.custom_minimum_size.y, 48.0)
	var row_actions := HBoxContainer.new()
	row_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	row_actions.add_theme_constant_override("separation", 14)
	v.add_child(row_actions)

	_settings_menu_btn = Button.new()
	_settings_menu_btn.text = "Back to Main Menu"
	_settings_menu_btn.custom_minimum_size = Vector2(190, 44)
	_apply_font(_settings_menu_btn, _font_semibold, 15)
	_apply_button_style(_settings_menu_btn, Color(0.22, 0.10, 0.10, 0.96), COL_RED, 3)
	_settings_menu_btn.pressed.connect(_return_to_main_menu)
	row_actions.add_child(_settings_menu_btn)

	_settings_close_btn = Button.new()
	_settings_close_btn.text = "Resume"
	_settings_close_btn.custom_minimum_size = Vector2(170, 44)
	_apply_font(_settings_close_btn, _font_bold, 15)
	_apply_button_style(_settings_close_btn, COL_SAFFRON, COL_SAFFRON, 3, 1, Color(0.07, 0.08, 0.10))
	_settings_close_btn.pressed.connect(_close_settings)
	row_actions.add_child(_settings_close_btn)


func _refresh_settings_ui() -> void:
	for mode_val in _mode_buttons.keys():
		var b: Button = _mode_buttons[mode_val]
		var selected: bool = (int(mode_val) == _selected_mode)
		_apply_button_style(
			b,
			COL_SAFFRON if selected else COL_CARBON,
			COL_SAFFRON if selected else COL_HAIRLINE,
			3,
			1,
			Color(0.07, 0.08, 0.10) if selected else COL_WHITE
		)
	if _kick_chk != null:
		_kick_chk.set_pressed_no_signal(_kick_only_override)
	if _mir_chk != null:
		_mir_chk.set_pressed_no_signal(_mirrors_enabled)
	if _coach_chk != null:
		_coach_chk.set_pressed_no_signal(_coach_enabled)
	if _fps_chk != null:
		_fps_chk.set_pressed_no_signal(_fps_overlay_enabled)
	if _scale_opt != null:
		_scale_opt.select(0 if _render_scale_3d < 0.99 else 1)
	if _quality_opt != null:
		_quality_opt.select(0 if WorldBuilder.quality_preset == "low" else (2 if WorldBuilder.quality_preset == "high" else 1))
	var in_menu := (_menu_layer != null and _menu_layer.visible) or not _session_active
	if _settings_menu_btn != null:
		_settings_menu_btn.visible = not in_menu
	if _settings_close_btn != null:
		_settings_close_btn.text = "Close" if in_menu else "Resume"
	if _edit_hud_btn != null:
		_edit_hud_btn.disabled = false


func _apply_quality_preset(preset: String) -> void:
	WorldBuilder.quality_preset = preset
	if _world_container != null:
		WorldBuilder.apply_quality_preset(_world_container, preset)
	if _cockpit != null:
		_cockpit.mirror_update_stride = WorldBuilder.get_mirror_update_stride(preset)


func _apply_render_scale(scale_val: float) -> void:
	_render_scale_3d = clampf(scale_val, 0.5, 1.0)
	var vp := get_viewport()
	if vp != null:
		vp.scaling_3d_scale = _render_scale_3d


func _open_settings() -> void:
	_refresh_settings_ui()
	if _session_active and (_pause_layer == null or not _pause_layer.visible) and is_inside_tree():
		_hide_ride_controls(true)
		get_tree().paused = true
	_settings_layer.visible = true


func _close_settings() -> void:
	_settings_layer.visible = false
	if _session_active and (_pause_layer == null or not _pause_layer.visible) and is_inside_tree():
		_hide_ride_controls(false)
		get_tree().paused = false


func _build_hud_preview_backdrop() -> void:
	_hud_preview_layer = CanvasLayer.new()
	_hud_preview_layer.layer = 5
	_hud_preview_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_hud_preview_layer.visible = false
	add_child(_hud_preview_layer)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.11, 0.125, 0.155, 1.0)
	_hud_preview_layer.add_child(bg)

	var hint := Label.new()
	hint.text = "HUD LAYOUT PREVIEW (%s)" % InputController.mode_to_name(_selected_mode)
	hint.name = "PreviewHint"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.anchor_left = 0.0
	hint.anchor_right = 1.0
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = 0.0
	hint.offset_right = 0.0
	hint.offset_top = -36.0
	hint.offset_bottom = -8.0
	_apply_font(hint, _font_semibold, 14, COL_MUTED)
	_hud_preview_layer.add_child(hint)


func _enter_menu_hud_preview() -> void:
	_exit_menu_hud_preview(false)
	if _menu_layer != null:
		_menu_layer.visible = false
	if _hud_preview_layer != null:
		var hint := _hud_preview_layer.get_node_or_null("PreviewHint") as Label
		if hint != null:
			hint.text = "HUD LAYOUT PREVIEW (%s)" % InputController.mode_to_name(_selected_mode)
		_hud_preview_layer.visible = true

	_input_preview = InputController.new()
	_input_preview.control_mode = _selected_mode
	_input_preview.tilt_override = int(_tilt_enabled)
	add_child(_input_preview)

	_hud_preview = CockpitHUD.new()
	_hud_preview.input_ctrl = _input_preview
	_hud_preview.open_settings_requested.connect(func():
		_exit_menu_hud_preview()
		_open_settings()
	)
	add_child(_hud_preview)
	_hud_preview.set_coach_visible(false)
	if _hud_preview.has_method("set_fps_overlay_visible"):
		_hud_preview.call("set_fps_overlay_visible", _fps_overlay_enabled)
	_hud_preview.set_edit_mode(true)


func _exit_menu_hud_preview(restore_menu: bool = true) -> void:
	if _hud_preview != null:
		if _hud_preview.edit_mode:
			_hud_preview.set_edit_mode(false)
		_hud_preview.queue_free()
		_hud_preview = null
	if _input_preview != null:
		_input_preview.queue_free()
		_input_preview = null
	if _hud_preview_layer != null:
		_hud_preview_layer.visible = false
	if restore_menu and not _session_active and _menu_layer != null:
		_menu_layer.visible = true


func _build_quit_confirm_panel() -> void:
	var modal := _create_modal_layer(45, 0.78)
	_quit_confirm_layer = modal["layer"]

	var inner := _make_modal_panel(_quit_confirm_layer, 0.28, 0.30, 0.72, 0.70)
	_quit_confirm_panel = inner.get_parent().get_parent().get_parent() as PanelContainer
	inner.alignment = BoxContainer.ALIGNMENT_CENTER

	var hdr := Label.new()
	hdr.text = "EXIT BHARAT MOTO SIM?"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_font(hdr, _font_bold, 38, COL_WHITE)
	inner.add_child(hdr)

	var body := Label.new()
	body.text = "Your career progress and HUD layouts are saved.\nPress Back again or tap Exit to close the app."
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_font(body, _font_medium, 15, COL_MUTED)
	inner.add_child(body)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	inner.add_child(row)

	var cancel_btn := Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(150, 44)
	_apply_font(cancel_btn, _font_semibold, 15)
	_apply_button_style(cancel_btn, COL_SURFACE, COL_HAIRLINE, 3)
	cancel_btn.pressed.connect(func(): _quit_confirm_layer.visible = false)
	row.add_child(cancel_btn)

	var exit_btn := Button.new()
	exit_btn.text = "Exit App"
	exit_btn.custom_minimum_size = Vector2(150, 44)
	_apply_font(exit_btn, _font_bold, 15)
	_apply_button_style(exit_btn, Color(0.28, 0.11, 0.11, 0.98), COL_RED, 3)
	exit_btn.pressed.connect(func():
		if is_inside_tree():
			get_tree().quit()
	)
	row.add_child(exit_btn)


# ---------------------------------------------------------------------------
# Illustrated Rider handbook Modal (Control._draw() + Pro-Tip Chips)
# ---------------------------------------------------------------------------

func _build_handbook_panel() -> void:
	var modal := _create_modal_layer(40, 0.78)
	_handbook_layer = modal["layer"]

	var inner := _make_modal_panel(_handbook_layer, 0.06, 0.06, 0.94, 0.94)
	_handbook_panel = inner.get_parent().get_parent().get_parent() as PanelContainer

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	inner.add_child(top_bar)

	top_bar.add_child(_make_icon_rect("handbook.png", Vector2(26, 26), COL_SAFFRON))

	var hdr := Label.new()
	hdr.text = "BEGINNER RIDER HANDBOOK"
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_font(hdr, _font_bold, 38, COL_WHITE)
	top_bar.add_child(hdr)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = Vector2(104, 40)
	_apply_font(close_btn, _font_semibold, 15)
	_apply_button_style(close_btn, Color(0.24, 0.10, 0.10, 0.96), COL_RED, 3)
	close_btn.pressed.connect(func(): _handbook_layer.visible = false)
	top_bar.add_child(close_btn)

	var tabs_row := HBoxContainer.new()
	tabs_row.add_theme_constant_override("separation", 8)
	inner.add_child(tabs_row)

	_handbook_topic_btns.clear()
	for i in range(HANDBOOK_TOPICS.size()):
		var t: Dictionary = HANDBOOK_TOPICS[i]
		var tb := Button.new()
		tb.text = str(t["tab"])
		tb.icon = _load_icon(str(t["icon"]))
		tb.expand_icon = true
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(110, 42)
		_apply_font(tb, _font_semibold, 14)
		tb.pressed.connect(_select_handbook_topic.bind(i))
		tabs_row.add_child(tb)
		_handbook_topic_btns.append(tb)

	var content_split := HBoxContainer.new()
	content_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_split.add_theme_constant_override("separation", 14)
	inner.add_child(content_split)

	# Left Visual Diagram Canvas
	var diag_card := PanelContainer.new()
	diag_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	diag_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	diag_card.size_flags_stretch_ratio = 1.12
	diag_card.add_theme_stylebox_override("panel", _make_panel_style(Color(0.085, 0.095, 0.118, 0.98), COL_HAIRLINE, 3, 1))
	content_split.add_child(diag_card)

	var diag_v := VBoxContainer.new()
	diag_v.add_theme_constant_override("separation", 8)
	diag_card.add_child(diag_v)

	_handbook_title_lbl = Label.new()
	_apply_font(_handbook_title_lbl, _font_bold, 18, COL_SAFFRON)
	diag_v.add_child(_handbook_title_lbl)

	_handbook_diagram = HandbookDiagram.new()
	_handbook_diagram.font_bold = _font_bold
	_handbook_diagram.font_semibold = _font_semibold
	_handbook_diagram.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_handbook_diagram.size_flags_vertical = Control.SIZE_EXPAND_FILL
	diag_v.add_child(_handbook_diagram)

	# Right Concise Pro-Tip Chips
	var tips_scroll := ScrollContainer.new()
	tips_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tips_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tips_scroll.size_flags_stretch_ratio = 0.88
	content_split.add_child(tips_scroll)

	_handbook_tips_box = VBoxContainer.new()
	_handbook_tips_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_handbook_tips_box.add_theme_constant_override("separation", 10)
	tips_scroll.add_child(_handbook_tips_box)

	var nav_row := HBoxContainer.new()
	nav_row.alignment = BoxContainer.ALIGNMENT_CENTER
	nav_row.add_theme_constant_override("separation", 16)
	inner.add_child(nav_row)

	_handbook_prev_btn = Button.new()
	_handbook_prev_btn.text = "◀ Previous Guide"
	_handbook_prev_btn.custom_minimum_size = Vector2(190, 42)
	_apply_font(_handbook_prev_btn, _font_semibold, 15)
	_apply_button_style(_handbook_prev_btn, COL_SURFACE, COL_HAIRLINE, 3)
	_handbook_prev_btn.pressed.connect(func(): _select_handbook_topic(_handbook_idx - 1))
	nav_row.add_child(_handbook_prev_btn)

	_handbook_next_btn = Button.new()
	_handbook_next_btn.text = "Next Guide ▶"
	_handbook_next_btn.custom_minimum_size = Vector2(190, 42)
	_apply_font(_handbook_next_btn, _font_bold, 15)
	_apply_button_style(_handbook_next_btn, COL_SAFFRON, COL_SAFFRON, 3, 1, Color(0.07, 0.08, 0.10))
	_handbook_next_btn.pressed.connect(func(): _select_handbook_topic(_handbook_idx + 1))
	nav_row.add_child(_handbook_next_btn)

	_select_handbook_topic(0)


func _open_handbook(topic_idx: int = 0) -> void:
	_select_handbook_topic(topic_idx)
	_handbook_layer.visible = true


func _select_handbook_topic(topic_idx: int) -> void:
	_handbook_idx = clampi(topic_idx, 0, HANDBOOK_TOPICS.size() - 1)
	var topic: Dictionary = HANDBOOK_TOPICS[_handbook_idx]
	_handbook_title_lbl.text = str(topic["title"])
	if _handbook_diagram != null:
		_handbook_diagram.set_topic(_handbook_idx)

	for ch in _handbook_tips_box.get_children():
		_handbook_tips_box.remove_child(ch)
		ch.queue_free()
	var tips: Array = topic.get("tips", [])
	for tip_v in tips:
		var tip: Dictionary = tip_v
		var accent: Color = tip.get("color", COL_SAFFRON)
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", _make_panel_style(COL_SURFACE, COL_HAIRLINE, 3, 1))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		chip.add_child(row)

		var badge_p := PanelContainer.new()
		badge_p.custom_minimum_size = Vector2(76, 0)
		badge_p.add_theme_stylebox_override("panel", _make_panel_style(Color(accent.r * 0.20, accent.g * 0.20, accent.b * 0.20, 0.96), accent, 3, 1))
		var bl := Label.new()
		bl.text = str(tip.get("tag", "TIP"))
		bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_apply_font(bl, _font_bold, 14, accent)
		badge_p.add_child(bl)
		row.add_child(badge_p)

		var tl := Label.new()
		tl.text = str(tip.get("text", ""))
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_apply_font(tl, _font_medium, 15, COL_WHITE)
		row.add_child(tl)

		_handbook_tips_box.add_child(chip)

	for i in range(_handbook_topic_btns.size()):
		var tb := _handbook_topic_btns[i]
		var active := (i == _handbook_idx)
		_apply_button_style(
			tb,
			COL_SAFFRON if active else COL_CARBON,
			COL_SAFFRON if active else COL_HAIRLINE,
			3,
			1,
			Color(0.07, 0.08, 0.10) if active else COL_WHITE
		)

	_handbook_prev_btn.disabled = (_handbook_idx <= 0)
	_handbook_next_btn.disabled = (_handbook_idx >= HANDBOOK_TOPICS.size() - 1)


# ---------------------------------------------------------------------------
# Visual Debrief Scorecard (Stars, Stamp Badge, Sub-Score Progress Bars)
# ---------------------------------------------------------------------------

func _build_debrief_panel() -> void:
	var modal := _create_modal_layer(35, 0.78)
	_debrief_layer = modal["layer"]

	var inner := _make_modal_panel(_debrief_layer, 0.18, 0.10, 0.82, 0.90)
	_debrief_panel = inner.get_parent().get_parent().get_parent() as PanelContainer

	var stars_row := HBoxContainer.new()
	stars_row.alignment = BoxContainer.ALIGNMENT_CENTER
	stars_row.add_theme_constant_override("separation", 14)
	inner.add_child(stars_row)
	_debrief_star_rects.clear()
	for _i in range(3):
		var sr := _make_icon_rect("star_off.png", Vector2(44, 44), Color(0.42, 0.46, 0.54))
		stars_row.add_child(sr)
		_debrief_star_rects.append(sr)

	_debrief_title_lbl = Label.new()
	_debrief_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_font(_debrief_title_lbl, _font_bold, 26, COL_WHITE)
	inner.add_child(_debrief_title_lbl)

	_debrief_stamp_lbl = Label.new()
	_debrief_stamp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_font(_debrief_stamp_lbl, _font_bold, 18, COL_SAFFRON)
	inner.add_child(_debrief_stamp_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inner.add_child(scroll)

	var sc_v := VBoxContainer.new()
	sc_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc_v.add_theme_constant_override("separation", 10)
	scroll.add_child(sc_v)

	_debrief_bars_box = VBoxContainer.new()
	_debrief_bars_box.add_theme_constant_override("separation", 8)
	sc_v.add_child(_debrief_bars_box)

	_debrief_chips_box = HFlowContainer.new()
	_debrief_chips_box.add_theme_constant_override("h_separation", 8)
	_debrief_chips_box.add_theme_constant_override("v_separation", 8)
	sc_v.add_child(_debrief_chips_box)

	_debrief_lbl = Label.new()
	_debrief_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_debrief_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_font(_debrief_lbl, _font_medium, 15, COL_MUTED)
	sc_v.add_child(_debrief_lbl)

	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 14)
	inner.add_child(h)

	var retry := Button.new()
	retry.text = "Retry Session"
	retry.icon = _load_icon("restart.png")
	retry.expand_icon = true
	retry.custom_minimum_size = Vector2(190, 44)
	_apply_font(retry, _font_bold, 15)
	_apply_button_style(retry, COL_SAFFRON, COL_SAFFRON, 3, 1, Color(0.07, 0.08, 0.10))
	retry.pressed.connect(func():
		_debrief_layer.visible = false
		_restart_session()
	)
	h.add_child(retry)

	var menu := Button.new()
	menu.text = "Garage Menu"
	menu.custom_minimum_size = Vector2(190, 44)
	_apply_font(menu, _font_semibold, 15)
	_apply_button_style(menu, COL_SURFACE, COL_HAIRLINE, 3)
	menu.pressed.connect(_return_to_main_menu)
	h.add_child(menu)


func _add_score_bar(label_text: String, value: float, max_val: float, bar_col: Color) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(210, 0)
	_apply_font(lbl, _font_semibold, 15, COL_WHITE)
	row.add_child(lbl)

	var pb := ProgressBar.new()
	pb.max_value = max_val
	pb.value = clampf(value, 0.0, max_val)
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb.custom_minimum_size = Vector2(0, 22)
	pb.show_percentage = false
	var bg_sb := _make_panel_style(COL_SURFACE, COL_HAIRLINE, 3, 1)
	bg_sb.content_margin_left = 0
	bg_sb.content_margin_right = 0
	bg_sb.content_margin_top = 0
	bg_sb.content_margin_bottom = 0
	var fill_sb := _make_panel_style(bar_col, bar_col, 2, 0)
	fill_sb.content_margin_left = 0
	fill_sb.content_margin_right = 0
	fill_sb.content_margin_top = 0
	fill_sb.content_margin_bottom = 0
	pb.add_theme_stylebox_override("background", bg_sb)
	pb.add_theme_stylebox_override("fill", fill_sb)
	row.add_child(pb)

	var val_lbl := Label.new()
	val_lbl.text = "%d / %d" % [int(roundf(value)), int(roundf(max_val))]
	val_lbl.custom_minimum_size = Vector2(78, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_apply_font(val_lbl, _font_bold, 15, bar_col)
	row.add_child(val_lbl)

	_debrief_bars_box.add_child(row)


func _add_debrief_chip(text: String, accent: Color) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override(
		"panel",
		_make_panel_style(Color(accent.r * 0.16, accent.g * 0.16, accent.b * 0.16, 0.96), accent, 3, 1)
	)
	var l := Label.new()
	l.text = text
	_apply_font(l, _font_semibold, 14, accent)
	p.add_child(l)
	_debrief_chips_box.add_child(p)


# ---------------------------------------------------------------------------
# Session Lifecycle
# ---------------------------------------------------------------------------

func start_free_roam(zone_id: String = "CityArterial") -> void:
	_selected_free_roam_zone = zone_id
	_start_session(LessonManager.get_free_roam_lesson_index(), zone_id)


func _build_loading_overlay() -> void:
	_loading_layer = CanvasLayer.new()
	_loading_layer.layer = 60
	_loading_layer.visible = false
	add_child(_loading_layer)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.06, 0.068, 0.085, 1.0)
	_loading_layer.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_layer.add_child(center)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 10)
	center.add_child(box)

	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(220, 4)
	bar.color = COL_SAFFRON
	box.add_child(bar)

	_loading_title_lbl = Label.new()
	_loading_title_lbl.text = "LOADING WORLD"
	_loading_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_font(_loading_title_lbl, _font_bold, 30, COL_WHITE)
	box.add_child(_loading_title_lbl)

	_loading_sub_lbl = Label.new()
	_loading_sub_lbl.text = "Preparing roads, traffic & motorcycle..."
	_loading_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_font(_loading_sub_lbl, _font_medium, 16, COL_MUTED)
	box.add_child(_loading_sub_lbl)


func _show_loading_overlay(title: String, subtitle: String) -> void:
	if _loading_layer == null:
		return
	_loading_title_lbl.text = title
	_loading_sub_lbl.text = subtitle
	_loading_layer.visible = true


func _hide_loading_overlay() -> void:
	if _loading_layer != null:
		_loading_layer.visible = false


func _log_perf_state(tag: String) -> void:
	if not OS.is_debug_build():
		return
	var node_count := get_tree().get_node_count() if is_inside_tree() else 0
	var sc := _traffic.get_sleep_counts() if _traffic != null else {"agents_total": 0, "agents_sleeping": 0, "hazards_total": 0, "hazards_sleeping": 0}
	print("PERF %s nodes=%d agents=%d(sleep=%d) hazards=%d(sleep=%d)" % [
		tag,
		node_count,
		int(sc["agents_total"]),
		int(sc["agents_sleeping"]),
		int(sc["hazards_total"]),
		int(sc["hazards_sleeping"]),
	])


func _start_session(lesson_idx: int, free_roam_zone: String = "") -> void:
	_time_load("start")
	if _loading_in_progress:
		return
	_loading_in_progress = true
	var perf_start := Time.get_ticks_usec()
	_active_lesson_idx = clampi(lesson_idx, 0, LessonManager.LESSONS.size() - 1)
	var lesson: Dictionary = LessonManager.LESSONS[_active_lesson_idx]
	var is_free_roam := (str(lesson.get("id", "")) == "FREE_ROAM")
	var zone_id := free_roam_zone if not free_roam_zone.is_empty() else _selected_free_roam_zone
	if is_free_roam:
		_selected_free_roam_zone = zone_id

	var load_title := "LOADING %s" % zone_id.to_upper() if is_free_roam else "LOADING LESSON"
	var load_sub := "Building roads, modular buildings & traffic..." if is_free_roam else str(lesson.get("title", "Preparing session..."))
	_show_loading_overlay(load_title, load_sub)
	if is_inside_tree():
		await get_tree().process_frame
	var perf_t := WorldBuilder.perf_mark("loading_frame", perf_start)

	_teardown_session()
	perf_t = WorldBuilder.perf_mark("teardown", perf_t)

	_session_active = true
	if _showroom != null:
		_showroom.set_showroom_active(false)
	_menu_layer.visible = false
	_debrief_layer.visible = false
	_settings_layer.visible = false
	_handbook_layer.visible = false
	_set_paused(false)
	_ride_bar_layer.visible = true

	# Spawn player MotorcycleBody + Blender GLB
	_bike = MotorcycleBody.new()
	_bike.use_native = _native_bike
	_bike.config = BikeConfig.new()
	_bike.config.kick_only_mode = _kick_only_override or bool(lesson.get("kick_only", false))
	_bike.set_meta("beginner_coach_enabled", _coach_enabled)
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
	_cockpit.mirror_update_stride = WorldBuilder.get_mirror_update_stride(WorldBuilder.quality_preset)
	_bike.add_child(_cockpit)

	_audio = BikeAudioController.new()
	_audio.bike_body = _bike
	_bike.add_child(_audio)

	_input = InputController.new()
	_input.bike_body = _bike
	_input.control_mode = _selected_mode
	_input.tilt_override = int(_tilt_enabled)
	add_child(_input)

	_hud = CockpitHUD.new()
	_hud.bench_control = _debug_stats._bench_btn
	_hud.bike_body = _bike
	_hud.view_rig = _cockpit
	_hud.input_ctrl = _input
	_hud.open_settings_requested.connect(_open_settings)
	_hud.exit_to_menu_requested.connect(_return_to_main_menu)
	_hud.camera_toggle_requested.connect(func(): _cockpit.toggle_camera())
	_hud.shoulder_check_changed.connect(func(d: int): _cockpit.shoulder_check_dir = d)
	if _hud.has_signal("mode_changed"):
		_hud.mode_changed.connect(func(new_mode: int): _selected_mode = new_mode)
	if _hud.has_signal("zone_warp_requested"):
		_hud.zone_warp_requested.connect(func(z_id: String):
			_selected_free_roam_zone = z_id
			if _lessons != null:
				_lessons.set_free_roam_zone(z_id)
			if _traffic != null:
				_traffic.update_sleep_states(true)
		)
	add_child(_hud)
	_hud.set_coach_visible(_coach_enabled)
	if _hud.has_method("set_fps_overlay_visible"):
		_hud.call("set_fps_overlay_visible", _fps_overlay_enabled)

	perf_t = WorldBuilder.perf_mark("bike_and_hud", perf_t)
	_traffic.bike_body = _bike
	var built: Dictionary
	if is_free_roam:
		built = _builder.build_world("FreeRoamWorld", _bike, _traffic, _lessons, zone_id)
	else:
		built = _builder.build_world(str(lesson["world"]), _bike, _traffic, _lessons)
	perf_t = WorldBuilder.perf_mark("build_world", perf_t)
	_world_container.add_child(built["root"])
	if _rain or WorldBuilder.time_of_day == "cycle":
		var weather := preload("res://scripts/world/RideWeather.gd").new()
		built["root"].add_child(weather)
		weather.setup(_bike, _rain, WorldBuilder.time_of_day == "cycle")
	perf_t = WorldBuilder.perf_mark("add_world_to_tree", perf_t)

	_stored_spawn = built["spawn"]
	_stored_checkpoints = []
	for cp in built.get("checkpoints", []):
		_stored_checkpoints.append(cp as Vector3)
	_stored_turn_zones = []
	for tz in built.get("turn_zones", []):
		_stored_turn_zones.append(tz as Dictionary)
	_stored_is_free_roam = is_free_roam
	_stored_zone_id = zone_id

	_bike.reset_bike(_stored_spawn)
	print("PERF mode bike=%s drivetrain=%s" % [
		"rust" if _bike.use_native else "gdscript",
		"rust" if _bike.drivetrain.use_native else "gdscript"])
	if _traffic != null:
		_traffic.update_sleep_states(true)

	if is_free_roam:
		if _hud.has_method("set_free_roam_mode"):
			_hud.call("set_free_roam_mode", true, zone_id)
		_lessons.start_lesson(_active_lesson_idx, _bike, _stored_checkpoints, _stored_turn_zones, zone_id)
		if _hud.has_method("set_free_roam_mode"):
			_hud.call("set_free_roam_mode", true, zone_id)
	else:
		if _hud.has_method("set_free_roam_mode"):
			_hud.call("set_free_roam_mode", false, "")
		_lessons.start_lesson(_active_lesson_idx, _bike, _stored_checkpoints, _stored_turn_zones)

	_hide_loading_overlay()
	_loading_in_progress = false
	if _debug_stats != null:
		_debug_stats.set_session_active(true)
	WorldBuilder.perf_mark("lesson_start", perf_t)
	_perf_last_usec = WorldBuilder.perf_mark("TOTAL_start_session", perf_start)
	_log_perf_state("start_state")
	_perf_frames_left = 10


func _restart_session() -> void:
	_time_load("restart")
	if _loading_in_progress:
		return
	if _bike == null or not is_instance_valid(_bike) or _world_container == null or _world_container.get_child_count() == 0:
		_start_session(_active_lesson_idx, _selected_free_roam_zone)
		return
	var perf_start := Time.get_ticks_usec()
	_session_active = true
	if _menu_layer != null:
		_menu_layer.visible = false
	if _debrief_layer != null:
		_debrief_layer.visible = false
	if _settings_layer != null:
		_settings_layer.visible = false
	if _handbook_layer != null:
		_handbook_layer.visible = false
	if _quit_confirm_layer != null:
		_quit_confirm_layer.visible = false
	_set_paused(false)
	if _ride_bar_layer != null:
		_ride_bar_layer.visible = true

	var lesson: Dictionary = LessonManager.LESSONS[clampi(_active_lesson_idx, 0, LessonManager.LESSONS.size() - 1)]
	if _bike.config != null:
		_bike.config.kick_only_mode = _kick_only_override or bool(lesson.get("kick_only", false))
	_bike.set_meta("beginner_coach_enabled", _coach_enabled)

	# Order matters: reset bike FIRST, then reset all traffic/hazards (including sleeping),
	# then recompute per-node sleep states immediately.
	_bike.reset_bike(_stored_spawn)
	print("PERF mode bike=%s drivetrain=%s" % [
		"rust" if _bike.use_native else "gdscript",
		"rust" if _bike.drivetrain.use_native else "gdscript"])
	var perf_t := WorldBuilder.perf_mark("restart_bike", perf_start)

	if _cockpit != null:
		_cockpit.shoulder_check_dir = 0
	if _traffic != null:
		_traffic.bike_body = _bike
		_traffic.reset_all()
		_traffic.update_sleep_states(true)
	perf_t = WorldBuilder.perf_mark("restart_traffic", perf_t)

	if _audio != null and _audio.has_method("reset_audio"):
		_audio.reset_audio()
	if _hud != null:
		if _hud.has_method("reset_for_restart"):
			_hud.reset_for_restart()
		_hud.set_coach_visible(_coach_enabled)
		if _hud.has_method("set_fps_overlay_visible"):
			_hud.call("set_fps_overlay_visible", _fps_overlay_enabled)

	if _stored_is_free_roam:
		if _hud != null and _hud.has_method("set_free_roam_mode"):
			_hud.call("set_free_roam_mode", true, _stored_zone_id)
		_lessons.start_lesson(_active_lesson_idx, _bike, _stored_checkpoints, _stored_turn_zones, _stored_zone_id)
		if _hud != null and _hud.has_method("set_free_roam_mode"):
			_hud.call("set_free_roam_mode", true, _stored_zone_id)
	else:
		if _hud != null and _hud.has_method("set_free_roam_mode"):
			_hud.call("set_free_roam_mode", false, "")
		_lessons.start_lesson(_active_lesson_idx, _bike, _stored_checkpoints, _stored_turn_zones)

	perf_t = WorldBuilder.perf_mark("restart_hud_lesson", perf_t)
	_perf_last_usec = WorldBuilder.perf_mark("TOTAL_restart_session", perf_start)
	_log_perf_state("restart_state")
	_perf_frames_left = 10


func _return_to_main_menu() -> void:
	_teardown_session()
	if _showroom != null:
		_showroom.set_showroom_active(true)
	_refresh_menu_progress()
	_menu_layer.visible = true


func _teardown_session() -> void:
	if _debug_stats != null:
		_debug_stats.set_session_active(false)
	_exit_menu_hud_preview(false)
	_session_active = false
	_set_paused(false)
	if _quit_confirm_layer != null:
		_quit_confirm_layer.visible = false
	if _ride_bar_layer != null:
		_ride_bar_layer.visible = false
	if _settings_layer != null:
		_settings_layer.visible = false
	if _handbook_layer != null:
		_handbook_layer.visible = false
	if _debrief_layer != null:
		_debrief_layer.visible = false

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


func _bench_take_snapshot() -> void:
	var lights: Dictionary = {}
	var envs: Dictionary = {}
	if _world_container != null:
		for n in _world_container.find_children("*", "DirectionalLight3D", true, false):
			var dl := n as DirectionalLight3D
			lights[dl] = dl.shadow_enabled
		for n in _world_container.find_children("*", "WorldEnvironment", true, false):
			var we := n as WorldEnvironment
			if we != null and we.environment != null:
				envs[we.environment] = we.environment.glow_enabled
	var life_dirs: Dictionary = {}
	if _world_container != null:
		for n in _world_container.find_children("*", "CityLifeDirector", true, false):
			life_dirs[n] = n.is_processing()
	var agent_states: Dictionary = {}
	var hazard_states: Dictionary = {}
	if _traffic != null:
		for a in _traffic.agents:
			if is_instance_valid(a):
				agent_states[a] = {"vis": a.visible, "sleep": a.is_sleeping}
		for h in _traffic.hazards:
			if is_instance_valid(h):
				hazard_states[h] = {"vis": h.visible, "sleep": h.is_sleeping}
	var vp := get_viewport()
	_bench_snapshot = {
		"mirrors_enabled": _cockpit.mirrors_enabled if _cockpit != null else _mirrors_enabled,
		"render_scale": vp.scaling_3d_scale if vp != null else 1.0,
		"lights": lights,
		"envs": envs,
		"traffic_proc": _traffic.is_processing() if _traffic != null else true,
		"life_dirs": life_dirs,
		"agent_states": agent_states,
		"hazard_states": hazard_states,
	}
	if _debug_stats != null:
		_debug_stats.bench_context_label = "%s %.2f" % [WorldBuilder.quality_preset.to_upper(), _render_scale_3d]


func _bench_restore_snapshot() -> void:
	if _bench_snapshot.is_empty():
		return
	var mir_on := bool(_bench_snapshot.get("mirrors_enabled", _mirrors_enabled))
	if _cockpit != null:
		_cockpit.mirrors_enabled = mir_on
	var vp := get_viewport()
	if vp != null:
		vp.scaling_3d_scale = float(_bench_snapshot.get("render_scale", 1.0))
	var lights: Dictionary = _bench_snapshot.get("lights", {})
	for dl_var in lights.keys():
		if is_instance_valid(dl_var):
			(dl_var as DirectionalLight3D).shadow_enabled = bool(lights[dl_var])
	var envs: Dictionary = _bench_snapshot.get("envs", {})
	for env_var in envs.keys():
		if is_instance_valid(env_var):
			(env_var as Environment).glow_enabled = bool(envs[env_var])
	var life_dirs: Dictionary = _bench_snapshot.get("life_dirs", {})
	for ld_var in life_dirs.keys():
		if is_instance_valid(ld_var):
			(ld_var as Node).set_process(bool(life_dirs[ld_var]))
	var agent_states: Dictionary = _bench_snapshot.get("agent_states", {})
	for a_var in agent_states.keys():
		if is_instance_valid(a_var):
			var st: Dictionary = agent_states[a_var]
			var a := a_var as TrafficAgent
			a.visible = bool(st["vis"])
			a.set_sleeping(bool(st["sleep"]))
	var hazard_states: Dictionary = _bench_snapshot.get("hazard_states", {})
	for h_var in hazard_states.keys():
		if is_instance_valid(h_var):
			var st: Dictionary = hazard_states[h_var]
			var h := h_var as GaliHazardAI
			h.visible = bool(st["vis"])
			h.set_sleeping(bool(st["sleep"]))
	if _traffic != null:
		_traffic.set_process(bool(_bench_snapshot.get("traffic_proc", true)))
		_traffic.update_sleep_states(true)


func _bench_apply_phase(phase: String) -> void:
	_bench_restore_snapshot()
	match phase:
		"baseline":
			pass
		"traffic_hazards_off":
			if _traffic != null:
				_traffic.set_process(false)
				for a in _traffic.agents:
					if is_instance_valid(a):
						a.visible = false
						a.set_sleeping(true)
				for h in _traffic.hazards:
					if is_instance_valid(h):
						h.visible = false
						h.set_sleeping(true)
			if _world_container != null:
				for n in _world_container.find_children("*", "CityLifeDirector", true, false):
					n.set_process(false)
		"glow_off":
			if _world_container != null:
				for n in _world_container.find_children("*", "WorldEnvironment", true, false):
					var we := n as WorldEnvironment
					if we != null and we.environment != null:
						we.environment.glow_enabled = false
		"mirrors_off":
			if _cockpit != null:
				_cockpit.mirrors_enabled = false
		"shadows_off":
			if _world_container != null:
				for n in _world_container.find_children("*", "DirectionalLight3D", true, false):
					(n as DirectionalLight3D).shadow_enabled = false
		"render_scale_0.7":
			var vp := get_viewport()
			if vp != null:
				vp.scaling_3d_scale = 0.7


func _on_lesson_updated(title: String, objective: String) -> void:
	if _hud != null:
		_hud.set_lesson_status(title, objective)


func _on_lesson_completed(summary: Dictionary) -> void:
	var delta := record_lesson_result(summary)
	if _ride_bar_layer != null:
		_ride_bar_layer.visible = false
	_set_paused(false)

	var stars := clampi(int(summary.get("stars", 0)), 0, 3)
	for i in range(_debrief_star_rects.size()):
		var earned := (i < stars)
		_debrief_star_rects[i].texture = _load_icon("star_on.png" if earned else "star_off.png")
		_debrief_star_rects[i].modulate = COL_SAFFRON if earned else Color(0.42, 0.46, 0.54, 0.72)

	_debrief_title_lbl.text = str(summary.get("lesson_title", "Completed"))
	var rto_mode := bool(summary.get("rto_mode", false))
	var rto_passed := bool(summary.get("rto_passed", false))
	if rto_mode:
		if rto_passed:
			_debrief_stamp_lbl.text = "RTO LICENSE PASSED" + ("  •  NEW BADGE UNLOCKED!" if bool(delta.get("is_new_rto_pass", false)) else "")
			_debrief_stamp_lbl.add_theme_color_override("font_color", COL_GREEN)
		else:
			_debrief_stamp_lbl.text = "RTO TEST FAILED  (%s)" % str(summary.get("rto_fail_reason", "violation"))
			_debrief_stamp_lbl.add_theme_color_override("font_color", COL_RED)
	else:
		var best_tag := "  •  NEW BEST!" if bool(delta.get("is_new_best_stars", false)) else ""
		_debrief_stamp_lbl.text = "LESSON CLEARED  (%d / 3 STARS)%s" % [stars, best_tag]
		_debrief_stamp_lbl.add_theme_color_override("font_color", COL_SAFFRON if stars > 0 else COL_MUTED)

	for ch in _debrief_bars_box.get_children():
		_debrief_bars_box.remove_child(ch)
		ch.queue_free()
	for ch in _debrief_chips_box.get_children():
		_debrief_chips_box.remove_child(ch)
		ch.queue_free()

	var total_faults := int(summary.get("total_faults", 0))
	var cleanliness := clampf(100.0 - float(total_faults) * 18.0, 0.0, 100.0)
	_add_score_bar("Clean Riding Score", cleanliness, 100.0, COL_GREEN if total_faults == 0 else COL_SAFFRON)

	var rto_sections: Variant = summary.get("rto_sections", {})
	if rto_mode and typeof(rto_sections) == TYPE_DICTIONARY and not rto_sections.is_empty():
		_add_score_bar("Overall ADTT Score", float(summary.get("rto_total_score", 0)), 100.0, COL_GREEN if rto_passed else COL_RED)
		for sec_id in ViolationTracker.RTO_SECTION_ORDER:
			if rto_sections.has(sec_id) and typeof(rto_sections[sec_id]) == TYPE_DICTIONARY:
				var sec: Dictionary = rto_sections[sec_id]
				var sc_val := float(sec.get("score", 0))
				var st := str(sec.get("status", ""))
				var col := COL_GREEN if st == "passed" else (COL_RED if st == "failed" else COL_MUTED)
				_add_score_bar(str(sec.get("label", sec_id)), sc_val, 100.0, col)

	var milestones: Variant = summary.get("milestones", {})
	if typeof(milestones) == TYPE_DICTIONARY:
		for mk in milestones.keys():
			var mv: Variant = milestones[mk]
			if typeof(mv) == TYPE_DICTIONARY:
				_add_debrief_chip("✓ %s (x%d)" % [str(mv.get("label", mk)), int(mv.get("count", 1))], COL_GREEN)
			else:
				_add_debrief_chip("✓ %s" % str(mk), COL_GREEN)

	var faults: Dictionary = summary.get("faults", {})
	if faults.is_empty():
		_add_debrief_chip("Zero Faults", COL_GREEN)
	else:
		for k in faults.keys():
			_add_debrief_chip("%s: %d" % [str(k), int(faults[k])], COL_RED)

	_debrief_lbl.text = "Total Faults: %d" % total_faults
	_debrief_layer.visible = true


# ---------------------------------------------------------------------------
# Inner Control._draw() Visual Diagram Renderer for Rider handbook
# ---------------------------------------------------------------------------

class HandbookDiagram extends Control:
	var topic_idx: int = 0
	var font_bold: Font
	var font_semibold: Font

	func set_topic(idx: int) -> void:
		topic_idx = idx
		queue_redraw()

	func _draw() -> void:
		var sz := size
		if sz.x < 40.0 or sz.y < 40.0:
			return
		var fb := font_bold if font_bold != null else get_theme_default_font()
		var fs := font_semibold if font_semibold != null else fb
		if fb == null:
			return
		match topic_idx:
			0:
				_draw_kick_start(fb, fs, sz)
			1:
				_draw_clutch_bite(fb, fs, sz)
			2:
				_draw_stopping_split(fb, fs, sz)
			3:
				_draw_cornering_arc(fb, fs, sz)
			4:
				_draw_rto_map(fb, fs, sz)

	func _draw_box(rect: Rect2, fill: Color, border: Color) -> void:
		draw_rect(rect, fill, true)
		draw_rect(rect, border, false, 1.5)

	func _draw_kick_start(fb: Font, fs: Font, sz: Vector2) -> void:
		var steps := ["1. STAND UP", "2. KEY ON", "3. KILL RUN", "4. NEUTRAL N"]
		var cols := [Color(0.97, 0.98, 0.99), Color(0.97, 0.98, 0.99), Color(0.96, 0.62, 0.04), Color(0.13, 0.77, 0.37)]
		var pad := 10.0
		var bw := (sz.x - pad * 2.0 - 18.0) / 4.0
		for i in range(4):
			var rx := pad + float(i) * (bw + 6.0)
			var r := Rect2(rx, 14.0, bw, 38.0)
			_draw_box(r, Color(0.11, 0.12, 0.15), cols[i])
			draw_string(fb, Vector2(rx + 4.0, 38.0), steps[i], HORIZONTAL_ALIGNMENT_CENTER, bw - 8.0, 14, cols[i])

		var cx := sz.x * 0.32
		var cy := sz.y * 0.52
		var rad := minf(sz.x, sz.y) * 0.22
		draw_arc(Vector2(cx, cy), rad, -0.40, 1.35, 24, Color(0.96, 0.62, 0.04), 6.0)
		draw_circle(Vector2(cx, cy), 8.0, Color(0.97, 0.98, 0.99))
		var tip := Vector2(cx + cos(1.25) * rad, cy + sin(1.25) * rad)
		draw_line(Vector2(cx, cy), tip, Color(0.97, 0.98, 0.99), 4.0)
		draw_string(fs, Vector2(cx - rad * 0.75, cy + rad + 26.0), "SWIPE DOWN BRISKLY", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.96, 0.62, 0.04))

		var mx := sz.x * 0.66
		var mw := sz.x * 0.26
		var my := sz.y * 0.36
		var mh := sz.y * 0.50
		_draw_box(Rect2(mx, my, mw, mh), Color(0.11, 0.12, 0.15), Color(0.28, 0.32, 0.38))
		draw_rect(Rect2(mx + 4.0, my + 4.0, mw - 8.0, mh * 0.42), Color(0.94, 0.27, 0.27, 0.85), true)
		draw_rect(Rect2(mx + 4.0, my + mh * 0.66, mw - 8.0, mh * 0.28), Color(0.13, 0.77, 0.37, 0.88), true)
		draw_string(fb, Vector2(mx, my - 10.0), "THROTTLE", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.97, 0.98, 0.99))
		draw_string(fb, Vector2(mx + 6.0, my + mh * 0.26), "FLOOD", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.97, 0.98, 0.99))
		draw_string(fb, Vector2(mx + 6.0, my + mh * 0.83), "15% BLIP", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.97, 0.98, 0.99))

	func _draw_clutch_bite(fb: Font, fs: Font, sz: Vector2) -> void:
		var bar_x := sz.x * 0.10
		var bar_w := sz.x * 0.80
		var bar_y := sz.y * 0.34
		var bar_h := 46.0
		_draw_box(Rect2(bar_x, bar_y, bar_w, bar_h), Color(0.11, 0.12, 0.15), Color(0.28, 0.32, 0.38))
		draw_rect(Rect2(bar_x + 2.0, bar_y + 2.0, bar_w * 0.22, bar_h - 4.0), Color(0.94, 0.27, 0.27, 0.85), true)
		draw_rect(Rect2(bar_x + bar_w * 0.30, bar_y + 2.0, bar_w * 0.35, bar_h - 4.0), Color(0.96, 0.62, 0.04, 0.90), true)
		draw_rect(Rect2(bar_x + bar_w * 0.68, bar_y + 2.0, bar_w * 0.30, bar_h - 4.0), Color(0.24, 0.30, 0.38, 0.85), true)

		var nx := bar_x + bar_w * 0.48
		draw_line(Vector2(nx, bar_y - 12.0), Vector2(nx, bar_y + bar_h + 12.0), Color(0.97, 0.98, 0.99), 4.0)
		draw_string(fb, Vector2(bar_x, bar_y - 18.0), "CLUTCH: 0% RELEASED  —  100% PULLED", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.97, 0.98, 0.99))
		draw_string(fs, Vector2(bar_x, bar_y + bar_h + 24.0), "STALL", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.94, 0.27, 0.27))
		draw_string(fb, Vector2(bar_x + bar_w * 0.30, bar_y + bar_h + 24.0), "BITING (30-65%)", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.96, 0.62, 0.04))
		draw_string(fs, Vector2(bar_x + bar_w * 0.72, bar_y + bar_h + 24.0), "COAST", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.75, 0.80, 0.88))

		var creep_r := Rect2(sz.x * 0.14, sz.y * 0.70, sz.x * 0.72, 42.0)
		_draw_box(creep_r, Color(0.11, 0.12, 0.15), Color(0.13, 0.77, 0.37))
		draw_string(fb, Vector2(creep_r.position.x + 8.0, creep_r.position.y + 26.0), "1ST GEAR + BITING ZONE = IDLE CREEP", HORIZONTAL_ALIGNMENT_CENTER, creep_r.size.x - 16.0, 14, Color(0.13, 0.77, 0.37))

	func _draw_stopping_split(fb: Font, fs: Font, sz: Vector2) -> void:
		var bx := sz.x * 0.08
		var bw := sz.x * 0.84
		draw_string(fb, Vector2(bx, 34.0), "70 / 30 SPLIT BRAKING", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.97, 0.98, 0.99))
		_draw_box(Rect2(bx, 48.0, bw, 36.0), Color(0.11, 0.12, 0.15), Color(0.28, 0.32, 0.38))
		draw_rect(Rect2(bx + 2.0, 50.0, bw * 0.68, 32.0), Color(0.96, 0.62, 0.04, 0.92), true)
		draw_rect(Rect2(bx + bw * 0.71, 50.0, bw * 0.27, 32.0), Color(0.85, 0.88, 0.92, 0.90), true)
		draw_string(fb, Vector2(bx + 12.0, 72.0), "70% FRONT", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.07, 0.08, 0.10))
		draw_string(fb, Vector2(bx + bw * 0.72, 72.0), "30% REAR", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.07, 0.08, 0.10))

		var gy := sz.y * 0.56
		draw_string(fb, Vector2(bx, gy - 14.0), "SHIFT LADDER: 1 - N - 2 - 3 - 4 - 5", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.96, 0.62, 0.04))
		var gears := ["1", "N", "2", "3", "4", "5"]
		var gw := (bw - 30.0) / 6.0
		for i in range(6):
			var gx := bx + float(i) * (gw + 6.0)
			var col := Color(0.13, 0.77, 0.37) if i == 1 else (Color(0.96, 0.62, 0.04) if i == 0 else Color(0.58, 0.64, 0.72))
			_draw_box(Rect2(gx, gy, gw, 40.0), Color(0.11, 0.12, 0.15), col)
			draw_string(fb, Vector2(gx, gy + 26.0), gears[i], HORIZONTAL_ALIGNMENT_CENTER, gw, 16, col)

		draw_string(fs, Vector2(bx, gy + 68.0), "CLUTCH IN (<10 KM/H) -> SHIFT TO 1ST", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.97, 0.98, 0.99))

	func _draw_cornering_arc(fb: Font, fs: Font, sz: Vector2) -> void:
		var pts := PackedVector2Array([
			Vector2(sz.x * 0.12, sz.y * 0.80),
			Vector2(sz.x * 0.14, sz.y * 0.52),
			Vector2(sz.x * 0.28, sz.y * 0.28),
			Vector2(sz.x * 0.56, sz.y * 0.22),
			Vector2(sz.x * 0.86, sz.y * 0.24),
		])
		draw_polyline(pts, Color(0.22, 0.26, 0.32), 28.0)
		draw_line(pts[0], pts[1], Color(0.13, 0.77, 0.37), 7.0)
		draw_polyline(PackedVector2Array([pts[1], pts[2], pts[3], pts[4]]), Color(0.96, 0.62, 0.04), 6.0)
		draw_circle(pts[2], 10.0, Color(0.94, 0.27, 0.27))

		draw_string(fb, Vector2(sz.x * 0.20, sz.y * 0.70), "1. BRAKE BEFORE TURN", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.13, 0.77, 0.37))
		draw_string(fb, Vector2(sz.x * 0.34, sz.y * 0.38), "NO HARD FRONT BRAKE", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.94, 0.27, 0.27))
		draw_string(fs, Vector2(sz.x * 0.44, sz.y * 0.16), "2. STEADY GAS + REAR DRAG", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.96, 0.62, 0.04))

		var note_r := Rect2(sz.x * 0.30, sz.y * 0.78, sz.x * 0.64, 38.0)
		_draw_box(note_r, Color(0.11, 0.12, 0.15), Color(0.96, 0.62, 0.04))
		draw_string(fb, Vector2(note_r.position.x + 6.0, note_r.position.y + 24.0), "BARS STRAIGHT (<12 DEG) AT STOP", HORIZONTAL_ALIGNMENT_CENTER, note_r.size.x - 12.0, 14, Color(0.96, 0.62, 0.04))

	func _draw_rto_map(fb: Font, fs: Font, sz: Vector2) -> void:
		var r1 := sz.y * 0.17
		var c1 := Vector2(sz.x * 0.20, sz.y * 0.38)
		var c2 := Vector2(sz.x * 0.20, sz.y * 0.38 + r1 * 1.9)
		draw_arc(c1, r1, 0.0, TAU, 32, Color(0.96, 0.62, 0.04), 6.0)
		draw_arc(c2, r1, 0.0, TAU, 32, Color(0.96, 0.62, 0.04), 6.0)
		draw_string(fb, Vector2(c1.x - 56.0, c1.y - r1 - 12.0), "1. FIGURE-8", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.96, 0.62, 0.04))

		var px := sz.x * 0.40
		var py := sz.y * 0.26
		_draw_box(Rect2(px, py, sz.x * 0.22, 24.0), Color(0.11, 0.12, 0.15), Color(0.13, 0.77, 0.37))
		draw_string(fb, Vector2(px, py - 10.0), "2. 10M PLANK", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.13, 0.77, 0.37))

		var sx := sz.x * 0.40
		var sy := sz.y * 0.62
		var slope_pts := PackedVector2Array([Vector2(sx, sy + 26.0), Vector2(sx + sz.x * 0.12, sy), Vector2(sx + sz.x * 0.24, sy)])
		draw_polyline(slope_pts, Color(0.96, 0.62, 0.04), 5.0)
		draw_string(fs, Vector2(sx, sy - 12.0), "3. SLOPE (<30CM)", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.97, 0.98, 0.99))

		var tx := sz.x * 0.76
		var ty := sz.y * 0.36
		draw_line(Vector2(tx, ty + 68.0), Vector2(tx, ty), Color(0.58, 0.64, 0.72), 12.0)
		draw_line(Vector2(tx - 24.0, ty), Vector2(tx + 40.0, ty), Color(0.58, 0.64, 0.72), 12.0)
		draw_circle(Vector2(tx + 28.0, ty - 16.0), 7.0, Color(0.94, 0.27, 0.27))
		draw_string(fb, Vector2(tx - 48.0, ty - 30.0), "4. T-JUNCTION", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.97, 0.98, 0.99))
