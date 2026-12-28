# Bharat Moto Sim: performance and visual plan (2026-12-28)

Goal: a dense, realistic Patna riding sim that runs well on a mid-range Android phone, with room to add
assets. Based on branch tasks-1227-t0-t4. Read AGENTS.md first. This plan comes before T5-T9 of TASKS.md.

Rule until the Phase 2 gate passes: add NO new visuals.

## What is known

Owner's phone: about 10-12 FPS (by eye; no counter was on). Screen 2400x1080.

Measured on the VM (no GPU; counts and relative CPU cost only, not phone speed):
| Item | Value |
|---|---|
| Game simulation, no rendering | 5.9 ms per physics tick |
| Same with TrafficAgent nodes disabled | 1.5 ms |
| Vehicles | 98 pooled, 38 awake at spawn |
| Vehicle update cost, split | 4.6 ms per tick: 0.35 ms move calls, 4.2 ms inside the GDScript |
| Physics | about 5,600 collision shapes, 1,000 bodies |
| Scene | about 6,500 MeshInstance3D and 4,400 MultiMeshInstance3D nodes (all free-roam districts) |
| Rider view draw calls, average / max | 399 / 645 |
| Rider view triangles, average / max | 374k / 567k |

Read from the code (effect on the phone not measured):
- Renders at full resolution (scale 1.0). Default quality is "high", with glow on and 2-split sun shadows.
- Many large surfaces use triplanar materials (three texture reads instead of one).
- Occlusion culling is enabled, but PatnaMapBuilder creates no occluders, so hidden streets are still drawn.
- Free roam builds all five districts at runtime from code.
- max_physics_steps_per_frame=4 with 60 ticks/s: at 10-15 FPS every frame runs 4 ticks, so the vehicle
  cost is paid four times per frame. This is probably a large part of the problem, not yet proven on phone.
- The APK is a debug build.

## Phase 0: unblock and measure

### 0.1 Road blocked at Exhibition Rd west entry (reproduced)
Cause: PatnaMapBuilder builds PatnaEntryCurbN/S, 88 m walls centred at x=-476, so they reach x=-432, the
centre line of Exhibition Rd. With the median and the new T2 barriers, the west carriageway is a dead end.
WorldBuilder also builds its own connector curbs (FreeRoamCityDaldaliCurbN/S) about 4 m off from these.
Fix: define this connector ONCE in PatnaDrivable; delete both pairs of legacy curbs; check the corridor
where barriers are skipped (x < -428, z 96 +- 13) for leaks and views into empty land.
New test tests/test_connectivity.gd: on every road edge, EACH carriageway half is drivable end to end
(golambar islands excepted). Containment alone did not catch this.

### 0.2 See the numbers on the phone
- Settings already has "Show Live FPS Overlay".
- Show BENCH results as a table on screen (today they only go to logcat), with phases: baseline, traffic off,
  glow off, shadows off, mirrors off, render scale 0.7, and CPU ms (physics, process) for each.
- Run at three fixed spots (spawn, Exhibition Rd, a golambar) after 5 minutes of riding, so heat is included.
- Compare one release build with the debug build.
Deliverable: docs/phone_baseline.md. Use it to decide the order inside Phase 1.

## Phase 1: large wins without rebuilding (one change, one measurement)

1. Traffic (CPU).
   - At most about 16 vehicles simulated near the player; the rest do not exist or only update position.
   - Profile the GDScript in TrafficAgent first: that, not move_and_slide, is where the time goes.
   - Far vehicles follow their lane path as plain transforms; a kinematic body only for the few within 25 m,
     so the bike still collides with them.
   - Neighbour checks through a grid, not every vehicle against every other. Decisions at 10 Hz, spread over
     ticks; visuals interpolated.
   - Keep 60 ticks/s and do not touch bike handling.
2. Resolution: 3D render scale 0.75 by default, HUD stays native.
3. Presets Low/Medium/High, default Medium. Medium: no glow, one shadow split, short shadow distance,
   mirrors at low rate.
