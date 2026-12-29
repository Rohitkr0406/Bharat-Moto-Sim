# Phone Baseline Measurements (`22101320I`, 2026-12-28)

First part of **S2 (Plan 0.2)** — measured on the **debug APK** (`c710808`, branch `perf`, no code changes).

- **Device**: `22101320I` (Qualcomm Adreno 642L, Vulkan 1.1.128 Forward Mobile, Godot 4.8-stable)
- **Build**: Debug APK (`build/bharat_moto_sim.apk`, 61.98 MB, signed with `build/debug.keystore`)
- **Mode**: Free Roam — `Patna Daldali Gali`
- **Source**: `adb logcat -d -s godot` (`PERF BENCH phase=` lines after `adb logcat -c`)
- **Not measured yet**: Spot 3 (golambar), 5-min thermal soak, and **release build** comparison (second part of S2).

## Spot 1 — Spawn (`15:21:50`–`15:22:41`)

| Phase | sec | frames | avg_fps | worst_ms | avg_phys_ms | avg_proc_ms | avg_dc | avg_tris |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| `baseline` | 10.05 | 94 | **9.4** | 129.9 | 26.88 | 14.65 | 592 | 651,606 |
| `traffic_hazards_off` | 10.00 | 321 | **32.1** | 73.3 | **4.33** | 29.42 | 585 | 650,286 |
| `mirrors_off` | 10.01 | 96 | 9.6 | 110.3 | 25.27 | 15.31 | 504 | 407,977 |
| `shadows_off` | 10.09 | 96 | 9.5 | 115.9 | 25.88 | 14.57 | 587 | 644,221 |
| `render_scale_0.7` | 10.07 | 94 | **9.3** | 117.8 | 26.02 | 14.07 | 596 | 651,083 |

## Spot 2 — Exhibition Rd junction (`15:25:07`–`15:25:57`)

| Phase | sec | frames | avg_fps | worst_ms | avg_phys_ms | avg_proc_ms | avg_dc | avg_tris |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| `baseline` | 10.00 | 68 | **6.8** | 176.0 | 35.58 | 12.55 | 683 | 272,698 |
| `traffic_hazards_off` | 10.01 | 409 | **40.9** | 62.5 | **4.49** | 24.69 | 595 | 247,759 |
| `mirrors_off` | 10.04 | 67 | 6.7 | 159.1 | 33.99 | 14.26 | 613 | 201,769 |
| `shadows_off` | 10.07 | 65 | 6.5 | 172.6 | 38.53 | 13.10 | 503 | 260,051 |
| `render_scale_0.7` | 10.13 | 66 | **6.5** | 161.8 | 37.76 | 13.65 | 687 | 278,198 |

## Key Comparison vs `baseline`

| Spot | `baseline` avg_fps | `traffic_hazards_off` avg_fps | Δ vs baseline | `render_scale_0.7` avg_fps | Δ vs baseline |
|---|---:|---:|---:|---:|---:|
| Spawn | 9.4 | **32.1** | **+22.7 FPS (3.41×)** | 9.3 | -0.1 FPS |
| Exhibition Rd junction | 6.8 | **40.9** | **+34.1 FPS (6.01×)** | 6.5 | -0.3 FPS |

Physics time (`avg_phys_ms`):
- Spawn: **26.88 ms → 4.33 ms** (-22.55 ms / **6.2× faster**)
- Exhibition Rd junction: **35.58 ms → 4.49 ms** (-31.09 ms / **7.9× faster**)

## Bottleneck Diagnosis & Phase 1 Order

- **Primary bottleneck: CPU physics tick (`avg_phys_ms`) inside traffic + hazards** (amplified by 60 Hz `max_physics_steps_per_frame = 4` spiral-of-death when frames slow down).
- Every GPU toggle (`render_scale_0.7`, `mirrors_off`, `shadows_off`) produced **zero gain** (±0.3 FPS noise), even when mirrors cut triangles from 651k → 408k at spawn or shadows cut draw calls from 683 → 503 at Exhibition Rd.
- Once `traffic_hazards_off` removes the CPU stall, the same debug APK jumps immediately to **32.1 FPS (spawn)** and **40.9 FPS (Exhibition Rd)** — already above Gate 1 (25 FPS) and Gate 2 (30 FPS) before any GPU optimization!
- **Recommended Phase 1 order**: **S3 (Traffic CPU) MUST come FIRST.** S4 (render scale 0.75) gives zero benefit right now and should only come after S3 exposes the real GPU frame cost (note `avg_proc_ms` rises to ~24.7–29.4 ms when traffic is off, so GPU/render optimizations like S4/S5/S7 will matter after S3).

## S3 Step 1 — Phone CPU Split Profile (Debug APK, before any optimization)

Measured on `22101320I` using debug-only `Time.get_ticks_usec()` accumulators (`PERF SPLIT` every 2 s):

| Spot | Awake veh | Awake haz | Total `physics_ms` | `TrafficAgent` total | ↳ `awareness` | ↳ `lat_clamp` | ↳ `sep_peers` | ↳ `move_and_slide` | ↳ other GDScript | `GaliHazardAI` | `TrafficDirector` | `CityLifeDirector` | Non-AI physics |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **Spawn** (`15:37:14–22`) | 41 | 9 | **~20.0 ms/t** | **15.3–15.6 ms/t** | 4.1–4.3 | 5.4 | 3.2 | 0.9–1.0 | ~1.7 | **0.06 ms/t** | 0.16 ms/f | 0.75 ms/f (`walk=0.61`, `rec=0.14`) | ~4.4 ms/t |
| **Exhibition Rd jn** (`15:40:13–42`) | 55 | 6 | **~29.2–30.7 ms/t** | **24.5–26.1 ms/t** | 8.5–9.4 | 7.1–8.3 | 4.7 | 2.1–2.3 | ~1.6 | **0.05 ms/t** | 0.19 ms/f | 0.52 ms/f (`walk=0.51`, `rec=0.01`) | ~4.4 ms/t |

Key takeaways:
- **99.6%+ of AI CPU time is inside `TrafficAgent`**.
- `GaliHazardAI` (0.05–0.06 ms/t), `TrafficDirector` (0.16–0.19 ms/f), and `CityLifeDirector` walkers/recycle (0.52–0.75 ms/f) are negligible.
- Inside `TrafficAgent`, **83–84% of the cost** is the three O(N²) neighbor-scan functions: `awareness` + `lat_clamp` + `sep_peers` (calling allocating `get_active_agents()` 4–6× per tick on every awake vehicle up to 400 m away).
- O(N²) confirmed: going from **41 → 55 awake vehicles (1.34×)** made `awareness` jump **4.2 → 9.0 ms/t (2.14×)**.
- **Fix budget to reach `avg_phys_ms ≤ 8.0 ms`**: non-AI floor is ~4.4 ms/t, so `TrafficAgent` total must drop from **15.4 / 25.3 ms/t** to **≤ 3.5 ms/t**.

