# Morning Report — Overnight Run (`overnight-a` & `overnight-b`)

**Date**: 2026-12-27  
**Environment**: Remote Linux x86_64 VM, Godot `4.8-stable` (headless Dummy renderer), Blender `4.0.2`, Python `3.12` + Pillow `13.0.0` (`raqm` / HarfBuzz enabled).  
**Base commit**: `febcf44` (`main` — in-place restart from TASK A1.2–A1.4, untouched).  
**Branches pushed**:
- `overnight-a` -> `a4364cc` (Item 0, A2, A3, A4, A5, A6)
- `overnight-b` -> `8710fb3` + this report commit (branched from `overnight-a`, adds B1, B2, B5, B6, B3, B4)

**Guardrails kept**:
- `main` NOT pushed. No force push or history rewrite.
- `tools/env_paths.json`, `export_presets.cfg`, and keystores NOT touched.
- No tests weakened or skipped. Every item passed `--import`, `tests/run_tests.gd`, `tests/test_patna_graph.gd`, and `tests/test_marine_drive_graph.gd`.
- Bike handling untouched except A3's permitted `collision_mask = 1 | 2` and `_on_body_entered` re-tune.
- No phone, `adb`, APK build, or Vulkan Mobile GPU available in this VM -> **all phone FPS / GPU / shader-compile / visual screenshot checks are explicitly marked `NOT VERIFIED`**.

---

## Summary Table

| Item | Branch | Commit | Code / Headless Status | Phone / Visual Status |
|------|--------|--------|------------------------|-----------------------|
| 0. Debug `PERF` logger & `BENCH` button | `overnight-a` | `b2ba013` | DONE (headless PASS) | **NOT VERIFIED** (GPU draw_calls/tris = 0 headless) |
| A2. `TrafficAgent` object pool | `overnight-a` | `c266015` | DONE (headless PASS) | **NOT VERIFIED** (phone FPS / worst-ms) |
| A3. Solidity (layer-2, deco, spacing, walkers) | `overnight-a` | `96ea18b` | DONE (headless PASS) | **NOT VERIFIED** (5-min deadlock soak & phone feel) |
| A4. Keep-left traffic (India) | `overnight-a` | `c4cc3bd` | DONE (`test_keep_left.gd` PASS) | **NOT VERIFIED** (visual roundabout/flow check) |
| A5. Trees on road & detached canopies | `overnight-a` | `fe4f324` | DONE (headless PASS) | **NOT VERIFIED** (GLB tree re-export & screenshots) |
| A6. Upside-down landscape | `overnight-a` | `a4364cc` | DONE (tests PASS) | **NOT VERIFIED** (phone flip & `get_gravity()` sign) |
| B1. Voids & legacy box buildings | `overnight-b` | `486bf95` | DONE (headless PASS) | **NOT VERIFIED** (top-down shots & draw calls) |
| B2. Shop open/closed (80/20, residential) | `overnight-b` | `33624b7` | DONE (headless PASS, slice re-baked) | **NOT VERIFIED** (visual check on phone) |
| B5. Roads & anti-tiling ground | `overnight-b` | `1076ab0` | DONE (`--import` + 3 tests PASS) | **NOT VERIFIED** (Vulkan Mobile compile & 5-road shots) |
| B6. Distance haze (`FOG_MODE_DEPTH`) | `overnight-b` | `00b1c14` | DONE (headless PASS) | **NOT VERIFIED** (long-straight visual check) |
| B3. Shutter variety (8-design atlas + shader) | `overnight-b` | `8112afb` | DONE (headless PASS, slice re-baked) | **NOT VERIFIED** (shader compile & draw-call check) |
| B4. Open-shop interiors (Blender vertex AO) | `overnight-b` | `8710fb3` | DONE (headless PASS, slice re-baked) | **NOT VERIFIED** (day/dusk close-up shots) |

**BLOCKED items**: None (0 / 12).

