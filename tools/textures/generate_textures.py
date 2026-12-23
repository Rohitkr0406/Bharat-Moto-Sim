"""Pure-Python stdlib procedural PNG texture generator for Bharat Moto Sim.

Generates mobile-ready 512x512 / 256x256 PNGs in assets/textures/ using only
Python's standard library (zlib + struct, zero external dependencies):
  - asphalt_road.png (512x512, seamless tileable Indian asphalt)
  - gali_cobble_dust.png (512x512, seamless tileable Patna gali cobble & dust)
  - cluster_dial.png (512x512, speedometer / RPM / gear dial graphic)
  - rto_figure8_sign.png (256x256, Indian RTO ADTT Figure-8 test signboard)
  - highway_nh_sign.png (256x256, IRC/NHAI National Highway directional sign)
"""

from __future__ import annotations

import math
import os
import random
import struct
import zlib

OUT_DIR = os.path.abspath(
    os.path.join(os.path.dirname(__file__), "..", "..", "assets", "textures")
)


def _clamp_u8(v: float) -> int:
    if v <= 0.0:
        return 0
    if v >= 255.0:
        return 255
    return int(v + 0.5)


def _lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def _smoothstep(t: float) -> float:
    if t <= 0.0:
        return 0.0
    if t >= 1.0:
        return 1.0
    return t * t * (3.0 - 2.0 * t)


def _hash2(ix: int, iy: int, seed: int) -> float:
    """Deterministic integer lattice hash in [0.0, 1.0)."""
    n = (ix * 374761393 + iy * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    n ^= n >> 16
    return (n & 0xFFFFFF) / float(0x1000000)


def _periodic_value_noise(
    u: float, v: float, period_x: int, period_y: int, seed: int
) -> float:
    """Tileable 2D value noise over [0, 1) x [0, 1) with integer grid periods."""
    gx = (u % 1.0) * period_x
    gy = (v % 1.0) * period_y
    x0 = int(math.floor(gx)) % period_x
    y0 = int(math.floor(gy)) % period_y
    x1 = (x0 + 1) % period_x
    y1 = (y0 + 1) % period_y
    fx = _smoothstep(gx - math.floor(gx))
    fy = _smoothstep(gy - math.floor(gy))

    v00 = _hash2(x0, y0, seed)
    v10 = _hash2(x1, y0, seed)
    v01 = _hash2(x0, y1, seed)
    v11 = _hash2(x1, y1, seed)
    return _lerp(_lerp(v00, v10, fx), _lerp(v01, v11, fx), fy)


def _periodic_fbm(
    u: float, v: float, base_period: int, octaves: int, seed: int
) -> float:
    total = 0.0
    amp = 0.5
    norm = 0.0
    period = base_period
    for i in range(octaves):
        total += amp * _periodic_value_noise(u, v, period, period, seed + i * 97)
        norm += amp
        amp *= 0.5
        period *= 2
    return total / norm if norm > 0.0 else 0.0


def write_png(
    path: str, width: int, height: int, pixels: bytearray, channels: int = 3
) -> None:
    """Write an 8-bit RGB (channels=3) or RGBA (channels=4) PNG via zlib + struct."""
    if channels not in (3, 4):
        raise ValueError("channels must be 3 (RGB) or 4 (RGBA)")
    expected_len = width * height * channels
    if len(pixels) != expected_len:
        raise ValueError(f"Expected {expected_len} bytes, got {len(pixels)}")

    color_type = 2 if channels == 3 else 6
    stride = width * channels
    raw = bytearray((stride + 1) * height)
    mv_src = memoryview(pixels)
    mv_dst = memoryview(raw)
    for y in range(height):
        dst_off = y * (stride + 1)
        mv_dst[dst_off] = 0  # Filter type 0 (None)
        src_off = y * stride
        mv_dst[dst_off + 1 : dst_off + 1 + stride] = mv_src[
            src_off : src_off + stride
        ]

    compressed = zlib.compress(bytes(raw), level=9)

    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag)
        crc = zlib.crc32(data, crc) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", width, height, 8, color_type, 0, 0, 0)
    png_bytes = (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", ihdr)
        + chunk(b"IDAT", compressed)
        + chunk(b"IEND", b"")
    )
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(png_bytes)


