"""Step 1A.1 Revised Shared Weathered Patna Modular Trim Sheet Atlas.

Key fixes from Step 1A review:
  - Plaster & concrete DO NOT read as wood: vertical streak strength cut by ~80%!
  - Uses isotropic patchy monsoon grime (capillary damp base, moss near drain,
    slab-edge soot, sill drips, feathered cement patch repairs, peeled brick spots).
  - Composites HarfBuzz-shaped Hindi (Devanagari) & Hinglish signboards rendered
    by Godot 4.8 (tools/textures/render_hindi_signs.gd) so all matras & conjuncts
    render cleanly!
  - Adds a crisp shop interior warm LED light strip at bottom of the glass area
    for the new open-shop variant.

UV layout (Blender V=0 bottom, V=1 top):
  py [   0,  512] => V [0.75, 1.00] : Band 0 - Lower plaster (matte lime + damp base + brick peel)
  py [ 512, 1024] => V [0.50, 0.75] : Band 1 - Upper neutral plaster (vertex-tinted per building!)
  py [1024, 1392] => V [0.32, 0.50] : Band 2 - Exposed Patna red terracotta brick + efflorescence
  py [1392, 1680] => V [0.18, 0.32] : Band 3 - Ribbed rolling shutter (faded blue-grey + rust/mud)
  py [1680, 1888] => V [0.08, 0.18] : Band 4 - Matte troweled concrete trim / chhajja / coping
  py [1888, 2048] => V [0.00, 0.08] : Band 5 - 4 utility swatches across U:
      U [0.00, 0.25] rusted dark iron | U [0.25, 0.50] faded blue HDPE tank
      U [0.50, 0.75] faded teal corrugated tin | U [0.75, 1.00] aged dark teak wood
"""

