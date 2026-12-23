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

const NODES: Dictionary = {
	# --- North / Gandhi Maidan Sweeping Curve ---
	"jp_golambar": {"pos": Vector2(-420.0, -245.0), "label": "JP Golambar", "kind": "roundabout", "radius": 22.0},
	"sgm_1": {"pos": Vector2(-285.0, -206.0), "label": "S Gandhi Maidan Rd", "kind": "bend"},
	"sgm_2": {"pos": Vector2(-148.0, -172.0), "label": "Subhash Park N", "kind": "t_junc"},
	"sgm_3": {"pos": Vector2(-42.0, -176.0), "label": "E Gandhi Maidan Entry", "kind": "bend"},
	"egm_north": {"pos": Vector2(18.0, -240.0), "label": "E Gandhi Maidan Rd", "kind": "t_junc"},
	"egm_bakarganj": {"pos": Vector2(56.0, -270.0), "label": "Bakarganj Mor", "kind": "t_junc"},
	"bak_bajaja": {"pos": Vector2(150.0, -244.0), "label": "Bakarganj Market", "kind": "t_junc"},
	"bak_thakurbari": {"pos": Vector2(236.0, -222.0), "label": "Thakurbari Mor", "kind": "t_junc"},
	"bak_rajendra_ne": {"pos": Vector2(342.0, -200.0), "label": "Birla Mandir / Bari Path", "kind": "t_junc"},
	"bak_east": {"pos": Vector2(432.0, -190.0), "label": "Dariyapur Gola N", "kind": "t_junc"},

	# --- West Arterial (Exhibition Rd / Fraser Rd) ---
	"ex_north": {"pos": Vector2(-342.0, -222.0), "label": "Exhibition Rd N", "kind": "t_junc"},
	"ex_ambedkar": {"pos": Vector2(-374.0, -112.0), "label": "Ambedkar Link Jn", "kind": "t_junc"},
	"ex_kabari": {"pos": Vector2(-404.0, -22.0), "label": "Kabari Gali Mor", "kind": "t_junc"},
	"ex_mid": {"pos": Vector2(-432.0, 92.0), "label": "Exhibition Rd Mid", "kind": "bend"},
	"ex_south": {"pos": Vector2(-458.0, 212.0), "label": "Exhibition Rd Chouraha", "kind": "roundabout", "radius": 18.0},

	# --- West Inner Colony & Gali 1 / 2 / 3 Pocket ---
	"shanti_n": {"pos": Vector2(-248.0, -106.0), "label": "Shanti Vihar N", "kind": "t_junc"},
	"shanti_s": {"pos": Vector2(-266.0, 4.0), "label": "Shanti Vihar S", "kind": "t_junc"},
	"subhash_w": {"pos": Vector2(-128.0, -108.0), "label": "Subhash Park W", "kind": "t_junc"},
	"gali3_w": {"pos": Vector2(-212.0, -2.0), "label": "Gali Number 3 W", "kind": "t_junc"},
	"gali3_mid": {"pos": Vector2(-116.0, -4.0), "label": "Gali No 3 / 1 Jn", "kind": "chauraha"},
	"gali1_s": {"pos": Vector2(-132.0, 118.0), "label": "Gali No 1 / Pahli", "kind": "t_junc"},
	"lane2_n": {"pos": Vector2(-68.0, -2.0), "label": "Lane No 2 N", "kind": "t_junc"},
	"lane2_s": {"pos": Vector2(-84.0, 126.0), "label": "Lane No 2 / Pahli", "kind": "t_junc"},

	# --- Hero Daldali Rd Spine (North -> South) ---
	"daldali_n": {"pos": Vector2(34.0, -172.0), "label": "Daldali Rd N", "kind": "bend"},
	"daldali_park": {"pos": Vector2(18.0, -96.0), "label": "Daldali × Park Rd", "kind": "t_junc"},
	"daldali_kabiraj": {"pos": Vector2(6.0, -52.0), "label": "Daldali × Kabiraj Rd", "kind": "t_junc"},
	"daldali_janak": {"pos": Vector2(-2.0, 0.0), "label": "Daldali Rd Center", "kind": "chauraha"},
	"daldali_loha": {"pos": Vector2(-26.0, 108.0), "label": "Daldali × Loha Singh", "kind": "t_junc"},
	"daldali_pahli": {"pos": Vector2(-32.0, 128.0), "label": "Daldali × Pahli Gali", "kind": "t_junc"},

	# --- Kadamkuan Inner Spiderweb (Park, Kabiraj, Janak, Samaddar, Chudi) ---
	"park_mid": {"pos": Vector2(114.0, -88.0), "label": "Samaddar Park N", "kind": "bend"},
	"thakurbari_park": {"pos": Vector2(206.0, -78.0), "label": "Thakurbari × Park Rd", "kind": "chauraha"},
	"kabiraj_mid": {"pos": Vector2(102.0, -44.0), "label": "Samaddar Park S", "kind": "bend"},
	"thakurbari_kabiraj": {"pos": Vector2(194.0, -34.0), "label": "Thakurbari × Kabiraj", "kind": "t_junc"},
	"janak_mid": {"pos": Vector2(92.0, 14.0), "label": "Janak Kishore Mid", "kind": "bend"},
	"rajendra_janak": {"pos": Vector2(176.0, 28.0), "label": "Rajendra × RK Ave", "kind": "chauraha"},
	"chudi_gali_n": {"pos": Vector2(218.0, 32.0), "label": "Chudi Gali S", "kind": "t_junc"},
	"chudi_gali_mid": {"pos": Vector2(226.0, -28.0), "label": "Chudi Market", "kind": "bend"},
	"rajendra_mid_ne": {"pos": Vector2(262.0, -108.0), "label": "Rajendra Path NE", "kind": "bend"},

	# --- South Spine (Pirmohani Chowk, Kadamkuan Chauraha, Rajendra Path S) ---
	"pirmohani_chowk": {"pos": Vector2(-52.0, 206.0), "label": "Pirmohani Chowk", "kind": "chauraha"},
	"rajendra_s": {"pos": Vector2(36.0, 188.0), "label": "Rajendra Path S", "kind": "t_junc"},
	"kadamkuan_chauraha": {"pos": Vector2(122.0, 128.0), "label": "Kadamkuan Chauraha", "kind": "chauraha"},
	"shahi_s": {"pos": Vector2(-180.0, 224.0), "label": "Shahi Qabrastan S", "kind": "t_junc"},

	# --- East Spine (RK Ave / Nala Marg, Congress Maidan Rd, Dariyapur Gola) ---
	"dariyapur_mid": {"pos": Vector2(372.0, -76.0), "label": "Dariyapur Gola Rd", "kind": "bend"},
	"congress_rk": {"pos": Vector2(308.0, 42.0), "label": "Nala Marg × Congress", "kind": "chauraha"},
	"khaderan_mid": {"pos": Vector2(246.0, 82.0), "label": "Khaderan Singh Path", "kind": "bend"},
	"congress_s": {"pos": Vector2(276.0, 148.0), "label": "Congress Maidan S", "kind": "chauraha"},
	"rk_east": {"pos": Vector2(416.0, 52.0), "label": "RK Ave East", "kind": "t_junc"},
	"arya_e": {"pos": Vector2(396.0, 166.0), "label": "Anugrah Narayan E", "kind": "t_junc"},

	# --- Authentic Dead-End / Palta-Gali Turnaround Spurs ---
	"kabari_end": {"pos": Vector2(-316.0, -24.0), "label": "Kabari Gali End", "kind": "dead_end"},
	"bajaja_end": {"pos": Vector2(138.0, -162.0), "label": "Bajaja Gali End", "kind": "dead_end"},
	"chura_gali_end": {"pos": Vector2(-12.0, 266.0), "label": "Chura Gali End", "kind": "dead_end"},
	"lohanipur_end": {"pos": Vector2(54.0, 258.0), "label": "Lohanipur Ln End", "kind": "dead_end"},
	"loha_ln_end": {"pos": Vector2(382.0, 102.0), "label": "Loha Ln End", "kind": "dead_end"},
	"shahi_ln_end": {"pos": Vector2(-248.0, 174.0), "label": "Shahi Colony End", "kind": "dead_end"},
}

