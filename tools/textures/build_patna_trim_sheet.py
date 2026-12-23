"""Compose the shared weathered Patna modular building trim sheet atlas from
verified CC0 ambientCG 1K-PNG PBR maps + procedural monsoon wear (damp base,
rain streaks, moss/mud splash, patched plaster revealing brick, shutter rust).

Outputs under assets/textures/modular/:
  - patna_trim_albedo.png        (2048x2048 sRGB)
  - patna_trim_normal.png        (2048x2048 linear OpenGL normal)
  - patna_trim_orm.png           (2048x2048 linear R=AO, G=Roughness, B=Metallic)
  - patna_glass_sign.png         (1024x512 sRGB: window glass + 4 invented signboards)
  - patna_glass_sign_emit.png    (1024x512 sRGB: dusk warm glow mask)

UV convention (Blender V=0 at bottom, V=1 at top):
  py [   0,  512] => V [0.75, 1.00] : Band 0 - Lower plaster (damp base + splash + brick patches)
  py [ 512, 1024] => V [0.50, 0.75] : Band 1 - Upper painted plaster (rain streaks + patch repairs)
  py [1024, 1392] => V [0.32, 0.50] : Band 2 - Exposed Patna red terracotta brick
  py [1392, 1680] => V [0.18, 0.32] : Band 3 - Ribbed corrugated rolling shutter (rust + bottom mud)
  py [1680, 1888] => V [0.08, 0.18] : Band 4 - Concrete trim / chhajja / coping / cornice
  py [1888, 2048] => V [0.00, 0.08] : Band 5 - 4 utility swatches across U:
      U [0.00, 0.25] rusted dark iron | U [0.25, 0.50] faded blue HDPE tank
      U [0.50, 0.75] faded corrugated tin awning | U [0.75, 1.00] aged dark teak wood
"""

import os
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

RAW_DIR = r"C:\Users\rks93\.gemini\antigravity\brain\78b03024-211a-4b33-b52f-0941a4525471\scratch\cc0_raw"
OUT_DIR = r"c:\Users\rks93\Downloads\Bike_simulator\assets\textures\modular"
SZ = 2048


def _find_map(asset_id: str, suffix: str):
    folder = os.path.join(RAW_DIR, asset_id)
    for fn in os.listdir(folder):
        if suffix.lower() in fn.lower() and fn.lower().endswith(".png"):
            return os.path.join(folder, fn)
    return None


