class_name MarineDriveBuilder
extends RefCounted

## Legacy authoring entry point. Use the same assembly path as live sessions.
static func build(parent: Node3D, origin: Vector3, load_model_cb: Callable, bike: MotorcycleBody, traffic_dir: TrafficDirector, is_free_roam: bool = false) -> Dictionary:
	return RideWorld.marine(parent, origin, load_model_cb, bike, traffic_dir, is_free_roam, WorldBuilder.get_density_scale(), WorldBuilder.time_of_day == "dusk", [TrafficAgent, GaliHazardAI, CityLifeDirector])