# Minimal crisp 5x7 bitmap font for dial & sign graphics
_FONT_5X7: dict[str, tuple[str, ...]] = {
    " ": ("00000", "00000", "00000", "00000", "00000", "00000", "00000"),
    "-": ("00000", "00000", "00000", "11111", "00000", "00000", "00000"),
    ".": ("00000", "00000", "00000", "00000", "00000", "01100", "01100"),
    "/": ("00001", "00010", "00010", "00100", "01000", "01000", "10000"),
    ":": ("00000", "01100", "01100", "00000", "01100", "01100", "00000"),
    "0": ("01110", "10001", "10011", "10101", "11001", "10001", "01110"),
    "1": ("00100", "01100", "00100", "00100", "00100", "00100", "01110"),
    "2": ("01110", "10001", "00001", "00110", "01000", "10000", "11111"),
    "3": ("11110", "00001", "00001", "01110", "00001", "00001", "11110"),
    "4": ("00010", "00110", "01010", "10010", "11111", "00010", "00010"),
    "5": ("11111", "10000", "11110", "00001", "00001", "10001", "01110"),
    "6": ("01110", "10000", "10000", "11110", "10001", "10001", "01110"),
    "7": ("11111", "00001", "00010", "00100", "01000", "01000", "01000"),
    "8": ("01110", "10001", "10001", "01110", "10001", "10001", "01110"),
    "9": ("01110", "10001", "10001", "01111", "00001", "00001", "01110"),
    "A": ("01110", "10001", "10001", "11111", "10001", "10001", "10001"),
    "B": ("11110", "10001", "10001", "11110", "10001", "10001", "11110"),
    "C": ("01110", "10001", "10000", "10000", "10000", "10001", "01110"),
    "D": ("11100", "10010", "10001", "10001", "10001", "10010", "11100"),
    "E": ("11111", "10000", "10000", "11110", "10000", "10000", "11111"),
    "F": ("11111", "10000", "10000", "11110", "10000", "10000", "10000"),
    "G": ("01110", "10001", "10000", "10111", "10001", "10001", "01110"),
    "H": ("10001", "10001", "10001", "11111", "10001", "10001", "10001"),
    "I": ("01110", "00100", "00100", "00100", "00100", "00100", "01110"),
    "K": ("10001", "10010", "10100", "11000", "10100", "10010", "10001"),
    "L": ("10000", "10000", "10000", "10000", "10000", "10000", "11111"),
    "M": ("10001", "11011", "10101", "10101", "10001", "10001", "10001"),
    "N": ("10001", "11001", "10101", "10011", "10001", "10001", "10001"),
    "O": ("01110", "10001", "10001", "10001", "10001", "10001", "01110"),
    "P": ("11110", "10001", "10001", "11110", "10000", "10000", "10000"),
    "R": ("11110", "10001", "10001", "11110", "10100", "10010", "10001"),
    "S": ("01111", "10000", "10000", "01110", "00001", "00001", "11110"),
    "T": ("11111", "00100", "00100", "00100", "00100", "00100", "00100"),
    "U": ("10001", "10001", "10001", "10001", "10001", "10001", "01110"),
    "V": ("10001", "10001", "10001", "10001", "10001", "01010", "00100"),
    "W": ("10001", "10001", "10001", "10101", "10101", "11011", "10001"),
    "X": ("10001", "10001", "01010", "00100", "01010", "10001", "10001"),
    "Y": ("10001", "10001", "01010", "00100", "00100", "00100", "00100"),
}


