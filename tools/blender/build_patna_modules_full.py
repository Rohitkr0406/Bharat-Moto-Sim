"""Phase 1 Step 1B: Author 6 additional Patna modular building variants (10 total
modules x 3 LODs = 30 lean GLBs, UV2 lightmap unwrapped, max 2 shared materials):
  - patna_shopfront_open_b    (3.5m H) : Open medical/chemist shop w/ glass showcase counter & shelves
  - patna_shopfront_closed_b  (3.4m H) : Fully lowered shutter + side teak service door
  - patna_upper_window_a      (3.2m H) : Flush upper floor w/ dual recessed grilled windows & twin chhajjas
  - patna_upper_arch_a        (3.2m H) : Traditional Patna colonnaded veranda upper floor
  - patna_rooftop_flat_b      (1.7m H) : Low brick parapet + rebar starter rods + satellite dish
  - patna_rooftop_terrace_c   (2.2m H) : Rooftop terrace w/ sloped corrugated tin shed & brick parapet
"""

import os
import sys
import math
import bpy

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

import build_patna_modules_sample as base


def build_shopfront_open_b(lod: int, m_trim, m_glass, sign_idx=2):
    name = "patna_shopfront_open_b" + ("" if lod == 0 else f"_lod{lod}")
    kb = base.KitBuilder(name, m_trim, m_glass)
    bv = 0.018 if lod == 0 else 0.0
    bseg = 2 if lod == 0 else 1

    kb.add_box((4.0, 2.20, 3.50), (0.0, 2.90, 1.75), base.BAND_LOWER_PLASTER, bevel=bv if lod == 0 else 0.0, bevel_seg=1)
    kb.add_box((0.46, 1.80, 3.50), (-1.77, 0.90, 1.75), base.BAND_LOWER_PLASTER, bevel=bv, bevel_seg=bseg, u_off=0.4)
    kb.add_box((0.46, 1.80, 3.50), (1.77, 0.90, 1.75), base.BAND_LOWER_PLASTER, bevel=bv, bevel_seg=bseg, u_off=2.4)
    kb.add_box((3.08, 1.80, 0.92), (0.0, 0.90, 3.04), base.BAND_LOWER_PLASTER, bevel=bv, bevel_seg=bseg, u_off=1.0)
    kb.add_box((4.02, 1.98, 0.24), (0.0, 0.85, 0.12), base.BAND_CONCRETE, bevel=bv, bevel_seg=bseg)
    if lod <= 1:
        kb.add_box((3.10, 0.34, 0.12), (0.0, -0.32, 0.06), base.BAND_CONCRETE)
        kb.add_box((4.06, 0.82, 0.14), (0.0, 0.28, 3.43), base.BAND_CONCRETE)

    # Raised shutter peeking out
    kb.add_box((3.04, 0.28, 0.24), (0.0, 0.22, 2.50), base.BAND_CONCRETE)
    kb.add_box((2.96, 0.07, 0.18), (0.0, 0.24, 2.30), base.BAND_SHUTTER, force_full=True)

    # Chemist glass showcase counter spanning right 2/3, door gap on left!
    kb.add_box((2.05, 0.56, 0.52), (0.48, 0.72, 0.50), base.BAND_CONCRETE, bevel=0.012 if lod == 0 else 0.0, bevel_seg=1)
    kb.add_box((2.02, 0.48, 0.48), (0.48, 0.72, 0.98), base.UV_GLASS, mat_idx=1, force_full=True)
    kb.add_box((2.08, 0.58, 0.06), (0.48, 0.72, 1.24), base.BAND_CONCRETE)
    if lod == 0:
        for gx in [-0.52, 0.48, 1.48]:
            kb.add_box((0.04, 0.50, 0.50), (gx, 0.72, 0.98), base.SWATCH_IRON, force_full=True)
        # Medicine racks along back wall
        for sz in [0.92, 1.38, 1.84, 2.26]:
            kb.add_box((2.92, 0.30, 0.045), (0.0, 1.66, sz), base.BAND_CONCRETE)
            for gi in range(8):
                sw = [base.SWATCH_TANK, base.BAND_LOWER_PLASTER, base.SWATCH_AWNING, base.BAND_BRICK][(gi + int(sz * 3)) % 4]
                kb.add_box((0.28, 0.20, 0.26), (-1.22 + gi * 0.35, 1.64, sz + 0.15), sw, force_full=True)
    elif lod == 1:
        for sz in [1.05, 1.65, 2.15]:
            kb.add_box((2.70, 0.24, 0.24), (0.0, 1.64, sz), base.SWATCH_TANK, force_full=True)

    # Interior warm LED strips
    kb.add_box((2.00, 0.10, 0.06), (0.0, 0.90, 2.40), base.UV_LED_STRIP, mat_idx=1, force_full=True)

    # Signboard (defaults to कदमकुआँ मेडिकल)
    sign_uv = [base.UV_SIGN_0, base.UV_SIGN_1, base.UV_SIGN_2, base.UV_SIGN_3][sign_idx % 4]
    kb.add_box((3.62, 0.14, 0.66), (0.0, -0.14, 2.98), base.BAND_CONCRETE)
    kb.add_sign_plate((3.48, 0.03, 0.58), (0.0, -0.22, 2.98), sign_uv, mat_idx=1)
    if lod <= 1:
        kb.add_box((3.72, 0.88, 0.06), (0.0, -0.42, 2.48), base.SWATCH_AWNING, rot_x=0.22, force_full=True)
        if lod == 0:
            kb.add_cyl(0.048, 3.50, (1.82, -0.06, 1.75), 8, base.BAND_CONCRETE)
    obj, tris, mats = kb.build_object()
    base.bake_interior_ao(obj, cavity_depth=1.80, cavity_half_w=1.54, floor_z=0.24, ceil_z=2.58, lod=lod)
    tris = sum(max(len(p.vertices) - 2, 1) for p in obj.data.polygons)
    return obj, tris, mats


