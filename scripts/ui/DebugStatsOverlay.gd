class_name DebugStatsOverlay
extends CanvasLayer

## Lightweight real-time performance & rendering diagnostics overlay for Phase 0
## baseline and ongoing mobile budget verification (FPS, frame ms, draw calls,
## visible primitives, VRAM / texture / buffer memory, scene node count).
## In debug builds, also prints a 2 s "PERF" line during active sessions and
## provides a 5-phase BENCH button (10 s each: baseline, traffic+hazards off,
## mirrors off, shadows off, render scale 0.7), then restores all settings.
## Toggle overlay with F3 on desktop or via Settings -> "Show Debug Perf Stats".

const BENCH_PHASES: Array[String] = [
	"baseline",
	"traffic_hazards_off",
	"glow_off",
	"shadows_off",
	"mirrors_off",
	"render_scale_0.7",
]

var _panel: PanelContainer
var _lbl: Label
var _bench_btn: Button
var _bench_status_lbl: Label
var _bench_table_panel: PanelContainer
var _bench_table_title: Label
var _bench_table_grid: GridContainer
var _timer: float = 0.0
var overlay_enabled: bool = false
var session_active: bool = false
var bench_context_label: String = ""

# Callbacks wired by Main.gd for debug BENCH control:
#   bench_apply_cb(phase: String) -> void
#   bench_snapshot_cb() -> void
#   bench_restore_cb() -> void
var bench_snapshot_cb: Callable
var bench_apply_cb: Callable
var bench_restore_cb: Callable

# 2 s debug PERF logger state
var _log_elapsed_s: float = 0.0
var _log_frames: int = 0
var _log_worst_ms: float = 0.0
var _log_phys_sum_ms: float = 0.0
var _log_proc_sum_ms: float = 0.0
var _log_start_phys_frames: int = 0
var _last_traffic_us := Vector4i.ZERO
var _prev_frame_usec: int = 0

# BENCH state machine
var _bench_running: bool = false
var _bench_phase_idx: int = -1
var _bench_phase_sec: float = 10.0
var _bench_elapsed_s: float = 0.0
var _bench_frames: int = 0
var _settle_frames := 0
var _bench_worst_ms: float = 0.0
var _bench_phys_sum_ms: float = 0.0
var _bench_proc_sum_ms: float = 0.0
var _bench_dc_sum: int = 0
var _bench_tri_sum: int = 0
var bench_last_results: Array[Dictionary] = []


