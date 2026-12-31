extends PatnaStream

static var _patna_map := StreetMap.patna()

## Compatibility entry point for the street authoring tools and chunk tests.
func setup(free: bool, target: MotorcycleBody, street_only := false, spawn := Vector3.INF) -> void:
	BuildingKit.ensure_loaded()
	var focus := Vector2(spawn.x, spawn.z) if spawn.is_finite() else _patna_map.point("daldali_park")
	open_cells(free, target, street_only, focus, BuildingKit.get_variant_mesh)
