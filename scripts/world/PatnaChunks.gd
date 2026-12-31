extends PatnaStream

## Compatibility entry point for the street authoring tools and chunk tests.
func setup(free: bool, target: MotorcycleBody, street_only := false, spawn := Vector3.INF) -> void:
	PatnaModularKit.ensure_loaded()
	var focus := Vector2(spawn.x, spawn.z) if spawn.is_finite() else PatnaRoadGraph.get_node_pos("daldali_park")
	open_cells(free, target, street_only, focus, PatnaModularKit.get_variant_mesh)
