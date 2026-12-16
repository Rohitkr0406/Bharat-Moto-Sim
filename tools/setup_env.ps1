$ErrorActionPreference = "Stop"

Write-Host "=== Bharat Moto Sim: Toolchain Bootstrap (UAC-Free Portable) ==="

$toolsRoot = "$env:LOCALAPPDATA\Programs\BharatMotoToolchain"
New-Item -ItemType Directory -Force -Path $toolsRoot | Out-Null

# 1. Godot 4.8-stable (portable zip via winget)
$godotExe = Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter "Godot*win64_console.exe" -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
if (-not $godotExe) {
    $godotExe = Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter "Godot*win64*.exe" -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
}
if (-not $godotExe) {
    Write-Host "[INSTALL] Installing GodotEngine.GodotEngine via winget..."
    winget install --id GodotEngine.GodotEngine --exact --silent --accept-package-agreements --accept-source-agreements
    $godotExe = Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter "Godot*win64_console.exe" -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
}
if (-not $godotExe) { throw "Godot 4.8 executable not found." }
Write-Host "[OK] Godot: $godotExe"

# 2. Blender 5.3.1 portable zip (no UAC needed)
$blenderDir = Join-Path $toolsRoot "blender-5.3.1"
$blenderExe = Get-ChildItem $blenderDir -Recurse -Filter "blender.exe" -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
if (-not $blenderExe) {
    $sysBlender = Get-ChildItem "C:\Program Files\Blender Foundation" -Recurse -Filter "blender.exe" -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
    if ($sysBlender) { $blenderExe = $sysBlender }
}
if (-not $blenderExe) {
    $blenderZip = "$env:TEMP\blender-5.3.1-windows-x64.zip"
    if (-not (Test-Path $blenderZip)) {
        Write-Host "[DOWNLOAD] Downloading Blender 5.3.1 portable zip..."
        curl.exe -L -f --progress-bar -o $blenderZip "https://download.blender.org/release/Blender5.3/blender-5.3.1-windows-x64.zip"
        if ($LASTEXITCODE -ne 0) { throw "Failed to download Blender 5.3.1 portable zip." }
    }
    Write-Host "[EXTRACT] Extracting Blender 5.3.1..."
    New-Item -ItemType Directory -Force -Path $blenderDir | Out-Null
    Expand-Archive -Path $blenderZip -DestinationPath $blenderDir -Force
    Remove-Item -Force $blenderZip -ErrorAction SilentlyContinue
    $blenderExe = Get-ChildItem $blenderDir -Recurse -Filter "blender.exe" | Select-Object -First 1 -ExpandProperty FullName
}
Write-Host "[OK] Blender: $blenderExe"

# 3. Eclipse Temurin JDK 17 portable zip (no UAC needed)
$jdkDir = Join-Path $toolsRoot "temurin-17"
$jdk17Path = Get-ChildItem $jdkDir -Directory -ErrorAction SilentlyContinue | Where-Object { Test-Path (Join-Path $_.FullName "bin\java.exe") } | Select-Object -First 1 -ExpandProperty FullName
if (-not $jdk17Path) {
    $sysJdk = Get-ChildItem "C:\Program Files\Eclipse Adoptium" -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -like "jdk-17*" } | Select-Object -First 1 -ExpandProperty FullName
    if ($sysJdk) { $jdk17Path = $sysJdk }
}
if (-not $jdk17Path) {
    $jdkZip = "$env:TEMP\temurin17.zip"
    if (-not (Test-Path $jdkZip)) {
        Write-Host "[DOWNLOAD] Downloading Temurin JDK 17 portable zip..."
        curl.exe -L -f --progress-bar -o $jdkZip "https://api.adoptium.net/v3/binary/latest/17/ga/windows/x64/jdk/hotspot/normal/eclipse"
        if ($LASTEXITCODE -ne 0) { throw "Failed to download Temurin JDK 17." }
    }
    Write-Host "[EXTRACT] Extracting Temurin JDK 17..."
    New-Item -ItemType Directory -Force -Path $jdkDir | Out-Null
    Expand-Archive -Path $jdkZip -DestinationPath $jdkDir -Force
    Remove-Item -Force $jdkZip -ErrorAction SilentlyContinue
    $jdk17Path = Get-ChildItem $jdkDir -Directory | Where-Object { Test-Path (Join-Path $_.FullName "bin\java.exe") } | Select-Object -First 1 -ExpandProperty FullName
}
Write-Host "[OK] JDK 17: $jdk17Path"