## S3 Change 1 — Cached Peer List + 24 m Pooled Spatial Hash Grid (`e7f66ec`, Debug APK)

Pure speed change verified by `tests/test_traffic_grid.gd` (`61 agents`, `793 checks`, `0 mismatches`, `superset_ok=true`).

### `PERF BENCH` (`baseline` phase, Before `c710808` → After `e7f66ec`)

| Spot | `avg_fps` before → after | `avg_phys_ms` before → after | `worst_ms` before → after | `avg_dc` / `avg_tris` (after) |
|---|---:|---:|---:|---:|
| **Spawn** | 9.4 → **23.9** (**+14.5 / 2.54×**) | 26.88 → **8.10** (**−18.78 ms / 3.32×**) | 129.9 → **77.7** | 746 / 950,100 |
| **Exhibition Rd jn** | 6.8 → **18.8** (**+12.0 / 2.76×**) | 35.58 → **14.52** (**−21.06 ms / 2.45×**) | 176.0 → **90.2** | 814 / 270,311 |

All 5 phases (after):
- **Spawn**: `baseline=23.9`, `traffic_hazards_off=23.9` (`phys=2.33 ms`, `proc=39.81 ms`), `mirrors_off=23.9` (`tris=658k`), `shadows_off=23.9`, `render_scale_0.7=24.0` — note GPU/vsync floor at **23.9 FPS** in this spawn angle (950k tris, 746 dc).
- **Exhibition Rd**: `baseline=18.8` (`phys=14.52 ms`), `traffic_hazards_off=41.4` (`phys=3.04 ms`), `mirrors_off=15.8` (`phys=14.89 ms`), `shadows_off=18.5` (`phys=15.36 ms`), `render_scale_0.7=19.3` (`phys=14.55 ms`).

### `PERF SPLIT` (Before `3bcceee` → After `e7f66ec`)

| Spot | Awake veh | `TrafficAgent` total | ↳ `aw` | ↳ `lat` | ↳ `sep` | ↳ `mv` |
|---|---:|---:|---:|---:|---:|---:|
| **Spawn** | 41 → **40** | 15.4 → **5.2 ms/t** (−66%) | 4.2 → **1.26** | 5.4 → **0.62** | 3.2 → **0.50** | 1.0 → 1.60 |
| **Exhibition Rd jn** | 55 → **56** | 25.3 → **10.7 ms/t** (−58%) | 9.0 → **3.95** | 7.6 → **1.51** | 4.7 → **0.98** | 2.2 → 2.53 |

Target check (`avg_phys_ms ≤ 8.0 ms`): Spawn is **8.10 ms** (almost there), Exhibition Rd is **14.52 ms** (still needs **S3 Change 2: 10 Hz staggered decisions** + **S3 Change 3: plain transforms for far vehicles**).

## Raw `PERF BENCH` Logcat Lines

```text
12-28 15:21:50.947 12494 12772 I godot   : PERF BENCH START phases=5 phase_sec=10.0
12-28 15:22:00.956 12494 12772 I godot   : PERF BENCH phase=baseline sec=10.05 frames=94 avg_fps=9.4 worst_ms=129.9 avg_phys_ms=26.88 avg_proc_ms=14.65 avg_dc=592 avg_tris=651606
12-28 15:22:10.957 12494 12772 I godot   : PERF BENCH phase=traffic_hazards_off sec=10.00 frames=321 avg_fps=32.1 worst_ms=73.3 avg_phys_ms=4.33 avg_proc_ms=29.42 avg_dc=585 avg_tris=650286
12-28 15:22:20.966 12494 12772 I godot   : PERF BENCH phase=mirrors_off sec=10.01 frames=96 avg_fps=9.6 worst_ms=110.3 avg_phys_ms=25.27 avg_proc_ms=15.31 avg_dc=504 avg_tris=407977
12-28 15:22:31.054 12494 12772 I godot   : PERF BENCH phase=shadows_off sec=10.09 frames=96 avg_fps=9.5 worst_ms=115.9 avg_phys_ms=25.88 avg_proc_ms=14.57 avg_dc=587 avg_tris=644221
12-28 15:22:41.124 12494 12772 I godot   : PERF BENCH phase=render_scale_0.7 sec=10.07 frames=94 avg_fps=9.3 worst_ms=117.8 avg_phys_ms=26.02 avg_proc_ms=14.07 avg_dc=596 avg_tris=651083
12-28 15:22:41.125 12494 12772 I godot   : PERF BENCH DONE (settings restored)
12-28 15:25:07.273 12494 12772 I godot   : PERF BENCH START phases=5 phase_sec=10.0
12-28 15:25:17.238 12494 12772 I godot   : PERF BENCH phase=baseline sec=10.00 frames=68 avg_fps=6.8 worst_ms=176.0 avg_phys_ms=35.58 avg_proc_ms=12.55 avg_dc=683 avg_tris=272698
12-28 15:25:27.244 12494 12772 I godot   : PERF BENCH phase=traffic_hazards_off sec=10.01 frames=409 avg_fps=40.9 worst_ms=62.5 avg_phys_ms=4.49 avg_proc_ms=24.69 avg_dc=595 avg_tris=247759
12-28 15:25:37.283 12494 12772 I godot   : PERF BENCH phase=mirrors_off sec=10.04 frames=67 avg_fps=6.7 worst_ms=159.1 avg_phys_ms=33.99 avg_proc_ms=14.26 avg_dc=613 avg_tris=201769
12-28 15:25:47.354 12494 12772 I godot   : PERF BENCH phase=shadows_off sec=10.07 frames=65 avg_fps=6.5 worst_ms=172.6 avg_phys_ms=38.53 avg_proc_ms=13.10 avg_dc=503 avg_tris=260051
12-28 15:25:57.481 12494 12772 I godot   : PERF BENCH phase=render_scale_0.7 sec=10.13 frames=66 avg_fps=6.5 worst_ms=161.8 avg_phys_ms=37.76 avg_proc_ms=13.65 avg_dc=687 avg_tris=278198
12-28 15:25:57.482 12494 12772 I godot   : PERF BENCH DONE (settings restored)
```

### S3 Change 2 — 10 Hz Staggered Decisions + Live `< 6 m` Checks (`41b3ab7`, Debug APK)

Measured on `22101320I` (debug APK). Zero errors in logcat.

### `PERF BENCH` (`baseline` phase, Before C1 `e7f66ec` → After C2 `41b3ab7`)