class Canvas:
    """Simple anti-aliased RGB raster canvas."""

    def __init__(self, width: int, height: int, bg: tuple[int, int, int] = (0, 0, 0)):
        self.w = width
        self.h = height
        self.buf = bytearray(width * height * 3)
        self.fill(bg)

    def fill(self, color: tuple[int, int, int]) -> None:
        r, g, b = color
        row = bytes((r, g, b)) * self.w
        stride = self.w * 3
        for y in range(self.h):
            off = y * stride
            self.buf[off : off + stride] = row

    def blend_pixel(self, x: int, y: int, color: tuple[int, int, int], alpha: float) -> None:
        if x < 0 or x >= self.w or y < 0 or y >= self.h or alpha <= 0.0:
            return
        if alpha > 1.0:
            alpha = 1.0
        idx = (y * self.w + x) * 3
        inv = 1.0 - alpha
        self.buf[idx] = _clamp_u8(self.buf[idx] * inv + color[0] * alpha)
        self.buf[idx + 1] = _clamp_u8(self.buf[idx + 1] * inv + color[1] * alpha)
        self.buf[idx + 2] = _clamp_u8(self.buf[idx + 2] * inv + color[2] * alpha)

    def draw_rect(
        self,
        x0: float,
        y0: float,
        x1: float,
        y1: float,
        color: tuple[int, int, int],
        alpha: float = 1.0,
    ) -> None:
        ix0 = max(0, int(math.floor(x0)))
        iy0 = max(0, int(math.floor(y0)))
        ix1 = min(self.w - 1, int(math.ceil(x1)))
        iy1 = min(self.h - 1, int(math.ceil(y1)))
        for y in range(iy0, iy1 + 1):
            for x in range(ix0, ix1 + 1):
                if x0 <= x <= x1 and y0 <= y <= y1:
                    self.blend_pixel(x, y, color, alpha)

    def draw_rounded_rect(
        self,
        x0: float,
        y0: float,
        x1: float,
        y1: float,
        radius: float,
        color: tuple[int, int, int],
        alpha: float = 1.0,
    ) -> None:
        cx0 = x0 + radius
        cy0 = y0 + radius
        cx1 = x1 - radius
        cy1 = y1 - radius
        ix0 = max(0, int(math.floor(x0 - 1)))
        iy0 = max(0, int(math.floor(y0 - 1)))
        ix1 = min(self.w - 1, int(math.ceil(x1 + 1)))
        iy1 = min(self.h - 1, int(math.ceil(y1 + 1)))
        for y in range(iy0, iy1 + 1):
            for x in range(ix0, ix1 + 1):
                qx = max(cx0 - x, 0.0, x - cx1)
                qy = max(cy0 - y, 0.0, y - cy1)
                dist = math.hypot(qx, qy) - radius
                if dist <= -0.5:
                    self.blend_pixel(x, y, color, alpha)
                elif dist < 0.5:
                    self.blend_pixel(x, y, color, alpha * (0.5 - dist))

    def draw_circle(
        self,
        cx: float,
        cy: float,
        radius: float,
        color: tuple[int, int, int],
        alpha: float = 1.0,
    ) -> None:
        ix0 = max(0, int(math.floor(cx - radius - 1)))
        iy0 = max(0, int(math.floor(cy - radius - 1)))
        ix1 = min(self.w - 1, int(math.ceil(cx + radius + 1)))
        iy1 = min(self.h - 1, int(math.ceil(cy + radius + 1)))
        for y in range(iy0, iy1 + 1):
            dy = y - cy
            for x in range(ix0, ix1 + 1):
                dist = math.hypot(x - cx, dy) - radius
                if dist <= -0.5:
                    self.blend_pixel(x, y, color, alpha)
                elif dist < 0.5:
                    self.blend_pixel(x, y, color, alpha * (0.5 - dist))

    def draw_ring(
        self,
        cx: float,
        cy: float,
        r_inner: float,
        r_outer: float,
        color: tuple[int, int, int],
        alpha: float = 1.0,
    ) -> None:
        ix0 = max(0, int(math.floor(cx - r_outer - 1)))
        iy0 = max(0, int(math.floor(cy - r_outer - 1)))
        ix1 = min(self.w - 1, int(math.ceil(cx + r_outer + 1)))
        iy1 = min(self.h - 1, int(math.ceil(cy + r_outer + 1)))
        for y in range(iy0, iy1 + 1):
            dy = y - cy
            for x in range(ix0, ix1 + 1):
                d = math.hypot(x - cx, dy)
                if d < r_inner - 1.0 or d > r_outer + 1.0:
                    continue
                cov_in = min(1.0, max(0.0, d - (r_inner - 0.5)))
                cov_out = min(1.0, max(0.0, (r_outer + 0.5) - d))
                cov = min(cov_in, cov_out)
                if cov > 0.0:
                    self.blend_pixel(x, y, color, alpha * cov)

    def draw_arc(
        self,
        cx: float,
        cy: float,
        r_inner: float,
        r_outer: float,
        deg_start: float,
        deg_end: float,
        color: tuple[int, int, int],
        alpha: float = 1.0,
    ) -> None:
        """Draw clockwise arc where 0 deg is right (+X) and 90 deg is down (+Y)."""
        ix0 = max(0, int(math.floor(cx - r_outer - 1)))
        iy0 = max(0, int(math.floor(cy - r_outer - 1)))
        ix1 = min(self.w - 1, int(math.ceil(cx + r_outer + 1)))
        iy1 = min(self.h - 1, int(math.ceil(cy + r_outer + 1)))
        span = (deg_end - deg_start) % 360.0
        for y in range(iy0, iy1 + 1):
            dy = y - cy
            for x in range(ix0, ix1 + 1):
                dx = x - cx
                d = math.hypot(dx, dy)
                if d < r_inner - 1.0 or d > r_outer + 1.0:
                    continue
                ang = (math.degrees(math.atan2(dy, dx)) - deg_start) % 360.0
                if ang > span:
                    continue
                cov_in = min(1.0, max(0.0, d - (r_inner - 0.5)))
                cov_out = min(1.0, max(0.0, (r_outer + 0.5) - d))
                cov = min(cov_in, cov_out)
                if cov > 0.0:
                    self.blend_pixel(x, y, color, alpha * cov)

    def draw_line(
        self,
        x0: float,
        y0: float,
        x1: float,
        y1: float,
        thickness: float,
        color: tuple[int, int, int],
        alpha: float = 1.0,
    ) -> None:
        half_t = thickness * 0.5
        pad = half_t + 1.5
        ix0 = max(0, int(math.floor(min(x0, x1) - pad)))
        iy0 = max(0, int(math.floor(min(y0, y1) - pad)))
        ix1 = min(self.w - 1, int(math.ceil(max(x0, x1) + pad)))
        iy1 = min(self.h - 1, int(math.ceil(max(y0, y1) + pad)))
        vx = x1 - x0
        vy = y1 - y0
        len_sq = vx * vx + vy * vy
        for y in range(iy0, iy1 + 1):
            for x in range(ix0, ix1 + 1):
                if len_sq < 1e-6:
                    d = math.hypot(x - x0, y - y0)
                else:
                    t = ((x - x0) * vx + (y - y0) * vy) / len_sq
                    t = max(0.0, min(1.0, t))
                    px = x0 + t * vx
                    py = y0 + t * vy
                    d = math.hypot(x - px, y - py)
                dist = d - half_t
                if dist <= -0.5:
                    self.blend_pixel(x, y, color, alpha)
                elif dist < 0.5:
                    self.blend_pixel(x, y, color, alpha * (0.5 - dist))

    def draw_text(
        self,
        cx: float,
        cy: float,
        text: str,
        scale: int,
        color: tuple[int, int, int],
        align: str = "center",
        spacing: int = 1,
        alpha: float = 1.0,
    ) -> None:
        text = text.upper()
        char_w = 5 * scale
        char_h = 7 * scale
        step = char_w + spacing * scale
        total_w = len(text) * step - (spacing * scale if text else 0)
        if align == "center":
            start_x = int(round(cx - total_w * 0.5))
        elif align == "right":
            start_x = int(round(cx - total_w))
        else:
            start_x = int(round(cx))
        start_y = int(round(cy - char_h * 0.5))

        for i, ch in enumerate(text):
            glyph = _FONT_5X7.get(ch, _FONT_5X7[" "])
            gx = start_x + i * step
            for row_idx, row in enumerate(glyph):
                for col_idx, bit in enumerate(row):
                    if bit == "1":
                        px = gx + col_idx * scale
                        py = start_y + row_idx * scale
                        for sy in range(scale):
                            for sx in range(scale):
                                self.blend_pixel(px + sx, py + sy, color, alpha)