import os
import numpy as np
from PIL import Image, ImageFilter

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
    img = img.convert("RGB") if (suffix == "Color" or is_normal) else img.convert("L")
    tw = max(w // repeat_x, 1)
    th = max(h // repeat_y, 1)
    tile = img.resize((tw, th), Image.Resampling.LANCZOS)
    canvas = Image.new(img.mode, (w, h))
    for iy in range(repeat_y + 1):
        for ix in range(repeat_x + 1):
            canvas.paste(tile, (ix * tw, iy * th))
    return np.asarray(canvas, dtype=np.float32) / 255.0


def _smooth_noise(h: int, w: int, scale_y: int, scale_x: int, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    gh = max(h // scale_y, 2)
    gw = max(w // scale_x, 2)
    small = rng.random((gh, gw), dtype=np.float32)
    img = Image.fromarray((small * 255.0).astype(np.uint8), mode="L").resize((w, h), Image.Resampling.BICUBIC)
    return np.asarray(img, dtype=np.float32) / 255.0


def _fbm_iso(h: int, w: int, seed: int) -> np.ndarray:
    """Isotropic multi-octave blotch noise (no directional wood-like stretching!)."""
    n = np.zeros((h, w), dtype=np.float32)
    n += 0.44 * _smooth_noise(h, w, 128, 128, seed)
    n += 0.28 * _smooth_noise(h, w, 56, 56, seed + 17)
    n += 0.16 * _smooth_noise(h, w, 24, 24, seed + 31)
    n += 0.08 * _smooth_noise(h, w, 10, 10, seed + 53)
    n += 0.04 * _smooth_noise(h, w, 4, 4, seed + 71)
    return np.clip(n, 0.0, 1.0)


def _subtle_edge_drip(h: int, w: int, seed: int, max_strength: float = 0.16) -> np.ndarray:
    """Very soft, patchy edge-only rainwater stains near top slab edge (never wood stripes!)."""
    patch = _fbm_iso(h, w, seed)
    drift = _smooth_noise(h, w, 160, 48, seed + 19)
    y_env = np.clip((1.0 - np.linspace(0.0, 1.0, h, dtype=np.float32)) ** 2.6, 0.0, 1.0)[:, None]
    mask = np.clip((patch * 0.6 + drift * 0.4 - 0.46) * 2.1, 0.0, 1.0) * y_env
    return np.clip(mask * max_strength, 0.0, max_strength)


def _clamp01(a: np.ndarray) -> np.ndarray:
    return np.clip(a, 0.0, 1.0)


def _mix(a, b, t):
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


def _neutralize_normal_strength(nrm: np.ndarray, strength: float) -> np.ndarray:
    out = nrm.copy()
    out[..., 0] = 0.5 + (nrm[..., 0] - 0.5) * strength
    out[..., 1] = 0.5 + (nrm[..., 1] - 0.5) * strength
    return _clamp01(out)


def _build_trim_sheet():
    os.makedirs(OUT_DIR, exist_ok=True)
    albedo = np.zeros((SZ, SZ, 3), dtype=np.float32)
    normal = np.zeros((SZ, SZ, 3), dtype=np.float32)
    normal[..., 0] = 0.5
    normal[..., 1] = 0.5
    normal[..., 2] = 1.0
    ao = np.ones((SZ, SZ), dtype=np.float32)
    rough = np.full((SZ, SZ), 0.88, dtype=np.float32)
    metal = np.zeros((SZ, SZ), dtype=np.float32)

    # ------------------------------------------------------------------
    # BAND 0: py [0, 512] -> V [0.75, 1.00]
    # Matte lime plaster (neutral pale cream base so per-building vertex
    # tints work cleanly!) + patchy damp rising base + moss + brick peel
    # ------------------------------------------------------------------
    h, w = 512, SZ
    pl_c_raw = _load_tiled("Plaster001", "Color", w, h, 4, 1)
    pl_c_rot = np.rot90(_load_tiled("Plaster001", "Color", h, w, 1, 4), k=1)
    pl_c = 0.5 * pl_c_raw + 0.5 * pl_c_rot
    pl_lum = np.mean(pl_c, axis=-1, keepdims=True)
    pl_neu = _mix(pl_lum, pl_c, 0.16)
    pl_n_raw = _load_tiled("Plaster001", "NormalGL", w, h, 4, 1, is_normal=True)
    pl_n_rot = np.rot90(_load_tiled("Plaster001", "NormalGL", h, w, 1, 4, is_normal=True), k=1)
    pl_n = _neutralize_normal_strength(0.5 * pl_n_raw + 0.5 * pl_n_rot, 0.38)
    pl_r = _load_tiled("Plaster001", "Roughness", w, h, 4, 1, default_val=0.90)
    pl_ao = _load_tiled("Plaster001", "AmbientOcclusion", w, h, 4, 1, default_val=1.0)
    br_c = _load_tiled("Bricks059", "Color", w, h, 4, 1)
    br_n = _load_tiled("Bricks059", "NormalGL", w, h, 4, 1, is_normal=True)
    br_r = _load_tiled("Bricks059", "Roughness", w, h, 4, 1, default_val=0.92)
    br_ao = _load_tiled("Bricks059", "AmbientOcclusion", w, h, 4, 1, default_val=0.92)

    # Clean warm off-white plaster grain (subtle blotchy patina, ZERO vertical barcode lines)
    c0 = pl_neu * np.array([0.92, 0.89, 0.83], dtype=np.float32) * 1.12
    blotch0 = _fbm_iso(h, w, 11)
    c0 *= (0.90 + 0.16 * blotch0[..., None])
    n0 = pl_n.copy()
    r0 = np.clip(pl_r * 0.94 + 0.10, 0.72, 0.98)
    ao0 = pl_ao.copy()

    # Soft feathered cement patch repairs (irregular blotches, no boxy rectangles)
    rep_blob = _clamp01((_fbm_iso(h, w, 131) - 0.62) * 6.5) * _clamp01((_fbm_iso(h, w, 149) - 0.35) * 3.0)
    c0 = _mix(c0, np.array([0.58, 0.57, 0.54], dtype=np.float32) * (0.90 + 0.18 * blotch0[..., None]), rep_blob * 0.72)
    r0 = _mix(r0, np.full_like(r0, 0.93), rep_blob * 0.6)

    # Subtle patchy peeled plaster exposing tiny brick specks away from pillar U=0 edge
    yy = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]  # 0=top, 1=bottom (ground)
    fbm_patch = _fbm_iso(h, w, 101)
    u_fade = np.clip(np.sin(np.linspace(0.0, 2.0 * np.pi, w, dtype=np.float32)) ** 2, 0.0, 1.0)[None, :]
    patch_mask = _clamp01((fbm_patch - 0.78) * 9.0) * _clamp01((yy - 0.45) * 2.5) * u_fade * 0.55
    brick_tinted = br_c * np.array([0.82, 0.58, 0.48], dtype=np.float32)
    c0 = _mix(c0, brick_tinted, patch_mask)
    n0 = _mix(n0, br_n, patch_mask)
    r0 = _mix(r0, br_r, patch_mask)
    ao0 = _mix(ao0, br_ao * 0.86, patch_mask)
    edge_ring = _clamp01(1.0 - np.abs(fbm_patch - 0.78) * 32.0) * _clamp01((yy - 0.45) * 2.5) * u_fade * 0.45
    c0 *= (1.0 - 0.16 * edge_ring[..., None])

    # Gentle top lintel dampness (patchy, NOT wood-like stripes!)
    top_d = _subtle_edge_drip(h, w, 23, max_strength=0.22)
    c0 = _mix(c0, np.array([0.30, 0.28, 0.24], dtype=np.float32), top_d)
    ao0 *= (1.0 - top_d * 0.35)

    # Strong patchy capillary damp rising base + mossy algae + road dust splash (bottom 34%)
    damp_wave = _fbm_iso(h, w, 211)
    damp_h = np.clip((yy - 0.60 + (damp_wave - 0.5) * 0.28) * 3.8, 0.0, 1.0)
    moss_m = _clamp01((yy - 0.78) * 5.0) * _clamp01((_fbm_iso(h, w, 229) - 0.44) * 3.0)
    damp_col = _mix(
        np.array([0.32, 0.29, 0.24], dtype=np.float32),
        np.array([0.20, 0.23, 0.15], dtype=np.float32),
        moss_m,
    )
    c0 = _mix(c0, damp_col, damp_h * 0.76)
    r0 = _mix(r0, np.full_like(r0, 0.66), damp_h * 0.65)
    ao0 *= (1.0 - damp_h * 0.28)

    splash = _clamp01((_fbm_iso(h, w, 307) - 0.56) * 5.0) * _clamp01((yy - 0.84) * 7.0)
    c0 = _mix(c0, np.array([0.38, 0.31, 0.23], dtype=np.float32), splash * 0.72)
    r0 = _mix(r0, np.full_like(r0, 0.96), splash * 0.7)

    albedo[0:512] = _clamp01(c0)
    normal[0:512] = _clamp01(n0)
    ao[0:512] = _clamp01(ao0)
    rough[0:512] = _clamp01(r0)

    # ------------------------------------------------------------------
    # BAND 1: py [512, 1024] -> V [0.50, 0.75]
    # Upper matte stucco plaster (neutral pale base -> vertex-colored
    # cleanly per building into cream / ochre / dusty rose-terracotta!)
    # Isotropic patchy grime ONLY near top slab edge & bottom sill line.
    # ------------------------------------------------------------------
    h, w = 512, SZ
    # Cross-blend original + 90-degree rotated PaintedPlaster001 to eliminate ALL directional brush/wood grain!
    pp_c_raw = _load_tiled("PaintedPlaster001", "Color", w, h, 4, 1)
    pp_c_rot = np.rot90(_load_tiled("PaintedPlaster001", "Color", h, w, 1, 4), k=1)
    pp_c = 0.5 * pp_c_raw + 0.5 * pp_c_rot
    pp_lum = np.mean(pp_c, axis=-1, keepdims=True)
    # Pure neutral lime-stucco luminance so ochre/cream/terracotta vertex tints read as matte plaster!
    pp_neu = _mix(pp_lum, pp_c, 0.03)
    # Soften high-frequency vertical noise in normal map too (isotropic cross-blend)
    pp_n_raw = _load_tiled("PaintedPlaster001", "NormalGL", w, h, 4, 1, is_normal=True)
    pp_n_rot = np.rot90(_load_tiled("PaintedPlaster001", "NormalGL", h, w, 1, 4, is_normal=True), k=1)
    pp_n = _neutralize_normal_strength(0.5 * pp_n_raw + 0.5 * pp_n_rot, 0.34)
    pp_r = _load_tiled("PaintedPlaster001", "Roughness", w, h, 4, 1, default_val=0.90)
    pp_ao = _load_tiled("PaintedPlaster001", "AmbientOcclusion", w, h, 4, 1, default_val=1.0)

    # Matte warm off-white stucco grain (subtle isotropic blotches, ZERO vertical streaks or brush lines!)
    blotch1 = _fbm_iso(h, w, 401)
    c1 = np.clip(pp_neu * 1.46, 0.0, 1.0) * (0.93 + 0.11 * blotch1[..., None])
    n1 = pp_n.copy()
    r1 = np.clip(pp_r * 0.90 + 0.14, 0.82, 0.98)
    ao1 = pp_ao.copy()

    # Soft chalky peeling/repair patches (isotropic!)
    flk = _fbm_iso(h, w, 409)
    flk_m = _clamp01((flk - 0.65) * 7.5)
    c1 = _mix(c1, np.array([0.62, 0.60, 0.56], dtype=np.float32), flk_m * 0.58)
    r1 = _mix(r1, np.full_like(r1, 0.95), flk_m * 0.5)

    # Patchy slab-edge grime at top & sill-line dampness at bottom (ZERO full-height stripes!)
    yy1 = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]
    top_grime1 = _subtle_edge_drip(h, w, 83, max_strength=0.26)
    bot_grime1 = _clamp01((yy1 - 0.80) * 5.0) * _clamp01((_fbm_iso(h, w, 421) - 0.35) * 1.8) * 0.34
    grime_col = np.array([0.30, 0.27, 0.22], dtype=np.float32)
    c1 = _mix(c1, grime_col, np.maximum(top_grime1, bot_grime1))
    ao1 *= (1.0 - np.maximum(top_grime1, bot_grime1) * 0.45)

    albedo[512:1024] = _clamp01(c1)
    normal[512:1024] = _clamp01(n1)
    ao[512:1024] = _clamp01(ao1)
    rough[512:1024] = _clamp01(r1)

    # ------------------------------------------------------------------
    # BAND 2: py [1024, 1392] -> V [0.32, 0.50]
    # Exposed weathered Patna red terracotta brick + patchy salt efflorescence
    # ------------------------------------------------------------------
    h, w = 368, SZ
    b2_c = _load_tiled("Bricks059", "Color", w, h, 5, 1)
    b2_n = _load_tiled("Bricks059", "NormalGL", w, h, 5, 1, is_normal=True)
    b2_r = _load_tiled("Bricks059", "Roughness", w, h, 5, 1, default_val=0.92)
    b2_ao = _load_tiled("Bricks059", "AmbientOcclusion", w, h, 5, 1, default_val=0.92)

    c2 = b2_c * np.array([0.92, 0.65, 0.54], dtype=np.float32)
    eff = _clamp01((_fbm_iso(h, w, 503) - 0.64) * 5.2)
    c2 = _mix(c2, np.array([0.78, 0.76, 0.72], dtype=np.float32), eff * 0.45)
    # Soft patchy coping soot near top & base dampness (NO vertical stripes)
    yy2 = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]
    edge2 = np.maximum(_subtle_edge_drip(h, w, 61, 0.24), _clamp01((yy2 - 0.80) * 5.0) * _fbm_iso(h, w, 521) * 0.28)
    c2 = _mix(c2, np.array([0.18, 0.16, 0.13], dtype=np.float32), edge2)
    ao2 = b2_ao * (1.0 - edge2 * 0.35)

    albedo[1024:1392] = _clamp01(c2)
    normal[1024:1392] = _clamp01(b2_n)
    ao[1024:1392] = _clamp01(ao2)
    rough[1024:1392] = _clamp01(np.clip(b2_r * 0.96 + 0.05, 0.74, 0.98))

    # ------------------------------------------------------------------
    # BAND 3: py [1392, 1680] -> V [0.18, 0.32]
    # Ribbed corrugated steel rolling shutter (horizontal slats + rust/mud)
    # ------------------------------------------------------------------
    h, w = 288, SZ
    sh_c = np.rot90(_load_tiled("CorrugatedSteel005", "Color", h, w, 1, 4), k=1)
    sh_n = np.rot90(_load_tiled("CorrugatedSteel005", "NormalGL", h, w, 1, 4, is_normal=True), k=1)
    nx = sh_n[..., 0] * 2.0 - 1.0
    ny = sh_n[..., 1] * 2.0 - 1.0
    sh_n_fixed = sh_n.copy()
    sh_n_fixed[..., 0] = (-ny) * 0.5 + 0.5
    sh_n_fixed[..., 1] = nx * 0.5 + 0.5
    sh_r = np.rot90(_load_tiled("CorrugatedSteel005", "Roughness", h, w, 1, 4, default_val=0.48), k=1)
    sh_m = np.rot90(_load_tiled("CorrugatedSteel005", "Metalness", h, w, 1, 4, default_val=0.70), k=1)

    c3 = sh_c * np.array([0.52, 0.64, 0.76], dtype=np.float32)
    yy3 = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]
    slat_groove = np.abs(np.sin(np.linspace(0.0, 12.0 * np.pi, h, dtype=np.float32))) ** 0.35
    c3 *= (0.74 + 0.26 * slat_groove[:, None, None])
    rust3 = _clamp01((_fbm_iso(h, w, 613) - 0.58) * 5.0) * _clamp01((yy3 - 0.25) * 1.8)
    c3 = _mix(c3, np.array([0.40, 0.20, 0.11], dtype=np.float32), rust3 * 0.80)
    m3 = _mix(np.clip(sh_m * 0.74, 0.25, 0.78), np.full_like(sh_m, 0.16), rust3)
    r3 = _mix(np.clip(sh_r * 0.90 + 0.14, 0.40, 0.84), np.full_like(sh_r, 0.88), rust3)
    mud3 = _clamp01((yy3 - 0.74) * 4.0) * (0.45 + 0.55 * _fbm_iso(h, w, 631))
    c3 = _mix(c3, np.array([0.30, 0.24, 0.17], dtype=np.float32), mud3 * 0.72)
    m3 = _mix(m3, np.zeros_like(m3), mud3)
    r3 = _mix(r3, np.full_like(r3, 0.95), mud3)
    top_g3 = _clamp01((0.16 - yy3) * 6.0)
    c3 *= (1.0 - 0.32 * top_g3[..., None])

    albedo[1392:1680] = _clamp01(c3)
    normal[1392:1680] = _clamp01(sh_n_fixed)
    ao[1392:1680] = _clamp01(0.68 + 0.32 * slat_groove[:, None]) * (1.0 - 0.25 * top_g3)
    rough[1392:1680] = _clamp01(r3)
    metal[1392:1680] = _clamp01(m3)

    # ------------------------------------------------------------------
    # BAND 4: py [1680, 1888] -> V [0.08, 0.18]
    # Matte poured grey concrete (NO vertical wood-grain streaks!)
    # Isotropic subtle mottling + soft edge dampness + faint rust spot.
    # ------------------------------------------------------------------
    h, w = 208, SZ
    cn_c = _load_tiled("Concrete034", "Color", w, h, 8, 1)
    cn_n = _neutralize_normal_strength(_load_tiled("Concrete034", "NormalGL", w, h, 8, 1, is_normal=True), 0.50)
    cn_r = _load_tiled("Concrete034", "Roughness", w, h, 8, 1, default_val=0.90)
    cn_ao = _load_tiled("Concrete034", "AmbientOcclusion", w, h, 8, 1, default_val=0.96)

    blotch4 = _fbm_iso(h, w, 701)
    c4 = cn_c * np.array([0.82, 0.80, 0.77], dtype=np.float32) * (0.90 + 0.14 * blotch4[..., None])
    yy4 = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]
    # Soft patchy edge darkening near underside drip edge ONLY (zero sharp spikes/stripes!)
    edge_d4 = _clamp01((yy4 - 0.72) * 3.6) * _clamp01((_fbm_iso(h, w, 719) - 0.32) * 1.8) * 0.34
    top_d4 = _clamp01((0.20 - yy4) * 5.0) * _fbm_iso(h, w, 733) * 0.18
    c4 = _mix(c4, np.array([0.28, 0.27, 0.24], dtype=np.float32), np.maximum(edge_d4, top_d4))
    # Subtle rare rust spot near edge
    rust4 = _clamp01((_fbm_iso(h, w, 751) - 0.74) * 6.0) * _clamp01((0.35 - yy4) * 3.0)
    c4 = _mix(c4, np.array([0.44, 0.24, 0.14], dtype=np.float32), rust4 * 0.48)

    albedo[1680:1888] = _clamp01(c4)
    normal[1680:1888] = _clamp01(cn_n)
    ao[1680:1888] = _clamp01(cn_ao * (1.0 - np.maximum(edge_d4, top_d4) * 0.40))
    rough[1680:1888] = _clamp01(np.clip(cn_r * 0.94 + 0.08, 0.78, 0.98))

    # ------------------------------------------------------------------
    # BAND 5: py [1888, 2048] -> V [0.00, 0.08]
    # 4 utility swatches across U
    # ------------------------------------------------------------------
    h, sw = 160, SZ // 4
    fb_u = _fbm_iso(h, sw, 809)

    # U [0.00, 0.25]: Rusted dark iron grille/railing metal
    iron_m = _clamp01((fb_u - 0.48) * 3.6)
    albedo[1888:2048, 0:sw] = _mix(np.array([0.14, 0.15, 0.17]), np.array([0.38, 0.18, 0.10]), iron_m)
    rough[1888:2048, 0:sw] = _mix(np.full((h, sw), 0.46), np.full((h, sw), 0.88), iron_m)
    metal[1888:2048, 0:sw] = _mix(np.full((h, sw), 0.84), np.full((h, sw), 0.22), iron_m)

    # U [0.25, 0.50]: Sun-faded blue HDPE water tank plastic (also doubles for shop goods jars!)
    yy5 = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]
    tank_dust = _clamp01((_fbm_iso(h, sw, 829) - 0.45) * 2.2)
    tank_c = _mix(np.array([0.10, 0.34, 0.62]), np.array([0.30, 0.44, 0.58]), tank_dust * 0.55 + _clamp01((0.35 - yy5) * 3.0) * 0.35)
    tank_c = _mix(tank_c, np.array([0.12, 0.16, 0.18]), _clamp01((yy5 - 0.78) * 5.0) * 0.65)
    albedo[1888:2048, sw:2 * sw] = _clamp01(tank_c)
    rough[1888:2048, sw:2 * sw] = np.clip(0.42 + 0.30 * tank_dust, 0.36, 0.78)
    metal[1888:2048, sw:2 * sw] = 0.04

    # U [0.50, 0.75]: Faded painted teal corrugated tin awning + subtle rust
    aw_c = _load_tiled("CorrugatedSteel005", "Color", sw, h, 2, 1) * np.array([0.34, 0.58, 0.62], dtype=np.float32)
    aw_n = _load_tiled("CorrugatedSteel005", "NormalGL", sw, h, 2, 1, is_normal=True)
    aw_rust = _clamp01((_fbm_iso(h, sw, 853) - 0.54) * 4.2)
    aw_c = _mix(aw_c, np.array([0.42, 0.21, 0.11]), aw_rust * 0.78)
    albedo[1888:2048, 2 * sw:3 * sw] = _clamp01(aw_c)
    normal[1888:2048, 2 * sw:3 * sw] = _clamp01(aw_n)
    rough[1888:2048, 2 * sw:3 * sw] = _mix(np.full((h, sw), 0.54), np.full((h, sw), 0.88), aw_rust)
    metal[1888:2048, 2 * sw:3 * sw] = _mix(np.full((h, sw), 0.64), np.full((h, sw), 0.16), aw_rust)

    # U [0.75, 1.00]: Aged dark teak wood (ONLY doors, window frames, counter & shelves!)
    wood_g = _smooth_noise(h, sw, 96, 6, 877)
    wood_c = _mix(np.array([0.24, 0.14, 0.08]), np.array([0.38, 0.24, 0.14]), wood_g)
    wood_c = _mix(wood_c, np.array([0.34, 0.31, 0.26]), _clamp01((fb_u - 0.62) * 3.0) * 0.42)
    albedo[1888:2048, 3 * sw:4 * sw] = _clamp01(wood_c)
    rough[1888:2048, 3 * sw:4 * sw] = np.clip(0.76 + 0.16 * (1.0 - wood_g), 0.65, 0.94)
    metal[1888:2048, 3 * sw:4 * sw] = 0.0

    Image.fromarray((albedo * 255.0).astype(np.uint8), mode="RGB").save(os.path.join(OUT_DIR, "patna_trim_albedo.png"))
    Image.fromarray((normal * 255.0).astype(np.uint8), mode="RGB").save(os.path.join(OUT_DIR, "patna_trim_normal.png"))
    orm = np.stack([ao, rough, metal], axis=-1)
    Image.fromarray((np.clip(orm, 0.0, 1.0) * 255.0).astype(np.uint8), mode="RGB").save(os.path.join(OUT_DIR, "patna_trim_orm.png"))
    print(f"[OK] Wrote revised non-woody 2048x2048 trim sheet PBR maps to {OUT_DIR}")


