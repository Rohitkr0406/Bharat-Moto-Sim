"""Stylized motorsport venue card art & restart icon generator for Bharat Moto Sim.

Uses Pillow + NumPy (supersampled 2x LANCZOS downsampling) to generate:
  - assets/textures/cards/card_daldali.png (512x256 RGB)
  - assets/textures/cards/card_city.png    (512x256 RGB)
  - assets/textures/cards/card_highway.png (512x256 RGB)
  - assets/textures/cards/card_yard.png    (512x256 RGB)
  - assets/textures/cards/card_rto.png     (512x256 RGB)
  - assets/textures/icons/restart.png      (96x96 RGBA, symmetrical centered white arrow)
"""

from __future__ import annotations

import math
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
CARDS_DIR = os.path.join(ROOT_DIR, "assets", "textures", "cards")
ICONS_DIR = os.path.join(ROOT_DIR, "assets", "textures", "icons")

W2, H2 = 1024, 512  # 2x supersample canvas
OUT_W, OUT_H = 512, 256


def _vertical_gradient(
    w: int, h: int, stops: list[tuple[float, tuple[int, int, int]]]
) -> np.ndarray:
    """Create a smooth RGB vertical gradient of shape (h, w, 3) uint8."""
    y = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]
    out = np.zeros((h, 1, 3), dtype=np.float32)
    for i in range(len(stops) - 1):
        t0, c0 = stops[i]
        t1, c1 = stops[i + 1]
        mask = (y >= t0) & (y <= t1 if i == len(stops) - 2 else y < t1)
        local = np.clip((y - t0) / max(1e-5, t1 - t0), 0.0, 1.0)
        c0_arr = np.array(c0, dtype=np.float32)[None, None, :]
        c1_arr = np.array(c1, dtype=np.float32)[None, None, :]
        seg = c0_arr * (1.0 - local[:, :, None]) + c1_arr * local[:, :, None]
        out = np.where(mask[:, :, None], seg, out)
    return np.broadcast_to(out, (h, w, 3)).astype(np.uint8)


def _add_radial_glow(
    img: Image.Image,
    cx: float,
    cy: float,
    radius: float,
    color: tuple[int, int, int],
    strength: float,
) -> Image.Image:
    """Additive-screen style soft radial glow on an RGB Pillow image."""
    arr = np.asarray(img, dtype=np.float32)
    h, w, _ = arr.shape
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    d2 = ((xx - cx) ** 2 + (yy - cy) ** 2) / (radius * radius)
    glow = np.exp(-d2 * 2.2) * strength
    col = np.array(color, dtype=np.float32)[None, None, :]
    blended = np.clip(arr + glow[:, :, None] * col, 0.0, 255.0)
    return Image.fromarray(blended.astype(np.uint8), mode="RGB")


def _apply_bottom_vignette(img: Image.Image, start_y: float = 0.46) -> Image.Image:
    """Dark gradient vignette over the bottom edge so white UI titles always pop."""
    arr = np.asarray(img, dtype=np.float32)
    h, w, _ = arr.shape
    y = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None, None]
    # Subtle side edge darkening + strong bottom gradient
    t = np.clip((y - start_y) / (1.0 - start_y), 0.0, 1.0)
    t = t * t * (3.0 - 2.0 * t)
    dark = np.array([10.0, 12.0, 16.0], dtype=np.float32)[None, None, :]
    out = arr * (1.0 - 0.88 * t) + dark * (0.88 * t)
    # Subtle top-left corner contrast & micro grain to prevent banding
    rng = np.random.default_rng(42)
    grain = rng.uniform(-1.5, 1.5, size=(h, w, 1)).astype(np.float32)
    out = np.clip(out + grain, 0.0, 255.0)
    return Image.fromarray(out.astype(np.uint8), mode="RGB")


