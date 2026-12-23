"""Build 4 rigged Indian pedestrian GLBs (~3,000-3,900 tris at LOD0) with
armature skeleton + 3 baked NLA actions (Idle, Walk, Talk) for Godot 4
Skeleton3D + AnimationPlayer!

Outfits:
  - ped_kurta_rigged.glb    (kurta-pyjama + gamcha)
  - ped_saree_rigged.glb    (saree + pallu + bun)
  - ped_shirt_rigged.glb    (shirt-trousers + tucked belt)
  - ped_student_rigged.glb  (school uniform + tie + backpack)
"""

import os
import math
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler

OUT_DIR = r"c:\Users\rks93\Downloads\Bike_simulator\assets\models\characters"


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, col, rough=0.82, metal=0.0):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    m = bpy.data.materials.new(name)
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (*col, 1.0)
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
    return m


def _create_armature(name: str):
    arm_data = bpy.data.armatures.new(name + "_Arm")
    arm_obj = bpy.data.objects.new(name, arm_data)
    bpy.context.scene.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")

    eb = arm_data.edit_bones

    def add_bone(bname, head, tail, parent_name=None):
        b = eb.new(bname)
        b.head = Vector(head)
        b.tail = Vector(tail)
        if parent_name:
            b.parent = eb[parent_name]
        return b

    add_bone("Hips", (0, 0, 0.92), (0, 0, 1.04))
    add_bone("Spine", (0, 0, 1.04), (0, 0, 1.24), "Hips")
    add_bone("Chest", (0, 0, 1.24), (0, 0, 1.44), "Spine")
    add_bone("Neck", (0, 0, 1.44), (0, 0, 1.52), "Chest")
    add_bone("Head", (0, 0, 1.52), (0, 0, 1.72), "Neck")

    for side, sgn in [("L", -1.0), ("R", 1.0)]:
        add_bone(f"UpperArm_{side}", (sgn * 0.19, 0, 1.40), (sgn * 0.25, 0, 1.14), "Chest")
        add_bone(f"LowerArm_{side}", (sgn * 0.25, 0, 1.14), (sgn * 0.27, 0.02, 0.88), f"UpperArm_{side}")
        add_bone(f"UpperLeg_{side}", (sgn * 0.10, 0, 0.92), (sgn * 0.10, 0, 0.49), "Hips")
        add_bone(f"LowerLeg_{side}", (sgn * 0.10, 0, 0.49), (sgn * 0.10, 0.01, 0.09), f"UpperLeg_{side}")
        add_bone(f"Foot_{side}", (sgn * 0.10, 0.01, 0.09), (sgn * 0.10, -0.15, 0.02), f"LowerLeg_{side}")

    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj


def _add_part(bm, mat_idx, xf, kind="uv_sphere", segs=16, rings=10, r1=0.1, r2=0.1, depth=0.3, bone_name="Chest", vgroups=None):
    pre_v = set(bm.verts)
    if kind == "sphere":
        ret = bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=r1, matrix=xf)
    elif kind == "cyl":
        ret = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=depth, matrix=xf)
    else:
        ret = bmesh.ops.create_cube(bm, size=1.0, matrix=xf)
    vlist = ret["verts"]
    vset = set(vlist)
    for f in bm.faces:
        if all(v in vset for v in f.verts):
            f.material_index = mat_idx
            f.smooth = True
    if vgroups is not None:
        vgroups.append(([v.index for v in vlist if v.index >= 0], bone_name, vlist))
    return vlist


