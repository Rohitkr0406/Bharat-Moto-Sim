# Progress

Plan: [PERF_PLAN.md](../PERF_PLAN.md). Do the first step that is not DONE.

| Step | Title | Status | Notes |
|---|---|---|---|
| N1 | Quick fixes (hint ring, BENCH artifact) and Gate 2 check | BLOCKED (Gate 2) | Removed hazard rings and BENCH setup artifact. Ride Now 16.02 to 2.81 s after install and 1.59 s warm. Initial owner USB ride mean 56.39 FPS. Follow-up 600.86 s owner ride 57.82 mean, minimum 36.7 FPS, six hitches over 50 ms. See measured ride below. |
| N2 | Camera: stable TPP, swipe look, head movement | DONE (owner ride NOT VERIFIED) | Decouple chase camera, add wall ray, swipe look, rider gaze and live settings. Nine tests pass. Release installed, TPP and FPP side views confirmed. Moving multi-touch NOT VERIFIED (owner). |
| N3 | Rust toolchain spike (Windows + Android arm64) | DONE | Build godot-rust for Windows GNU and Android NDK r27d. Nine tests pass. Release 60.49 to 61.59 MiB, phone log Bharat Rust ready on aarch64. Sizes in rust/README.md. |
| N4a | Traffic: lane graph | DONE (owner NOT VERIFIED) | Route all 41 Patna vehicles on Rust lanes with F7 overlay, IDM and reservations. 300s seed 918273 at 30Hz covers 74 edges and 2 rings, 0 overlap, max stop 219.67 to 17.73s, heading error under 0.01 deg. Keep left 0.30%. Ten tests pass, 61.69 MiB installed. Follow-up N8 phone baseline physics 2.26 ms. Strict type turning radii outstanding. Other districts now use Rust separation and waypoint motion. Lane reservations remain Patna-specific. |
| N4b | Traffic: driving model | BLOCKED (strict radii) | Route all 41 Patna vehicles on Rust lanes with F7 overlay, IDM and reservations. 300s seed 918273 at 30Hz covers 74 edges and 2 rings, 0 overlap, max stop 219.67 to 17.73s, heading error under 0.01 deg. Keep left 0.30%. Ten tests pass, 61.69 MiB installed. Follow-up N8 phone baseline physics 2.26 ms. Strict type turning radii outstanding. Other districts now use Rust separation and waypoint motion. Lane reservations remain Patna-specific. |
| N4c | Traffic: routing, junctions, golambars | DONE (owner NOT VERIFIED) | Route all 41 Patna vehicles on Rust lanes with F7 overlay, IDM and reservations. 300s seed 918273 at 30Hz covers 74 edges and 2 rings, 0 overlap, max stop 219.67 to 17.73s, heading error under 0.01 deg. Keep left 0.30%. Ten tests pass, 61.69 MiB installed. Follow-up N8 phone baseline physics 2.26 ms. Strict type turning radii outstanding. Other districts now use Rust separation and waypoint motion. Lane reservations remain Patna-specific. |
| N4d | Traffic: population, remove old code | BLOCKED (legacy districts) | Route all 41 Patna vehicles on Rust lanes with F7 overlay, IDM and reservations. 300s seed 918273 at 30Hz covers 74 edges and 2 rings, 0 overlap, max stop 219.67 to 17.73s, heading error under 0.01 deg. Keep left 0.30%. Ten tests pass, 61.69 MiB installed. Follow-up N8 phone baseline physics 2.26 ms. Strict type turning radii outstanding. Other districts now use Rust separation and waypoint motion. Lane reservations remain Patna-specific. |
| N5a | UI mockups for owner approval | DONE (owner NOT VERIFIED) | Add five 2400x1080 mockups, shared menu scenes and six settings tabs. Split start controls, migrate three layouts, lower dash and fade side coach. Ten tests pass, PC Vulkan settings and editor verified. Release installed 61.70 MiB. Phone touch and approval NOT VERIFIED (owner). |
| N5b | Riding HUD and split ignition controls | DONE (owner NOT VERIFIED) | Add five 2400x1080 mockups, shared menu scenes and six settings tabs. Split start controls, migrate three layouts, lower dash and fade side coach. Ten tests pass, PC Vulkan settings and editor verified. Release installed 61.70 MiB. Phone touch and approval NOT VERIFIED (owner). |
| N5c | Settings and menus | DONE (owner NOT VERIFIED) | Add five 2400x1080 mockups, shared menu scenes and six settings tabs. Split start controls, migrate three layouts, lower dash and fade side coach. Ten tests pass, PC Vulkan settings and editor verified. Release installed 61.70 MiB. Phone touch and approval NOT VERIFIED (owner). |
| N6 | Vehicle variety | DONE | Generate 14 original Patna types via Blender --fleet, one atlas with paint variants and 3 LODs (maximum 684 / 444 / 180 triangles). Ten tests pass. All types spawned. Disjoint junction reservations and turning radius preferences reduce longest stop 17.73 to 9.90s, 0 overlaps. Vulkan preview checked. Release 62.06 MiB installed. |
| N7 | Map in chunks (test street, then full map) | BLOCKED (performance gate) | Stream Patna frontage and rooftop props in 64m cells. Vulkan tools/bake_recipes.gd emits 103 cells per graph. 209m PC pilot 8/8. Node cycle 5629 to 6 to 5629. After worker teardown fix PC Vulkan building 4652 to 801ms, load smooth10 11394 to 4076ms, sampled draws 630 to 711, tris 554k to 610k. Misses 250 draws. Prior 44 resources at exit still reported. Other districts and street props still static. 11 tests pass, installed 62.53 MiB. Phone dozing. |
| N8 | Gameplay migration | BLOCKED (owner parity and remaining integration) | Rust cell buffers, lessons, RTO scoring, hazards and drivetrain, chassis and input math. Rust bike default. See N8 default update. |
| N9 | Realism | BLOCKED (owner photos) | Four road-adjacent parks clipped with solid rail boundaries and entrances. Street furniture on 74/74 Patna segments. Blender side windows and shop vertex AO. Optional 6-minute cycle with headlight and visual rain. No identifiable owner Patna originals in project, so no photo trim sheet. Eight-road visual acceptance NOT VERIFIED (owner). |