def _draw_cone(
    draw: ImageDraw.ImageDraw,
    cx: float,
    cy: float,
    h: float,
    body_col: tuple[int, int, int],
    stripe_col: tuple[int, int, int] = (248, 250, 252),
) -> None:
    """Draw a crisp perspective traffic cone with shadow, base, and white collar."""
    bw = h * 0.56
    tw = h * 0.14
    # Soft contact shadow
    draw.ellipse(
        [cx - bw * 0.9, cy - h * 0.10, cx + bw * 0.9, cy + h * 0.16],
        fill=(14, 16, 20),
    )
    # Base plate
    draw.polygon(
        [
            (cx - bw * 0.72, cy + h * 0.04),
            (cx + bw * 0.72, cy + h * 0.04),
            (cx + bw * 0.58, cy - h * 0.12),
            (cx - bw * 0.58, cy - h * 0.12),
        ],
        fill=body_col,
    )
    # Cone body
    draw.polygon(
        [
            (cx - bw * 0.45, cy - h * 0.08),
            (cx + bw * 0.45, cy - h * 0.08),
            (cx + tw * 0.5, cy - h),
            (cx - tw * 0.5, cy - h),
        ],
        fill=body_col,
    )
    # Reflective white band
    y_bot = cy - h * 0.42
    y_top = cy - h * 0.66
    w_bot = bw * 0.45 * 0.62 + tw * 0.5 * 0.38
    w_top = bw * 0.45 * 0.34 + tw * 0.5 * 0.66
    draw.polygon(
        [
            (cx - w_bot, y_bot),
            (cx + w_bot, y_bot),
            (cx + w_top, y_top),
            (cx - w_top, y_top),
        ],
        fill=stripe_col,
    )


def _finalize(img2x: Image.Image, out_path: str) -> None:
    small = img2x.resize((OUT_W, OUT_H), Image.Resampling.LANCZOS)
    final = _apply_bottom_vignette(small)
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    final.save(out_path, format="PNG", optimize=True)


