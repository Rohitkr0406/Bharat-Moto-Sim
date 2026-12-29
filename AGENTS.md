# AGENTS.md: Bharat Moto Sim

You have no memory of earlier sessions. Keep this file short (Codex reads only 32 KiB by default).

## Start here, in this order
1. This file.
2. `PERF_PLAN.md`: the current plan (steps N1-N9), budgets and acceptance checks.
3. `docs/PERF_PROGRESS.md`: what is done. Work on the first step that is not DONE.
Read only when needed: `docs/phone_baseline.md` (phone numbers), `docs/SESSION_LOG.md` (history),
`docs/TASKS.md` and `docs/playtest_1227/` (older screenshots).

## Project
- Indian motorcycle riding simulator that teaches real bike control. Maps based on Patna (Daldali Road
  area, Marine Drive), RTO test tracks, free roam, traffic and crowds. Goal: realistic, lively, smooth.
- Godot 4.8-stable, GDScript (moving to Rust via godot-rust, see plan), Jolt Physics, Vulkan Mobile
  renderer, Android arm64. Package `com.bharatmotosim.app`.
- Repo: https://github.com/Rohitkr0406/Bharat-Moto-Sim
- The owner likes the bike controls and physics. Do not change how they feel.

## Talking to the owner
Simple Hinglish, direct, honest about tradeoffs and what is not verified. He tests on the phone, so give
exact taps and where to ride.

## How to work
- One step or sub-step per turn, then stop and report: what changed, before/after numbers, NOT VERIFIED,
  what he must test, next step.
- Branch per step from an up-to-date `main`. Commit and push the branch. Merge to `main` only when he says.
- Confirm the cause in code before fixing. Locate code by function name, not line number.
- After each step update `docs/PERF_PROGRESS.md` and append to `docs/SESSION_LOG.md`. If quota is running
  out, write that first, including any half-finished edit.

## Never do without asking
- Delete or regenerate `build\debug.keystore` (the installed app would then reject updates).
- Uninstall the app, reset the phone, or delete files outside this repo.
- `git push --force`, `git reset --hard`, rewriting history.
- Change the engine or renderer. Rust is approved only as the plan describes.
- Reduce visible vehicles or people.
- Never run a scene bake (`tools/build_daldali_slice.gd`) with `--headless`: MultiMesh data saves as zeros.

## Owner's Windows PC: tools already set up
Folder: `C:\Users\rks93\Downloads\Bike_simulator` (PowerShell). Paths are in `tools/env_paths.json`.
Godot is not assumed to be on PATH.

```powershell
$p = Get-Content tools\env_paths.json -Raw | ConvertFrom-Json
$godot = $p.godot                                             # Godot 4.8-stable console exe
$adb = Join-Path $p.android_sdk "platform-tools\adb.exe"      # Android SDK
$p.jdk17; $p.blender; $p.keystore                             # JDK 17, Blender, debug keystore
```

| Tool | State on 2026-12-29 |
|---|---|
| git with push access | used by the previous agent |
| Godot 4.8 + export templates, JDK 17, Android SDK, adb | used: debug and release APKs built and installed |
| Blender | path in env_paths.json; check it runs before N6 |
| Rust (rustup, Android target), NDK, MSVC build tools | unknown; needed from N3, check first |

Check before installing anything. Install only what is missing, and say the size first.

## Build, test, install
```powershell
& $godot --headless --path . --import
foreach ($t in "run_tests","test_patna_graph","test_marine_drive_graph","test_keep_left",
               "test_containment","test_connectivity","test_traffic_grid","test_far_traffic_no_overlap") {
    & $godot --headless --path . -s "res://tests/$t.gd"; "$t exit=$LASTEXITCODE" }

powershell -ExecutionPolicy Bypass -File tools\build_apk.ps1                 # debug
powershell -ExecutionPolicy Bypass -File tools\build_apk.ps1 -Release -OutputPath build/bharat_moto_sim_release.apk
& $adb install -r build\bharat_moto_sim_release.apk
& $adb shell monkey -p com.bharatmotosim.app -c android.intent.category.LAUNCHER 1
```
`test_drivetrain`, `test_physics_and_brakes`, `test_rto_coach_and_hud` and `test_scene_smoke` are modules
run by `run_tests.gd`; do not run them alone. A headless PASS does not prove anything is visible: check
screenshots from a real renderer.

## Phone
- Model 22101320I, Adreno 642L, 2400x1080; frame rates seen at 30/40/60 suggest a 120 Hz screen.
- Wireless adb drops often. If `& $adb devices` is empty, ask him to plug in USB, or for Wireless debugging
  pairing IP:port + code (`adb pair`), then the connect IP:port (`adb connect`; a different port).
- adb cannot do tilt steering or clutch + throttle together. He rides; you read logs.
- Measure: in-game Settings > Show Debug Perf Stats & BENCH (works in release). Read with
  `& $adb logcat -c`, then `& $adb logcat -d -s godot` (lines `PERF BENCH`, `PERF tick`, `PERF SPLIT`).
- Screenshot: `& $adb shell screencap -p /sdcard/shot.png; & $adb pull /sdcard/shot.png build\shot.png`

## Code map
- `scripts/main/Main.gd`: menu, sessions, pause and settings panels, quality presets, bench control
- `scripts/world/`: `WorldBuilder` (assembly, light, fog, presets), `PatnaMapBuilder`, `PatnaRoadGraph`
  (nodes and edges of the Patna map), `PatnaDrivable` (road area), `PatnaModularKit`, `MarineDriveBuilder`,
  `CityAndHighwayBuilder`, training and RTO builders
- `scripts/traffic/`: `CityLifeDirector` (spawn, routes, walkers), `TrafficAgent` (driving),
  `TrafficDirector` (registry, spatial grid), `GaliHazardAI` (people, animals)
- `scripts/bike/`: `MotorcycleBody` (physics), `Drivetrain`, `CockpitAnimator` (cameras, mirrors), `RiderModel`
- `scripts/ui/`: `CockpitHUD`, `HUDCustomizer`, `InputController` (touch, tilt), `DebugStatsOverlay`, minimap
- `tools/`: `build_apk.ps1`, `map_viewer.gd` (free fly and top view), `shot_spots.gd`, `blender/`, `textures/`

## Linux VM (only if working there instead of the PC)
Check first, install only what is missing: Godot 4.8 (`~/godot/`, from godotengine/godot-builds releases),
`xvfb mesa-vulkan-drivers` for screenshots (`xvfb-run -a godot --path . -s <script>`), Blender only to
rebuild models. APK install and phone testing happen on the Windows PC.