# 4. Godot 4.8 Export Templates
$templatesDir = "$env:APPDATA\Godot\export_templates\4.8.stable"
$androidDebugApk = Join-Path $templatesDir "android_debug.apk"
if (-not (Test-Path $androidDebugApk)) {
    New-Item -ItemType Directory -Force -Path $templatesDir | Out-Null
    $tpzUrl = "https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_export_templates.tpz"
    $tpzZip = "$env:TEMP\Godot_v4.8-stable_export_templates.zip"
    if (-not (Test-Path $tpzZip)) {
        Write-Host "[DOWNLOAD] Downloading Godot 4.8 export templates..."
        curl.exe -L -f --progress-bar -o $tpzZip $tpzUrl
        if ($LASTEXITCODE -ne 0) { throw "Failed to download Godot export templates." }
    }
    $extractTmp = "$env:TEMP\godot_templates_extract"
    if (Test-Path $extractTmp) { Remove-Item -Recurse -Force $extractTmp }
    Write-Host "[EXTRACT] Extracting Godot export templates..."
    Expand-Archive -Path $tpzZip -DestinationPath $extractTmp -Force
    $inner = Join-Path $extractTmp "templates"
    if (-not (Test-Path $inner)) { $inner = $extractTmp }
    Copy-Item -Path "$inner\*" -Destination $templatesDir -Recurse -Force
    Remove-Item -Recurse -Force $extractTmp
    Remove-Item -Force $tpzZip -ErrorAction SilentlyContinue
}
Write-Host "[OK] Export Templates: $templatesDir"

# 5. Android SDK Command-Line Tools
$androidSdk = "$env:LOCALAPPDATA\Android\Sdk"
$cmdlineLatest = "$androidSdk\cmdline-tools\latest"
$sdkManager = "$cmdlineLatest\bin\sdkmanager.bat"

if (-not (Test-Path $sdkManager)) {
    New-Item -ItemType Directory -Force -Path "$androidSdk\cmdline-tools" | Out-Null
    $studioHtml = (Invoke-WebRequest -Uri "https://developer.android.com/studio" -UseBasicParsing).Content
    $match = [regex]::Match($studioHtml, 'https://dl\.google\.com/android/repository/commandlinetools-win-[0-9]+_latest\.zip')
    if (-not $match.Success) {
        throw "Could not resolve Android commandlinetools-win URL from developer.android.com/studio"
    }
    $cmdUrl = $match.Value
    $cmdZip = "$env:TEMP\android_cmdtools.zip"
    Write-Host "[DOWNLOAD] Downloading Android CLI tools from $cmdUrl ..."
    curl.exe -L -f --progress-bar -o $cmdZip $cmdUrl
    if ($LASTEXITCODE -ne 0) { throw "Failed to download Android CLI tools." }

    $cmdExtract = "$env:TEMP\android_cmd_extract"
    if (Test-Path $cmdExtract) { Remove-Item -Recurse -Force $cmdExtract }
    Expand-Archive -Path $cmdZip -DestinationPath $cmdExtract -Force
    if (Test-Path $cmdlineLatest) { Remove-Item -Recurse -Force $cmdlineLatest }
    Move-Item -Path "$cmdExtract\cmdline-tools" -Destination $cmdlineLatest
    Remove-Item -Recurse -Force $cmdExtract
    Remove-Item -Force $cmdZip -ErrorAction SilentlyContinue
}
Write-Host "[OK] Android cmdline-tools: $cmdlineLatest"

