"""Summarize a single Godot logcat run, including all hitches in the window.

Collect with adb logcat -d --pid=<game PID> -s godot > build/ride.log.
Specify the first actual ride timestamp after leaving settings. The raw startup
sample includes the duration of the Android settings overlay. It is reported
separately when outside the explicit measurement window.
"""
import argparse
import re
from datetime import datetime
from pathlib import Path
from statistics import fmean
from typing import NamedTuple


class Tick(NamedTuple):
    time: datetime
    fps: float
    worst: float
    physics: float
    draws: int
    triangles: int


def timestamp(value):
    return datetime.strptime(value, "%H:%M:%S.%f")


def summarize(text, start, seconds):
    ticks = []
    loads = []
    bench = False
    interruptions = []
    uploads = []
    hitches = []
    outside = []
    pids = set()
    # Repeated snapshots from the same adb buffer can overlap.
    for line in dict.fromkeys(text.splitlines()):
        if "PERF load start smooth10_ms=" in line:
            loads.append(float(line.split("smooth10_ms=")[1]))
        if not any(token in line for token in (
                "PERF tick ", "PERF BENCH", "PERF event ", "PERF chunk ", "PERF hitch ")):
            continue
        fields = line.split()
        moment = timestamp(fields[1])
        if moment < start:
            if "PERF tick " in line:
                outside.append(line)
            continue
        if "PERF event " in line:
            interruptions.append((fields[1], fields[-1]))
            continue
        if "PERF chunk " in line:
            uploads.append(int(line.split("attach_us=")[1]))
            continue
        if "PERF hitch " in line:
            hitches.append((fields[1], float(line.split("wall_ms=")[1])))
            continue
        if "PERF BENCH" in line:
            bench = True
            continue
        pids.add(fields[2])
        values = dict(re.findall(r"(\w+)=([0-9.]+)", line))
        ticks.append(Tick(moment, float(values["fps"]), float(values["worst_ms"]),
                          float(values["physics_ms"]), int(values["draw_calls"]),
                          int(values["tris"])))
        if (moment - start).total_seconds() >= seconds:
            break
    if not ticks or len(pids) != 1:
        raise ValueError("Expected a single process with PERF ticks after start")
    elapsed = (ticks[-1].time - start).total_seconds()
    gaps = [(t.time - t0).total_seconds()
            for t0, t in zip([start] + [t.time for t in ticks], ticks)]
    if min(gaps) <= 0:
        raise ValueError("Non-monotonic times; use a same-day log from one run")
    print(f"Ride Now smooth10 ms {loads}. Earlier ticks outside window {len(outside)}")
    print(f"Samples {len(ticks)}, elapsed {elapsed:.2f}s, largest gap {max(gaps):.2f}s")
    print(f"FPS mean {fmean(t.fps for t in ticks):.2f}, min {min(t.fps for t in ticks)}, "
          f"last {ticks[-1].fps}, windows below 30 {sum(t.fps < 30 for t in ticks)}")
    print(f"Worst frame {max(t.worst for t in ticks)} ms, "
          f"max physics average {max(t.physics for t in ticks)} ms")
    print(f"Final minute mean {fmean(t.fps for t in ticks if (ticks[-1].time-t.time).total_seconds()<60):.2f}, "
          f"frames over 50ms in {sum(t.worst > 50 for t in ticks)} windows")
    print(f"Mean draws {fmean(t.draws for t in ticks):.1f}, "
          f"mean triangles {fmean(t.triangles for t in ticks):.0f}")
    print(f"Logged slow uploads {len(uploads)}, peak {max(uploads, default=0)} us")
    print(f"Wall hitches {len(hitches)}, peak {max((ms for _, ms in hitches), default=0)} ms")
    if interruptions:
        print("Interruptions", interruptions)
    if elapsed < seconds or max(gaps) > 3.0 or bench or interruptions:
        print("Incomplete or mixed benchmark capture")
        return 2
    return int(any(ms > 50 for _, ms in hitches) or any(t.fps < 30 or t.worst > 50 or t.physics > 8 for t in ticks))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log", type=Path)
    parser.add_argument("--start", type=timestamp, required=True, help="HH:MM:SS.mmm")
    parser.add_argument("--seconds", type=int, default=600)
    args = parser.parse_args()
    raw = args.log.read_bytes()
    encoding = "utf-16" if raw.startswith(b"\xff\xfe") else "utf-8-sig"
    raise SystemExit(summarize(raw.decode(encoding), args.start, args.seconds))
