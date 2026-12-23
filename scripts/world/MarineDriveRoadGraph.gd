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

const NODES: Dictionary = {
	# --- Digha Rotary Hub (65m dia, 8-wedge manicured green island) ---
	"digha_rotary": {"pos": Vector2(0.0, 0.0), "y": 0.0, "label": "Digha Rotary", "kind": "roundabout", "radius": 32.5},

	# --- JP Setu (Digha-Sonpur Steel Through-Truss Bridge north across Ganga, ~560m) ---
	"jp_setu_ramp": {"pos": Vector2(-12.0, -78.0), "y": 3.4, "label": "JP Setu Approach", "kind": "bend"},
	"jp_setu_span1": {"pos": Vector2(-28.0, -240.0), "y": 6.8, "label": "JP Setu S Span", "kind": "bend"},
	"jp_setu_span2": {"pos": Vector2(-46.0, -405.0), "y": 7.0, "label": "JP Setu Mid-Ganga", "kind": "bend"},
	"jp_setu_north_loop": {"pos": Vector2(-64.0, -560.0), "y": 7.0, "label": "JP Setu Viewpoint Loop", "kind": "loop", "radius": 22.0},

	# --- West JP Ganga Path (passes UNDER elevated JP Setu viaduct -> scenic loop) ---
	"digha_west_underpass": {"pos": Vector2(-105.0, -56.0), "y": 0.0, "label": "Digha Ghat Underpass", "kind": "bend"},
	"digha_west_mid": {"pos": Vector2(-245.0, -96.0), "y": 0.0, "label": "Digha West Promenade", "kind": "bend"},
	"digha_west_loop": {"pos": Vector2(-420.0, -110.0), "y": 0.0, "label": "Digha West Loop", "kind": "loop", "radius": 24.0},

	# --- JP Ganga Path East — Embankment Section (5m landscaped median, Y-LEDs, food stalls) ---
	"digha_se_entry": {"pos": Vector2(115.0, 52.0), "y": 0.0, "label": "Marine Drive Digha Entry", "kind": "bend"},
	"kurji_park": {"pos": Vector2(315.0, 128.0), "y": 0.0, "label": "Kurji / Marine Drive Park", "kind": "uturn"},
	"lct_ghat": {"pos": Vector2(560.0, 212.0), "y": 0.0, "label": "LCT Ghat", "kind": "uturn"},
	"bans_ghat": {"pos": Vector2(820.0, 272.0), "y": 0.0, "label": "Bans Ghat Underpass", "kind": "bend"},

	# --- Collectorate Ghat / AN Sinha / Sabhyata Dwar (FUTURE GANDHI MAIDAN CONNECTOR!) ---
	"collectorate_gm_link": {"pos": Vector2(1070.0, 286.0), "y": 0.0, "label": "Collectorate / Gandhi Maidan Link", "kind": "roundabout", "radius": 24.0, "future_anchor": "GandhiMaidan"},
	"collectorate_gm_stub": {"pos": Vector2(1070.0, 395.0), "y": 0.0, "label": "Bankipur-Gangapath Link", "kind": "loop", "radius": 18.0, "future_anchor": "GandhiMaidan"},

	# --- Elevated Viaduct Section (AN Sinha -> PMCH -> Krishna Ghat -> NIT Ghat) ---
	"viaduct_rise": {"pos": Vector2(1215.0, 274.0), "y": 4.2, "label": "AN Sinha / Sabhyata Dwar", "kind": "bend"},
	"pmch_west": {"pos": Vector2(1415.0, 246.0), "y": 4.2, "label": "PMCH Viaduct", "kind": "bend"},
	"pmch_junction": {"pos": Vector2(1540.0, 232.0), "y": 4.2, "label": "PMCH Spur & U-Turn", "kind": "uturn"},
	"pmch_campus_spur": {"pos": Vector2(1528.0, 368.0), "y": 0.0, "label": "PMCH Campus Ramp", "kind": "loop", "radius": 17.0},
	"krishna_ghat": {"pos": Vector2(1745.0, 212.0), "y": 4.2, "label": "Krishna Ghat", "kind": "bend"},
	"nit_ghat_loop": {"pos": Vector2(1945.0, 185.0), "y": 4.2, "label": "NIT / Gandhi Ghat Loop", "kind": "loop", "radius": 26.0},

	# --- Atal Path South (Digha -> FCI -> Indrapuri Flyover -> Boring Rd -> Shivpuri) ---
	"atal_digha_exit": {"pos": Vector2(-18.0, 118.0), "y": 0.0, "label": "Atal Path North", "kind": "bend"},
	"atal_fci": {"pos": Vector2(18.0, 295.0), "y": 0.0, "label": "Atal Path / FCI Godown", "kind": "uturn"},
	"atal_durga_n": {"pos": Vector2(58.0, 480.0), "y": 0.0, "label": "Durga Chowk Approach", "kind": "bend"},
	"atal_durga_flyover": {"pos": Vector2(88.0, 650.0), "y": 4.6, "label": "Indrapuri / Durga Flyover", "kind": "bend"},
	"atal_durga_s": {"pos": Vector2(118.0, 815.0), "y": 0.0, "label": "Indrapuri S Ramp", "kind": "uturn"},
	"atal_boring": {"pos": Vector2(158.0, 1025.0), "y": 0.0, "label": "Boring Rd / A N College", "kind": "uturn"},
	"atal_shivpuri_loop": {"pos": Vector2(196.0, 1230.0), "y": 0.0, "label": "Shivpuri / R-Block Loop", "kind": "loop", "radius": 28.0, "future_anchor": "GandhiMaidan"},

	# --- Atal Path Parallel Service Road Nodes (West & East sides) ---
	"svc_w_1": {"pos": Vector2(36.0, 485.0), "y": 0.0, "label": "Atal Service Rd W", "kind": "bend"},
	"svc_w_2": {"pos": Vector2(66.0, 655.0), "y": 0.0, "label": "Durga Chowk Underpass W", "kind": "bend"},
	"svc_w_3": {"pos": Vector2(96.0, 820.0), "y": 0.0, "label": "Indrapuri Service W", "kind": "bend"},
	"svc_w_4": {"pos": Vector2(136.0, 1030.0), "y": 0.0, "label": "AN College Service W", "kind": "bend"},

	"svc_e_1": {"pos": Vector2(80.0, 475.0), "y": 0.0, "label": "Atal Service Rd E", "kind": "bend"},
	"svc_e_2": {"pos": Vector2(110.0, 645.0), "y": 0.0, "label": "Durga Chowk Underpass E", "kind": "bend"},
	"svc_e_3": {"pos": Vector2(140.0, 810.0), "y": 0.0, "label": "Rajesh Kumar Path", "kind": "bend"},
	"svc_e_4": {"pos": Vector2(180.0, 1020.0), "y": 0.0, "label": "Boring Rd Service E", "kind": "bend"},
}