def _load_tiled(asset_id: str, suffix: str, w: int, h: int, repeat_x: int = 2, repeat_y: int = 1, is_normal: bool = False, default_val: float = 0.8):
    path = _find_map(asset_id, suffix)
    if path is None:
        if is_normal:
            arr = np.zeros((h, w, 3), dtype=np.float32)
            arr[..., 0] = 0.5
            arr[..., 1] = 0.5
            arr[..., 2] = 1.0
            return arr
        return np.full((h, w, 3) if suffix == "Color" else (h, w), default_val, dtype=np.float32)
    img = Image.open(path)
    if suffix == "Color" or is_normal:
        img = img.convert("RGB")
    else:
        img = img.convert("L")
    tw = max(w // repeat_x, 1)
    th = max(h // repeat_y, 1)
    tile = img.resize((tw, th), Image.Resampling.LANCZOS)
    canvas = Image.new(img.mode, (w, h))
    for iy in range(repeat_y + 1):
        for ix in range(repeat_x + 1):
            canvas.paste(tile, (ix * tw, iy * th))
    arr = np.asarray(canvas, dtype=np.float32) / 255.0
    return arr


def _smooth_noise(h: int, w: int, scale_y: int, scale_x: int, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    gh = max(h // scale_y, 2)
    gw = max(w // scale_x, 2)
    small = rng.random((gh, gw), dtype=np.float32)
    img = Image.fromarray((small * 255.0).astype(np.uint8), mode="L").resize((w, h), Image.Resampling.BICUBIC)
    return np.asarray(img, dtype=np.float32) / 255.0


def _fbm(h: int, w: int, seed: int) -> np.ndarray:
    n = np.zeros((h, w), dtype=np.float32)
    n += 0.50 * _smooth_noise(h, w, 128, 128, seed)
    n += 0.28 * _smooth_noise(h, w, 48, 48, seed + 17)
    n += 0.14 * _smooth_noise(h, w, 18, 18, seed + 31)
    n += 0.08 * _smooth_noise(h, w, 6, 6, seed + 53)
    return np.clip(n, 0.0, 1.0)


def _rain_streaks(h: int, w: int, seed: int, strength: float = 0.6) -> np.ndarray:
    """Vertical monsoon rain streaks stronger near top edge fading downward."""
    col_n = _smooth_noise(h, w, 256, 14, seed)
    col_fine = _smooth_noise(h, w, 96, 5, seed + 9)
    streaks = np.clip((col_n * 0.65 + col_fine * 0.35 - 0.42) * 2.4, 0.0, 1.0)
    y_grad = np.linspace(1.0, 0.15, h, dtype=np.float32)[:, None]
    wobble = _smooth_noise(h, w, 64, 64, seed + 41)
    return np.clip(streaks * y_grad * (0.6 + 0.6 * wobble) * strength, 0.0, 1.0)


def _clamp01(a: np.ndarray) -> np.ndarray:
    return np.clip(a, 0.0, 1.0)


def _mix(a: np.ndarray, b: np.ndarray, t: np.ndarray) -> np.ndarray:
    a = np.asarray(a, dtype=np.float32)
    b = np.asarray(b, dtype=np.float32)
    t = np.asarray(t, dtype=np.float32)
    if t.ndim == 2 and (a.ndim == 3 or b.ndim == 3 or (a.ndim == 1 and a.shape[0] == 3) or (b.ndim == 1 and b.shape[0] == 3)):
        t = t[..., None]
    if a.ndim == 1 and a.shape[0] == 3 and t.ndim == 3:
        a = a[None, None, :]
    if b.ndim == 1 and b.shape[0] == 3 and t.ndim == 3:
        b = b[None, None, :]
    return a * (1.0 - t) + b * t


def _build_trim_sheet():
    os.makedirs(OUT_DIR, exist_ok=True)
    albedo = np.zeros((SZ, SZ, 3), dtype=np.float32)
    normal = np.zeros((SZ, SZ, 3), dtype=np.float32)
    normal[..., 0] = 0.5
    normal[..., 1] = 0.5
    normal[..., 2] = 1.0
    ao = np.ones((SZ, SZ), dtype=np.float32)
    rough = np.full((SZ, SZ), 0.85, dtype=np.float32)
    metal = np.zeros((SZ, SZ), dtype=np.float32)

    # ------------------------------------------------------------------
    # BAND 0: py [0, 512] -> V [0.75, 1.00]
    # Ground-floor weathered cream/ochre plaster w/ damp rising base,
    # green-brown moss splash, rain streaks, and peeling patches exposing brick!
    # ------------------------------------------------------------------
    h, w = 512, SZ
    pl_c = _load_tiled("Plaster001", "Color", w, h, 4, 1)
    pl_n = _load_tiled("Plaster001", "NormalGL", w, h, 4, 1, is_normal=True)
    pl_r = _load_tiled("Plaster001", "Roughness", w, h, 4, 1, default_val=0.88)
    pl_ao = _load_tiled("Plaster001", "AmbientOcclusion", w, h, 4, 1, default_val=1.0)
    br_c = _load_tiled("Bricks059", "Color", w, h, 4, 1)
    br_n = _load_tiled("Bricks059", "NormalGL", w, h, 4, 1, is_normal=True)
    br_r = _load_tiled("Bricks059", "Roughness", w, h, 4, 1, default_val=0.92)
    br_ao = _load_tiled("Bricks059", "AmbientOcclusion", w, h, 4, 1, default_val=0.9)

    tint_lower = np.array([0.84, 0.78, 0.67], dtype=np.float32)
    c0 = pl_c * tint_lower
    n0 = pl_n.copy()
    r0 = np.clip(pl_r * 0.96 + 0.08, 0.55, 0.98)
    ao0 = pl_ao.copy()

    # Peeling plaster patches revealing Patna red brick underneath (lower-mid areas)
    fbm_patch = _fbm(h, w, 101)
    yy = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]  # 0=top of band, 1=bottom (ground!)
    patch_mask = _clamp01((fbm_patch - 0.64) * 9.0) * _clamp01((yy - 0.20) * 2.2)
    brick_tinted = br_c * np.array([0.92, 0.66, 0.56], dtype=np.float32)
    c0 = _mix(c0, brick_tinted, patch_mask)
    n0 = _mix(n0, br_n, patch_mask)
    r0 = _mix(r0, br_r, patch_mask)
    ao0 = _mix(ao0, br_ao * 0.78, patch_mask)
    # Dark lip around peeled plaster edge
    edge_ring = _clamp01(1.0 - np.abs(fbm_patch - 0.64) * 35.0) * _clamp01((yy - 0.20) * 2.2)
    c0 *= (1.0 - 0.35 * edge_ring[..., None])
    ao0 *= (1.0 - 0.28 * edge_ring)

    # Cement patch repairs (slightly cooler flat grey-taupe rectangles)
    rep_mask = np.zeros((h, w), dtype=np.float32)
    rng = np.random.default_rng(707)
    for _ in range(7):
        rx0 = int(rng.integers(40, w - 260))
        ry0 = int(rng.integers(70, h - 180))
        rw = int(rng.integers(110, 240))
        rh = int(rng.integers(60, 135))
        rep_mask[ry0:ry0 + rh, rx0:rx0 + rw] = 0.72
    rep_img = Image.fromarray((rep_mask * 255).astype(np.uint8), mode="L").filter(ImageFilter.GaussianBlur(4.0))
    rep_mask = (np.asarray(rep_img, dtype=np.float32) / 255.0) * (1.0 - patch_mask)
    cement_col = np.array([0.54, 0.53, 0.50], dtype=np.float32) * (0.85 + 0.3 * _fbm(h, w, 131)[..., None])
    c0 = _mix(c0, cement_col, rep_mask * 0.78)
    r0 = _mix(r0, np.full_like(r0, 0.90), rep_mask * 0.7)

    # Monsoon rain streaks from lintel top down
    st0 = _rain_streaks(h, w, 19, 0.58)
    streak_col = np.array([0.24, 0.22, 0.18], dtype=np.float32)
    c0 = _mix(c0, streak_col, st0 * 0.55)
    ao0 *= (1.0 - st0 * 0.28)

    # Strong capillary damp rising band & mossy mud splash at base (bottom 35% of band!)
    damp_wave = _fbm(h, w, 211)
    damp_h = np.clip((yy - 0.56 + (damp_wave - 0.5) * 0.26) * 3.4, 0.0, 1.0)
    damp_col = _mix(
        np.array([0.26, 0.24, 0.19], dtype=np.float32),
        np.array([0.16, 0.19, 0.12], dtype=np.float32),  # subtle algae/moss near drain
        _clamp01((yy - 0.78) * 5.0 * damp_wave),
    )
    c0 = _mix(c0, damp_col, damp_h * 0.76)
    r0 = _mix(r0, np.full_like(r0, 0.52), damp_h * 0.65)  # dampness lowers roughness slightly!
    ao0 *= (1.0 - damp_h * 0.32)

    # Road dust mud flecks right at bottom 15%
    splash = _clamp01((_fbm(h, w, 307) - 0.55) * 5.0) * _clamp01((yy - 0.80) * 6.0)
    c0 = _mix(c0, np.array([0.34, 0.27, 0.19], dtype=np.float32), splash * 0.80)
    r0 = _mix(r0, np.full_like(r0, 0.96), splash * 0.7)

    albedo[0:512] = _clamp01(c0)
    normal[0:512] = _clamp01(n0)
    ao[0:512] = _clamp01(ao0)
    rough[0:512] = _clamp01(r0)

    # ------------------------------------------------------------------
    # BAND 1: py [512, 1024] -> V [0.50, 0.75]
    # Upper floor painted plaster (warm weathered dusty ochre/sandstone)
    # with rain streaks beneath sills, flaking patches, hairline cracks & watermarks
    # ------------------------------------------------------------------
    h, w = 512, SZ
    pp_c = _load_tiled("PaintedPlaster001", "Color", w, h, 4, 1)
    pp_n = _load_tiled("PaintedPlaster001", "NormalGL", w, h, 4, 1, is_normal=True)
    pp_r = _load_tiled("PaintedPlaster001", "Roughness", w, h, 4, 1, default_val=0.86)
    pp_ao = _load_tiled("PaintedPlaster001", "AmbientOcclusion", w, h, 4, 1, default_val=1.0)

    # Normalize PaintedPlaster001 to neutral grayscale grain so our dusty Patna tints read naturally (not bright red!)
    pp_lum = np.mean(pp_c, axis=-1, keepdims=True)
    pp_neutral = _mix(pp_lum, pp_c, np.array(0.18, dtype=np.float32))
    # Subtle horizontal color variation across U so tiled floors don't look cloned!
    u_var = np.linspace(0.0, 1.0, w, dtype=np.float32)[None, :]
    col_a = np.array([0.82, 0.72, 0.56], dtype=np.float32)  # dusty ochre
    col_b = np.array([0.80, 0.76, 0.68], dtype=np.float32)  # faded cream
    col_c = np.array([0.74, 0.62, 0.54], dtype=np.float32)  # muted terracotta-cream
    band_tint = _mix(col_a, col_b, _clamp01((u_var - 0.15) * 3.0))
    band_tint = _mix(band_tint, col_c, _clamp01((u_var - 0.62) * 3.5))
    c1 = pp_neutral * (band_tint * 1.48)
    n1 = pp_n.copy()
    r1 = np.clip(pp_r * 0.94 + 0.08, 0.60, 0.97)
    ao1 = pp_ao.copy()

    # Flaking old paint showing pale chalky plaster + grey cement patches
    flk = _fbm(h, w, 409)
    flk_m = _clamp01((flk - 0.62) * 8.0)
    c1 = _mix(c1, pl_c * np.array([0.62, 0.60, 0.56], dtype=np.float32), flk_m * 0.68)
    n1 = _mix(n1, pl_n, flk_m * 0.5)
    r1 = _mix(r1, np.full_like(r1, 0.93), flk_m * 0.6)

    # Monsoon streaks dripping from cornice/chhajja top AND faint dark lower slab line
    st1 = _rain_streaks(h, w, 83, 0.72)
    c1 = _mix(c1, np.array([0.22, 0.20, 0.17], dtype=np.float32), st1 * 0.58)
    ao1 *= (1.0 - st1 * 0.30)
    yy1 = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]
    bot_drip = _clamp01((yy1 - 0.84) * 6.5) * (0.4 + 0.6 * _fbm(h, w, 421))
    c1 = _mix(c1, np.array([0.26, 0.23, 0.19], dtype=np.float32), bot_drip * 0.52)
    ao1 *= (1.0 - bot_drip * 0.25)

    # Occasional subtle rust-brown drip marks
    rust_st = _rain_streaks(h, w, 97, 0.50)
    rust_mask = _clamp01((rust_st - 0.32) * 4.5)
    c1 = _mix(c1, np.array([0.42, 0.22, 0.12], dtype=np.float32), rust_mask * 0.55)

    albedo[512:1024] = _clamp01(c1)
    normal[512:1024] = _clamp01(n1)
    ao[512:1024] = _clamp01(ao1)
    rough[512:1024] = _clamp01(r1)

    # ------------------------------------------------------------------
    # BAND 2: py [1024, 1392] -> V [0.32, 0.50]
    # Exposed weathered Patna red brick (parapets, stairwell hood, repair dado)
    # ------------------------------------------------------------------
    h, w = 368, SZ
    b2_c = _load_tiled("Bricks059", "Color", w, h, 5, 1)
    b2_n = _load_tiled("Bricks059", "NormalGL", w, h, 5, 1, is_normal=True)
    b2_r = _load_tiled("Bricks059", "Roughness", w, h, 5, 1, default_val=0.92)
    b2_ao = _load_tiled("Bricks059", "AmbientOcclusion", w, h, 5, 1, default_val=0.92)

    c2 = b2_c * np.array([0.96, 0.68, 0.56], dtype=np.float32)
    # White salt efflorescence + soot streaks common on Patna brick parapets
    eff = _clamp01((_fbm(h, w, 503) - 0.64) * 5.0)
    c2 = _mix(c2, np.array([0.78, 0.76, 0.72], dtype=np.float32), eff * 0.48)
    st2 = _rain_streaks(h, w, 61, 0.68)
    c2 = _mix(c2, np.array([0.16, 0.14, 0.12], dtype=np.float32), st2 * 0.58)
    ao2 = b2_ao * (1.0 - st2 * 0.30)

    albedo[1024:1392] = _clamp01(c2)
    normal[1024:1392] = _clamp01(b2_n)
    ao[1024:1392] = _clamp01(ao2)
    rough[1024:1392] = _clamp01(np.clip(b2_r * 0.96 + 0.05, 0.72, 0.98))

    # ------------------------------------------------------------------
    # BAND 3: py [1392, 1680] -> V [0.18, 0.32]
    # Ribbed corrugated steel rolling shutter (faded blue-grey paint, rust, mud)
    # ------------------------------------------------------------------
    h, w = 288, SZ
    cs_c = _load_tiled("CorrugatedSteel005", "Color", w, h, 4, 1)
    cs_n = _load_tiled("CorrugatedSteel005", "NormalGL", w, h, 4, 1, is_normal=True)
    cs_r = _load_tiled("CorrugatedSteel005", "Roughness", w, h, 4, 1, default_val=0.46)
    cs_m = _load_tiled("CorrugatedSteel005", "Metalness", w, h, 4, 1, default_val=0.75)

    # Rotate 90 deg so corrugations run HORIZONTALLY like real Indian rolling shutters!
    sh_c = np.rot90(_load_tiled("CorrugatedSteel005", "Color", h, w, 1, 4), k=1)
    sh_n = np.rot90(_load_tiled("CorrugatedSteel005", "NormalGL", h, w, 1, 4, is_normal=True), k=1)
    # Fix rotated normal X/Y components (rotate 90 CCW: nx' = -ny, ny' = nx)
    nx = sh_n[..., 0] * 2.0 - 1.0
    ny = sh_n[..., 1] * 2.0 - 1.0
    sh_n_fixed = sh_n.copy()
    sh_n_fixed[..., 0] = (-ny) * 0.5 + 0.5
    sh_n_fixed[..., 1] = nx * 0.5 + 0.5
    sh_r = np.rot90(_load_tiled("CorrugatedSteel005", "Roughness", h, w, 1, 4, default_val=0.48), k=1)
    sh_m = np.rot90(_load_tiled("CorrugatedSteel005", "Metalness", h, w, 1, 4, default_val=0.70), k=1)

    c3 = sh_c * np.array([0.48, 0.60, 0.72], dtype=np.float32)  # faded blue-grey rolling shutter paint
    yy3 = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]
    # Add darker horizontal slat seams every 24px
    slat_groove = np.abs(np.sin(np.linspace(0.0, 12.0 * np.pi, h, dtype=np.float32))) ** 0.35
    c3 *= (0.72 + 0.28 * slat_groove[:, None, None])
    # Rust patches + bottom mud splash
    rust3 = _clamp01((_fbm(h, w, 613) - 0.56) * 5.2) * _clamp01((yy3 - 0.22) * 1.8)
    c3 = _mix(c3, np.array([0.38, 0.19, 0.10], dtype=np.float32), rust3 * 0.85)
    m3 = _mix(np.clip(sh_m * 0.78, 0.25, 0.82), np.full_like(sh_m, 0.18), rust3)
    r3 = _mix(np.clip(sh_r * 0.90 + 0.14, 0.38, 0.85), np.full_like(sh_r, 0.88), rust3)
    mud3 = _clamp01((yy3 - 0.74) * 4.0) * (0.5 + 0.5 * _fbm(h, w, 631))
    c3 = _mix(c3, np.array([0.28, 0.22, 0.16], dtype=np.float32), mud3 * 0.78)
    m3 = _mix(m3, np.zeros_like(m3), mud3)
    r3 = _mix(r3, np.full_like(r3, 0.95), mud3)
    # Grime streak from top shutter hood box
    top_grime = _clamp01((0.18 - yy3) * 6.0)
    c3 *= (1.0 - 0.42 * top_grime[..., None])

    albedo[1392:1680] = _clamp01(c3)
    normal[1392:1680] = _clamp01(sh_n_fixed)
    ao[1392:1680] = _clamp01(0.65 + 0.35 * slat_groove[:, None]) * (1.0 - 0.35 * top_grime)
    rough[1392:1680] = _clamp01(r3)
    metal[1392:1680] = _clamp01(m3)

    # ------------------------------------------------------------------
    # BAND 4: py [1680, 1888] -> V [0.08, 0.18]
    # Weathered reinforced concrete trim / cornice / chhajja / coping
    # ------------------------------------------------------------------
    h, w = 208, SZ
    cn_c = _load_tiled("Concrete034", "Color", w, h, 4, 1)
    cn_n = _load_tiled("Concrete034", "NormalGL", w, h, 4, 1, is_normal=True)
    cn_r = _load_tiled("Concrete034", "Roughness", w, h, 4, 1, default_val=0.88)
    cn_ao = _load_tiled("Concrete034", "AmbientOcclusion", w, h, 4, 1, default_val=0.95)

    c4 = cn_c * np.array([0.82, 0.80, 0.76], dtype=np.float32)
    yy4 = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]
    st4 = _rain_streaks(h, w, 47, 0.76)
    c4 = _mix(c4, np.array([0.20, 0.19, 0.16], dtype=np.float32), st4 * 0.62)
    edge_soot = _clamp01((yy4 - 0.78) * 5.0) * (0.4 + 0.6 * _fbm(h, w, 719))
    c4 = _mix(c4, np.array([0.19, 0.18, 0.15], dtype=np.float32), edge_soot * 0.65)
    # Rebar drip stain
    rebar = _clamp01((_rain_streaks(h, w, 137, 0.85) - 0.48) * 5.0)
    c4 = _mix(c4, np.array([0.44, 0.21, 0.11], dtype=np.float32), rebar * 0.72)

    albedo[1680:1888] = _clamp01(c4)
    normal[1680:1888] = _clamp01(cn_n)
    ao[1680:1888] = _clamp01(cn_ao * (1.0 - st4 * 0.28 - edge_soot * 0.24))
    rough[1680:1888] = _clamp01(np.clip(cn_r * 0.96 + 0.06, 0.70, 0.98))

    # ------------------------------------------------------------------
    # BAND 5: py [1888, 2048] -> V [0.00, 0.08]
    # 4 equal utility swatches across U
    # ------------------------------------------------------------------
    h, sw = 160, SZ // 4
    fb_u = _fbm(h, sw, 809)

    # U [0.00, 0.25]: Rusted dark iron grille/railing metal
    iron_c = _mix(
        np.array([0.14, 0.15, 0.17], dtype=np.float32),
        np.array([0.38, 0.18, 0.10], dtype=np.float32),
        _clamp01((fb_u - 0.48) * 3.8),
    )
    albedo[1888:2048, 0:sw] = iron_c
    rough[1888:2048, 0:sw] = _mix(np.full((h, sw), 0.46), np.full((h, sw), 0.88), _clamp01((fb_u - 0.48) * 3.8))
    metal[1888:2048, 0:sw] = _mix(np.full((h, sw), 0.84), np.full((h, sw), 0.22), _clamp01((fb_u - 0.48) * 3.8))

    # U [0.25, 0.50]: Sun-faded weathered blue HDPE water tank plastic (Sintex style)
    yy5 = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]
    tank_dust = _clamp01((_fbm(h, sw, 829) - 0.45) * 2.2)
    tank_c = _mix(
        np.array([0.10, 0.34, 0.62], dtype=np.float32),
        np.array([0.30, 0.44, 0.58], dtype=np.float32),  # chalky sun fade & dust
        tank_dust * 0.55 + _clamp01((0.35 - yy5) * 3.0) * 0.35,
    )
    # Dark grime collar near bottom
    tank_c = _mix(tank_c, np.array([0.12, 0.16, 0.18], dtype=np.float32), _clamp01((yy5 - 0.78) * 5.0) * 0.70)
    albedo[1888:2048, sw:2 * sw] = _clamp01(tank_c)
    rough[1888:2048, sw:2 * sw] = np.clip(0.42 + 0.30 * tank_dust, 0.36, 0.78)
    metal[1888:2048, sw:2 * sw] = 0.04

    # U [0.50, 0.75]: Faded painted corrugated tin awning sheet (teal/weathered steel + rust)
    aw_c = _load_tiled("CorrugatedSteel005", "Color", sw, h, 2, 1) * np.array([0.32, 0.58, 0.62], dtype=np.float32)
    aw_n = _load_tiled("CorrugatedSteel005", "NormalGL", sw, h, 2, 1, is_normal=True)
    aw_rust = _clamp01((_fbm(h, sw, 853) - 0.52) * 4.2)
    aw_c = _mix(aw_c, np.array([0.42, 0.20, 0.10], dtype=np.float32), aw_rust * 0.85)
    albedo[1888:2048, 2 * sw:3 * sw] = _clamp01(aw_c)
    normal[1888:2048, 2 * sw:3 * sw] = _clamp01(aw_n)
    rough[1888:2048, 2 * sw:3 * sw] = _mix(np.full((h, sw), 0.52), np.full((h, sw), 0.88), aw_rust)
    metal[1888:2048, 2 * sw:3 * sw] = _mix(np.full((h, sw), 0.68), np.full((h, sw), 0.16), aw_rust)

    # U [0.75, 1.00]: Aged dark teak wood door/window frame w/ vertical grain & dust
    wood_g = _smooth_noise(h, sw, 96, 6, 877)
    wood_c = _mix(
        np.array([0.24, 0.14, 0.08], dtype=np.float32),
        np.array([0.38, 0.24, 0.14], dtype=np.float32),
        wood_g,
    )
    wood_c = _mix(wood_c, np.array([0.34, 0.31, 0.26], dtype=np.float32), _clamp01((fb_u - 0.62) * 3.0) * 0.45)
    albedo[1888:2048, 3 * sw:4 * sw] = _clamp01(wood_c)
    rough[1888:2048, 3 * sw:4 * sw] = np.clip(0.76 + 0.16 * (1.0 - wood_g), 0.65, 0.94)
    metal[1888:2048, 3 * sw:4 * sw] = 0.0

    # Save atlas maps
    Image.fromarray((albedo * 255.0).astype(np.uint8), mode="RGB").save(os.path.join(OUT_DIR, "patna_trim_albedo.png"))
    Image.fromarray((normal * 255.0).astype(np.uint8), mode="RGB").save(os.path.join(OUT_DIR, "patna_trim_normal.png"))
    orm = np.stack([ao, rough, metal], axis=-1)
    Image.fromarray((np.clip(orm, 0.0, 1.0) * 255.0).astype(np.uint8), mode="RGB").save(os.path.join(OUT_DIR, "patna_trim_orm.png"))
    print(f"[OK] Wrote 2048x2048 trim sheet PBR maps to {OUT_DIR}")


