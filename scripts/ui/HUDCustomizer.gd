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
	layouts[InputController.ControlMode.TILT_GYRO] = _build_default_tilt()
	layouts[InputController.ControlMode.DUAL_THUMB] = _build_default_dual_thumb()
	layouts[InputController.ControlMode.CLAW_4F] = _build_default_claw_4f()


func reset_mode_default(mode: int) -> void:
	match mode:
		InputController.ControlMode.TILT_GYRO:
			layouts[mode] = _build_default_tilt()
		InputController.ControlMode.DUAL_THUMB:
			layouts[mode] = _build_default_dual_thumb()
		InputController.ControlMode.CLAW_4F:
			layouts[mode] = _build_default_claw_4f()


func get_mode_layout(mode: int) -> Dictionary:
	if not layouts.has(mode):
		reset_mode_default(mode)
	return layouts[mode]


func snap_norm(val: float) -> float:
	return snappedf(val, GRID_STEP_NORM)


static func compute_responsive_scale(viewport_size: Vector2) -> float:
	if viewport_size.x <= 1.0 or viewport_size.y <= 1.0:
		return 1.0
	return clampf(minf(viewport_size.x / 1280.0, viewport_size.y / 720.0), 0.72, 1.25)


func set_widget_transform(mode: int, widget_id: String, nx: float, ny: float, scale: float, opacity: float) -> void:
	var m := get_mode_layout(mode)
	var target_nx := snap_norm(nx) if grid_snap_enabled else nx
	var target_ny := snap_norm(ny) if grid_snap_enabled else ny
	m[widget_id] = {
		"hidden": m.get(widget_id,{}).get("hidden",false),
		"nx": clampf(target_nx, 0.04, 0.96),
		"ny": clampf(target_ny, 0.06, 0.94),
		"scale": clampf(scale, MIN_SCALE, MAX_SCALE),
		"opacity": clampf(opacity, MIN_OPACITY, MAX_OPACITY),
	}


func apply_to_controls(mode: int, widgets: Dictionary, viewport_size: Vector2) -> void:
	var m := get_mode_layout(mode)
	var resp_scale := compute_responsive_scale(viewport_size)
	var margin := clampf(minf(viewport_size.x, viewport_size.y) * 0.012, 8.0, 20.0)
	for wid in widgets.keys():
		var ctrl := widgets[wid] as Control
		if ctrl == null or not m.has(wid):
			continue
		var cfg: Dictionary = m[wid]
		var sc: float = clampf(float(cfg.get("scale", 1.0)), MIN_SCALE, MAX_SCALE)
		var op: float = clampf(float(cfg.get("opacity", 0.92)), MIN_OPACITY, MAX_OPACITY)
		var eff_scale := clampf(sc * resp_scale, 0.45, 2.25)
		ctrl.scale = Vector2(eff_scale, eff_scale)
		ctrl.modulate.a = op
		var base_w := maxf(ctrl.size.x, ctrl.custom_minimum_size.x)
		var base_h := maxf(ctrl.size.y, ctrl.custom_minimum_size.y)
		var half_w := (base_w * eff_scale) * 0.5
		var half_h := (base_h * eff_scale) * 0.5
		var px := clampf(float(cfg.get("nx", 0.5)) * viewport_size.x - half_w, margin, maxf(margin, viewport_size.x - base_w * eff_scale - margin))
		var py := clampf(float(cfg.get("ny", 0.5)) * viewport_size.y - half_h, margin, maxf(margin, viewport_size.y - base_h * eff_scale - margin))
		ctrl.position = Vector2(px, py)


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
	var clean := {}
	var defaults := get_mode_layout(mode)
	if parsed.get("IgnitionCluster") is Dictionary:
		var legacy: Dictionary = parsed.IgnitionCluster
		var center := clampf(float(legacy.get("nx", 0.5)), 0.16, 0.84)
		for key in ["Stand", "Key", "Kill", "SelfStart"]:
			if not parsed.has(key):
				parsed[key] = legacy.duplicate()
				parsed[key].nx = center + defaults[key].nx - 0.5
	for wid in defaults.keys():
		if parsed.has(wid) and typeof(parsed[wid]) == TYPE_DICTIONARY:
			var raw: Dictionary = parsed[wid]
			clean[wid] = {
				"hidden": bool(raw.get("hidden",false)),
				"nx": clampf(float(raw.get("nx", defaults[wid]["nx"])), 0.04, 0.96),
				"ny": clampf(float(raw.get("ny", defaults[wid]["ny"])), 0.06, 0.94),
				"scale": clampf(float(raw.get("scale", 1.0)), MIN_SCALE, MAX_SCALE),
				"opacity": clampf(float(raw.get("opacity", 0.92)), MIN_OPACITY, MAX_OPACITY),
			}
		else:
			clean[wid] = defaults[wid].duplicate()
	layouts[mode] = clean
	return true


