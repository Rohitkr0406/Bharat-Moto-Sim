class_name TrafficDirector
extends TrafficRegistry

# Enable in release only during a recorded ride.
static var profile_ride := false:
	set(value):
		profile_ride = value
		GaliHazardAI.profile(value)
static var prof_veh_us: int = 0
static var prof_veh_ticks: int = 0
static var prof_veh_aware_us: int = 0
static var prof_veh_lat_us: int = 0
static var prof_veh_move_us: int = 0
static var prof_veh_sep_us: int = 0
static var prof_haz_us: int:
	get: return GaliHazardAI.profile_us()
static var prof_haz_ticks: int:
	get: return GaliHazardAI.profile_ticks()
static var prof_td_us: int:
	get: return TrafficRegistry.profile_us()
static var prof_td_frames: int:
	get: return TrafficRegistry.profile_frames()
static var prof_cld_us: int:
	get: return CityLifeDirector.walkers_us() + CityLifeDirector.recycle_us()
static var prof_cld_frames: int:
	get: return CityLifeDirector.frames()
static var prof_walkers_us: int:
	get: return CityLifeDirector.walkers_us()
static var prof_recycle_us: int:
	get: return CityLifeDirector.recycle_us()


static func reset_prof_counters() -> void:
	prof_veh_us = 0
	prof_veh_ticks = 0
	prof_veh_aware_us = 0
	prof_veh_lat_us = 0
	prof_veh_move_us = 0
	prof_veh_sep_us = 0
	GaliHazardAI.reset_profile()
	TrafficRegistry.reset_profile()
	CityLifeDirector.reset_profile()


# Keep the typed buffer expected by script vehicles until the vehicle port.
func fill_peers_in_radius(pos: Vector3, radius: float, out: Array[TrafficAgent]) -> void:
	out.assign(peers_in_radius(pos, radius))
