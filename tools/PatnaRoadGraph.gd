class_name PatnaRoadGraph
extends RefCounted

## Real-scale (~1.0 km x 0.56 km) interconnected Patna Kadamkuan / Daldali Road
## road network digitized directly from the user's Google Maps & Satellite images.
##
## Coordinate frame (local to Patna map origin, Godot convention):
##   +X = East, -X = West, -Z = North, +Z = South
##   (0, 0) = Daldali Rd x Janak Kishore Rd junction
##
## Every main loop edge is strongly connected so riders can turn through narrow
## galis, chaurahas, and outer arterials and return cleanly to Daldali Rd, while
## authentic residential dead-end / palta-gali spurs feature turnaround aprons.

const TIER_ARTERIAL := "arterial"     # 11.0-14.0m divided major roads (Exhibition, Gandhi Maidan, JP Golambar)
const TIER_MARKET := "market"         # 7.2-9.2m two-way market spines (Rajendra Path, Thakurbari, Bakarganj, RK Ave)
const TIER_GALI := "gali"             # 4.2-5.4m narrow Patna galis (Daldali Rd, Janak Kishore, Park Rd, Loha Singh)
const TIER_TIGHT_GALI := "tight_gali" # 3.4-4.0m ultra-tight two-wheeler galis (Chudi Gali, Lane 2, Gali 1, Kabari)

static var streets := StreetMap.patna()
static var NODES := streets.nodes_data()
static var EDGES := streets.edges_data()
static var PARKS := streets.parks_data()
static var LANDMARK_BOARDS := streets.landmark_boards_data()


static func get_node_pos(node_id: String) -> Vector2:
	return streets.point(node_id)


static func get_adjacency() -> Dictionary:
	return streets.adjacency()


static func get_edge_between(a: String, b: String) -> Dictionary:
	return streets.edge_between(a, b)


static func get_core_nodes() -> Array[String]:
	return streets.core()


static func is_strongly_connected_core() -> bool:
	return streets.connected()


static func get_nearest_edge_info(world_xz: Vector2) -> Dictionary:
	return streets.street(world_xz)


static func get_nearest_node_id(world_xz: Vector2) -> String:
	return streets.nearest(world_xz)


static func get_spawn_transform(origin: Vector3, node_from: String = "daldali_park", node_to: String = "daldali_kabiraj") -> Transform3D:
	return streets.spawn(origin, node_from, node_to)
