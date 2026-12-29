"""Re-export open shops and upper windows (all 3 LODs) with baked interior vertex-color AO."""

import os
import sys
import bpy

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

import build_patna_modules_sample as base
import build_patna_modules_full as full


def main():
    os.makedirs(base.OUT_DIR, exist_ok=True)
    base.reset_scene()
    m_trim, m_glass = base.make_materials()
    print("=== Baking & exporting open-shop modules with vertex-color AO ===")
    for fn in (base.build_shopfront_open, full.build_shopfront_open_b, full.build_upper_window_a, full.build_upper_arch_a):
        for lod in (0, 1, 2):
            obj, tris, mats = fn(lod, m_trim, m_glass)
            out_glb = os.path.join(base.OUT_DIR, obj.name + ".glb")
            base.export_single(obj, out_glb)
            print(f"  [EXPORT] {obj.name:30s} | tris={tris:4d} | mats={mats} | size={os.path.getsize(out_glb)//1024:4d} KB")
            bpy.data.objects.remove(obj, do_unlink=True)
    print("=== Open-shop AO export complete ===")


if __name__ == "__main__":
    main()