def generate_asphalt_road(path: str, size: int = 512) -> None:
    """Seamless 512x512 Indian asphalt road with aggregate grain & tire wear."""
    buf = bytearray(size * size * 3)
    inv_size = 1.0 / size
    for y in range(size):
        v = y * inv_size
        # Subtle longitudinal tire tracks along U
        for x in range(size):
            u = x * inv_size
            macro = _periodic_fbm(u, v, 6, 4, seed=11)
            grit = _periodic_value_noise(u, v, 128, 128, seed=29)
            speckle = _hash2(x, y, seed=43)

            # Tire-track polishing bands (tileable horizontally)
            track_wave = 0.5 - 0.5 * math.cos(4.0 * math.pi * u)
            wear = track_wave * (0.65 + 0.35 * _periodic_value_noise(u, v, 4, 8, seed=71))

            base = 44.0 + macro * 20.0 - wear * 7.0 + (grit - 0.5) * 16.0
            if speckle > 0.965:
                base += 28.0  # bright crushed stone aggregate
            elif speckle < 0.04:
                base -= 14.0  # dark bitumen pit

            # Warm dusty Indian roadside undertone
            r = _clamp_u8(base + 3.0 + macro * 3.0)
            g = _clamp_u8(base + 1.5 + macro * 1.5)
            b = _clamp_u8(base - 1.0)
            idx = (y * size + x) * 3
            buf[idx] = r
            buf[idx + 1] = g
            buf[idx + 2] = b

    write_png(path, size, size, buf, channels=3)