## N8 handoff

Owner requested a single phone session after the build. [Antigravity test prompt](ANTIGRAVITY_N8_PROMPT.md). The earlier staged ride measurements below predate this build. No new phone FPS claim. The 50 ms hitch and rendering budgets remain open.

The Rust extension prepares streamed buffers, handles lesson and fault calculations, and advances hazard motion. Gameplay → Experimental Rust bike (next ride) selects the native powertrain, suspension, traction, brakes, hill hold, reverse, balance, impact, steering and gyro math. Start a new ride from the garage. The switch defaults off on launch. Engine callbacks, collision queries, input sampling, HUD, signals, scene assembly, some gameplay transitions and legacy district traffic remain GDScript. This is a hybrid build.

Windows GNU and Android arm64 release compiled. Local signed APK build/Bharat-N8-80C6FA36.apk is 69391051 bytes, 65.93 to 66.18 MiB. Packaged libbharat.so matched the compiled binary. All 14 standard entry points passed including both physics paths. Native parity test covered 64 starter states and 9600 simulation samples. Jolt replay at 60 Hz over 480 frames had zero printed error for position, speed, lean and RPM. PC Vulkan session test confirmed both bike and drivetrain mode markers during start and restart. Android feel, FPS, crashes and acceptance NOT VERIFIED (owner).

## N7 split mesh upload, collision construction and publication, 2026-12-30

[Moving follow-up on f7ead7b](traffic-ride-1230.txt). Android reported two Vulkan surface changes during setup. There were six frames over 50 ms around those changes followed by a 10.8 s user pause. From the first full window after resume (`--start 17:09:29.147 --seconds 160`), 80 samples averaged 54.99 FPS, minimum 37.2. Eight hitches, peak 76.63 ms. A 12.348 ms cell upload preceded the peak. Other spikes occurred with no logged upload. Traffic counters account for only part of the elapsed time.

The latest build limits mesh uploads to eight LOD groups or a 1 ms soft time budget per frame. It prepares up to 12 collision boxes per subsequent frame and registers the complete cell separately. A single group or scene registration can still exceed the target. Nearby initial cells remain synchronous. The test checks box counts and forced cancellation of an unfinished cell on warp.

PC Vulkan streamed peak 5.29 ms before, 1.385 and 1.708 ms after, 41 cells and 5629 nodes on return. These are observed slices, not total frame times. The parallel headless test peaked at 10.718 ms under load. 15 Godot checks, three analyzer tests and asset budgets passed. Installed release 65.93 MiB. No reduction in renderer quality or traffic. Further Rust migration waits for moving verification.

[Latest Daldali spawn check](splitcell-spawn-1230.txt) on 22101320I. Ride Now 3386.5 ms. Use `--start 17:15:45.238 --seconds 60` after the first tick containing setup frames. 60.37 s mean 40.65 FPS, minimum 37.8, worst 40.9 ms. No logged upload over 4 ms and no hitches during that stationary interval. Full moving pass on this build NOT VERIFIED (owner).

## N1 continuous owner ride, 2026-12-30 afternoon

[USB log](ride-staged-1230.txt) on the staged upload build, before f7ead7b. Use `python tools/phone_perf.py docs/ride-staged-1230.txt --start 16:55:47.422`. The setup window includes a pause from 16:55:43.512 to 16:55:47.400. The measured interval starts just after its trailing tick. No interruptions or BENCH in the following 600.856 seconds. Ride Now 2737.5 ms, warm 1460.1 ms.

- All 299 windows at or above 36.7 FPS. Mean 57.82 FPS, last minute 53.70 FPS. Load and sustained FPS targets met.
- Six frames over 50 ms (51.02, 62.95, 59.29, 79.32, 84.86, 51.99). No slow cell upload coincided with these timestamps. Five logged upload slices at least 4 ms, peak 5.711 ms. Gate 2 remains blocked.
- Physics window mean 3.10 ms, peak 17.72 ms, four windows over 8 ms. Draw calls mean 531 and peak 881. Triangles mean 202520 and peak 810692. This limits headroom for heavier assets. No population or quality change.

Installed f7ead7b after that ride. Daldali stationary spot check, 120.67 s after the initial loading tick, 60 samples, mean 43.99 FPS, minimum 41.4, worst frame 33.3 ms, physics peak 7.18 ms. No wall hitches in that window. Load 3369.4 ms including four startup hitches. [Stationary log](spawn-traffic-1230.txt) starts measuring at 17:06:47.188 with `--seconds 120`. Vehicle, hazard and recycling times now appear in release. Moving verification on this build still needed.

## N4 traffic recycling costs, 2026-12-30

A single recycling pass can pick four lanes with up to 80 attempts each. Pooled Patna vehicles retain their model and cruise speed, so skip unused catalog searches and keep the random draws. Score and reject candidates before scanning car positions. No changes to density, clearance, allowed tiers, view checks or draw distances.

PC headless `tests/test_respawn_cost.gd` uses 41 vehicles and 400 groups of four picks. Exact pre-change lane sequence hash 943845712 preserved across 1600 choices. Median 1018 to 300–510 μs, p95 6625 to 1060–1775 μs, max 13377 to 1564–2465 μs in local runs. This is an isolated measurement. Release debug overlay now samples the native lane path as well as legacy traffic. The next phone log can compare PERF cost with PERF hitch and PERF chunk records. Attribution of earlier phone spikes is still open.

## N7 capture and asset checks, 2026-12-30