4. Build only the district the player is in; load a neighbour near its connector.
5. Occluders: one simple box per building row.
6. A/B one build with the Compatibility renderer. Keep whichever is faster on this phone without visual loss.
Gate 1: 25 FPS or more at all three spots.

## Phase 2: rebuild the world pipeline (the rebuild that matters)

Keep: bike physics, controls, HUD, lessons, coach, audio, road graph.
Replace: building the world from thousands of nodes at runtime.

1. Offline baker (run with a real renderer, never --headless) that turns the road graph into chunk scenes of
   64-96 m.
2. Per chunk: static geometry merged per material, 1-3 shared materials (building atlas / trim sheet, road,
   foliage), real UVs, no triplanar.
3. Three levels: LOD0 near, LOD1 middle, one merged low-poly block or impostor far.
4. Per chunk: occluders and collision (kerb line plus a few boxes). Only nearby chunks have collision.
5. Load chunks on a background thread around the player; free far ones.
6. Delete the runtime generator once the baked map matches it.
7. If traffic is still hot after Phase 1, port its decision loop to a GDExtension. C++ is the safer route on
   Android; Rust (godot-rust) is possible, but test an Android build of a tiny module first.
Do one 200 m test street first, measure it on the phone, then convert the whole map.
Gate 2: stable 30 FPS after 10 minutes, no hitch over 50 ms, load under 5 s.

## Budgets (enforced by an automated test at fixed spots)

| Per frame, rider view | Limit |
|---|---:|
| Draw calls | 250 |
| Triangles | 300k |
| Materials in the world | 40 |
| Simulated vehicles | 16 |
| Pedestrians | 20 |
| CPU simulation on phone | 8 ms |

| Per new asset | LOD0 / LOD1 / far |
|---|---|
| Building module | 2,500 / 600 / merged into block |
| Vehicle | 5,000 / 1,200 / 200 triangles |
| Street prop | 600 / 150 / hidden |

Every asset: shared atlas material, ASTC textures with mipmaps, baked AO, no alpha blending (alpha scissor
for leaves only), no real-time light of its own.

## Phase 3: realism, only after Gate 2, re-measured after each item

1. Art base: trim sheets and atlases from your own photos of Patna walls, shutters and signs; many sign
   variants; wear and dirt painted into textures.
2. Light: baked AO and vertex shading, one sun, good sky and distance haze.
3. Day-night cycle (does not exist today; there are only three fixed looks): one clock drives sun angle and
   colour, sky, fog and ambient light. Night uses glowing window and sign textures, painted light pools under
   street lamps and one unshadowed headlight spotlight.
4. Street life: footpath props, parked two-wheelers, animals, cheaply animated pedestrians.
5. Later: rain and wet road as a shader option on High only.

Realistic target: a believable, busy Patna street at a steady 30 FPS on this phone, 60 on stronger ones.
Console-level realism on a mid-range phone is not a realistic promise.

## Engine and language decision

- Blood: not for this project now. Public since 22 December 2026, early pre-alpha, no 3D engine or physics
  library found. Android is listed as a target but its maturity is unknown. We would have to write the engine.
- Unity 6 has GPU-driven drawing and occlusion culling (needs Vulkan; may not help every mobile scene).
  Switching means rewriting physics, controls, traffic and lessons, and the design problems above would come
  along if copied.
- Godot 4.8: stay. Its new texture streaming saves memory; do not expect FPS from it.
- Revisit only if Gate 2 fails: build the same 200 m street in Unity 6 and compare both on the same phone.

## Sources
- Godot 3D optimisation: https://docs.godotengine.org/en/stable/tutorials/performance/optimizing_3d_performance.html
- Godot servers API: https://docs.godotengine.org/en/stable/tutorials/performance/using_servers.html
- Android textures: https://developer.android.com/games/optimize/textures
- Android materials and shaders: https://developer.android.com/games/optimize/materials
- Unity GPU occlusion culling: https://docs.unity3d.com/Manual/urp/gpu-culling.html
- Godot 4.8 summary: https://linuxiac.com/godot-4-8-game-engine-released-with-texture-streaming-native-3d-trails/
- Blood hands-on: https://www.bitdoze.com/blood-programming-language/