def generate_gali_cobble_dust(path: str, size: int = 512) -> None:
    """Seamless 512x512 Patna gali cobble & dusty mortar texture."""
    buf = bytearray(size * size * 3)
    inv_size = 1.0 / size
    grid = 8  # 8x8 seamless Voronoi cells

    # Precompute jittered cell centers inside [0, grid)^2
    centers: list[list[tuple[float, float, float]]] = []
    for cy in range(grid):
        row = []
        for cx in range(grid):
            jx = cx + 0.18 + 0.64 * _hash2(cx, cy, 101)
            jy = cy + 0.18 + 0.64 * _hash2(cx, cy, 203)
            tone = _hash2(cx, cy, 307)
            row.append((jx, jy, tone))
        centers.append(row)

    for y in range(size):
        v = y * inv_size
        py = v * grid
        iy = int(math.floor(py))
        for x in range(size):
            u = x * inv_size
            px = u * grid
            ix = int(math.floor(px))

            d1 = 1e9
            d2 = 1e9
            stone_tone = 0.5
            for oy in (-1, 0, 1):
                ny = (iy + oy) % grid
                wy = oy + iy - ny  # wrap offset
                for ox in (-1, 0, 1):
                    nx = (ix + ox) % grid
                    wx = ox + ix - nx
                    cx_pos, cy_pos, tone = centers[ny][nx]
                    dx = px - (cx_pos + wx)
                    dy = py - (cy_pos + wy)
                    dist = math.hypot(dx, dy)
                    if dist < d1:
                        d2 = d1
                        d1 = dist
                        stone_tone = tone
                    elif dist < d2:
                        d2 = dist

            edge = d2 - d1
            noise_macro = _periodic_fbm(u, v, 8, 4, seed=55)
            dust_grain = _periodic_value_noise(u, v, 96, 96, seed=89)
            micro_grit = (_hash2(x, y, 911) - 0.5) * 14.0

            # Mortar / dusty crevice vs cobblestone body
            mortar_mask = 1.0 - _smoothstep(max(0.0, min(1.0, (edge - 0.04) / 0.11)))
            dust_patch = _smoothstep(max(0.0, min(1.0, (noise_macro - 0.42) / 0.35)))
            dust_amt = min(1.0, mortar_mask * 0.88 + dust_patch * 0.42)

            # Stone base color (weathered granite / concrete slab)
            stone_v = 92.0 + stone_tone * 36.0 + (dust_grain - 0.5) * 20.0 + micro_grit
            sr = stone_v + 6.0
            sg = stone_v + 2.0
            sb = stone_v - 5.0

            # Warm Patna ochre/terracotta street dust
            dr = 166.0 + (dust_grain - 0.5) * 24.0 + micro_grit * 0.8
            dg = 138.0 + (dust_grain - 0.5) * 20.0 + micro_grit * 0.7
            db = 98.0 + (dust_grain - 0.5) * 16.0 + micro_grit * 0.6

            r = _clamp_u8(_lerp(sr, dr, dust_amt))
            g = _clamp_u8(_lerp(sg, dg, dust_amt))
            b = _clamp_u8(_lerp(sb, db, dust_amt))
            idx = (y * size + x) * 3
            buf[idx] = r
            buf[idx + 1] = g
            buf[idx + 2] = b

    write_png(path, size, size, buf, channels=3)