def _build_body(arm_obj, outfit: str):
    """Build smooth ~3,200-3,600 tri anatomically proportioned Indian character."""
    bm = bmesh.new()
    # Keep track of vertex objects directly (indices finalized after to_mesh!)
    assignments = []

    skin_cols = {
        "kurta": (0.48, 0.30, 0.19),
        "saree": (0.50, 0.32, 0.21),
        "shirt": (0.45, 0.28, 0.17),
        "student": (0.52, 0.34, 0.22),
    }
    cloth_primary = {
        "kurta": (0.86, 0.80, 0.66),    # off-white cotton kurta
        "saree": (0.68, 0.16, 0.22),    # deep maroon/crimson saree
        "shirt": (0.28, 0.44, 0.62),    # dusty sky-blue office shirt
        "student": (0.88, 0.90, 0.92),  # white school shirt
    }
    cloth_secondary = {
        "kurta": (0.78, 0.74, 0.68),    # cream pyjama
        "saree": (0.84, 0.62, 0.18),    # gold border / pallu accent
        "shirt": (0.20, 0.22, 0.26),    # charcoal trousers
        "student": (0.14, 0.22, 0.36),  # navy shorts / skirt
    }
    accent_col = {
        "kurta": (0.76, 0.26, 0.14),    # terracotta gamcha / scarf
        "saree": (0.18, 0.38, 0.26),    # blouse
        "shirt": (0.26, 0.16, 0.10),    # leather belt & shoes
        "student": (0.20, 0.34, 0.56),  # school backpack
    }

    m_skin = make_mat(f"{outfit}_Skin", skin_cols[outfit], 0.74)
    m_hair = make_mat(f"{outfit}_Hair", (0.06, 0.05, 0.05), 0.78)
    m_p1 = make_mat(f"{outfit}_Primary", cloth_primary[outfit], 0.88)
    m_p2 = make_mat(f"{outfit}_Secondary", cloth_secondary[outfit], 0.88)
    m_acc = make_mat(f"{outfit}_Accent", accent_col[outfit], 0.86)
    mats = [m_skin, m_hair, m_p1, m_p2, m_acc]

    def xf_t(pos, sc=(1, 1, 1), rot=(0, 0, 0)):
        return Matrix.Translation(Vector(pos)) @ Euler(rot).to_matrix().to_4x4() @ Matrix.Diagonal((*sc, 1.0))

    scale_h = 0.88 if outfit == "student" else 1.0

    # --- HEAD, NECK, FACE, HAIR (smooth high-seg spheres for ~3.4k LOD0!) ---
    _add_part(bm, 0, xf_t((0, -0.01, 1.60 * scale_h), (0.095, 0.108, 0.118)), "sphere", 20, 14, r1=1.0, bone_name="Head", vgroups=assignments)
    _add_part(bm, 0, xf_t((0, -0.105, 1.595 * scale_h), (0.018, 0.025, 0.028)), "sphere", 10, 8, r1=1.0, bone_name="Head", vgroups=assignments) # nose
    for sx in [-1.0, 1.0]:
        _add_part(bm, 0, xf_t((sx * 0.092, 0.0, 1.595 * scale_h), (0.016, 0.022, 0.028)), "sphere", 8, 6, r1=1.0, bone_name="Head", vgroups=assignments)
    # Hair cap
    _add_part(bm, 1, xf_t((0, 0.014, 1.635 * scale_h), (0.102, 0.110, 0.096)), "sphere", 20, 12, r1=1.0, bone_name="Head", vgroups=assignments)
    if outfit == "saree":
        _add_part(bm, 1, xf_t((0, 0.112, 1.56 * scale_h), (0.052, 0.050, 0.048)), "sphere", 14, 10, r1=1.0, bone_name="Head", vgroups=assignments) # hair bun

    # Neck
    _add_part(bm, 0, xf_t((0, 0, 1.47 * scale_h)), "cyl", 14, 1, r1=0.052, r2=0.048, depth=0.11 * scale_h, bone_name="Neck", vgroups=assignments)

    # --- TORSO & OUTFIT-SPECIFIC SILHOUETTE ---
    if outfit == "kurta":
        _add_part(bm, 2, xf_t((0, 0, 1.32), (0.185, 0.120, 0.19)), "sphere", 20, 12, r1=1.0, bone_name="Chest", vgroups=assignments)
        _add_part(bm, 2, xf_t((0, 0, 1.12)), "cyl", 22, 1, r1=0.165, r2=0.150, depth=0.30, bone_name="Spine", vgroups=assignments)
        # Long kurta hem reaching knees!
        _add_part(bm, 2, xf_t((0, 0, 0.80)), "cyl", 24, 1, r1=0.205, r2=0.168, depth=0.40, bone_name="Hips", vgroups=assignments)
        # Gamcha / scarf draped over left shoulder
        _add_part(bm, 4, xf_t((-0.11, -0.02, 1.30), (0.06, 0.145, 0.24), (0.12, 0.0, 0.16)), "sphere", 16, 10, r1=1.0, bone_name="Chest", vgroups=assignments)
    elif outfit == "saree":
        _add_part(bm, 4, xf_t((0, 0, 1.33), (0.165, 0.112, 0.16)), "sphere", 20, 12, r1=1.0, bone_name="Chest", vgroups=assignments) # blouse
        _add_part(bm, 0, xf_t((0, 0, 1.14)), "cyl", 18, 1, r1=0.125, r2=0.128, depth=0.14, bone_name="Spine", vgroups=assignments) # midriff
        # Draped saree skirt down to ankles
        _add_part(bm, 2, xf_t((0, 0, 0.56)), "cyl", 28, 1, r1=0.225, r2=0.155, depth=1.04, bone_name="Hips", vgroups=assignments)
        # Gold zari border band at hem
        _add_part(bm, 3, xf_t((0, 0, 0.10)), "cyl", 28, 1, r1=0.232, r2=0.226, depth=0.09, bone_name="Hips", vgroups=assignments)
        # Diagonal pallu across torso & left shoulder
        _add_part(bm, 3, xf_t((-0.02, -0.015, 1.24), (0.16, 0.125, 0.26), (0.10, 0.42, 0.0)), "sphere", 18, 10, r1=1.0, bone_name="Chest", vgroups=assignments)
    elif outfit == "shirt":
        _add_part(bm, 2, xf_t((0, 0, 1.31), (0.195, 0.125, 0.20)), "sphere", 20, 12, r1=1.0, bone_name="Chest", vgroups=assignments)
        _add_part(bm, 2, xf_t((0, 0, 1.09)), "cyl", 20, 1, r1=0.158, r2=0.172, depth=0.26, bone_name="Spine", vgroups=assignments)
        _add_part(bm, 4, xf_t((0, 0, 0.96)), "cyl", 20, 1, r1=0.162, r2=0.162, depth=0.045, bone_name="Hips", vgroups=assignments) # belt
        _add_part(bm, 3, xf_t((0, 0, 0.90)), "cyl", 20, 1, r1=0.162, r2=0.158, depth=0.14, bone_name="Hips", vgroups=assignments)
    else: # student
        _add_part(bm, 2, xf_t((0, 0, 1.31 * scale_h), (0.175, 0.115, 0.18 * scale_h)), "sphere", 20, 12, r1=1.0, bone_name="Chest", vgroups=assignments)
        _add_part(bm, 2, xf_t((0, 0, 1.11 * scale_h)), "cyl", 18, 1, r1=0.145, r2=0.150, depth=0.24 * scale_h, bone_name="Spine", vgroups=assignments)
        _add_part(bm, 3, xf_t((0, -0.11, 1.24 * scale_h), (0.025, 0.015, 0.15 * scale_h)), "cube", bone_name="Chest", vgroups=assignments) # tie
        _add_part(bm, 3, xf_t((0, 0, 0.88 * scale_h)), "cyl", 20, 1, r1=0.162, r2=0.148, depth=0.22 * scale_h, bone_name="Hips", vgroups=assignments) # shorts
        # School backpack
        _add_part(bm, 4, xf_t((0, 0.145, 1.22 * scale_h), (0.24, 0.13, 0.30 * scale_h)), "sphere", 16, 10, r1=1.0, bone_name="Chest", vgroups=assignments)

    # --- ARMS & HANDS ---
    for side, sgn in [("L", -1.0), ("R", 1.0)]:
        sleeve_mat = 2 if outfit != "saree" else 4
        _add_part(bm, sleeve_mat, xf_t((sgn * 0.22, 0, 1.28 * scale_h), rot=(0, -sgn * 0.16, 0)), "cyl", 14, 1, r1=0.056, r2=0.068, depth=0.28 * scale_h, bone_name=f"UpperArm_{side}", vgroups=assignments)
        fore_mat = 2 if outfit == "kurta" else 0
        _add_part(bm, fore_mat, xf_t((sgn * 0.26, -0.01, 1.02 * scale_h), rot=(0.08, -sgn * 0.06, 0)), "cyl", 14, 1, r1=0.044, r2=0.052, depth=0.26 * scale_h, bone_name=f"LowerArm_{side}", vgroups=assignments)
        _add_part(bm, 0, xf_t((sgn * 0.27, -0.02, 0.87 * scale_h), (0.040, 0.032, 0.056)), "sphere", 12, 8, r1=1.0, bone_name=f"LowerArm_{side}", vgroups=assignments)

    # --- LEGS & FOOTWEAR ---
    leg_mat_top = 3 if outfit in ["kurta", "shirt"] else (2 if outfit == "saree" else 0)
    for side, sgn in [("L", -1.0), ("R", 1.0)]:
        if outfit != "saree":
            _add_part(bm, leg_mat_top, xf_t((sgn * 0.10, 0, 0.70 * scale_h)), "cyl", 16, 1, r1=0.072, r2=0.088, depth=0.44 * scale_h, bone_name=f"UpperLeg_{side}", vgroups=assignments)
            _add_part(bm, leg_mat_top, xf_t((sgn * 0.10, 0.005, 0.30 * scale_h)), "cyl", 16, 1, r1=0.056, r2=0.072, depth=0.40 * scale_h, bone_name=f"LowerLeg_{side}", vgroups=assignments)
        shoe_mat = 4 if outfit in ["shirt", "student"] else 1
        _add_part(bm, shoe_mat, xf_t((sgn * 0.10, -0.05, 0.042 * scale_h), (0.058, 0.120, 0.044)), "sphere", 14, 8, r1=1.0, bone_name=f"Foot_{side}", vgroups=assignments)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    # Map direct vertex object references to final indices
    bone_vidxs = {}
    for _old_idx, bname, vlist in assignments:
        bone_vidxs.setdefault(bname, []).extend([v.index for v in vlist])

    mesh = bpy.data.meshes.new(outfit + "_Mesh")
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(outfit + "_Body", mesh)
    for m in mats:
        obj.data.materials.append(m)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = arm_obj

    # Create vertex groups matching exact armature bone names
    for bname, vidxs in bone_vidxs.items():
        vg = obj.vertex_groups.new(name=bname)
        vg.add(vidxs, 1.0, "REPLACE")

    mod = obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj

    tris = sum(max(len(p.vertices) - 2, 1) for p in mesh.polygons)
    print(f"  [PED] {outfit:10s} | verts={len(mesh.vertices):4d} | tris={tris:4d} | bones={len(arm_obj.data.bones)}")
    return obj, tris


