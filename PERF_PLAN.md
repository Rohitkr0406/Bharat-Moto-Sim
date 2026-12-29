# Bharat Moto Sim: master plan (updated 2026-12-29)

This is the current work list. Read AGENTS.md first. Track status in docs/PERF_PROGRESS.md.
It replaces the earlier performance-only plan. From docs/TASKS.md, only T5 (parks) and T9 (street life)
are still carried here (step N9); T6 (camera through walls) is in N2.

## Where we are (phone 22101320I, release APK, Medium, 0.75 scale, after a 10 min ride)

| Spot | At the start (debug) | Now |
|---|---:|---:|
| Spawn | 9.4 FPS | not measured on release (debug: 39.0) |
| Bari Path | not measured | 37.3 FPS |
| JP Golambar | not measured | 59.7 FPS |
| Exhibition Rd junction | 6.8 FPS | 39.8 FPS (58-59 in later phases) |

Gate 1 (25 FPS) passed. Gate 2 (30 FPS, no hitch over 50 ms, load under 5 s after 10 min) is NOT yet
confirmed: hitches and load time were not measured properly. Draw calls are 436-732.
Raw numbers: docs/phone_baseline.md.

## Owner's feedback (2026-12-29) and the causes found in the code

| Complaint | Cause (checked in code) | Step |
|---|---|---|
| Vehicles patrol one road and U-turn | `CityLifeDirector._sample_random_edge_spec` gives each vehicle a 4-point closed loop on ONE random edge | N4 |
| U-turn looks like a drift | The loop's end segment goes straight across the road; `look_at` snaps the heading to the steer target | N4 |
| No vehicles on golambars | Routes are trimmed at roundabout radius; nothing drives the ring | N4 |
| Some roads empty, some jammed | Edges are picked at random, not by length or coverage | N4 |
| Deadlock, clipping, jitter | No junction control; instance-id tie-breaks; `_separate_from_peers` pushes and back-nudges every tick | N4 |
| Red/amber ring under people and animals | `GaliHazardAI._ensure_hint_ring` / `_update_hint_ring` (coach hint) | N1 |
| TPP camera tips forward and down | `ChaseCam` is a child of the bike body, so it inherits suspension and slope pitch | N2 |
| Cannot look around | No free-look drag; camera only follows lean, steer and shoulder check | N2 |
| Speedometer and coach block the road | Both are top centre (`CockpitHUD._build_top_cluster_and_coach`) | N5 |
| Stand, key, kill, start are one block | One `IgnitionCluster` widget in `CockpitHUD._build_widgets` | N5 |
| Settings panel and UI are bad | `Main._build_settings_panel` and HUD built by hand in code | N5 |
| Little vehicle variety | 8 models; galis get no cars | N6 |

## Rules
- One step (or sub-step) per turn, then stop and report. Branch per step; merge to main only when the owner says.
- Keep bike handling and controls behaviour. Bike physics changes only in N8, behind parity tests.
- Engine stays Godot 4.8, renderer stays Vulkan Mobile. Language: gameplay code moves to Rust (godot-rust),
  as described below. No Bevy, Fyrox or Unity.
- Every step: run all tests, build, install on the phone, record FPS before and after. No claim without a
  measurement. Write "NOT VERIFIED" otherwise.
- A behaviour the owner asked to change may need its test changed (for example the hint ring). Say so in the
  report. Never weaken a test just to make it pass.

## Budgets
| Per frame, rider view, release build | Limit |
|---|---:|
| FPS after 10 min | 30 or more |
| Worst frame while riding | 50 ms |
| Load (Ride Now to smooth frame) | 5 s |
| CPU simulation (`physics_ms`) | 8 ms |
| Draw calls | 500 now, 250 after N7 |
| Triangles | 350k |

| New asset | LOD0 / LOD1 / far triangles |
|---|---|
| Vehicle | 5,000 / 1,200 / 200 |
| Building module | 2,500 / 600 / merged into block |
| Street prop | 600 / 150 / hidden |

## Steps

### N1: quick fixes and Gate 2 check
1. Remove the ring under pedestrians, animals and dogs. Keep the coach text. Update
   `tests/test_rto_coach_and_hud.gd`, which expects the ring.
2. Make BENCH not count its own setup in the first phase's worst frame.
3. On the release build measure: load time (Ride Now and Restart), every frame over 50 ms during a 10 min
   ride, and BENCH at the exact spawn spot.

### N2: camera (TPP and FPP)
- TPP: a camera rig that is NOT a child of the bike body. It follows position and yaw smoothly, keeps the
  horizon level (small optional lean), and pulls in when a wall is in the way (ray or sphere cast).
- Swipe on any empty part of the screen to look: yaw at least +-150 deg in TPP and +-120 deg in FPP, pitch
  about -35 to +45 deg. Only touches that no control has claimed; must work while holding gas and clutch.
- The rider's head (`RiderModel._head_pivot`) follows the look direction, within +-80 deg, torso helping
  a little beyond that.
- Return to forward after about 2 s while moving (setting to turn off). Look sensitivity setting.
Accept: braking and accelerating do not tip the TPP view; no view from inside a building.

### N3: Rust toolchain spike (do before N4)
- Add `rust/` with a godot-rust (`godot` crate) GDExtension with one tiny node, and `.gdextension` entries
  for Windows x86_64 (editor and tests) and Android arm64. Linux x86_64 too if the VM is used.
