# Bharat Moto Sim — PERF Progress (`perf` branch)

Plan: [PERF_PLAN.md](../PERF_PLAN.md) (current work list; takes priority over `docs/TASKS.md` T5–T9).
Branch: `perf` (created from `origin/main` `71bc900`, merged `origin/tasks-1227-t0-t4` `9cdb2e3`).
Rule: One step per turn. No new visuals until Gate 2 passes. Do not change bike handling, controls, or 60 Hz physics tick. Never run a scene bake with `--headless`.

## Step Status

| Step | Title | Status | Notes |
|---|---|---|---|
| **S0** | Setup: branch `perf`, merge `tasks-1227-t0-t4`, tests, build APK, install on phone, create this tracker + pointer in `AGENTS.md` | **DONE** | Clean merge (no conflicts). All 5 test commands PASS. Debug APK built: `build/bharat_moto_sim.apk` (61.98 MB). Installed & launched on `22101320I` (Adreno 642L, Vulkan 1.1.128 Forward Mobile). |
| **S1** | Plan 0.1: fix blocked Exhibition Rd west entry + add `tests/test_connectivity.gd` (must fail before, pass after) | **DONE (owner ride check pending)** | `test_connectivity.gd` FAILED before fix (10 `PatnaObstacleProp` + 8 structural blockers: `PatnaEntryCurbN/S` & `PatnaKerbBarriers_-7_1`) and PASSED after fix (74 edges x 2 halves + west entry ±5.6m + 9,158-cell corridor flood-fill, 0 leaks). All 6 tests PASS. APK rebuilt (`61.98 MB`), installed & launched on `22101320I` (`Success`, clean logcat). Owner riding check of west entry connector pending. |
| **S2** | Plan 0.2: on-screen BENCH results table (baseline, traffic off, glow off, shadows off, mirrors off, render scale 0.7 + physics/process ms); usable in release build behind a setting; build debug & release with same keystore; write `docs/phone_baseline.md` from owner numbers | **in_progress (part 1 done)** | Part 1 (debug APK, logcat BENCH at spawn + Exhibition Rd) recorded in `docs/phone_baseline.md`. Bottleneck proven: **traffic+hazards CPU** (`9.4->32.1 FPS` spawn, `6.8->40.9 FPS` Exhibition Rd; `render_scale_0.7` gave 0 gain). **S3 MUST come before S4**. Part 2 (on-screen BENCH table + release build + Spot 3 golambar) pending. |
| **S3** | Phase 1.1: Traffic CPU (10 Hz staggered decisions, grid neighbor checks, plain-transform far vehicles; do NOT cut visible counts without asking; target `avg_phys_ms <= 8 ms`) | **DONE** | **ZERO visible vehicles cut.** **C1 (`e7f66ec`)** 24 m grid + peer cache; **C2 (`41b3ab7`)** 10 Hz staggered decisions; **C3 (`0cb0142`)** far simple mode (`>55 m` / `<45 m` hysteresis, 10 Hz lane gap check). Phone (`22101320I`, debug): **Spawn** `9.4→24.0 FPS` (`phys` **26.88→4.11 ms**, `TrafficAgent` **15.4→1.19 ms/t**, `render_scale_0.7=29.9 FPS`); **Exhibition Rd** `6.8→39.7 FPS` (`phys` **35.58→3.86 ms**, `TrafficAgent` **25.3→1.61 ms/t**). All 8 tests PASS. |
| **S4** | Phase 1.2: 3D render scale `0.75` default (HUD native) + Settings toggle to `1.0` | **DONE** | Measured on `22101320I` (debug APK `dd3f79a`): **Spawn 24.0→29.9 FPS** (`phys=4.63 ms`, `mirrors_off=38.8`, `shadows_off=39.7`); **Exhibition Rd 39.7→39.8 FPS** (`phys=4.73 ms`); **Golambar 39.8 FPS** (`phys=4.87 ms`, `mirrors_off=58.4`, `shadows_off=44.0`). |
| **S5** | Phase 1.3: Quality presets Low/Medium/High (default Medium: no glow, 1 shadow split, short shadow distance, low-rate mirrors; mirrors stay ON in Low/Medium; live apply without restart) | **in_progress (built, phone BENCH pending)** | Implemented `WorldBuilder.quality_preset = "medium"` (separate from `graphics_quality` density scale so traffic/people count is unchanged): **High** = glow ON, 2-split shadows 92 m, mirror stride 2; **Medium (default)** = glow OFF, `SHADOW_ORTHOGONAL` 1 split 38 m, mirror stride 6 (ON); **Low** = glow OFF, shadows OFF, mirror stride 10 (ON). Live `Settings -> Graphics Quality (Live)` updates env/sun/mirrors immediately without restart. `run_tests.gd` PASS, APK built (`62.00 MB`). Phone disconnected; 3-spot BENCH pending reconnect. |
| **S6** | Phase 1.4: Load only the current district; load neighbor near connector | pending | |
| **S7** | Phase 1.5: Occluders (simple box per building row) | pending | |
| **S8** | Phase 1.6: Compatibility renderer A/B test (keep only if faster & owner agrees) | pending | |
| **GATE 1** | >= 25 FPS at all three spots (spawn, Exhibition Rd, golambar). Stop & give options if failed. | **PASS (debug APK)** | Spawn **29.9 FPS**, Exhibition Rd **39.8 FPS**, Golambar **39.8 FPS** (all ≥ 25 FPS!). Note: 5–10 min thermal soak & release APK comparison (S2 part 2) still pending. |
| **S9** | Phase 2 test street: one 200 m street with offline chunk baker (real renderer, never `--headless`). Measure on phone. | pending | |
| **S10** | Phase 2 full map (after S9 approval): one district per turn, background loading, remove runtime generator. Ask before any GDExtension work. | pending | |
| **GATE 2** | Stable 30 FPS after 10 min, no hitch > 50 ms, load < 5 s. | pending | |
| **S11** | Phase 3 realism: one item per turn, re-measured after each (art base, light, day-night cycle, street life, later rain/wet road on High). | pending | |