---

## Per-Item Details & Measured Numbers

### Branch `overnight-a`

#### Item 0 — Debug `PERF` logger & 5-phase `BENCH` button (`b2ba013`)
- **Changed**: `scripts/ui/DebugStatsOverlay.gd`, `scripts/main/Main.gd`.
- **What**: Debug-only 2 s `PERF tick` logger printing `fps`, `worst_ms`, `physics_ms`, `process_ms`, `draw_calls`, `tris`. Added `DebugBenchButton` overlay button and Settings `"Run Perf Bench (5x10s)"` button running `baseline`, `traffic_hazards_off`, `mirrors_off`, `shadows_off`, `render_scale_0.7` (10 s each) then restoring original settings.
- **Measured (headless)**: `verify_bench.gd` PASS (5 phases + restore + `PERF tick`).
- **NOT VERIFIED**: Real phone GPU `draw_calls`, `tris`, and FPS (Dummy renderer prints `0`).

#### TASK A2 — Object pool (`c266015`)
- **Changed**: `scripts/traffic/TrafficDirector.gd`, `scripts/traffic/TrafficAgent.gd`, `scripts/traffic/CityLifeDirector.gd`.
- **What**: Pre-allocated `TrafficAgent` pool during setup (zero runtime `new()` / `instantiate()` / `queue_free()`). 230 m cull distance, 60–200 m out-of-view preferred respawn, clean `unregister_agent` / `register_agent` and `set_pooled_inactive` / `reconfigure_for_pool`. Keeps far-district >400 m sleep from `ad85a08` and in-place restart from `febcf44`.
- **Measured (headless)**: `agents=98->98`, `new=0`, `runtime_allocs=0`, `recycles=48`, `near_active=38`, 3 in-place restarts `1.0–1.2 ms` (`18937->18937` nodes, zero leak).
- **NOT VERIFIED**: Phone average FPS and worst frame time before/after.

#### TASK A3 — Solidity (`96ea18b`)
- **Changed**: `scripts/bike/MotorcycleBody.gd`, `scripts/world/PatnaMapBuilder.gd`, `scripts/traffic/TrafficAgent.gd`, `scripts/traffic/CityLifeDirector.gd`.
- **What**: `MotorcycleBody._ready` sets `collision_mask = 1 | 2` and re-tuned `_on_body_entered` (damped rebound, `v.y = minf(v.y, 0.35)`, no double-bounce/launch). Added single shared `PatnaDecoColliders` `StaticBody3D` (229 shapes added before `add_child`). Added `TrafficAgent` following gap, cross-traffic yield with instance-ID tie-breaker, emergency anti-overlap + anti-deadlock creep after 4.5 s, and `_separate_from_peers()`. Added spawn clearance check (`4.2 m`) and walker-vs-bike step-back + crash/coach event.
- **Measured (headless)**: `pass_throughs=0`, `max_launch_y=0.25`, `mask=3`, `deco_shapes=229`, `close_pairs_lt_1.2m=0` (down from 14), `moved_vehicles=38/38` (15 s sim).
- **NOT VERIFIED**: 5-minute deadlock soak and real-phone collision feel at 5/20/50 km/h.

#### TASK A4 — Keep-left traffic (`c4cc3bd`)
- **Changed**: `scripts/traffic/CityLifeDirector.gd`, `scripts/traffic/TrafficAgent.gd`, `scripts/world/PatnaMapBuilder.gd`, `scripts/world/MarineDriveBuilder.gd`, `scripts/world/CityAndHighwayBuilder.gd`, `tests/test_keep_left.gd` (new repo test).
- **What**: Inverted `lat`/`lx` to keep-left with 4-pt two-way circuits; divided `MarineDrive` edges set `loop_path = false` and recycle at end via pool; mitered averaged-normal left offsets & dual turnaround pairs on Patna/MarineDrive loops; fixed `CityArterial`/`IndianHighway`/cross-streets; kept intentional rare `wrong_side` hazards; clamped normal `TrafficAgent` lateral offsets.
- **Measured (headless, `tests/test_keep_left.gd`, 60 s sim excl. 8 m junctions)**:
  - `DaldaliGali`: **0.73%** wrong-side (15 / 2050) — target `< 2%`
  - `MarineDrive`: **1.57%** wrong-side (18 / 1149) — target `< 2%`
  - `CityArterial`: **0.66%** wrong-side (7 / 1057) — target `< 2%`
