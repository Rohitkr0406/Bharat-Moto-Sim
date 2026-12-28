# AGENTS.md: project memory for Bharat Moto Sim

Any AI agent working on this repo: read this file fully first, then `PERF_PLAN.md` and `docs/PERF_PROGRESS.md` (current work list on branch `perf`, takes priority over `docs/TASKS.md` T5-T9).
You have no memory of earlier sessions. This file is that memory. Keep the log at the bottom updated.

## Project
- Indian motorcycle riding simulator: learn real bike control. Maps modelled on Patna (Daldali gali,
  Marine Drive), RTO test tracks, free roam, traffic and crowds. Goal: realistic and lively.
- Godot 4.8-stable, GDScript, Jolt Physics, Vulkan Mobile renderer, Android arm64.
- Repo: https://github.com/Rohitkr0406/Bharat-Moto-Sim
- Local folder: C:\Users\rks93\Downloads\Bike_simulator (Windows, PowerShell)
- Package: com.bharatmotosim.app
- The owner writes in Hinglish and wants direct answers with honest tradeoffs.

## Owner's verdict so far
Likes the controls and bike physics. Do not change them. The world and maps are the problem.

## Code map
- scripts/main/Main.gd: menu, session start/teardown, settings (FPS overlay, side mirrors)
- scripts/world/: WorldBuilder (district assembly, lighting, fog, culling), PatnaMapBuilder,
  PatnaModularKit, MarineDriveBuilder, CityAndHighwayBuilder
- scripts/traffic/: CityLifeDirector, TrafficAgent, TrafficDirector, GaliHazardAI
- scripts/bike/: MotorcycleBody, CockpitAnimator (mirrors)
- scripts/ui/InputController.gd (touch and tilt), scripts/career/LessonManager.gd
- tools/build_daldali_slice.gd regenerates scenes/worlds/daldali_slice.scn
- tools/map_viewer.gd: free-fly and top-view inspection of the Daldali map
- tools/setup_env.ps1, tools/build_apk.ps1, tools/env_paths.json (tool locations)

## Commands (PowerShell, from the repo root)
Godot is NOT assumed to be on PATH.
    $p = Get-Content tools\env_paths.json -Raw | ConvertFrom-Json
    $godot = $p.godot
    $adb = Join-Path $p.android_sdk "platform-tools\adb.exe"

Tests (all must pass):
    & $godot --headless --path . --import
    & $godot --headless --path . -s res://tests/run_tests.gd
    & $godot --headless --path . -s res://tests/test_patna_graph.gd
    & $godot --headless --path . -s res://tests/test_marine_drive_graph.gd
    & $godot --headless --path . -s res://tests/test_keep_left.gd

Build and install:
    powershell -ExecutionPolicy Bypass -File tools\build_apk.ps1
    & $adb install -r build\bharat_moto_sim.apk
    & $adb shell monkey -p com.bharatmotosim.app -c android.intent.category.LAUNCHER 1

Phone evidence:
    & $adb shell getprop ro.product.model
    & $adb logcat -c
    & $adb logcat -s godot
    & $adb shell screencap -p /sdcard/shot.png
    & $adb pull /sdcard/shot.png build\shot.png

## REMOTE (Linux VM) SETUP: check first, install only what is missing
The owner runs most agent work on a remote VM. Run the checks first. If a tool is already there with a
working version, use it and do NOT reinstall it. A new VM may start empty, so always check.

| Needed | Check | Install if missing |
|---|---|---|
| Godot 4.8-stable | `godot --version` (also look in `~/godot/`) | unzip `https://github.com/godotengine/godot-builds/releases/download/4.8-stable/Godot_v4.8-stable_linux.x86_64.zip` into `~/godot/` |
| Virtual display + software Vulkan | `which xvfb-run`; `ls /usr/share/vulkan/icd.d/*lvp*` | `sudo apt-get install -y xvfb mesa-vulkan-drivers` |
| Blender (only to rebuild models; overnight run used 4.0.2) | `blender --version` | `sudo apt-get install -y blender` |
| Python Pillow with raqm (only to rebuild Hindi textures) | `python3 -c "from PIL import features; print(features.check('raqm'))"` | `pip install --break-system-packages Pillow` |

