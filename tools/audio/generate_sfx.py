import math
import os
import random
import struct
import wave

SAMPLE_RATE = 22050
OUT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "assets", "audio"))


def write_wav(filename: str, samples: list[float]) -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, filename)
    peak = max((abs(s) for s in samples), default=1.0)
    scale = 0.88 / peak if peak > 0.88 else 1.0
    with wave.open(path, "w") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        frames = bytearray()
        for s in samples:
            v = max(-1.0, min(1.0, s * scale))
            frames.extend(struct.pack("<h", int(v * 32767.0)))
        wf.writeframes(bytes(frames))
    print(f"[AUDIO] Wrote {filename} ({len(samples)/SAMPLE_RATE:.2f}s)")


def make_engine_loop(cycles: int, duration_s: float, brightness: float, valve_tick: float) -> list[float]:
    """Generate a click-free integer-cycle 4-stroke single-cylinder loop."""
    n = int(round(duration_s * SAMPLE_RATE))
    f0 = cycles / (n / SAMPLE_RATE)
    rng = random.Random(42 + cycles)
    samples = []
    for i in range(n):
        t = i / SAMPLE_RATE
        phase = 2.0 * math.pi * f0 * t
        # Asymmetric combustion pulse + exhaust resonance
        pulse = math.sin(phase) + 0.65 * math.sin(2.0 * phase + 0.4) + 0.42 * math.sin(3.0 * phase + 0.8)
        pulse += brightness * (0.28 * math.sin(4.0 * phase) + 0.18 * math.sin(5.0 * phase) + 0.10 * math.sin(7.0 * phase))
        # Subtle mechanical tappet click synchronized to cam (half firing rate -> integer pairs)
        cam_env = max(0.0, math.sin(phase * 0.5)) ** 16
        tick = valve_tick * cam_env * math.sin(2.0 * math.pi * 1850.0 * t)
        # Soft breathy intake texture (wrapped smoothly)
        noise = (rng.random() * 2.0 - 1.0) * 0.03 * (0.5 + 0.5 * math.sin(phase))
        samples.append(pulse * 0.36 + tick + noise)
    return samples


def make_clutch_bite_rumble() -> list[float]:
    duration_s = 0.60
    n = int(round(duration_s * SAMPLE_RATE))
    f1 = 24 / (n / SAMPLE_RATE)  # 40 Hz
    f2 = 39 / (n / SAMPLE_RATE)  # 65 Hz
    samples = []
    for i in range(n):
        t = i / SAMPLE_RATE
        val = 0.55 * math.sin(2.0 * math.pi * f1 * t) + 0.35 * math.sin(2.0 * math.pi * f2 * t)
        val += 0.15 * math.sin(2.0 * math.pi * (f1 * 3.0) * t)
        samples.append(val * 0.5)
    return samples


def make_kick_fail() -> list[float]:
    n = int(0.65 * SAMPLE_RATE)
    rng = random.Random(101)
    samples = []
    for i in range(n):
        t = i / SAMPLE_RATE
        val = 0.0
        # Ratchet clicks 0.00 - 0.18s
        if t < 0.18:
            ratchet = max(0.0, math.sin(2.0 * math.pi * 42.0 * t)) ** 8
            val += ratchet * 0.45 * (math.sin(2.0 * math.pi * 1200.0 * t) + 0.4 * (rng.random() * 2 - 1))
        # Weak compression thud + hollow intake cough 0.16 - 0.52s
        if 0.16 <= t < 0.52:
            dt = t - 0.16
            env = math.exp(-dt * 9.0) * math.sin(min(1.0, dt / 0.04) * math.pi * 0.5)
            freq = 68.0 - 25.0 * dt
            val += env * (0.65 * math.sin(2.0 * math.pi * freq * dt) + 0.25 * (rng.random() * 2 - 1))
        samples.append(val)
    return samples


