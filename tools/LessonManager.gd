class_name LessonManager
extends RideCoach

## Optional-argument interface for existing authoring tools and diagnostics.
static var LESSONS := RideCoach.curriculum()
static var FREE_ROAM_ZONES := RideCoach.districts()

func _init() -> void:
	tracker = ViolationTracker.new()


static func get_free_roam_lesson_index() -> int:
	return RideCoach.free_index(LESSONS)


static func get_free_roam_zone_info(zone_id: String) -> Dictionary:
	return RideCoach.zone_info(FREE_ROAM_ZONES, zone_id)


func start_lesson(lesson_idx: int, bike: MotorcycleBody, p_checkpoints: Array[Vector3], turn_zones: Array[Dictionary] = [], p_free_roam_zone: String = "") -> void:
	begin(LESSONS, FREE_ROAM_ZONES, lesson_idx, bike, p_checkpoints, turn_zones, p_free_roam_zone)


func notify_red_light_run(details: Dictionary = {}) -> void:
	red_light(details)


func notify_cone_hit(details: Dictionary = {}) -> void:
	cone_hit(details)


func notify_shift_without_clutch(details: Dictionary = {}) -> void:
	clutch_fault(details)


func notify_blind_spot_horn_ok(details: Dictionary = {}) -> void:
	horn_ok(details)


func _process(delta: float) -> void:
	advance(delta)