def generate_cluster_dial(path: str, size: int = 512) -> None:
    """512x512 crisp 150cc commuter bike analog+digital cluster dial graphic."""
    c = Canvas(size, size, (16, 19, 24))

    # Subtle brushed carbon instrument bezel
    c.draw_rounded_rect(12, 12, size - 12, size - 12, 36, (30, 35, 44))
    c.draw_rounded_rect(20, 20, size - 20, size - 20, 30, (14, 17, 22))

    # Left: Main Analog Speedometer (0 - 140 km/h)
    scx, scy = 178.0, 252.0
    c.draw_circle(scx, scy, 152, (46, 54, 68))
    c.draw_circle(scx, scy, 146, (18, 22, 30))
    c.draw_ring(scx, scy, 134, 142, (62, 165, 225), alpha=0.45)

    # Speedometer arc spans 135 deg (bottom-left) clockwise 270 deg to 45 deg (bottom-right)
    start_deg = 135.0
    total_span = 270.0
    # Red overspeed band (100 - 140 km/h)
    red_start = start_deg + (100.0 / 140.0) * total_span
    c.draw_arc(scx, scy, 122, 132, red_start, start_deg + total_span, (220, 52, 48), alpha=0.85)

    for spd in range(0, 141, 5):
        ang_deg = start_deg + (spd / 140.0) * total_span
        rad = math.radians(ang_deg)
        ca, sa = math.cos(rad), math.sin(rad)
        is_major = spd % 20 == 0
        is_mid = spd % 10 == 0
        r_out = 132.0
        r_in = 112.0 if is_major else (119.0 if is_mid else 124.0)
        thick = 3.2 if is_major else (2.0 if is_mid else 1.3)
        tick_col = (240, 75, 65) if spd >= 100 else (238, 244, 250)
        c.draw_line(
            scx + ca * r_in,
            scy + sa * r_in,
            scx + ca * r_out,
            scy + sa * r_out,
            thick,
            tick_col,
        )
        if is_major:
            r_lbl = 90.0
            c.draw_text(
                scx + ca * r_lbl,
                scy + sa * r_lbl,
                str(spd),
                scale=2,
                color=(230, 238, 248),
            )

    c.draw_text(scx, scy + 52, "KM/H", scale=2, color=(130, 195, 240))
    # Speedometer pointer needle at resting/demo angle (~42 km/h) & metallic hub
    n_ang = math.radians(start_deg + (0.0 / 140.0) * total_span)
    c.draw_line(
        scx - math.cos(n_ang) * 18,
        scy - math.sin(n_ang) * 18,
        scx + math.cos(n_ang) * 116,
        scy + math.sin(n_ang) * 116,
        4.2,
        (245, 78, 42),
    )
    c.draw_circle(scx, scy, 16, (75, 82, 95))
    c.draw_circle(scx, scy, 9, (22, 25, 32))

    # Top-Right: Tachometer Bar / Arc (0 - 10 x1000 RPM)
    rcx, rcy = 398.0, 148.0
    c.draw_circle(rcx, rcy, 88, (44, 52, 64))
    c.draw_circle(rcx, rcy, 82, (16, 20, 27))
    rpm_start = 140.0
    rpm_span = 260.0
    c.draw_arc(rcx, rcy, 68, 76, rpm_start, rpm_start + rpm_span * 0.72, (46, 204, 113), alpha=0.8)
    c.draw_arc(rcx, rcy, 68, 76, rpm_start + rpm_span * 0.72, rpm_start + rpm_span * 0.85, (241, 196, 15), alpha=0.85)
    c.draw_arc(rcx, rcy, 68, 76, rpm_start + rpm_span * 0.85, rpm_start + rpm_span, (231, 76, 60), alpha=0.95)
    for rpm in range(0, 11):
        ang = math.radians(rpm_start + (rpm / 10.0) * rpm_span)
        ca, sa = math.cos(ang), math.sin(ang)
        col = (245, 75, 65) if rpm >= 8 else (235, 240, 245)
        c.draw_line(rcx + ca * 60, rcy + sa * 60, rcx + ca * 76, rcy + sa * 76, 2.5, col)
        if rpm % 2 == 0:
            c.draw_text(rcx + ca * 46, rcy + sa * 46, str(rpm), scale=2, color=col)
    c.draw_text(rcx, rcy + 42, "RPM X1000", scale=1, color=(165, 185, 205))
    c.draw_circle(rcx, rcy, 10, (70, 78, 90))

    # Bottom-Right: Backlit Digital Gear + Fuel LCD Inset
    c.draw_rounded_rect(322, 256, 480, 412, 14, (58, 70, 84))
    c.draw_rounded_rect(327, 261, 475, 407, 11, (20, 56, 82))
    c.draw_text(364, 282, "GEAR", scale=2, color=(135, 215, 248))
    c.draw_rounded_rect(338, 300, 404, 376, 8, (14, 38, 58))
    c.draw_text(371, 338, "N", scale=6, color=(80, 245, 140))

    # Fuel Bar Graphic inside LCD
    c.draw_text(440, 282, "FUEL", scale=2, color=(135, 215, 248))
    for seg in range(5):
        sy = 362 - seg * 14
        col = (240, 110, 55) if seg == 0 else (90, 225, 245)
        c.draw_rounded_rect(422, sy, 460, sy + 9, 2, col)
    c.draw_text(441, 392, "ODO 0482", scale=1, color=(160, 220, 245))

    # Bottom Telltale Indicator Strip Legend
    telltales = [
        (82, 448, (35, 195, 95), "N"),
        (166, 448, (240, 165, 25), "L"),
        (250, 448, (240, 165, 25), "R"),
        (334, 448, (55, 155, 245), "HI"),
        (418, 448, (230, 58, 52), "ST"),
    ]
    for tx, ty, tcol, tlbl in telltales:
        c.draw_circle(tx, ty, 22, (28, 34, 42))
        c.draw_ring(tx, ty, 19, 22, tcol, alpha=0.85)
        c.draw_text(tx, ty, tlbl, scale=2, color=tcol)

    write_png(path, size, size, c.buf, channels=3)


