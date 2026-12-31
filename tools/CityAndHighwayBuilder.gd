class_name CityAndHighwayBuilder
extends RefCounted

## Entry points for course authoring and containment diagnostics.
static func build_city(parent: Node3D, origin: Vector3, model: Callable, bike: MotorcycleBody, traffic: TrafficDirector, lessons: RideCoach = null, standalone := true) -> Dictionary:
	return RideWorld.city(parent, origin, model, bike, traffic, lessons, standalone, WorldBuilder.get_density_scale(), WorldBuilder.time_of_day == "dusk", [TrafficAgent, GaliHazardAI, CityLifeDirector])


static func build_highway(parent: Node3D, origin: Vector3, model: Callable, bike: MotorcycleBody, traffic: TrafficDirector, standalone := true) -> Dictionary:
	return RideWorld.highway(parent, origin, model, bike, traffic, standalone, [TrafficAgent, GaliHazardAI, CityLifeDirector])
