# Bharat Moto Sim: playtest fix list (owner playtest of 2026-12-27)

> OLD LIST (2026-12-27). Current work is PERF_PLAN.md. Kept for the screenshot evidence; only T5 and T9
> are still open there (N9), and T6 is part of N2.

Read AGENTS.md first, then this whole file. Work through T0..T10 in order.

## Rules
- Do not change bike handling (engine, clutch, gears, brakes, lean, steering). One exception is in T2.
- No engine, language or renderer change. No rewrite.
- A problem shown in one screenshot exists in MANY places. Fix it in the generator so it is fixed map-wide,
  then verify at several places, not only the one in the picture.
- Line numbers drift. Locate code by function name. Confirm the root cause before editing.
- One commit per task, on a branch. Append to the AGENTS.md session log after each task.
- Run every test in tests/ after each task. Never weaken a test to pass it.
- A headless PASS does not prove anything is visible. Check images from a real renderer (xvfb, not --headless).
- Never run tools/build_daldali_slice.gd with --headless (MultiMesh data is saved as zeros).
- If something cannot be measured or verified, write "not verified". Do not guess numbers.
- Running unattended: if one task is blocked, log why and continue with the next independent task.
- New assets must be original, textured, and within budget (see end). No plain untextured boxes.

## Evidence
Annotated screenshots are in docs/playtest_1227/. Open every one and read the text inside the boxes.

| ID | Where | What the owner marked |
|----|-------|-----------------------|
| S01 | gali entrance | plain wall with no purpose; footpaths exist near spawn but not on other roads |
| S02 | shop street | shop floors too light and clean; no footpath; dust looks odd (stripes) |
| S03 | Daldali Rd slice | GOOD REFERENCE: road, footpath, footpath objects. Match this quality |
| S04 | Kabiraj D N Roy Rd, by park | bare dirt, overlapping patches, building jutting out, no proper road |
| S05 | JP Golambar | striped road surface, nothing outside the road |
| S06 | near Bakarganj Rd | bike rides into void; passes through buildings not on any road |
| S07 | steep gali | reversing puts the camera behind or inside a house |
| S08 | park | bike passes through park walls; no proper ground |
| S09 | junction | hexagonal patch, side gaps into empty space |
| S10 | top view A2 | square lawns overlap roads and roadside buildings |
| S11 | top view A4 | buildings away from roads: remove all; close gaps that lead to them |
| S12 | top view C3 | empty areas: remove objects and if possible the area itself |
| S13 | top view A1 | golambar buildings overlap, road unreadable, no houses round it; turns and gaps leak to void |

Other owner complaints: FPS far too low; vehicles flicker and behave stupidly; the player must ALWAYS stay
on the road and never reach any other area.

Found in the videos by review (the video is not in the repo; times are from the 140 s clip):
- 26-33, 49, 67-71, 94-99, 111-114 s: large flat grey/beige/pink boxes jutting into roads and junctions
  (PatnaGapWallsMM). Very visible and ugly.
- 29-33 s: scooters and autos bunched and passing into each other at the Ambedkar Link junction.
- 34-66 s: long stretches of identical facades, no footpath, no street objects, dead-looking.
- 50, 69, 96-98 s: junctions are overlapping discs and quads with broken surface.
- 56, 80-82 s: flat octagonal manhole discs; a striped speed breaker that looks like a floating beam.
- 23-25 s: white untextured parked scooter.
- 100-103, 139-140 s: camera inside walls and posts.
- 114-138 s: rider leaves Daldali Rd into bare ground (Gali Number 3 area).

FPS: the recording holds about 8-11 unique frames per second (median 9). Screen recording adds load and the
APK is a debug build, so treat this as "very bad", not as a benchmark.

---

## Owner priority: every road must look like the spawn road
Today only the road where the bike spawns (the baked Daldali Rd hero slice, S03) looks natural. It has a
good road surface, footpaths on the sides and objects on them, so no bare ground shows in front of shops.
Every other road looks very bad: no footpath, bare ground before the shops, odd road surface (S01, S02,
S04, S05, S09). This is map-wide and is as important as containment and FPS.

It is done only when, on EVERY road in the map:
1. The road surface has the same look as the spawn road (material, wear, edges). No stripes or patches.
2. Both sides have a footpath. In galis too narrow for one, a paved strip with kerb and drain.
3. Paving runs from the kerb right up to the shop or house front. No bare ground or sand visible anywhere.
4. Footpaths carry objects like the spawn road, clear of the carriageway.
Reuse the geometry, materials and props from tools/build_daldali_slice.gd in the map-wide generator instead
of inventing a second style. This pulls the road, footpath and footpath-object work of T9 into T1.
Accept: one rider-view screenshot from every named road, each compared side by side with the S03 spot.