## S0 Verification Details (2026-12-28)

- **Uncommitted changes before S0**: none (clean working tree on `main`).
- **Base commit**: `origin/main` `71bc900` (`deleted worthless docs`).
- **Merged branch**: `origin/tasks-1227-t0-t4` `9cdb2e3` (`T4: delete off-road backrow, drop isolated Ayurvedic Campus, filter trees <=25m & shrink bounds`). No merge conflicts.
- **Tests run**:
  - `godot --headless --path . --import`: EXIT 0
  - `tests/run_tests.gd`: **PASS** (EXIT 0) — `test_drivetrain`, `test_physics_and_brakes`, `test_rto_coach_and_hud`, `test_scene_smoke` (all 6 worlds + 5 FreeRoam zones) passed inside suite.
  - `tests/test_patna_graph.gd`: **PASS** (EXIT 0)
  - `tests/test_marine_drive_graph.gd`: **PASS** (EXIT 0) — 35 nodes, 38 edges, 6 U-turns, 2 Gandhi Maidan anchors.
  - `tests/test_keep_left.gd`: **PASS** (EXIT 0) — `DaldaliGali 0.30%` (6/1988), `MarineDrive 1.57%` (18/1149), `CityArterial 0.66%` (7/1058).
  - `tests/test_containment.gd`: **PASS** (EXIT 0) — `DaldaliGali 188831/0`, `TrainingYard 60109/0`, `RTOTrack 21917/0`, `CityArterial 17549/0`, `IndianHighway 50715/0`, `MarineDrive 499 shapes`.
- **Known helper modules run by `tests/run_tests.gd`** (not failures; cannot be invoked standalone with `-s` because they do not inherit from `SceneTree` or `MainLoop`):
  - `tests/test_drivetrain.gd`
  - `tests/test_physics_and_brakes.gd`
  - `tests/test_rto_coach_and_hud.gd`
  - `tests/test_scene_smoke.gd`
- **APK Build**: `build/bharat_moto_sim.apk` — 64,991,422 bytes (61.98 MB), signed with `build/debug.keystore`, verified OK.
- **Phone install**: **PASS** — `adb install -r build\bharat_moto_sim.apk` (`Success`) & launched on `22101320I` (`Qualcomm - Adreno (TM) 642L`, `Vulkan 1.1.128 - Forward Mobile`), clean logcat, screenshot saved to `build\shot_s0.png`.
- **Phone FPS / BENCH**: **NOT VERIFIED** (S2 me measure karenge).