func _ready() -> void:
	layer = 95
	name = "DebugStatsOverlay"
	_panel = PanelContainer.new()
	_panel.position = Vector2(12.0, 12.0)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = overlay_enabled
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.08, 0.84)
	sb.border_color = Color(0.96, 0.62, 0.04, 0.85)
	sb.set_border_width_all(1)
	sb.border_width_left = 3
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	_panel.add_theme_stylebox_override("panel", sb)

	_lbl = Label.new()
	_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lbl.add_theme_font_size_override("font_size", 12)
	_lbl.add_theme_color_override("font_color", Color(0.94, 0.96, 0.98))
	_lbl.text = "PERF..."
	_panel.add_child(_lbl)
	add_child(_panel)

	_bench_btn = Button.new()
	_bench_btn.name = "DebugBenchButton"
	_bench_btn.text = "BENCH"
	_bench_btn.position = Vector2(280.0, 10.0)
	_bench_btn.custom_minimum_size = Vector2(78.0, 32.0)
	_bench_btn.focus_mode = Control.FOCUS_NONE
	_bench_btn.visible = false
	_bench_btn.add_theme_font_size_override("font_size", 12)
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(0.10, 0.12, 0.16, 0.86)
	bsb.border_color = Color(0.96, 0.62, 0.04, 0.92)
	bsb.set_border_width_all(1)
	bsb.set_corner_radius_all(4)
	_bench_btn.add_theme_stylebox_override("normal", bsb)
	_bench_btn.pressed.connect(func():
		if _bench_running:
			cancel_bench()
		else:
			start_bench(10.0)
	)
	add_child(_bench_btn)

	_bench_status_lbl = Label.new()
	_bench_status_lbl.position = Vector2(366.0, 16.0)
	_bench_status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bench_status_lbl.visible = false
	_bench_status_lbl.add_theme_font_size_override("font_size", 12)
	_bench_status_lbl.add_theme_color_override("font_color", Color(0.98, 0.82, 0.28))
	add_child(_bench_status_lbl)

	# On-screen BENCH results table (usable in both debug & release builds)
	_bench_table_panel = PanelContainer.new()
	_bench_table_panel.name = "BenchResultsTable"
	_bench_table_panel.position = Vector2(12.0, 122.0)
	_bench_table_panel.visible = false
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(0.04, 0.05, 0.08, 0.93)
	tsb.border_color = Color(0.96, 0.62, 0.04, 0.92)
	tsb.set_border_width_all(1)
	tsb.border_width_left = 3
	tsb.set_corner_radius_all(6)
	tsb.content_margin_left = 12
	tsb.content_margin_right = 12
	tsb.content_margin_top = 8
	tsb.content_margin_bottom = 8
	_bench_table_panel.add_theme_stylebox_override("panel", tsb)

	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 6)
	_bench_table_panel.add_child(tv)

	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 12)
	_bench_table_title = Label.new()
	_bench_table_title.add_theme_font_size_override("font_size", 13)
	_bench_table_title.add_theme_color_override("font_color", Color(0.98, 0.82, 0.28))
	_bench_table_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bench_table_title.text = "BENCH RESULTS"
	th.add_child(_bench_table_title)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(60.0, 24.0)
	close_btn.add_theme_font_size_override("font_size", 11)
	close_btn.pressed.connect(func():
		_bench_table_panel.visible = false
	)
	th.add_child(close_btn)
	tv.add_child(th)

	_bench_table_grid = GridContainer.new()
	_bench_table_grid.columns = 7
	_bench_table_grid.add_theme_constant_override("h_separation", 14)
	_bench_table_grid.add_theme_constant_override("v_separation", 4)
	tv.add_child(_bench_table_grid)
	add_child(_bench_table_panel)

	_prev_frame_usec = Time.get_ticks_usec()


func _tools_visible() -> bool:
	return OS.is_debug_build() or overlay_enabled


func set_session_active(active: bool) -> void:
	session_active = active
	TrafficDirector.profile_ride = active and overlay_enabled
	if not active and _bench_running:
		cancel_bench()
	_reset_log_window()
	if _bench_btn != null:
		_bench_btn.visible = active and _tools_visible()
	if _bench_status_lbl != null and not _bench_running:
		_bench_status_lbl.visible = false
	if not active and _bench_table_panel != null:
		_bench_table_panel.visible = false


func set_overlay_enabled(on: bool) -> void:
	overlay_enabled = on
	TrafficDirector.profile_ride = on and session_active
	if _panel != null:
		_panel.visible = on
	if _bench_btn != null:
		_bench_btn.visible = session_active and _tools_visible()
	if on:
		_refresh_text()


func toggle() -> void:
	set_overlay_enabled(not overlay_enabled)


func is_bench_running() -> bool:
	return _bench_running


func start_bench(phase_duration_sec: float = 10.0) -> void:
	if not _tools_visible():
		return
	if _bench_running:
		return
	if not session_active:
		print("PERF BENCH skipped (no active session)")
		return
	_bench_phase_sec = maxf(0.1, phase_duration_sec)
	bench_last_results.clear()
	if _bench_table_panel != null:
		_bench_table_panel.visible = false
	if bench_snapshot_cb.is_valid():
		bench_snapshot_cb.call()
	_bench_running = true
	_bench_phase_idx = -1
	var btype := "DEBUG" if OS.is_debug_build() else "RELEASE"
	print("PERF BENCH START build=%s phases=%d phase_sec=%.1f %s" % [btype, BENCH_PHASES.size(), _bench_phase_sec, bench_context_label])
	_advance_bench_phase()


func cancel_bench() -> void:
	if not _bench_running:
		return
	_bench_running = false
	_bench_phase_idx = -1
	if bench_restore_cb.is_valid():
		bench_restore_cb.call()
	if _bench_btn != null:
		_bench_btn.text = "BENCH"
	if _bench_status_lbl != null:
		_bench_status_lbl.visible = false
	print("PERF BENCH CANCELLED (settings restored)")