- **NOT VERIFIED**: Visual check of roundabouts (clockwise) and traffic flow on phone.

#### TASK A5 — Trees on road (`fe4f324`)
- **Changed**: `scripts/world/PatnaMapBuilder.gd`.
- **What**: Enforced `_min_dist_to_roads > canopy_radius` on all 3 `_append_tree` loops and both roadside & park-cluster GLB tree loops (removed `_inside_any_park` bypass). Extended procedural trunks into canopy (`th + rad * 0.55`) and added 3 angled branches per tree in `PatnaTreeTrunks`.
- **Measured (headless)**: `mm_trees=199`, `mm_trunks_plus_branches=796` (ratio `4.00`), `glb_trees=58` (`viol_lt_3.1m=0`).
- **Caveat / NOT VERIFIED**: Dummy renderer returns identity/zero for `MultiMesh` transform readback, so procedural tree clearance is verified by count/ratio + code review. GLB tree models were not re-exported in Blender; screenshots of each tree type on phone are `NOT VERIFIED`.

#### TASK A6 — Upside-down landscape (`a4364cc`)
- **Changed**: `project.godot`, `scripts/ui/InputController.gd`.
- **What**: Set `window/handheld/orientation=4` (sensor landscape). Added `_last_screen_orientation` tracking and `handle_orientation_change()` rotating `gyro_zero_roll` by `PI` and resetting filter on 180-deg landscape flip.
- **NOT VERIFIED**: Real phone flip and whether Godot 4.8 Android `Input.get_gravity()` already auto-rotates with display orientation. **If tilting right steers left when upside-down, invert/skip the `PI` rotation in `handle_orientation_change`.**

---

### Branch `overnight-b`

#### TASK B1 — Voids & old box buildings (`486bf95`)
- **Changed**: `scripts/world/PatnaModularKit.gd`, `scripts/world/PatnaMapBuilder.gd`.
- **What**: Added `queue_backrow` / `commit_backrow_lod2` (192 m chunks, LOD2-only). Tightened road-end margins (`5.2` / `3.0` / `5.8`), filled non-junction/non-park skipped bays with weathered compound walls + colliders (`PatnaGapWallsMM`), replaced legacy `PatnaBuildingsMM` + `PatnaRoofCapsMM` boxes with LOD2 kit back-row buildings.
- **Measured (headless)**: `legacy_boxes=0`, `backrow_mmis=142` (optimized from 781), `gap_wall_mmis=23`, `col_shapes=2970`, shop road gap **0.3%** (3/1159, down from 7%), non-shop road gap **0.0%** (0/273, down from 10%).
- **NOT VERIFIED**: Top-down screenshots and phone draw-call impact.

#### TASK B2 — Shop open/closed (`33624b7`)
- **Changed**: `scripts/world/PatnaMapBuilder.gd`, `tools/build_daldali_slice.gd`, `scenes/worlds/daldali_slice.scn` (re-baked).
- **What**: Replaced fixed `% 3` pattern with seeded 80% open / 20% closed, max 2 closed in a row per side. Non-shop roads use residential arched/window ground floors (`0` shutters). Saved per-road stats in `patna_shop_stats` meta.
- **Measured (headless)**: `open=1857`, `closed=447` (**80.6%** open), `residential=560` (0 shutters), `max_closed_streak=2`. Re-baked slice: 92 buildings (`73` open [79.3%] before B3/B4 re-bake; `69` open / `23` closed [75.0%] after B3/B4 re-bake with shutter RNG calls).
- **NOT VERIFIED**: Visual check on phone.

