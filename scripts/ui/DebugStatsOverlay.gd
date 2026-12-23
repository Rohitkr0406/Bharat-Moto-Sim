class_name DebugStatsOverlay
extends CanvasLayer

## Lightweight real-time performance & rendering diagnostics overlay for Phase 0
## baseline and ongoing mobile budget verification (FPS, frame ms, draw calls,
## visible primitives, VRAM / texture / buffer memory, scene node count).
## Toggle with F3 on desktop or via Settings -> "Show Debug Perf Stats".

var _panel: PanelContainer
var _lbl: Label
var _timer: float = 0.0
var overlay_enabled: bool = false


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


func set_overlay_enabled(on: bool) -> void:
	overlay_enabled = on
	if _panel != null:
		_panel.visible = on
	if on:
		_refresh_text()


func toggle() -> void:
	set_overlay_enabled(not overlay_enabled)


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


func _process(delta: float) -> void:
	if not overlay_enabled:
		return
	_timer += delta
	if _timer >= 0.25:
		_timer = 0.0
		_refresh_text()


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