- Work from an up-to-date `main` (or the branch that holds the current docs/TASKS.md).
- Rendering, screenshots and scene baking: `xvfb-run -a godot --path . -s <script>`. Never `--headless` for those.
- APK build and phone testing happen on the owner's Windows PC, not on the VM.
- Map inspection: `godot --path . -s res://tools/map_viewer.gd` (add `-- --export=DIR` for top-view tiles).

## SETUP CHECK, owner's Windows PC (do this once, before any task, then STOP and report)
1. Prove you can run commands here: `Get-Location`, `git log --oneline -3`, `git status`.
   If you cannot run commands or read local files, say exactly that and stop. Do not guess file contents.
2. Uncommitted changes: list them. Do not discard or overwrite them without asking.
3. Verify, with versions: git, Godot 4.8-stable, export templates 4.8.stable, JDK 17, Android SDK
   platform-tools, platforms android-35 or 36, build-tools 36.1.0, Blender (path in env_paths.json).
   Note: setup_env.ps1 installs build-tools 35.0.1 but build_apk.ps1 requires 36.1.0.
4. Install only what is missing. Say what and roughly how large before installing.
5. `git push --dry-run` to confirm push access. Never print tokens or passwords.
6. Phone: `& $adb devices`. If empty, ask the owner to open Developer options > Wireless debugging and give
   the pairing IP:port and code, then `& $adb pair IP:PAIRPORT`, then `& $adb connect IP:PORT`
   (the connect port differs from the pairing port and can change).
7. Optional, owner asked for it: `npm install -g agent-desktop`, then `agent-desktop status`
   (needs Node.js). It drives desktop apps on the PC, not the phone. Skip if it fails; nothing depends on it.
8. Run the three tests and build the APK once, to prove the toolchain works on the unchanged code.

## Testing on the phone: limits
- adb can install, launch, tap, screenshot and read logs. It cannot reproduce tilt steering or
  clutch + throttle multi-touch. The owner does the actual ride.
- For numbers, add a debug-only logger (first time you need it) that prints every 2 s: FPS, worst frame ms,
  draw calls, triangles. Read it with `adb logcat -s godot` while the owner rides.

## Never do without asking
- Delete or regenerate build\debug.keystore (the installed app would then reject updates).
- Uninstall the app from the phone, factory-style resets, or delete files outside this repo.
- git push --force, git reset --hard, rewriting history.
- Change bike handling, engine, language or renderer (only exception: docs/TASKS.md T2 step 3).

## State on 2026-12-27
- Owner playtest of main (43d6837): very low FPS, player can leave the road, void areas, flat box walls,
  broken junctions, traffic flicker. Controls and bike physics are still liked.
- Current work list: docs/TASKS.md (T0-T10), with annotated screenshots in docs/playtest_1227/.
  It replaces the old A/B task list. Start at T0.
- Earlier A and B tasks were only checked headless, mostly not on the phone.
- Budgets: < 500 draw calls, < 350k triangles, >= 30 FPS on phone, rider view.