def make_card_daldali(out_path: str) -> None:
    """Warm golden-hour narrow Indian bazaar street silhouette."""
    sky = _vertical_gradient(
        W2,
        H2,
        [
            (0.0, (48, 22, 18)),
            (0.26, (145, 58, 22)),
            (0.46, (238, 142, 32)),
            (0.58, (253, 214, 118)),
            (1.0, (34, 28, 26)),
        ],
    )
    img = Image.fromarray(sky, mode="RGB")
    img = _add_radial_glow(img, W2 * 0.50, H2 * 0.48, 250.0, (255, 225, 130), 0.55)
    draw = ImageDraw.Draw(img)

    # Perspective bazaar lane floor
    draw.polygon(
        [(130, H2), (W2 - 130, H2), (W2 * 0.54, 260), (W2 * 0.46, 260)],
        fill=(34, 30, 32),
    )
    # Warm golden sunset reflection down the middle of the lane
    draw.polygon(
        [(390, H2), (W2 - 390, H2), (W2 * 0.515, 265), (W2 * 0.485, 265)],
        fill=(82, 56, 36),
    )
    # Dusty kerb edges
    draw.polygon([(115, H2), (210, H2), (470, 260), (455, 260)], fill=(68, 52, 38))
    draw.polygon([(W2 - 115, H2), (W2 - 210, H2), (W2 - 470, 260), (W2 - 455, 260)], fill=(68, 52, 38))

    # Distant recessed shopfront silhouettes at end of gali
    draw.rectangle([420, 120, 604, 265], fill=(42, 26, 22))
    draw.rectangle([455, 70, 560, 265], fill=(56, 34, 26))

    # Left converging brick shopfront block + terraces
    draw.polygon([(0, 0), (430, 95), (430, 275), (0, H2)], fill=(26, 18, 19))
    # Right converging shopfront block
    draw.polygon([(W2, 0), (W2 - 430, 105), (W2 - 430, 275), (W2, H2)], fill=(24, 17, 18))

    # Warm lit shop doorways & bazaar windows (left & right)
    left_bays = [
        (40, 240, 155, 420),
        (190, 235, 275, 365),
        (305, 232, 365, 325),
        (380, 230, 418, 292),
    ]
    for x0, y0, x1, y1 in left_bays:
        draw.rectangle([x0, y0, x1, y1], fill=(235, 148, 42))
        # Corrugated awning silhouette above bay
        draw.polygon(
            [(x0 - 12, y0), (x1 + 10, y0), (x1 + 28, y0 + 26), (x0 + 8, y0 + 26)],
            fill=(16, 12, 14),
        )
    right_bays = [
        (W2 - 165, 238, W2 - 45, 418),
        (W2 - 280, 234, W2 - 195, 362),
        (W2 - 368, 231, W2 - 308, 322),
        (W2 - 420, 229, W2 - 382, 290),
    ]
    for x0, y0, x1, y1 in right_bays:
        draw.rectangle([x0, y0, x1, y1], fill=(242, 158, 48))
        draw.polygon(
            [(x0 - 10, y0), (x1 + 12, y0), (x1 - 8, y0 + 26), (x0 - 28, y0 + 26)],
            fill=(15, 11, 13),
        )

    # Upper shuttered balconies / windows
    for wx0, wy0, wx1, wy1 in [(60, 75, 135, 165), (210, 108, 265, 178), (W2 - 140, 82, W2 - 65, 168), (W2 - 265, 112, W2 - 210, 180)]:
        draw.rectangle([wx0, wy0, wx1, wy1], fill=(185, 112, 38))

    # Utility poles on left & right + sagging overhead cables
    draw.rectangle([168, 20, 182, 470], fill=(16, 13, 15))
    draw.rectangle([W2 - 184, 30, W2 - 170, 465], fill=(16, 13, 15))
    for sag_y, thick in [(70, 4), (105, 3), (145, 3), (185, 2)]:
        pts = []
        for s in range(25):
            t = s / 24.0
            px = 175 + t * (W2 - 350)
            py = sag_y + math.sin(t * math.pi) * 44.0
            pts.append((px, py))
        draw.line(pts, fill=(18, 14, 16), width=thick)

    # Hanging warm market lantern bulbs along a cross-street festoon
    festoon_pts = []
    for s in range(13):
        t = s / 12.0
        px = 210 + t * (W2 - 420)
        py = 192 + math.sin(t * math.pi) * 32.0
        festoon_pts.append((px, py))
    draw.line(festoon_pts, fill=(18, 14, 16), width=3)
    for idx, (lx, ly) in enumerate(festoon_pts[1:-1]):
        col = (255, 224, 120) if idx % 2 == 0 else (255, 160, 48)
        draw.ellipse([lx - 6, ly + 2, lx + 6, ly + 16], fill=col)

    _finalize(img, out_path)


