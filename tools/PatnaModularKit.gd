class_name PatnaModularKit
extends RefCounted

## Shared loader, variant cache & chunked MultiMesh batcher for the 10-module
## x 3-LOD Blender Patna building kit (UV2, <=2 shared VRAM-compressed materials).
## Used across the ENTIRE Patna / Daldali road graph so every gali, chauraha,
## and arterial street shares the same modular quality as the spawn area.

const MOD_DIR := "res://assets/models/modular/"
const TEX_DIR := "res://assets/textures/modular/"

const SHOP_OPEN_KEYS: Array[String] = ["patna_shopfront_open_a", "patna_shopfront_open_b"]
const SHOP_CLOSED_KEYS: Array[String] = ["patna_shopfront_a", "patna_shopfront_closed_b"]
const NARROW_SHOP_KEYS: Array[String] = ["patna_narrow_shop_a"]
const NARROW_HOUSE_KEYS: Array[String] = ["patna_narrow_house_a"]
const FILLER_KEYS: Array[String] = [
	"patna_filler_wall_gate", "patna_filler_side_gate",
	"patna_filler_stairs_meter", "patna_filler_planter_pump",
]
const UPPER_KEYS: Array[String] = ["patna_upper_balcony_a", "patna_upper_window_a", "patna_upper_arch_a"]
const ROOF_KEYS: Array[String] = ["patna_rooftop_tank_a", "patna_rooftop_flat_b", "patna_rooftop_terrace_c"]

const PLASTER_TINTS: Array[Color] = [
	Color(0.97, 0.94, 0.86), # warm weathered cream
	Color(0.93, 0.78, 0.50), # dusty Patna ochre (non-woody)
	Color(0.86, 0.65, 0.56), # faded terracotta-sandstone
]

# Tight mobile LOD bands so the entire 1km x 0.56km city stays fast & <350k tris
const LOD0_END := 28.0
const LOD1_END := 78.0
const LOD2_END := 190.0
const CHUNK_SZ := 64.0

# Recipe authors and chunk diagnostics share the runtime variant cache.
static var _variant_cache: Dictionary:
	get: return BuildingKit.variants()


static func queue_instance(chunk_batches: Dictionary, pos: Vector3, stem: String, tint_idx: int, sign_idx: int, xf: Transform3D, shutter_idx: int = 0) -> void:
	var ck := Vector2i(int(floor(pos.x / CHUNK_SZ)), int(floor(pos.z / CHUNK_SZ)))
	if not chunk_batches.has(ck):
		chunk_batches[ck] = {}
	var cb: Dictionary = chunk_batches[ck]
	var bk := "%s|%d|%d" % [stem, tint_idx, sign_idx]
	if not cb.has(bk):
		var arr: Array[Transform3D] = []
		var shs: Array[int] = []
		cb[bk] = {"xfs": arr, "shutters": shs}
	var entry: Dictionary = cb[bk]
	(entry["xfs"] as Array[Transform3D]).append(xf)
	(entry["shutters"] as Array[int]).append(shutter_idx)