func _advance_bench_phase() -> void:
	_bench_phase_idx += 1
	if _bench_phase_idx >= BENCH_PHASES.size():
		_bench_running = false
		_bench_phase_idx = -1
		if bench_restore_cb.is_valid():
			bench_restore_cb.call()
		if _bench_btn != null:
			_bench_btn.text = "BENCH"
		if _bench_status_lbl != null:
			_bench_status_lbl.text = "BENCH DONE"
			_bench_status_lbl.visible = true
		_show_bench_table()
		print("PERF BENCH DONE (settings restored)")
		return
	var phase := BENCH_PHASES[_bench_phase_idx]
	if bench_apply_cb.is_valid():
		bench_apply_cb.call(phase)
	_bench_elapsed_s = 0.0
	_bench_frames = 0
	_settle_frames = 2 # setup may run before or after this frames sample
	_bench_worst_ms = 0.0
	_bench_phys_sum_ms = 0.0
	_bench_proc_sum_ms = 0.0
	_bench_dc_sum = 0
	_bench_tri_sum = 0
	if _bench_btn != null:
		_bench_btn.text = "STOP"
	if _bench_status_lbl != null:
		_bench_status_lbl.text = "BENCH %d/%d: %s" % [_bench_phase_idx + 1, BENCH_PHASES.size(), phase]
		_bench_status_lbl.visible = true


func _add_table_cell(text: String, col: Color, align_right: bool = false) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", col)
	if align_right:
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_bench_table_grid.add_child(lbl)


func _show_bench_table() -> void:
	if _bench_table_panel == null or _bench_table_grid == null:
		return
	for ch in _bench_table_grid.get_children():
		ch.queue_free()
	var btype := "DEBUG" if OS.is_debug_build() else "RELEASE"
	_bench_table_title.text = "BENCH RESULTS (%s)%s" % [btype, (" — " + bench_context_label) if not bench_context_label.is_empty() else ""]
	var hdr_col := Color(0.98, 0.82, 0.28)
	_add_table_cell("Phase", hdr_col, false)
	_add_table_cell("FPS", hdr_col, true)
	_add_table_cell("Worst", hdr_col, true)
	_add_table_cell("Phys", hdr_col, true)
	_add_table_cell("Proc", hdr_col, true)
	_add_table_cell("DC", hdr_col, true)
	_add_table_cell("Tris", hdr_col, true)
	for res: Dictionary in bench_last_results:
		var pname := str(res["phase"])
		var short_name := pname.replace("traffic_hazards_off", "traffic_off").replace("render_scale_0.7", "scale_0.7")
		var fps_val := float(res["avg_fps"])
		var row_col := Color(0.92, 0.95, 0.98)
		if pname == "baseline":
			row_col = Color(0.50, 0.95, 0.65) if fps_val >= 30.0 else (Color(0.98, 0.84, 0.35) if fps_val >= 25.0 else Color(0.98, 0.45, 0.40))
		_add_table_cell(short_name, row_col, false)
		_add_table_cell("%.1f" % fps_val, row_col, true)
		_add_table_cell("%.1fms" % float(res["worst_ms"]), row_col, true)
		_add_table_cell("%.2fms" % float(res["avg_phys_ms"]), row_col, true)
		_add_table_cell("%.1fms" % float(res["avg_proc_ms"]), row_col, true)
		_add_table_cell("%d" % int(res["avg_dc"]), row_col, true)
		_add_table_cell("%dk" % int(roundf(float(res["avg_tris"]) / 1000.0)), row_col, true)
	_bench_table_panel.visible = true


func _reset_log_window() -> void:
	_log_elapsed_s = 0.0
	_log_frames = 0
	_log_worst_ms = 0.0
	_log_phys_sum_ms = 0.0
	_log_proc_sum_ms = 0.0
	_prev_frame_usec = Time.get_ticks_usec()


