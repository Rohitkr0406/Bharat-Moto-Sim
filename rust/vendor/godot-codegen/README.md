Upstream godot-codegen 0.5.6 from crates.io, licensed under MPL-2.0.
https://www.mozilla.org/MPL/2.0/
The only local change is the extra SELECTED_CLASSES entries in
src/special_cases/codegen_special_cases.rs. These expose the physics and UI
base classes without generating bindings for every editor class on mobile.
Keep the package version in sync with godot-core when updating the lockfile.
