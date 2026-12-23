class_name ViolationTracker
extends RefCounted

## Tracks beginner faults, granular RTO ADTT section sub-scores & violations,
## safety metrics, and authentic beginner coaching milestones.

const RTO_SECTION_ORDER := ["figure_8", "balance_plank", "slope_hold", "t_junction"]
const RTO_SECTION_LABELS := {
	"figure_8": "Figure-8 Loop",
	"balance_plank": "Balance Plank (10m)",
	"slope_hold": "Slope Stop & Go",
	"t_junction": "T-Junction Signal",
}
const RTO_INSTANT_FAIL_CODES := [
	"rto_line_touch",
	"rto_foot_down",
	"rto_slope_rollback",
	"rto_plank_off",
	"cone_hit",
	"red_light_violation",
	"collision",
	"stall_braked_without_clutch",
	"stall_high_gear_launch",
	"stall_clutch_dump",
	"stall_side_stand_in_gear",
	"stall_insufficient_throttle_at_bite",
]

var faults: Dictionary = {} # fault_code -> int count
var event_log: Array[Dictionary] = []
var rto_mode: bool = false
var free_roam_mode: bool = false
var rto_failed: bool = false
var rto_fail_reason: String = ""

var active_rto_section: String = "figure_8"
var rto_sections: Dictionary = {} # section_id -> { label, status, score, faults, notes }
var milestones: Dictionary = {} # milestone_code -> { count, label, details, t_ms }


func _init() -> void:
	reset(false, false)


func reset(p_rto_mode: bool = false, p_free_roam_mode: bool = false) -> void:
	faults.clear()
	event_log.clear()
	milestones.clear()
	free_roam_mode = p_free_roam_mode
	rto_mode = p_rto_mode and (not p_free_roam_mode)
	rto_failed = false
	rto_fail_reason = ""
	active_rto_section = "figure_8"
	rto_sections.clear()
	for sec in RTO_SECTION_ORDER:
		rto_sections[sec] = {
			"label": str(RTO_SECTION_LABELS.get(sec, sec)),
			"status": "in_progress" if (rto_mode and sec == "figure_8") else "pending",
			"score": 100,
			"faults": 0,
			"notes": [],
		}


func set_rto_section(section_id: String) -> void:
	if not rto_sections.has(section_id):
		return
	active_rto_section = section_id
	var sec_dict: Dictionary = rto_sections[section_id]
	if str(sec_dict.get("status", "pending")) == "pending":
		sec_dict["status"] = "in_progress"


func complete_rto_section(section_id: String, passed: bool = true, penalty: int = 0, note: String = "") -> void:
	if not rto_sections.has(section_id):
		return
	var sec_dict: Dictionary = rto_sections[section_id]
	if str(sec_dict.get("status", "")) == "failed":
		return
	if penalty > 0:
		sec_dict["score"] = maxi(0, int(sec_dict.get("score", 100)) - penalty)
	if not note.is_empty():
		(sec_dict["notes"] as Array).append(note)
	if not passed or int(sec_dict.get("score", 0)) <= 0:
		sec_dict["status"] = "failed"
		sec_dict["score"] = 0
	else:
		sec_dict["status"] = "passed"


func finalize_rto_sections() -> void:
	for sec in RTO_SECTION_ORDER:
		var sec_dict: Dictionary = rto_sections[sec]
		var st := str(sec_dict.get("status", "pending"))
		if st == "pending":
			if rto_failed:
				sec_dict["status"] = "not_reached"
				sec_dict["score"] = 0
			else:
				sec_dict["status"] = "passed"
		elif st == "in_progress":
			if rto_failed:
				sec_dict["status"] = "failed"
				if int(sec_dict.get("score", 100)) == 100:
					sec_dict["score"] = 0
			else:
				sec_dict["status"] = "passed"


func record_milestone(code: String, label: String = "", details: Dictionary = {}) -> bool:
	var is_first := not milestones.has(code)
	if is_first:
		milestones[code] = {
			"count": 1,
			"label": label if not label.is_empty() else code,
			"details": details.duplicate(),
			"t_ms": Time.get_ticks_msec(),
		}
	else:
		var entry: Dictionary = milestones[code]
		entry["count"] = int(entry.get("count", 0)) + 1
		if not details.is_empty():
			entry["details"] = details.duplicate()
		entry["t_ms"] = Time.get_ticks_msec()
	return is_first


func has_milestone(code: String) -> bool:
	return milestones.has(code)


