"""Generates compact, razor-sharp, seamlessly tiling PBR albedo + normal map PNGs
for Bharat Moto Sim (Payback 2/3-inspired crisp mobile visuals in a tiny footprint).
Outputs into assets/textures/pbr/.
"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

OUT_DIR = Path(__file__).resolve().parents[2] / "assets" / "textures" / "pbr"
OUT_DIR.mkdir(parents=True, exist_ok=True)


def tile_noise(h: int, w: int, scale: int, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    gh, gw = max(2, h // scale), max(2, w // scale)
    grid = rng.random((gh, gw), dtype=np.float32)
    # Periodic upsampling via bilinear wrap
    ys = (np.arange(h) * (gh / h))
    xs = (np.arange(w) * (gw / w))
    y0 = np.floor(ys).astype(int) % gh
    x0 = np.floor(xs).astype(int) % gw
    y1 = (y0 + 1) % gh
    x1 = (x0 + 1) % gw
    fy = (ys - np.floor(ys))[:, None]
    fx = (xs - np.floor(xs))[None, :]
    n00 = grid[y0[:, None], x0[None, :]]
    n10 = grid[y0[:, None], x1[None, :]]
    n01 = grid[y1[:, None], x0[None, :]]
    n11 = grid[y1[:, None], x1[None, :]]
    return (n00 * (1 - fx) + n10 * fx) * (1 - fy) + (n01 * (1 - fx) + n11 * fx) * fy


def fbm(h: int, w: int, seed: int) -> np.ndarray:
    acc = np.zeros((h, w), dtype=np.float32)
    amp = 0.5
    for i, sc in enumerate([64, 32, 16, 8, 4]):
        acc += amp * tile_noise(h, w, sc, seed + i * 31)
        amp *= 0.5
    return acc / acc.max()


def height_to_normal(height: np.ndarray, strength: float = 2.6) -> Image.Image:
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * strength
    nz = np.ones_like(height)
    inv_len = 1.0 / np.sqrt(dx * dx + dy * dy + nz * nz + 1e-8)
    nx = (-dx * inv_len) * 0.5 + 0.5
    ny = (-dy * inv_len) * 0.5 + 0.5
    nz = (nz * inv_len) * 0.5 + 0.5
    rgb = np.stack([nx, ny, nz], axis=-1)
    return Image.fromarray(np.clip(rgb * 255.0, 0, 255).astype(np.uint8), "RGB")


def make_asphalt_normal():
    s = 512
    h = fbm(s, s, 101) * 0.55 + tile_noise(s, s, 2, 102) * 0.45
    height_to_normal(h, 4.2).save(OUT_DIR / "asphalt_normal.png")


def make_concrete():
    s = 256
    base_n = fbm(s, s, 201)
    fine = tile_noise(s, s, 2, 202)
    h = base_n * 0.7 + fine * 0.3
    val = 0.76 + (h - 0.5) * 0.24
    # Panel seam grid & faint weathering drips
    rgb = np.stack([val * 1.0, val * 0.99, val * 0.96], axis=-1)
    for seam in [0, 128]:
        rgb[seam:seam + 2, :, :] *= 0.68
        rgb[:, seam:seam + 2, :] *= 0.72
        h[seam:seam + 2, :] -= 0.35
        h[:, seam:seam + 2] -= 0.35
    Image.fromarray(np.clip(rgb * 255, 0, 255).astype(np.uint8)).save(OUT_DIR / "concrete_clean.png")
    height_to_normal(h, 3.0).save(OUT_DIR / "concrete_normal.png")


def make_striped_medians():
    w, h = 256, 128
    # Black & White vertical-striped Patna Marine Drive / JP Setu Jersey barrier
    bw = np.zeros((h, w, 3), dtype=np.float32)
    n = fbm(h, w, 301)
    for x in range(w):
        stripe = ((x // 32) % 2 == 0)
        c = 0.92 if stripe else 0.14
        bw[:, x, :] = c
    # Grime gradient at road bottom
    ao = np.linspace(1.0, 0.62, h)[:, None, None]
    bw = bw * (0.88 + 0.18 * n[:, :, None]) * ao
    Image.fromarray(np.clip(bw * 255, 0, 255).astype(np.uint8)).save(OUT_DIR / "median_bw_stripe.png")

    # Black & Yellow vertical-striped Atal Path / Kadamkuan Jersey barrier
    by = np.zeros((h, w, 3), dtype=np.float32)
    for x in range(w):
        if (x // 32) % 2 == 0:
            by[:, x, :] = [0.96, 0.75, 0.08]
        else:
            by[:, x, :] = [0.13, 0.14, 0.15]
    by = by * (0.88 + 0.18 * n[:, :, None]) * ao
    Image.fromarray(np.clip(by * 255, 0, 255).astype(np.uint8)).save(OUT_DIR / "median_by_stripe.png")


def make_patna_shop_facade():
    # White/neutral plaster base so MultiMesh vertex_color tints every building authentically!
    s = 256
    n = fbm(s, s, 401)
    h = n * 0.35 + 0.5
    val = 0.86 + (n - 0.5) * 0.22
    rgb = np.stack([val, val * 0.985, val * 0.96], axis=-1)
    # Vertical rainwater streaks & heavy base grime AO
    streak = tile_noise(16, s, 2, 404)
    streak = np.repeat(streak, 16, axis=0)
    rgb *= (0.92 + 0.10 * streak[:, :, None])
    ao = np.clip(np.linspace(0.98, 0.66, s), 0.66, 1.0)[:, None, None]
    rgb *= ao

    img = Image.fromarray(np.clip(rgb * 255, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(img)
    hd = Image.fromarray(np.clip(h * 255, 0, 255).astype(np.uint8), "L")
    hdd = ImageDraw.Draw(hd)

    # 3 floor cornice slabs
    for fy in [82, 166, 248]:
        d.rectangle([0, fy, s, fy + 6], fill=(168, 164, 158))
        d.rectangle([0, fy + 6, s, fy + 10], fill=(115, 112, 108))
        hdd.rectangle([0, fy, s, fy + 6], fill=225)

    # Recessed barred windows with sky-reflecting tinted glass on upper 2 floors
    rng = np.random.default_rng(405)
    for fy in [22, 104]:
        for fx in [20, 96, 174]:
            # Chhajja overhang shadow
            d.rectangle([fx - 6, fy - 6, fx + 58, fy], fill=(195, 192, 185))
            d.rectangle([fx - 4, fy, fx + 56, fy + 4], fill=(95, 92, 88))
            hdd.rectangle([fx - 6, fy - 6, fx + 58, fy], fill=240)
            # Window recess & glass
            is_lit = rng.random() < 0.22
            glass = (232, 200, 130) if is_lit else (52, 74, 98)
            d.rectangle([fx, fy + 4, fx + 52, fy + 44], fill=(38, 42, 48))
            d.rectangle([fx + 4, fy + 8, fx + 48, fy + 40], fill=glass)
            # Subtle sky reflection diagonal streak
            if not is_lit:
                d.line([fx + 8, fy + 38, fx + 34, fy + 10], fill=(112, 148, 182), width=3)
            # Bars
            for bx in range(fx + 14, fx + 48, 11):
                d.line([bx, fy + 6, bx, fy + 42], fill=(42, 44, 48), width=2)
            hdd.rectangle([fx, fy + 4, fx + 52, fy + 44], fill=48)

    # Ground-floor plaster bays with pillar trim
    for px in [0, 82, 168, 250]:
        d.rectangle([px, 176, px + 8, s], fill=(148, 142, 134))
        hdd.rectangle([px, 176, px + 8, s], fill=200)

    img.save(OUT_DIR / "facade_patna_shop.png")
    height_to_normal(np.array(hd, dtype=np.float32) / 255.0, 3.6).save(OUT_DIR / "facade_patna_shop_normal.png")


def make_apartment_facade():
    s = 256
    n = fbm(s, s, 501)
    h = np.full((s, s), 0.55, dtype=np.float32) + (n - 0.5) * 0.16
    val = 0.88 + (n - 0.5) * 0.18
    rgb = np.stack([val, val * 0.99, val * 0.97], axis=-1)
    img = Image.fromarray(np.clip(rgb * 255, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(img)
    hd = Image.fromarray(np.clip(h * 255, 0, 255).astype(np.uint8), "L")
    hdd = ImageDraw.Draw(hd)

    rng = np.random.default_rng(502)
    for row in range(4):
        ry = row * 64
        # Slab & balcony shadow line
        d.rectangle([0, ry + 56, s, ry + 64], fill=(176, 174, 168))
        d.rectangle([0, ry, s, ry + 5], fill=(120, 118, 114))
        hdd.rectangle([0, ry + 56, s, ry + 64], fill=230)
        for col in range(3):
            cx = col * 84 + 10
            # Balcony recess
            d.rectangle([cx, ry + 12, cx + 66, ry + 55], fill=(78, 82, 88))
            lit = rng.random() < 0.25
            pane = (242, 208, 138) if lit else (46, 72, 102)
            d.rectangle([cx + 8, ry + 18, cx + 58, ry + 48], fill=pane)
            if not lit:
                d.line([cx + 12, ry + 46, cx + 38, ry + 20], fill=(120, 158, 194), width=3)
            # Balcony railing
            d.rectangle([cx, ry + 40, cx + 66, ry + 43], fill=(210, 208, 202))
            for rx in range(cx + 6, cx + 64, 10):
                d.line([rx, ry + 42, rx, ry + 55], fill=(180, 180, 178), width=2)
            hdd.rectangle([cx, ry + 12, cx + 66, ry + 40], fill=42)
            hdd.rectangle([cx, ry + 40, cx + 66, ry + 55], fill=215)
            # Occasional AC box
            if rng.random() < 0.38:
                d.rectangle([cx + 52, ry + 22, cx + 66, ry + 34], fill=(225, 226, 224))
                d.ellipse([cx + 54, ry + 24, cx + 62, ry + 32], fill=(60, 62, 66))

    img.save(OUT_DIR / "facade_apartment.png")
    height_to_normal(np.array(hd, dtype=np.float32) / 255.0, 3.8).save(OUT_DIR / "facade_apartment_normal.png")


def make_shutter():
    s = 128
    y = np.arange(s)[:, None]
    ribs = np.sin(y * (np.pi * 2.0 / 8.0)) * 0.5 + 0.5
    n = fbm(s, s, 601)
    val = (0.30 + ribs * 0.24) * (0.85 + 0.25 * n)
    ao = np.linspace(0.72, 1.0, s)[:, None]
    val *= ao
    rgb = np.stack([val * 0.88, val * 0.96, val * 1.12], axis=-1)
    # Bottom steel lock bar
    rgb[-8:, :, :] *= 0.55
    Image.fromarray(np.clip(rgb * 255, 0, 255).astype(np.uint8)).save(OUT_DIR / "shutter_corrugated.png")
    height_to_normal(np.repeat(ribs, s, axis=1), 4.5).save(OUT_DIR / "shutter_normal.png")


def make_grass():
    s = 256
    n1 = fbm(s, s, 701)
    n2 = tile_noise(s, s, 4, 702)
    h = n1 * 0.55 + n2 * 0.45
    # Mottled emerald / olive / warm dry grass patches
    r = 0.16 + n1 * 0.16 + n2 * 0.06
    g = 0.34 + n1 * 0.24 + n2 * 0.08
    b = 0.12 + n1 * 0.09
    rgb = np.stack([r, g, b], axis=-1)
    Image.fromarray(np.clip(rgb * 255, 0, 255).astype(np.uint8)).save(OUT_DIR / "grass_mottled.png")
    height_to_normal(h, 3.2).save(OUT_DIR / "grass_normal.png")


def make_sand():
    s = 256
    n = fbm(s, s, 801)
    y = np.arange(s)[:, None]
    x = np.arange(s)[None, :]
    ripples = np.sin((y * 0.18 + n * 2.4) * np.pi) * 0.5 + 0.5
    h = ripples * 0.65 + n * 0.35
    r = 0.72 + (h - 0.5) * 0.20
    g = 0.62 + (h - 0.5) * 0.18
    b = 0.44 + (h - 0.5) * 0.14
    Image.fromarray(np.clip(np.stack([r, g, b], axis=-1) * 255, 0, 255).astype(np.uint8)).save(OUT_DIR / "sand_diara.png")
    height_to_normal(h, 3.5).save(OUT_DIR / "sand_normal.png")


def make_water_normal():
    s = 256
    n1 = fbm(s, s, 901)
    n2 = fbm(s, s, 902)
    y = np.arange(s)[:, None]
    x = np.arange(s)[None, :]
    waves = np.sin(y * 0.22 + x * 0.06 + n1 * 3.0) * 0.4 + np.sin(y * 0.41 - x * 0.14 + n2 * 2.5) * 0.3 + n1 * 0.3
    height_to_normal(waves, 2.8).save(OUT_DIR / "water_normal.png")


def make_foliage():
    s = 128
    n1 = fbm(s, s, 1001)
    n2 = tile_noise(s, s, 4, 1002)
    h = n1 * 0.5 + n2 * 0.5
    r = 0.14 + h * 0.20
    g = 0.30 + h * 0.34
    b = 0.10 + h * 0.12
    Image.fromarray(np.clip(np.stack([r, g, b], axis=-1) * 255, 0, 255).astype(np.uint8)).save(OUT_DIR / "foliage_leaf.png")
    height_to_normal(h, 4.0).save(OUT_DIR / "foliage_normal.png")


if __name__ == "__main__":
    make_asphalt_normal()
    make_concrete()
    make_striped_medians()
    make_patna_shop_facade()
    make_apartment_facade()
    make_shutter()
    make_grass()
    make_sand()
    make_water_normal()
    make_foliage()
    files = sorted(OUT_DIR.glob("*.png"))
    total_kb = sum(f.stat().st_size for f in files) / 1024.0
    print(f"Generated {len(files)} Payback-style PBR textures in {OUT_DIR} ({total_kb:.1f} KB total)")
