"""Pure-Python stdlib antialiased RGBA PNG UI icon generator for Bharat Moto Sim.

Generates 30 crisp 96x96 white-with-transparent-alpha vector icons in
assets/textures/icons/ using analytic SDF primitives + zlib/struct PNG encoding
(zero external dependencies).
"""

from __future__ import annotations

import math
import os
import struct
import zlib

SIZE = 96
OUT_DIR = os.path.abspath(
    os.path.join(os.path.dirname(__file__), "..", "..", "assets", "textures", "icons")
)


def _clamp01(v: float) -> float:
    if v <= 0.0:
        return 0.0
    if v >= 1.0:
        return 1.0
    return v


def _sdf_to_cov(d: float, aa: float = 1.25) -> float:
    """Convert signed distance (negative inside) to smooth [0, 1] coverage."""
    return _clamp01(0.5 - d / aa)


def _sd_circle(px: float, py: float, cx: float, cy: float, r: float) -> float:
    return math.hypot(px - cx, py - cy) - r


def _sd_capsule(
    px: float, py: float, x0: float, y0: float, x1: float, y1: float, r: float
) -> float:
    vx = x1 - x0
    vy = y1 - y0
    wx = px - x0
    wy = py - y0
    len_sq = vx * vx + vy * vy
    t = 0.0 if len_sq < 1e-6 else _clamp01((wx * vx + wy * vy) / len_sq)
    return math.hypot(wx - vx * t, wy - vy * t) - r


def _sd_rounded_box(
    px: float, py: float, cx: float, cy: float, hw: float, hh: float, r: float
) -> float:
    qx = abs(px - cx) - (hw - r)
    qy = abs(py - cy) - (hh - r)
    return math.hypot(max(qx, 0.0), max(qy, 0.0)) + min(max(qx, qy), 0.0) - r


def _sd_oriented_box(
    px: float,
    py: float,
    cx: float,
    cy: float,
    hw: float,
    hh: float,
    angle_rad: float,
    r: float = 0.0,
) -> float:
    dx = px - cx
    dy = py - cy
    ca = math.cos(-angle_rad)
    sa = math.sin(-angle_rad)
    lx = dx * ca - dy * sa
    ly = dx * sa + dy * ca
    qx = abs(lx) - (hw - r)
    qy = abs(ly) - (hh - r)
    return math.hypot(max(qx, 0.0), max(qy, 0.0)) + min(max(qx, qy), 0.0) - r


def _sd_polygon(px: float, py: float, pts: list[tuple[float, float]]) -> float:
    """Exact signed distance to a simple polygon (negative inside)."""
    n = len(pts)
    x0, y0 = pts[0]
    d = (px - x0) ** 2 + (py - y0) ** 2
    s = 1.0
    for i in range(n):
        j = (i - 1) % n
        xi, yi = pts[i]
        xj, yj = pts[j]
        ex = xj - xi
        ey = yj - yi
        wx = px - xi
        wy = py - yi
        denom = ex * ex + ey * ey
        t = 0.0 if denom < 1e-9 else _clamp01((wx * ex + wy * ey) / denom)
        bx = wx - ex * t
        by = wy - ey * t
        d = min(d, bx * bx + by * by)
        c0 = py >= yi
        c1 = py < yj
        c2 = ex * wy > ey * wx
        if (c0 and c1 and c2) or (not c0 and not c1 and not c2):
            s = -s
    return s * math.sqrt(d)


def _sd_ring_arc(
    px: float,
    py: float,
    cx: float,
    cy: float,
    radius: float,
    half_thick: float,
    deg_start: float,
    deg_end: float,
) -> float:
    """Signed distance to a circular arc with rounded endcaps."""
    span = (deg_end - deg_start) % 360.0
    if span <= 0.001 or span >= 359.999:
        return abs(math.hypot(px - cx, py - cy) - radius) - half_thick
    dx = px - cx
    dy = py - cy
    ang = (math.degrees(math.atan2(dy, dx)) - deg_start) % 360.0
    if ang <= span:
        return abs(math.hypot(dx, dy) - radius) - half_thick
    a0 = math.radians(deg_start)
    a1 = math.radians(deg_end)
    d0 = math.hypot(dx - math.cos(a0) * radius, dy - math.sin(a0) * radius)
    d1 = math.hypot(dx - math.cos(a1) * radius, dy - math.sin(a1) * radius)
    return min(d0, d1) - half_thick