def make_kick_start() -> list[float]:
    n = int(0.95 * SAMPLE_RATE)
    rng = random.Random(102)
    samples = []
    for i in range(n):
        t = i / SAMPLE_RATE
        val = 0.0
        # Brisk kick ratchet 0.00 - 0.16s
        if t < 0.16:
            ratchet = max(0.0, math.sin(2.0 * math.pi * 55.0 * t)) ** 8
            val += ratchet * 0.42 * math.sin(2.0 * math.pi * 1350.0 * t)
        # Compression catch + rev flare 0.14 - 0.95s
        if t >= 0.14:
            dt = t - 0.14
            # Firing rate rises quickly to ~28 Hz then settles toward 13 Hz
            f = 13.0 + 18.0 * math.exp(-dt * 3.8)
            env = min(1.0, dt / 0.06) * math.exp(-max(0.0, dt - 0.45) * 3.2)
            p = 2.0 * math.pi * f * dt
            roar = math.sin(p) + 0.6 * math.sin(2.0 * p + 0.3) + 0.4 * math.sin(3.0 * p)
            val += env * (0.42 * roar + 0.06 * (rng.random() * 2 - 1))
        samples.append(val)
    return samples


def make_starter_crank() -> list[float]:
    duration_s = 0.60
    n = int(round(duration_s * SAMPLE_RATE))
    samples = []
    for i in range(n):
        t = i / SAMPLE_RATE
        # 5 compression strokes per 0.6s
        stroke = 0.55 + 0.45 * math.sin(2.0 * math.pi * (5.0 / 0.60) * t)
        whir = math.sin(2.0 * math.pi * 320.0 * t) + 0.45 * math.sin(2.0 * math.pi * 640.0 * t)
        thump = math.sin(2.0 * math.pi * 65.0 * t)
        samples.append(stroke * (0.28 * whir + 0.35 * thump))
    return samples


def make_engine_stall() -> list[float]:
    n = int(0.65 * SAMPLE_RATE)
    samples = []
    for i in range(n):
        t = i / SAMPLE_RATE
        f = max(4.0, 14.0 - 16.0 * t)
        env = math.exp(-t * 4.5)
        # Sputtering double-buck
        buck = 1.0 + 0.6 * math.sin(2.0 * math.pi * 5.5 * t)
        p = 2.0 * math.pi * f * t
        s = env * buck * (0.55 * math.sin(p) + 0.35 * math.sin(2.0 * p))
        if 0.34 < t < 0.40:
            s += 0.3 * math.exp(-(t - 0.34) * 80.0) * math.sin(2.0 * math.pi * 420.0 * t)
        samples.append(s)
    return samples


def make_gear_clunk() -> list[float]:
    n = int(0.11 * SAMPLE_RATE)
    rng = random.Random(205)
    samples = []
    for i in range(n):
        t = i / SAMPLE_RATE
        env = math.exp(-t * 52.0)
        body = math.sin(2.0 * math.pi * 175.0 * t) + 0.6 * math.sin(2.0 * math.pi * 680.0 * t)
        click = 0.35 * (rng.random() * 2 - 1) * math.exp(-t * 120.0)
        samples.append(env * 0.6 * body + click)
    return samples


def make_horn() -> list[float]:
    # Integer cycles for clean sustained loop when held
    duration_s = 0.25
    n = int(round(duration_s * SAMPLE_RATE))
    f1 = 104 / (n / SAMPLE_RATE)  # ~416 Hz
    f2 = 131 / (n / SAMPLE_RATE)  # ~524 Hz
    samples = []
    for i in range(n):
        t = i / SAMPLE_RATE
        s = 0.0
        for h, w in [(1, 1.0), (2, 0.45), (3, 0.55), (4, 0.22), (5, 0.18)]:
            s += w * (math.sin(2.0 * math.pi * f1 * h * t) + 0.9 * math.sin(2.0 * math.pi * f2 * h * t))
        samples.append(s * 0.22)
    return samples


def make_indicator_click() -> list[float]:
    n = int(0.05 * SAMPLE_RATE)
    samples = []
    for i in range(n):
        t = i / SAMPLE_RATE
        env = math.exp(-t * 140.0)
        samples.append(env * (math.sin(2.0 * math.pi * 2400.0 * t) + 0.5 * math.sin(2.0 * math.pi * 4100.0 * t)))
    return samples


