"""Author T3 narrow roadside modules & fillers in Blender using the exact same
2 shared Patna trim materials (Mat_PatnaTrim, Mat_PatnaGlassSign), UV2, baked AO, and LOD0-2:
  2-4m narrow modules (2.4m W):
    - patna_narrow_house_a      : Slim house bay w/ teak door, plinth, grilled window
    - patna_narrow_shop_a       : Narrow paan/tea stall shop bay w/ counter, awning, signboard & baked AO
  <2m fillers (1.6m W):
    - patna_filler_wall_gate    : Weathered brick boundary wall w/ concrete coping & iron service gate
    - patna_filler_side_gate    : Masonry pillars framing an iron grille gate closing a side lane
    - patna_filler_stairs_meter : Side concrete wall w/ stepped staircase & electric meter box
    - patna_filler_planter_pump : Low brick planter + shrub + traditional iron hand pump corner
"""

import os
import sys
import math
import bpy

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

import build_patna_modules_sample as base


def _bake_simple_bottom_ao(obj, floor_z: float = 0.0, top_z: float = 3.2):
    mesh = obj.data
    while len(mesh.color_attributes) > 0:
        mesh.color_attributes.remove(mesh.color_attributes[0])
    col_attr = mesh.color_attributes.new(name="Col", type="BYTE_COLOR", domain="CORNER")
    for poly in mesh.polygons:
        for li in poly.loop_indices:
            vi = mesh.loops[li].vertex_index
            co = mesh.vertices[vi].co
            t = max(0.0, min(1.0, (co.z - floor_z) / max(top_z - floor_z, 0.2)))
            ao = 0.62 + 0.38 * (t ** 0.45)
            if co.y > 0.35:
                ao *= 0.86
            ao = max(0.35, min(1.0, ao))
            col_attr.data[li].color = (ao, ao, ao, 1.0)


def build_narrow_house_a(lod: int, m_trim, m_glass):
    name = "patna_narrow_house_a" + ("" if lod == 0 else f"_lod{lod}")
    kb = base.KitBuilder(name, m_trim, m_glass)
    bv = 0.015 if lod == 0 else 0.0
    # 2.4m wide x 3.4m tall x 3.8m deep
    kb.add_box((2.4, 3.8, 3.4), (0.0, 1.9, 1.7), base.BAND_LOWER_PLASTER, bevel=bv, bevel_seg=1, u_span=2.8)
    kb.add_box((2.46, 0.24, 0.24), (0.0, -0.02, 0.12), base.BAND_CONCRETE)
    kb.add_box((2.48, 0.56, 0.14), (0.0, 0.08, 3.33), base.BAND_CONCRETE)
    # Recessed teak entry door + lintel chhajja
    kb.add_box((0.96, 0.08, 2.15), (-0.42, -0.02, 1.31), base.SWATCH_WOOD, force_full=True)
    kb.add_box((1.16, 0.36, 0.09), (-0.42, -0.14, 2.44), base.BAND_CONCRETE, rot_x=0.14)
    # Side grilled window
    kb.add_box((0.72, 0.06, 1.08), (0.62, -0.02, 1.62), base.UV_GLASS, mat_idx=1, force_full=True)
    if lod <= 1:
        kb.add_box((0.82, 0.14, 0.08), (0.62, -0.04, 1.05), base.BAND_CONCRETE)
        kb.add_box((0.88, 0.32, 0.08), (0.62, -0.12, 2.22), base.BAND_CONCRETE, rot_x=0.14)
        if lod == 0:
            for gz in (1.35, 1.62, 1.89):
                kb.add_box((0.72, 0.025, 0.025), (0.62, -0.07, gz), base.SWATCH_IRON, force_full=True)
    obj, tris, mats = kb.build_object()
    _bake_simple_bottom_ao(obj, 0.0, 3.4)
    return obj, tris, mats