def make_card_city(out_path: str) -> None:
    """Urban Indian arterial flyover & overpass, crisp amber/green signal lights, slate sky."""
    sky = _vertical_gradient(
        W2,
        H2,
        [
            (0.0, (13, 20, 34)),
            (0.32, (26, 38, 60)),
            (0.55, (52, 70, 96)),
            (0.62, (74, 88, 108)),
            (1.0, (20, 24, 30)),
        ],
    )
    img = Image.fromarray(sky, mode="RGB")
    img = _add_radial_glow(img, W2 * 0.45, H2 * 0.52, 260.0, (90, 125, 175), 0.30)
    draw = ImageDraw.Draw(img)

    # Urban skyline silhouettes
    buildings = [
        (0, 110, 95, 280),
        (85, 70, 175, 280),
        (165, 130, 255, 280),
        (248, 95, 330, 280),
        (325, 145, 420, 280),
        (590, 120, 685, 280),
        (675, 65, 775, 280),
        (765, 110, 860, 280),
        (850, 85, 955, 280),
        (945, 130, W2, 280),
    ]
    for x0, y0, x1, y1 in buildings:
        draw.rectangle([x0, y0, x1, y1], fill=(18, 25, 38))
        # Subtle warm/cool window flecks
        for wy in range(y0 + 16, y1 - 36, 18):
            for wx in range(x0 + 12, x1 - 16, 18):
                if ((wx * 13 + wy * 7) % 5) == 0:
                    wcol = (245, 190, 90) if (wx + wy) % 2 == 0 else (140, 185, 225)
                    draw.rectangle([wx, wy, wx + 6, wy + 8], fill=wcol)

    # Sweeping Elevated Flyover / Overpass across mid-sky
    fly_pts = []
    for i in range(25):
        t = i / 24.0
        fx = t * W2
        fy = 188 - math.sin(t * math.pi) * 26.0
        fly_pts.append((fx, fy))
    poly_fly = [(0, 196)] + [(x, y - 16) for x, y in fly_pts] + [(W2, 196)] + [(x, y + 20) for x, y in reversed(fly_pts)]
    draw.polygon(poly_fly, fill=(28, 34, 46))
    # Flyover parapet highlight
    draw.line([(x, y - 16) for x, y in fly_pts], fill=(92, 108, 130), width=4)
    # Concrete flyover support piers
    for px in (150, 390, 635, 875):
        draw.rectangle([px - 14, 178, px + 14, 290], fill=(22, 27, 36))
    # Tiny distant headlights / taillights on flyover
    for lx, col in [(220, (255, 235, 170)), (310, (255, 235, 170)), (560, (240, 70, 60)), (780, (240, 70, 60))]:
        draw.ellipse([lx - 7, 152, lx + 7, 160], fill=col)

    # Urban Arterial asphalt road perspective
    draw.polygon(
        [(0, H2), (W2, H2), (W2 * 0.56, 268), (W2 * 0.44, 268)],
        fill=(32, 36, 44),
    )
    # Sidewalks & yellow-black curbs
    draw.polygon([(0, H2), (110, H2), (455, 268), (435, 268)], fill=(54, 58, 66))
    draw.polygon([(W2, H2), (W2 - 110, H2), (W2 - 455, 268), (W2 - 435, 268)], fill=(54, 58, 66))

    # Crisp white dashed center lane markings
    for seg in range(5):
        t0 = 0.08 + seg * 0.18
        t1 = t0 + 0.10
        y0 = 268 + t0 * (H2 - 268)
        y1 = 268 + t1 * (H2 - 268)
        w0 = 2.0 + t0 * 8.0
        w1 = 2.0 + t1 * 8.0
        draw.polygon(
            [(512 - w0, y0), (512 + w0, y0), (512 + w1, y1), (512 - w1, y1)],
            fill=(228, 234, 242),
        )

    # Prominent Urban Traffic Signal Cantilever & Pole on right side
    draw.rectangle([742, 92, 760, 445], fill=(18, 21, 26))
    draw.polygon([(530, 102), (760, 92), (760, 114), (530, 118)], fill=(20, 24, 30))
    # Signal housing box (vertical on pole + horizontal cantilever head)
    draw.rounded_rectangle([618, 84, 706, 128], radius=8, fill=(14, 16, 20), outline=(70, 80, 94), width=2)
    # Red (off/dim), Amber (bright), Green (bright) crisp traffic lights
    draw.ellipse([627, 94, 649, 116], fill=(95, 28, 28))
    draw.ellipse([653, 94, 675, 116], fill=(250, 178, 28))
    draw.ellipse([679, 94, 701, 116], fill=(34, 224, 112))

    # Pole-mounted secondary signal head
    draw.rounded_rectangle([728, 152, 774, 248], radius=8, fill=(14, 16, 20), outline=(70, 80, 94), width=2)
    draw.ellipse([738, 162, 764, 188], fill=(95, 28, 28))
    draw.ellipse([738, 191, 764, 217], fill=(250, 178, 28))
    draw.ellipse([738, 220, 764, 246], fill=(34, 224, 112))

    # Soft signal blooms
    img = _add_radial_glow(img, 664, 105, 42.0, (255, 178, 30), 0.55)
    img = _add_radial_glow(img, 690, 105, 44.0, (34, 235, 120), 0.60)
    img = _add_radial_glow(img, 751, 233, 46.0, (34, 235, 120), 0.50)

    _finalize(img, out_path)


