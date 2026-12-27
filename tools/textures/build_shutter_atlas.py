#!/usr/bin/env python3
"""Generate 8-design Patna rolling-shutter texture atlas (1024x1024, 2x4 grid of 512x256).

Uses pure Pillow (with libraqm/HarfBuzz) + stdlib so zero extra Python deps are needed.
Designs (index = row * 2 + col, 0..7):
  0 (plain): Faded slate-blue steel, light dust & edge wear
  1 (ad):    Weathered cream shutter w/ Hindi+English ad "वर्मा किराना"
  2 (plain): Sun-faded bottle-green steel w/ rusty lower slats
  3 (ad):    Classic maroon/oxblood shutter w/ Hindi+English ad "पटना मेडिकल"
  4 (plain): Heavily oxidized steel-grey w/ orange rust streaks & peeled paint
  5 (ad):    Faded mustard-yellow shutter w/ Hindi+English ad "गुप्ता मोबाइल्स"
  6 (plain): Dusty teal-blue shutter w/ rain streaks & chalk marks
  7 (ad):    Weathered rust-white shutter w/ Hindi+English ad "शर्मा हार्डवेयर"
"""

import math
import os
import random
from PIL import Image, ImageDraw, ImageFont

OUT_PATH = os.path.join(
    os.path.dirname(os.path.abspath(__file__)),
    "..", "..", "assets", "textures", "modular", "patna_shutter_atlas.png"
)

FONT_BOLD = "/usr/share/fonts/truetype/freefont/FreeSansBold.ttf"
FONT_REG = "/usr/share/fonts/truetype/freefont/FreeSans.ttf"

TILE_W = 512
TILE_H = 256
COLS = 2
ROWS = 4
ATLAS_W = TILE_W * COLS
ATLAS_H = TILE_H * ROWS


