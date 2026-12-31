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
	RideRules.finish_section(rto_sections[section_id], passed, penalty, note)


func finalize_rto_sections() -> void:
	RideMath.finalize(rto_sections, rto_failed)


func record_milestone(code: String, label: String = "", details: Dictionary = {}) -> bool:
	return RideRules.milestone(milestones, code, label, details, Time.get_ticks_msec())


func has_milestone(code: String) -> bool:
	return milestones.has(code)


func get_milestone_count() -> int:
	return milestones.size()


func record_fault(code: String, details: Dictionary = {}) -> void:
	var fatal := RideMath.record_fault(faults, event_log, rto_sections, code, details,
		_resolve_fault_section(code, details), Time.get_ticks_msec(), rto_mode, code in RTO_INSTANT_FAIL_CODES)
	if fatal and not rto_failed:
		rto_failed = true
		rto_fail_reason = code


func _resolve_fault_section(code: String, details: Dictionary) -> String:
	var explicit := str(details.get("section", ""))
	if not explicit.is_empty() and rto_sections.has(explicit):
		return explicit
	return RideMath.section(code,active_rto_section if rto_sections.has(active_rto_section) else "figure_8")


func _non_fatal_section_penalty(code: String) -> int:
	return RideMath.penalty(code)


func get_fault_count(code: String) -> int:
	return int(faults.get(code, 0))


func get_stall_count() -> int:
	return RideMath.tally(faults, true)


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
	return RideRules.score(rto_sections)


func total_faults() -> int:
	return RideMath.tally(faults, false)


func compute_stars() -> int:
	return RideMath.stars(total_faults(), rto_mode and rto_failed)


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
