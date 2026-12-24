# Bharat Moto Sim: playtest fix sprint (baseline commit 5295339)

HOW TO USE: "Follow RULES and do TASK A1 from docs/TASKS.md". After its report is approved, name the next task.
One task per message. The agent reads only the task you name.

---

## RULES (send with the first task; they apply to every task)

- Engine: Godot 4.8, GDScript, Mobile renderer, Android arm64. No rewrite, no new language, no engine change.
- Do not change bike handling (engine, clutch, gears, brakes, lean, steering). The player likes it.
- Do only the task in this message. No extra features, no refactors, no Phase 2.
- Before editing, read the files named and confirm the root cause. If the code differs from what is written
  here, say so and explain before changing anything.
- Line numbers are approximate. Locate code by function name and the quoted line.
- After editing, run all three tests using the commands in AGENTS.md and paste the real output.
- Never weaken or skip a test to make it pass. If you cannot measure something, say "not measured".
- One commit per task. Report: files changed, what changed, before/after numbers, what is still broken. Then STOP.

---

## TASK A1: load hitch and restart freeze

Symptom (phone): 5-10 s freeze on Play (Daldali free roam), and the same again on every Restart.

Root cause (measured, desktop headless):
- `scripts/world/PatnaMapBuilder.gd`, `_build_urban_canyon`: `parent.add_child(mod_col_body)` runs BEFORE
  the loop that adds ~2,800 CollisionShape3Ds to that body.
- Restart buttons in `scripts/main/Main.gd` (~lines 1210 and 1277) call `_start_session`, which tears the
  session down and rebuilds all five free-roam districts.

Do:
1. Move `parent.add_child(mod_col_body)` to after the double loop, before `commit_chunks`.
   Measured: buildings step 2998 ms -> 430 ms; free-roam start 3349 ms -> 774 ms.
2. Add `_restart_session()`. Keep the built world. Reset: bike to stored spawn, traffic, hazards (phase,
   triggered flags, start position), LessonManager state, HUD, audio. Store spawn/checkpoints/turn_zones
   from `build_world`. Signals must not be connected twice.
3. Use it for every Restart and Retry button. Changing lesson or district may still rebuild.
4. Add a loading screen; render one frame of it before the build starts.

Accept: restart < 500 ms on phone; 10 restarts in a row with no new nodes leaked and no duplicate
crash/coach messages. Report phone first-load time before and after.

---

## TASK A2: vehicle spawn churn (likely stutter source)

Measured: bike standing still for 10 s, `PatnaCityLifeDirector` and `MarineDriveCityLifeDirector` EACH
created 40 new vehicles. Marine Drive is 1.7 km from the player.

Root cause: `scripts/traffic/CityLifeDirector.gd` spawns on a random edge anywhere in the district;
`_recycle_far_vehicles` frees anything beyond 220 m twice a second and spawns replacements.

Do:
1. Object pool. Allocate all vehicles during loading. No `TrafficAgent.new()` / `instantiate()` in gameplay.
2. Reposition only onto edges 60-200 m from the player, preferably out of view. Cull beyond 230 m.
3. Districts farther than 400 m from the player: director, agents, hazards and `_process` fully off.
4. Re-register / unregister with TrafficDirector correctly when pooling.

Accept: 0 new TrafficAgents after warm-up over a 60 s run; visible traffic near the player not reduced.
Report phone average FPS and worst frame time before and after.

---

## TASK A3: solidity (clipping through vehicles, cows, objects)

Root cause:
- Vehicles and hazards are on collision layer 2; the bike (`MotorcycleBody`, RigidBody3D) has mask 1.
  Verified in an isolated Jolt test: with mask 1 the body passes through; with mask 1|2 it stops.
- `_spawn_deco` (PatnaMapBuilder) creates no collider, so sitting cows, stalls, parked scooters, poles,
  flex boards and tree trunks are ghosts.
- Vehicles have mask 1, so they pass through each other.
- Walkers are plain Node3D (no physics).

Do:
1. In `MotorcycleBody._ready` set the mask to include layers 1 and 2.
2. Re-tune `_on_body_entered`: solid contact plus the manual impulse must not double-bounce or launch.
   This is the only allowed change in the bike script.
3. Simple box/capsule colliders for the deco types above, in one shared StaticBody3D per district.
   Add all shapes FIRST, then add the body to the tree (see A1).
4. Vehicles: same-lane following distance and junction yield, so they queue instead of overlapping.
5. Walkers: cheap distance check against the bike (crash/coach event, walker steps back).

Accept: bike cannot pass through car, auto, bus, moving cow, sitting cow, tree at 5, 20 and 50 km/h;
0 vehicle pairs closer than 1.2 m over 60 s; no traffic deadlock after 5 minutes.

---

## TASK A4: keep-left traffic (India)

Definition: `seg_right = seg_fwd.cross(Vector3.UP)` is the driver's right. A normal vehicle must satisfy
`dot(position - road_centreline, seg_right) < 0`.