| Spot | `avg_fps` C1 → C2 | `avg_phys_ms` C1 → C2 | `worst_ms` C1 → C2 | `avg_dc` / `avg_tris` (C2) |
|---|---:|---:|---:|---:|
| **Spawn** | 23.9 → **23.9** | 8.10 → **6.66 ms** (**−1.44 ms, ≤ 8 ms PASS!**) | 77.7 → **74.0 ms** | 721 / 847,518 |
| **Exhibition Rd jn** | 18.8 → **20.6** (**+1.8 FPS**) | 14.52 → **14.46 ms** (**−0.06 ms**) | 90.2 → **86.6 ms** | 778 / 252,980 |

All 5 phases (C2):
- **Spawn** (NOW **GPU-bound**!): `baseline=23.9` (`phys=6.66`), `traffic_hazards_off=24.0` (`phys=3.15`), `mirrors_off=28.8` (`tris=544k`), `shadows_off=29.8` (`worst=47.2`), **`render_scale_0.7=30.0` (`worst=36.9 ms`!)**.
- **Exhibition Rd**: `baseline=20.6` (`phys=14.46`), `traffic_hazards_off=35.8` (`phys=3.04`), `mirrors_off=20.4` (`phys=14.75`), `shadows_off=19.0` (`phys=14.88`), `render_scale_0.7=18.1` (`phys=15.33`).

### `PERF SPLIT` (C1 `e7f66ec` → C2 `41b3ab7`)

| Spot | Awake veh | `TrafficAgent` total | ↳ `aw` | ↳ `lat` | ↳ `sep` | ↳ `mv` |
|---|---:|---:|---:|---:|---:|---:|
| **Spawn** | 40 → **41** | 5.2 → **3.6 ms/t** (**−31%**) | 1.26 → **0.69** | 0.62 → **0.18** | 0.50 → **0.44** | 1.60 → **1.05** |
| **Exhibition Rd jn** | 56 → **56** | 10.7 → **10.1 ms/t** (**−6%**) | 3.95 → **2.39** | 1.51 → **1.88** | 0.98 → **1.29** | 2.53 → **2.59** |

Why Exhibition Rd dropped only 0.6 ms/t:
- At Exhibition Rd (56 awake vehicles), many queuing/nearby vehicles stay within `< 6 m` of each other, triggering `has_close_peer = true` every tick — which re-runs `_clamp_safe_lateral_offset` (`lat` went `1.51 → 1.88 ms/t`) even for vehicles 100–350 m away!
- Also `move_and_slide` (`2.59 ms/t`) + `sep` (`1.29 ms/t`) + other GDScript (`~2.0 ms/t`) still run on ALL 56 vehicles every tick.
- **Next fix (`S3 Change 3`)**: plain-transform path following for far vehicles (`> 45 m` from player) — skips `move_and_slide`, `sep`, `aw`/`lat` grid queries, and wall checks while keeping all 56 vehicles visible on their keep-left lanes.

### Raw `PERF BENCH` Logcat Lines — S3 Change 2 (`41b3ab7`)

```text
12-28 16:04:43.417 22858 22937 I godot   : PERF BENCH START phases=5 phase_sec=10.0
12-28 16:04:53.396 22858 22937 I godot   : PERF BENCH phase=baseline sec=10.03 frames=240 avg_fps=23.9 worst_ms=74.0 avg_phys_ms=6.66 avg_proc_ms=32.06 avg_dc=721 avg_tris=847518
12-28 16:05:03.414 22858 22937 I godot   : PERF BENCH phase=traffic_hazards_off sec=10.02 frames=240 avg_fps=24.0 worst_ms=50.0 avg_phys_ms=3.15 avg_proc_ms=38.37 avg_dc=701 avg_tris=839630
12-28 16:05:13.419 22858 22937 I godot   : PERF BENCH phase=mirrors_off sec=10.01 frames=288 avg_fps=28.8 worst_ms=51.7 avg_phys_ms=6.16 avg_proc_ms=26.50 avg_dc=579 avg_tris=543775
12-28 16:05:23.425 22858 22937 I godot   : PERF BENCH phase=shadows_off sec=10.01 frames=298 avg_fps=29.8 worst_ms=47.2 avg_phys_ms=6.48 avg_proc_ms=26.02 avg_dc=684 avg_tris=829781
12-28 16:05:33.457 22858 22937 I godot   : PERF BENCH phase=render_scale_0.7 sec=10.03 frames=301 avg_fps=30.0 worst_ms=36.9 avg_phys_ms=6.80 avg_proc_ms=24.04 avg_dc=720 avg_tris=848099
12-28 16:05:33.458 22858 22937 I godot   : PERF BENCH DONE (settings restored)
12-28 16:09:09.123 22858 22937 I godot   : PERF BENCH START phases=5 phase_sec=10.0
12-28 16:09:19.117 22858 22937 I godot   : PERF BENCH phase=baseline sec=10.03 frames=207 avg_fps=20.6 worst_ms=86.6 avg_phys_ms=14.46 avg_proc_ms=15.49 avg_dc=778 avg_tris=252980
12-28 16:09:29.139 22858 22937 I godot   : PERF BENCH phase=traffic_hazards_off sec=10.02 frames=359 avg_fps=35.8 worst_ms=57.2 avg_phys_ms=3.04 avg_proc_ms=28.81 avg_dc=620 avg_tris=245803
12-28 16:09:39.155 22858 22937 I godot   : PERF BENCH phase=mirrors_off sec=10.02 frames=204 avg_fps=20.4 worst_ms=65.2 avg_phys_ms=14.75 avg_proc_ms=15.09 avg_dc=710 avg_tris=158494
12-28 16:09:49.189 22858 22937 I godot   : PERF BENCH phase=shadows_off sec=10.03 frames=191 avg_fps=19.0 worst_ms=76.2 avg_phys_ms=14.88 avg_proc_ms=13.41 avg_dc=703 avg_tris=242990
12-28 16:09:59.224 22858 22937 I godot   : PERF BENCH phase=render_scale_0.7 sec=10.03 frames=182 avg_fps=18.1 worst_ms=68.6 avg_phys_ms=15.33 avg_proc_ms=14.17 avg_dc=779 avg_tris=254509
12-28 16:09:59.225 22858 22937 I godot   : PERF BENCH DONE (settings restored)
```

## S3 Change 3 — Far-Vehicle Simple Mode (`> 55 m` / `< 45 m` Hysteresis, `0cb0142`, Debug APK)

Measured on `22101320I` (debug APK). Zero errors in logcat. **S3 target (`avg_phys_ms <= 8.0 ms`) CRUSHED at both spots without removing a single visible vehicle!**