def build_shopfront_closed_b(lod: int, m_trim, m_glass, sign_idx=3):
    name = "patna_shopfront_closed_b" + ("" if lod == 0 else f"_lod{lod}")
    kb = base.KitBuilder(name, m_trim, m_glass)
    bv = 0.018 if lod == 0 else 0.0
    bseg = 2 if lod == 0 else 1

    kb.add_box((4.0, 3.44, 3.40), (0.0, 2.28, 1.70), base.BAND_LOWER_PLASTER, bevel=bv if lod == 0 else 0.0, bevel_seg=1)
    kb.add_box((0.44, 0.56, 3.40), (-1.78, 0.28, 1.70), base.BAND_LOWER_PLASTER, bevel=bv, bevel_seg=bseg)
    kb.add_box((0.44, 0.56, 3.40), (1.78, 0.28, 1.70), base.BAND_LOWER_PLASTER, bevel=bv, bevel_seg=bseg)
    kb.add_box((0.32, 0.56, 3.40), (0.58, 0.28, 1.70), base.BAND_LOWER_PLASTER, bevel=bv, bevel_seg=bseg)
    kb.add_box((3.12, 0.56, 0.90), (0.0, 0.28, 2.95), base.BAND_LOWER_PLASTER, bevel=bv, bevel_seg=bseg)
    kb.add_box((4.02, 0.80, 0.24), (0.0, 0.14, 0.12), base.BAND_CONCRETE)
    if lod <= 1:
        kb.add_box((4.06, 0.80, 0.14), (0.0, 0.26, 3.33), base.BAND_CONCRETE)

    # Fully lowered rusted shutter (left bay) + teak residential side door (right bay)
    kb.add_box((1.96, 0.08, 2.24), (-0.56, 0.44, 1.36), base.BAND_SHUTTER, force_full=True)
    kb.add_box((0.86, 0.08, 2.20), (1.16, 0.44, 1.34), base.SWATCH_WOOD, force_full=True)
    if lod == 0:
        for si in range(14):
            kb.add_box((1.96, 0.04, 0.07), (-0.56, 0.39, 0.34 + si * 0.15), base.BAND_SHUTTER, force_full=True)
        kb.add_box((2.06, 0.28, 0.26), (-0.56, 0.38, 2.48), base.BAND_CONCRETE)
        kb.add_box((0.96, 0.14, 0.09), (1.16, 0.38, 2.46), base.BAND_CONCRETE)
        kb.add_cyl(0.048, 3.40, (1.82, -0.06, 1.70), 8, base.BAND_CONCRETE)

    sign_uv = [base.UV_SIGN_0, base.UV_SIGN_1, base.UV_SIGN_2, base.UV_SIGN_3][sign_idx % 4]
    kb.add_box((3.56, 0.14, 0.64), (0.0, -0.14, 2.86), base.BAND_CONCRETE)
    kb.add_sign_plate((3.42, 0.03, 0.56), (0.0, -0.22, 2.86), sign_uv, mat_idx=1)
    if lod <= 1:
        kb.add_box((2.40, 0.72, 0.055), (-0.56, -0.34, 2.40), base.SWATCH_AWNING, rot_x=0.22, force_full=True)
    return kb.build_object()