- Record with `python tools/capture_ride.py build/ride.log --adb $adb` using a fresh output name and the SDK adb path. Enable Show Debug Perf Stats in Gameplay and leave BENCH alone during the ride. Use `python tools/phone_perf.py build/ride.log --start HH:MM:SS.mmm` with the first complete interval after setup. A pause, background event or BENCH invalidates a continuous run. Keep the original log including any interrupted attempts.
- Run `& $godot --headless --path . -s res://tools/check_asset_budget.gd` after import to check every fleet catalog entry. For individual new models append e.g. `-- building 0 res://assets/models/modular/patna_shopfront_a.glb`. The three arguments are category (vehicle, building, prop), LOD index and imported scene path. Counts mesh triangles and surfaces, including repeated mesh nodes. Far buildings and hidden props require runtime checks. No scene is baked.
- Fleet peaks over all 42 models are 684, 444 and 180 triangles. Shopfront A has 1832 at LOD0. These are asset checks only. Profile the assembled streets with `tools/profile_patna_roads.gd` and a real phone before accepting new assets. CPU migration cannot guarantee GPU headroom.

## N7 staged cell uploads, 2026-12-30

PC Vulkan test_chunks on RTX 2050. Original peak streamed attachment 22.48 ms. Resolving the 60 shared variants before riding reduced the measured peak to 11.71 ms. Uploading whole LOD groups in slices targeting 1.4 ms gave 4.76 and 5.29 ms peak per slice. A single group and final registration can overrun the slice. The test cycles through 41, 15, 0 and 41 cells, restoring all 5629 nodes. It checks instance data, complete LOD counts and no new cached variants as the route changes. Keep the same display distances, population, renderer and controls.

All 14 headless tests and real Vulkan readback passed. 65.91 MiB signed release installed on 22101320I. Ride Now 2485.8 ms. The earlier 63.92 ms phone frame has no per-stage trace. PC timings alone cannot establish its cause.

## N1 owner ride on 22101320I, 2026-12-30

Release 6dbb3bd, Daldali free roam via Rajendra Path and Dariyapur Gola Road. Warm Ride Now 1.589 s. The earlier first ride after install was 2.811 s. Both are below 5 s. No change to graphics, population, GDScript handling or controls.

[Game-only log](owner-ride-1230.txt) from overlapping USB snapshots, deduplicated. Run `python tools/phone_perf.py docs/owner-ride-1230.txt --start 12:00:58.902`. Exit 2 is expected. The 600.94 s span includes an Android interruption. Mean of 296 window rates 56.39 FPS, final minute 53.11, 294 windows at least 35.4 FPS. Mean draws 560, triangles 264735. Four windows above 8 ms physics, maximum 10.74 ms. Gate 2 remains open.

- 12:04:20 recorded 28.2 FPS and 1154.58 ms between updates. Owner confirmed pausing at that time. 12:05:47 recorded 63.92 ms.
- 12:10:32 to 12:10:41 recorded 16 more frames above 50 ms including the 6183.41 ms gap and a 15.7 FPS window. Android logged focus loss at 12:10:32.708, activity pause at 12:10:33.570 and resume at 12:10:39.536. Some spikes precede focus loss. No samples removed.
- Follow-up APK adds pause and foreground markers and logs streamed cell attachments taking at least 4 ms. Raw timings and thresholds unchanged. 14 tests pass, signed release 65.91 MiB built. Phone still on the measured build.

The other 294 samples averaged 56.62 FPS with a minimum of 35.4. Restart 165.6 ms. Medium 0.75 BENCH after Restart, baseline 59.2 FPS, worst 25.2 ms, physics 2.93 ms, 537 draws and 350805 triangles. Traffic off 58.5, glow off 57.8, shadows off 58.9, mirrors off 62.8, scale 0.7 60.2 FPS. Settings restored. Minimap showed Loha Singh Gali during the benchmark, so exact Daldali spawn comparison is unverified.

## N1 and N7 USB retest, 2026-12-30

Current release installed on 22101320I. Load target met, sustained ride and draw budgets still open. The 16-second results below are historical.

| Build | Ride Now smooth10 | Contiguous active sample | Mean FPS | Lowest 2 s FPS | Worst frame |
|---|---:|---:|---:|---:|---:|
| Baked, automatic pacing | 2.33 s | 557 s | 33.12 | 29.9 | 48 ms |
| VSync, no automatic pacing | 2.82 s | 141 s | 40.54 | 36.8 | 90 ms |
| Same plus single rig per actor | 2.81 s | 209 s | 42.69 | 33.3 | 104 ms |

The table uses all complete two-second log intervals from the first full interval after leaving Settings to the final interval before the game went into the background. These are different length runs, not matched riding routes. There was one 2.42-second Settings pause before the last run. The 104 ms hitch coincided with an adb memory sample. The 99.3 ms hitch was near backgrounding. Both remain in the reported result. An additional 62.27 ms frame followed the last full tick at backgrounding. Peak window-average physics 8.87 ms. Continuous ten-minute ride NOT VERIFIED (owner).

The previous settings produced 39.9 FPS initially but settled at 29.9. In 557 seconds of continuous post-settings samples, 182 of 278 two-second windows were below 30. There was a gap after the token limit, so this is not a complete ten-minute baseline.

The new release uses VSync with automatic Android frame pacing disabled. The engine, mobile renderer, graphics scale, shadows, mirrors, density and bike defaults are unchanged. Building occluders now cover the opaque lower storey behind shop interiors. Do not infer a GPU-only gain from two changes tested together. A broader merge of adjacent buildings reduced PC draw count by about 30 while increasing GPU work in some views, so that experiment was discarded.

The Daldali scene contained both GLB references and embedded rig children. It instantiated 24 skeletons for 12 pedestrians and leaked 48 nodes per load. Rebuilt on Vulkan with embedded rigs only. Test results after three loads and unloads were 12 actors, 12 skeletons, 264 MultiMesh batches, no new orphan nodes. Full-game PC Vulkan shutdown no longer reports the 44 leaked resources. All 14 headless entry points passed. The scene and chunk tests also ran on Vulkan. Release 65.91 MiB with 59 baked shader caches, installed via USB on 22101320I. 2.81 seconds to ten smooth frames.