def _smooth_noise_bytes(h: int, w: int, sy: int, sx: int, seed: int) -> bytes:
    rng = random.Random(seed)
    gh = max(h // sy, 2)
    gw = max(w // sx, 2)
    grid = bytes(rng.randrange(256) for _ in range(gh * gw))
    img = Image.frombytes("L", (gw, gh), grid).resize((w, h), Image.Resampling.BICUBIC)
    return img.tobytes()


def _fbm_bytes(h: int, w: int, seed: int) -> bytearray:
    n0 = _smooth_noise_bytes(h, w, 48, 48, seed)
    n1 = _smooth_noise_bytes(h, w, 20, 20, seed + 13)
    n2 = _smooth_noise_bytes(h, w, 8, 8, seed + 29)
    n3 = _smooth_noise_bytes(h, w, 4, 4, seed + 47)
    out = bytearray(h * w)
    for i in range(h * w):
        v = int(n0[i] * 0.45 + n1[i] * 0.28 + n2[i] * 0.17 + n3[i] * 0.10)
        out[i] = 255 if v > 255 else (0 if v < 0 else v)
    return out


def _draw_ad_overlay(base_img: Image.Image, spec: dict, seed: int) -> Image.Image:
    img = base_img.copy()
    draw = ImageDraw.Draw(img)

    mx, my = 28, 26
    border_col = spec["border"]
    accent_col = spec.get("accent", border_col)
    if spec.get("band_bg"):
        draw.rectangle([mx, my, TILE_W - mx, TILE_H - my], fill=spec["band_bg"])
    draw.rectangle([mx, my, TILE_W - mx, TILE_H - my], outline=border_col, width=5)
    draw.rectangle([mx + 8, my + 8, TILE_W - mx - 8, TILE_H - my - 8], outline=accent_col, width=2)

    f_hi = ImageFont.truetype(FONT_BOLD, spec.get("hi_size", 54))
    f_en = ImageFont.truetype(FONT_BOLD, spec.get("en_size", 24))
    f_sm = ImageFont.truetype(FONT_REG, 19)

    def _center_text(y: int, text: str, font, fill, shadow=None):
        bbox = draw.textbbox((0, 0), text, font=font)
        tw = bbox[2] - bbox[0]
        x = (TILE_W - tw) // 2 - bbox[0]
        if shadow is not None:
            draw.text((x + 2, y + 2), text, font=font, fill=shadow)
        draw.text((x, y), text, font=font, fill=fill)

    _center_text(52, spec["hi"], f_hi, spec["fg"], spec.get("shadow"))
    draw.rectangle([76, 134, TILE_W - 76, 138], fill=accent_col)
    _center_text(148, spec["en"], f_en, spec["fg2"])
    _center_text(184, spec["sub"], f_sm, spec["fg3"])

    # Slight distressed paint wear so lettering blends with aged metal
    wear = _fbm_bytes(TILE_H, TILE_W, seed + 211)
    src = base_img.load()
    dst = img.load()
    for y in range(TILE_H):
        row_off = y * TILE_W
        for x in range(TILE_W):
            t = max(0.0, min(0.40, (wear[row_off + x] / 255.0 - 0.62) * 3.0))
            if t > 0.0:
                sr, sg, sb = src[x, y]
                dr, dg, db = dst[x, y]
                it = 1.0 - t
                dst[x, y] = (int(dr * it + sr * t), int(dg * it + sg * t), int(db * it + sb * t))
    return img


def _make_tile(idx: int, cfg: dict) -> Image.Image:
    seed = 7100 + idx * 97
    rng = random.Random(seed)
    br, bg, bb = cfg["base"]
    h, w = TILE_H, TILE_W

    fade_n = _fbm_bytes(h, w, seed)
    sun_n = _smooth_noise_bytes(h, w, 64, 64, seed + 5)
    fade_amt = cfg.get("fade", 0.14)

    img = Image.new("RGB", (w, h))
    px = img.load()
    for y in range(h):
        yy = y / float(h - 1)
        sun_env = max(0.0, (1.0 - yy) * 0.8) * fade_amt
        row_off = y * w
        for x in range(w):
            i = row_off + x
            fm = 0.86 + 0.24 * (fade_n[i] / 255.0)
            st = sun_env * (sun_n[i] / 255.0)
            ist = 1.0 - st
            r = (br * fm) * ist + 209.0 * st
            g = (bg * fm) * ist + 204.0 * st
            b = (bb * fm) * ist + 194.0 * st
            px[x, y] = (int(max(0, min(255, r))), int(max(0, min(255, g))), int(max(0, min(255, b))))

    if "ad" in cfg:
        img = _draw_ad_overlay(img, cfg["ad"], seed)

    if cfg.get("chalk_marks"):
        overlay = img.copy()
        d = ImageDraw.Draw(overlay)
        for _ in range(3):
            x0 = rng.randint(50, w - 120)
            y0 = rng.randint(45, h - 80)
            d.line([(x0, y0), (x0 + rng.randint(40, 120), y0 + rng.randint(-25, 35))], fill=(210, 212, 204), width=2)
        d.rectangle([18, 18, w - 18, h - 18], outline=(196, 198, 190), width=2)
        img = Image.blend(img, overlay, 0.45)

    drip_n = _smooth_noise_bytes(h, w, 128, 10, seed + 31)
    rust_blob = _fbm_bytes(h, w, seed + 71)
    rust_vert = _smooth_noise_bytes(h, w, 96, 16, seed + 89)
    rust_hue = _smooth_noise_bytes(h, w, 12, 12, seed + 101)
    peel_n = _fbm_bytes(h, w, seed + 131) if cfg.get("peel", 0.0) > 0.0 else None
    dust_n = _fbm_bytes(h, w, seed + 173)

    drip_amt = cfg.get("drip", 0.28)
    rust_amt = cfg.get("rust", 0.35)
    peel_amt = cfg.get("peel", 0.0)
    num_slats = 16.0

    px = img.load()
    for y in range(h):
        yy = y / float(h - 1)
        drip_env = ((1.0 - yy) ** 1.5) * drip_amt
        bot_bias = max(0.0, min(1.0, (yy - 0.55) * 2.4)) * 0.38
        rust_thresh = 1.02 - rust_amt * 0.62
        top_ao = 0.55 + 0.45 * min(1.0, yy / 0.08)

        slat_frac = (yy * num_slats) % 1.0
        rib_shade = (
            0.78
            + 0.26 * math.sin(slat_frac * math.pi)
            - 0.28 * math.exp(-((slat_frac - 0.94) / 0.06) ** 2)
            - 0.16 * math.exp(-((slat_frac - 0.04) / 0.05) ** 2)
        )
        crevice = math.exp(-((slat_frac - 0.92) / 0.09) ** 2) * 0.32
        is_lock_bar = 0.905 < yy < 0.955
        row_off = y * w

        for x in range(w):
            i = row_off + x
            r, g, b = px[x, y]

            # Rain drips
            dt = max(0.0, min(1.0, (drip_n[i] / 255.0 - 0.56) * 2.8)) * drip_env
            if dt > 0.0:
                idt = 1.0 - dt
                r = r * idt + 41.0 * dt
                g = g * idt + 36.0 * dt
                b = b * idt + 31.0 * dt

            # Rust patches & vertical oxidation
            rv = (rust_blob[i] * 0.65 + rust_vert[i] * 0.35) / 255.0 + bot_bias
            rt = max(0.0, min(1.0, (rv - rust_thresh) * 3.8)) * 0.85
            if rt > 0.0:
                rh = rust_hue[i] / 255.0
                rr = 107.0 + 51.0 * rh
                rg = 46.0 + 28.0 * rh
                rb = 23.0 + 8.0 * rh
                irt = 1.0 - rt
                r = r * irt + rr * rt
                g = g * irt + rg * rt
                b = b * irt + rb * rt

            # Peeled paint showing bare grey steel
            if peel_n is not None:
                pt = max(0.0, min(1.0, (peel_n[i] / 255.0 - (0.76 - peel_amt * 0.16)) * 8.0)) * 0.72
                if pt > 0.0:
                    ipt = 1.0 - pt
                    r = r * ipt + 92.0 * pt
                    g = g * ipt + 94.0 * pt
                    b = b * ipt + 100.0 * pt

            # Corrugated horizontal ribs + crevice dirt
            r *= rib_shade
            g *= rib_shade
            b *= rib_shade
            if crevice > 0.01:
                icr = 1.0 - crevice
                r = r * icr + 36.0 * crevice
                g = g * icr + 31.0 * crevice
                b = b * icr + 26.0 * crevice

            # Side rail AO
            xx = x / float(w - 1)
            edge_ao = 0.58 + 0.42 * min(1.0, min(xx, 1.0 - xx) / 0.045)
            ao = edge_ao * top_ao
            r *= ao
            g *= ao
            b *= ao

            # Bottom iron lock bar
            if is_lock_bar:
                r = r * 0.25 + 41.0 * 0.75
                g = g * 0.25 + 41.0 * 0.75
                b = b * 0.25 + 46.0 * 0.75

            # Road dust splash at bottom
            dst_m = max(0.0, min(1.0, (yy - 0.72 + (dust_n[i] / 255.0 - 0.5) * 0.16) * 3.2)) * 0.52
            if dst_m > 0.0:
                idst = 1.0 - dst_m
                r = r * idst + 133.0 * dst_m
                g = g * idst + 112.0 * dst_m
                b = b * idst + 87.0 * dst_m

            px[x, y] = (int(max(0, min(255, r))), int(max(0, min(255, g))), int(max(0, min(255, b))))

    return img


def main():
    configs = [
        {"base": (94, 114, 134), "rust": 0.34, "fade": 0.18, "drip": 0.25},
        {
            "base": (212, 200, 174), "rust": 0.26, "fade": 0.10, "drip": 0.22,
            "ad": {
                "hi": "वर्मा किराना", "en": "GENERAL STORE", "sub": "ATTA • DAL • COLD DRINKS",
                "border": (156, 36, 32), "accent": (28, 62, 128),
                "fg": (156, 28, 24), "fg2": (24, 52, 116), "fg3": (68, 52, 36),
                "shadow": (228, 218, 198),
            },
        },
        {"base": (66, 108, 86), "rust": 0.48, "fade": 0.20, "drip": 0.30, "peel": 0.25},
        {
            "base": (118, 38, 38), "rust": 0.28, "fade": 0.12, "drip": 0.24,
            "ad": {
                "hi": "पटना मेडिकल", "en": "CHEMIST & SURGICAL", "sub": "24 HR • दवा दुकान",
                "border": (236, 216, 162), "accent": (226, 184, 72),
                "fg": (246, 238, 212), "fg2": (242, 206, 88), "fg3": (232, 224, 206),
                "shadow": (52, 14, 14),
            },
        },
        {"base": (108, 110, 112), "rust": 0.86, "fade": 0.14, "drip": 0.40, "peel": 0.65},
        {
            "base": (212, 168, 58), "rust": 0.32, "fade": 0.12, "drip": 0.25,
            "ad": {
                "hi": "गुप्ता मोबाइल्स", "en": "MOBILE & RECHARGE", "sub": "SIM • REPAIR • ACCESSORIES",
                "border": (26, 42, 92), "accent": (162, 34, 28),
                "fg": (22, 36, 86), "fg2": (152, 28, 24), "fg3": (48, 38, 22),
                "shadow": (234, 204, 112),
            },
        },
        {"base": (72, 122, 128), "rust": 0.42, "fade": 0.22, "drip": 0.32, "chalk_marks": True},
        {
            "base": (196, 186, 168), "rust": 0.56, "fade": 0.16, "drip": 0.34, "peel": 0.32,
            "ad": {
                "hi": "शर्मा हार्डवेयर", "en": "PAINTS • PIPES • TOOLS", "sub": "दलदली रोड • पटना",
                "border": (44, 40, 36), "accent": (168, 86, 28), "band_bg": (212, 202, 184),
                "fg": (32, 30, 28), "fg2": (154, 62, 20), "fg3": (62, 54, 46),
                "shadow": (224, 214, 196),
            },
        },
    ]

    atlas = Image.new("RGB", (ATLAS_W, ATLAS_H))
    for i, cfg in enumerate(configs):
        tile = _make_tile(i, cfg)
        cx = (i % COLS) * TILE_W
        cy = (i // COLS) * TILE_H
        atlas.paste(tile, (cx, cy))

    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    atlas.save(OUT_PATH, optimize=True)
    print(f"Saved {OUT_PATH} ({atlas.width}x{atlas.height}, {len(configs)} designs)")


if __name__ == "__main__":
    main()