def side_windows(kb, lod):
    # Grilled openings on exposed gable ends, shared trim and glass atlas.
    if lod > 1:
        return
    for side in (-1, 1):
        x = side * 2.015
        kb.add_box((0.045, 1.14, 1.25), (x, 2.52, 1.68), base.UV_GLASS, mat_idx=1, force_full=True)
        kb.add_box((0.15, 1.32, 0.10), (x, 2.52, 1.02), base.BAND_CONCRETE)
        if lod == 0:
            kb.add_box((0.30, 1.38, 0.08), (side*2.12, 2.52, 2.38), base.BAND_CONCRETE)
            for y in (2.0, 2.52, 3.04):
                kb.add_box((0.055, 0.055, 1.33), (side*2.05, y, 1.70), base.SWATCH_IRON, force_full=True)


def build_upper_window_a(lod: int, m_trim, m_glass):
    name = "patna_upper_window_a" + ("" if lod == 0 else f"_lod{lod}")
    kb = base.KitBuilder(name, m_trim, m_glass)
    bv = 0.018 if lod == 0 else 0.0
    bseg = 2 if lod == 0 else 1

    kb.add_box((4.0, 4.0, 3.20), (0.0, 2.0, 1.60), base.BAND_UPPER_PLASTER, bevel=bv if lod == 0 else 0.0, bevel_seg=1, u_off=1.2, v_span=3.2)
    kb.add_box((4.06, 0.30, 0.16), (0.0, -0.02, 0.08), base.BAND_CONCRETE)
    kb.add_box((4.06, 0.32, 0.16), (0.0, -0.02, 3.12), base.BAND_CONCRETE)

    for wx in [-0.95, 0.95]:
        kb.add_box((1.12, 0.06, 1.32), (wx, -0.02, 1.60), base.UV_GLASS, mat_idx=1, force_full=True)
        if lod <= 1:
            for fx in [wx - 0.59, wx + 0.59]:
                kb.add_box((0.08, 0.14, 1.38), (fx, -0.04, 1.60), base.SWATCH_WOOD, force_full=True)
            kb.add_box((1.26, 0.14, 0.08), (wx, -0.04, 2.28), base.SWATCH_WOOD, force_full=True)
            kb.add_box((1.30, 0.18, 0.09), (wx, -0.06, 0.92), base.BAND_CONCRETE)
            kb.add_box((1.48, 0.46, 0.09), (wx, -0.22, 2.40), base.BAND_CONCRETE, rot_x=0.16)
            if lod == 0:
                kb.add_box((0.05, 0.10, 1.32), (wx, -0.04, 1.60), base.SWATCH_WOOD, force_full=True)
                for gz in [1.22, 1.56, 1.90]:
                    kb.add_box((1.12, 0.025, 0.025), (wx, -0.08, gz), base.SWATCH_IRON, force_full=True)
                for gx in [wx - 0.30, wx + 0.30]:
                    kb.add_box((0.025, 0.025, 1.24), (gx, -0.08, 1.60), base.SWATCH_IRON, force_full=True)
    if lod == 0:
        kb.add_box((0.64, 0.28, 0.46), (-0.95, -0.18, 0.52), base.BAND_CONCRETE, bevel=0.012, bevel_seg=1)
        kb.add_cyl(0.14, 0.05, (-1.05, -0.32, 0.52), 10, base.SWATCH_IRON, rot_x=math.pi * 0.5)
        kb.add_cyl(0.048, 3.20, (1.82, -0.06, 1.60), 8, base.BAND_CONCRETE)
    side_windows(kb, lod)
    return kb.build_object()


