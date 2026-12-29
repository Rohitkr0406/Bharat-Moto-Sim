# Building the native modules

Install rustup with the minimal stable Windows GNU toolchain and add the
aarch64-linux-android target. Extract Google Android NDK r27d under
build/android-ndk-r27d or pass its directory via -Ndk. Before opening the
project or exporting, run the following from the repository root.

    ./tools/build_native.ps1
    $p = Get-Content tools/env_paths.json -Raw | ConvertFrom-Json
    & $p.godot --headless --path . --import

The DLL and arm64 shared object are generated under ignored rust/target.
Rebuild both after editing native code. On startup look for
"Bharat Rust ready on x86_64" or "Bharat Rust ready on aarch64".
The Android linker targets API 24.

Setup on 2026-12-29 used rustup-init (14,888,894 bytes), stable Rust 1.101
minimal plus Android std (estimated 290 MB together), godot 0.5.6 with
default features disabled, and NDK r27d (781,506,724 bytes).
The GNU linker bundled with Rust worked without installing Visual Studio.
