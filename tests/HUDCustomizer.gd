class_name HUDCustomizer
extends RideLayout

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

# Keep the public constants and optional path arguments used by Godot callers.
func snap_norm(val: float) -> float:
	return RideLayout.snap(val)


static func compute_responsive_scale(viewport_size: Vector2) -> float:
	return RideLayout.responsive(viewport_size)


func save_mode(mode: int, custom_path: String = "") -> bool:
	return save_layout(mode, custom_path)


func load_mode(mode: int, custom_path: String = "") -> bool:
	return load_layout(mode, custom_path)