const EDGES: Array[Dictionary] = [
	# --- Outer Arterial Loop (Continuous loop: JP Golambar -> S/E Gandhi Maidan -> Bakarganj -> Dariyapur -> RK Ave -> Arya -> Kadamkuan -> Pirmohani -> Exhibition -> JP Golambar) ---
	{"from": "jp_golambar", "to": "ex_north", "name": "S Gandhi Maidan Rd", "width": 12.6, "tier": TIER_ARTERIAL, "divided": true, "has_shops": false},
	{"from": "ex_north", "to": "sgm_1", "name": "S Gandhi Maidan Rd", "width": 12.4, "tier": TIER_ARTERIAL, "divided": true, "has_shops": false},
	{"from": "sgm_1", "to": "sgm_2", "name": "S Gandhi Maidan Rd", "width": 12.0, "tier": TIER_ARTERIAL, "divided": true, "has_shops": false},
	{"from": "sgm_2", "to": "sgm_3", "name": "S Gandhi Maidan Rd", "width": 11.4, "tier": TIER_ARTERIAL, "divided": true, "has_shops": false},
	{"from": "sgm_3", "to": "egm_north", "name": "E Gandhi Maidan Rd", "width": 11.0, "tier": TIER_ARTERIAL, "divided": false, "has_shops": true},
	{"from": "egm_north", "to": "egm_bakarganj", "name": "E Gandhi Maidan Rd", "width": 10.4, "tier": TIER_MARKET, "divided": false, "has_shops": true},
	{"from": "egm_bakarganj", "to": "bak_bajaja", "name": "Bakarganj Rd", "width": 9.2, "tier": TIER_MARKET, "divided": false, "has_shops": true},
	{"from": "bak_bajaja", "to": "bak_thakurbari", "name": "Bakarganj Rd", "width": 9.2, "tier": TIER_MARKET, "divided": false, "has_shops": true},
	{"from": "bak_thakurbari", "to": "bak_rajendra_ne", "name": "Bakarganj Rd", "width": 9.2, "tier": TIER_MARKET, "divided": false, "has_shops": true},
	{"from": "bak_rajendra_ne", "to": "bak_east", "name": "Bari Path", "width": 9.6, "tier": TIER_MARKET, "divided": false, "has_shops": true},

	# Exhibition Rd (West Divided 4-lane corridor)
	{"from": "ex_north", "to": "ex_ambedkar", "name": "Exhibition Rd", "width": 12.8, "tier": TIER_ARTERIAL, "divided": true, "has_shops": true},
	{"from": "ex_ambedkar", "to": "ex_kabari", "name": "Exhibition Rd", "width": 12.8, "tier": TIER_ARTERIAL, "divided": true, "has_shops": true},
	{"from": "ex_kabari", "to": "ex_mid", "name": "Exhibition Rd", "width": 12.8, "tier": TIER_ARTERIAL, "divided": true, "has_shops": true},
	{"from": "ex_mid", "to": "ex_south", "name": "Exhibition Rd", "width": 12.8, "tier": TIER_ARTERIAL, "divided": true, "has_shops": true},

	# South Arterial / Rajendra Path SW
	{"from": "ex_south", "to": "shahi_s", "name": "Rajendra Path W", "width": 10.6, "tier": TIER_ARTERIAL, "divided": false, "has_shops": true},
	{"from": "shahi_s", "to": "pirmohani_chowk", "name": "Rajendra Path", "width": 9.6, "tier": TIER_MARKET, "divided": false, "has_shops": true},
	{"from": "pirmohani_chowk", "to": "rajendra_s", "name": "Rajendra Path", "width": 9.4, "tier": TIER_MARKET, "divided": true, "has_shops": true},
	{"from": "rajendra_s", "to": "kadamkuan_chauraha", "name": "Rajendra Path", "width": 9.4, "tier": TIER_MARKET, "divided": true, "has_shops": true},
	{"from": "kadamkuan_chauraha", "to": "congress_s", "name": "Anugrah Narayan Rd", "width": 8.4, "tier": TIER_MARKET, "divided": false, "has_shops": true},
	{"from": "congress_s", "to": "arya_e", "name": "Anugrah Narayan Rd", "width": 8.4, "tier": TIER_MARKET, "divided": false, "has_shops": true},

	# East Arterial (Dariyapur Gola / Congress Maidan / RK Ave)
	{"from": "bak_east", "to": "dariyapur_mid", "name": "Dariyapur Gola Rd", "width": 8.2, "tier": TIER_MARKET, "divided": false, "has_shops": true},
	{"from": "dariyapur_mid", "to": "congress_rk", "name": "Dariyapur Gola Rd", "width": 8.2, "tier": TIER_MARKET, "divided": false, "has_shops": true},
	{"from": "congress_rk", "to": "congress_s", "name": "Congress Maidan Rd", "width": 8.2, "tier": TIER_MARKET, "divided": false, "has_shops": true},
	{"from": "rk_east", "to": "arya_e", "name": "East Ring Connector", "width": 7.6, "tier": TIER_MARKET, "divided": false, "has_shops": true},
	{"from": "congress_rk", "to": "rk_east", "name": "RK Ave (Nala Marg)", "width": 8.6, "tier": TIER_MARKET, "divided": false, "has_shops": true},

	# Diagonal Rajendra Path (Bakarganj -> Kadamkuan Chauraha)
	{"from": "bak_rajendra_ne", "to": "rajendra_mid_ne", "name": "Rajendra Path", "width": 8.4, "tier": TIER_MARKET, "divided": false, "has_shops": true},
	{"from": "rajendra_mid_ne", "to": "rajendra_janak", "name": "Rajendra Path", "width": 8.4, "tier": TIER_MARKET, "divided": false, "has_shops": true},
	{"from": "rajendra_janak", "to": "kadamkuan_chauraha", "name": "Rajendra Path", "width": 9.4, "tier": TIER_MARKET, "divided": true, "has_shops": true},

	# --- HERO DALDALI RD / दलदली गली SPINE (North -> South, narrow market canyon!) ---
	{"from": "egm_bakarganj", "to": "daldali_n", "name": "Daldali Rd", "width": 4.8, "tier": TIER_GALI, "divided": false, "has_shops": true},
	{"from": "daldali_n", "to": "daldali_park", "name": "Daldali Rd", "width": 4.6, "tier": TIER_GALI, "divided": false, "has_shops": true},
	{"from": "daldali_park", "to": "daldali_kabiraj", "name": "Daldali Rd", "width": 4.4, "tier": TIER_GALI, "divided": false, "has_shops": true},
	{"from": "daldali_kabiraj", "to": "daldali_janak", "name": "Daldali Rd", "width": 4.4, "tier": TIER_GALI, "divided": false, "has_shops": true},
	{"from": "daldali_janak", "to": "daldali_loha", "name": "Daldali Gali", "width": 4.2, "tier": TIER_GALI, "divided": false, "has_shops": true},
	{"from": "daldali_loha", "to": "daldali_pahli", "name": "Daldali Gali", "width": 4.2, "tier": TIER_GALI, "divided": false, "has_shops": true},
	{"from": "daldali_pahli", "to": "pirmohani_chowk", "name": "Daldali Gali", "width": 4.4, "tier": TIER_GALI, "divided": false, "has_shops": true},

	# --- East Kadamkuan Narrow Galis & Loops ---
	{"from": "daldali_park", "to": "park_mid", "name": "Park Rd", "width": 4.6, "tier": TIER_GALI, "divided": false, "has_shops": true},
	{"from": "park_mid", "to": "thakurbari_park", "name": "Park Rd", "width": 4.6, "tier": TIER_GALI, "divided": false, "has_shops": true},
	{"from": "daldali_kabiraj", "to": "kabiraj_mid", "name": "Kabiraj D N Roy Rd", "width": 4.2, "tier": TIER_GALI, "divided": false, "has_shops": true},
	{"from": "kabiraj_mid", "to": "thakurbari_kabiraj", "name": "Kabiraj D N Roy Rd", "width": 4.2, "tier": TIER_GALI, "divided": false, "has_shops": true},
	{"from": "daldali_janak", "to": "janak_mid", "name": "Janak Kishore Rd", "width": 5.0, "tier": TIER_GALI, "divided": false, "has_shops": true},
	{"from": "janak_mid", "to": "rajendra_janak", "name": "Janak Kishore Rd", "width": 5.0, "tier": TIER_GALI, "divided": false, "has_shops": true},
	{"from": "daldali_loha", "to": "kadamkuan_chauraha", "name": "Loha Singh Gali", "width": 4.0, "tier": TIER_TIGHT_GALI, "divided": false, "has_shops": true},

	# Thakurbari Rd + Chudi Gali + RK Ave west
	{"from": "bak_thakurbari", "to": "thakurbari_park", "name": "Thakurbari Rd", "width": 7.6, "tier": TIER_MARKET, "divided": false, "has_shops": true},
	{"from": "thakurbari_park", "to": "thakurbari_kabiraj", "name": "Thakurbari Rd", "width": 7.6, "tier": TIER_MARKET, "divided": false, "has_shops": true},
	{"from": "thakurbari_kabiraj", "to": "rajendra_janak", "name": "Thakurbari Rd", "width": 7.6, "tier": TIER_MARKET, "divided": false, "has_shops": true},
	{"from": "rajendra_janak", "to": "chudi_gali_n", "name": "RK Ave", "width": 8.4, "tier": TIER_MARKET, "divided": false, "has_shops": true},
	{"from": "chudi_gali_n", "to": "congress_rk", "name": "RK Ave (Nala Marg)", "width": 8.6, "tier": TIER_MARKET, "divided": false, "has_shops": true},
	{"from": "chudi_gali_n", "to": "chudi_gali_mid", "name": "Chudi Gali", "width": 3.5, "tier": TIER_TIGHT_GALI, "divided": false, "has_shops": true},
	{"from": "chudi_gali_mid", "to": "thakurbari_park", "name": "Chudi Gali", "width": 3.5, "tier": TIER_TIGHT_GALI, "divided": false, "has_shops": true},
	{"from": "chudi_gali_mid", "to": "rajendra_mid_ne", "name": "Chudi Market Cut", "width": 3.8, "tier": TIER_TIGHT_GALI, "divided": false, "has_shops": true},

	# Khaderan Singh / Justice B N Rai connector
	{"from": "rajendra_janak", "to": "khaderan_mid", "name": "Khaderan Singh Path", "width": 4.4, "tier": TIER_GALI, "divided": false, "has_shops": true},
	{"from": "khaderan_mid", "to": "congress_rk", "name": "Khaderan Singh Path", "width": 4.4, "tier": TIER_GALI, "divided": false, "has_shops": true},
	{"from": "khaderan_mid", "to": "congress_s", "name": "Justice B N Rai Path", "width": 4.2, "tier": TIER_GALI, "divided": false, "has_shops": true},

	# --- West Inner Colony & Gali No. 1 / 2 / 3 / Pahli Gali Loops ---
	{"from": "ex_ambedkar", "to": "shanti_n", "name": "Ambedkar Link Rd", "width": 5.4, "tier": TIER_GALI, "divided": false, "has_shops": false},
	{"from": "shanti_n", "to": "subhash_w", "name": "Subhash Park Link", "width": 4.6, "tier": TIER_GALI, "divided": false, "has_shops": false},
	{"from": "subhash_w", "to": "sgm_2", "name": "Subhash Park Gate", "width": 4.8, "tier": TIER_GALI, "divided": false, "has_shops": false},
	{"from": "subhash_w", "to": "daldali_park", "name": "Park Rd W", "width": 4.4, "tier": TIER_GALI, "divided": false, "has_shops": true},
	{"from": "shanti_n", "to": "shanti_s", "name": "Shanti Vihar Colony Rd", "width": 4.2, "tier": TIER_GALI, "divided": false, "has_shops": false},
	{"from": "shanti_s", "to": "gali3_w", "name": "Gali Number 3", "width": 3.9, "tier": TIER_TIGHT_GALI, "divided": false, "has_shops": true},
	{"from": "gali3_w", "to": "gali3_mid", "name": "Gali Number 3", "width": 3.9, "tier": TIER_TIGHT_GALI, "divided": false, "has_shops": true},
	{"from": "gali3_mid", "to": "lane2_n", "name": "Gali Number 3", "width": 3.9, "tier": TIER_TIGHT_GALI, "divided": false, "has_shops": true},
	{"from": "lane2_n", "to": "daldali_janak", "name": "Gali Number 3", "width": 4.0, "tier": TIER_TIGHT_GALI, "divided": false, "has_shops": true},
	{"from": "gali3_mid", "to": "subhash_w", "name": "Tankeshwar Ln", "width": 3.6, "tier": TIER_TIGHT_GALI, "divided": false, "has_shops": false},
	{"from": "gali3_mid", "to": "gali1_s", "name": "Gali No 1", "width": 3.6, "tier": TIER_TIGHT_GALI, "divided": false, "has_shops": false},
	{"from": "lane2_n", "to": "lane2_s", "name": "Lane No 2", "width": 3.6, "tier": TIER_TIGHT_GALI, "divided": false, "has_shops": false},
	{"from": "gali1_s", "to": "lane2_s", "name": "Pahli Gali", "width": 4.0, "tier": TIER_TIGHT_GALI, "divided": false, "has_shops": true},
	{"from": "lane2_s", "to": "daldali_pahli", "name": "Pahli Gali", "width": 4.0, "tier": TIER_TIGHT_GALI, "divided": false, "has_shops": true},
	{"from": "gali1_s", "to": "shahi_s", "name": "Free Press Ln", "width": 4.0, "tier": TIER_GALI, "divided": false, "has_shops": false},

	# --- Authentic Dead-End / Palta-Gali Spurs (with turnaround pads) ---
	{"from": "ex_kabari", "to": "kabari_end", "name": "Kabari Gali", "width": 3.8, "tier": TIER_TIGHT_GALI, "divided": false, "has_shops": true, "dead_end": true},
	{"from": "bak_bajaja", "to": "bajaja_end", "name": "Bajaja Gali", "width": 3.6, "tier": TIER_TIGHT_GALI, "divided": false, "has_shops": true, "dead_end": true},
	{"from": "pirmohani_chowk", "to": "chura_gali_end", "name": "Chura Gali", "width": 3.6, "tier": TIER_TIGHT_GALI, "divided": false, "has_shops": true, "dead_end": true},
	{"from": "rajendra_s", "to": "lohanipur_end", "name": "Lohanipur Rd", "width": 4.2, "tier": TIER_GALI, "divided": false, "has_shops": true, "dead_end": true},
	{"from": "rk_east", "to": "loha_ln_end", "name": "Loha Ln", "width": 3.8, "tier": TIER_TIGHT_GALI, "divided": false, "has_shops": true, "dead_end": true},
	{"from": "shahi_s", "to": "shahi_ln_end", "name": "Shahi Colony Ln", "width": 3.8, "tier": TIER_TIGHT_GALI, "divided": false, "has_shops": false, "dead_end": true},
]

