"""Decimate Poly Haven CC0 1K street props into lean mobile GLBs (no embedded images).
Materials from the original .gltf (using VRAM-compressed external textures) are bound
onto the decimated meshes in tools/build_daldali_slice.gd so zero textures are duplicated.
"""
import os
import bpy

PH_DIR = r"c:\Users\rks93\Downloads\Bike_simulator\assets\models\polyhaven"
TARGETS = {
    "concrete_road_barrier": 550,
    "compost_bags": 480,
    "plastic_crate_01": 520,
    "cardboard_box_01": 320,
    "wooden_crate_01": 480,
    "trashbag": 420,
    "painted_wooden_chair_01": 520,
}

for name, target_tris in TARGETS.items():
    gltf_path = os.path.join(PH_DIR, name, f"{name}.gltf")
    out_glb = os.path.join(PH_DIR, name, f"{name}_mob.glb")
    if not os.path.exists(gltf_path):
        print(f"[SKIP] Missing {gltf_path}")
        continue

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=gltf_path)

    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    orig_tris = 0
    final_tris = 0
    for obj in meshes:
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        me = obj.data
        me.calc_loop_triangles()
        tcount = len(me.loop_triangles)
        orig_tris += tcount
        if tcount > target_tris:
            ratio = max(0.008, min(1.0, float(target_tris) / float(tcount)))
            mod = obj.modifiers.new("DecMobile", "DECIMATE")
            mod.decimate_type = "COLLAPSE"
            mod.ratio = ratio
            mod.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier=mod.name)
        obj.data.calc_loop_triangles()
        final_tris += len(obj.data.loop_triangles)

    # Clear embedded image export so GLB is tiny geometry-only; Godot binds original VRAM-compressed material
    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        export_format="GLB",
        use_selection=True,
        export_image_format="NONE",
        export_materials="EXPORT",
        export_normals=True,
        export_texcoords=True,
        export_yup=True,
    )
    sz_kb = os.path.getsize(out_glb) / 1024.0
    print(f"[OK] {name:26s} {orig_tris:6d} -> {final_tris:4d} tris | {sz_kb:5.1f} KB")