const EDGES: Array[Dictionary] = [
	# --- JP Setu (Digha Bridge Road + Rail Steel Through-Truss) ---
	{"from": "digha_rotary", "to": "jp_setu_ramp", "name": "JP Setu Approach", "width": 16.0, "tier": TIER_BRIDGE, "divided": true},
	{"from": "jp_setu_ramp", "to": "jp_setu_span1", "name": "JP Setu (Digha Bridge)", "width": 16.0, "tier": TIER_BRIDGE, "divided": true},
	{"from": "jp_setu_span1", "to": "jp_setu_span2", "name": "JP Setu (Digha Bridge)", "width": 16.0, "tier": TIER_BRIDGE, "divided": true},
	{"from": "jp_setu_span2", "to": "jp_setu_north_loop", "name": "JP Setu (Digha Bridge)", "width": 16.0, "tier": TIER_BRIDGE, "divided": true},

	# --- West JP Ganga Path (passes underneath JP Setu viaduct) ---
	{"from": "digha_rotary", "to": "digha_west_underpass", "name": "JP Ganga Path W", "width": 18.0, "tier": TIER_EXPRESSWAY, "divided": true},
	{"from": "digha_west_underpass", "to": "digha_west_mid", "name": "JP Ganga Path W", "width": 18.0, "tier": TIER_EXPRESSWAY, "divided": true},
	{"from": "digha_west_mid", "to": "digha_west_loop", "name": "JP Ganga Path W", "width": 18.0, "tier": TIER_EXPRESSWAY, "divided": true},

	# --- East JP Ganga Path Embankment Section (5m landscaped median) ---
	{"from": "digha_rotary", "to": "digha_se_entry", "name": "JP Ganga Path (Marine Drive)", "width": 21.0, "tier": TIER_EXPRESSWAY, "divided": true, "has_stalls": true},
	{"from": "digha_se_entry", "to": "kurji_park", "name": "JP Ganga Path (Kurji)", "width": 21.0, "tier": TIER_EXPRESSWAY, "divided": true, "has_stalls": true},
	{"from": "kurji_park", "to": "lct_ghat", "name": "JP Ganga Path (LCT Ghat)", "width": 21.0, "tier": TIER_EXPRESSWAY, "divided": true, "has_stalls": true},
	{"from": "lct_ghat", "to": "bans_ghat", "name": "JP Ganga Path (Bans Ghat)", "width": 21.0, "tier": TIER_EXPRESSWAY, "divided": true},
	{"from": "bans_ghat", "to": "collectorate_gm_link", "name": "JP Ganga Path (Collectorate)", "width": 21.0, "tier": TIER_EXPRESSWAY, "divided": true},

	# --- Collectorate / Gandhi Maidan Future Connector Link ---
	{"from": "collectorate_gm_link", "to": "collectorate_gm_stub", "name": "Bankipur-Gangapath Link Rd", "width": 12.0, "tier": TIER_RAMP, "divided": false},

	# --- Elevated Viaduct Section (1m striped concrete median + teal noise panels) ---
	{"from": "collectorate_gm_link", "to": "viaduct_rise", "name": "AN Sinha / Sabhyata Dwar", "width": 17.6, "tier": TIER_VIADUCT, "divided": true},
	{"from": "viaduct_rise", "to": "pmch_west", "name": "JP Ganga Path Viaduct", "width": 17.6, "tier": TIER_VIADUCT, "divided": true, "noise_panel": true},
	{"from": "pmch_west", "to": "pmch_junction", "name": "PMCH Elevated Viaduct", "width": 18.4, "tier": TIER_VIADUCT, "divided": true, "noise_panel": true},
	{"from": "pmch_junction", "to": "pmch_campus_spur", "name": "PMCH T-Spur Ramp", "width": 10.2, "tier": TIER_RAMP, "divided": false},
	{"from": "pmch_junction", "to": "krishna_ghat", "name": "JP Ganga Path (Krishna Ghat)", "width": 17.6, "tier": TIER_VIADUCT, "divided": true, "noise_panel": true},
	{"from": "krishna_ghat", "to": "nit_ghat_loop", "name": "JP Ganga Path (NIT Ghat)", "width": 17.6, "tier": TIER_VIADUCT, "divided": true},

	# --- Free-Flow Curved Slip Lane Bypass (Atal Path -> Eastbound JP Ganga Path) ---
	{"from": "atal_digha_exit", "to": "digha_se_entry", "name": "Digha Bypass Slip Ramp", "width": 8.2, "tier": TIER_RAMP, "divided": false},

	# --- Atal Path Main 4-Lane Expressway ---
	{"from": "digha_rotary", "to": "atal_digha_exit", "name": "Atal Path", "width": 18.0, "tier": TIER_ATAL_MAIN, "divided": true},
	{"from": "atal_digha_exit", "to": "atal_fci", "name": "Atal Path (FCI)", "width": 18.0, "tier": TIER_ATAL_MAIN, "divided": true},
	{"from": "atal_fci", "to": "atal_durga_n", "name": "Atal Path", "width": 18.0, "tier": TIER_ATAL_MAIN, "divided": true},
	{"from": "atal_durga_n", "to": "atal_durga_flyover", "name": "Indrapuri Flyover", "width": 17.2, "tier": TIER_ATAL_FLYOVER, "divided": true},
	{"from": "atal_durga_flyover", "to": "atal_durga_s", "name": "Indrapuri Flyover", "width": 17.2, "tier": TIER_ATAL_FLYOVER, "divided": true},
	{"from": "atal_durga_s", "to": "atal_boring", "name": "Atal Path (Boring Rd)", "width": 18.0, "tier": TIER_ATAL_MAIN, "divided": true},
	{"from": "atal_boring", "to": "atal_shivpuri_loop", "name": "Atal Path (Shivpuri)", "width": 18.0, "tier": TIER_ATAL_MAIN, "divided": true},

	# --- Atal Path Parallel 2-Lane Concrete Service Roads (West & East) ---
	{"from": "atal_durga_n", "to": "svc_w_1", "name": "Slip Ramp W", "width": 7.0, "tier": TIER_RAMP, "divided": false},
	{"from": "svc_w_1", "to": "svc_w_2", "name": "Atal Service Rd W", "width": 7.6, "tier": TIER_SERVICE, "divided": false},
	{"from": "svc_w_2", "to": "svc_w_3", "name": "Atal Service Rd W", "width": 7.6, "tier": TIER_SERVICE, "divided": false},
	{"from": "svc_w_3", "to": "svc_w_4", "name": "AN College Service W", "width": 7.6, "tier": TIER_SERVICE, "divided": false},
	{"from": "svc_w_4", "to": "atal_boring", "name": "Boring Rd Merge W", "width": 7.0, "tier": TIER_RAMP, "divided": false},

	{"from": "atal_durga_n", "to": "svc_e_1", "name": "Slip Ramp E", "width": 7.0, "tier": TIER_RAMP, "divided": false},
	{"from": "svc_e_1", "to": "svc_e_2", "name": "Atal Service Rd E", "width": 7.6, "tier": TIER_SERVICE, "divided": false},
	{"from": "svc_e_2", "to": "svc_e_3", "name": "Rajesh Kumar Path", "width": 7.6, "tier": TIER_SERVICE, "divided": false},
	{"from": "svc_e_3", "to": "svc_e_4", "name": "Boring Rd Service E", "width": 7.6, "tier": TIER_SERVICE, "divided": false},
	{"from": "svc_e_4", "to": "atal_boring", "name": "Boring Rd Merge E", "width": 7.0, "tier": TIER_RAMP, "divided": false},

	# Cross-underpass beneath Durga Chowk Flyover connecting West <-> East service roads
	{"from": "svc_w_2", "to": "svc_e_2", "name": "Durga Chowk Underpass", "width": 8.0, "tier": TIER_SERVICE, "divided": false},
]