def _bake_actions(arm_obj):
    arm_obj.animation_data_create()

    def make_action(name: str, length: int, pose_fn):
        act = bpy.data.actions.new(name=name)
        act.use_fake_user = True
        arm_obj.animation_data.action = act
        bpy.ops.object.mode_set(mode="POSE")
        for pb in arm_obj.pose.bones:
            pb.rotation_mode = "XYZ"
            pb.rotation_euler = (0.0, 0.0, 0.0)
            pb.location = (0.0, 0.0, 0.0)
        for frame in range(0, length + 1, 4):
            t = frame / float(length)
            pose_fn(arm_obj.pose.bones, t)
            for pb in arm_obj.pose.bones:
                pb.keyframe_insert(data_path="rotation_euler", frame=frame)
                if pb.name == "Hips":
                    pb.keyframe_insert(data_path="location", frame=frame)
        bpy.ops.object.mode_set(mode="OBJECT")
        track = arm_obj.animation_data.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, 0, act)
        strip.action_frame_start = 0
        strip.action_frame_end = length
        arm_obj.animation_data.action = None

    def idle_pose(pbs, t):
        s = math.sin(t * math.tau)
        pbs["Chest"].rotation_euler = (0.025 * s, 0.0, 0.0)
        pbs["Head"].rotation_euler = (0.02 * s, 0.06 * math.sin(t * math.tau * 0.5), 0.0)
        pbs["UpperArm_L"].rotation_euler = (0.03 * s, 0.0, 0.06)
        pbs["UpperArm_R"].rotation_euler = (-0.03 * s, 0.0, -0.06)

    def walk_pose(pbs, t):
        a = math.sin(t * math.tau)
        pbs["Hips"].location = (0.0, 0.0, 0.022 * abs(math.cos(t * math.tau)))
        pbs["UpperLeg_L"].rotation_euler = (0.42 * a, 0.0, 0.0)
        pbs["LowerLeg_L"].rotation_euler = (max(0.0, -0.45 * math.cos(t * math.tau)), 0.0, 0.0)
        pbs["UpperLeg_R"].rotation_euler = (-0.42 * a, 0.0, 0.0)
        pbs["LowerLeg_R"].rotation_euler = (max(0.0, 0.45 * math.cos(t * math.tau)), 0.0, 0.0)
        pbs["UpperArm_L"].rotation_euler = (-0.34 * a, 0.0, 0.05)
        pbs["UpperArm_R"].rotation_euler = (0.34 * a, 0.0, -0.05)
        pbs["LowerArm_L"].rotation_euler = (-0.18, 0.0, 0.0)
        pbs["LowerArm_R"].rotation_euler = (-0.18, 0.0, 0.0)
        pbs["Spine"].rotation_euler = (0.03, 0.08 * a, 0.0)

    def talk_pose(pbs, t):
        s = math.sin(t * math.tau)
        pbs["Head"].rotation_euler = (0.06 * s, 0.14 * math.cos(t * math.tau), 0.0)
        pbs["UpperArm_R"].rotation_euler = (-0.52 + 0.18 * s, 0.0, -0.18)
        pbs["LowerArm_R"].rotation_euler = (-0.55 - 0.18 * s, 0.0, 0.0)
        pbs["UpperArm_L"].rotation_euler = (-0.12 * s, 0.0, 0.08)

    make_action("Idle", 48, idle_pose)
    make_action("Walk", 32, walk_pose)
    make_action("Talk", 48, talk_pose)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    for outfit in ["kurta", "saree", "shirt", "student"]:
        reset_scene()
        arm = _create_armature(f"ped_{outfit}_rigged")
        _build_body(arm, outfit)
        _bake_actions(arm)
        out_path = os.path.join(OUT_DIR, f"ped_{outfit}_rigged.glb")
        bpy.ops.export_scene.gltf(
            filepath=out_path,
            export_format="GLB",
            export_yup=True,
            export_apply=False,
            export_skins=True,
            export_animations=True,
            export_nla_strips=True,
            export_def_bones=True,
            export_materials="EXPORT",
        )
        print(f"  [EXPORT] {out_path} ({os.path.getsize(out_path) // 1024} KB)")


if __name__ == "__main__":
    main()
