param([string]$Ndk = "$PSScriptRoot/../build/android-ndk-r27d")
$ErrorActionPreference = "Stop"
$env:PATH = "$env:USERPROFILE/.cargo/bin;$env:PATH"
$env:CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER = (Resolve-Path "$Ndk/toolchains/llvm/prebuilt/windows-x86_64/bin/aarch64-linux-android24-clang.cmd").Path
Push-Location "$PSScriptRoot/../rust"
try {
    New-Item -ItemType Directory -Force target | Out-Null
    Set-Content target/.gdignore ""
    cargo build --release --locked
    if ($LASTEXITCODE) { throw "Native Windows build failed" }
    cargo build --release --locked --target aarch64-linux-android
    if ($LASTEXITCODE) { throw "Native Android build failed" }
} finally {
    Pop-Location
}