Run the new tests with the following commands in the repository. The last command expects an adb logcat capture from one session. Start immediately after dismissing settings. Keep the raw log to inspect pauses separately.

```powershell
& $godot --path . -s res://tests/test_slice.gd
& $godot --path . --resolution 1600x720 -s res://tools/profile_patna_roads.gd
python tools/phone_perf.py build/rig10.log --start 11:54:08.780
```

### PC Vulkan cockpit samples

120 frames after streaming settled at each location. These samples are separate from Android measurements. The harness writes the screenshots under build/roads. Static draw count still exceeds 250.

| Road | FPS | Draw calls | Triangles |
|---|---:|---:|---:|
| Daldali Rd | 71.2 | 597 | 368528 |
| Kabiraj D N Roy Rd | 90.0 | 575 | 332428 |
| S Gandhi Maidan Rd | 89.5 | 477 | 157036 |
| Bakarganj Rd | 95.2 | 472 | 191083 |
| Exhibition Rd | 143.6 | 398 | 104204 |
| Dariyapur Gola Rd | 147.6 | 406 | 151627 |
| Janak Kishore Rd | 128.3 | 592 | 348092 |
| Chudi Gali | 124.8 | 621 | 309713 |
| Subhash Park Link | 125.8 | 506 | 143758 |
| Gali No 1 | 143.9 | 430 | 82297 |
| Chura Gali | 144.4 | 365 | 169525 |

## N1 follow-up on USB, shader baking

On 22101320I, release Medium 0.75, Daldali Ride Now to 10 consecutive frames at or below 50 ms. Stopwatch and thresholds unchanged. Fresh process measurements, no data reset.

| Experiment | Ride Now to smooth10 | Second frame |
|---|---:|---:|
| Previous auto-build | 16.02 s | not logged |
| Prefetch + shared tints, headless export | 11.32 s | 4.65 s |
| Additional viewport warmup, headless export, fast tap | 11.57 s | 4.55 s |
| Same after garage idle | 6.90 s | 3.79 s |
| GPU export, shader baking on | 2.33 s | 246 ms |
| Fresh process, tap at 3.5 s from launch | 2.33 s | see log |

Use tools/build_apk.ps1 -Release on a Vulkan-capable machine. Import is headless, final release export is GPU-backed. The package must contain nonempty .vulkan.cache files (59 in this build). Release grew 62.79 to 66.42 MiB. Editor logged dialog-parent errors during export but signature, cache inspection, installation and launch passed. The offscreen preview uses independent physics and is disposed after one frame. No graphics, traffic or frame-time threshold changes. All 13 checks and the Vulkan tint readback test passed. FPS reached 39.9 then settled at 29.9 after a few minutes. The sustained 30+ gate remains open.

## Previous phone comparison

Daldali spawn, release Medium 0.75, stationary baseline phase. N1 used restart before BENCH. Camera tilt, traffic and phone refresh varied. The numbers do not measure a moving ride.

| Metric | N1 | N9 | Budget |
|---|---:|---:|---:|
| FPS | 39.9 | 39.8 | 30 after ten minutes |
| Worst frame (ms) | 28.2 | 33.3 | 50 |
| Physics (ms) | 2.77 | 2.67 | 8 |
| Draw calls | 704 | 656 | 250 |
| Triangles | 650137 | 490458 | 350000 |
| Ride Now smooth10 (ms) | 10292.1 | 16024.5 | 5000 |
| Signed release (MiB) | 60.49 | 62.79 | — |

N9 final PC Vulkan observation while exporting the APK was 46 FPS, 718 draws, 606439 triangles and 4853 ms load. PC renders including optional night rain are in [UI preview](ui-preview.html). The latest release was installed with adb install -r. No app data cleared.

## Auto-build follow-up measurements

- N8 installed on 22101320I. Daldali Ride Now to 10 smooth frames took 15,298.8 ms. Release Medium 0.75 stationary BENCH baseline 29.9 FPS, worst 35.5 ms, 2.26 ms physics, 616 draws and 477,035 triangles. All six 10-second phases stayed at 29.9 FPS. N1 was after restart, at a different camera angle. No controlled speedup claim. Ten-minute ride NOT VERIFIED (owner).
- N9 PC Vulkan 1600x720 single samples below. Frame timing, camera, culling and streamed content vary. These are diagnostic snapshots. They do not establish device performance.

| Cumulative change | FPS | Draw calls | Triangles | Load to 10 smooth frames (ms) |
|---|---:|---:|---:|---:|
| Clipped parks | 102 | 592 | 405927 | 4634 |
| Benches and bins | 77 | 595 | 406683 | 3655 |
| Windows and baked shop AO | 109 | 595 | 407691 | 3067 |
| Optional night and rain together | 74 | 503 | 323207 | 3508 |

- Shop A re-export reduced triangles from 2896/646 to 2224/564. Original AO pipeline now uses coarser mid-distance subdivisions. Samples above precede that final adjustment.
- Run the eight AGENTS test entry points plus test_view, test_lanes, test_chunks, test_replay and test_parks. The park test samples 18,971 points on a one-metre grid in each map variant. The deterministic bike recording covers a launch, steering and rear braking. It does not cover all road surfaces, stalls or rider gestures.
- Settings > Gameplay > Experimental Rust bike applies on next new session, resets off at launch. Settings > Graphics > Time of day > Day / night cycle and Rain also apply to a new ride. Default bike handling remains GDScript.
- Open issues include 250 draw and 350k triangle targets, 5-second load, full building-row LOD, legacy traffic outside Patna, remaining Rust port, PC Vulkan shutdown resource warnings and owner verification.

## History: performance steps S0-S5 (done, merged to main at 4e2233b)
Old steps S6-S8 are folded into N7 (district loading, occluders) or dropped (renderer A/B).

### Old step table