def _sd_star(
    px: float, py: float, cx: float, cy: float, r_outer: float, r_inner: float
) -> float:
    pts: list[tuple[float, float]] = []
    for k in range(10):
        ang = math.radians(-90.0 + k * 36.0)
        r = r_outer if k % 2 == 0 else r_inner
        pts.append((cx + math.cos(ang) * r, cy + math.sin(ang) * r))
    return _sd_polygon(px, py, pts)


class IconCanvas:
    """96x96 analytic SDF alpha canvas exported as white-with-alpha RGBA PNG."""

    def __init__(self, size: int = SIZE):
        self.size = size
        self.alpha = [0.0] * (size * size)

    def add_sdf(self, fn) -> None:
        s = self.size
        buf = self.alpha
        for y in range(s):
            py = y + 0.5
            row = y * s
            for x in range(s):
                cov = _sdf_to_cov(fn(x + 0.5, py))
                if cov > buf[row + x]:
                    buf[row + x] = cov

    def sub_sdf(self, fn) -> None:
        s = self.size
        buf = self.alpha
        for y in range(s):
            py = y + 0.5
            row = y * s
            for x in range(s):
                if buf[row + x] <= 0.0:
                    continue
                cov = _sdf_to_cov(fn(x + 0.5, py))
                if cov > 0.0:
                    buf[row + x] *= 1.0 - cov

    def mirror_x(self) -> None:
        s = self.size
        buf = self.alpha
        for y in range(s):
            row = y * s
            for x in range(s // 2):
                x2 = s - 1 - x
                buf[row + x], buf[row + x2] = buf[row + x2], buf[row + x]

    def write_rgba_png(self, path: str) -> None:
        s = self.size
        stride = s * 4
        raw = bytearray((stride + 1) * s)
        for y in range(s):
            dst = y * (stride + 1)
            raw[dst] = 0  # Filter None
            row = y * s
            for x in range(s):
                a = int(round(_clamp01(self.alpha[row + x]) * 255.0))
                p = dst + 1 + x * 4
                raw[p] = 255
                raw[p + 1] = 255
                raw[p + 2] = 255
                raw[p + 3] = a

        compressed = zlib.compress(bytes(raw), level=9)

        def chunk(tag: bytes, data: bytes) -> bytes:
            crc = zlib.crc32(tag)
            crc = zlib.crc32(data, crc) & 0xFFFFFFFF
            return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

        ihdr = struct.pack(">IIBBBBB", s, s, 8, 6, 0, 0, 0)
        png = (
            b"\x89PNG\r\n\x1a\n"
            + chunk(b"IHDR", ihdr)
            + chunk(b"IDAT", compressed)
            + chunk(b"IEND", b"")
        )
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "wb") as f:
            f.write(png)


def _draw_letter_f(c: IconCanvas, cx: float, cy: float, s: float, mode: str = "sub") -> None:
    fn_list = [
        lambda x, y: _sd_capsule(x, y, cx - 0.55 * s, cy - s, cx - 0.55 * s, cy + s, 0.24 * s),
        lambda x, y: _sd_capsule(x, y, cx - 0.55 * s, cy - s, cx + 0.65 * s, cy - s, 0.24 * s),
        lambda x, y: _sd_capsule(x, y, cx - 0.55 * s, cy - 0.05 * s, cx + 0.45 * s, cy - 0.05 * s, 0.22 * s),
    ]
    for fn in fn_list:
        c.sub_sdf(fn) if mode == "sub" else c.add_sdf(fn)


def _draw_letter_r(c: IconCanvas, cx: float, cy: float, s: float, mode: str = "sub") -> None:
    def sd_r(x: float, y: float) -> float:
        stem = _sd_capsule(x, y, cx - 0.55 * s, cy - s, cx - 0.55 * s, cy + s, 0.23 * s)
        top_b = _sd_capsule(x, y, cx - 0.55 * s, cy - s, cx + 0.20 * s, cy - s, 0.23 * s)
        mid_b = _sd_capsule(x, y, cx - 0.55 * s, cy + 0.02 * s, cx + 0.20 * s, cy + 0.02 * s, 0.22 * s)
        loop = _sd_ring_arc(x, y, cx + 0.20 * s, cy - 0.49 * s, 0.51 * s, 0.22 * s, -90.0, 90.0)
        leg = _sd_capsule(x, y, cx + 0.05 * s, cy + 0.05 * s, cx + 0.62 * s, cy + s, 0.23 * s)
        return min(stem, top_b, mid_b, loop, leg)

    c.sub_sdf(sd_r) if mode == "sub" else c.add_sdf(sd_r)


