class_name LessonManager
extends RideCoach

## Curriculum data and Godot signatures with optional Array/Dictionary arguments.
const LESSONS := [
	{
		"id": "L01_kick_bite",
		"title": "Lesson 1: Pre-Ride, Kick-Start & Biting Point",
		"world": "TrainingYard",
		"objective": "Stand UP -> Key ON -> Neutral -> Kick-Start -> Shift 1st -> Crawl 25m in Biting Zone.",
		"rto": false,
		"kick_only": true,
	},
	{
		"id": "L02_gears_crawl",
		"title": "Lesson 2: Half-Clutch Crawl & 1-5 Shifting",
		"world": "TrainingYard",
		"objective": "Reach 45 km/h smoothly shifting 1 -> 2 -> 3 -> 4 without clutch-dumping.",
		"rto": false,
		"kick_only": false,
	},
	{
		"id": "L03_brake_no_stall",
		"title": "Lesson 3: Stopping Without Stalling (Clutch + Downshift)",
		"world": "TrainingYard",
		"objective": "Accelerate to 35 km/h, pull Clutch, 70/30 Brake to 0 km/h, downshift to 1st & relaunch cleanly.",
		"rto": false,
		"kick_only": false,
	},
	{
		"id": "L04_cornering",
		"title": "Lesson 4: Cornering Mastery & Low-Speed U-Turn",
		"world": "TrainingYard",
		"objective": "Brake BEFORE the curve, hold steady throttle + rear-brake drag through the Figure-8 loop.",
		"rto": false,
		"kick_only": false,
	},
	{
		"id": "L05_hill_start",
		"title": "Lesson 5: Hill-Start Balance on 12° Slope",
		"world": "TrainingYard",
		"objective": "Stop mid-slope with Rear Brake, find Clutch Biting Point + throttle, release Rear Brake cleanly.",
		"rto": false,
		"kick_only": false,
	},
	{
		"id": "L06_rto_license",
		"title": "Lesson 6: Official Indian RTO Driving License Test",
		"world": "RTO_TestTrack",
		"objective": "Clear ADTT Figure-8, Balance Plank, Slope Hold, and T-Junction with 0 line touches, 0 foot-downs, 0 stalls.",
		"rto": true,
		"kick_only": false,
	},
	{
		"id": "L07_city_blindspot",
		"title": "Lesson 7: City Arterial & Blind-Spot Pop-Outs",
		"world": "CityArterial",
		"objective": "Use Left/Right Indicators before lane turns, Horn at blind buses/doors, reach finish.",
		"rto": false,
		"kick_only": false,
	},
	{
		"id": "L08_daldali_squeeze",
		"title": "Lesson 8: Daldali Road (Patna) Narrow Gali Crawl",
		"world": "DaldaliGali",
		"objective": "Navigate past parked scooters, thelas & e-rickshaws using half-clutch without colliding.",
		"rto": false,
		"kick_only": false,
	},
	{
		"id": "L09_daldali_horn",
		"title": "Lesson 9: Blind Gali Corners, Cows & Pedestrians",
		"world": "DaldaliGali",
		"objective": "Sound Horn 10-25m before blind alleys and modulate speed over speed-breakers.",
		"rto": false,
		"kick_only": false,
	},
	{
		"id": "L10_highway",
		"title": "Lesson 10: Marine Drive (JP Ganga Path)",
		"world": "MarineDrive",
		"objective": "Cruise JP Ganga Path, overtake cleanly using Right Indicator + Pass Beam, clear PMCH U-turn.",
		"rto": false,
		"kick_only": false,
	},
	{
		"id": "FREE_ROAM",
		"title": "Free Roam: Patna Daldali -> City -> Marine Drive",
		"world": "FreeRoamWorld",
		"objective": "Ride freely across Patna Daldali Gali, City Arterial, Marine Drive (JP Ganga Path + Atal Path), Training Yard & RTO Track.",
		"rto": false,
		"free_roam": true,
		"kick_only": false,
	},
]

const FREE_ROAM_ZONES: Array[Dictionary] = [
	{
		"id": "DaldaliGali",
		"title": "Patna Daldali Gali",
		"subtitle": "Kadamkuan Interconnected Grid",
		"description": "Real-scale Patna road network: Daldali Rd, Park Rd, Janak Kishore, Chudi Gali, Thakurbari, Kadamkuan Chauraha & JP Golambar.",
	},
	{
		"id": "CityArterial",
		"title": "City Arterial",
		"subtitle": "Signalized Urban Road",
		"description": "Two-way city avenue with timed traffic signals, bus blind-spot pedestrians, car-door pop-outs, and cross traffic.",
	},
	{
		"id": "MarineDrive",
		"title": "Marine Drive",
		"subtitle": "JP Ganga Path • Digha • Atal Path",
		"description": "Real-scale Patna riverfront expressway with JP Setu truss bridge, 8-wedge Digha Rotary, PMCH viaduct U-turns & Atal Path flyover.",
	},
	{
		"id": "TrainingYard",
		"title": "Training Yard",
		"subtitle": "Open Practice Ground",
		"description": "Practice clutch biting point, 70/30 braking lanes, cornering apex cones, gravel strip, and 12-deg hill starts.",
	},
	{
		"id": "RTO_TestTrack",
		"title": "RTO Test Track",
		"subtitle": "Official ADTT Practice",
		"description": "Practice the 1.4m Figure-8 loop, 10m Balance Plank, Slope Stop & Go, and T-Junction freely with no exam fail.",
	},
]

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