def make_card_highway(out_path: str) -> None:
    """Open multi-lane expressway vanishing perspective, concrete dividers, sunset, gantry."""
    sky = _vertical_gradient(
        W2,
        H2,
        [
            (0.0, (26, 24, 58)),
            (0.24, (98, 42, 68)),
            (0.42, (224, 102, 34)),
            (0.51, (252, 198, 78)),
            (1.0, (28, 31, 38)),
        ],
    )
    img = Image.fromarray(sky, mode="RGB")
    img = _add_radial_glow(img, W2 * 0.50, H2 * 0.48, 220.0, (255, 215, 110), 0.65)
    draw = ImageDraw.Draw(img)

    # Low sun disc at horizon
    draw.ellipse([484, 218, 540, 274], fill=(255, 244, 195))

    # Distant low hills / treeline silhouette + dark dusk roadside terrain
    hill_pts = [(0, 258), (120, 240), (260, 250), (410, 242), (512, 252), (640, 240), (810, 248), (940, 236), (W2, 252), (W2, 265), (0, 265)]
    draw.polygon(hill_pts, fill=(38, 26, 32))
    draw.rectangle([0, 258, W2, H2], fill=(28, 24, 26))

    # Wide 4-lane expressway asphalt deck
    draw.polygon(
        [(0, H2), (W2, H2), (W2 * 0.58, 258), (W2 * 0.42, 258)],
        fill=(34, 37, 44),
    )
    # Gravel shoulders outside guardrails
    draw.polygon([(0, H2), (90, H2), (430, 258), (400, 258)], fill=(64, 56, 46))
    draw.polygon([(W2, H2), (W2 - 90, H2), (W2 - 430, 258), (W2 - 400, 258)], fill=(64, 56, 46))

    # Outer steel guardrails
    draw.line([(72, H2), (428, 258)], fill=(156, 166, 180), width=7)
    draw.line([(W2 - 72, H2), (W2 - 428, 258)], fill=(156, 166, 180), width=7)

    # White solid edge lines
    draw.polygon([(128, H2), (144, H2), (442, 258), (438, 258)], fill=(235, 240, 245))
    draw.polygon([(W2 - 128, H2), (W2 - 144, H2), (W2 - 442, 258), (W2 - 438, 258)], fill=(235, 240, 245))

    # Dashed lane dividers on left & right carriageways
    for seg in range(5):
        t0 = 0.08 + seg * 0.18
        t1 = t0 + 0.10
        y0 = 258 + t0 * (H2 - 258)
        y1 = 258 + t1 * (H2 - 258)
        # Left carriageway center
        lx0 = 476 + (292 - 476) * t0
        lx1 = 476 + (292 - 476) * t1
        # Right carriageway center
        rx0 = 548 + (732 - 548) * t0
        rx1 = 548 + (732 - 548) * t1
        w0 = 1.5 + t0 * 5.0
        w1 = 1.5 + t1 * 5.0
        draw.polygon([(lx0 - w0, y0), (lx0 + w0, y0), (lx1 + w1, y1), (lx1 - w1, y1)], fill=(230, 236, 242))
        draw.polygon([(rx0 - w0, y0), (rx0 + w0, y0), (rx1 + w1, y1), (rx1 - w1, y1)], fill=(230, 236, 242))

    # Central Concrete New Jersey Median Divider
    draw.polygon([(470, H2), (554, H2), (518, 258), (506, 258)], fill=(78, 86, 98))
    draw.polygon([(498, H2), (526, H2), (514, 258), (510, 258)], fill=(122, 132, 146))
    # Median reflector studs
    for k in range(6):
        t = 0.12 + k * 0.15
        ry = 258 + t * (H2 - 258)
        rw = 2.0 + t * 5.0
        draw.ellipse([512 - rw, ry - rw * 0.5, 512 + rw, ry + rw * 0.5], fill=(245, 175, 42))

    # Overhead NHAI Highway Gantry Silhouette in mid-distance
    draw.rectangle([282, 132, 294, 336], fill=(18, 22, 28))
    draw.rectangle([W2 - 294, 132, W2 - 282, 336], fill=(18, 22, 28))
    draw.rectangle([278, 128, W2 - 278, 142], fill=(22, 26, 34))
    # Clean green highway sign panels (no garbled text — crisp geometric route bars)
    draw.rounded_rectangle([326, 108, 474, 166], radius=4, fill=(14, 96, 54), outline=(220, 235, 225), width=2)
    draw.rounded_rectangle([548, 108, 696, 166], radius=4, fill=(14, 96, 54), outline=(220, 235, 225), width=2)
    draw.rectangle([344, 124, 415, 133], fill=(235, 242, 238))
    draw.rectangle([344, 142, 396, 150], fill=(245, 195, 45))
    draw.rectangle([566, 124, 646, 133], fill=(235, 242, 238))
    draw.rectangle([566, 142, 622, 150], fill=(245, 195, 45))

    _finalize(img, out_path)