#### TASK B5 — Roads & ground (`1076ab0`)
- **Changed**: `assets/shaders/patna_road_splat.gdshader`, `assets/shaders/patna_ground_terrain.gdshader` (new), `scripts/world/PatnaMapBuilder.gd`, `scripts/world/MarineDriveBuilder.gd`.
- **What**: Added procedural asphalt repair patches & hairline cracks to `patna_road_splat.gdshader` (no `Decal` nodes); wired it to `PatnaRoadAsphalt` with normalized `UV.x` (`0..1` via `_add_quad_xz_norm_u`) and `asphalt_hub` variant (`shoulder_width = -0.20`) on `PatnaJunctionHubs`. Widened `_commit_surface_mesh` `mat` param to `Material`. Added dual-scale rotated world-space `patna_ground_terrain.gdshader` to `PatnaTerrainVisual` & `MarineDriveSouthTerrain` to kill striped-plank tiling.
- **NOT VERIFIED**: Vulkan Mobile shader compile, visual variation across 5 roads, and ground look.

#### TASK B6 — Distance haze (`00b1c14`)
- **Changed**: `scripts/world/WorldBuilder.gd`.
- **What**: Switched `apply_shared_environment` to `Environment.FOG_MODE_DEPTH` with `fog_density = 1.0` and horizon-matched colors per mood:
  - `morning` (Patna / FreeRoam): `62.0 -> 184.0 m`, curve `1.30`, `Color(0.76, 0.82, 0.88)`
  - `golden_hour` (Patna / FreeRoam): `58.0 -> 182.0 m`, curve `1.35`, `Color(0.84, 0.74, 0.60)`
  - `dusk` (Patna / FreeRoam): `52.0 -> 178.0 m`, curve `1.35`, `Color(0.32, 0.34, 0.54)`
  - `MarineDrive` / `IndianHighway`: `100.0–120.0 -> 360.0–420.0 m`, curve `1.20–1.25`
- **Measured (headless)**: `verify_b6_fog.gd` PASS across all 6 world/mood combos (all Patna/FreeRoam `fog_depth_end < LOD2_END = 190.0`).
- **NOT VERIFIED**: Visual check riding a long straight road (confirm no building pop/cut-off line).

#### TASK B3 — Shutter variety (`8112afb`)
- **Changed**: `tools/textures/build_shutter_atlas.py`, `assets/textures/modular/patna_shutter_atlas.png` (1024×1024, 2×4 = 8 designs), `assets/shaders/patna_trim_shutter.gdshader`, `scripts/world/PatnaModularKit.gd`, `scripts/world/PatnaMapBuilder.gd`, `tools/build_daldali_slice.gd`, `scenes/worlds/daldali_slice.scn` (re-baked).
- **What**: 8 weathered corrugated rolling-shutter designs (4 plain slate-blue / bottle-green / rusted steel / dusty teal; 4 HarfBuzz-shaped Hindi+English ads: `वर्मा किराना`, `पटना मेडिकल`, `गुप्ता मोबाइल्स`, `शर्मा हार्डवेयर`, visually inspected in PNG). Swapped inside `patna_trim_shutter.gdshader` strictly on Band 3 (`UV.y` in `0.680..0.820`) via `MultiMesh` `INSTANCE_CUSTOM.x` -> **zero extra draw calls** (still 1 shared `_mat_trim` material). Flattened continuous planar UVs across both backing box and protruding slats on `patna_shopfront_a` & `patna_shopfront_closed_b` and excluded Band 3 from plaster `u_shift` so ads never wrap or repeat per slat. Open shops use plain indices (`0,2,4,6`) for rolled-up slats.
- **Measured (headless)**: `total_closed=473`, `adj_same=0`, `used_designs=8`, `counts=[68, 54, 60, 55, 52, 58, 68, 58]`, `custom_mmis=603`, shutter UVs `[0.000, 1.000] x [0.685, 0.815]`.
- **NOT VERIFIED**: Vulkan Mobile shader compile, visual alignment/orientation of Hindi text on slats in-game, and live draw-call counter.