const LANDMARK_BOARDS: Array[Dictionary] = [
	{"node": "digha_rotary", "title": "DIGHA ROTARY", "sub": "JP Setu • Atal Path"},
	{"node": "jp_setu_span1", "title": "JP SETU", "sub": "Digha-Sonpur Bridge"},
	{"node": "kurji_park", "title": "J.P. GANGA PATH", "sub": "Kurji • U-Turn"},
	{"node": "lct_ghat", "title": "LCT GHAT", "sub": "Bans Ghat • U-Turn"},
	{"node": "collectorate_gm_link", "title": "COLLECTORATE", "sub": "Gandhi Maidan Link"},
	{"node": "pmch_junction", "title": "P.M.C.H. EXIT", "sub": "U-Turn & T-Spur"},
	{"node": "nit_ghat_loop", "title": "NIT GHAT", "sub": "Gandhi Ghat Loop"},
	{"node": "atal_fci", "title": "ATAL PATH", "sub": "To Boring Rd / R-Block"},
	{"node": "atal_durga_flyover", "title": "INDRAPURI", "sub": "Durga Chowk Flyover"},
	{"node": "atal_boring", "title": "BORING RD", "sub": "A.N. College • VMS"},
]

const UTURN_NODES: Array[String] = ["kurji_park", "lct_ghat", "pmch_junction", "atal_fci", "atal_durga_s", "atal_boring"]


