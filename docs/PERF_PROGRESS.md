# Bharat Moto Sim — PERF Progress (`perf` branch)

Plan: [PERF_PLAN.md](../PERF_PLAN.md) (current work list; takes priority over `docs/TASKS.md` T5–T9).
Branch: `perf` (created from `origin/main` `71bc900`, merged `origin/tasks-1227-t0-t4` `9cdb2e3`).
Rule: One step per turn. No new visuals until Gate 2 passes. Do not change bike handling, controls, or 60 Hz physics tick. Never run a scene bake with `--headless`.

## Step Status

| Step | Title | Status | Notes |
|---|---|---|---|
| **S0** | Setup: branch `perf`, merge `tasks-1227-t0-t4`, tests, build APK, install on phone, create this tracker + pointer in `AGENTS.md` | **DONE** | Clean merge (no conflicts). All 5 test commands PASS. Debug APK built: `build/bharat_moto_sim.apk` (61.98 MB). Installed & launched on `22101320I` (Adreno 642L, Vulkan 1.1.128 Forward Mobile). |
| **S1** | Plan 0.1: fix blocked Exhibition Rd west entry + add `tests/test_connectivity.gd` (must fail before, pass after) | pending | |
| **S2** | Plan 0.2: on-screen BENCH results table (baseline, traffic off, glow off, shadows off, mirrors off, render scale 0.7 + physics/process ms); usable in release build behind a setting; build debug & release with same keystore; write `docs/phone_baseline.md` from owner numbers | pending | |
| **S3** | Phase 1.1: Traffic CPU (cap ~16 near vehicles, profile GDScript, grid neighbor checks, 10 Hz decisions, plain-transform far vehicles) | pending | |
| **S4** | Phase 1.2: 3D render scale `0.75` default (HUD native) | pending | |
| **S5** | Phase 1.3: Quality presets Low/Medium/High (default Medium: no glow, 1 shadow split, short shadow distance, low-rate mirrors) | pending | |
| **S6** | Phase 1.4: Load only the current district; load neighbor near connector | pending | |
| **S7** | Phase 1.5: Occluders (simple box per building row) | pending | |
| **S8** | Phase 1.6: Compatibility renderer A/B test (keep only if faster & owner agrees) | pending | |
| **GATE 1** | >= 25 FPS at all three spots (spawn, Exhibition Rd, golambar). Stop & give options if failed. | pending | |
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
- **Known pre-existing standalone load failures** (`-s` fails with `Can't load the script ... as it doesn't inherit from SceneTree or MainLoop`, EXIT 1):
  - `tests/test_drivetrain.gd`
  - `tests/test_physics_and_brakes.gd`
  - `tests/test_rto_coach_and_hud.gd`
  - `tests/test_scene_smoke.gd`
  *(These are helper modules invoked by `tests/run_tests.gd`, where they pass.)*
- **APK Build**: `build/bharat_moto_sim.apk` — 64,991,422 bytes (61.98 MB), signed with `build/debug.keystore`, verified OK.
- **Phone install**: **PASS** — `adb install -r build\bharat_moto_sim.apk` (`Success`) & launched on `22101320I` (`Qualcomm - Adreno (TM) 642L`, `Vulkan 1.1.128 - Forward Mobile`), clean logcat, screenshot saved to `build\shot_s0.png`.
- **Phone FPS / BENCH**: **NOT VERIFIED** (S2 me measure karenge).