const PARKS: Array[Dictionary] = [
	# Satellite-exact green pockets around Kadamkuan / Daldali (verified on Oct 2025 Street View + Satellite)
	{"name": "Subhash Park", "center": Vector2(-78.0, -144.0), "size": Vector2(72.0, 44.0), "trees": 22},
	{"name": "Samaddar Park", "center": Vector2(106.0, -68.0), "size": Vector2(46.0, 28.0), "trees": 14},
	{"name": "Shahi Qabrastan", "center": Vector2(-194.0, 174.0), "size": Vector2(56.0, 38.0), "trees": 18},
	{"name": "Ayurvedic Campus", "center": Vector2(158.0, 212.0), "size": Vector2(54.0, 34.0), "trees": 12},
	{"name": "Gandhi Maidan Lawn", "center": Vector2(-160.0, -238.0), "size": Vector2(210.0, 62.0), "trees": 30},
]

const LANDMARK_BOARDS: Array[Dictionary] = [
	{"node": "daldali_janak", "title": "DALDALI RD", "sub": "Kadamkuan"},
	{"node": "daldali_park", "title": "PARK RD", "sub": "Daldali Jn"},
	{"node": "kadamkuan_chauraha", "title": "KADAMKUAN", "sub": "Chauraha"},
	{"node": "pirmohani_chowk", "title": "PIRMOHANI", "sub": "Chowk"},
	{"node": "thakurbari_park", "title": "THAKURBARI", "sub": "Chudi Market"},
	{"node": "rajendra_janak", "title": "RAJENDRA PATH", "sub": "RK Avenue"},
	{"node": "jp_golambar", "title": "JP GOLAMBAR", "sub": "Gandhi Maidan"},
	{"node": "ex_south", "title": "EXHIBITION RD", "sub": "Chouraha"},
]