### Full S3 Progression (`baseline` phase, Debug APK)

| Spot | Metric | Baseline (`c710808`) | C1 Grid (`e7f66ec`) | C2 10 Hz (`41b3ab7`) | **C3 Far mode (`0cb0142`)** | Total gain |
|---|---|---:|---:|---:|---:|---:|
| **Spawn** (~41 awake) | `avg_fps` | 9.4 | 23.9 | 23.9 | **24.0** *(GPU-bound)* | **+14.6 FPS (2.55×)** |
| **Spawn** | `avg_phys_ms` | 26.88 | 8.10 | 6.66 | **4.11 ms** | **6.5× faster** |
| **Spawn** | `TrafficAgent` | 15.4 ms/t | 5.2 ms/t | 3.6 ms/t | **1.19 ms/t** | **12.9× faster** |
| **Exhibition Rd** (~55 awake) | `avg_fps` | 6.8 | 18.8 | 20.6 | **39.7** | **+32.9 FPS (5.84×)** |
| **Exhibition Rd** | `avg_phys_ms` | 35.58 | 14.52 | 14.46 | **3.86 ms** | **9.2× faster** |
| **Exhibition Rd** | `TrafficAgent` | 25.3 ms/t | 10.7 ms/t | 10.1 ms/t | **1.61 ms/t** | **15.7× faster** |

### `PERF SPLIT` (C2 `41b3ab7` → C3 `0cb0142`)

| Spot | Awake veh | `TrafficAgent` total | ↳ `aw` | ↳ `lat` | ↳ `sep` | ↳ `mv` |
|---|---:|---:|---:|---:|---:|---:|
| **Spawn** | 41 → **41** | 3.6 → **1.19 ms/t** (−67%) | 0.69 → **0.23** | 0.18 → **0.05** | 0.44 → **0.06** | 1.05 → **0.17** |
| **Exhibition Rd jn** | 56 → **55** | 10.1 → **1.61 ms/t** (−84%) | 2.39 → **0.41** | 1.88 → **0.05** | 1.29 → **0.08** | 2.59 → **0.27** |

All 5 phases (C3):
- **Spawn** (100% GPU-bound — **0.0 FPS gap** vs `traffic_hazards_off`!): `baseline=24.0` (`phys=4.11`, `tris=850k`, `dc=725`), `traffic_hazards_off=24.0`, `mirrors_off=29.0` (`tris=556k`), `shadows_off=29.8` (`worst=45.1`), **`render_scale_0.7=29.9` (`worst=36.3 ms`)**.
- **Exhibition Rd** (**0.2 FPS gap** vs `traffic_hazards_off`!): `baseline=39.7` (`phys=3.86`, `tris=286k`, `dc=722`), `traffic_hazards_off=39.9` (`phys=1.81`), `mirrors_off=39.9`, `shadows_off=39.9`, `render_scale_0.7=39.9`.

### Raw `PERF BENCH` Logcat Lines — S3 Change 3 (`0cb0142`)

```text
12-28 16:25:30.315  3479  3519 I godot   : PERF BENCH START phases=5 phase_sec=10.0
12-28 16:25:40.274  3479  3519 I godot   : PERF BENCH phase=baseline sec=10.02 frames=240 avg_fps=24.0 worst_ms=65.2 avg_phys_ms=4.11 avg_proc_ms=36.16 avg_dc=725 avg_tris=850402
12-28 16:25:50.292  3479  3519 I godot   : PERF BENCH phase=traffic_hazards_off sec=10.02 frames=240 avg_fps=24.0 worst_ms=45.8 avg_phys_ms=2.81 avg_proc_ms=39.00 avg_dc=707 avg_tris=845741
12-28 16:26:00.294  3479  3519 I godot   : PERF BENCH phase=mirrors_off sec=10.00 frames=290 avg_fps=29.0 worst_ms=50.9 avg_phys_ms=4.02 avg_proc_ms=29.79 avg_dc=590 avg_tris=555861
12-28 16:26:10.327  3479  3519 I godot   : PERF BENCH phase=shadows_off sec=10.03 frames=299 avg_fps=29.8 worst_ms=45.1 avg_phys_ms=3.43 avg_proc_ms=29.33 avg_dc=690 avg_tris=835557
12-28 16:26:20.350  3479  3519 I godot   : PERF BENCH phase=render_scale_0.7 sec=10.02 frames=300 avg_fps=29.9 worst_ms=36.3 avg_phys_ms=3.60 avg_proc_ms=28.15 avg_dc=728 avg_tris=853433
12-28 16:26:20.351  3479  3519 I godot   : PERF BENCH DONE (settings restored)
12-28 16:30:06.658  3479  3519 I godot   : PERF BENCH START phases=5 phase_sec=10.0
12-28 16:30:16.616  3479  3519 I godot   : PERF BENCH phase=baseline sec=10.03 frames=398 avg_fps=39.7 worst_ms=83.0 avg_phys_ms=3.86 avg_proc_ms=22.88 avg_dc=722 avg_tris=285670
12-28 16:30:26.619  3479  3519 I godot   : PERF BENCH phase=traffic_hazards_off sec=10.00 frames=399 avg_fps=39.9 worst_ms=28.5 avg_phys_ms=1.81 avg_proc_ms=23.76 avg_dc=622 avg_tris=275213
12-28 16:30:36.620  3479  3519 I godot   : PERF BENCH phase=mirrors_off sec=10.00 frames=399 avg_fps=39.9 worst_ms=32.4 avg_phys_ms=3.74 avg_proc_ms=22.34 avg_dc=659 avg_tris=201852
12-28 16:30:46.631  3479  3519 I godot   : PERF BENCH phase=shadows_off sec=10.01 frames=399 avg_fps=39.9 worst_ms=31.9 avg_phys_ms=3.67 avg_proc_ms=22.41 avg_dc=666 avg_tris=276984
12-28 16:30:56.632  3479  3519 I godot   : PERF BENCH phase=render_scale_0.7 sec=10.00 frames=399 avg_fps=39.9 worst_ms=33.0 avg_phys_ms=4.83 avg_proc_ms=22.30 avg_dc=725 avg_tris=287928
12-28 16:30:56.633  3479  3519 I godot   : PERF BENCH DONE (settings restored)
```

## S4 — 3D Render Scale `0.75` Default (HUD Native, `dd3f79a`, Debug APK) & **GATE 1**

Measured on `22101320I` (debug APK). Zero errors in logcat.