def _build_glass_and_signboards():
    """1024x512 utility texture (Material #2):
       Left half  U [0.0, 0.5] :
         V [0.12, 1.00] dusty recessed window glass + warm curtain dusk glow
         V [0.00, 0.12] crisp warm-white LED tube/batten light strip (for open shop!)
       Right half U [0.5, 1.0] : 4 HarfBuzz-shaped Hindi/Hinglish signboards (from Godot!)
    """
    W, H = 1024, 512
    gw = W // 2
    img = Image.new("RGB", (W, H), (28, 38, 52))
    emit = Image.new("RGB", (W, H), (0, 0, 0))

    # Window glass (top 450px in PIL -> Blender V 0.12..1.00)
    gh = 450
    yy = np.linspace(0.0, 1.0, gh, dtype=np.float32)[:, None]
    xx = np.linspace(0.0, 1.0, gw, dtype=np.float32)[None, :]
    n = _fbm_iso(gh, gw, 911)
    g = _mix(np.array([0.18, 0.27, 0.38]), np.array([0.08, 0.10, 0.14]), yy)
    curtain = 0.5 + 0.5 * np.sin(xx * 24.0 + n * 2.0)
    g = g + np.array([0.07, 0.05, 0.025], dtype=np.float32) * curtain[..., None] * np.clip(yy * 1.4, 0.0, 1.0)[..., None]
    rim = np.clip(np.maximum(np.maximum(1.0 - yy * 8.0, (yy - 0.86) * 8.0), np.maximum(1.0 - xx * 10.0, (xx - 0.90) * 10.0)), 0.0, 1.0)
    g = _mix(g, np.array([0.28, 0.24, 0.19]), rim * 0.62)
    img.paste(Image.fromarray((_clamp01(g) * 255.0).astype(np.uint8), mode="RGB"), (0, 0))

    eg = np.zeros((gh, gw, 3), dtype=np.float32)
    glow_mask = np.clip((1.0 - np.abs(xx - 0.5) * 1.6), 0.0, 1.0) * np.clip((1.0 - np.abs(yy - 0.55) * 1.35), 0.0, 1.0)
    eg[..., 0] = glow_mask * (0.98 * (0.68 + 0.32 * curtain))
    eg[..., 1] = glow_mask * (0.64 * (0.68 + 0.32 * curtain))
    eg[..., 2] = glow_mask * (0.28 * (0.68 + 0.32 * curtain))
    emit.paste(Image.fromarray((_clamp01(eg) * 255.0).astype(np.uint8), mode="RGB"), (0, 0))

    # Warm-white LED shop tube strip at bottom of left half (PIL y 450..512 -> Blender V 0.00..0.12)
    img.paste(Image.new("RGB", (gw, H - gh), (255, 240, 206)), (0, gh))
    emit.paste(Image.new("RGB", (gw, H - gh), (255, 214, 148)), (0, gh))

    # Right half: HarfBuzz-shaped Hindi & Hinglish signboards rendered by Godot!
    raw_sign_p = os.path.join(OUT_DIR, "hindi_signs_raw.png")
    raw_emit_p = os.path.join(OUT_DIR, "hindi_signs_emit_raw.png")
    if os.path.exists(raw_sign_p):
        rs = Image.open(raw_sign_p).convert("RGB").resize((gw, H), Image.Resampling.LANCZOS)
        rs_arr = np.asarray(rs, dtype=np.float32) / 255.0
        # Subtle dust & slight corner wear without obscuring Devanagari matras!
        wear = _clamp01((_fbm_iso(H, gw, 977) - 0.60) * 1.8) * 0.24
        edge_d = _subtle_edge_drip(H, gw, 991, max_strength=0.14)
        rs_arr = _mix(rs_arr, np.array([0.32, 0.29, 0.24]), np.maximum(wear, edge_d))
        img.paste(Image.fromarray((_clamp01(rs_arr) * 255.0).astype(np.uint8), mode="RGB"), (gw, 0))
    else:
        raise FileNotFoundError(f"Missing {raw_sign_p}! Run tools/textures/render_hindi_signs.gd first.")

    if os.path.exists(raw_emit_p):
        re = Image.open(raw_emit_p).convert("RGB").resize((gw, H), Image.Resampling.LANCZOS)
        emit.paste(re, (gw, 0))

    img.save(os.path.join(OUT_DIR, "patna_glass_sign.png"))
    emit.save(os.path.join(OUT_DIR, "patna_glass_sign_emit.png"))
    print(f"[OK] Wrote 1024x512 glass + HarfBuzz Hindi signboard atlas to {OUT_DIR}")


if __name__ == "__main__":
    _build_trim_sheet()
    _build_glass_and_signboards()
