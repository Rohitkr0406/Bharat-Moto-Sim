param(
    [string]$Preset = "Android",
    [string]$OutputPath = "build/bharat_moto_sim.apk",
    [switch]$Release
)

$ErrorActionPreference = "Stop"

$projectRoot = Split-Path -Parent $PSScriptRoot
$envPathsFile = Join-Path $PSScriptRoot "env_paths.json"

$godotExe = $null
$jdk17Path = $null
$androidSdk = $null
$keystore = $null

if (Test-Path $envPathsFile) {
    $envCfg = Get-Content -Path $envPathsFile -Raw | ConvertFrom-Json
    $godotExe = $envCfg.godot
    $jdk17Path = $envCfg.jdk17
    $androidSdk = $envCfg.android_sdk
    $keystore = $envCfg.keystore
}

if (-not $godotExe -or -not (Test-Path $godotExe)) {
    $godotExe = Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter "Godot*win64_console.exe" -ErrorAction SilentlyContinue |
        Select-Object -First 1 -ExpandProperty FullName
}
if (-not $godotExe -or -not (Test-Path $godotExe)) {
    throw "Godot 4.8 console executable not found. Run tools/setup_env.ps1 or check tools/env_paths.json."
}

if (-not $jdk17Path -or -not (Test-Path (Join-Path $jdk17Path "bin\java.exe"))) {
    $jdk17Path = Get-ChildItem "$env:LOCALAPPDATA\Programs\BharatMotoToolchain\temurin-17" -Directory -ErrorAction SilentlyContinue |
        Where-Object { Test-Path (Join-Path $_.FullName "bin\java.exe") } |
        Select-Object -First 1 -ExpandProperty FullName
}
if (-not $jdk17Path -or -not (Test-Path (Join-Path $jdk17Path "bin\java.exe"))) {
    throw "JDK 17 not found. Check tools/env_paths.json."
}

if (-not $androidSdk -or -not (Test-Path $androidSdk)) {
    $androidSdk = "$env:LOCALAPPDATA\Android\Sdk"
}
if (-not (Test-Path "$androidSdk\platforms\android-35") -and -not (Test-Path "$androidSdk\platforms\android-36")) {
    throw "Android SDK platforms (android-35 or android-36) missing under $androidSdk"
}
if (-not (Test-Path "$androidSdk\build-tools\36.1.0")) {
    throw "Android SDK package 'build-tools/36.1.0' required by Godot 4.8 is missing under $androidSdk"
}

$templatesDir = "$env:APPDATA\Godot\export_templates\4.8.stable"
$templateFile = if ($Release) { "android_release.apk" } else { "android_debug.apk" }
if (-not (Test-Path (Join-Path $templatesDir $templateFile))) {
    throw "Godot 4.8 Android export template missing: $(Join-Path $templatesDir $templateFile)"
}

$buildDir = Join-Path $projectRoot "build"
New-Item -ItemType Directory -Force -Path $buildDir | Out-Null

if (-not $keystore) {
    $keystore = Join-Path $buildDir "debug.keystore"
}
if (-not (Test-Path $keystore)) {
    Write-Host "[KEYSTORE] Generating debug.keystore at $keystore ..."
    & (Join-Path $jdk17Path "bin\keytool.exe") -keyalg RSA -genkeypair -alias androiddebugkey -keypass android `
        -keystore $keystore -storepass android -dname "CN=Android Debug,O=Android,C=US" `
        -validity 9999 -deststoretype pkcs12
    if ($LASTEXITCODE -ne 0) {
        throw "keytool failed to create debug.keystore"
    }
}

$env:JAVA_HOME = $jdk17Path
$env:ANDROID_HOME = $androidSdk
$env:ANDROID_SDK_ROOT = $androidSdk
$env:Path = "$jdk17Path\bin;$env:Path"