static func get_node_pos(node_id: String) -> Vector2:
	if NODES.has(node_id):
		return NODES[node_id]["pos"] as Vector2
	return Vector2.ZERO


static func get_node_y(node_id: String) -> float:
	if NODES.has(node_id):
		return float(NODES[node_id].get("y", 0.0))
	return 0.0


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
	var adj: Dictionary = {}
	for nid: String in NODES.keys():
		adj[nid] = []
	for e: Dictionary in EDGES:
		var a: String = str(e["from"])
		var b: String = str(e["to"])
		if adj.has(a): adj[a].append(b)
		if adj.has(b): adj[b].append(a)
	return adj


static func is_strongly_connected() -> bool:
	var adj := get_adjacency()
	var visited: Dictionary = {}
	var q: Array[String] = ["digha_rotary"]
	visited["digha_rotary"] = true
	while not q.is_empty():
		var cur: String = q.pop_front()
		for nxt: String in adj.get(cur, []):
			if not visited.has(nxt):
				visited[nxt] = true
				q.append(nxt)
	return visited.size() == NODES.size()


static func get_nearest_edge_info(world_xz: Vector2) -> Dictionary:
	var best_d_sq: float = 1e20
	var best_edge: Dictionary = {}
	var best_cp: Vector2 = world_xz
	for e: Dictionary in EDGES:
		var a := get_node_pos(str(e["from"]))
		var b := get_node_pos(str(e["to"]))
		var ab := b - a
		var t: float = clampf((world_xz - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var cp := a + ab * t
		var d_sq := world_xz.distance_squared_to(cp)
		if d_sq < best_d_sq:
			best_d_sq = d_sq
			best_edge = e
			best_cp = cp
	return {
		"edge": best_edge,
		"street_name": str(best_edge.get("name", "JP Ganga Path")),
		"distance": sqrt(best_d_sq),
		"closest": best_cp,
	}


static func get_nearest_node_id(world_xz: Vector2) -> String:
	var best_id: String = "digha_rotary"
	var best_d_sq: float = 1e20
	for nid: String in NODES.keys():
		var d_sq := world_xz.distance_squared_to(NODES[nid]["pos"] as Vector2)
		if d_sq < best_d_sq:
			best_d_sq = d_sq
			best_id = nid
	return best_id


static func get_spawn_transform(origin: Vector3) -> Transform3D:
	# Spawn on eastbound JP Ganga Path leaving Digha Rotary looking across Kurji & Ganga!
	var a := get_node_pos("digha_se_entry")
	var b := get_node_pos("kurji_park")
	var mid := a.lerp(b, 0.25)
	var dir2 := (b - a).normalized()
	var right2 := Vector2(-dir2.y, dir2.x)
	var p2 := mid + right2 * 5.2 # south (eastbound) carriageway left lane
	var fwd3 := Vector3(dir2.x, 0.0, dir2.y)
	var basis := Basis.looking_at(fwd3, Vector3.UP)
	return Transform3D(basis, origin + Vector3(p2.x, 0.35, p2.y))