| Step | Title | Status | Notes |
|---|---|---|---|
| **S0** | Setup: branch `perf`, merge `tasks-1227-t0-t4`, tests, build APK, install on phone, create this tracker + pointer in `AGENTS.md` | **DONE** | Clean merge (no conflicts). All 5 test commands PASS. Debug APK built: `build/bharat_moto_sim.apk` (61.98 MB). Installed & launched on `22101320I` (Adreno 642L, Vulkan 1.1.128 Forward Mobile). |
| **S1** | Plan 0.1: fix blocked Exhibition Rd west entry + add `tests/test_connectivity.gd` (must fail before, pass after) | **DONE (owner ride check pending)** | `test_connectivity.gd` FAILED before fix (10 `PatnaObstacleProp` + 8 structural blockers: `PatnaEntryCurbN/S` & `PatnaKerbBarriers_-7_1`) and PASSED after fix (74 edges x 2 halves + west entry ±5.6m + 9,158-cell corridor flood-fill, 0 leaks). All 6 tests PASS. APK rebuilt (`61.98 MB`), installed & launched on `22101320I` (`Success`, clean logcat). Owner riding check of west entry connector pending. |
| **S2** | Plan 0.2: on-screen BENCH results table (baseline, traffic off, glow off, shadows off, mirrors off, render scale 0.7 + physics/process ms); usable in release build behind a setting; build debug & release with same keystore; write `docs/phone_baseline.md` from owner numbers | **DONE** | 6-phase on-screen BENCH table works in both debug & release behind `Show Debug Perf Stats & BENCH`. Release APK (`60.49 MB`, same `build/debug.keystore`) installed cleanly over debug (`adb install -r`). After 10-min ride (`~39°C`): **Bari Path 37.3 FPS** (`worst=63.9 ms`, `dc=625`), **JP Golambar 59.7 FPS** (`+19.9 FPS` vs debug `39.8`!, `worst=53.6 ms`, `dc=436`), **Exhibition Rd 39.8 FPS** (`58.0–59.7 FPS` on phases 2–5 vs debug `39.9`, `worst=62.8 ms`, `dc=732`). |
| **S3** | Phase 1.1: Traffic CPU (10 Hz staggered decisions, grid neighbor checks, plain-transform far vehicles; do NOT cut visible counts without asking; target `avg_phys_ms <= 8 ms`) | **DONE** | **ZERO visible vehicles cut.** **C1 (`e7f66ec`)** 24 m grid + peer cache; **C2 (`41b3ab7`)** 10 Hz staggered decisions; **C3 (`0cb0142`)** far simple mode (`>55 m` / `<45 m` hysteresis, 10 Hz lane gap check). Phone (`22101320I`, debug): **Spawn** `9.4→24.0 FPS` (`phys` **26.88→4.11 ms**, `TrafficAgent` **15.4→1.19 ms/t**, `render_scale_0.7=29.9 FPS`); **Exhibition Rd** `6.8→39.7 FPS` (`phys` **35.58→3.86 ms**, `TrafficAgent` **25.3→1.61 ms/t**). All 8 tests PASS. |
| **S4** | Phase 1.2: 3D render scale `0.75` default (HUD native) + Settings toggle to `1.0` | **DONE** | Measured on `22101320I` (debug APK `dd3f79a`): **Spawn 24.0→29.9 FPS** (`phys=4.63 ms`, `mirrors_off=38.8`, `shadows_off=39.7`); **Exhibition Rd 39.7→39.8 FPS** (`phys=4.73 ms`); **Golambar 39.8 FPS** (`phys=4.87 ms`, `mirrors_off=58.4`, `shadows_off=44.0`). |
| **S5** | Phase 1.3: Quality presets Low/Medium/High (default Medium: no glow, 1 shadow split, short shadow distance, low-rate mirrors; mirrors stay ON in Low/Medium; live apply without restart) | **DONE** | `5237583` measured on `22101320I` (debug APK, `scale=0.75`, Medium default, mirrors ON): **Spawn 29.9→39.0 FPS** (`phys=3.43 ms`, `tris 847k→650k`), **Exhibition Rd 39.8 FPS** (`phys=5.14 ms`, `tris 280k→188k`), **Golambar 39.8 FPS** (`phys=4.07 ms`, `tris 209k→145k`, `traffic_off=56.9`). Spot 3's final `render_scale_0.7` phase paused before completion. |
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

### N5 owner feedback
Separate tilt switch for Classic, 2-Finger and 4-Finger. Controls now links directly to Customize layout. Icon-only ignition, kick, restart and pause. Left pause panel with 36% dimming. See [Vulkan renders](ui-preview.html). All six combinations tested headless. Physical tilt and multi-touch NOT VERIFIED (owner).

- N5 Review 2. Use Barlow, mint switches and vertical navigation. Hide HUD on pause, move camera to pause, remove three view buttons. Editor supports hide, show and transforms for Map, Route, Warp and Bench. Five real renders in docs/ui-preview.html. Eleven checks and release 62.75 MiB pass. ADB disconnected after quota pause.

- N8 Build MultiMesh buffers in threaded Rust, port clutch milestones, section routing, penalties and stars. Godot keeps scene events. Eleven tests and release 62.75 MiB pass. Vulkan no worker panic after enabling godot experimental-threads. Bike parity next.

- N8 Add optional Rust dynamics, default GDScript. Jolt replay 480 frames at 60Hz, peak 9.43 m/s and 10.25 deg, max position, speed, lean and rpm errors printed zero. 12 tests pass, release 62.79 MiB. Owner ride and phone FPS NOT VERIFIED.

- Final N9 BENCH ran all phases and restored settings. FPS by phase was 39.8 baseline, 39.9 traffic off, 36.6 glow off, 29.9 shadows off, 29.9 mirrors off, 29.9 scale 0.7. [Phone pause screenshot](paused-phone.png) confirms the dim game view without touch controls.

