class_name HUDCustomizer
extends RefCounted

## Manages per-widget screen positions (normalized 0..1 anchors), scales (0.6..1.8),
## and opacity (0.3..1.0) across Tilt, Dual-Thumb, and 4-Finger Claw control modes,
## with responsive small/large Android screen scaling and optional drag-grid snapping.

const MIN_SCALE := 0.60
const MAX_SCALE := 1.80
const MIN_OPACITY := 0.30
const MAX_OPACITY := 1.00
const GRID_STEP_NORM := 0.025

const COLOR_MATTE_BG := Color(0.075, 0.082, 0.102, 0.90) # #13151A
const COLOR_HAIRLINE := Color(0.173, 0.196, 0.231, 0.85) # #2C323B
const COLOR_SAFFRON := Color(0.961, 0.620, 0.043, 1.0)   # #F59E0B
const COLOR_TEXT_PRIMARY := Color(0.973, 0.980, 0.988, 1.0) # #F8FAFC

var grid_snap_enabled: bool = false
var layouts: Dictionary = {} # mode_int -> { widget_id: { "nx": float, "ny": float, "scale": float, "opacity": float } }


func _init() -> void:
	reset_all_defaults()


func reset_all_defaults() -> void:
	for mode in 3:
		reset_mode_default(mode)


func reset_mode_default(mode: int) -> void:
	layouts[mode] = RideLayout.preset(mode)


func get_mode_layout(mode: int) -> Dictionary:
	if not layouts.has(mode):
		reset_mode_default(mode)
	return layouts[mode]


func snap_norm(val: float) -> float:
	return RideLayout.snap(val)


static func compute_responsive_scale(viewport_size: Vector2) -> float:
	return RideLayout.responsive(viewport_size)


func set_widget_transform(mode: int, widget_id: String, nx: float, ny: float, scale: float, opacity: float) -> void:
	RideLayout.edit(get_mode_layout(mode), widget_id, nx, ny, scale, opacity, grid_snap_enabled)


func apply_to_controls(mode: int, widgets: Dictionary, viewport_size: Vector2) -> void:
	RideLayout.place(get_mode_layout(mode), widgets, viewport_size)


func save_mode(mode: int, custom_path: String = "") -> bool:
	var path := custom_path if not custom_path.is_empty() else ("user://hud_layout_v2_%d.json" % mode)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(get_mode_layout(mode), "\t"))
	f.close()
	return true


func load_mode(mode: int, custom_path: String = "") -> bool:
	var path := custom_path if not custom_path.is_empty() else ("user://hud_layout_v2_%d.json" % mode)
	if not FileAccess.file_exists(path):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	layouts[mode] = RideLayout.restore(get_mode_layout(mode), parsed)
	return true
