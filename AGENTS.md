# AGENTS.md: project memory for Bharat Moto Sim

Any AI agent working on this repo: read this file fully first, then `docs/TASKS.md`.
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

## SETUP CHECK (do this once, before any task, then STOP and report)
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
- Change bike handling, engine, language or renderer.

## State on 2026-12-24
- Baseline commit: 5295339 (modular Patna kit deployed map-wide).
- Visual overhaul Phase 0 to 1B.1 done. Phase 2 NOT started; do not start it.
- Owner's phone playtest found: stutter, 5-10 s load and restart, clipping, wrong-side and chaotic traffic,
  voids beside roads, old box buildings, trees on road, weak haze, plain roads, repetitive shutters and shop
  open/closed pattern, bright shop floors, no upside-down landscape.
- Fix tasks with root causes: docs/TASKS.md. Next: TASK A1 (not started).
- Budgets: < 500 draw calls, < 350k triangles, >= 30 FPS on phone, rider view.

## Session log (append after every task)
Format: date | task | commit | what changed | measured before/after | still broken | next step
If you are about to run out of quota, write this entry first, including any half-finished edit.
- 2026-12-24 | TASK A1.1 | 43ba098 | Moved parent.add_child(mod_col_body) after the ~2,800 CollisionShape3D loop in PatnaMapBuilder._build_urban_canyon (before commit_chunks) | Tests passed (run_tests, test_patna_graph, test_marine_drive_graph); phone first-load/restart timing pending owner playtest | Restart still rebuilds all districts; no loading screen yet | Owner times Play & Restart, then TASK A1.2
- 2026-12-24 | PERF log & phone timing | cae77ec | Restored PatnaMapBuilder.gd (kept 43ba098), applied perf-timing.patch (debug-only PERF marks), rebuilt & installed APK on 22101320I (Adreno 642L), tested Free Roam > Daldali Ride Now + Restart (4-Finger Claw; single-touch adb revved to ~8k RPM in 1st gear at 0 km/h, could not ride 20-30 m via adb alone) | 1st load: TOTAL_start_session=2555.6 ms (build_world=2435.8, zone_daldali=1417.3, daldali_buildings=836.5, frame_1..10=2151.5, total~4.71 s); Restart #1: TOTAL=1458.3 ms (build_world=1356.5, zone_daldali=798.0, daldali_buildings=516.6, frame_1..10=2058.7, total~3.52 s); Restart #2: TOTAL=1330.4 ms (frame_1..10=2033.7, total~3.36 s) | Restart still rebuilds all 5 districts (~1.3-1.5 s CPU + ~2.0 s frames 1-10, fails <500 ms target); frame_4..frame_8 consistently stall ~172 ms each before dropping to 37-49 ms at frame_10; no loading screen yet | TASK A1.2 (_restart_session keeping built world)