def _load_font(size: int, bold: bool = True):
    candidates = [
        r"C:\Windows\Fonts\NirmalaB.ttf" if bold else r"C:\Windows\Fonts\Nirmala.ttf",
        r"C:\Windows\Fonts\arialbd.ttf" if bold else r"C:\Windows\Fonts\arial.ttf",
        r"C:\Windows\Fonts\calibrib.ttf",
    ]
    for p in candidates:
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def _build_glass_and_signboards():
    """1024x512 utility texture (Material #2):
       Left half  U [0.0, 0.5] : dusty recessed window glass + interior depth + dusk warm glow
       Right half U [0.5, 1.0] : 4 invented Patna weathered shop signboards stacked in V
    """
    W, H = 1024, 512
    img = Image.new("RGB", (W, H), (28, 38, 52))
    emit = Image.new("RGB", (W, H), (0, 0, 0))
    d_col = ImageDraw.Draw(img)
    d_em = ImageDraw.Draw(emit)

    # Left half: dusty dark recessed window glass with warm curtain / room interior gradient
    gw = W // 2
    glass_arr = np.zeros((H, gw, 3), dtype=np.float32)
    yy = np.linspace(0.0, 1.0, H, dtype=np.float32)[:, None]
    xx = np.linspace(0.0, 1.0, gw, dtype=np.float32)[None, :]
    n = _fbm(H, gw, 911)
    # Cool sky tint upper, darker interior lower, subtle dust rim
    base_top = np.array([0.16, 0.24, 0.34], dtype=np.float32)
    base_bot = np.array([0.07, 0.09, 0.12], dtype=np.float32)
    g = _mix(base_top, base_bot, yy)
    # Subtle soft curtain fold / room glow in lower half for dusk
    curtain = 0.5 + 0.5 * np.sin(xx * 26.0 + n * 2.0)
    g = g + np.array([0.08, 0.06, 0.03], dtype=np.float32) * curtain[..., None] * np.clip(yy * 1.4, 0.0, 1.0)[..., None]
    # Dust rim
    rim = np.maximum(np.maximum(1.0 - yy * 8.0, (yy - 0.86) * 8.0), np.maximum(1.0 - xx * 10.0, (xx - 0.90) * 10.0))
    rim = np.clip(rim, 0.0, 1.0)
    g = _mix(g, np.array([0.28, 0.24, 0.18], dtype=np.float32), rim * 0.65)
    img.paste(Image.fromarray((np.clip(g, 0.0, 1.0) * 255.0).astype(np.uint8), mode="RGB"), (0, 0))

    # Emissive glass interior (warm tungsten glow behind glass for dusk renders!)
    eg = np.zeros((H, gw, 3), dtype=np.float32)
    glow_mask = np.clip((1.0 - np.abs(xx - 0.5) * 1.65), 0.0, 1.0) * np.clip((1.0 - np.abs(yy - 0.55) * 1.4), 0.0, 1.0)
    eg[..., 0] = glow_mask * (0.95 * (0.65 + 0.35 * curtain))
    eg[..., 1] = glow_mask * (0.62 * (0.65 + 0.35 * curtain))
    eg[..., 2] = glow_mask * (0.28 * (0.65 + 0.35 * curtain))
    emit.paste(Image.fromarray((np.clip(eg, 0.0, 1.0) * 255.0).astype(np.uint8), mode="RGB"), (0, 0))

    # Right half: 4 invented Patna weathered shop signboards stacked vertically (each 512x128)
    signs = [
        ("VERMA KIRANA", "General Store • Kadamkuan", (24, 52, 112), (246, 204, 48), (240, 240, 232)),
        ("SHARMA HARDWARE", "Paints • Pipes • Tools", (148, 34, 30), (246, 238, 212), (250, 204, 92)),
        ("KADAMKUAN MEDICAL", "Chemist & Druggist", (22, 92, 54), (246, 248, 242), (214, 240, 206)),
        ("GUPTA STATIONERS", "Books • Xerox • Forms", (184, 134, 26), (32, 34, 42), (56, 38, 24)),
    ]
    f_title = _load_font(36, bold=True)
    f_sub = _load_font(21, bold=False)
    for i, (title, sub, bg, fg, fg2) in enumerate(signs):
        y0 = i * 128
        d_col.rectangle([gw, y0, W, y0 + 128], fill=bg)
        # Inner painted border
        d_col.rectangle([gw + 8, y0 + 8, W - 8, y0 + 120], outline=fg2, width=3)
        d_col.text((gw + 24, y0 + 22), title, fill=fg, font=f_title)
        d_col.text((gw + 26, y0 + 78), sub, fill=fg2, font=f_sub)
        # Slight backlit signboard emission at dusk
        d_em.rectangle([gw + 10, y0 + 10, W - 10, y0 + 118], fill=(int(bg[0] * 0.45 + fg[0] * 0.25), int(bg[1] * 0.45 + fg[1] * 0.25), int(bg[2] * 0.45 + fg[2] * 0.20)))
        d_em.text((gw + 28, y0 + 20), title, fill=(int(fg[0] * 0.9), int(fg[1] * 0.85), int(fg[2] * 0.72)), font=f_title)

    # Weather the signboard half with subtle dust, rain grime & peeling corner noise
    arr_s = np.asarray(img, dtype=np.float32) / 255.0
    sub_s = arr_s[:, gw:W, :]
    n_s = _fbm(H, W - gw, 977)
    st_s = _rain_streaks(H, W - gw, 991, 0.45)
    sub_s = _mix(sub_s, np.array([0.30, 0.27, 0.22], dtype=np.float32), st_s * 0.42 + np.clip((n_s - 0.62) * 2.5, 0.0, 0.35))
    arr_s[:, gw:W, :] = _clamp01(sub_s)
    Image.fromarray((arr_s * 255.0).astype(np.uint8), mode="RGB").save(os.path.join(OUT_DIR, "patna_glass_sign.png"))
    emit.save(os.path.join(OUT_DIR, "patna_glass_sign_emit.png"))
    print(f"[OK] Wrote 1024x512 glass+signboard maps to {OUT_DIR}")


if __name__ == "__main__":
    _build_trim_sheet()
    _build_glass_and_signboards()