## T0: measurement spots (do first)
1. Write tools/shot_spots.gd: loads Daldali free roam with a real renderer and, at fixed spots matching
   S01-S13 plus 6 more (other junctions, galis, road ends), saves a rider-view PNG and prints draw calls and
   triangles. Also export the top view with tools/map_viewer.gd.
2. Commit the numbers as docs/baseline_1227.md. Every later task re-runs this and compares.
3. Read the images yourself. A task is not done until its spots look right.

## T1: one road shape that everything else uses
Cause: `_build_roads_and_junctions` stacks separate road strips, dust aprons and 14-segment junction discs
(28 on roundabouts). They overlap, giving hexagons, octagons, z-fighting and broken turns (S04, S05, S09, S13).
No footpath is generated at all; footpaths exist only in the baked hero slice (S01, S02).
Do:
1. New scripts/world/PatnaDrivable.gd: build the union of all road polygons from PatnaRoadGraph (edges with
   width, rounded junction fillets, roundabout annulus), in tiles, using Geometry2D. Expose the road area,
   the kerb outline, the footpath band, and `distance_to_drivable(p)`.
2. Generate ONE road surface per tile from the union: no overlapping pieces. Note that
   Geometry2D.triangulate_polygon does not handle holes; split tiles until no holes remain.
3. Golambars: clean circular carriageway of constant width, lane marking, raised kerbed island, smooth
   entries. Traffic circulates clockwise.
4. Kerb + textured footpath on both sides of every road wide enough (galis get a kerb and drain instead),
   the same materials and quality as the hero slice. Blend the slice edges with the generated roads.
5. Replace the striped dust aprons with soft irregular edge dirt. No visible stripes anywhere.
Accept: top view shows continuous roads with no discs, patches or overlaps; S04, S05, S09 spots are clean.

## T2: the player can never leave the road
Cause: `_build_base_terrain` puts one invisible ground collider under the whole world and only the outer
world edge has walls. Park walls and far buildings have no collision.
Do:
1. Continuous invisible barrier along the whole kerb outline from T1 (including dead ends, golambar island,
   junction corners). About 1.5 m tall, low friction, no gaps, one shared StaticBody3D per tile. Add shapes
   before adding the body to the tree.
2. Put it on its own collision layer (3). Bike mask includes it; camera and traffic sensing ignore it.
3. A glancing touch must slide, not crash, launch or stick. A small change to the contact handling in
   MotorcycleBody, for this barrier group only, is allowed. Nothing else in the bike changes.
4. Reverse and reset must never place the bike outside the barrier.
5. tests/test_containment.gd: flood-fill from spawn on a 0.5 m grid using physics shape queries with the
   bike's size. FAIL if any reachable cell has distance_to_drivable > 0.5 m. Print leak coordinates.
6. Apply the same to the other districts after Daldali passes.
Accept: containment test reports 0 leaks in every district.

## T3: close every gap along the roads with real buildings
Cause: `_build_urban_canyon` places 4 m bays per road segment, with end margins of 3-5.2 m, random setbacks,
and skips near parks, other roads and golambars (nothing within 26 m). Skipped bays become flat boxes.
Do:
1. Place frontage along the kerb/footpath outline from T1, not per segment, so corners and golambars are
   lined too.
2. Delete PatnaGapWallsMM completely.
3. Fill each remaining gap by width: 4 m or more: existing house kit; 2-4 m: NEW narrow modules (slim house
   with door and balcony, paan/tea stall, narrow shop); under 2 m: NEW fillers (textured brick boundary wall
   with gate, iron gate to a side lane, staircase, meter box wall, hand pump corner, planter). Build them in
   the Blender kit with textures, baked AO and LODs, the same way as the houses.
4. Nothing may overlap the road, footpath or another building. Add an automated overlap check.
Accept: from road level at every spot there is no view to bare terrain and no flat box; overlap check = 0.

## T4: delete everything that serves no road
Cause: the back-row loop in `_build_urban_canyon` scatters buildings on a 22 m grid at >= 12.5 m from any
road, with no collision (S06, S11, S12).
Do:
1. Remove the back row. If a thin skyline is visible behind frontage, add one cheap row only there.
2. Generate ground, props, trees and colliders only within about 25 m of the road area. Remove isolated
   objects and parks that no road touches. Shrink the terrain and world bounds to fit.
