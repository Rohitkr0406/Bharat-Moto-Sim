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
| `assets/models/vehicles/auto_rickshaw.glb`, `e_rickshaw.glb`, `indian_car.glb`, `indian_bus.glb`, `indian_truck.glb`, `parked_scooter.glb`, `moving_scooter_with_rider.glb` | 3D Vehicles | `tools/blender/build_indian_vehicles.py` & `build_living_assets.py` | MIT (Project) | LEGACY — TO REPLACE (upgrade w/ authored CC0/CC-BY glTFs) |
| `assets/models/props/pedestrian.glb`, `ped_kurta.glb`, `ped_saree.glb`, `ped_shirt.glb`, `ped_student.glb` | Characters | `tools/blender/build_hazards_props.py` & `build_living_assets.py` | MIT (Project) | LEGACY — TO REPLACE (target 3–4k LOD0 `Skeleton3D` rigged Indian outfits) |
| `assets/models/props/stray_cow.glb`, `sitting_cow.glb`, `stray_dog.glb`, `pigeon_bird.glb` | Fauna | `tools/blender/build_hazards_props.py` & `build_living_assets.py` | MIT (Project) | LEGACY — TO REPLACE (authored rigged/LOD glTFs) |
| `assets/models/props/neem_tree.glb`, `peepal_tree.glb`, `palm_tree.glb`, `bougainvillea_bush.glb` | Vegetation | `tools/blender/build_living_assets.py` | MIT (Project) | LEGACY — TO REPLACE (sphere-cluster blockouts; replace w/ alpha-card trees) |
| `assets/models/props/chai_stall.glb`, `vegetable_thela.glb`, `plastic_chairs_table.glb`, `shopfront_gali.glb`, `bunting_festoon.glb`, `flex_board_coaching.glb`, `street_light_modern.glb`, `wooden_ganga_boat.glb` | Street Props | `tools/blender/build_hazards_props.py` & `build_living_assets.py` | MIT (Project) | LEGACY — TO REPLACE (authored PBR glTF props + Poly Haven CC0) |
| `assets/models/props/rto_arch.glb`, `rto_cone.glb`, `rto_sensor_pole.glb`, `traffic_signal.glb`, `highway_barricade.glb`, `highway_sign.glb`, `speed_breaker.glb`, `pothole_patch.glb` | Track / Road Props | `tools/blender/build_hazards_props.py` | MIT (Project) | LEGACY — UPGRADE in Phases 1–4 |
| `assets/textures/asphalt_road.png`, `gali_cobble_dust.png`, `pbr/*.png` (19 files) | PBR Textures | `tools/textures/generate_*.py` (Procedural Python) | MIT (Project) | LEGACY — TO REPLACE with ambientCG / Poly Haven CC0 PBR maps |
| `assets/textures/cards/*.png`, `icons/*.png`, `cluster_dial.png`, `highway_nh_sign.png`, `rto_figure8_sign.png` | UI / Signage | `tools/textures/generate_card_art.py`, `generate_ui_icons.py` | MIT (Project) | KEEP (refresh signboards w/ invented shop names in Phase 1) |
| `assets/audio/*.wav` (17 files) | Audio / SFX | `tools/audio/generate_sfx.py`, `generate_ambient_city.py` | MIT (Project) | KEEP bike SFX; augment street ambiance w/ CC0 positional emitters in Phase 1 |
| `assets/fonts/ChakraPetch-SemiBold.ttf` | UI Font | Google Fonts (Chakra Petch) | OFL 1.1 | KEEP |
| `assets/shaders/ganga_water.gdshader` | Shaders | Project | MIT (Project) | KEEP / REFINE (add shoreline foam & splat road shader) |

---

## 2. Verified External Assets (Phase 1 Step 1A — Verified at Download Time)

All 5 ambientCG source packs below were downloaded directly (`HTTP 200`), inspected for `Color`, `NormalGL`, `Roughness`, `AmbientOcclusion`, and `Metalness` PNGs, and verified as **CC0 1.0 Universal** on their asset pages on **2026-12-23**. They are composited via [`tools/textures/build_patna_trim_sheet.py`](tools/textures/build_patna_trim_sheet.py) into the single shared 2048×2048 modular trim-sheet atlas (with monsoon rain streaks, capillary dampness, moss splash, patched plaster revealing brick, rust drips, and bottom mud splash baked in).