static func gather_stats(tree: SceneTree) -> Dictionary:
	var fps: float = float(Engine.get_frames_per_second())
	var frame_ms: float = (1000.0 / fps) if fps > 0.01 else 0.0
	var draw_calls: int = int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	var primitives: int = int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	var objects_in_frame: int = int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME))
	var vram_mb: float = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / 1048576.0
	var tex_mb: float = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) / 1048576.0
	var buf_mb: float = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)) / 1048576.0
	var nodes: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) if tree != null else 0
	return {
		"fps": fps,
		"frame_ms": snappedf(frame_ms, 0.1),
		"draw_calls": draw_calls,
		"primitives": primitives,
		"objects_in_frame": objects_in_frame,
		"vram_mb": snappedf(vram_mb, 0.1),
		"tex_mb": snappedf(tex_mb, 0.1),
		"buf_mb": snappedf(buf_mb, 0.1),
		"nodes": nodes,
	}


func _exit_tree() -> void:
	TrafficDirector.profile_ride = false


func _notification(what: int) -> void:
	# Keep the raw wall clock intact. Mark interruptions so a pause can be
	# distinguished from a stalled renderer in the same logcat capture.
	if not session_active or not overlay_enabled:
		return
	match what:
		NOTIFICATION_PAUSED:
			print("PERF event tree_paused")
		NOTIFICATION_UNPAUSED:
			print("PERF event tree_resumed")
		NOTIFICATION_APPLICATION_PAUSED:
			print("PERF event app_background")
		NOTIFICATION_APPLICATION_RESUMED:
			print("PERF event app_foreground")