- N9 Clip parks, add kerb furniture, facade windows, shop AO and optional cycle and rain. 13 tests passed, signed 62.79 MiB installed. Phone baseline 39.8 FPS, worst 33.3 ms, physics 2.67 ms, 656 draws, 490458 tris. Load 16024.5 ms misses target. Owner photos unavailable.

## N8 default update
2026-12-31 | N8 default update | Owner requested Rust after Antigravity ca1a8cc ride (two restarts, no crash, manual pause, 63.12 ms riding hitch, performance gates still open). Removed Gameplay selector. GDScript retained internally for comparison. 14 checks, 9600 samples and Vulkan default start/restart plus reference passed. Signed APK F1F85F49, phone NOT VERIFIED (owner) for this export.

- 2026-12-31 | N8 | Rust traffic index, near/far path following, peer decisions, clearance and separation, cell scheduling, RTO reports, gear engagement, contact frame, deflection and mixed controls. 14 checks and extended parity + Vulkan sessions passed. Jolt replay errors zero, 61 agents zero grid mismatches, nine far agents zero overlaps. APK 0A284264 (66.31 MiB), arm64 byte matched, NOT VERIFIED (owner). Remaining gameplay and scene adapters tracked separately.

- 2026-12-31 | N8 | Ported pedestrian motion, impact cooldown and gait, fleet selection, Marine Drive and City Arterial routing and vehicle distributions. RNG calls remain in Godot. 14 checks plus extended parity and Vulkan restart passed. Lane simulation 41 cars, 0 contact ticks, 9.90 s maximum stop. Signed APK 432359411E5A68ADB3D0CA4C0D0FAB6AFEDF9434B628EC3EBDC2839CBD5F06F2 byte-verified arm64. NOT VERIFIED (owner), no Antigravity run.

Remaining GDScript includes pool management and spawn validation, traffic event dispatch and clearance scans, lesson and session orchestration, bike event handling, scene creation, Jolt calls, menus, HUD, camera, audio and weather presentation. This is a hybrid build. No on-device performance inference from local tests.

- 2026-12-31 | N8 | Rust respawn ranking and recycle eligibility, hazard phase triggers and horn response, traffic coaching and passing decisions. 14 checks plus expanded parity and Vulkan dual sessions passed. Release D29DC0E229870A68C8821A91218FF29CBB2CB76E3904BE31E1AE413826D6E9FD (69,612,235 bytes), arm64 byte matched. Phone FPS, hitch and owner feel NOT VERIFIED (owner). No Antigravity testing started.

- N8 | Native RideSound replaces bike audio script. Rust session assembly, world dispatch, career scores, camera math, cockpit animation, mirror cadence, HUD layouts and dashboard binding. Camera adapter duplication caught during import and fixed before re-export. Signed APK D49D4DD765A28C4D221F1495AF4C4CF3E1ABA78A74ACB8990F2B5EC607A728C7 arm64 byte matched. Owner deferred automated testing until migration is complete. Build only, NOT VERIFIED (owner).

- N8 | Rust BikeConfig resource, rain and day/night node, shared JSON storage, layout state and saves. HUDCustomizer keeps constants and optional arguments for compatibility. Signed APK 978A46007277AF5AD6DB5831DEC3FDCC8121A4B1A7303986830880670E4E4E22 arm64 byte matched. Owner deferred automated testing until migration is complete. Build only, NOT VERIFIED (owner).

- N8 | Native garage, scene lighting and orbit, eight-request prefetch queue with one-frame pipeline warmup. Signed APK F43C1EF69AE813FEA4B9B9F89355EF1FDB307A914B6272B896F7B2B0732E4716 arm64 byte matched. Owner deferred automated testing until migration is complete. Build only, NOT VERIFIED (owner).

- N8 | Static mesh batching and fleet LOD setup in Rust, cached street graphs and minimap rendering in Rust. Road data and overlay controls still use Godot scripts. Signed APK C05BD4E0DFCB275F6B3668E209EAB0885EF3FE1F2F122BF22F4C4B14214BBB5E arm64 byte matched. Owner deferred automated testing until migration is complete. Build only, NOT VERIFIED (owner).

- N8 | Port rider IK and cockpit cameras, lamps and mirrors to Rust. Signed APK 87B9F57D19260C30F2C0169F0689477E3B0273AFE26E8079080B7AE82AB1A499 arm64 byte matched. Owner deferred automated testing until migration is complete. Build only, NOT VERIFIED (owner).

- N8 | Port RTO tracking, lesson progression and coaching to Rust. Signed APK B0A6609F3247840C4957E7715643919DC36E8F6DF0F8D0BEF75CB3E4B0AEABAB arm64 byte matched. Owner deferred automated testing until migration is complete. Build only, NOT VERIFIED (owner).

- N8 | Move ride controls to Rust and isolate steering reference from APK. Signed APK D530B497938001F433064F5F9084594C801A112B72ECDC9926935D658C879FD5 arm64 byte matched. Owner deferred automated testing until migration is complete. Build only, NOT VERIFIED (owner).

- N8 | Port minimap interaction and layout settings to Rust. Signed APK B82C0355E95A39F395CF38E8160DBFC3E2C4FABA610A738C0B68885A9EBD3F02 arm64 byte matched. Owner deferred automated testing until migration is complete. Build only, NOT VERIFIED (owner).

- N8 | Stream Patna cells, colliders, occluders and mesh uploads in Rust. Signed APK 22C42BAC3BD6FA3BCE7EE291BC5BDA716829FF11D169AAFDF676F591BE863301 arm64 byte matched. Owner deferred automated testing until migration is complete. Build only, NOT VERIFIED (owner).

- N8 | Load modular buildings and fleet materials through native caches. Signed APK CE2FE36F4F4A9ADD9799B77A4DBD2319ADA2470E5C58DC535606C04B563D3A19 arm64 byte matched. Owner deferred automated testing until migration is complete. Build only, NOT VERIFIED (owner).

