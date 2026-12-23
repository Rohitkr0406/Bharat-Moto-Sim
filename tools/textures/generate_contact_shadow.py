"""Generates soft radial contact_shadow.png for GTA-style actor/vehicle grounding."""
import os
import math
from PIL import Image

OUT = r"c:\Users\rks93\Downloads\Bike_simulator\assets\textures\pbr\contact_shadow.png"
os.makedirs(os.path.dirname(OUT), exist_ok=True)

N = 128
img = Image.new("RGBA", (N, N), (0, 0, 0, 0))
px = img.load()
cx = cy = (N - 1) * 0.5
for y in range(N):
    for x in range(N):
        dx = (x - cx) / (N * 0.46)
        dy = (y - cy) / (N * 0.46)
        r = math.sqrt(dx * dx + dy * dy)
        if r >= 1.0:
            a = 0
        else:
            # Smooth rich center darkening fading cleanly to 0 at edge
            fall = (1.0 - r * r) ** 1.65
            a = int(max(0, min(255, fall * 165)))
        px[x, y] = (8, 8, 12, a)

img.save(OUT, "PNG")
print(f"Saved {OUT} ({os.path.getsize(OUT)} bytes)")