def make_card_yard(out_path: str) -> None:
    """Asphalt training pad with crisp white/orange cones, lane chevrons, workshop backdrop."""
    sky = _vertical_gradient(
        W2,
        H2,
        [
            (0.0, (44, 68, 98)),
            (0.28, (88, 122, 154)),
            (0.47, (238, 196, 118)),
            (0.52, (250, 224, 162)),
            (1.0, (32, 36, 42)),
        ],
    )
    img = Image.fromarray(sky, mode="RGB")
    img = _add_radial_glow(img, W2 * 0.25, H2 * 0.42, 260.0, (255, 228, 165), 0.35)
    draw = ImageDraw.Draw(img)

    # Daylight-amber paddock / workshop hangar silhouettes in background
    draw.polygon([(40, 245), (40, 156), (195, 132), (350, 156), (350, 245)], fill=(38, 44, 54))
    draw.polygon([(380, 245), (380, 168), (640, 168), (640, 245)], fill=(48, 54, 64))
    draw.polygon([(665, 245), (665, 144), (830, 122), (985, 144), (985, 245)], fill=(34, 40, 48))
    # Warm lit workshop bay doors
    for bx0 in (82, 155, 228, 710, 795, 880):
        draw.rectangle([bx0, 190, bx0 + 52, 245], fill=(238, 168, 62))

    # Wide clean asphalt training pad
    draw.rectangle([0, 245, W2, H2], fill=(38, 42, 50))
    # Subtle lane surface strip
    draw.polygon([(140, H2), (W2 - 140, H2), (W2 * 0.62, 245), (W2 * 0.38, 245)], fill=(46, 51, 60))

    # Crisp chalk-white practice boundary lines
    draw.polygon([(165, H2), (185, H2), (402, 245), (394, 245)], fill=(238, 242, 248))
    draw.polygon([(W2 - 165, H2), (W2 - 185, H2), (W2 - 402, 245), (W2 - 394, 245)], fill=(238, 242, 248))

    # Crisp painted practice lane chevrons (>>> pointing forward into depth)
    for idx in range(4):
        t = 0.16 + idx * 0.21
        cy = 245 + t * (H2 - 245)
        hw = 38.0 + t * 125.0
        dy = 12.0 + t * 34.0
        thick = 6.0 + t * 14.0
        col = (245, 180, 42) if idx % 2 == 0 else (238, 242, 248)
        draw.polygon(
            [
                (512, cy - dy),
                (512 + hw, cy + dy),
                (512 + hw, cy + dy + thick),
                (512, cy - dy + thick),
                (512 - hw, cy + dy + thick),
                (512 - hw, cy + dy),
            ],
            fill=col,
        )

    # Slalom / Clutch-Alley crisp cones along left & right edges (far to near)
    for k in range(5):
        t = 0.10 + k * 0.20
        cy = 252 + t * (H2 - 260)
        dx = 125.0 + t * 235.0
        ch = 26.0 + t * 62.0
        _draw_cone(draw, 512 - dx, cy, ch, (238, 108, 28))
        _draw_cone(draw, 512 + dx, cy, ch, (238, 108, 28))

    _finalize(img, out_path)