3. Where a hole could be seen, close it with frontage (T3), not with open ground.
Accept: top view shows buildings only along roads; no view from a road shows void; report triangles, draw
calls, node count and load time before and after.

## T5: parks
Cause: `PatnaRoadGraph.PARKS` are plain rectangles placed regardless of roads (S10), and
`_build_parks_and_greenery` makes wall meshes with no collision (S08).
Do: clip each park to the land left after subtracting road and footpath (buffered); kerb, textured wall with
railing and a gate on the clipped outline; real ground inside; no overlap with buildings.
Accept: no lawn pixel on any road in the top view; walls are solid.

## T6: camera never goes through walls
Cause: `CockpitAnimator` chase camera has a fixed offset and no collision test (S07).
Do: ray or sphere cast from the rider's head to the wanted chase position each frame (layer 1, excluding the
bike); pull in smoothly on hit, ease back out. Keep the camera near plane clear in first person too.
Accept: reverse against a wall in a gali, in both views: nothing ever seen from inside a building.

## T7: FPS
Targets on the phone: >= 30 FPS, < 500 draw calls, < 350k triangles in rider view. Last PC measurement was
about 770 draws and 900k triangles, so both are roughly 1.5x to 2.5x over.
Do, one change at a time with numbers from T0:
1. Check T4's gain first.
2. Citywide kit: cut LOD0/1 distances (now 28/78 m) and LOD2 end (190 m, match fog); simplify LOD1/LOD2
   meshes. The AO subdivision doubled open-shop LOD1 triangles: keep AO only on LOD0.
3. Hero slice: same LOD treatment and merge materials.
4. Fewer materials per building (atlas) to cut draw calls; review chunk size.
5. Shadows: only near buildings cast; test shorter shadow distance.
6. Check no per-frame allocations or per-frame scene-wide searches in traffic, HUD or coach.
7. If the player cannot ride between districts, build only the active one.
8. Add a graphics setting (Low/Medium/High: render scale, shadows, traffic count, draw distance).
Do not claim phone FPS. The owner measures it with the BENCH button, without screen recording.
Accept: draws and triangles under budget at every T0 spot, or the gap stated with what is left.

## T8: traffic that behaves
Seen: flicker on the phone, vehicles bunching and overlapping at junctions, poor decisions. A 40 s headless
sim did NOT reproduce heading flicker or per-frame flicker (0 yaw flips, 8 jumps over 0.3 m in 163k
samples), so the flicker cause is unknown.
Do:
1. Reproduce first: a debug logger for per-vehicle frame-to-frame jumps, yaw reversals, visibility/LOD
   toggles, pool recycles near the player, and pairs closer than 1.2 m, run near junctions. Also capture
   consecutive rendered frames to check z-fighting on the road and LOD popping.
2. Junctions: each vehicle reserves the junction (or a slot on the golambar) and waits at a stop line; queue
   behind the one ahead; time-out to avoid deadlock. Smooth turn curves, no snapping.
3. Vehicles stay inside the road area from T1; keep-left stays (tests/test_keep_left.gd).
4. Never spawn, recycle or teleport within 60 m of the player or inside view.
5. Interpolate vehicle visuals between physics ticks so low FPS does not stutter them.
6. Also verify `_steer_around_static_obstacles` in TrafficAgent does not oscillate near walls after T2/T3.
Accept: 0 pairs under 1.2 m, 0 visible teleports, no vehicle stuck over 20 s, over a 5 minute sim.

## T9: street life and looks (every road, not only the slice)
- Footpath objects like the slice (poles, meters, stalls, parked two-wheelers, bins, benches), placed
  behind the kerb so they never block the road; density that respects T7.
- Break repetition: mix facade, height, colour and awnings so neighbours differ.
- Shop floors darker and dirtier with wall-contact shade (S02).
- Fix: untextured parked scooter; octagonal manhole discs (textured, round, flush); speed breaker sits flush
  on the road with a readable painted profile.
Accept: screenshots from 8 different roads look different from each other and close to S03.

## T10: final check
Re-run T0, all tests, containment and overlap checks. Build the APK if the machine can. Write in AGENTS.md:
numbers before and after, every item of the S01-S13 table marked fixed / partly / not fixed with evidence,
and what the owner must test on the phone.

## Budgets (every task)
< 500 draw calls, < 350k triangles, >= 30 FPS phone rider view. If a new asset pushes past budget,
simplify it.