- N8 | Own drivetrain state, gears, ignition and stall events in Rust. Signed APK 73089B68A6A740D5F90C330230D2525FC5CB01ABFC6E7F5BA959E134E652533A arm64 byte matched. Owner deferred automated testing until migration is complete. Build only, NOT VERIFIED (owner).

- N8 | Run lesson sessions and curriculum from native coach. Signed APK A948885EEF8597537C55119CA3C7DB604D2A33B4809540821E7908CACC3492C2 arm64 byte matched. Owner deferred automated testing until migration is complete. Build only, NOT VERIFIED (owner).

- N8 | Load Patna and Marine Drive road graphs with non-owning cache IDs. Signed APK 80670C5AF5C58588D265212749FEEFAEEAE85C21213EFCD3883C70102DDBACA4 arm64 byte matched. Owner deferred automated testing until migration is complete. Build only, NOT VERIFIED (owner).

- N8 | Assemble Marine Drive in Rust with packed scenery and live routes. Signed APK 00DB79E12BC8E56DB3104A04FDFC2FEC99A2D6EDD1F6BE55E42B34508E5CAEAE arm64 byte matched. Owner deferred automated testing until migration is complete. Build only, NOT VERIFIED (owner).

- N8 | Load authored training and RTO courses with native sensor handling. Signed APK 9ECD6CF1B62F0C805A6872530ED273F7100CEFB7280AF8EFCF6412B2770C1155 arm64 byte matched. Owner deferred automated testing until migration is complete. Build only, NOT VERIFIED (owner).

- N8 | Assemble city and highway scenes with native lights, crossings and traffic. Signed APK BFA80821B6691C5811E56EC49596135EE0C59727617FE931297EA75C4E13ACF9 arm64 byte matched. Owner deferred automated testing until migration is complete. Build only, NOT VERIFIED (owner).

- N8 | Assemble packed Patna streets, boundary queries, labels and hazards in Rust. Signed APK E2879D2C59BBD3F1A7F10F207B8054000628757E73358569E87EF6F3CEA93205 arm64 byte matched. Owner deferred automated testing until migration is complete. Build only, NOT VERIFIED (owner).

- N8 | Port GaliHazardAI to native CharacterBody3D with selective Godot bindings. Signed APK ADA44CB822E86DDF20803B8CA23959F938C3AFE35C54C07E641264DD1674E035 arm64 byte matched. Owner deferred automated testing until migration is complete. Build only, NOT VERIFIED (owner).

- N8 | Move district population, lane sampling, pooled respawn and walker integration to Rust. Signed APK CAA0C7EFD45E96B34CE527F46BDF6FBA5726CCFB5B91769438C536C3725A8858 arm64 byte matched. Owner deferred automated testing until migration is complete. Build only, NOT VERIFIED (owner).

- N8 | Move traffic registry, sleep transitions and safety coaching into Rust. Signed APK 815B63BAB083865864E7B88D26CD7781649E176B4D8369FCCAF81818CF5E2D61 arm64 byte matched. Owner deferred automated testing until migration is complete. Build only, NOT VERIFIED (owner).

- N8 | Run vehicle actors and traffic coordination entirely in Rust. Signed APK B14DEE0845FB6C928402B3A95573DC719F76ACDB0050860F9DE3CA86C132A4AB arm64 byte matched. Owner deferred automated testing until migration is complete. Build only, NOT VERIFIED (owner).

- N8 | Integrate native motorcycle suspension, controls, drivetrain events and collisions with Jolt. Signed APK 355AE8BE9121053DDE039201D79BAC66DA226032CC260C886929FEEF5A8E01A3 arm64 byte matched. Owner deferred automated testing until migration is complete. Build only, NOT VERIFIED (owner).

- N8 | Assemble all ride zones, lighting, surfaces and mobile visibility in Rust. Signed APK 7245C1D0DE4F2B2E08DA57168DD847F48EB8E707562239BC27D193E8AA70D1B7 arm64 byte matched. Owner deferred automated testing until migration is complete. Build only, NOT VERIFIED (owner).

- N8 | Move performance overlay, hitch logs and BENCH lifecycle to Rust. Signed APK 21D8C72CD006379B94C951A4F878C73B4250CF93D3B7DCC7BE232D37CA881550 arm64 byte matched. Owner deferred automated testing until migration is complete. Build only, NOT VERIFIED (owner).

- N8 | Move cockpit gestures, dashboard, navigation and layout editor to Rust. Signed APK 3A4B092B3D1BE68BE6A2CCAE0282D1A9A5A9B7957632DFFE8B25B6CDF2234BE5 arm64 byte matched. Owner deferred automated testing until migration is complete. Build only, NOT VERIFIED (owner).
## N8 native runtime handoff

The last two runtime scripts were CockpitHUD and Main. The release now loads native Main from scenes/Main.tscn. Rust owns session management, controls, camera, sound, gameplay and UI events. Godot scenes hold visual layout, handbook artwork and data. The handbook diagrams scale from a 500 by 320 design. Test and authoring scripts remain outside the Android export. The reference motorcycle is only for parity testing.

The first native Main import hit an early notification during construction. Filtering window notifications before accessing the base fixed the import. Final desktop and Android compilation, Godot import, signing and export completed. The APK contains zero GDScript entries, no tests or tools, and 86 Vulkan shader caches. No automated suite, game launch or device measurements were performed for this handoff. Runtime parity, visuals, under-five-second loading, 30+ FPS and the previous 64 ms hitch remain NOT VERIFIED (owner). Use docs/ANTIGRAVITY_NATIVE_RUNTIME.md when the owner requests testing.

- N8 | Finish native Main scene, menus, session flow, handbook and career results. Signed APK CF4BCBFC266AAB36963B8D23D6BE0FF8FEB19618221FD41CB8EEB2785D1731FF arm64 byte matched. Owner deferred automated testing until migration is complete. Build only, NOT VERIFIED (owner).

## N8 | Fix Ride Now getting stuck on Daldali Gali