#### TASK B4 — Open-shop interiors (`8710fb3`)
- **Changed**: `tools/blender/build_patna_modules_sample.py`, `tools/blender/build_patna_modules_full.py`, `tools/blender/bake_open_shop_ao.py` (new), 6 re-exported GLBs (`patna_shopfront_open_a{,_lod1,_lod2}.glb`, `patna_shopfront_open_b{,_lod1,_lod2}.glb`), `scripts/world/PatnaModularKit.gd`, `tools/build_daldali_slice.gd`, `scenes/worlds/daldali_slice.scn` (re-baked).
- **What**: Installed Blender `4.0.2` + `python3-numpy`. Made `build_patna_modules_sample.py` cross-platform & Blender 4.0 compatible (`use_nodes = True`). Added `bake_interior_ao()` subdividing only large (`> 0.35 m²`) cavity shell faces (floor/back/side/soffit) for smooth wall-floor contact shadow and baking `CORNER` `BYTE_COLOR` `Col` (depth darkening + corner darkening + floor-wall contact shadow + soffit AO, zero runtime lights). Fixed a pre-existing bug where `PatnaModularKit.get_variant_mesh()` and `build_daldali_slice._get_variant_mesh()` **overwrote** `arr[Mesh.ARRAY_COLOR]` instead of multiplying it.
- **Measured (headless Godot `verify_b4_ao.gd`)**:
  - `patna_shopfront_open_a`: front step `1.00`, back wall `0.37`, floor `0.31`, corner min `0.19` (+352 tris LOD0)
  - `patna_shopfront_open_a_lod1`: step `1.00`, back `0.30`, floor `0.35`, corner min `0.20`
  - `patna_shopfront_open_a_lod2`: back `0.27`, floor `0.33` (+0 tris)
  - `patna_shopfront_open_b`: step `1.00`, back `0.32`, floor `0.36` (+268 tris LOD0)
  - `patna_shopfront_open_b_lod1`: step `1.00`, back `0.29`, floor `0.35`
  - `patna_shopfront_open_b_lod2`: floor `0.35`, min `0.19` (+0 tris)
- **NOT VERIFIED**: Close-up day & dusk screenshots on phone.

---

## Known Minor Notes
- Every headless Godot run emits pre-existing exit warnings (`PagedAllocator` / `ObjectDB leaked` / dummy RIDs) with exit code `0`; unchanged from `main`.
- Blender `4.0.2` `io_scene_gltf2` does not have Draco compression in Ubuntu's package (already unused in this repo; exported sizes match the originals closely: `283 KB` for `open_a` LOD0, `129 KB` for `open_b` LOD0).
- `patna_shopfront_open_a/b` `_lod1` gained ~250–346 tris from `lod <= 1` structural AO cuts (`300 -> 646`, `228 -> 478`). If phone tri budget is tight, switch `if lod <= 1:` to `if lod == 0:` in `bake_interior_ao()` and re-run `blender --background --python-exit-code 1 --python tools/blender/bake_open_shop_ao.py`.
- Two Godot-generated `.uid` files (`assets/shaders/patna_ground_terrain.gdshader.uid`, `tests/test_keep_left.gd.uid`) are included with this report commit so the working tree is clean.

---

## Exact Phone Checks for the Owner

On your Windows PC (PowerShell, repo root):