## Session log (append after every task)
Format: date | task | commit | what changed | measured before/after | still broken | next step
If you are about to run out of quota, write this entry first, including any half-finished edit.
- 2026-12-24 | TASK A1.1 | 43ba098 | Moved parent.add_child(mod_col_body) after the ~2,800 CollisionShape3D loop in PatnaMapBuilder._build_urban_canyon (before commit_chunks) | Tests passed (run_tests, test_patna_graph, test_marine_drive_graph); phone first-load/restart timing pending owner playtest | Restart still rebuilds all districts; no loading screen yet | Owner times Play & Restart, then TASK A1.2
- 2026-12-24 | PERF log & phone timing | cae77ec | Restored PatnaMapBuilder.gd (kept 43ba098), applied perf-timing.patch (debug-only PERF marks), rebuilt & installed APK on 22101320I (Adreno 642L), tested Free Roam > Daldali Ride Now + Restart (4-Finger Claw; single-touch adb revved to ~8k RPM in 1st gear at 0 km/h, could not ride 20-30 m via adb alone) | 1st load: TOTAL_start_session=2555.6 ms (build_world=2435.8, zone_daldali=1417.3, daldali_buildings=836.5, frame_1..10=2151.5, total~4.71 s); Restart #1: TOTAL=1458.3 ms (build_world=1356.5, zone_daldali=798.0, daldali_buildings=516.6, frame_1..10=2058.7, total~3.52 s); Restart #2: TOTAL=1330.4 ms (frame_1..10=2033.7, total~3.36 s) | Restart still rebuilds all 5 districts (~1.3-1.5 s CPU + ~2.0 s frames 1-10, fails <500 ms target); frame_4..frame_8 consistently stall ~172 ms each before dropping to 37-49 ms at frame_10; no loading screen yet | TASK A1.2 (_restart_session keeping built world)
- 2026-12-24 | TASK A2 (narrow: far traffic sleep) | ad85a08 | Per-node >400m sleep / <350m wake hysteresis (TrafficDirector, TrafficAgent, GaliHazardAI, CityLifeDirector AABB spawn guard, Main tick-0 + warp hook); 77/114 nodes sleep at Daldali spawn | Phone 22101320I: Ride Now frame_1..10 2151.5->1395.5-1425.5 ms (frame_4..8 ~175->~73 ms), total 4.71->3.87-3.92 s; Restart frame_1..10 2033.7-2058.7->1235.4-1303.2 ms (frame_4..8 ~172->~75 ms), total 3.36-3.52->2.57-2.73 s; frame_10 31.0-41.3 ms. TOTAL_start_session unchanged (~2.48 s / ~1.33-1.43 s) because build_world still runs | Ride Now & Restart still rebuild all 5 districts (user still sees ~3-4 s load/restart delay); pre-existing double-offset bug in PatnaMapBuilder hazard position (all 16 hazards >400m) | TASK A1.2 (_restart_session keeping built world) + A1.4 loading screen
- 2026-12-26 | Item 0 (Debug PERF & BENCH) | b2ba013 | Added debug-only 2 s PERF logger (fps, worst_ms, physics_ms, process_ms, draw_calls, tris) and 5-phase 10 s BENCH button (baseline, traffic_hazards_off, mirrors_off, shadows_off, render_scale_0.7 + restore) in DebugStatsOverlay.gd & Main.gd | Headless verify_bench.gd PASS (5 phases + restore + PERF tick); phone GPU numbers NOT VERIFIED | Draw calls/tris report 0 headless; phone bench needed | A2 object pool
- 2026-12-26 | TASK A2 (object pool) | c266015 | Pre-allocated TrafficAgent pool in CityLifeDirector (no new/instantiate/queue_free in gameplay), 230m cull, 60-200m out-of-view respawn, unregister/register in TrafficDirector, reset/reconfigure in TrafficAgent | Headless verify_a2_pool.gd PASS: 98->98 agents, new=0, runtime_allocs=0, recycles=48, near_active=38, 3 in-place restarts 1.0-1.2 ms (18937->18937 nodes); phone FPS NOT VERIFIED | Phone FPS/worst-ms before/after needed | TASK A3 (solidity)
- 2026-12-26 | TASK A3 (solidity) | 96ea18b | MotorcycleBody mask=1|2 & re-tuned _on_body_entered (no double-bounce/launch); PatnaDecoColliders single StaticBody3D (229 shapes added before add_child); TrafficAgent spacing/cross-traffic yield/tie-breaker/anti-deadlock creep/_separate_from_peers; CityLifeDirector spawn clearance & walker step-back + crash/coach event | Headless verify_a3_solidity.gd PASS: pass_throughs=0, max_launch_y=0.25, mask=3, deco_shapes=229, close_pairs_lt_1.2m=0 (14->0), moved=38/38 (15s sim); 3 repo tests PASS | 5-min deadlock soak & phone feel NOT VERIFIED | TASK A4 (keep-left traffic)
- 2026-12-26 | TASK A4 (keep-left) | c4cc3bd | India keep-left lanes across CityLifeDirector (4-pt two-way circuits, one-way divided MarineDrive with reached_path_end pool recycle), PatnaMapBuilder & MarineDriveBuilder (mitered averaged-normal left loops + 180-deg turnaround pairs), CityAndHighwayBuilder (CityArterial/Highway/cross-streets), TrafficAgent (lane_offset_from_center clamp, left oncoming avoid, safe overtake); added tests/test_keep_left.gd | test_keep_left.gd PASS (60s sim, excl. 8m junctions): DaldaliGali 0.73% (15/2050), MarineDrive 1.57% (18/1149), CityArterial 0.66% (7/1057); 3 repo tests PASS | Visual check of roundabouts/traffic flow on phone NOT VERIFIED | TASK A5 (trees on road)
- 2026-12-26 | TASK A5 (trees) | fe4f324 | Enforced _min_dist_to_roads > canopy_radius on all PatnaMapBuilder _append_tree loops and both roadside & park-cluster GLB tree loops (removed _inside_any_park bypass); extended procedural trunks into canopy and added 3 angled branches per tree in PatnaTreeTrunks MultiMesh | verify_a5_trees.gd PASS: mm_trees=199, trunks+branches=796 (ratio=4.00), glb_trees=58 (viol_lt_3.1m=0); 3 repo tests PASS | GLB tree re-export (Blender) & screenshots per tree type NOT VERIFIED | TASK A6 (upside-down landscape)
- 2026-12-26 | TASK A6 (orientation) | a4364cc | Set window/handheld/orientation=4 (sensor landscape) in project.godot; added handle_orientation_change in InputController.gd to rotate gyro_zero_roll by PI and reset filter on 180-deg landscape flip | 3 repo tests PASS; real phone flip & gravity sign check NOT VERIFIED | Verify on Android whether Input.get_gravity() already rotates with display | Branch overnight-b: TASK B1
- 2026-12-26 | TASK B1 (voids/boxes) | 486bf95 | Tightened road-end margins in PatnaMapBuilder._build_urban_canyon; filled non-junction/non-park skipped bays with weathered compound walls + colliders (PatnaGapWallsMM); replaced legacy PatnaBuildingsMM boxes with LOD2-only PatnaModularKit back row (192m chunks, shared stems) | verify_b1_voids.gd PASS: legacy_boxes=0, backrow_mmis=142 (781->142 after chunking), gap_wall_mmis=23, col_shapes=2970, shop_gap=0.3%(3/1159 vs 7% before), nonshop_gap=0.0%(0/273 vs 10% before); 3 repo tests PASS | Top-down screenshots & phone draw-call check NOT VERIFIED | TASK B2 (shop open/closed)
- 2026-12-26 | TASK B2 (shop open/closed) | 33624b7 | Replaced fixed %3 shop pattern with seeded 80/20 random + max 2 closed in a row per side in PatnaMapBuilder & tools/build_daldali_slice.gd; non-shop roads now use residential arched/window ground floors (0 shutters); re-baked scenes/worlds/daldali_slice.scn | verify_b2_shops.gd PASS: open=1857 closed=447 (80.6% open), residential=560 (0 shutters), max_closed_streak=2; slice open=73/92 (79.3%); 3 repo tests PASS | Visual check on phone NOT VERIFIED | TASK B5 (roads and ground)
- 2026-12-26 | TASK B5 (roads/ground) | 1076ab0 | Wired patna_road_splat.gdshader (+ patches & cracks, zero Decals) into PatnaRoadAsphalt with normalized UV.x (0..1 via _add_quad_xz_norm_u) and asphalt_hub variant (no edge ring); added anti-tiling dual-scale rotated patna_ground_terrain.gdshader on PatnaTerrainVisual & MarineDriveSouthTerrain | --import & 3 repo tests PASS; headless shader visual & 5-road screenshots NOT VERIFIED | Visual verification on Vulkan Mobile phone needed (shader compile & look) | TASK B6 (distance haze)
- 2026-12-27 | TASK B6 (distance haze) | 00b1c14 | Switched WorldBuilder.apply_shared_environment to FOG_MODE_DEPTH (density=1.0) matched to sky horizon colors per mood (morning 62..184m, golden_hour 58..182m, dusk 52..178m; MarineDrive/IndianHighway 100..420m) so fog hits full opacity before LOD2_END=190m | verify_b6_fog.gd PASS (6 world/mood combos); --import & 3 repo tests PASS; visual look on long straight road NOT VERIFIED | Verify haze blend & shader look on phone | TASK B3 (shutter variety)
- 2026-12-27 | TASK B3 (shutter variety) | 8112afb | Generated 8-design 1024x1024 shutter atlas (tools/textures/build_shutter_atlas.py + patna_shutter_atlas.png: 4 plain weathered/rusty + 4 HarfBuzz Hindi/English ads); added patna_trim_shutter.gdshader swapping Band 3 UVs via MultiMesh INSTANCE_CUSTOM.x (zero extra draw calls); flattened shutter UVs across slats in PatnaModularKit & build_daldali_slice; enforced non-repeating adjacent shutters per side; re-baked daldali_slice.scn | verify_b3_shutters.gd PASS: total_closed=473 adj_same=0 used_designs=8 counts=[68,54,60,55,52,58,68,58] custom_mmis=603 uv=[0..1,0.685..0.815]; slice 92 bldgs (69 open / 23 closed); --import & 3 repo tests PASS | Visual shader compile & phone draw-call check NOT VERIFIED | TASK B4 (open-shop interiors)
- 2026-12-27 | TASK B4 (open-shop interiors) | 8710fb3 | Installed Blender 4.0.2; made build_patna_modules_sample.py cross-platform & Blender 4.0 compatible (use_nodes=True); added bake_interior_ao() subdividing only large (>0.35m2) cavity planes and baking CORNER BYTE_COLOR Col (depth + corner + floor-wall contact shadow + soffit AO, zero runtime lights); re-exported all 6 open-shop GLBs via tools/blender/bake_open_shop_ao.py; fixed PatnaModularKit & build_daldali_slice to multiply existing ARRAY_COLOR instead of overwriting it; re-baked daldali_slice.scn | verify_b4_ao.gd PASS: open_a step=1.00 back=0.37 floor=0.31 corner_min=0.19 (+352 tris LOD0), open_b step=1.00 back=0.32 floor=0.36 (+268 tris LOD0), LOD2 +0 tris; --import & 3 repo tests PASS | Day/dusk close-up screenshots on phone NOT VERIFIED | Phone playtest checklist in docs/MORNING_REPORT.md
2026-12-27 | Review of overnight run | 8b08774, 9646401 (branch claude/review-fixes) | Re-baked daldali_slice.scn with a real renderer (overnight bake ran --headless and zeroed all 264 MultiMeshes); traffic ignores pothole/breaker colliders and edges around parked props | stuck >=30 s: ~14-26 of 39 -> 1-4; rider view (PC, Vulkan Mobile) main 712 draws/711k tris -> 772/896k | budgets still exceeded, tris worse than main (B4 AO on open shops + more open shops); nothing verified on phone | phone BENCH on claude/review-fixes, then cut building tris
RULE: never run tools/build_daldali_slice.gd with --headless (MultiMesh data is saved as zeros). Headless test PASS does not prove anything is visible; check screenshots from a real renderer.
- 2026-12-27 | T0 (measurement spots & baseline) | 1ca65c7 | Installed mesa-vulkan-drivers (Lavapipe Vulkan Mobile) for real-renderer verification; branched tasks-1227-t0-t4 from origin/claude/tasks-1227 (PR #3 open, not yet merged into main); added tools/shot_spots.gd (S01-S13 + E01-E06) and docs/baseline_1227.md; inspected all docs/playtest_1227/ S01-S13 and rendered T0 shots | Vulkan Mobile Lavapipe 960x540: build=13649 ms, nodes=19148, rider draws avg=332 / max=617 (budget <500), rider tris avg=371k / max=606k (budget <350k); phone FPS not verified | Striped sand_diara.png roads/discs, PatnaGapWallsMM flat boxes, broken golambars, missing footpaths, void gaps, off-road buildings/parks; T0 ortho shots were fogged (fixed in shot_spots.gd) | T1 (PatnaDrivable unified road union, footpaths, golambars)
- 2026-12-27 | T1 (unified roads, footpaths, golambars) | 675fc3c | Added scripts/world/PatnaDrivable.gd (exact Geometry2D union, outers=1 holes=24 kerbs=479, hole-free tiled triangulation); rewrote PatnaMapBuilder._build_roads_and_junctions for 1 unified road mesh per 80m tile, continuous PatnaRoadKerbs, PatnaDrainBand, PatnaFootpaths, clean concentric golambar markings + named PatnaRoundabout* islands; replaced rippled sand_diara.png with concrete_clean.png; fast 512x352 segment-bbox SDF kerb-distance bake + softer patna_road_splat.gdshader; trimmed CityLifeDirector roundabout waypoints outside islands | build_ms 13649->5618 ms, nodes 19148->19219, rider draws avg/max 332/617->356/631, rider tris avg/max 371k/606k->374k/609k; 4 tests PASS (test_keep_left DaldaliGali 0.31%, MarineDrive 1.56%, CityArterial 0.87%); real-renderer shots_t1e verified S01-S05/S09-S13 clean roads, zero stripes, crisp JP Golambar island; phone FPS not verified | PatnaGapWallsMM flat boxes still in S09/E02/E06/S03 end (T3); off-road backrow buildings (T4); square park lawns overlap road edge (T5) | T2 (layer-3 kerb barriers + test_containment.gd)
- 2026-12-27 | T2 (road barrier containment) | c4e58ab | Added continuous low-friction (0.02, bounce=0) layer-3 (collision_layer=4, group road_barrier) barriers: PatnaMapBuilder._build_kerb_barriers (1 StaticBody3D per 80m tile, 1.5m tall, 0.36m thick, 0.18m end overlap, shapes added before add_child), TrainingYardBuilder, RTOTrackBuilder, CityAndHighwayBuilder, and MarineDriveBuilder (using c2 key); updated MotorcycleBody mask=1|2|4 + gentle slide in _on_body_entered for road_barrier (no crash/fault/launch); replaced Godot Geometry2D.is_point_in_polygon in PatnaDrivable._raw_point_in_road with exact even-odd raycast (fixed false negative at (-34.5, 205.0)); added tests/test_containment.gd | test_containment PASS: DaldaliGali 188831 cells/0 leaks, TrainingYard 60109/0, RTOTrack 21917/0, CityArterial 17549/0, IndianHighway 50715/0, MarineDrive 499 shapes + L/R spawn rays hit; run_tests/patna_graph/marine_drive_graph/keep_left PASS; shots_t2 real-renderer sanity PASS (avg/max draws=356/631, tris=374k/609k, build=6375ms); full 3D MarineDrive flood-fill & phone riding feel not verified | PatnaGapWallsMM flat boxes (T3); off-road backrow (T4); park clipping (T5) | T3 (narrow/filler modules + delete PatnaGapWallsMM)
- 2026-12-27 | T3 (kerb frontage & gap fillers) | 3e56973 | Added 6 Blender 4.0 narrow/filler modules x 3 LODs (tools/blender/build_patna_narrow_fillers.py + 18 GLBs/imports: narrow house/shop 2.4m, wall+gate/side gate/stairs+meter/planter+pump 1.6m, shared Mat_PatnaTrim/Mat_PatnaGlassSign, UV2, baked AO); registered in PatnaModularKit; rewrote PatnaMapBuilder._build_urban_canyon to walk unified kerb_segments (corners, dead-ends, golambar rims) with exact 2D SAT OBB spatial grid overlap checks; DELETED PatnaGapWallsMM and yellow dead-end box barricade | T3_STATS: main_bldgs=2831, narrow=107, fillers=472, overlaps_bldg=0, overlaps_road=0, gap_walls=0; all 5 tests PASS (keep_left DaldaliGali 0.25%, containment 0 leaks); shots_t3 real-renderer verified S05 360-deg JP Golambar buildings, S06 stairs+meter filler between shops, S09 zero flat pink boxes, E02/E05/E06 fillers; build=12829ms, nodes=21349, rider draws avg/max=415/655, tris avg/max=391k/597k; phone FPS not verified | Off-road backrow & isolated Ayurvedic Campus (T4); park clipping (T5); E01 fixed T0 cam sits at z=240 behind new roundabout rim; draws/tris still > budget (T4/T7) | T4 (delete off-road backrow, isolated parks, shrink bounds)
- 2026-12-27 | T4 (remove off-road clutter & shrink bounds) | pending | Reordered PatnaMapBuilder.build() to build PatnaDrivable first; DELETED entire 22m backrow_batches off-road building grid and commit_backrow_lod2; added _park_touches_road filter dropping isolated Ayurvedic Campus; filtered procedural park trees & both GLB tree loops to <=25m from drivable road; shrunk PatnaGroundCollider, PatnaTerrainVisual, and perimeter walls tightly to drivable.road_bounds.grow(28.0) | T4_BACKROW_NODES=0, dropped=[Ayurvedic Campus], bounds=968.8x602.7m (was 1010x630m); T0->T3->T4 (Lavapipe 960x540): build_ms 13649->12829->11925, nodes 19148->21349->21140, avg/max draws 332/617->415/655->399/645, avg/max tris 371k/606k->391k/597k->374k/567k; all 5 tests PASS (keep_left DaldaliGali 0.46%, containment 0 leaks); shots_t4 + map_viewer overview/A4/C3 verified buildings only along roads, clean cul-de-sacs, zero void/flat boxes; phone FPS not verified | 4 kept parks still unclipped rectangles (T5); chase cam wall collision (T6); max draws/tris still > 500/350k budget (T7); FreeRoam NE corner shows MarineDrive terrain edge in top-down overview | T5 (clip parks & solid park walls)
- 2026-12-28 | PERF S0 (setup) | e7db682 | Created branch `perf` from origin/main (71bc900) and merged origin/tasks-1227-t0-t4 (9cdb2e3, clean merge); created docs/PERF_PROGRESS.md and added pointer in AGENTS.md; built debug APK (61.98 MB) and installed/launched on 22101320I (Adreno 642L, Vulkan 1.1.128 Forward Mobile) | Before: N/A (setup). Tests PASS: run_tests, patna_graph, marine_drive_graph, keep_left (Daldali 0.30%, MarineDrive 1.57%, CityArterial 0.66%), containment (0 leaks). Standalone -s load fails as expected on test_drivetrain, test_physics_and_brakes, test_rto_coach_and_hud, test_scene_smoke. Install PASS; phone FPS/BENCH NOT VERIFIED | Exhibition Rd west entry blocked (S1) | S1 (Plan 0.1 + test_connectivity.gd)
- 2026-12-28 | PERF S1 (Plan 0.1) | 3febf5d | Committed 3 Godot .uid files separately (1a9fe1d); single-sourced west entry connector in PatnaDrivable (WEST_ENTRY_A/B/HALF_W, is_in_west_entry_corridor, is_west_entry_mouth); deleted PatnaEntryCurbN/S & FreeRoamCityDaldaliCurbN/S; replaced bridge curbs with layer-3 slide barriers matching WEST_ENTRY_*; aligned PatnaWallW_N/S gap to 93..107; skipped west mouth cap in _build_kerb_barriers; named PatnaObstacleProp; added tests/test_connectivity.gd; installed & launched APK on 22101320I | test_connectivity BEFORE: FAIL (Standalone 10 props, FreeRoam 10 props + 8 structural blockers: PatnaEntryCurbN/S, PatnaKerbBarriers_-7_1). AFTER: PASS (74 edges x 2 halves, ±5.6m west connector, 9158-cell corridor flood-fill 0 leaks; 15 roadside prop probe hits reported). All 6 tests PASS. Install & launch PASS on 22101320I; owner riding check NOT VERIFIED | Tight-gali roadside PatnaObstacleProp clutter (15 probe hits on Chudi/Bajaja/Chura Gali) | Owner rides CityArterial->bridge->Exhibition Rd, then S2 (Plan 0.2 on-screen BENCH table & release build)
- 2026-12-28 | PERF S2 part 1 (debug phone BENCH) | 248cd84 | No code changes; captured 5-phase PERF BENCH via adb logcat on 22101320I (debug APK c710808) at spawn & Exhibition Rd junction and saved docs/phone_baseline.md | Spawn: baseline=9.4 FPS (phys=26.88ms), traffic_hazards_off=32.1 FPS (phys=4.33ms, +22.7 FPS/3.41x), render_scale_0.7=9.3 FPS. Exhibition Rd: baseline=6.8 FPS (phys=35.58ms), traffic_hazards_off=40.9 FPS (phys=4.49ms, +34.1 FPS/6.01x), render_scale_0.7=6.5 FPS. Mirrors/shadows off also ±0.3 FPS | Bottleneck is 100% traffic+hazards CPU (phys_ms 26.9-35.6ms); Spot 3 (golambar), 5-min heat soak & release APK comparison NOT VERIFIED | S3 (traffic CPU) MUST come before S4 (render scale) — user chose Option B (S3 now)
- 2026-12-28 | PERF S3 step 1 (phone CPU split profiler) | 3bcceee | Added debug-only Time.get_ticks_usec() PERF SPLIT counters in TrafficDirector, TrafficAgent (aw/lat/mv/sep), GaliHazardAI, CityLifeDirector (walk/rec), DebugStatsOverlay; built & installed debug APK on 22101320I; recorded split in docs/phone_baseline.md (no behavior changes) | Spawn (41 veh, 9 haz): phys=20.0ms/t -> TrafficAgent=15.4ms/t (aw=4.2 lat=5.4 sep=3.2 mv=1.0), haz=0.06ms/t, td=0.16ms/f, cld=0.75ms/f. Exhibition Rd (55 veh, 6 haz): phys=29.2-30.7ms/t -> TrafficAgent=25.3ms/t (aw=9.0 lat=7.6 sep=4.7 mv=2.2), haz=0.05ms/t, td=0.19ms/f, cld=0.52ms/f | 83-84% of TrafficAgent cost is O(N^2) peer loops (aw+lat+sep) at 60 Hz | S3 Change 1: zero-alloc cached peer list + 16m spatial hash grid
- 2026-12-28 | PERF S3 Change 1 (spatial hash grid + cached peer list) | e7f66ec | Replaced allocating get_active_agents() with in-place prune; added pooled 24m spatial hash grid rebuilt at physics priority -10 in TrafficDirector; wired fill_peers_in_radius with reusable caller buffers & exact worst-case radii across TrafficAgent awareness (45.5m), overtake, lateral-clear, separation; added tests/test_traffic_grid.gd (793 checks, 0 mismatches); measured on 22101320I | Spawn (41->40 awake): 9.4->23.9 FPS, phys 26.88->8.10ms, TrafficAgent 15.4->5.2ms/t (aw 4.2->1.26, lat 5.4->0.62, sep 3.2->0.50, mv 1.0->1.60). Exhibition Rd (55->56 awake): 6.8->18.8 FPS, phys 35.58->14.52ms, TrafficAgent 25.3->10.7ms/t (aw 9.0->3.95, lat 7.6->1.51, sep 4.7->0.98, mv 2.2->2.53). All 7 tests PASS | Exhibition Rd phys still 14.52ms (>8.0ms target); spawn camera hit 23.9 FPS GPU/vsync floor at 950k tris/746 dc | S3 Change 2: 10 Hz staggered decisions for awareness + lateral clamp
- 2026-12-28 | PERF S3 Change 2 (10 Hz staggered decisions) | 41b3ab7 | Added 10 Hz staggered decision cache (DECISION_STRIDE=6, slot=instance_id%6) in TrafficAgent for full 45.5m awareness + lateral clamp; kept live every-tick checks for player bike & peers <6.0m; cleared cache on sleep/wake/pool/reset; appended raw C1 BENCH lines; measured on 22101320I | Spawn (40->41 awake): baseline=23.9 FPS (render_scale_0.7=30.0 FPS!), phys 8.10->6.66ms (<=8ms PASS), TrafficAgent 5.2->3.6ms/t (aw 1.26->0.69, lat 0.62->0.18, sep 0.50->0.44, mv 1.60->1.05). Exhibition Rd (56->56 awake): baseline=18.8->20.6 FPS, phys 14.52->14.46ms, TrafficAgent 10.7->10.1ms/t (aw 3.95->2.39, lat 1.51->1.88, sep 0.98->1.29, mv 2.53->2.59). All 7 tests PASS | ExRd phys 14.46ms (>8ms target) because clustered <6m peers far from player still re-run lat_clamp + move_and_slide + sep every tick | S3 Change 3: plain-transform path following for far vehicles (>45m)