def make_horn() -> IconCanvas:
    c = IconCanvas()
    # Megaphone body + flared horn bell + handle + sound waves
    c.add_sdf(
        lambda x, y: min(
            _sd_polygon(x, y, [(16, 40), (34, 40), (58, 22), (58, 74), (34, 56), (16, 56)]),
            _sd_rounded_box(x, y, 22, 48, 8, 9, 4),
            _sd_capsule(x, y, 26, 56, 30, 72, 4.2),
            _sd_ring_arc(x, y, 56, 48, 16, 3.0, -48, 48),
            _sd_ring_arc(x, y, 56, 48, 26, 3.0, -44, 44),
        )
    )
    return c


def make_ind_left() -> IconCanvas:
    c = IconCanvas()
    c.add_sdf(
        lambda x, y: _sd_polygon(
            x, y, [(12, 48), (44, 18), (44, 34), (82, 34), (82, 62), (44, 62), (44, 78)]
        ) - 2.0
    )
    return c


def make_ind_right() -> IconCanvas:
    c = make_ind_left()
    c.mirror_x()
    return c


def make_headlight() -> IconCanvas:
    c = IconCanvas()
    # D-shaped reflector dome + 4 crisp beam rays
    c.add_sdf(
        lambda x, y: min(
            max(_sd_circle(x, y, 42, 48, 24), x - 46),
            _sd_rounded_box(x, y, 46, 48, 4, 23, 3.5),
            _sd_capsule(x, y, 58, 30, 82, 23, 3.5),
            _sd_capsule(x, y, 60, 42, 84, 39, 3.5),
            _sd_capsule(x, y, 60, 54, 84, 57, 3.5),
            _sd_capsule(x, y, 58, 66, 82, 73, 3.5),
        )
    )
    c.sub_sdf(lambda x, y: max(_sd_circle(x, y, 41, 48, 15), x - 41))
    return c


def make_clutch() -> IconCanvas:
    c = IconCanvas()
    # Handlebar grip bar + perch pivot + angled clutch lever blade + squeeze arc
    c.add_sdf(
        lambda x, y: min(
            _sd_rounded_box(x, y, 46, 30, 32, 7.5, 6.0),
            _sd_circle(x, y, 24, 30, 10.5),
            _sd_capsule(x, y, 26, 38, 76, 62, 5.2),
            _sd_circle(x, y, 77, 63, 6.2),
            _sd_ring_arc(x, y, 48, 48, 24, 2.8, 30, 115),
            _sd_polygon(x, y, [(55, 65), (67, 67), (61, 76)]),
        )
    )
    c.sub_sdf(lambda x, y: _sd_circle(x, y, 24, 30, 4.2))
    return c


def make_gear_up() -> IconCanvas:
    c = IconCanvas()
    c.add_sdf(
        lambda x, y: min(
            _sd_polygon(
                x, y, [(48, 14), (78, 46), (60, 46), (60, 68), (36, 68), (36, 46), (18, 46)]
            ) - 1.5,
            _sd_rounded_box(x, y, 48, 79, 24, 4.2, 3.5),
        )
    )
    return c


def make_gear_down() -> IconCanvas:
    c = IconCanvas()
    c.add_sdf(
        lambda x, y: min(
            _sd_polygon(
                x, y, [(48, 82), (78, 50), (60, 50), (60, 28), (36, 28), (36, 50), (18, 50)]
            ) - 1.5,
            _sd_rounded_box(x, y, 48, 17, 24, 4.2, 3.5),
        )
    )
    return c


def make_throttle() -> IconCanvas:
    c = IconCanvas()
    # Ribbed throttle grip rotated + curved twist-back arrow
    c.add_sdf(
        lambda x, y: min(
            _sd_oriented_box(x, y, 50, 52, 26, 12, math.radians(-22), 5.0),
            _sd_ring_arc(x, y, 44, 44, 30, 3.6, 195, 340),
            _sd_polygon(x, y, [(16, 44), (10, 28), (25, 34)]),
        )
    )
    # Grip ribs cutouts
    for off in (-14, -4, 6, 16):
        c.sub_sdf(
            lambda x, y, o=off: _sd_oriented_box(
                x, y, 50 + o * 0.92, 52 - o * 0.38, 1.8, 13.0, math.radians(-22), 0.5
            )
        )
    return c