## S1 Verification Details (2026-12-28)

- **Root causes fixed**:
  1. `PatnaEntryCurbN/S` (88 m walls centered at `x=-476`) cut straight into Exhibition Rd center (`x=-432`) and blocked west entry/carriageways — **deleted**.
  2. `FreeRoamCityDaldaliCurbN/S` in `WorldBuilder.gd` duplicated connector curbs ~4 m offset from Patna curbs — **deleted**, replaced by bridge edge kerbs + layer-3 `road_barrier` bodies derived strictly from `PatnaDrivable.WEST_ENTRY_*`.
  3. `PatnaDrivable`'s semicircular west end-cap at `WEST_ENTRY_A (-520, 100)` got a layer-3 `PatnaKerbBarriers_-7_1` wall across the entire bridge entrance — skipped via `PatnaDrivable.is_west_entry_mouth(kseg)`.
  4. `PatnaWallW_S` began at local `z=104.0` while the bridge south edge reaches `z=106.5` (blocking 2.5 m of the south lane) — aligned `PatnaWallW_N/S` gap to `WEST_ENTRY_A.y ± (WEST_ENTRY_HALF_W + 0.5)` (`93.0..107.0`).
  5. Single-sourced connector constants (`WEST_ENTRY_A`, `WEST_ENTRY_B`, `WEST_ENTRY_HALF_W`, `is_in_west_entry_corridor`, `is_west_entry_mouth`) in `scripts/world/PatnaDrivable.gd`.
  6. Named roadside clutter static bodies in `PatnaMapBuilder._place_obstacle_prop` as `PatnaObstacleProp` so connectivity probes clearly distinguish parked props from structural blockers.
- **`tests/test_connectivity.gd` BEFORE fix**: **FAIL** (EXIT 1) — Standalone: 10 hits (`PatnaObstacleProp` edge clutter on tight galis). FreeRoamWorld: 18 hits including **8 structural blockers**: `FreeRoam Exhibition Rd (ex_mid->ex_south)[R]` by `PatnaEntryCurbS`, `FreeRoam Bridge[off=-3.2, 0.0, 3.2]` by `PatnaKerbBarriers_-7_1`, `FreeRoam WestEntry[off=-3.2]` & `ExRd_kab_mid[E]` by `PatnaEntryCurbN`, `FreeRoam WestEntry[off=3.2]` & `ExRd_mid_s[E]` by `PatnaEntryCurbS`.
- **`tests/test_connectivity.gd` AFTER fix**: **PASS** (EXIT 0) — Standalone: all 74 edges x 2 halves clear (`roadside PatnaObstacleProp lane-probe hits=15`). FreeRoamWorld: all 74 edges x 2 halves + west entry connector (`±5.6m` full width) + corridor containment (**9,158 cells, leaks=0**) clear (`roadside PatnaObstacleProp lane-probe hits=15`). Legacy curb nodes confirmed absent.
- **Full test suite after fix**:
  - `tests/test_connectivity.gd`: **PASS** (EXIT 0)
  - `tests/run_tests.gd`: **PASS** (EXIT 0)
  - `tests/test_patna_graph.gd`: **PASS** (EXIT 0)
  - `tests/test_marine_drive_graph.gd`: **PASS** (EXIT 0)
  - `tests/test_keep_left.gd`: **PASS** (EXIT 0) — `DaldaliGali 0.30%`, `MarineDrive 1.57%`, `CityArterial 0.57%`.
  - `tests/test_containment.gd`: **PASS** (EXIT 0) — 0 leaks across all worlds.
- **APK Build**: `build/bharat_moto_sim.apk` (64,991,422 bytes / 61.98 MB, signed OK).
- **Phone install (S1)**: **PASS** — `adb install -r build\bharat_moto_sim.apk` (`Success`) & launched on `22101320I` (`Adreno 642L`, `Vulkan 1.1.128 Forward Mobile`), clean logcat, screenshot `build\shot_s1.png`.
- **Phone riding / visual check**: **NOT VERIFIED** (owner ride check needed at CityArterial → bridge → Exhibition Rd).
