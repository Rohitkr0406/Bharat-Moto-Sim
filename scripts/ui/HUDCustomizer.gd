class_name HUDCustomizer
extends RefCounted

## Manages per-widget screen positions (normalized 0..1 anchors), scales (0.6..1.8),
## and opacity (0.3..1.0) across Tilt, Dual-Thumb, and 4-Finger Claw control modes.

const MIN_SCALE := 0.60
const MAX_SCALE := 1.80
const MIN_OPACITY := 0.30
const MAX_OPACITY := 1.00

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


func set_widget_transform(mode: int, widget_id: String, nx: float, ny: float, scale: float, opacity: float) -> void:
	var m := get_mode_layout(mode)
	m[widget_id] = {
		"nx": clampf(nx, 0.04, 0.96),
		"ny": clampf(ny, 0.06, 0.94),
		"scale": clampf(scale, MIN_SCALE, MAX_SCALE),
		"opacity": clampf(opacity, MIN_OPACITY, MAX_OPACITY),
	}


func apply_to_controls(mode: int, widgets: Dictionary, viewport_size: Vector2) -> void:
	var m := get_mode_layout(mode)
	for wid in widgets.keys():
		var ctrl := widgets[wid] as Control
		if ctrl == null or not m.has(wid):
			continue
		var cfg: Dictionary = m[wid]
		var sc: float = clampf(float(cfg.get("scale", 1.0)), MIN_SCALE, MAX_SCALE)
		var op: float = clampf(float(cfg.get("opacity", 0.92)), MIN_OPACITY, MAX_OPACITY)
		ctrl.scale = Vector2(sc, sc)
		ctrl.modulate.a = op
		var half_w := (ctrl.size.x * sc) * 0.5
		var half_h := (ctrl.size.y * sc) * 0.5
		var px := clampf(float(cfg.get("nx", 0.5)) * viewport_size.x - half_w, 8.0, maxf(8.0, viewport_size.x - ctrl.size.x * sc - 8.0))
		var py := clampf(float(cfg.get("ny", 0.5)) * viewport_size.y - half_h, 8.0, maxf(8.0, viewport_size.y - ctrl.size.y * sc - 8.0))
		ctrl.position = Vector2(px, py)


func save_mode(mode: int, custom_path: String = "") -> bool:
	var path := custom_path if not custom_path.is_empty() else ("user://hud_layout_%d.json" % mode)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(get_mode_layout(mode), "\t"))
	f.close()
	return true


func load_mode(mode: int, custom_path: String = "") -> bool:
	var path := custom_path if not custom_path.is_empty() else ("user://hud_layout_%d.json" % mode)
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
	for wid in defaults.keys():
		if parsed.has(wid) and typeof(parsed[wid]) == TYPE_DICTIONARY:
			var raw: Dictionary = parsed[wid]
			clean[wid] = {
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
		"IgnitionCluster": _entry(0.50, 0.88, 0.92, 0.92),
		"SwitchCluster": _entry(0.24, 0.86, 0.95, 0.92),
		"HornBtn": _entry(0.24, 0.66, 1.05, 0.95),
		"KickStartWidget": _entry(0.75, 0.86, 0.95, 0.92),
		"ViewCluster": _entry(0.92, 0.14, 0.88, 0.85),
	}


func _build_default_tilt() -> Dictionary:
	var d := _build_base_common()
	d["ClutchSlider"] = _entry(0.08, 0.56, 1.05, 0.95)
	d["GearButtons"] = _entry(0.17, 0.56, 1.0, 0.95)
	d["SteerButtons"] = _entry(0.16, 0.82, 0.85, 0.0) # Hidden in Tilt mode unless moved
	d["ThrottleSlider"] = _entry(0.92, 0.56, 1.05, 0.95)
	d["FrontBrakeSlider"] = _entry(0.83, 0.56, 1.00, 0.95)
	d["RearBrakePedal"] = _entry(0.83, 0.84, 1.00, 0.95)
	return d


func _build_default_dual_thumb() -> Dictionary:
	var d := _build_base_common()
	d["SteerButtons"] = _entry(0.13, 0.78, 1.10, 0.95)
	d["ClutchSlider"] = _entry(0.07, 0.42, 0.95, 0.95)
	d["GearButtons"] = _entry(0.17, 0.44, 0.95, 0.95)
	d["ThrottleSlider"] = _entry(0.92, 0.60, 1.05, 0.95)
	d["FrontBrakeSlider"] = _entry(0.83, 0.52, 0.95, 0.95)
	d["RearBrakePedal"] = _entry(0.83, 0.82, 1.00, 0.95)
	return d


func _build_default_claw_4f() -> Dictionary:
	# 4-Finger Claw ergonomics:
	# Top-Left Index: Clutch Slider + Gear +/- | Bottom-Left Thumb: Handlebar Steering
	# Top-Right Index: Front Brake + Rear Brake + Horn | Bottom-Right Thumb: Throttle
	var d := _build_base_common()
	d["ClutchSlider"] = _entry(0.08, 0.28, 1.05, 0.95)
	d["GearButtons"] = _entry(0.18, 0.24, 0.95, 0.95)
	d["SteerButtons"] = _entry(0.14, 0.78, 1.15, 0.95)
	d["FrontBrakeSlider"] = _entry(0.84, 0.28, 1.00, 0.95)
	d["RearBrakePedal"] = _entry(0.75, 0.26, 0.95, 0.95)
	d["HornBtn"] = _entry(0.75, 0.44, 0.95, 0.95)
	d["ThrottleSlider"] = _entry(0.91, 0.74, 1.10, 0.95)
	d["SwitchCluster"] = _entry(0.32, 0.88, 0.90, 0.90)
	d["KickStartWidget"] = _entry(0.68, 0.88, 0.90, 0.90)
	return d