| Spot | Before S3 (`c710808`, 1.0) | After S3 (`0cb0142`, 1.0) | **After S4 (`dd3f79a`, 0.75)** | `avg_phys_ms` | `worst_ms` | `avg_dc` / `avg_tris` | Gate 1 (`≥ 25 FPS`) |
|---|---:|---:|---:|---:|---:|---:|---:|
| **Spot 1 — Spawn** | 9.4 FPS | 24.0 FPS | **29.9 FPS** | 4.63 ms | 61.6 ms | 719 / 847,160 | **PASS** |
| **Spot 2 — Exhibition Rd** | 6.8 FPS | 39.7 FPS | **39.8 FPS** | 4.73 ms | 52.4 ms | 717 / 280,461 | **PASS** |
| **Spot 3 — Golambar** | — | — | **39.8 FPS** | 4.87 ms | 69.2 ms | 410 / 208,679 | **PASS** |

- **GATE 1 (`≥ 25 FPS` at all three spots): PASS!** (min = **29.9 FPS** at spawn, **39.8 FPS** at Exhibition Rd & Golambar, **still on a debug build**).
- Huge next-step signal for **S5 (Quality Presets)**:
  - **Spawn** (`baseline=29.9`): `mirrors_off` = **38.8 FPS** (`tris 847k→553k`), `shadows_off` = **39.7 FPS** (`worst=36.8 ms`).
  - **Golambar** (`baseline=39.8`): `mirrors_off` = **58.4 FPS** (`tris 209k→111k`, `worst=30.2 ms`), `shadows_off` = **44.0 FPS**.
- Note: **120 Hz display vsync snapping** visible at `30.0` (÷4), `40.0` (÷3), and `60.0` (÷2).
- Still pending: **S2 part 2** (on-screen BENCH table, **release build** comparison) and **5–10 min thermal soak**.

### Raw `PERF BENCH` Logcat Lines — S4 (`dd3f79a`)

```text
12-28 17:51:46.432 18207 18326 I godot   : PERF BENCH START phases=5 phase_sec=10.0
12-28 17:51:56.404 18207 18326 I godot   : PERF BENCH phase=baseline sec=10.02 frames=300 avg_fps=29.9 worst_ms=61.6 avg_phys_ms=4.63 avg_proc_ms=28.61 avg_dc=719 avg_tris=847160
12-28 17:52:06.426 18207 18326 I godot   : PERF BENCH phase=traffic_hazards_off sec=10.02 frames=300 avg_fps=29.9 worst_ms=35.2 avg_phys_ms=2.26 avg_proc_ms=30.59 avg_dc=703 avg_tris=843262
12-28 17:52:16.441 18207 18326 I godot   : PERF BENCH phase=mirrors_off sec=10.02 frames=389 avg_fps=38.8 worst_ms=38.5 avg_phys_ms=3.73 avg_proc_ms=23.90 avg_dc=586 avg_tris=553136
12-28 17:52:26.457 18207 18326 I godot   : PERF BENCH phase=shadows_off sec=10.02 frames=398 avg_fps=39.7 worst_ms=36.8 avg_phys_ms=3.62 avg_proc_ms=25.03 avg_dc=688 avg_tris=834747
12-28 17:52:36.473 18207 18326 I godot   : PERF BENCH phase=render_scale_0.7 sec=10.02 frames=397 avg_fps=39.6 worst_ms=99.1 avg_phys_ms=3.59 avg_proc_ms=30.49 avg_dc=722 avg_tris=849571
12-28 17:52:36.474 18207 18326 I godot   : PERF BENCH DONE (settings restored)
12-28 17:54:25.507 18207 18326 I godot   : PERF BENCH START phases=5 phase_sec=10.0
12-28 17:54:35.478 18207 18326 I godot   : PERF BENCH phase=baseline sec=10.01 frames=399 avg_fps=39.8 worst_ms=52.4 avg_phys_ms=4.73 avg_proc_ms=22.10 avg_dc=717 avg_tris=280461
12-28 17:54:45.500 18207 18326 I godot   : PERF BENCH phase=traffic_hazards_off sec=10.02 frames=400 avg_fps=39.9 worst_ms=29.4 avg_phys_ms=2.86 avg_proc_ms=23.38 avg_dc=619 avg_tris=273961
12-28 17:54:55.503 18207 18326 I godot   : PERF BENCH phase=mirrors_off sec=10.00 frames=399 avg_fps=39.9 worst_ms=31.9 avg_phys_ms=5.22 avg_proc_ms=22.06 avg_dc=656 avg_tris=199133
12-28 17:55:05.522 18207 18326 I godot   : PERF BENCH phase=shadows_off sec=10.02 frames=400 avg_fps=39.9 worst_ms=31.5 avg_phys_ms=5.13 avg_proc_ms=21.82 avg_dc=658 avg_tris=272568
12-28 17:55:15.551 18207 18326 I godot   : PERF BENCH phase=render_scale_0.7 sec=10.03 frames=400 avg_fps=39.9 worst_ms=36.0 avg_phys_ms=5.19 avg_proc_ms=22.57 avg_dc=713 avg_tris=280527
12-28 17:55:15.552 18207 18326 I godot   : PERF BENCH DONE (settings restored)
12-28 17:56:20.427 18207 18326 I godot   : PERF BENCH START phases=5 phase_sec=10.0
12-28 17:56:30.405 18207 18326 I godot   : PERF BENCH phase=baseline sec=10.03 frames=399 avg_fps=39.8 worst_ms=69.2 avg_phys_ms=4.87 avg_proc_ms=22.17 avg_dc=410 avg_tris=208679
12-28 17:56:40.424 18207 18326 I godot   : PERF BENCH phase=traffic_hazards_off sec=10.02 frames=399 avg_fps=39.8 worst_ms=41.7 avg_phys_ms=3.20 avg_proc_ms=24.69 avg_dc=406 avg_tris=208018
12-28 17:56:50.433 18207 18326 I godot   : PERF BENCH phase=mirrors_off sec=10.01 frames=585 avg_fps=58.4 worst_ms=30.2 avg_phys_ms=3.85 avg_proc_ms=16.32 avg_dc=325 avg_tris=111401
12-28 17:57:00.460 18207 18326 I godot   : PERF BENCH phase=shadows_off sec=10.03 frames=441 avg_fps=44.0 worst_ms=31.3 avg_phys_ms=4.61 avg_proc_ms=21.25 avg_dc=394 avg_tris=197466
12-28 17:57:10.463 18207 18326 I godot   : PERF BENCH phase=render_scale_0.7 sec=10.00 frames=399 avg_fps=39.9 worst_ms=33.7 avg_phys_ms=4.81 avg_proc_ms=23.30 avg_dc=410 avg_tris=208666
12-28 17:57:10.466 18207 18326 I godot   : PERF BENCH DONE (settings restored)
```