# 6. Install required Android SDK packages using JDK 17
$env:JAVA_HOME = $jdk17Path
$env:Path = "$jdk17Path\bin;$env:Path"
$env:ANDROID_HOME = $androidSdk
$env:ANDROID_SDK_ROOT = $androidSdk

$requiredPkgs = @("platform-tools", "platforms;android-35", "build-tools;35.0.1")
if (-not (Test-Path "$androidSdk\platforms\android-35") -or -not (Test-Path "$androidSdk\build-tools\35.0.1")) {
    Write-Host "[SDK] Accepting Android SDK licenses and installing packages..."
    $yesInput = ("y`n" * 20)
    $yesInput | & $sdkManager "--sdk_root=$androidSdk" --licenses | Out-Null
    & $sdkManager "--sdk_root=$androidSdk" $requiredPkgs
    if ($LASTEXITCODE -ne 0) { throw "sdkmanager failed to install Android packages." }
}
Write-Host "[OK] Android SDK packages installed at $androidSdk"

# 7. Generate debug.keystore
$projectRoot = Split-Path -Parent $PSScriptRoot
$buildDir = Join-Path $projectRoot "build"
New-Item -ItemType Directory -Force -Path $buildDir | Out-Null
$keystore = Join-Path $buildDir "debug.keystore"
if (-not (Test-Path $keystore)) {
    Write-Host "[KEYSTORE] Generating debug.keystore..."
    & "$jdk17Path\bin\keytool.exe" -keyalg RSA -genkeypair -alias androiddebugkey -keypass android `
        -keystore $keystore -storepass android -dname "CN=Android Debug,O=Android,C=US" `
        -validity 9999 -deststoretype pkcs12
    if ($LASTEXITCODE -ne 0) { throw "keytool failed to create debug.keystore" }
}
Write-Host "[OK] Keystore: $keystore"

# 8. Save paths & configure Godot editor settings
$envMap = @{
    godot = $godotExe
    blender = $blenderExe
    jdk17 = $jdk17Path
    android_sdk = $androidSdk
    keystore = $keystore
}
$envMap | ConvertTo-Json | Set-Content -Path (Join-Path $PSScriptRoot "env_paths.json") -Encoding UTF8

$godotConfigDir = "$env:APPDATA\Godot"
New-Item -ItemType Directory -Force -Path $godotConfigDir | Out-Null
$editorCfg = Join-Path $godotConfigDir "editor_settings-4.8.tres"
if (-not (Test-Path $editorCfg)) {
    & $godotExe --headless --quit 2>$null | Out-Null
}
$cfgFiles = Get-ChildItem $godotConfigDir -Filter "editor_settings-4*.tres" -ErrorAction SilentlyContinue
foreach ($f in $cfgFiles) {
    $raw = Get-Content $f.FullName -Raw
    $sdkEsc = $androidSdk.Replace("\", "/")
    $jdkEsc = $jdk17Path.Replace("\", "/")
    $ksEsc = $keystore.Replace("\", "/")
    $linesToAdd = @()
    if ($raw -notmatch 'export/android/android_sdk_path') { $linesToAdd += "export/android/android_sdk_path = `"$sdkEsc`"" }
    if ($raw -notmatch 'export/android/java_sdk_path') { $linesToAdd += "export/android/java_sdk_path = `"$jdkEsc`"" }
    if ($raw -notmatch 'export/android/debug_keystore') { $linesToAdd += "export/android/debug_keystore = `"$ksEsc`"" }
    if ($raw -notmatch 'export/android/debug_keystore_user') { $linesToAdd += "export/android/debug_keystore_user = `"androiddebugkey`"" }
    if ($raw -notmatch 'export/android/debug_keystore_pass') { $linesToAdd += "export/android/debug_keystore_pass = `"android`"" }
    if ($linesToAdd.Count -gt 0) {
        Add-Content -Path $f.FullName -Value ("`n" + ($linesToAdd -join "`n"))
    }
}

Write-Host "`n=== Verification ==="
& $godotExe --headless --version
& $blenderExe --background --version
& "$jdk17Path\bin\java.exe" -version
Write-Host "=== Setup Complete ==="
