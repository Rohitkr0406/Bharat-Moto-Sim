# Contributing to Bharat Moto Sim

Thanks for wanting to help build an open-source motorcycle learning simulator for Indian roads! Every contribution — bug reports, better 3D models, physics tuning, new Patna/Indian city maps, audio, UI polish, or localization — is welcome.

## Development Setup

1. **Fork & Clone**
   ```bash
   git clone https://github.com/<your-username>/Bharat-Moto-Sim.git
   cd Bharat-Moto-Sim
   ```
2. **Engine**: Install **Godot 4.8-stable** (project uses `Mobile` Vulkan renderer and `Jolt Physics`).
3. **Import Assets** (first time or after adding scripts/models/textures):
   ```powershell
   godot --headless --path . --import
   ```
4. **Run the Game**: Open `project.godot` in Godot 4.8 and press `F5`.

## Running Tests (Required Before PRs)

Please make sure all three headless test suites pass with exit code `0`:

```powershell
godot --headless --path . -s tests/run_tests.gd
godot --headless --path . -s tests/test_patna_graph.gd
godot --headless --path . -s tests/test_marine_drive_graph.gd
```

If you add a new map, road graph, or physics mechanic, please add matching assertions under `tests/`.

## Regenerating Assets

### 3D Models (Blender 5.3)
All `.glb` assets are generated programmatically under `tools/blender/` so edits remain reproducible and reviewable:
```powershell
blender --background --python tools/blender/build_commuter_bike.py
blender --background --python tools/blender/build_indian_vehicles.py
blender --background --python tools/blender/build_hazards_props.py
blender --background --python tools/blender/build_living_assets.py
python tools/blender/verify_exports.py
```

### Textures & Audio (Python 3.10+)
```powershell
python tools/textures/generate_textures.py
python tools/textures/generate_payback_textures.py
python tools/textures/generate_contact_shadow.py
python tools/textures/generate_card_art.py
python tools/textures/generate_ui_icons.py
python tools/audio/generate_sfx.py
python tools/audio/generate_ambient_city.py
```

## Exporting an Android APK

`build/` and signing keystores are intentionally gitignored. To build locally:
1. Install JDK 17, Android SDK command-line tools, and Godot 4.8 Android export templates.
2. Generate your own local debug keystore at `build/debug.keystore`:
   ```powershell
   keytool -genkeypair -v -keystore build/debug.keystore -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 -storepass android -keypass android -dname "CN=Android Debug,O=Android,C=US"
   ```
3. Run:
   ```powershell
   powershell -ExecutionPolicy Bypass -File tools/build_apk.ps1
   ```
4. **Never commit** `.apk`, `.aab`, `.keystore`, `.jks`, or `.godot/` files.

## Coding & Map Guidelines

- **Mobile First**: Prefer `MultiMeshInstance3D` for repeated geometry, keep `visibility_range_end = 0.0` on world-spanning road markings/meshes, and avoid expensive real-time lights in crowds.
- **Road Plane Winding**: In Godot right-handed XZ coordinates, upward-facing `SurfaceTool` quads must use **clockwise** winding viewed from `+Y` (`(p1 - p0).cross(p2 - p0).y <= 0.0`).
- **Keep Practice Tracks Clean**: Do **not** attach `CityLifeDirector` crowds/traffic to `TrainingYard` or `RTO_TestTrack`.
- **Small Focused PRs**: Keep changes tightly scoped, test visually if modifying 3D/HUD, and describe what you tested in the PR body.

## Good First Issues / Ideas
- Wire **Gandhi Maidan** into `MarineDriveRoadGraph.gd`'s reserved `collectorate_gm_link` & `atal_shivpuri_loop` anchors.
- Persist `Graphics Density`, `Time of Day`, and `Ambient City Audio` in `user://settings.cfg`.
- Add Hindi / Hinglish coaching & UI translation tables.
- Add animated wing-flapping to `pigeon_bird.glb` flocks and gentle bobbing/drifting to `wooden_ganga_boat.glb`.
- Add a playable scooter or 200cc naked bike configuration via `BikeConfig.gd`.