Root causes (verified):
- `CityLifeDirector`: `lat` / `lx` sign puts the spawn leg on the right.
- Those agents have 2 waypoints and `loop_path = true`, so they return along the SAME line.
- `PatnaMapBuilder._populate_graph_traffic_and_hazards`: loops with positive `offset` are on the right.

Do:
1. Patna, marine_drive, city_arterial: `var lat := -lane_side * ...` and `var lx := -lane_side * ...`
   (keep the existing `if lane_side < 0.0` reversal).
2. Give two-way edges a 4-point circuit: out on one half, back on the other (shift = drive_right * 2 * |lat|).
   One-way carriageways: no return leg; recycle through the pool at the end.
3. Graph loops: always offset left (`- normal * absf(lat_off)`), using the average of the incoming and
   outgoing segment normals at each node so turns do not cut across the centreline.
4. Overtake, yield, weave and avoid offsets must not push a normal vehicle across the centreline.
5. Smooth U-turns only at dead ends and junctions, never mid-road.
6. Audit CityAndHighwayBuilder, MarineDriveBuilder, TrafficDirector. Roundabouts circulate CLOCKWISE.
7. Keep intentional `wrong_side` hazards, rare.

Reference: items 1-3 in a test copy cut wrong-side samples on Patna roads from 49% to 17%. The rest needs
items 4-5.

Accept: new test samples every normal vehicle each second for 60 s, excluding 8 m around junctions:
wrong-side samples < 2% in every district.

---

## TASK A5: trees on the road

Root cause: the park cluster loop at the end of `_populate_living_patna_props` places trees with no road
check. Found trunks on Rajendra Path W near (-219,226), (-213,223) and Park Rd near (128,-86).
The roadside tree condition also lets a tree skip the road check if it is inside a park.

Do:
1. Every tree placement (GLB and `_append_tree`) requires `_min_dist_to_roads(p, segs) > canopy_radius`.
2. Fix tree models: canopy blobs look detached from the trunk. Trunk must reach into the canopy, with
   2-3 visible branches. Stay within the triangle budget.

Accept: automated check finds 0 trunks or canopies over any road; one screenshot of each tree type.

---

## TASK A6: upside-down landscape

Root cause: `project.godot` has `window/handheld/orientation=0` (fixed landscape).

Do: set it to 4 (sensor landscape). Check tilt steering in `InputController.gd` in BOTH orientations on a
real device; calibration (`gyro_zero_roll`) must survive or reset on flip.

Accept: screen flips with auto-rotate on; tilting right steers right in both.

---

# BATCH B: world believability (only after all A tasks pass on the phone)

## TASK B1: voids and old box buildings
Measured: 7% of sample points on shop roads (10% on non-shop roads) have no collidable building within 8 m.
Cause: skip rules and end margins in `_build_urban_canyon`; behind them, the legacy `PatnaBuildingsMM` boxes.
Do: fill gaps with kit modules, compound walls, gates or fenced vacant plots. Replace the legacy boxes with
a low-LOD back row from the kit. Keep real junction openings and parks open.
Accept: top-down before/after images; no view from road level to bare terrain or old box assets.

## TASK B2: shop open/closed
Cause: `mod_bldg_count % 3 != 0` (also `total_buildings % 3` in `tools/build_daldali_slice.gd`) is a fixed
pattern; roads with `has_shops=false` are 100% shutters.
Do: seeded random, 80% open / 20% closed, max 2 closed in a row. `has_shops=false`: residential ground floors
(doors, grilles, gates). Re-bake the slice scene.
Accept: print open/closed counts per road.

## TASK B3: shutter variety
Do: 6-8 designs in one atlas, including hand-painted Hindi/English ads, some faded or rusty. Choose per
instance with MultiMesh custom data and a small shader, so draw calls do not grow.
Accept: no two identical shutters side by side; draw calls unchanged.

## TASK B4: open-shop interiors
Do: in the Blender kit, bake vertex-colour AO so floor, back wall and corners are clearly darker than the
front step; soft contact shadow where wall meets floor. No runtime lights.
Accept: close-up before/after at day and dusk.

## TASK B5: roads and ground
Do: all roads get the variation the hero slice has: dust/sand at both edges, patches, cracks, tyre tracks,
via vertex colour or splat shader (not Decal nodes). Fix base terrain UV/texture: it reads as striped planks.
Accept: screenshots from 5 different roads that do not look identical.

## TASK B6: distance haze
Cause: exponential fog (0.0009-0.0014) is only about 16-23% opaque at the 190 m `LOD2_END`, so buildings pop.
Do: in `WorldBuilder.apply_shared_environment` use `FOG_MODE_DEPTH`, begin ~60 m, end just before the cull
distance, colour matched to the sky horizon. Tune per time of day. Verify on device.
Accept: ride a long straight road; no visible building cut-off line.

---

## BUDGETS (every task)
< 500 draw calls, < 350k triangles, >= 30 FPS on the phone in rider view. Report measured numbers.