## S5 — Live Quality Presets (`Medium` Default, `5237583`, `scale=0.75`, Debug APK)

Measured on `22101320I` (debug APK). Zero errors in logcat. Mirrors **ON** in Low/Medium/High (Medium stride=6, Low stride=10, High stride=2).
*(Note: Spot 3 app paused at `19:56:13.9` during the last phase `render_scale_0.7`, so 14/15 phases completed including all 3 `baseline` phases.)*

| Spot | Original (`c710808`) | S3 (`0cb0142`, 1.0) | S4 (`dd3f79a`, 0.75 High) | **S5 (`5237583`, 0.75 Medium)** | `avg_phys_ms` | `avg_dc` / `avg_tris` (S4 → S5) |
|---|---:|---:|---:|---:|---:|---:|
| **Spot 1 — Spawn** | 9.4 FPS | 24.0 FPS | 29.9 FPS | **39.0 FPS (+9.1!)** | 3.43 ms | 719 / 847k → **704 / 650k (−23%)** |
| **Spot 2 — Exhibition Rd** | 6.8 FPS | 39.7 FPS | 39.8 FPS | **39.8 FPS** | 5.14 ms | 717 / 280k → **734 / 188k (−33%)** |
| **Spot 3 — Golambar** | — | — | 39.8 FPS | **39.8 FPS** *(traffic_off=56.9)* | 4.07 ms | 410 / 209k → **528 / 145k (−31%)** |

Also observed during the preceding 6-minute ride on S5 Medium (`19:42:45–19:49:01`, no `BENCH`):
- Most of the ride ran at **40–60 FPS** (`59.8–59.9 FPS` at `155–327k tris`, `39.9 FPS` even at `822k tris`).
- One dip at `19:48:53–19:49:01` (`19–25 FPS`, `worst_ms=122–192 ms`, `veh=5.0–7.9 ms/t`) coincided with a dense `< 45 m` vehicle cluster (`physics_ms=19.20 ms`). Correction on GC log line:
  `12-28 19:48:53.055  8289  8300 I aratmotosim.app: Background concurrent copying GC freed 9519KB AllocSpace bytes, 0(0B) LOS objects, 75% free, 3810KB/14MB, paused 55us,58us total 166.295ms`
  **STW pause time was only `55us, 58us` (0.113 ms)**; **`166.295ms` was total concurrent background GC duration**, so GC did **not** cause a 166 ms freeze.

### Raw `PERF BENCH` Logcat Lines — S5 (`5237583`)

```text
12-28 19:52:10.469  8289  8363 I godot   : PERF BENCH START phases=5 phase_sec=10.0
12-28 19:52:20.433  8289  8363 I godot   : PERF BENCH phase=baseline sec=10.01 frames=390 avg_fps=39.0 worst_ms=55.3 avg_phys_ms=3.43 avg_proc_ms=29.77 avg_dc=704 avg_tris=650036
12-28 19:52:30.445  8289  8363 I godot   : PERF BENCH phase=traffic_hazards_off sec=10.01 frames=398 avg_fps=39.8 worst_ms=35.6 avg_phys_ms=2.02 avg_proc_ms=26.15 avg_dc=689 avg_tris=646793
12-28 19:52:40.462  8289  8363 I godot   : PERF BENCH phase=mirrors_off sec=10.02 frames=396 avg_fps=39.5 worst_ms=40.6 avg_phys_ms=5.31 avg_proc_ms=25.54 avg_dc=631 avg_tris=481945
12-28 19:52:50.488  8289  8363 I godot   : PERF BENCH phase=shadows_off sec=10.03 frames=400 avg_fps=39.9 worst_ms=32.9 avg_phys_ms=4.99 avg_proc_ms=22.51 avg_dc=514 avg_tris=506911
12-28 19:53:00.493  8289  8363 I godot   : PERF BENCH phase=render_scale_0.7 sec=10.00 frames=398 avg_fps=39.8 worst_ms=65.5 avg_phys_ms=4.50 avg_proc_ms=25.82 avg_dc=623 avg_tris=467791
12-28 19:53:00.494  8289  8363 I godot   : PERF BENCH DONE (settings restored)
12-28 19:53:42.464  8289  8363 I godot   : PERF BENCH START phases=5 phase_sec=10.0
12-28 19:53:52.439  8289  8363 I godot   : PERF BENCH phase=baseline sec=10.02 frames=399 avg_fps=39.8 worst_ms=47.5 avg_phys_ms=5.14 avg_proc_ms=21.91 avg_dc=734 avg_tris=188138
12-28 19:54:02.457  8289  8363 I godot   : PERF BENCH phase=traffic_hazards_off sec=10.02 frames=400 avg_fps=39.9 worst_ms=28.7 avg_phys_ms=2.90 avg_proc_ms=23.51 avg_dc=631 avg_tris=183037
12-28 19:54:12.462  8289  8363 I godot   : PERF BENCH phase=mirrors_off sec=10.00 frames=399 avg_fps=39.9 worst_ms=33.0 avg_phys_ms=4.95 avg_proc_ms=22.12 avg_dc=707 avg_tris=151722
12-28 19:54:22.465  8289  8363 I godot   : PERF BENCH phase=shadows_off sec=10.00 frames=399 avg_fps=39.9 worst_ms=31.2 avg_phys_ms=5.08 avg_proc_ms=22.20 avg_dc=660 avg_tris=184727
12-28 19:54:32.492  8289  8363 I godot   : PERF BENCH phase=render_scale_0.7 sec=10.03 frames=400 avg_fps=39.9 worst_ms=32.8 avg_phys_ms=5.15 avg_proc_ms=22.32 avg_dc=738 avg_tris=190921
12-28 19:54:32.493  8289  8363 I godot   : PERF BENCH DONE (settings restored)
12-28 19:55:27.442  8289  8363 I godot   : PERF BENCH START phases=5 phase_sec=10.0
12-28 19:55:37.410  8289  8363 I godot   : PERF BENCH phase=baseline sec=10.02 frames=399 avg_fps=39.8 worst_ms=55.2 avg_phys_ms=4.07 avg_proc_ms=22.64 avg_dc=528 avg_tris=144693
12-28 19:55:47.425  8289  8363 I godot   : PERF BENCH phase=traffic_hazards_off sec=10.01 frames=570 avg_fps=56.9 worst_ms=27.4 avg_phys_ms=2.01 avg_proc_ms=20.60 avg_dc=466 avg_tris=143661
12-28 19:55:57.434  8289  8363 I godot   : PERF BENCH phase=mirrors_off sec=10.01 frames=430 avg_fps=43.0 worst_ms=30.2 avg_phys_ms=4.20 avg_proc_ms=21.64 avg_dc=498 avg_tris=117322
12-28 19:56:07.460  8289  8363 I godot   : PERF BENCH phase=shadows_off sec=10.03 frames=400 avg_fps=39.9 worst_ms=30.4 avg_phys_ms=4.21 avg_proc_ms=23.05 avg_dc=444 avg_tris=135371
```

