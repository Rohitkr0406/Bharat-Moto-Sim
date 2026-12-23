class_name BikeConfig
extends Resource

## Tunable configuration for a 125cc-150cc Indian commuter motorcycle.

@export var bike_name: String = "Bharat 150 Commuter"
@export var kick_only_mode: bool = false

# Mass & geometry (kg, meters)
@export var total_mass_kg: float = 215.0 # ~140 kg bike + 75 kg rider
@export var wheelbase_m: float = 1.32
@export var wheel_radius_m: float = 0.29
@export var cg_height_m: float = 0.54
@export var max_lean_deg: float = 35.0

# Engine RPM & torque (single-cylinder 4-stroke)
@export var idle_rpm: float = 1300.0
@export var stall_rpm: float = 820.0
@export var max_rpm: float = 9200.0
@export var peak_torque_nm: float = 13.8
@export var engine_inertia: float = 0.14
@export var engine_friction_nm: float = 1.8

# Sequential 1-N-2-3-4-5 gearbox ratios (keyed by gear number: 0 = Neutral)
@export var gear_ratios: Dictionary = {
	0: 0.0,
	1: 2.95,
	2: 1.85,
	3: 1.35,
	4: 1.08,
	5: 0.91,
}
@export var primary_reduction: float = 3.05
@export var final_drive_ratio: float = 3.15

# Wet multi-plate clutch curve (measured in clutch_release = 1.0 - lever_pulled)
@export var clutch_free_play_end: float = 0.30
@export var clutch_bite_end: float = 0.65
@export var max_clutch_torque_nm: float = 38.0

# Kick-start parameters
@export var min_kick_velocity: float = 0.55
@export var cold_kick_velocity: float = 0.72
@export var cold_blip_min_throttle: float = 0.02
@export var flood_throttle_threshold: float = 0.80

# Gearbox & clutch-dump tuning
@export var shift_min_clutch_pulled: float = 0.45
@export var shift_rev_match_band_rpm: float = 450.0
@export var rev_mismatch_rpm_threshold: float = 950.0
@export var rev_mismatch_min_speed_mps: float = 6.0
@export var clutch_dump_release_rate: float = 2.4

# Braking & tires
@export var max_front_brake_n: float = 1650.0
@export var max_rear_brake_n: float = 780.0
@export var front_washout_lean_deg: float = 14.0
@export var front_washout_brake_threshold: float = 0.82
@export var periscope_lean_deg: float = 10.0
@export var periscope_brake_threshold: float = 0.50


func get_total_ratio(gear: int) -> float:
	var g: float = float(gear_ratios.get(gear, 0.0))
	return g * primary_reduction * final_drive_ratio


func compute_engine_torque(rpm: float, throttle: float) -> float:
	if rpm < 400.0:
		return 0.0
	# Normalized bell-like torque curve peaking near 6000 RPM, weak below 1100 RPM
	var rpm_norm := clampf((rpm - 800.0) / 5200.0, 0.0, 1.4)
	var curve := clampf(0.45 + 0.65 * sin(minf(rpm_norm, 1.0) * PI * 0.72), 0.15, 1.05)
	if rpm < stall_rpm:
		curve *= clampf((rpm - 400.0) / (stall_rpm - 400.0), 0.0, 1.0) * 0.65
	if rpm > max_rpm - 600.0:
		curve *= clampf((max_rpm - rpm) / 600.0, 0.0, 1.0)
	var base_idle_assist := clampf((idle_rpm + 200.0 - rpm) / 250.0, 0.0, 1.0) * 2.6
	return maxf(0.0, (peak_torque_nm * throttle * curve) + base_idle_assist)


func compute_clutch_engagement(clutch_release: float) -> float:
	if clutch_release <= clutch_free_play_end:
		return 0.0
	if clutch_release >= clutch_bite_end:
		return 1.0
	var t := (clutch_release - clutch_free_play_end) / (clutch_bite_end - clutch_free_play_end)
	# Smooth S-curve inside the friction zone
	return t * t * (3.0 - 2.0 * t)