def build_upper_arch_a(lod: int, m_trim, m_glass):
    name = "patna_upper_arch_a" + ("" if lod == 0 else f"_lod{lod}")
    kb = base.KitBuilder(name, m_trim, m_glass)
    bv = 0.018 if lod == 0 else 0.0
    bseg = 2 if lod == 0 else 1

    kb.add_box((4.0, 2.95, 3.20), (0.0, 2.52, 1.60), base.BAND_UPPER_PLASTER, bevel=bv if lod == 0 else 0.0, bevel_seg=1, u_off=2.1, v_span=3.2)
    kb.add_box((4.04, 1.24, 0.16), (0.0, 0.36, 0.08), base.BAND_CONCRETE)
    kb.add_box((4.06, 1.26, 0.18), (0.0, 0.35, 3.11), base.BAND_CONCRETE)
    # 3 chamfered colonnade piers framing traditional Patna veranda
    for px in [-1.84, 0.0, 1.84]:
        kb.add_box((0.32, 0.32, 2.88), (px, 0.0, 1.60), base.BAND_UPPER_PLASTER, bevel=0.016 if lod == 0 else 0.0, bevel_seg=bseg, u_span=1.6, v_span=2.8)
    # Overhead decorative masonry valance spanning veranda
    kb.add_box((4.00, 0.32, 0.42), (0.0, 0.0, 2.81), base.BAND_UPPER_PLASTER, u_span=4.0, v_span=1.0)
    # Low brick parapet + iron railing bars
    kb.add_box((3.36, 0.16, 0.48), (0.0, 0.0, 0.40), base.BAND_BRICK, u_span=3.4, v_span=0.9)
    kb.add_box((3.42, 0.22, 0.08), (0.0, 0.0, 0.67), base.BAND_CONCRETE)
    if lod == 0:
        for rz in [0.96, 1.20]:
            kb.add_box((3.36, 0.04, 0.04), (0.0, 0.0, rz), base.SWATCH_IRON, force_full=True)
        for pi in range(17):
            kb.add_box((0.025, 0.025, 0.50), (-1.60 + pi * 0.20, 0.0, 0.94), base.SWATCH_IRON, force_full=True)
    elif lod == 1:
        kb.add_box((3.36, 0.04, 0.05), (0.0, 0.0, 1.18), base.SWATCH_IRON, force_full=True)
    # Recessed twin teak doors/windows inside shaded veranda
    for dx in [-0.95, 0.95]:
        kb.add_box((0.90, 0.06, 2.04), (dx, 1.02, 1.18), base.SWATCH_WOOD, force_full=True)
        kb.add_box((0.64, 0.04, 0.96), (dx, 0.98, 1.62), base.UV_GLASS, mat_idx=1, force_full=True)
    if lod == 0:
        kb.add_cyl(0.048, 3.20, (1.82, -0.18, 1.60), 8, base.BAND_CONCRETE)
    side_windows(kb, lod)
    return kb.build_object()


