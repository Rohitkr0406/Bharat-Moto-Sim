"""Save one ride's Godot performance records without clearing the device log."""
import argparse
import re
import subprocess
import time
from pathlib import Path


def capture(adb, path, seconds):
    def read(*args):
        return subprocess.check_output([adb, *args], text=True, errors="replace", timeout=15)

    end = time.monotonic() + seconds
    game = None
    seen = set()
    with path.open("x", encoding="utf-8", buffering=1) as log:
        while time.monotonic() < end:
            try:
                pid = read("shell", "pidof", "com.bharatmotosim.app").strip()
                if not pid.isdecimal():
                    raise ValueError("Expected exactly one running game process")
                if game and pid != game:
                    raise RuntimeError("Game restarted. Start a fresh capture.")
                game = pid
                for line in read("logcat", "-d", "--pid=" + pid, "-s", "godot").splitlines():
                    if line not in seen and re.search(r"PERF (tick|hitch|event|load|mode|chunk|cost|BENCH)\b", line):
                        seen.add(line)
                        print(line, file=log)
            except (subprocess.CalledProcessError, subprocess.TimeoutExpired):
                print("Waiting for game or device", flush=True)
            time.sleep(5)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log", type=Path)
    parser.add_argument("--adb", default="adb")
    parser.add_argument("--seconds", type=int, default=900)
    args = parser.parse_args()
    capture(args.adb, args.log, args.seconds)