```powershell
git fetch origin
git checkout overnight-b
powershell -ExecutionPolicy Bypass -File tools\build_apk.ps1
$p = Get-Content tools\env_paths.json -Raw | ConvertFrom-Json
$adb = Join-Path $p.android_sdk "platform-tools\adb.exe"
& $adb install -r build\bharat_moto_sim.apk
& $adb logcat -c
& $adb shell monkey -p com.bharatmotosim.app -c android.intent.category.LAUNCHER 1
& $adb logcat -s godot
```

1. **Performance & Budgets (Item 0 + A2)**
   - In Free Roam > Daldali Gali, tap the debug **`BENCH`** button (or Settings > `Run Perf Bench (5x10s)`). Wait ~50 s without touching menus.
   - Check `logcat` lines for all 5 phases (`baseline`, `traffic_hazards_off`, `mirrors_off`, `shadows_off`, `render_scale_0.7`).
   - Confirm budgets in rider view: **`>= 30 FPS`**, **`< 500 draw calls`**, **`< 350k tris`**, and settings restore cleanly after the benchmark.
   - Ride for 60 s and confirm stutter is gone (0 spawn churn) and Restart is still `< 500 ms` with no duplicate coach/crash messages.

2. **Shader Compile Check (B3 + B5)**
   - Check `logcat` immediately on loading Daldali and Marine Drive for any `SHADER ERROR` or magenta/black surfaces on:
     - Roads (`patna_road_splat.gdshader`), junctions (`asphalt_hub`), terrain (`patna_ground_terrain.gdshader`)
     - Modular buildings & rolling shutters (`patna_trim_shutter.gdshader`)

3. **Solidity & Deadlock Check (A3)**
   - Hit a car, auto, bus, moving cow, sitting cow, and tree at ~5, 20, and 50 km/h: bike must NOT pass through and must NOT double-bounce or launch skyward.
   - Bump near a walker: walker should step back and trigger crash/coach feedback.
   - Stand still or cruise gently near a busy junction for ~5 min to confirm traffic does not deadlock permanently.

4. **Keep-Left & Roundabouts (A4)**
   - Ride Daldali Gali, City Arterial, and Marine Drive: normal traffic stays on the left; divided Marine Drive expressway traffic flows one-way without mid-road U-turns; roundabouts circulate **clockwise**.

5. **Trees & Clearance (A5)**
   - Check Rajendra Path W near `(-219, 226)` / `(-213, 223)` and Park Rd near `(128, -86)`: zero trunks/canopies on the road.
   - Inspect procedural trees close-up to confirm trunks extend into the canopy with 3 angled branches; note if GLB trees still need a Blender fix.

6. **Upside-Down Landscape (A6)**
   - With auto-rotate ON, flip phone 180° to upside-down landscape: screen must flip.
   - Test tilt steering in **both** landscape orientations: tilting right must steer right in both. (Check `Input.get_gravity()` direction on Android.)

7. **World Believability Visual Checks (B1, B2, B3, B4, B5, B6)**
   - **B1**: Look down side alleys & take a top-down/high-angle check — no bare voids or old box buildings.
   - **B2**: Confirm shop roads look ~80/20 open/closed with max 2 closed in a row; non-shop residential roads show arched/window ground floors (no shutters).
   - **B3**: Check closed shops close-up: confirm all 8 shutter designs appear, Hindi text (`वर्मा किराना`, `पटना मेडिकल`, `गुप्ता मोबाइल्स`, `शर्मा हार्डवेयर`) is upright, unmirrored, continuous across slats, and no two identical shutters sit side by side.
   - **B4**: Take close-up screenshots of an **open shop** at **day** (`golden_hour`/`morning`) and **dusk**: confirm interior floor, back wall, corners, and wall-floor crease look clearly darker than the front step.
   - **B5**: Screenshot 5 different roads: confirm dusty edges, patches, cracks, tyre tracks, and non-striped ground terrain.
   - **B6**: Ride a long straight road (e.g., Exhibition Rd / Marine Drive) in morning, golden hour, and dusk: confirm distant buildings fade smoothly into horizon-matched haze with no popping cut-off line.