def build_rooftop_flat_b(lod: int, m_trim, m_glass):
    name = "patna_rooftop_flat_b" + ("" if lod == 0 else f"_lod{lod}")
    kb = base.KitBuilder(name, m_trim, m_glass)
    bv = 0.016 if lod == 0 else 0.0

    kb.add_box((4.08, 4.18, 0.20), (0.0, 1.91, 0.10), base.BAND_CONCRETE, bevel=bv, bevel_seg=1)
    kb.add_box((4.00, 0.22, 0.82), (0.0, 0.04, 0.61), base.BAND_BRICK, v_span=1.1)
    kb.add_box((4.00, 0.22, 0.82), (0.0, 3.88, 0.61), base.BAND_BRICK, v_span=1.1)
    kb.add_box((0.22, 3.64, 0.82), (-1.88, 1.96, 0.61), base.BAND_BRICK, v_span=1.1)
    kb.add_box((0.22, 3.64, 0.82), (1.88, 1.96, 0.61), base.BAND_BRICK, v_span=1.1)
    kb.add_box((4.10, 0.30, 0.09), (0.0, 0.04, 1.06), base.BAND_CONCRETE)
    # Rusted rebar starter rods poking out of unfinished corner columns (classic Bihar roofline!)
    if lod <= 1:
        for px in [-1.86, 1.86]:
            kb.add_box((0.28, 0.28, 0.96), (px, 0.04, 0.68), base.BAND_CONCRETE)
            if lod == 0:
                for rx in [-0.07, 0.07]:
                    kb.add_cyl(0.012, 0.68, (px + rx, 0.04, 1.48), 6, base.SWATCH_IRON)
        # Satellite dish antenna on pole
        kb.add_cyl(0.025, 0.95, (-0.75, 0.72, 0.68), 6, base.SWATCH_IRON)
        kb.add_cyl(0.42, 0.06, (-0.75, 0.68, 1.24), 12 if lod == 0 else 8, base.BAND_CONCRETE, rot_x=0.85)
    return kb.build_object()


def build_rooftop_terrace_c(lod: int, m_trim, m_glass):
    name = "patna_rooftop_terrace_c" + ("" if lod == 0 else f"_lod{lod}")
    kb = base.KitBuilder(name, m_trim, m_glass)
    bv = 0.016 if lod == 0 else 0.0

    kb.add_box((4.08, 4.18, 0.20), (0.0, 1.91, 0.10), base.BAND_CONCRETE, bevel=bv, bevel_seg=1)
    kb.add_box((4.00, 0.22, 0.90), (0.0, 0.04, 0.65), base.BAND_UPPER_PLASTER, v_span=1.2)
    kb.add_box((4.00, 0.22, 0.90), (0.0, 3.88, 0.65), base.BAND_UPPER_PLASTER, v_span=1.2)
    kb.add_box((0.22, 3.64, 0.90), (-1.88, 1.96, 0.65), base.BAND_UPPER_PLASTER, v_span=1.2)
    kb.add_box((0.22, 3.64, 0.90), (1.88, 1.96, 0.65), base.BAND_UPPER_PLASTER, v_span=1.2)
    kb.add_box((4.10, 0.30, 0.09), (0.0, 0.04, 1.14), base.BAND_CONCRETE)
    # Sloped corrugated tin terrace shed on iron pipe poles
    kb.add_box((3.20, 2.30, 0.07), (0.0, 1.95, 2.08), base.SWATCH_AWNING, rot_x=0.14, force_full=True)
    if lod <= 1:
        for px in [-1.42, 1.42]:
            for py in [0.95, 2.95]:
                kb.add_cyl(0.032, 1.88 if py < 1.5 else 1.58, (px, py, 1.12), 6, base.SWATCH_IRON)
        if lod == 0:
            for ri in range(9):
                kb.add_box((0.04, 2.26, 0.04), (-1.40 + ri * 0.35, 1.95, 2.11), base.SWATCH_AWNING, rot_x=0.14, force_full=True)
    return kb.build_object()


def main():
    os.makedirs(base.OUT_DIR, exist_ok=True)
    base.reset_scene()
    m_trim, m_glass = base.make_materials()
    print("=== Building Step 1B Expanded Patna Modular Kit (6 additional modules x 3 LODs) ===")
    for fn in [
        build_shopfront_open_b,
        build_shopfront_closed_b,
        build_upper_window_a,
        build_upper_arch_a,
        build_rooftop_flat_b,
        build_rooftop_terrace_c,
    ]:
        for lod in [0, 1, 2]:
            obj, tris, mats = fn(lod, m_trim, m_glass)
            out_glb = os.path.join(base.OUT_DIR, obj.name + ".glb")
            base.export_single(obj, out_glb)
            bpy.data.objects.remove(obj, do_unlink=True)
    print("=== Expanded Kit Export Complete ===")


if __name__ == "__main__":
    main()