| Asset Name | Path in Repo | Source URL (Verified HTTP 200) | Author | Licence | Resolution / Tris | Date Verified |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| Plaster 001 (1K-PNG) | Composited into `assets/textures/modular/patna_trim_{albedo,normal,orm}.png` (Band 0 & flaking mix) | https://ambientcg.com/view?id=Plaster001 · https://ambientcg.com/get?file=Plaster001_1K-PNG.zip | ambientCG (Lennart Demes) | CC0 1.0 Universal | 1024×1024 source → 2048×2048 atlas (16.6 MB zip) | 2026-12-23 |
| Painted Plaster 001 (1K-PNG) | Composited into `assets/textures/modular/patna_trim_{albedo,normal,orm}.png` (Band 1 upper wall, desaturated & tinted dusty ochre/cream) | https://ambientcg.com/view?id=PaintedPlaster001 · https://ambientcg.com/get?file=PaintedPlaster001_1K-PNG.zip | ambientCG (Lennart Demes) | CC0 1.0 Universal | 1024×1024 source → 2048×2048 atlas (16.0 MB zip) | 2026-12-23 |
| Bricks 059 (1K-PNG) | Composited into `assets/textures/modular/patna_trim_{albedo,normal,orm}.png` (Band 2 brick + Band 0 exposed brick peel) | https://ambientcg.com/view?id=Bricks059 · https://ambientcg.com/get?file=Bricks059_1K-PNG.zip | ambientCG (Lennart Demes) | CC0 1.0 Universal | 1024×1024 source → 2048×2048 atlas (17.1 MB zip) | 2026-12-23 |
| Corrugated Steel 005 (1K-PNG) | Composited into `assets/textures/modular/patna_trim_{albedo,normal,orm}.png` (Band 3 horizontal rolling shutter + Band 5 teal tin awning) | https://ambientcg.com/view?id=CorrugatedSteel005 · https://ambientcg.com/get?file=CorrugatedSteel005_1K-PNG.zip | ambientCG (Lennart Demes) | CC0 1.0 Universal | 1024×1024 source → 2048×2048 atlas (14.2 MB zip) | 2026-12-23 |
| Concrete 034 (1K-PNG) | Composited into `assets/textures/modular/patna_trim_{albedo,normal,orm}.png` (Band 4 cornices, chhajja, coping, steps, pipes) | https://ambientcg.com/view?id=Concrete034 · https://ambientcg.com/get?file=Concrete034_1K-PNG.zip | ambientCG (Lennart Demes) | CC0 1.0 Universal | 1024×1024 source → 2048×2048 atlas (8.1 MB zip) | 2026-12-23 |
| Procedural Utility Swatches + Glass/Signboard Atlas | `assets/textures/modular/patna_trim_{albedo,normal,orm}.png` (Band 5: iron, HDPE tank, wood) & `patna_glass_sign{,_emit}.png` + `hindi_signs{,_emit}_raw.png` | Project (`tools/textures/build_patna_trim_sheet.py` + `tools/textures/render_hindi_signs.gd` via Godot 4.8 HarfBuzz + Windows `Nirmala.ttc`, invented names: वर्मा किराना, शर्मा हार्डवेयर & पेंट्स, कदमकुआँ मेडिकल, गुप्ता स्टेशनर्स) | Project (Bharat Moto Sim) | MIT (Project) | 2048×2048 trim + 1024×512 glass/sign (revised non-woody patchy grime + LED strip) | 2026-12-23 |
| Patna Modular Building Kit (10 modules × 3 LODs, UV2 unwrapped) | `assets/models/modular/patna_{shopfront_a,shopfront_open_a,shopfront_open_b,shopfront_closed_b,upper_balcony_a,upper_window_a,upper_arch_a,rooftop_tank_a,rooftop_flat_b,rooftop_terrace_c}{,_lod1,_lod2}.glb` | Project (`tools/blender/build_patna_modules_sample.py` + `build_patna_modules_full.py`, Blender 5.3.1, lean GLBs, UV2 `smart_project`) | Project (Bharat Moto Sim) | MIT (Project) | 10 modules × 3 LODs (464–2,544 tris LOD0), max 2 mats | 2026-12-23 |
| Wooden Crate 01 (1K glTF) | `assets/models/polyhaven/wooden_crate_01/` | https://polyhaven.com/a/wooden_crate_01 | James Ray Cock | CC0 1.0 | 1K glTF PBR | 2026-12-23 |
| Trashbag (1K glTF) | `assets/models/polyhaven/trashbag/` | https://polyhaven.com/a/trashbag | Benny Weimer | CC0 1.0 | 1K glTF PBR | 2026-12-23 |
| Concrete Road Barrier (1K glTF) | `assets/models/polyhaven/concrete_road_barrier/` | https://polyhaven.com/a/concrete_road_barrier | Amal Kumar | CC0 1.0 | 1K glTF PBR | 2026-12-23 |
| Cardboard Box 01 (1K glTF) | `assets/models/polyhaven/cardboard_box_01/` | https://polyhaven.com/a/cardboard_box_01 | Rahul Chaudhary | CC0 1.0 | 1K glTF PBR | 2026-12-23 |
| Compost Bags (1K glTF) | `assets/models/polyhaven/compost_bags/` | https://polyhaven.com/a/compost_bags | James Ray Cock | CC0 1.0 | 1K glTF PBR | 2026-12-23 |
| Plastic Crate 01 (1K glTF) | `assets/models/polyhaven/plastic_crate_01/` | https://polyhaven.com/a/plastic_crate_01 | PierreB3D | CC0 1.0 | 1K glTF PBR | 2026-12-23 |
| Painted Wooden Chair 01 (1K glTF) | `assets/models/polyhaven/painted_wooden_chair_01/` | https://polyhaven.com/a/painted_wooden_chair_01 | Kuutti Siitonen | CC0 1.0 | 1K glTF PBR | 2026-12-23 |
| Kloofendal 48d Partly Cloudy Pure Sky (1K HDR) | `assets/textures/hdri/kloofendal_48d_puresky_1k.hdr` | https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky · https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/1k/kloofendal_48d_partly_cloudy_puresky_1k.hdr | Poly Haven (Jarod Guest / Greg Zaal) | CC0 1.0 | 1K HDR (1.4 MB) | 2026-12-23 |
| Rigged Indian Pedestrians (`kurta`, `saree`, `shirt`, `student`) | `assets/models/characters/ped_{kurta,saree,shirt,student}_rigged.glb` | Project (`tools/blender/build_rigged_indian_peds.py`, Blender 5.3.1, 15-bone `Skeleton3D` + `Idle`/`Walk`/`Talk` actions) | Project (Bharat Moto Sim) | MIT (Project) | 3,392 / 3,548 / 3,156 / 3,372 tris LOD0 (~135 KB each) | 2026-12-23 |
| Hero Street Decals (`paan`, `oil`, `puddle`) | `assets/textures/decals/{paan_stain,oil_patch,puddle_grime}.png` | Project (procedural Python, `<= 6` live decals per chunk mesh) | Project (Bharat Moto Sim) | MIT (Project) | 256×256 RGBA | 2026-12-23 |

---

## 3. Failed / Login-Gated / Missing Assets Log
*(Any candidate URL that fails verification or requires manual browser download will be tracked here.)*
- **Poly Haven `barrel_02`**: API returned HTTP `404 Not Found` on 2026-12-23 (replaced by verified `compost_bags`, `plastic_crate_01`, and `painted_wooden_chair_01`).
- **Sketchfab Indian vehicles/props/animals**: Requires logged-in browser download + per-model licence check before adding.
- **Patna close-up reference photos / decal textures**: Optional user-supplied photography (never Google Street View).

## Android export and authoring inputs

The Daldali bake uses Poly Haven source glTFs, mobile GLBs and rigged character models. The packed scene contains the geometry and still references the Poly Haven textures. Keep those inputs for rebuilding the scene. Export the packed result and its textures. The raw Hindi sign renders feed the trim sheet generator. The fleet catalog loads cycle rickshaws from the three LODs in `vehicles/fleet/`.