def generate_rto_figure8_sign(path: str, size: int = 256) -> None:
    """256x256 Indian RTO ADTT Figure-8 test track signboard."""
    c = Canvas(size, size, (210, 216, 224))

    # Outer metallic backing + deep MoRTH RTO blue plate
    c.draw_rounded_rect(4, 4, size - 4, size - 4, 16, (15, 61, 122))
    c.draw_rounded_rect(10, 10, size - 10, size - 10, 12, (245, 248, 252))
    c.draw_rounded_rect(14, 14, size - 14, size - 14, 10, (15, 61, 122))

    # Top Saffron/Yellow RTO Header Banner
    c.draw_rounded_rect(16, 16, size - 16, 56, 8, (242, 180, 24))
    c.draw_text(size * 0.5, 36, "RTO ADTT", scale=3, color=(18, 22, 28))

    # Crisp Figure-8 track diagram in center
    cx = size * 0.5
    top_y = 98.0
    bot_y = 148.0
    r = 25.0
    # Outer yellow boundary & inner white boundary rings for Figure-8
    for cy_loop in (top_y, bot_y):
        c.draw_ring(cx, cy_loop, r - 6, r + 6, (245, 200, 35))
        c.draw_ring(cx, cy_loop, r - 3, r + 3, (245, 248, 252))
    # Cross-over highlight
    c.draw_line(cx - 14, top_y + 18, cx + 14, bot_y - 18, 5.0, (245, 248, 252))
    c.draw_line(cx + 14, top_y + 18, cx - 14, bot_y - 18, 5.0, (245, 248, 252))

    # Bottom text rules
    c.draw_text(cx, 192, "FIGURE-8 TEST", scale=2, color=(250, 250, 252))
    c.draw_rounded_rect(26, 208, size - 26, 234, 6, (205, 42, 38))
    c.draw_text(cx, 221, "NO FOOT DOWN", scale=2, color=(255, 255, 255))

    # Corner mounting bolts
    for bx, by in ((22, 22), (size - 22, 22), (22, size - 22), (size - 22, size - 22)):
        c.draw_circle(bx, by, 3.5, (190, 198, 208))

    write_png(path, size, size, c.buf, channels=3)