def _make_brake_disc(letter: str) -> IconCanvas:
    c = IconCanvas()
    # Ventilated rotor disc + outer caliper bracket + F/R letter cutout
    c.add_sdf(
        lambda x, y: min(
            _sd_circle(x, y, 44, 48, 28),
            _sd_ring_arc(x, y, 44, 48, 34, 5.5, -52, 52),
        )
    )
    # Rotor ventilation ring & holes
    c.sub_sdf(lambda x, y: _sd_circle(x, y, 44, 48, 15))
    for k in range(6):
        ang = math.radians(k * 60.0 + 15.0)
        hx = 44 + math.cos(ang) * 21.5
        hy = 48 + math.sin(ang) * 21.5
        c.sub_sdf(lambda x, y, cx=hx, cy=hy: _sd_circle(x, y, cx, cy, 2.7))
    # Clear readable F or R inside hub
    if letter == "F":
        _draw_letter_f(c, 44, 48, 8.5, mode="add")
    else:
        _draw_letter_r(c, 44, 48, 8.5, mode="add")
    return c


def make_brake_front() -> IconCanvas:
    return _make_brake_disc("F")


def make_brake_rear() -> IconCanvas:
    return _make_brake_disc("R")


def make_kick_start() -> IconCanvas:
    c = IconCanvas()
    # Pivot boss + crank arm + footpeg + downward kick arc arrow
    c.add_sdf(
        lambda x, y: min(
            _sd_circle(x, y, 28, 28, 9.5),
            _sd_capsule(x, y, 28, 28, 44, 62, 5.0),
            _sd_capsule(x, y, 44, 62, 68, 62, 5.0),
            _sd_ring_arc(x, y, 36, 44, 34, 3.4, -35, 55),
            _sd_polygon(x, y, [(55, 76), (48, 64), (63, 66)]),
        )
    )
    c.sub_sdf(lambda x, y: _sd_circle(x, y, 28, 28, 4.0))
    return c


def make_key_ign() -> IconCanvas:
    c = IconCanvas()
    # Diagonal ignition key: circular bow + shaft + teeth
    c.add_sdf(
        lambda x, y: min(
            _sd_circle(x, y, 32, 64, 17),
            _sd_capsule(x, y, 42, 54, 76, 20, 4.8),
            _sd_capsule(x, y, 64, 32, 74, 42, 4.0),
            _sd_capsule(x, y, 73, 23, 81, 31, 4.0),
        )
    )
    c.sub_sdf(lambda x, y: _sd_circle(x, y, 30, 66, 7.0))
    return c


def make_kill_switch() -> IconCanvas:
    c = IconCanvas()
    # Outer switch bevel + universal engine power-cut ring + vertical bar
    c.add_sdf(
        lambda x, y: min(
            _sd_ring_arc(x, y, 48, 50, 25, 5.2, -55, 235),
            _sd_capsule(x, y, 48, 17, 48, 48, 5.0),
        )
    )
    return c


def make_side_stand() -> IconCanvas:
    c = IconCanvas()
    # Frame pivot + angled kickstand leg + flat footpad + ground line
    c.add_sdf(
        lambda x, y: min(
            _sd_rounded_box(x, y, 38, 28, 22, 6.0, 4.5),
            _sd_capsule(x, y, 42, 32, 62, 68, 5.0),
            _sd_rounded_box(x, y, 64, 71, 11, 3.8, 2.5),
            _sd_rounded_box(x, y, 48, 80, 32, 2.8, 2.0),
        )
    )
    c.sub_sdf(lambda x, y: _sd_circle(x, y, 42, 31, 3.0))
    return c


def make_self_start() -> IconCanvas:
    c = IconCanvas()
    # Circular electric start arrow + center lightning bolt
    c.add_sdf(
        lambda x, y: min(
            _sd_ring_arc(x, y, 48, 48, 31, 4.2, -35, 260),
            _sd_polygon(x, y, [(74, 21), (82, 35), (66, 33)]),
            _sd_polygon(
                x, y, [(52, 26), (37, 50), (48, 50), (44, 70), (60, 45), (49, 45)]
            ),
        )
    )
    return c


def make_camera() -> IconCanvas:
    c = IconCanvas()
    c.add_sdf(
        lambda x, y: min(
            _sd_rounded_box(x, y, 48, 52, 33, 22, 7.5),
            _sd_polygon(x, y, [(34, 32), (39, 22), (57, 22), (62, 32)]) - 1.5,
        )
    )
    c.sub_sdf(lambda x, y: _sd_circle(x, y, 48, 52, 13.5))
    c.add_sdf(lambda x, y: _sd_circle(x, y, 48, 52, 8.0))
    c.sub_sdf(lambda x, y: _sd_circle(x, y, 69, 39, 2.6))
    return c