def build_narrow_shop_a(lod: int, m_trim, m_glass, sign_idx: int = 0):
    name = "patna_narrow_shop_a" + ("" if lod == 0 else f"_lod{lod}")
    kb = base.KitBuilder(name, m_trim, m_glass)
    bv = 0.014 if lod == 0 else 0.0
    # 2.4m wide open paan/tea stall shop bay
    kb.add_box((2.4, 2.2, 3.4), (0.0, 2.7, 1.7), base.BAND_LOWER_PLASTER, bevel=bv, bevel_seg=1, u_span=2.8)
    kb.add_box((0.36, 1.6, 3.4), (-1.02, 0.8, 1.7), base.BAND_LOWER_PLASTER, bevel=bv, bevel_seg=1)
    kb.add_box((0.36, 1.6, 3.4), (1.02, 0.8, 1.7), base.BAND_LOWER_PLASTER, bevel=bv, bevel_seg=1)
    kb.add_box((1.68, 1.6, 0.84), (0.0, 0.8, 2.98), base.BAND_LOWER_PLASTER)
    kb.add_box((2.44, 1.8, 0.24), (0.0, 0.78, 0.12), base.BAND_CONCRETE)
    # Counter & back shelf
    kb.add_box((1.58, 0.48, 0.82), (0.0, 0.56, 0.65), base.BAND_BRICK, u_span=1.8, v_span=0.9)
    kb.add_box((1.66, 0.58, 0.06), (0.0, 0.56, 1.09), base.SWATCH_WOOD, force_full=True)
    kb.add_box((1.58, 0.30, 0.05), (0.0, 1.42, 1.56), base.SWATCH_WOOD, force_full=True)
    if lod == 0:
        for jx in (-0.48, -0.16, 0.16, 0.48):
            kb.add_cyl(0.06, 0.18, (jx, 0.56, 1.21), 8, base.SWATCH_TANK)
    # Signboard + sloped awning
    sign_uv = [base.UV_SIGN_0, base.UV_SIGN_1, base.UV_SIGN_2, base.UV_SIGN_3][sign_idx % 4]
    kb.add_box((2.18, 0.12, 0.54), (0.0, -0.12, 2.96), base.BAND_CONCRETE)
    kb.add_sign_plate((2.06, 0.03, 0.46), (0.0, -0.19, 2.96), sign_uv, mat_idx=1)
    if lod <= 1:
        kb.add_box((2.28, 0.74, 0.05), (0.0, -0.36, 2.48), base.SWATCH_AWNING, rot_x=0.22, force_full=True)
    obj, tris, mats = kb.build_object()
    base.bake_interior_ao(obj, cavity_depth=1.60, cavity_half_w=0.84, floor_z=0.24, ceil_z=2.56, lod=lod)
    tris = sum(max(len(p.vertices) - 2, 1) for p in obj.data.polygons)
    return obj, tris, mats


def build_filler_wall_gate(lod: int, m_trim, m_glass):
    name = "patna_filler_wall_gate" + ("" if lod == 0 else f"_lod{lod}")
    kb = base.KitBuilder(name, m_trim, m_glass)
    # 1.6m wide x 2.55m tall weathered brick compound wall + coping + iron gate
    kb.add_box((1.6, 0.34, 0.42), (0.0, 0.17, 0.21), base.BAND_CONCRETE)
    kb.add_box((0.40, 0.32, 2.10), (-0.60, 0.16, 1.46), base.BAND_BRICK, u_span=1.6, v_span=2.0)
    kb.add_box((0.40, 0.32, 2.10), (0.60, 0.16, 1.46), base.BAND_BRICK, u_span=1.6, v_span=2.0)
    kb.add_box((1.68, 0.42, 0.10), (0.0, 0.16, 2.54), base.BAND_CONCRETE)
    # Recessed iron service door
    kb.add_box((0.82, 0.07, 1.98), (0.0, 0.20, 1.38), base.SWATCH_IRON, force_full=True)
    if lod == 0:
        for bz in (0.68, 1.38, 2.08):
            kb.add_box((0.82, 0.04, 0.05), (0.0, 0.14, bz), base.SWATCH_IRON, force_full=True)
    obj, tris, mats = kb.build_object()
    _bake_simple_bottom_ao(obj, 0.0, 2.6)
    return obj, tris, mats


def build_filler_side_gate(lod: int, m_trim, m_glass):
    name = "patna_filler_side_gate" + ("" if lod == 0 else f"_lod{lod}")
    kb = base.KitBuilder(name, m_trim, m_glass)
    # Twin masonry pillars + dark rear backing wall + vertical iron lane gate bars
    kb.add_box((0.32, 0.36, 2.65), (-0.68, 0.18, 1.32), base.BAND_LOWER_PLASTER, u_span=1.2)
    kb.add_box((0.32, 0.36, 2.65), (0.68, 0.18, 1.32), base.BAND_LOWER_PLASTER, u_span=1.2)
    kb.add_box((1.68, 0.42, 0.16), (0.0, 0.18, 2.70), base.BAND_CONCRETE)
    # Dark brick wall slightly recessed behind bars so player never sees void through gate
    kb.add_box((1.20, 0.24, 2.40), (0.0, 0.56, 1.20), base.BAND_BRICK, u_span=1.6)
    if lod <= 1:
        for bx in (-0.42, -0.21, 0.0, 0.21, 0.42):
            kb.add_box((0.035, 0.035, 2.25), (bx, 0.18, 1.22), base.SWATCH_IRON, force_full=True)
        for bz in (0.45, 1.35, 2.15):
            kb.add_box((1.06, 0.04, 0.04), (0.0, 0.18, bz), base.SWATCH_IRON, force_full=True)
    obj, tris, mats = kb.build_object()
    _bake_simple_bottom_ao(obj, 0.0, 2.8)
    return obj, tris, mats