def _crossfade_loop(samples: list[float], n: int, fade: int) -> list[float]:
    """Blend tail [n : n+fade] into head [0 : fade] and trim to n samples for click-free looping."""
    for k in range(fade):
        w = k / fade
        samples[k] = samples[k] * w + samples[n + k] * (1.0 - w)
    return samples[:n]


def make_skid_loop() -> list[float]:
    duration_s = 0.80
    n = int(round(duration_s * SAMPLE_RATE))
    fade = int(0.05 * SAMPLE_RATE)
    rng = random.Random(303)
    prev = 0.0
    samples = []
    for i in range(n + fade):
        t = i / SAMPLE_RATE
        white = rng.random() * 2.0 - 1.0
        # Simple resonant screech + filtered noise
        prev = prev * 0.72 + white * 0.28
        screech = math.sin(2.0 * math.pi * 920.0 * t + 0.8 * math.sin(2.0 * math.pi * 15.0 * t))
        samples.append(0.35 * prev + 0.30 * screech * (0.6 + 0.4 * white))
    return _crossfade_loop(samples, n, fade)


def make_gravel_crunch() -> list[float]:
    n = int(0.35 * SAMPLE_RATE)
    rng = random.Random(404)
    samples = []
    for i in range(n):
        t = i / SAMPLE_RATE
        env = math.exp(-t * 9.0)
        grit = (rng.random() * 2.0 - 1.0) * (1.0 if rng.random() > 0.65 else 0.25)
        samples.append(env * grit * 0.65)
    return samples


def make_ambient_bed(
    seed: int,
    base_hum_hz: float,
    wind_amt: float,
    rush_amt: float = 0.0,
    mod_hz: float = 0.5,
) -> list[float]:
    duration_s = 2.0
    n = int(round(duration_s * SAMPLE_RATE))
    fade = int(0.1 * SAMPLE_RATE)
    rng = random.Random(seed)
    lp_low = 0.0
    lp_mid = 0.0
    lp_fast = 0.0
    samples = []
    for i in range(n + fade):
        t = i / SAMPLE_RATE
        white = rng.random() * 2.0 - 1.0
        lp_low = lp_low * 0.95 + white * 0.05
        lp_mid = lp_mid * 0.82 + white * 0.18
        lp_fast = lp_fast * 0.55 + white * 0.45
        band_wind = lp_mid - lp_low
        swell = 0.85 + 0.15 * math.sin(2.0 * math.pi * mod_hz * t)
        hum = 0.07 * math.sin(2.0 * math.pi * base_hum_hz * t) + 0.03 * math.sin(2.0 * math.pi * (base_hum_hz * 2.0) * t)
        rush = rush_amt * (0.65 * band_wind + 0.35 * lp_fast)
        samples.append((lp_low * wind_amt + rush) * swell + hum)
    return _crossfade_loop(samples, n, fade)


if __name__ == "__main__":
    write_wav("engine_idle.wav", make_engine_loop(13, 1.20, 0.25, 0.08))
    write_wav("engine_mid.wav", make_engine_loop(26, 0.80, 0.65, 0.05))
    write_wav("engine_high.wav", make_engine_loop(30, 0.50, 1.00, 0.03))
    write_wav("clutch_bite_rumble.wav", make_clutch_bite_rumble())
    write_wav("kick_crank_fail.wav", make_kick_fail())
    write_wav("kick_crank_start.wav", make_kick_start())
    write_wav("starter_crank.wav", make_starter_crank())
    write_wav("engine_stall.wav", make_engine_stall())
    write_wav("gear_clunk.wav", make_gear_clunk())
    write_wav("bike_horn.wav", make_horn())
    write_wav("indicator_click.wav", make_indicator_click())
    write_wav("tire_skid.wav", make_skid_loop())
    write_wav("gravel_crunch.wav", make_gravel_crunch())
    write_wav("ambient_gali.wav", make_ambient_bed(501, 50.0, 0.48, rush_amt=0.05, mod_hz=0.5))
    write_wav("ambient_highway.wav", make_ambient_bed(502, 75.0, 0.72, rush_amt=0.45, mod_hz=1.0))
    print("[AUDIO] All procedural SFX generated successfully.")