def make_look_left() -> IconCanvas:
    c = IconCanvas()
    # Curved head-check arrow + eye/visor icon
    c.add_sdf(
        lambda x, y: min(
            _sd_ring_arc(x, y, 52, 54, 28, 4.0, 200, 345),
            _sd_polygon(x, y, [(16, 46), (27, 32), (32, 47)]),
            _sd_rounded_box(x, y, 52, 58, 22, 11, 10.5),
        )
    )
    c.sub_sdf(lambda x, y: _sd_circle(x, y, 48, 58, 6.2))
    c.add_sdf(lambda x, y: _sd_circle(x, y, 46, 58, 3.0))
    return c


def make_look_right() -> IconCanvas:
    c = make_look_left()
    c.mirror_x()
    return c


def make_settings() -> IconCanvas:
    c = IconCanvas()
    c.add_sdf(lambda x, y: _sd_circle(x, y, 48, 48, 25))
    for k in range(8):
        ang = math.radians(k * 45.0)
        tx = 48 + math.cos(ang) * 28.0
        ty = 48 + math.sin(ang) * 28.0
        c.add_sdf(
            lambda x, y, cx=tx, cy=ty, a=ang: _sd_oriented_box(
                x, y, cx, cy, 6.5, 6.0, a, 2.2
            )
        )
    c.sub_sdf(lambda x, y: _sd_circle(x, y, 48, 48, 11.5))
    return c


def make_pause() -> IconCanvas:
    c = IconCanvas()
    c.add_sdf(
        lambda x, y: min(
            _sd_rounded_box(x, y, 33, 48, 9.5, 28, 4.5),
            _sd_rounded_box(x, y, 63, 48, 9.5, 28, 4.5),
        )
    )
    return c


def make_restart() -> IconCanvas:
    c = IconCanvas()
    c.add_sdf(
        lambda x, y: min(
            _sd_ring_arc(x, y, 48, 50, 27, 5.2, -45, 235),
            _sd_polygon(x, y, [(22, 22), (40, 24), (27, 39)]),
        )
    )
    return c


def make_recenter() -> IconCanvas:
    c = IconCanvas()
    c.add_sdf(
        lambda x, y: min(
            abs(_sd_circle(x, y, 48, 48, 24)) - 3.6,
            _sd_circle(x, y, 48, 48, 7.5),
            _sd_capsule(x, y, 48, 12, 48, 28, 3.4),
            _sd_capsule(x, y, 48, 68, 48, 84, 3.4),
            _sd_capsule(x, y, 12, 48, 28, 48, 3.4),
            _sd_capsule(x, y, 68, 48, 84, 48, 3.4),
        )
    )
    return c


def make_steer_left() -> IconCanvas:
    c = IconCanvas()
    c.add_sdf(
        lambda x, y: _sd_polygon(
            x, y, [(18, 48), (58, 16), (70, 26), (42, 48), (70, 70), (58, 80)]
        ) - 2.0
    )
    return c


def make_steer_right() -> IconCanvas:
    c = make_steer_left()
    c.mirror_x()
    return c


def make_star_on() -> IconCanvas:
    c = IconCanvas()
    c.add_sdf(lambda x, y: _sd_star(x, y, 48, 50, 36, 15.5) - 1.5)
    return c


def make_star_off() -> IconCanvas:
    c = IconCanvas()
    c.add_sdf(lambda x, y: abs(_sd_star(x, y, 48, 50, 34, 14.5)) - 3.4)
    return c


def make_rto_badge() -> IconCanvas:
    c = IconCanvas()
    # Shield crest + inner star emblem
    c.add_sdf(
        lambda x, y: _sd_polygon(
            x, y, [(20, 16), (76, 16), (76, 50), (48, 82), (20, 50)]
        ) - 3.5
    )
    c.sub_sdf(
        lambda x, y: _sd_polygon(
            x, y, [(28, 24), (68, 24), (68, 48), (48, 72), (28, 48)]
        ) - 1.5
    )
    c.add_sdf(lambda x, y: _sd_star(x, y, 48, 45, 16, 7.0) - 0.8)
    return c


