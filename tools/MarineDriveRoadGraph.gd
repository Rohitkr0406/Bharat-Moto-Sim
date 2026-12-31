class_name MarineDriveRoadGraph
extends RefCounted

## Real-scale (~2.2 km E-W JP Ganga Path x ~1.25 km N-S Atal Path x ~560 m JP Setu)
## Patna Riverfront Expressway Network grounded in Google Maps Satellite & Oct 2025
## Street View inspection.
##
## Coordinate frame (local to MarineDrive origin, Godot convention):
##   +X = East, -X = West, -Z = North (toward Ganga / JP Setu), +Z = South (Atal Path / City)
##   (0, 0) = Digha Rotary (65m diameter 8-wedge green island)
##
## Future Gandhi Maidan Connector Anchors (explicitly reserved for zero-refactor snap-in):
##   - collectorate_gm_link  -> Bankipur-Gangapath Link Rd south into Gandhi Maidan / DaldaliGali
##   - atal_shivpuri_loop    -> R-Block / Bailey Rd / Hartali Mor east link into Gandhi Maidan

const TIER_EXPRESSWAY := "expressway"       # JP Ganga Path 4-lane divided embankment
const TIER_VIADUCT := "viaduct"             # Elevated box-girder viaduct (Collectorate -> PMCH -> NIT)
const TIER_BRIDGE := "bridge"               # JP Setu road+rail steel through-truss over Ganga
const TIER_ATAL_MAIN := "atal_main"         # Atal Path 4-lane expressway (black/yellow median)
const TIER_ATAL_FLYOVER := "atal_flyover"   # Atal Path elevated flyover over Durga Chowk / Indrapuri
const TIER_SERVICE := "service"             # Parallel 2-lane concrete service roads
const TIER_RAMP := "ramp"                   # Bypass slip lanes, PMCH T-spur, diamond ramps

static var streets := StreetMap.marine()
static var NODES := streets.nodes_data()
static var EDGES := streets.edges_data()
static var LANDMARK_BOARDS := streets.landmark_boards_data()
static var UTURN_NODES := streets.uturn_nodes_data()


static func get_node_pos(node_id: String) -> Vector2:
	return streets.point(node_id)


static func get_node_y(node_id: String) -> float:
	return streets.height(node_id)


static func get_node_pos3(node_id: String) -> Vector3:
	var p := get_node_pos(node_id)
	return Vector3(p.x, get_node_y(node_id), p.y)


static func get_future_connector_anchors() -> Dictionary:
	var anchors: Dictionary = {}
	for nid: String in NODES.keys():
		if NODES[nid].has("future_anchor"):
			anchors[nid] = {
				"pos": get_node_pos3(nid),
				"target": str(NODES[nid]["future_anchor"]),
				"label": str(NODES[nid]["label"]),
			}
	return anchors


static func get_adjacency() -> Dictionary:
	return streets.adjacency()


static func is_strongly_connected() -> bool:
	return streets.connected()


static func get_nearest_edge_info(world_xz: Vector2) -> Dictionary:
	return streets.street(world_xz)


static func get_nearest_node_id(world_xz: Vector2) -> String:
	return streets.nearest(world_xz)


static func get_spawn_transform(origin: Vector3) -> Transform3D:
	return streets.spawn(origin, "digha_se_entry", "kurji_park")