- Needs: rustup, target `aarch64-linux-android`, Android NDK, and MSVC build tools on Windows. Check what is
  installed, and tell the owner the download size before installing anything.
- Guide: https://godot-rust.github.io/book/toolchain/export-android.html
Also add `rust/target/` to `.gitignore`.
Accept: the node prints from Rust on the phone in a release APK, and tests still pass. If this cannot be
made to work, stop and report; N4 is then written in GDScript.

### N4: traffic rebuild (new code, in Rust)
N4a lane graph. From `PatnaRoadGraph`, build directed keep-left lanes per edge, a curved connector for every
allowed in-lane to out-lane pair at each junction, and a ring lane on each golambar (clockwise seen from
above, as in India). Show it in a debug overlay.
N4b driving. Vehicles follow lane curves by distance travelled: heading is the curve tangent (no sideways
slide), speed limited by curvature, each type has a minimum turning radius. Gap keeping with the
Intelligent Driver Model, including the player's bike.
N4c routing and junctions. At each junction pick a next road (never a U-turn, except at a dead end, on a
real turning arc). Junction reservation with stop lines and a time-out; ring traffic has priority on a
golambar. Narrow galis: passing places or one direction at a time; no buses or trucks there.
N4d population. Spawn by lane length so every road gets traffic; heavier on main roads. Recycle only out of
view and beyond 60 m. Then delete the old loop code and `_separate_from_peers`.
Accept (5 min simulation test): every edge and every golambar is used; no U-turn away from dead ends; no two
vehicles closer than their bodies; none stopped over 20 s; heading within 10 deg of movement; keep-left
test passes; `physics_ms` on the phone 8 ms or less with as many vehicles as now. Owner confirms on phone.

### N5: UI redesign (keep in GDScript / Godot Control scenes)
N5a design first: mockups of the riding HUD, pause, settings, main menu and garage at 2400x1080, shown to
the owner. No code before approval.
N5b riding HUD: keep the road clear (nothing in the top or middle centre). Small speed and gear cluster low
on screen near the handlebar; coach tips as a short toast at one side that fades. Stand, key, kill switch,
self start and kick each become their own widget that can be moved, resized and saved in the HUD editor.
Migrate saved layouts; keep the three control modes working.
N5c settings and menus: tabs (Controls, Graphics, Camera, Audio, Gameplay, HUD layout), large touch targets,
vertical scroll, changes apply at once. Build as `.tscn` scenes with one shared Theme.
Accept: every old setting still exists; every control usable by multi-touch; owner approves on phone.

### N6: Indian vehicle variety (low-poly now, better Blender assets later)
3-4 motorcycles (commuter, cruiser, sport, old-style), 2 scooters, 1 auto rickshaw, 1 e-rickshaw,
3 cars (small hatchback, sedan, SUV), plus the existing bus, truck and cycle rickshaw. Generate with
`tools/blender/build_indian_vehicles.py`, one shared material atlas, colour variants, riders on two-wheelers.
Original designs only: no real brand names or logos. A data table per type (model, size, speed, turn radius,
allowed road tiers, weight in the mix) so better assets can be swapped in later.
Accept: budgets hold; all types appear on the roads that allow them.

### N7: map in chunks (scale without growing cost)
- Grid of 64-96 m chunks. Each chunk is a small data "recipe": building module ids, transforms, seed,
  prop list, collision boxes. Generated by a tool from the road graph. Do not save MultiMesh data from a
  headless run.
- At runtime a worker thread builds only the chunks around the player (merged mesh or MultiMesh per
  material), frees far ones, and may cache built chunks in `user://`. Far chunks: low LOD block plus fog.
- Lane graph stays global (it is tiny); vehicles live only in loaded chunks.
- Occluders per building row.
- First one 200 m test street, measured on the phone, then the whole map, then delete the old generator.
Accept: load under 5 s, no hitch over 50 ms while riding across chunks, draw calls 250 or less, memory flat.

### N8: move the rest of the gameplay to Rust (one module per turn)
Order: chunk builder (if not already), lessons and violation tracking, drivetrain, then bike physics last.
For drivetrain and physics: record inputs at 60 Hz from the GDScript version, replay in Rust, and require
speed, position and lean within tight tolerances. Keep the GDScript version behind a switch until the owner
rides both and approves. UI code is the last candidate; ask the owner before porting it.

### N9: realism
Parks clipped to real land (old T5), footpath objects and street life on every road (old T9), windows and
detail on flat walls, trim-sheet textures from the owner's own photos of Patna, baked AO, day-night cycle,
later rain. Re-measure after each item.

## Ideas taken from the Payback 3 analysis
The teardown was supplied by the owner; it was not checked by us.

| Their idea (per the report) | What we do |
|---|---|
| Small kit of pieces, no stored world mesh | We already have a modular kit; store chunk recipes, not geometry (N7) |
| World built from seeds and rules on the phone | Deterministic chunk building from the road graph plus seed (N7) |
| Only nearby detail, aggressive LOD | Chunk streaming with LOD and fog (N7) |
| Repeating textures and rules for ground | Shared road and ground shaders, few materials (N7, N9) |
| Custom native engine | Not copied; heavy loops move to Rust inside Godot (N3, N4, N8) |

What not to copy blindly: a tiny install is not our problem (release APK is about 60 MB), and small size
does not by itself give speed or good looks. Generating everything on the phone costs load time and battery
(the report measured about 27 s on a first run), so cache what is built. Better textures and more variety
will make our app somewhat larger; that is fine.