static func get_node_pos(node_id: String) -> Vector2:
	if NODES.has(node_id):
		return NODES[node_id]["pos"] as Vector2
	return Vector2.ZERO


static func get_adjacency() -> Dictionary:
	var adj: Dictionary = {}
	for nid: String in NODES.keys():
		adj[nid] = []
	for e: Dictionary in EDGES:
		var a: String = str(e["from"])
		var b: String = str(e["to"])
		if adj.has(a):
			adj[a].append(b)
		if adj.has(b):
			adj[b].append(a)
	return adj


static func get_edge_between(a: String, b: String) -> Dictionary:
	for e: Dictionary in EDGES:
		if (e["from"] == a and e["to"] == b) or (e["from"] == b and e["to"] == a):
			return e
	return {}


static func get_core_nodes() -> Array[String]:
	var core: Array[String] = []
	for nid: String in NODES.keys():
		if str(NODES[nid].get("kind", "")) != "dead_end":
			core.append(nid)
	return core


static func is_strongly_connected_core() -> bool:
	var core := get_core_nodes()
	if core.is_empty():
		return false
	var adj := get_adjacency()
	var visited: Dictionary = {}
	var queue: Array[String] = ["daldali_janak"]
	visited["daldali_janak"] = true
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		for nxt: String in adj.get(cur, []):
			if str(NODES[nxt].get("kind", "")) == "dead_end":
				continue
			if not visited.has(nxt):
				visited[nxt] = true
				queue.append(nxt)
	for nid: String in core:
		if not visited.has(nid):
			return false
	return true