## S2 Part 2 — Release APK (`4694b6e`, `MEDIUM 0.75`, Mirrors ON) After 10-Min Ride

Measured on `22101320I` (`PID 27188`, phone temp `~38.9–39.7°C`, zero errors in logcat). Installed cleanly over debug app (`adb install -r`, same `build/debug.keystore`, no uninstall).
*(Note on spots: owner ran **Bari Path** instead of Spawn, plus **JP Golambar** and **Exhibition Rd junction**.)*

### Release APK — All 6 Phases (10 s each)

| Spot | `baseline` | `traffic_off` | `glow_off` | `shadows_off` | `mirrors_off` | `scale_0.7` | `baseline worst_ms` | `baseline phys` | `dc / tris` |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **Bari Path** *(diff spot vs Spawn)* | **37.3 FPS** | 39.9 | 39.9 | 39.9 | 39.9 | 39.7 | 63.9 ms | 6.87 ms | 625 / 385k |
| **JP Golambar** | **59.7 FPS** | 59.8 | 59.8 | 59.8 | 59.9 | 59.9 | 53.6 ms | 2.89 ms | 436 / 176k |
| **Exhibition Rd jn** | **39.8 FPS** | 58.0 | 58.9 | 59.7 | 59.2 | 48.0 | 62.8 ms | 5.01 ms | 732 / 187k |

### Debug (`c01464c` S5) vs Release (`4694b6e` S2 part 2) — Same Spots

| Spot | Debug `baseline` | **Release `baseline`** | Δ | Debug → **Release `phys`** | Debug → **Release `traffic_off`** | Debug → **Release `mirrors_off`** | Debug → **Release `worst_ms`** |
|---|---:|---:|---:|---:|---:|---:|---:|
| **JP Golambar** | 39.8 FPS | **59.7 FPS** | **+19.9 (+50%)** | 4.07 → **2.89 ms** (−29%) | 56.9 → **59.8 FPS** | 43.0 → **59.9 FPS** | 55.2 → **53.6 ms** |
| **Exhibition Rd jn** | 39.8 FPS | **39.8 FPS** *(phases 2–5: **58–60 FPS**)* | 0.0 *(vsync edge)* | 5.14 → **5.01 ms** (−3%) | 39.9 → **58.0 FPS (+18.1)** | 39.9 → **59.2 FPS (+19.3)** | 47.5 → **62.8 ms** |
| **Spawn / Bari Path** | Spawn: 39.0 | Bari Path: **37.3** | *(diff spot)* | 3.43 / 6.87 ms | 39.8 / 39.9 | 39.5 / 39.9 | 55.3 / 63.9 ms |

Notes:
- Release build adds huge headroom: **JP Golambar locked at 59.7–59.9 FPS** across all 6 phases; **Exhibition Rd hit 58.0–59.7 FPS** on `traffic_off`/`glow_off`/`shadows_off`/`mirrors_off` (in Medium, glow is already OFF, showing `baseline` sat right on the 40↔60 Hz vsync boundary).
- `worst_ms` spikes (`53.6–63.9 ms`) appear consistently on phase 1 (`baseline`) across all 3 runs — likely from tapping `BENCH` and running `_bench_take_snapshot()` scene-tree scans (`find_children`). In phases 2–6, Golambar & Exhibition Rd stayed at `18.6–33.2 ms` (Bari Path `scale_0.7` hit `73.9 ms`).
- **Remaining bottlenecks** before Phase 2 Gate: draw calls still **436–732** (budget `250`) and Bari Path/dense zones still sit at **37–40 FPS** (60 FPS headroom needs **S6 district loading**, **S7 occluders**, and Phase 2 chunk baking).

### Raw `PERF BENCH` Logcat Lines — S2 Part 2 Release APK (`4694b6e`)

