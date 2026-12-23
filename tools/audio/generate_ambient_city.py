"""Generates lightweight procedural looping ambient audio beds for Bharat Moto Sim:
- city_ambience.wav: distant market murmur + soft traffic hum + occasional faint distant horn + birds
- ganga_breeze.wav: gentle riverfront breeze + water lap + distant gulls
"""
import os
import math
import random
import struct
import wave

OUT_DIR = r"c:\Users\rks93\Downloads\Bike_simulator\assets\audio"
os.makedirs(OUT_DIR, exist_ok=True)
SR = 22050
DUR = 8.0
N = int(SR * DUR)


def save_wav(path, samples):
    with wave.open(path, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        buf = bytearray()
        for s in samples:
            v = int(max(-1.0, min(1.0, s)) * 32767.0)
            buf += struct.pack("<h", v)
        w.writeframes(buf)
    print(f"Saved {path} ({os.path.getsize(path)} bytes)")


def make_city_ambience():
    rng = random.Random(101)
    # Filtered brown noise for distant traffic rumble & warm market hum
    brown = 0.0
    lp = 0.0
    samples = []
    # Faint distant horn bursts (soft Indian two-tone beep at t=1.8s and t=5.4s)
    horn_events = [(1.8, 0.22, 415.0), (2.12, 0.16, 415.0), (5.45, 0.30, 390.0)]
    bird_events = [(0.9, 2600.0), (3.1, 3050.0), (6.3, 2800.0)]

    for i in range(N):
        t = i / SR
        # Smooth seamless loop envelope near edges
        white = rng.uniform(-1.0, 1.0)
        brown = max(-1.0, min(1.0, brown * 0.992 + white * 0.045))
        lp = lp * 0.94 + white * 0.06
        murmur_env = 0.65 + 0.35 * math.sin(2.0 * math.pi * t / DUR * 2.0)
        val = brown * 0.26 + lp * 0.09 * murmur_env

        # Soft distant auto horn
        for ht, hd, hf in horn_events:
            if ht <= t <= ht + hd:
                env = math.sin(math.pi * (t - ht) / hd)
                val += env * 0.042 * (math.sin(2.0 * math.pi * hf * t) + 0.45 * math.sin(2.0 * math.pi * hf * 1.26 * t))

        # Occasional sparrow chirp
        for bt, bf in bird_events:
            if bt <= t <= bt + 0.16:
                p = (t - bt) / 0.16
                env = math.sin(math.pi * p)
                freq = bf + 550.0 * math.sin(p * math.pi * 2.0)
                val += env * 0.024 * math.sin(2.0 * math.pi * freq * t)

        samples.append(val)
    save_wav(os.path.join(OUT_DIR, "city_ambience.wav"), samples)


def make_ganga_breeze():
    rng = random.Random(202)
    lp1 = 0.0
    lp2 = 0.0
    samples = []
    for i in range(N):
        t = i / SR
        white = rng.uniform(-1.0, 1.0)
        lp1 = lp1 * 0.985 + white * 0.015
        lp2 = lp2 * 0.90 + white * 0.10
        swell = 0.55 + 0.45 * math.sin(2.0 * math.pi * t / DUR)
        lap = 0.5 + 0.5 * math.sin(2.0 * math.pi * t / DUR * 5.0)
        val = lp1 * 0.42 * swell + lp2 * 0.07 * lap
        # Soft river bird
        if 2.4 <= t <= 2.65:
            p = (t - 2.4) / 0.25
            val += math.sin(math.pi * p) * 0.018 * math.sin(2.0 * math.pi * (1950.0 - 420.0 * p) * t)
        samples.append(val)
    save_wav(os.path.join(OUT_DIR, "ganga_breeze.wav"), samples)


if __name__ == "__main__":
    make_city_ambience()
    make_ganga_breeze()
