class_name ViolationTracker
extends RefCounted

## Tracks beginner faults, RTO ADTT sensor violations, and safety metrics.

var faults: Dictionary = {} # fault_code -> int count
var event_log: Array[Dictionary] = []
var rto_mode: bool = false
var rto_failed: bool = false
var rto_fail_reason: String = ""


func reset(p_rto_mode: bool = false) -> void:
	faults.clear()
	event_log.clear()
	rto_mode = p_rto_mode
	rto_failed = false
	rto_fail_reason = ""


func record_fault(code: String, details: Dictionary = {}) -> void:
	faults[code] = int(faults.get(code, 0)) + 1
	event_log.append({
		"code": code,
		"details": details,
		"t_ms": Time.get_ticks_msec(),
	})

	if rto_mode:
		if code in ["rto_line_touch", "rto_foot_down", "collision", "stall_braked_without_clutch", "stall_high_gear_launch", "stall_clutch_dump", "rto_slope_rollback"]:
			rto_failed = true
			rto_fail_reason = code


func total_faults() -> int:
	var sum := 0
	for k in faults.keys():
		sum += int(faults[k])
	return sum


func compute_stars() -> int:
	if rto_mode and rto_failed:
		return 0
	var f := total_faults()
	if f == 0:
		return 3
	if f <= 2:
		return 2
	if f <= 5:
		return 1
	return 0


func build_summary() -> Dictionary:
	return {
		"rto_mode": rto_mode,
		"rto_passed": (not rto_failed) if rto_mode else true,
		"rto_fail_reason": rto_fail_reason,
		"stars": compute_stars(),
		"total_faults": total_faults(),
		"faults": faults.duplicate(),
	}