```text
12-29 13:56:59.650 27188 27243 I godot   : PERF BENCH START build=RELEASE phases=6 phase_sec=10.0 MEDIUM 0.75
12-29 13:57:09.594 27188 27243 I godot   : PERF BENCH phase=baseline sec=10.00 frames=373 avg_fps=37.3 worst_ms=63.9 avg_phys_ms=6.87 avg_proc_ms=23.86 avg_dc=625 avg_tris=384689
12-29 13:57:19.617 27188 27243 I godot   : PERF BENCH phase=traffic_hazards_off sec=10.02 frames=400 avg_fps=39.9 worst_ms=38.3 avg_phys_ms=2.98 avg_proc_ms=24.28 avg_dc=581 avg_tris=366790
12-29 13:57:29.622 27188 27243 I godot   : PERF BENCH phase=glow_off sec=10.01 frames=399 avg_fps=39.9 worst_ms=50.0 avg_phys_ms=5.05 avg_proc_ms=21.81 avg_dc=623 avg_tris=381862
12-29 13:57:39.645 27188 27243 I godot   : PERF BENCH phase=shadows_off sec=10.02 frames=400 avg_fps=39.9 worst_ms=33.3 avg_phys_ms=5.40 avg_proc_ms=21.43 avg_dc=552 avg_tris=373890
12-29 13:57:49.670 27188 27243 I godot   : PERF BENCH phase=mirrors_off sec=10.02 frames=400 avg_fps=39.9 worst_ms=41.7 avg_phys_ms=5.34 avg_proc_ms=21.46 avg_dc=577 avg_tris=331524
12-29 13:57:59.694 27188 27243 I godot   : PERF BENCH phase=render_scale_0.7 sec=10.02 frames=398 avg_fps=39.7 worst_ms=73.9 avg_phys_ms=6.79 avg_proc_ms=25.13 avg_dc=621 avg_tris=368745
12-29 13:57:59.712 27188 27243 I godot   : PERF BENCH DONE (settings restored)
12-29 13:59:34.930 27188 27243 I godot   : PERF BENCH START build=RELEASE phases=6 phase_sec=10.0 MEDIUM 0.75
12-29 13:59:44.890 27188 27243 I godot   : PERF BENCH phase=baseline sec=10.01 frames=597 avg_fps=59.7 worst_ms=53.6 avg_phys_ms=2.89 avg_proc_ms=14.91 avg_dc=436 avg_tris=176145
12-29 13:59:54.905 27188 27243 I godot   : PERF BENCH phase=traffic_hazards_off sec=10.02 frames=599 avg_fps=59.8 worst_ms=22.8 avg_phys_ms=2.36 avg_proc_ms=15.69 avg_dc=429 avg_tris=175772
12-29 14:00:04.905 27188 27243 I godot   : PERF BENCH phase=glow_off sec=10.00 frames=598 avg_fps=59.8 worst_ms=28.6 avg_phys_ms=3.19 avg_proc_ms=15.24 avg_dc=436 avg_tris=176436
12-29 14:00:14.921 27188 27243 I godot   : PERF BENCH phase=shadows_off sec=10.02 frames=599 avg_fps=59.8 worst_ms=29.3 avg_phys_ms=3.21 avg_proc_ms=15.34 avg_dc=355 avg_tris=165674
12-29 14:00:24.928 27188 27243 I godot   : PERF BENCH phase=mirrors_off sec=10.01 frames=599 avg_fps=59.9 worst_ms=18.6 avg_phys_ms=3.32 avg_proc_ms=14.19 avg_dc=390 avg_tris=117312
12-29 14:00:34.936 27188 27243 I godot   : PERF BENCH phase=render_scale_0.7 sec=10.01 frames=599 avg_fps=59.9 worst_ms=25.4 avg_phys_ms=3.13 avg_proc_ms=15.00 avg_dc=432 avg_tris=175762
12-29 14:00:34.949 27188 27243 I godot   : PERF BENCH DONE (settings restored)
12-29 14:02:39.627 27188 27243 I godot   : PERF BENCH START build=RELEASE phases=6 phase_sec=10.0 MEDIUM 0.75
12-29 14:02:49.596 27188 27243 I godot   : PERF BENCH phase=baseline sec=10.02 frames=399 avg_fps=39.8 worst_ms=62.8 avg_phys_ms=5.01 avg_proc_ms=22.15 avg_dc=732 avg_tris=187387
12-29 14:02:59.607 27188 27243 I godot   : PERF BENCH phase=traffic_hazards_off sec=10.01 frames=581 avg_fps=58.0 worst_ms=26.5 avg_phys_ms=2.35 avg_proc_ms=18.41 avg_dc=627 avg_tris=184753
12-29 14:03:09.612 27188 27243 I godot   : PERF BENCH phase=glow_off sec=10.01 frames=589 avg_fps=58.9 worst_ms=33.2 avg_phys_ms=4.23 avg_proc_ms=15.90 avg_dc=731 avg_tris=187195
12-29 14:03:19.623 27188 27243 I godot   : PERF BENCH phase=shadows_off sec=10.01 frames=598 avg_fps=59.7 worst_ms=31.8 avg_phys_ms=4.20 avg_proc_ms=15.44 avg_dc=644 avg_tris=182427
12-29 14:03:29.629 27188 27243 I godot   : PERF BENCH phase=mirrors_off sec=10.01 frames=592 avg_fps=59.2 worst_ms=27.4 avg_phys_ms=4.07 avg_proc_ms=15.13 avg_dc=682 avg_tris=139423
12-29 14:03:39.638 27188 27243 I godot   : PERF BENCH phase=render_scale_0.7 sec=10.01 frames=480 avg_fps=48.0 worst_ms=32.5 avg_phys_ms=4.77 avg_proc_ms=17.81 avg_dc=732 avg_tris=187970
12-29 14:03:39.653 27188 27243 I godot   : PERF BENCH DONE (settings restored)
```

## Raw `PERF BENCH` Logcat Lines — S3 Change 1 (`e7f66ec`)

```text
12-28 15:50:09.653 16507 16566 I godot   : PERF BENCH START phases=5 phase_sec=10.0
12-28 15:50:19.618 16507 16566 I godot   : PERF BENCH phase=baseline sec=10.02 frames=239 avg_fps=23.9 worst_ms=77.7 avg_phys_ms=8.10 avg_proc_ms=29.77 avg_dc=746 avg_tris=950100
12-28 15:50:29.640 16507 16566 I godot   : PERF BENCH phase=traffic_hazards_off sec=10.02 frames=240 avg_fps=23.9 worst_ms=50.4 avg_phys_ms=2.33 avg_proc_ms=39.81 avg_dc=719 avg_tris=939071
12-28 15:50:39.684 16507 16566 I godot   : PERF BENCH phase=mirrors_off sec=10.04 frames=240 avg_fps=23.9 worst_ms=62.1 avg_phys_ms=7.82 avg_proc_ms=29.59 avg_dc=585 avg_tris=657678
12-28 15:50:49.725 16507 16566 I godot   : PERF BENCH phase=shadows_off sec=10.04 frames=240 avg_fps=23.9 worst_ms=53.8 avg_phys_ms=8.58 avg_proc_ms=27.65 avg_dc=700 avg_tris=932748
12-28 15:50:59.742 16507 16566 I godot   : PERF BENCH phase=render_scale_0.7 sec=10.02 frames=240 avg_fps=24.0 worst_ms=53.6 avg_phys_ms=9.58 avg_proc_ms=27.06 avg_dc=738 avg_tris=947051
12-28 15:50:59.743 16507 16566 I godot   : PERF BENCH DONE (settings restored)
12-28 15:52:53.724 16507 16566 I godot   : PERF BENCH START phases=5 phase_sec=10.0
12-28 15:53:03.729 16507 16566 I godot   : PERF BENCH phase=baseline sec=10.04 frames=189 avg_fps=18.8 worst_ms=90.2 avg_phys_ms=14.52 avg_proc_ms=13.65 avg_dc=814 avg_tris=270311
12-28 15:53:13.740 16507 16566 I godot   : PERF BENCH phase=traffic_hazards_off sec=10.01 frames=414 avg_fps=41.4 worst_ms=59.8 avg_phys_ms=3.04 avg_proc_ms=23.08 avg_dc=628 avg_tris=261210
12-28 15:53:23.768 16507 16566 I godot   : PERF BENCH phase=mirrors_off sec=10.03 frames=158 avg_fps=15.8 worst_ms=78.2 avg_phys_ms=14.89 avg_proc_ms=15.45 avg_dc=748 avg_tris=157579
12-28 15:53:33.777 16507 16566 I godot   : PERF BENCH phase=shadows_off sec=10.01 frames=185 avg_fps=18.5 worst_ms=74.9 avg_phys_ms=15.36 avg_proc_ms=14.02 avg_dc=715 avg_tris=260673
12-28 15:53:43.809 16507 16566 I godot   : PERF BENCH phase=render_scale_0.7 sec=10.03 frames=194 avg_fps=19.3 worst_ms=68.3 avg_phys_ms=14.55 avg_proc_ms=14.21 avg_dc=818 avg_tris=271230
12-28 15:53:43.810 16507 16566 I godot   : PERF BENCH DONE (settings restored)
```