def build_filler_stairs_meter(lod: int, m_trim, m_glass):
    name = "patna_filler_stairs_meter" + ("" if lod == 0 else f"_lod{lod}")
    kb = base.KitBuilder(name, m_trim, m_glass)
    # Solid plastered backing wall + concrete exterior step riser + steel meter box
    kb.add_box((1.6, 0.42, 2.85), (0.0, 0.36, 1.42), base.BAND_LOWER_PLASTER, u_span=2.0)
    kb.add_box((1.6, 0.16, 0.12), (0.0, 0.16, 2.86), base.BAND_CONCRETE)
    # 5 concrete steps climbing left-to-right
    for si in range(5 if lod <= 1 else 3):
        sh = 0.28 + si * 0.28
        kb.add_box((0.30, 0.52, sh), (-0.60 + si * 0.30, 0.08, sh * 0.5), base.BAND_CONCRETE)
    # Metal electric meter box & conduit
    kb.add_box((0.46, 0.18, 0.58), (-0.42, 0.09, 1.72), base.SWATCH_IRON, force_full=True)
    if lod == 0:
        kb.add_cyl(0.025, 1.9, (-0.42, 0.12, 1.9), 6, base.SWATCH_IRON)
    obj, tris, mats = kb.build_object()
    _bake_simple_bottom_ao(obj, 0.0, 2.9)
    return obj, tris, mats


def build_filler_planter_pump(lod: int, m_trim, m_glass):
    name = "patna_filler_planter_pump" + ("" if lod == 0 else f"_lod{lod}")
    kb = base.KitBuilder(name, m_trim, m_glass)
    # Solid weathered brick corner backing wall + concrete planter box + green foliage + iron hand pump
    kb.add_box((1.6, 0.36, 2.45), (0.0, 0.44, 1.22), base.BAND_BRICK, u_span=1.8, v_span=2.2)
    kb.add_box((1.64, 0.42, 0.10), (0.0, 0.44, 2.48), base.BAND_CONCRETE)
    kb.add_box((1.52, 0.58, 0.48), (0.0, 0.12, 0.24), base.BAND_CONCRETE)
    kb.add_box((1.38, 0.44, 0.18), (0.0, 0.12, 0.52), base.SWATCH_AWNING, force_full=True)
    # Traditional iron hand pump on right side
    kb.add_cyl(0.06, 0.85, (0.44, 0.06, 0.90), 8 if lod == 0 else 6, base.SWATCH_IRON)
    if lod <= 1:
        kb.add_box((0.42, 0.05, 0.05), (0.28, 0.06, 1.20), base.SWATCH_IRON, rot_y=0.35, force_full=True)
        kb.add_box((0.20, 0.05, 0.06), (0.44, -0.06, 0.96), base.SWATCH_IRON, force_full=True)
    obj, tris, mats = kb.build_object()
    _bake_simple_bottom_ao(obj, 0.0, 2.5)
    return obj, tris, mats


def main():
    os.makedirs(base.OUT_DIR, exist_ok=True)
    base.reset_scene()
    m_trim, m_glass = base.make_materials()
    print("=== Building T3 Narrow Roadside Modules & Fillers (6 x 3 LODs) ===")
    for fn in (
        build_narrow_house_a,
        build_narrow_shop_a,
        build_filler_wall_gate,
        build_filler_side_gate,
        build_filler_stairs_meter,
        build_filler_planter_pump,
    ):
        for lod in (0, 1, 2):
            obj, tris, mats = fn(lod, m_trim, m_glass)
            out_glb = os.path.join(base.OUT_DIR, obj.name + ".glb")
            base.export_single(obj, out_glb)
            print(f"  [EXPORT] {obj.name:30s} | tris={tris:4d} | mats={mats} | size={os.path.getsize(out_glb)//1024:3d} KB")
            bpy.data.objects.remove(obj, do_unlink=True)
    print("=== T3 Narrow & Filler Export Complete ===")


if __name__ == "__main__":
    main()