func get_milestone_count() -> int:
	return milestones.size()


func record_fault(code: String, details: Dictionary = {}) -> void:
	faults[code] = int(faults.get(code, 0)) + 1
	event_log.append({
		"code": code,
		"details": details,
		"t_ms": Time.get_ticks_msec(),
	})

	var section := _resolve_fault_section(code, details)
	if rto_mode and rto_sections.has(section):
		var sec_dict: Dictionary = rto_sections[section]
		sec_dict["faults"] = int(sec_dict.get("faults", 0)) + 1
		(sec_dict["notes"] as Array).append(code)
		var is_fatal := (code in RTO_INSTANT_FAIL_CODES) or code.begins_with("stall_")
		if is_fatal:
			sec_dict["status"] = "failed"
			sec_dict["score"] = 0
			if not rto_failed:
				rto_failed = true
				rto_fail_reason = code
		else:
			var penalty := _non_fatal_section_penalty(code)
			var new_score := maxi(0, int(sec_dict.get("score", 100)) - penalty)
			sec_dict["score"] = new_score
			if new_score <= 0:
				sec_dict["status"] = "failed"
	elif rto_mode:
		if (code in RTO_INSTANT_FAIL_CODES) or code.begins_with("stall_"):
			if not rto_failed:
				rto_failed = true
				rto_fail_reason = code


func _resolve_fault_section(code: String, details: Dictionary) -> String:
	var explicit := str(details.get("section", ""))
	if not explicit.is_empty() and rto_sections.has(explicit):
		return explicit
	match code:
		"rto_slope_rollback":
			return "slope_hold"
		"rto_plank_off":
			return "balance_plank"
		"missed_indicator", "rto_t_junction_violation", "red_light_violation":
			return "t_junction"
		_:
			return active_rto_section if rto_sections.has(active_rto_section) else "figure_8"


func _non_fatal_section_penalty(code: String) -> int:
	match code:
		"missed_indicator":
			return 40
		"front_wheel_washout":
			return 25
		"mid_turn_front_brake_grab", "shift_without_clutch", "shift_grind_no_clutch":
			return 20
		_:
			return 15


func get_fault_count(code: String) -> int:
	return int(faults.get(code, 0))


func get_stall_count() -> int:
	var count := 0
	for k in faults.keys():
		if str(k).begins_with("stall_"):
			count += int(faults[k])
	return count


func get_rto_counts() -> Dictionary:
	return {
		"line_touches": get_fault_count("rto_line_touch"),
		"foot_downs": get_fault_count("rto_foot_down"),
		"stalls": get_stall_count(),
		"slope_rollbacks": get_fault_count("rto_slope_rollback"),
		"plank_offs": get_fault_count("rto_plank_off"),
		"cone_hits": get_fault_count("cone_hit"),
		"red_light_violations": get_fault_count("red_light_violation"),
	}


func get_rto_subscores() -> Dictionary:
	var counts := get_rto_counts()
	return {
		"figure_8": int(rto_sections.get("figure_8", {}).get("score", 0)),
		"balance_plank": int(rto_sections.get("balance_plank", {}).get("score", 0)),
		"slope_hold": int(rto_sections.get("slope_hold", {}).get("score", 0)),
		"t_junction": int(rto_sections.get("t_junction", {}).get("score", 0)),
		"line_touches": int(counts["line_touches"]),
		"foot_downs": int(counts["foot_downs"]),
		"stalls": int(counts["stalls"]),
		"slope_rollbacks": int(counts["slope_rollbacks"]),
		"cone_hits": int(counts["cone_hits"]),
		"red_light_violations": int(counts["red_light_violations"]),
	}


func compute_rto_score() -> int:
	var total := 0
	for sec in RTO_SECTION_ORDER:
		total += int(rto_sections.get(sec, {}).get("score", 0))
	return int(round(float(total) / float(RTO_SECTION_ORDER.size())))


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
		"free_roam_mode": free_roam_mode,
		"rto_passed": (not rto_failed) if rto_mode else true,
		"rto_fail_reason": rto_fail_reason,
		"stars": compute_stars(),
		"total_faults": total_faults(),
		"faults": faults.duplicate(),
		"rto_counts": get_rto_counts(),
		"rto_subscores": get_rto_subscores(),
		"rto_sections": rto_sections.duplicate(true),
		"rto_total_score": compute_rto_score(),
		"milestones": milestones.duplicate(true),
		"milestone_count": get_milestone_count(),
	}