func _entry(nx: float, ny: float, scale: float = 1.0, opacity: float = 0.92) -> Dictionary:
	return {"nx": nx, "ny": ny, "scale": scale, "opacity": opacity}


func _build_base_common() -> Dictionary:
	return {
		"Route": _entry(0.086,0.066),
		"Warp": _entry(0.255,0.046),
		"Map": _entry(0.069,0.222),
		"Bench": _entry(0.251,0.119),
		"Stand": _entry(0.405, 0.93, 0.90, 0.94),
		"Key": _entry(0.468, 0.93, 0.90, 0.94),
		"Kill": _entry(0.532, 0.93, 0.90, 0.94),
		"SelfStart": _entry(0.595, 0.93, 0.90, 0.94),
		"SwitchCluster": _entry(0.22, 0.92, 0.90, 0.94),
		"HornBtn": _entry(0.24, 0.74, 1.00, 0.95),
		"KickStartWidget": _entry(0.74, 0.90, 0.90, 0.94),
		"ReverseWalkBtn": _entry(0.74, 0.74, 0.94, 0.94),
		"ViewCluster": _entry(0.957, 0.146, 0.90, 0.90),
		"RecenterTiltBtn": _entry(0.89, 0.146, 0.92, 0.94),
	}


func _build_default_tilt() -> Dictionary:
	var d := _build_base_common()
	d["ClutchSlider"] = _entry(0.07, 0.52, 1.00, 0.95)
	d["GearButtons"] = _entry(0.16, 0.52, 0.95, 0.95)
	d["SteerButtons"] = _entry(0.14, 0.80, 0.85, 0.95) # Shown when tilt is disabled
	d["ThrottleSlider"] = _entry(0.93, 0.54, 1.02, 0.95)
	d["FrontBrakeSlider"] = _entry(0.84, 0.54, 0.98, 0.95)
	d["RearBrakePedal"] = _entry(0.84, 0.86, 0.96, 0.95)
	return d


func _build_default_dual_thumb() -> Dictionary:
	var d := _build_base_common()
	d["SteerButtons"] = _entry(0.13, 0.80, 1.08, 0.95)
	d["ClutchSlider"] = _entry(0.07, 0.42, 0.95, 0.95)
	d["GearButtons"] = _entry(0.17, 0.44, 0.95, 0.95)
	d["HornBtn"] = _entry(0.24, 0.74, 0.95, 0.95)
	d["SwitchCluster"] = _entry(0.31, 0.92, 0.85, 0.92)
	d["KickStartWidget"] = _entry(0.71, 0.91, 0.86, 0.92)
	d["ReverseWalkBtn"] = _entry(0.71, 0.75, 0.92, 0.94)
	d["ThrottleSlider"] = _entry(0.93, 0.58, 1.02, 0.95)
	d["FrontBrakeSlider"] = _entry(0.84, 0.52, 0.95, 0.95)
	d["RearBrakePedal"] = _entry(0.84, 0.84, 0.96, 0.95)
	return d


func _build_default_claw_4f() -> Dictionary:
	# 4-Finger Claw ergonomics:
	# Top-Left Index: Clutch Slider (with breathing room below lesson banner) + Gear +/-
	# Bottom-Left Thumb: Handlebar Steering
	# Top-Right Index: Front Brake + Rear Brake + Horn | Bottom-Right Thumb: Throttle
	var d := _build_base_common()
	d["ClutchSlider"] = _entry(0.07, 0.36, 0.95, 0.95)
	d["GearButtons"] = _entry(0.17, 0.34, 0.92, 0.95)
	d["SteerButtons"] = _entry(0.13, 0.80, 1.10, 0.95)
	d["FrontBrakeSlider"] = _entry(0.84, 0.32, 0.98, 0.95)
	d["RearBrakePedal"] = _entry(0.74, 0.30, 0.94, 0.95)
	d["HornBtn"] = _entry(0.74, 0.48, 0.94, 0.95)
	d["ThrottleSlider"] = _entry(0.92, 0.74, 1.05, 0.95)
	d["SwitchCluster"] = _entry(0.31, 0.92, 0.85, 0.90)
	d["KickStartWidget"] = _entry(0.69, 0.91, 0.86, 0.90)
	d["ReverseWalkBtn"] = _entry(0.69, 0.74, 0.92, 0.94)
	return d