def make_card_rto(out_path: str) -> None:
    """Official RTO concrete test pad perspective: white Figure-8 lines, cones, slope ramp."""
    sky = _vertical_gradient(
        W2,
        H2,
        [
            (0.0, (24, 50, 82)),
            (0.32, (62, 102, 146)),
            (0.49, (218, 198, 152)),
            (1.0, (44, 50, 58)),
        ],
    )
    img = Image.fromarray(sky, mode="RGB")
    draw = ImageDraw.Draw(img)

    # Official RTO Concrete Test Pad
    draw.rectangle([0, 246, W2, H2], fill=(64, 70, 80))

    # Background 12-degree Slope Ramp silhouette on right-rear
    draw.polygon([(635, 246), (860, 174), (960, 174), (960, 246)], fill=(42, 46, 54))
    draw.line([(635, 246), (860, 174), (960, 174)], fill=(242, 185, 34), width=5)

    # Background RTO ADTT Start/Finish Arch silhouette on left-rear
    draw.rectangle([118, 134, 134, 248], fill=(28, 34, 44))
    draw.rectangle([332, 134, 348, 248], fill=(28, 34, 44))
    draw.rectangle([112, 122, 354, 152], fill=(18, 56, 108))
    draw.rectangle([112, 122, 354, 130], fill=(245, 165, 28))

    # Perspective Figure-8 (infinity) double track lines on concrete pad
    # Map world-plane (x in [-1.8..1.8], z in [-1.0..1.0]) into perspective pad
    def proj(wx: float, wz: float) -> tuple[float, float]:
        depth = 0.25 + (wz + 1.0) * 0.50  # 0.25 far .. 1.25 near
        sx = 475.0 + wx * (165.0 + depth * 175.0)
        sy = 264.0 + ((wz + 1.0) * 0.5) * 208.0
        return (sx, sy)

    # Draw outer yellow loop & inner white loop of a tangent perspective Figure-8
    for loop_cx, rx, rz in [(-0.62, 0.62, 0.66), (0.62, 0.62, 0.66)]:
        for ring_w, col in [(22, (46, 52, 60)), (16, (242, 192, 34)), (8, (245, 248, 252))]:
            pts = []
            for s in range(49):
                ang = (s / 48.0) * math.tau
                pts.append(proj(loop_cx + math.cos(ang) * rx, math.sin(ang) * rz))
            draw.line(pts, fill=col, width=ring_w, joint="curve")

    # Crisp orange RTO boundary cones around the Figure-8 perimeter
    cone_coords = [
        (-1.26, -0.35),
        (-1.26, 0.45),
        (-0.55, 0.88),
        (0.0, 0.56),
        (0.55, 0.88),
        (1.26, 0.45),
        (1.26, -0.35),
        (0.55, -0.78),
        (-0.55, -0.78),
    ]
    # Sort far-to-near for proper painter's order
    cone_coords.sort(key=lambda c: c[1])
    for wx, wz in cone_coords:
        sx, sy = proj(wx, wz)
        t = (wz + 1.0) * 0.5
        _draw_cone(draw, sx, sy, 28.0 + t * 50.0, (242, 104, 24))

    _finalize(img, out_path)


