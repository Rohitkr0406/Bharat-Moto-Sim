# ASSETS.md — Bharat Moto Sim Asset & Licence Registry

> Every external asset added during the visual overhaul **must** be logged here with its exact source URL, author/creator, licence (`CC0`, `CC-BY`, `ODbL`, or `Own Work`), download date, and resolution. **No Google Maps / Street View geometry or textures are permitted.**

## Status Legend
- `LEGACY — TO REPLACE`: Pre-Phase-0 procedural script or primitive blockout (slated for replacement with authored PBR glTF / CC0 maps).
- `KEEP (OK)`: UI fonts, icons, audio, or approved motorcycle assets.
- `VERIFIED CC0 / CC-BY / ODbL`: Downloaded & licence-checked external asset.

---

## 1. Currently Shipped Legacy Assets (Phase 0 Baseline Audit)

| Path | Type | Source / Author | Licence | Status |
| :--- | :--- | :--- | :--- | :--- |
| `assets/models/commuter_bike.glb` | 3D Model | `tools/blender/build_commuter_bike.py` (Project) | MIT (Project) | KEEP (Bike approved — untouched) |
| `assets/models/vehicles/auto_rickshaw.glb`, `e_rickshaw.glb`, `cycle_rickshaw.glb`, `indian_car.glb`, `indian_bus.glb`, `indian_truck.glb`, `parked_scooter.glb`, `moving_scooter_with_rider.glb` | 3D Vehicles | `tools/blender/build_indian_vehicles.py` & `build_living_assets.py` | MIT (Project) | LEGACY — TO REPLACE (upgrade w/ authored CC0/CC-BY glTFs) |
| `assets/models/props/pedestrian.glb`, `ped_kurta.glb`, `ped_saree.glb`, `ped_shirt.glb`, `ped_student.glb` | Characters | `tools/blender/build_hazards_props.py` & `build_living_assets.py` | MIT (Project) | LEGACY — TO REPLACE (target 3–4k LOD0 `Skeleton3D` rigged Indian outfits) |
| `assets/models/props/stray_cow.glb`, `sitting_cow.glb`, `stray_dog.glb`, `pigeon_bird.glb` | Fauna | `tools/blender/build_hazards_props.py` & `build_living_assets.py` | MIT (Project) | LEGACY — TO REPLACE (authored rigged/LOD glTFs) |
| `assets/models/props/neem_tree.glb`, `peepal_tree.glb`, `palm_tree.glb`, `bougainvillea_bush.glb` | Vegetation | `tools/blender/build_living_assets.py` | MIT (Project) | LEGACY — TO REPLACE (sphere-cluster blockouts; replace w/ alpha-card trees) |
| `assets/models/props/chai_stall.glb`, `vegetable_thela.glb`, `plastic_chairs_table.glb`, `shopfront_gali.glb`, `bunting_festoon.glb`, `flex_board_coaching.glb`, `street_light_modern.glb`, `wooden_ganga_boat.glb` | Street Props | `tools/blender/build_hazards_props.py` & `build_living_assets.py` | MIT (Project) | LEGACY — TO REPLACE (authored PBR glTF props + Poly Haven CC0) |
| `assets/models/props/rto_arch.glb`, `rto_cone.glb`, `rto_sensor_pole.glb`, `traffic_signal.glb`, `highway_barricade.glb`, `highway_sign.glb`, `speed_breaker.glb`, `pothole_patch.glb` | Track / Road Props | `tools/blender/build_hazards_props.py` | MIT (Project) | LEGACY — UPGRADE in Phases 1–4 |
| `assets/textures/asphalt_road.png`, `gali_cobble_dust.png`, `pbr/*.png` (19 files) | PBR Textures | `tools/textures/generate_*.py` (Procedural Python) | MIT (Project) | LEGACY — TO REPLACE with ambientCG / Poly Haven CC0 PBR maps |
| `assets/textures/cards/*.png`, `icons/*.png`, `cluster_dial.png`, `highway_nh_sign.png`, `rto_figure8_sign.png` | UI / Signage | `tools/textures/generate_card_art.py`, `generate_ui_icons.py` | MIT (Project) | KEEP (refresh signboards w/ invented shop names in Phase 1) |
| `assets/audio/*.wav` (17 files) | Audio / SFX | `tools/audio/generate_sfx.py`, `generate_ambient_city.py` | MIT (Project) | KEEP bike SFX; augment street ambiance w/ CC0 positional emitters in Phase 1 |
| `assets/fonts/ChakraPetch-{Bold,Medium,SemiBold}.ttf` | UI Font | Google Fonts (Chakra Petch) | OFL 1.1 | KEEP |
| `assets/shaders/ganga_water.gdshader`, `foliage_sway.gdshader` | Shaders | Project | MIT (Project) | KEEP / REFINE (add shoreline foam & splat road shader) |

---

## 2. Verified External Assets (To Be Populated at Download Time — Phase 1+)

| Asset Name | Path in Repo | Source URL (Verified HTTP 200) | Author | Licence | Resolution / Tris | Date Verified |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| *(Pending Phase 1 download approval)* | — | — | — | — | — | — |

---

## 3. Failed / Login-Gated / Missing Assets Log
*(Any candidate URL that fails verification or requires manual browser download will be tracked here.)*
- **Sketchfab Indian vehicles/props/animals**: Requires logged-in browser download + per-model licence check before adding.
- **Patna close-up reference photos / decal textures**: Optional user-supplied photography (never Google Street View).