def make_free_roam() -> IconCanvas:
    c = IconCanvas()
    # Perspective winding road + highway horizon + location pin
    c.add_sdf(
        lambda x, y: min(
            _sd_polygon(x, y, [(34, 48), (62, 48), (82, 82), (14, 82)]) - 1.5,
            _sd_circle(x, y, 48, 27, 13.5),
            _sd_polygon(x, y, [(36, 32), (60, 32), (48, 50)]),
        )
    )
    # Center dashed line cutouts on road + pin center hole
    c.sub_sdf(
        lambda x, y: min(
            _sd_circle(x, y, 48, 27, 5.5),
            _sd_rounded_box(x, y, 48, 56, 2.5, 4.5, 1.0),
            _sd_rounded_box(x, y, 48, 71, 3.0, 6.0, 1.0),
        )
    )
    return c


def make_handbook() -> IconCanvas:
    c = IconCanvas()
    # Open book two-page silhouette + spine + page lines
    c.add_sdf(
        lambda x, y: min(
            _sd_rounded_box(x, y, 31, 48, 17, 25, 4.5),
            _sd_rounded_box(x, y, 65, 48, 17, 25, 4.5),
            _sd_rounded_box(x, y, 48, 49, 4, 24, 2.0),
        )
    )
    # Page lines cutouts
    for ry in (35, 45, 55):
        c.sub_sdf(
            lambda x, y, py=ry: min(
                _sd_capsule(x, y, 22, py, 39, py, 2.2),
                _sd_capsule(x, y, 57, py, 74, py, 2.2),
            )
        )
    c.sub_sdf(lambda x, y: _sd_capsule(x, y, 48, 26, 48, 72, 1.6))
    return c


def make_edit_hud() -> IconCanvas:
    c = IconCanvas()
    # 4-way HUD drag/reposition arrows + corner layout frame
    c.add_sdf(
        lambda x, y: min(
            _sd_capsule(x, y, 48, 18, 48, 78, 3.8),
            _sd_capsule(x, y, 18, 48, 78, 48, 3.8),
            _sd_polygon(x, y, [(48, 11), (59, 24), (37, 24)]),
            _sd_polygon(x, y, [(48, 85), (59, 72), (37, 72)]),
            _sd_polygon(x, y, [(11, 48), (24, 37), (24, 59)]),
            _sd_polygon(x, y, [(85, 48), (72, 37), (72, 59)]),
            # Corner brackets
            _sd_capsule(x, y, 16, 16, 29, 16, 2.8),
            _sd_capsule(x, y, 16, 16, 16, 29, 2.8),
            _sd_capsule(x, y, 80, 16, 67, 16, 2.8),
            _sd_capsule(x, y, 80, 16, 80, 29, 2.8),
            _sd_capsule(x, y, 16, 80, 29, 80, 2.8),
            _sd_capsule(x, y, 16, 80, 16, 67, 2.8),
            _sd_capsule(x, y, 80, 80, 67, 80, 2.8),
            _sd_capsule(x, y, 80, 80, 80, 67, 2.8),
        )
    )
    return c


ICONS = {
    "horn.png": make_horn,
    "ind_left.png": make_ind_left,
    "ind_right.png": make_ind_right,
    "headlight.png": make_headlight,
    "clutch.png": make_clutch,
    "gear_up.png": make_gear_up,
    "gear_down.png": make_gear_down,
    "throttle.png": make_throttle,
    "brake_front.png": make_brake_front,
    "brake_rear.png": make_brake_rear,
    "kick_start.png": make_kick_start,
    "key_ign.png": make_key_ign,
    "kill_switch.png": make_kill_switch,
    "side_stand.png": make_side_stand,
    "self_start.png": make_self_start,
    "camera.png": make_camera,
    "look_left.png": make_look_left,
    "look_right.png": make_look_right,
    "settings.png": make_settings,
    "pause.png": make_pause,
    "restart.png": make_restart,
    "recenter.png": make_recenter,
    "steer_left.png": make_steer_left,
    "steer_right.png": make_steer_right,
    "star_on.png": make_star_on,
    "star_off.png": make_star_off,
    "rto_badge.png": make_rto_badge,
    "free_roam.png": make_free_roam,
    "handbook.png": make_handbook,
    "edit_hud.png": make_edit_hud,
}


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    for name, builder in ICONS.items():
        out_path = os.path.join(OUT_DIR, name)
        canvas = builder()
        canvas.write_rgba_png(out_path)
        sz = os.path.getsize(out_path)
        print(f"[ICON] Wrote {out_path} ({SIZE}x{SIZE} RGBA, {sz} bytes)")


if __name__ == "__main__":
    main()
