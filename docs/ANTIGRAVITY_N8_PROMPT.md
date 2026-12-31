> Archived for ca1a8cc only. New builds start directly in Rust mode and have no Gameplay switch.

# Antigravity phone test prompt

Take charge of one guided Android test session for Bharat Moto Sim. Talk to me in simple Hinglish, give one short instruction at a time, monitor the phone yourself, and produce a single report for Codex. I will only ride and give subjective feedback. Do not change code, rebuild, commit, clear logcat, change phone settings, uninstall, clear app data or touch the keystore. Do not repeatedly ask for rides. Mark interrupted or unavailable checks NOT VERIFIED.

## Prepare

Use the project root C:\Users\rks93\Downloads\Bike_simulator on auto-build. Read AGENTS.md and PERF_PLAN.md for context. Test this specific locally built release. Verify SHA256 before installing. Stop on mismatch, signature failure or missing package. Use only the owner's USB device. Wait until I am ready before replacing a running game.

~~~powershell
$p = Get-Content tools/env_paths.json -Raw | ConvertFrom-Json
$adb = Join-Path $p.android_sdk 'platform-tools/adb.exe'
$apk = 'build/Bharat-N8-80C6FA36.apk'
if ((Get-FileHash $apk).Hash -ne '80C6FA36C27CEB9ECB541916AB01B8118B138CECB775C1E3E5CE253AABCD8319') { throw 'Wrong APK' }
& $adb devices -l
$env:ANDROID_SERIAL = '33f22403'
& $adb install -r $apk
if ($LASTEXITCODE) { throw 'Install failed' }
& $adb shell monkey -p com.bharatmotosim.app -c android.intent.category.LAUNCHER 1
~~~

Confirm game foreground, aarch64 native startup, and no missing extension, script error or panic. Start the collector in a separate terminal before Ride Now, with the same adb path and serial. Keep the terminal running and monitor its output file every 15 seconds. Use a fresh filename each time.

~~~powershell
$log = "build/ride-$(Get-Date -Format yyyyMMdd-HHmmss).log"
python tools/capture_ride.py $log --adb $adb --seconds 1500
~~~

## One session

1. Guide me to Settings → Gameplay. Show Debug Perf Stats & BENCH ON. Do not press BENCH. Verify Experimental Rust bike (next ride) defaults OFF. Record graphics preset, scale, control layout and tilt. Keep graphics, traffic and control settings unchanged between modes. No screenshots, memory dumps or input injection during timed riding.
2. Free Roam → Patna Daldali Gali → Ride Now. Confirm PERF mode bike=gdscript drivetrain=gdscript, load and ticks. Record a 90-second reference from spawn. Guide me through ignition, clutch bite, first gear launch, second gear, gentle braking and one turn into Loha Singh Gali. Note stalls, braking and tilt feel.
3. Exit to Garage. Settings → Gameplay → Experimental Rust bike (next ride) ON. Start a NEW ride in the same zone. Restart alone does not select a different bike. Require PERF mode bike=rust drivetrain=rust. Check live FPS logs. If either marker is missing, report that mode unverified.
4. Repeat the same first 90 seconds as part of one continuous 10-minute Rust ride. Then guide me through Kadamkuan, Rajendra Path and Dariyapur Gola Road, returning past busy shops and junctions. Include slow clutch plus rear brake turns, indicators, horn, mirrors, a stop and relaunch. Keep the game foreground. Give brief time updates and tell me when to stop. No extra 10-minute runs. Ask me once about input lag, handling, visible traffic, pop-in and stutters.
5. After timing, check Restart, pause overlay and return to Garage. If time allows, try RTO checkpoint scoring and a deliberate line touch. Switch experimental bike and debug overlay OFF at the end. Leave saved progress and layouts alone.

## Evidence and report

Use the first full tick interval after loading for each mode. Retain startup frames separately. Never discard riding hitches. Before analysis split the log by PERF mode marker, retaining the associated load and all events. Use the preceding tick timestamp plus 1 millisecond as the start of a full interval. Use python tools/phone_perf.py MODE_LOG --start HH:MM:SS.mmm --seconds 90 for matching segments and --seconds 600 for Rust. Exit 1 means budget exceeded, 2 incomplete or interrupted. Keep the original files. Check game PID logs for errors and VkSurfaceView changes. Avoid unrelated phone data.

Write build/ANTIGRAVITY_N8_REPORT.md and give me its path plus a short Hinglish summary. Include build hash, commit, phone, timestamps, mode evidence, route, settings, Rider feedback, and a side-by-side table. Report Ride Now and Restart smooth10, sample count and duration, mean/minimum two-second FPS, last-minute FPS, windows below 30, worst frame, every hitch above 50 ms with nearby PERF cost and chunk lines, peak physics, draws and triangles. State load target under 5 s, sustained FPS at least 30, frame at most 50 ms, physics at most 8 ms, draws at most 250, triangles at most 350000. Flag interruptions and missing data. Separate confirmed findings from hypotheses. Include reproducible steps, severity, timestamps and relevant excerpts for every issue, even if the app crashes. Provide the report and game-only logs together in a ZIP in build. Do not upload anything externally.