def generate_highway_nh_sign(path: str, size: int = 256) -> None:
    """256x256 Indian IRC/NHAI National Highway directional signboard."""
    c = Canvas(size, size, (215, 220, 225))

    # Classic IRC Highway Green board with white border
    c.draw_rounded_rect(4, 4, size - 4, size - 4, 16, (11, 107, 58))
    c.draw_rounded_rect(10, 10, size - 10, size - 10, 12, (245, 248, 248))
    c.draw_rounded_rect(14, 14, size - 14, size - 14, 10, (11, 107, 58))

    # Top-left yellow/white Indian NH shield badge ("NH-31")
    c.draw_rounded_rect(22, 20, 102, 62, 6, (244, 192, 26))
    c.draw_rounded_rect(24, 41, 100, 60, 4, (248, 248, 248))
    c.draw_text(62, 31, "NH", scale=2, color=(20, 24, 28))
    c.draw_text(62, 51, "31", scale=2, color=(20, 24, 28))

    # Upward highway directional arrow on top-right
    ax = 196.0
    c.draw_line(ax, 66, ax, 28, 7.0, (250, 252, 252))
    c.draw_line(ax - 15, 43, ax, 27, 6.0, (250, 252, 252))
    c.draw_line(ax + 15, 43, ax, 27, 6.0, (250, 252, 252))

    # Destinations
    c.draw_line(22, 74, size - 22, 74, 2.0, (220, 235, 225), alpha=0.65)
    c.draw_text(26, 98, "PATNA   12 KM", scale=2, color=(252, 252, 252), align="left")
    c.draw_text(26, 132, "DANAPUR  6 KM", scale=2, color=(252, 252, 252), align="left")
    c.draw_line(22, 156, size - 22, 156, 2.0, (220, 235, 225), alpha=0.65)

    # Speed limit circular IRC mandatory sign ("60") + KEEP LEFT
    c.draw_circle(58, 200, 30, (215, 38, 34))
    c.draw_circle(58, 200, 22, (250, 250, 252))
    c.draw_text(58, 200, "60", scale=3, color=(20, 24, 28))

    c.draw_text(166, 190, "KEEP LEFT", scale=2, color=(248, 220, 75))
    c.draw_text(166, 214, "NO WRONG LANE", scale=1, color=(245, 248, 248))

    # Corner rivets
    for bx, by in ((20, 20), (size - 20, 20), (20, size - 20), (size - 20, size - 20)):
        c.draw_circle(bx, by, 3.0, (200, 208, 212))

    write_png(path, size, size, c.buf, channels=3)


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    specs = [
        ("asphalt_road.png", generate_asphalt_road, 512),
        ("gali_cobble_dust.png", generate_gali_cobble_dust, 512),
        ("cluster_dial.png", generate_cluster_dial, 512),
        ("rto_figure8_sign.png", generate_rto_figure8_sign, 256),
        ("highway_nh_sign.png", generate_highway_nh_sign, 256),
    ]
    for filename, fn, size in specs:
        out_path = os.path.join(OUT_DIR, filename)
        fn(out_path, size)
        byte_size = os.path.getsize(out_path)
        print(f"[TEXTURE] Wrote {out_path} ({size}x{size}, {byte_size} bytes)")


if __name__ == "__main__":
    main()