# Ensure Godot 4.8 editor_settings has valid Android SDK / JDK / keystore paths
$godotConfigDir = "$env:APPDATA\Godot"
New-Item -ItemType Directory -Force -Path $godotConfigDir | Out-Null
$editorCfg = Join-Path $godotConfigDir "editor_settings-4.8.tres"
if (-not (Test-Path $editorCfg)) {
    Push-Location $env:TEMP
    try {
        & $godotExe --headless --editor --quit 2>$null | Out-Null
    } finally {
        Pop-Location
    }
}
if (Test-Path $editorCfg) {
    $raw = Get-Content -Path $editorCfg -Raw
    $sdkEsc = $androidSdk.Replace("\", "/")
    $jdkEsc = $jdk17Path.Replace("\", "/")
    $ksEsc = $keystore.Replace("\", "/")

    $settingsMap = [ordered]@{
        "export/android/android_sdk_path"      = $sdkEsc
        "export/android/java_sdk_path"         = $jdkEsc
        "export/android/debug_keystore"        = $ksEsc
        "export/android/debug_keystore_user"   = "androiddebugkey"
        "export/android/debug_keystore_pass"   = "android"
        "export/android/release_keystore"      = $ksEsc
        "export/android/release_keystore_user" = "androiddebugkey"
        "export/android/release_keystore_pass" = "android"
    }

    foreach ($kv in $settingsMap.GetEnumerator()) {
        $keyRegex = [regex]::Escape($kv.Key) + '\s*=\s*"[^"]*"'
        $line = "$($kv.Key) = `"$($kv.Value)`""
        if ($raw -match $keyRegex) {
            $raw = [regex]::Replace($raw, $keyRegex, $line)
        } else {
            $raw = $raw.TrimEnd() + "`n" + $line + "`n"
        }
    }
    Set-Content -Path $editorCfg -Value $raw -Encoding UTF8
}

$apkAbsPath = if ([System.IO.Path]::IsPathRooted($OutputPath)) {
    $OutputPath
} else {
    Join-Path $projectRoot $OutputPath
}
$apkDir = Split-Path -Parent $apkAbsPath
New-Item -ItemType Directory -Force -Path $apkDir | Out-Null
if (Test-Path $apkAbsPath) {
    Remove-Item -Force $apkAbsPath
}

Write-Host "=== Bharat Moto Sim: Headless Android APK Export ==="
Write-Host "Project : $projectRoot"
Write-Host "Godot   : $godotExe"
Write-Host "Preset  : $Preset"
Write-Host "Output  : $apkAbsPath"

Write-Host "[1/2] Importing project resources headlessly..."
& $godotExe --headless --path $projectRoot --import
if ($LASTEXITCODE -ne 0) {
    throw "Godot headless resource import failed with exit code $LASTEXITCODE"
}

$exportFlag = if ($Release) { "--export-release" } else { "--export-debug" }
Write-Host "[2/2] Exporting APK ($exportFlag)..."
# The Vulkan shader baker requires a rendering device during release export.
if ($Release) {
    & $godotExe --path $projectRoot $exportFlag $Preset $apkAbsPath
} else {
    & $godotExe --headless --path $projectRoot $exportFlag $Preset $apkAbsPath
}
if ($LASTEXITCODE -ne 0) {
    throw "Godot APK export failed with exit code $LASTEXITCODE"
}

if (-not (Test-Path $apkAbsPath)) {
    throw "Export completed without error, but APK was not created at $apkAbsPath"
}

$info = Get-Item $apkAbsPath
if ($info.Length -lt 1048576) {
    throw "Exported APK is unexpectedly small ($($info.Length) bytes): $apkAbsPath"
}

$fs = [System.IO.File]::OpenRead($apkAbsPath)
try {
    $b0 = $fs.ReadByte()
    $b1 = $fs.ReadByte()
    if ($b0 -ne 0x50 -or $b1 -ne 0x4B) {
        throw "Exported file does not have a valid ZIP/APK header (PK)."
    }
} finally {
    $fs.Dispose()
}

# A headless fallback can still sign a valid APK without the shader cache.
# Catch this before the build is installed and timed on the phone.
if ($Release) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $package = [System.IO.Compression.ZipFile]::OpenRead($apkAbsPath)
    try {
        $shaders = @($package.Entries | Where-Object {
            $_.FullName -like 'assets/.godot/shader_cache/*.vulkan.cache' -and $_.Length -gt 0
        })
        if ($shaders.Count -eq 0) {
            throw "Missing Vulkan shader cache. Enable shader_baker/enabled and export with a GPU."
        }
        Write-Host "[OK] Vulkan shader caches: $($shaders.Count)"
    } finally {
        $package.Dispose()
    }
}

$sizeMB = [Math]::Round($info.Length / 1MB, 2)
Write-Host "[OK] Exported APK: $apkAbsPath ($($info.Length) bytes / $sizeMB MB)"