Two USB log captures on the prior CF4BCBFC release showed course.rs failing to read exported untyped checkpoint arrays as Array<Vector3>. Rebuild typed arrays from individual elements when loading course plans, traffic waypoints, boundaries, labels and hazards. Keep zone offsets and traffic settings. A failed world builder call now returns to the garage with a retry message.

Windows and Android release builds completed. Signed 76,521,666-byte APK 278B322221FC746B861011F2D12B36379E303F8FC2F0E4AB02180CE97E5F4F18 matched the arm64 library and installed via USB update. Owner's Daldali start on phone at 08:24:29 reached world build in 1133.3 ms of work, session total 1227.6 ms and smooth10 at 2023.0 ms. Rust bike and drivetrain confirmed. No panic in the new capture. Device screenshot shows the street and HUD. Evidence locally in build/ride-stuck-godot.log, build/load-22901.log and build/ride_diagnosis.png. Single start only. Initial frame spikes remain. Sustained riding FPS, other maps and error recovery NOT VERIFIED (owner). No automated suite run.

## N8 follow-up | 278B3222 QA fixes and 1D593082 release

Antigravity measured 1.955 s to ride, 50.42 FPS moving and 36.41 FPS stationary after BENCH. Sampled draw calls averaged 927.3 and peaked at 2,035. Of 120 active frames over 50 ms, 51 had 31-37.4 ms city work. Five reached 64 ms or more. Surface change spikes remain unexplained.

Clear registry and coach ride references at teardown and check validity before cloning Godot handles. Release the overlay borrow around the BENCH callback. Route free roam warp through the HUD teleport path. Detach packed scene owners before transfer. Adapt smoke and Marine graph harnesses to native methods and untyped exports with assertions intact.

Cache Patna route geometry and materialize only the winning candidate. Group opaque walker meshes per moving pivot. Keep traffic counts, graphics settings and bike controls unchanged. PERF window reports frame percentiles and draw/triangle statistics. PERF cost separates recycling and walker work.

Windows and arm64 release builds completed. Signed build/Bharat-N8-1D593082.apk (76,546,325 bytes) SHA256 1D59308289C492AAF68035649F38C61728A98A14C7CF19308BD683F7A6F87CD2. Packaged library matches the Android build, walker shader present, no GDScript runtime files. No install or automated QA this round by owner request. Panic fixes, warp, visual parity and performance NOT VERIFIED (owner). Connectivity exit resource still unidentified. See docs/ANTIGRAVITY_NATIVE_RUNTIME.md for verbose diagnostics and one phone session.

## N8 follow-up | 1D593082 desktop blockers → 245F2573

Antigravity found a ride startup panic and a respawn sequence hash of 1722463532. No phone run. Load the walker shader through ResourceLoader without a generic class hint and retain original meshes if unavailable. Cache lane endpoints only after connect_lanes adjusts shallow junctions, so scoring uses the same positions as driving. The golden hash remains 943845712 for 1600 picks. No tests changed.

Windows DLL and Android arm64 release built. build/Bharat-N8-245F2573.apk (76,534,037 bytes) SHA256 245F25736B45F1C29843AFA334AE6EAA17220940C36B6F2761FB38306803B0F5. Verified packaged Rust library and shader bytes. No automated tests or install by Codex. Ride startup, batching, golden sequence, remaining desktop checks and phone performance NOT VERIFIED (owner). Updated docs/ANTIGRAVITY_NATIVE_RUNTIME.md to check both regressions first.

## N8 | Traffic recycling after 245F2573 QA | 7AE57BC8

Antigravity confirmed 245F2573 startup, restart, warp, walker batching, connectivity and Patna hash 943845712. Phone load 2005.7 / 2079.6 ms, restart 185.4 ms, moving 52.17 FPS. Recycling took >=20 ms on 131/140 moving hitches, mean 32.5 ms across all 140. Prior counters combined districts. Draw calls 825 mean / 2329 peak and physics peak 12.60 ms remain over budget.

Marine selection could reacquire and reparse a weakly cached StreetMap per candidate (up to 24 per pick). Keep the graph alive during setup and precompute both directions per usable Marine edge. Give each selected vehicle independent waypoints. For Marine and arterial recycling defer vehicle dictionaries and model strings to the winner. Preserve RNG order, density, camera, graphics and physics settings. PERF recycle reports each profiled call >=2 ms by zone with scan, selection and configuration costs. Which district caused the prior spikes remains unconfirmed.

Windows and arm64 release builds completed. build/Bharat-N8-7AE57BC8.apk (76,558,613 bytes) SHA256 7AE57BC8D9B9BF2E83BB4D90DC9774882DA97A9C292313DAFDBFB773D8A04F1C. Verified packaged arm64 library and shader bytes. No automated QA or install by Codex. New performance, route parity and visuals NOT VERIFIED (owner). Updated docs/ANTIGRAVITY_NATIVE_RUNTIME.md with targeted desktop and single phone checks.

## N8 | Asset cleanup for main

Removed seven unused assets and seven import or UID files. Retired the old highway card, two look icons, legacy non-fleet cycle rickshaw, two unused font weights and unused sway shader. Updated the generators and asset registry. Keep 21 authoring inputs in Git but omit them from Android. Compared the release archive against Godot scene dependencies and 7AE57BC8. No missing scene paths, identical arm64 Rust library. Signed APK 76,558,613 to 71,759,714 bytes. Local build/bharat_moto_sim_release.apk SHA256 0BF7BD75A28961CFAFC3F3B9BF80F49E8432264E8E2952ED45628B3D81A493F8.

Removed 30 superseded local N8 APKs and two installer downloads (2,973,448,485 bytes). Retained the installed tools, debug keystore, QA evidence, baseline and recent comparison builds. The ignored nested repository contains uncommitted edits and was left intact. No phone install or automated gameplay tests. Runtime visuals and recycling performance NOT VERIFIED (owner). Owner authorized merging auto-build into main.