def fix_restart_icon(out_path: str) -> None:
    """Generate a crisp 96x96 symmetrical white-with-alpha RGBA restart icon."""
    size = 96
    cx, cy = 48.0, 48.0
    radius = 25.0
    half_thick = 4.5
    deg_start = -42.0
    deg_end = 256.0  # 298-deg clockwise sweep from top-right through bottom/left to top

    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) + 0.5
    dx = xx - cx
    dy = yy - cy
    dist_center = np.hypot(dx, dy)

    # Signed distance to circular arc with rounded start cap
    ang = (np.degrees(np.arctan2(dy, dx)) - deg_start) % 360.0
    span = (deg_end - deg_start) % 360.0
    a0 = math.radians(deg_start)
    a1 = math.radians(deg_end)
    d_cap0 = np.hypot(dx - math.cos(a0) * radius, dy - math.sin(a0) * radius)
    d_cap1 = np.hypot(dx - math.cos(a1) * radius, dy - math.sin(a1) * radius)
    d_arc = np.where(ang <= span, np.abs(dist_center - radius), np.minimum(d_cap0, d_cap1)) - half_thick

    # Crisp symmetrical clockwise arrowhead anchored cleanly at arc end (256 deg)
    # Tangent at 256 deg points clockwise -> 256 + 90 = 346 deg (-14 deg)
    end_x = cx + math.cos(a1) * radius
    end_y = cy + math.sin(a1) * radius
    tx = math.cos(a1 + math.pi * 0.5)
    ty = math.sin(a1 + math.pi * 0.5)
    nx = math.cos(a1)
    ny = math.sin(a1)

    tip = (end_x + tx * 12.5, end_y + ty * 12.5)
    wing_out = (end_x - tx * 5.0 + nx * 11.5, end_y - ty * 5.0 + ny * 11.5)
    wing_in = (end_x - tx * 5.0 - nx * 11.5, end_y - ty * 5.0 - ny * 11.5)
    pts = [tip, wing_out, wing_in]

    # Exact polygon SDF for arrowhead triangle
    d2_tri = np.full((size, size), 1e9, dtype=np.float32)
    sign_tri = np.ones((size, size), dtype=np.float32)
    for i in range(3):
        j = (i - 1) % 3
        xi, yi = pts[i]
        xj, yj = pts[j]
        ex, ey = xj - xi, yj - yi
        wx, wy = xx - xi, yy - yi
        denom = ex * ex + ey * ey
        t = np.clip((wx * ex + wy * ey) / max(1e-6, denom), 0.0, 1.0)
        bx = wx - ex * t
        by = wy - ey * t
        d2_tri = np.minimum(d2_tri, bx * bx + by * by)
        c0 = yy >= yi
        c1 = yy < yj
        c2 = ex * wy > ey * wx
        flip = (c0 & c1 & c2) | (~c0 & ~c1 & ~c2)
        sign_tri = np.where(flip, -sign_tri, sign_tri)
    d_tri = sign_tri * np.sqrt(d2_tri) - 1.0  # slight corner rounding

    d_final = np.minimum(d_arc, d_tri)
    alpha = np.clip(0.5 - d_final / 1.25, 0.0, 1.0)

    rgba = np.zeros((size, size, 4), dtype=np.uint8)
    rgba[:, :, :3] = 255
    rgba[:, :, 3] = np.round(alpha * 255.0).astype(np.uint8)

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    Image.fromarray(rgba, mode="RGBA").save(out_path, format="PNG", optimize=True)


def main() -> None:
    os.makedirs(CARDS_DIR, exist_ok=True)
    cards = [
        ("card_daldali.png", make_card_daldali),
        ("card_city.png", make_card_city),
        ("card_highway.png", make_card_highway),
        ("card_yard.png", make_card_yard),
        ("card_rto.png", make_card_rto),
    ]
    for name, fn in cards:
        p = os.path.join(CARDS_DIR, name)
        fn(p)
        print(f"[CARD] Wrote {p} ({OUT_W}x{OUT_H} RGB, {os.path.getsize(p)} bytes)")

    restart_path = os.path.join(ICONS_DIR, "restart.png")
    fix_restart_icon(restart_path)
    print(f"[ICON] Wrote {restart_path} (96x96 RGBA, {os.path.getsize(restart_path)} bytes)")


if __name__ == "__main__":
    main()