static func get_nearest_edge_info(world_xz: Vector2) -> Dictionary:
	var best_dist_sq: float = 1e20
	var best_edge: Dictionary = {}
	var best_closest: Vector2 = world_xz
	for e: Dictionary in EDGES:
		var a := get_node_pos(str(e["from"]))
		var b := get_node_pos(str(e["to"]))
		var ab := b - a
		var ab_len_sq := ab.length_squared()
		var t: float = clampf((world_xz - a).dot(ab) / maxf(ab_len_sq, 0.001), 0.0, 1.0)
		var cp := a + ab * t
		var d_sq := world_xz.distance_squared_to(cp)
		if d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best_edge = e
			best_closest = cp
	return {
		"edge": best_edge,
		"street_name": str(best_edge.get("name", "Patna Gali")),
		"distance": sqrt(best_dist_sq),
		"closest": best_closest,
	}


static func get_nearest_node_id(world_xz: Vector2) -> String:
	var best_id: String = "daldali_janak"
	var best_d_sq: float = 1e20
	for nid: String in NODES.keys():
		var d_sq := world_xz.distance_squared_to(NODES[nid]["pos"] as Vector2)
		if d_sq < best_d_sq:
			best_d_sq = d_sq
			best_id = nid
	return best_id


static func get_spawn_transform(origin: Vector3, node_from: String = "daldali_park", node_to: String = "daldali_kabiraj") -> Transform3D:
	var a := get_node_pos(node_from)
	var b := get_node_pos(node_to)
	var mid := a.lerp(b, 0.35)
	var dir2 := (b - a).normalized()
	var fwd3 := Vector3(dir2.x, 0.0, dir2.y)
	# Godot forward is -Z; spawn dead-center on real Daldali Rd segment facing straight down the gali
	var basis := Basis.looking_at(fwd3, Vector3.UP)
	return Transform3D(basis, origin + Vector3(mid.x, 0.35, mid.y))