func _process(delta: float) -> void:
	if overlay_enabled:
		_timer += delta
		if _timer >= 0.25:
			_timer = 0.0
			_refresh_text()

	if not _tools_visible() or not session_active:
		_prev_frame_usec = Time.get_ticks_usec()
		return

	var now_usec := Time.get_ticks_usec()
	var wall_dt_ms := float(now_usec - _prev_frame_usec) / 1000.0 if _prev_frame_usec > 0 else delta * 1000.0
	_prev_frame_usec = now_usec
	var frame_ms := maxf(delta * 1000.0, wall_dt_ms)
	var totals := Vector4i(TrafficDirector.prof_veh_us, TrafficDirector.prof_haz_us,
		TrafficDirector.prof_td_us, TrafficDirector.prof_cld_us)
	if wall_dt_ms > 50.0 and not _bench_running:
		var spent := totals - _last_traffic_us
		print("PERF cost vehicles_us=%d hazards_us=%d director_us=%d city_us=%d" % [
			spent.x, spent.y, spent.z, spent.w])
		print("PERF hitch t_ms=%d wall_ms=%.2f" % [Time.get_ticks_msec(), wall_dt_ms])
	_last_traffic_us = totals
	var wall_dt_s := clampf(wall_dt_ms / 1000.0, 0.0, 2.0)

	var paused := is_inside_tree() and get_tree().paused
	if paused and not _bench_running:
		return

	var phys_ms := float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0
	var proc_ms := float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0
	var draw_calls := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	var tris := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))

	# Periodic 2 s debug PERF log line
	_log_elapsed_s += wall_dt_s
	_log_frames += 1
	_log_worst_ms = maxf(_log_worst_ms, frame_ms)
	_log_phys_sum_ms += phys_ms
	_log_proc_sum_ms += proc_ms
	if _log_elapsed_s >= 2.0:
		var phys_frames := maxi(Engine.get_physics_frames() - _log_start_phys_frames, 1)
		var inv_pf := 1.0 / (float(phys_frames) * 1000.0)
		var inv_fr := 1.0 / (float(maxi(_log_frames, 1)) * 1000.0)
		var avg_fps := float(_log_frames) / maxf(_log_elapsed_s, 0.001)
		var avg_phys := _log_phys_sum_ms / float(maxi(_log_frames, 1))
		var avg_proc := _log_proc_sum_ms / float(maxi(_log_frames, 1))
		print("PERF tick fps=%.1f worst_ms=%.1f physics_ms=%.2f process_ms=%.2f draw_calls=%d tris=%d" % [
			avg_fps, _log_worst_ms, avg_phys, avg_proc, draw_calls, tris
		])
		print("PERF SPLIT pf=%d fr=%d | veh=%.2fms/t (t=%d aw=%.2f lat=%.2f mv=%.2f sep=%.2f) haz=%.2fms/t (t=%d) td=%.2fms/f cld=%.2fms/f (walk=%.2f rec=%.2f)" % [
			phys_frames, _log_frames,
			float(TrafficDirector.prof_veh_us) * inv_pf, TrafficDirector.prof_veh_ticks,
			float(TrafficDirector.prof_veh_aware_us) * inv_pf,
			float(TrafficDirector.prof_veh_lat_us) * inv_pf,
			float(TrafficDirector.prof_veh_move_us) * inv_pf,
			float(TrafficDirector.prof_veh_sep_us) * inv_pf,
			float(TrafficDirector.prof_haz_us) * inv_pf, TrafficDirector.prof_haz_ticks,
			float(TrafficDirector.prof_td_us) * inv_fr,
			float(TrafficDirector.prof_cld_us) * inv_fr,
			float(TrafficDirector.prof_walkers_us) * inv_fr,
			float(TrafficDirector.prof_recycle_us) * inv_fr,
		])
		TrafficDirector.reset_prof_counters()
		_last_traffic_us = Vector4i.ZERO
		_log_start_phys_frames = Engine.get_physics_frames()
		_log_elapsed_s = 0.0
		_log_frames = 0
		_log_worst_ms = 0.0
		_log_phys_sum_ms = 0.0
		_log_proc_sum_ms = 0.0

	if _bench_running and _bench_status_lbl != null:
		var rem := maxf(0.0, _bench_phase_sec - _bench_elapsed_s)
		_bench_status_lbl.text = "BENCH %d/%d: %s (%.0fs)" % [_bench_phase_idx + 1, BENCH_PHASES.size(), BENCH_PHASES[_bench_phase_idx], rem]

	# Active 6-phase BENCH accumulator
	if _bench_running:
		if _settle_frames > 0:
			_settle_frames -= 1
			return
		_bench_elapsed_s += wall_dt_s
		_bench_frames += 1
		_bench_worst_ms = maxf(_bench_worst_ms, frame_ms)
		_bench_phys_sum_ms += phys_ms
		_bench_proc_sum_ms += proc_ms
		_bench_dc_sum += draw_calls
		_bench_tri_sum += tris
		if _bench_elapsed_s >= _bench_phase_sec:
			var n := float(maxi(_bench_frames, 1))
			var phase := BENCH_PHASES[_bench_phase_idx]
			var res := {
				"phase": phase,
				"sec": snappedf(_bench_elapsed_s, 0.01),
				"frames": _bench_frames,
				"avg_fps": snappedf(n / maxf(_bench_elapsed_s, 0.001), 0.1),
				"worst_ms": snappedf(_bench_worst_ms, 0.1),
				"avg_phys_ms": snappedf(_bench_phys_sum_ms / n, 0.01),
				"avg_proc_ms": snappedf(_bench_proc_sum_ms / n, 0.01),
				"avg_dc": int(roundf(float(_bench_dc_sum) / n)),
				"avg_tris": int(roundf(float(_bench_tri_sum) / n)),
			}
			bench_last_results.append(res)
			print("PERF BENCH phase=%s sec=%.2f frames=%d avg_fps=%.1f worst_ms=%.1f avg_phys_ms=%.2f avg_proc_ms=%.2f avg_dc=%d avg_tris=%d" % [
				str(res["phase"]),
				float(res["sec"]),
				int(res["frames"]),
				float(res["avg_fps"]),
				float(res["worst_ms"]),
				float(res["avg_phys_ms"]),
				float(res["avg_proc_ms"]),
				int(res["avg_dc"]),
				int(res["avg_tris"]),
			])
			_advance_bench_phase()


func _refresh_text() -> void:
	if _lbl == null:
		return
	var s := gather_stats(get_tree())
	var dc_flag := "OK" if int(s["draw_calls"]) < 500 else "OVER"
	var tri_flag := "OK" if int(s["primitives"]) < 350000 else "OVER"
	_lbl.text = "FPS: %d (%.1f ms)\nDraw Calls: %d [%s <500]\nPrimitives: %d [%s <350k]\nObjects: %d | Nodes: %d\nVRAM: %.1f MB (Tex %.1f | Buf %.1f)" % [
		int(s["fps"]), float(s["frame_ms"]),
		int(s["draw_calls"]), dc_flag,
		int(s["primitives"]), tri_flag,
		int(s["objects_in_frame"]), int(s["nodes"]),
		float(s["vram_mb"]), float(s["tex_mb"]), float(s["buf_mb"]),
	]
