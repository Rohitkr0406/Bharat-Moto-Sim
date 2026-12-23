# Bharat Moto Sim

An open-source **3D Indian motorcycle riding trainer & city simulator** built with **Godot 4.8 (Vulkan Mobile / Jolt Physics)** and procedural **Blender 5.3** assets.

Unlike arcade racing games, **Bharat Moto Sim** focuses on the real mechanical skills and traffic instincts needed to ride a geared 150cc commuter motorcycle on Indian roads — from **clutch biting-point control and kick-starting** to **blind-corner Patna *galis*, stray cattle, U-turn cuts, and the Indian RTO driving license test track**.

> **Download & Play on Android**: Grab the latest signed APK from the [**Releases**](https://github.com/Rohitkr0406/Bharat-Moto-Sim/releases) page (`bharat_moto_sim.apk`, ~30.8 MB, `arm64-v8a`, Android Vulkan).

---

## Screenshots

| Garage Showroom | Patna Daldali Gali (TPP) |
| :---: | :---: |
| ![Garage Showroom](docs/screenshots/menu_garage.png) | ![Patna Daldali Gali TPP](docs/screenshots/daldali_tpp.png) |

| First-Person Cockpit & Live Mirrors | Kadamkuan Skyline |
| :---: | :---: |
| ![First-Person Cockpit](docs/screenshots/daldali_fpp.png) | ![Kadamkuan Overview](docs/screenshots/kadamkuan_overview.png) |

| Marine Drive & JP Setu (Sunset Dusk) | City Arterial Bus Stop |
| :---: | :---: |
| ![Marine Drive Sunset Dusk](docs/screenshots/marine_drive_dusk.png) | ![City Arterial](docs/screenshots/city_arterial.png) |

---

## Key Features

### Realistic Beginner-Focused Motorcycle Simulation
- **Manual Clutch & Biting Point (`30%–65%`)**: Pulling too little throttle stalls in gear; dumping the clutch lurches & stalls; stopping in gear without pulling the clutch stalls the engine.
- **Kick-Start & Electric Self-Start**: Side stand interlock, ignition key, red engine kill switch, cold-start throttle blip, flooded-throttle penalty, and swipe-down kick-start lever with animated leg sweep.
- **Split Front (70%) / Rear (30%) Braking**: Weight transfer fork dive, mid-turn front-brake periscoping/washout, slippery gravel/wet lockups, and uphill rear-brake hill-hold.
- **Foot-Walk Reverse (`REV` button / `B` key)**: Slowly walk the bike backward with alternating leg pushes when stopped, stalled, crashed, or stuck against traffic.
- **Articulated 3D Rider**: Full-face helmet, tinted visor, armored jacket, and backpack with 2-bone handlebar IK in third-person (`ChaseCam`), automatically hidden in first-person (`FirstPersonCam`).
- **Live Mirrors & Dashboard**: Alternating-frame `SubViewport` side mirrors, turn indicators, high-beam/pass switch, horn, neutral/side-stand LEDs, and segmented racing telemetry HUD.
- **3 Control Modes + Custom HUD Editor**: **Tilt / Gyro**, **Dual-Thumb Touch**, and **4-Finger Claw**, with drag-to-move, resize, opacity, and grid-snap persistence.

### Playable Maps & Living City System
- **Patna Daldali Gali (`PatnaRoadGraph`)**: ~1.0 × 0.56 km interconnected grid (54 nodes, 74 edges, 6 *palta-gali* dead ends) inspired by real Kadamkuan, Daldali Rd, Park Rd, Janak Kishore Rd, Chudi Gali, Thakurbari Rd, JP Golambar, Subhash Park & Samaddar Park.
- **Marine Drive (`MarineDriveRoadGraph`)**: ~2.2 × 1.25 km corridor covering **JP Ganga Path**, **Digha Rotary**, **JP Setu** steel through-truss bridge, **PMCH viaduct**, **Atal Path**, and parallel service roads, with animated `ganga_water.gdshader`, river boats, and 6 open U-turn median cuts.
- **City Arterial**: Signalized urban road with bus-stop waiting crowd, crosswalk hazards, chai stalls, sudden car-door openings, and cross-street traffic.
- **Training Yard & Indian RTO Test Track**: Kept clean and uncluttered for practicing figure-8 balance, hill starts, speed breakers, and the strict RTO MCWG exam.
- **Free Roam Mode**: Explore all 5 districts seamlessly with live clipped vector MiniMap, tap-to-expand map, and instant zone warp.
- **`CityLifeDirector`**: Proximity streaming population keeping autos, e-rickshaws, cycle-rickshaws, cars, buses, trucks, riders on moving scooters, multi-outfit animated walkers, and sitting/crossing stray cows & dogs alive around you.

### Visual & Audio Settings
- **Graphics Density**: `Low` / `Medium` / `High` (ACES Filmic tonemapping, triplanar PBR textures + normal maps, contact shadows, `SHADOW_PARALLEL_4_SPLITS` on High).
- **Time of Day**: `Morning` / `Golden Hour` (default) / `Sunset Dusk` (glowing headlights, taillights, and warm streetlights).
- **Procedural Audio**: Layered RPM engine loops, clutch bite rumble, gear clunks, starter/kick SFX, tire skids, horn, blinker clicks, plus toggleable ambient city & Ganga river soundscapes.

---

## Controls (Desktop Keyboard)

| Action | Key |
| :--- | :--- |
| Steer Left / Right | `A` / `D` or `←` / `→` |
| Throttle | `W` or `↑` |
| Front Brake | `S` or `↓` |
| Rear Brake | `Space` |
| Clutch (Hold to Pull) | `Shift` |
| Gear Up / Down | `E` / `Q` |
| Ignition Key | `I` |
| Side Stand Up / Down | `X` |
| Electric Self-Start | `R` (hold) |
| Kick-Start Lever | `K` |
| Foot-Walk Reverse | `B` (hold) |
| Horn | `H` |
| Left / Right Indicator | `Z` / `C` |

*(On Android, all controls are on-screen touch widgets customizable from Settings → Customize HUD Layout.)*

---

## Project Structure

```text
assets/
  audio/          # Procedural WAV engine, SFX, and ambient city/river loops
  fonts/          # Chakra Petch UI typography
  models/         # Blender-exported GLBs (bike, vehicles, crowd, animals, street props)
  shaders/        # ganga_water.gdshader, foliage_sway.gdshader
  textures/       # Card art, icons, asphalt/cobble, and PBR albedo/normal maps
docs/screenshots/ # README preview renders
scenes/           # Main.tscn entry scene
scripts/
  bike/           # MotorcycleBody, Drivetrain, BikeConfig, RiderModel, CockpitAnimator, Audio
  career/         # LessonManager (10 lessons + Free Roam), ViolationTracker (RTO exam)
  main/           # Main UI controller, GarageShowroom 3D menu bay
  traffic/        # CityLifeDirector, TrafficDirector, TrafficAgent, GaliHazardAI
  ui/             # CockpitHUD, HUDCustomizer, InputController, MiniMapWidget
  world/          # WorldBuilder, Patna/MarineDrive graphs & builders, City/RTO/Training builders
tests/            # Headless unit, graph integrity, and scene smoke tests
tools/
  audio/          # Procedural WAV generators
  blender/        # Headless Blender 5.3 GLB builders + export verifier
  textures/       # Procedural PBR texture, icon, and card art generators
  build_apk.ps1   # Headless Android APK export helper
```

---

## Getting Started (Source)

### Requirements
- **Godot 4.8-stable** (Vulkan Mobile / Jolt Physics)
- Optional: **Python 3.10+** (with Pillow) for texture/audio generator scripts
- Optional: **Blender 5.3** for modifying/regenerating `.glb` assets
- Optional: **JDK 17 + Android SDK** (`build-tools` + Godot 4.8 export templates) for exporting APKs

### Run Locally
1. Clone the repository:
   ```bash
   git clone https://github.com/Rohitkr0406/Bharat-Moto-Sim.git
   cd Bharat-Moto-Sim
   ```
2. Open the folder in **Godot 4.8** and click **Import & Edit**, wait for assets to import, then press **Play (`F5`)**.

### Run Headless Tests
```powershell
godot --headless --path . -s tests/run_tests.gd
godot --headless --path . -s tests/test_patna_graph.gd
godot --headless --path . -s tests/test_marine_drive_graph.gd
```

---

## Roadmap (Open for Contributors!)
- **Gandhi Maidan Map**: Connect the reserved `collectorate_gm_link` and `atal_shivpuri_loop` anchors in `MarineDriveRoadGraph.gd` with Gandhi Maidan & Patna `DaldaliGali`.
- **Higher-Detail Bike & Vehicle Models**: Add multiple selectable Indian bikes (100cc commuter, 150cc sporty, scooter/EV).
- **Dynamic Rain & Wet-Road Reflections**: Monsoon mode with reduced grip, splashes, and puddle reflections.
- **Persistent Graphics/Audio Settings**: Save `graphics_quality`, `time_of_day`, and `city_ambience_enabled` in `user://settings.cfg`.
- **Localization**: Hindi / Hinglish / English UI and coaching prompts.

See [CONTRIBUTING.md](CONTRIBUTING.md) to pick up a task and submit a pull request!

---

## License
Released under the [MIT License](LICENSE).
