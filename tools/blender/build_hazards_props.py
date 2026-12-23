import math
import os
import sys

import bmesh
import bpy

sys.path.insert(0, os.path.dirname(__file__))
from common_mat import reset_scene, make_mat, make_empty, add_box, add_cyl, add_torus, link_obj, export_glb


def out_file(name: str) -> str:
    return os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "assets", "models", "props", name))


def add_cone(name: str, r1=0.1, r2=0.05, depth=0.5, segments=10, location=(0, 0, 0), rotation=(0, 0, 0), mat=None, parent=None, smooth=True):
    bpy.ops.mesh.primitive_cone_add(
        vertices=segments,
        radius1=r1,
        radius2=r2,
        depth=depth,
        location=location,
        rotation=rotation,
    )
    obj = bpy.context.active_object
    obj.name = name
    if smooth:
        bpy.ops.object.shade_smooth()
    if mat:
        obj.data.materials.append(mat)
    if parent:
        obj.parent = parent
    return obj


def add_sphere(name: str, radius=0.12, segments=10, rings=7, scale=(1.0, 1.0, 1.0), location=(0, 0, 0), rotation=(0, 0, 0), mat=None, parent=None, smooth=True):
    bpy.ops.mesh.primitive_uv_sphere_add(
        segments=segments,
        ring_count=rings,
        radius=radius,
        location=location,
        rotation=rotation,
    )
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if smooth:
        bpy.ops.object.shade_smooth()
    if mat:
        obj.data.materials.append(mat)
    if parent:
        obj.parent = parent
    return obj


def add_corrugated_sheet(name: str, width_x: float, length_y: float, ribs: int = 12, amp_z: float = 0.022,
                         slope_deg_y: float = 14.0, location=(0, 0, 0), mat=None, parent=None):
    """Creates a single low-poly corrugated tin/asbestos sheet sloping along +X with wave ribs along Y."""
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()

    steps = max(4, ribs * 2)
    half_x = width_x * 0.5
    half_y = length_y * 0.5
    slope_rad = math.radians(slope_deg_y)
    dz = math.tan(slope_rad) * half_x

    front_verts = []
    back_verts = []
    for i in range(steps + 1):
        t = i / steps
        y = -half_y + t * length_y
        z_wave = amp_z * (1.0 if i % 2 == 0 else -1.0)
        v_back = bm.verts.new((-half_x, y, dz + z_wave))
        v_front = bm.verts.new((half_x, y, -dz + z_wave))
        back_verts.append(v_back)
        front_verts.append(v_front)

    for i in range(steps):
        bm.faces.new((back_verts[i], front_verts[i], front_verts[i + 1], back_verts[i + 1]))

    bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.014)
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    obj.location = location
    if mat:
        obj.data.materials.append(mat)
    return link_obj(obj, parent)


def add_sagging_wire(name: str, p0, p1, sag: float = 0.22, segments: int = 5, radius: float = 0.010, mat=None, parent=None):
    """Creates a low-poly 4-sided sagging catenary wire between p0 and p1."""
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()

    rings = []
    for i in range(segments + 1):
        t = i / segments
        px = p0[0] + (p1[0] - p0[0]) * t
        py = p0[1] + (p1[1] - p0[1]) * t
        pz = p0[2] + (p1[2] - p0[2]) * t - 4.0 * sag * t * (1.0 - t)

        # Tangent approximation
        dx = p1[0] - p0[0]
        dy = p1[1] - p0[1]
        horiz = math.hypot(dx, dy)
        if horiz > 1e-4:
            nx, ny = -dy / horiz, dx / horiz
        else:
            nx, ny = 1.0, 0.0

        ring = [
            bm.verts.new((px + nx * radius, py + ny * radius, pz)),
            bm.verts.new((px, py, pz + radius)),
            bm.verts.new((px - nx * radius, py - ny * radius, pz)),
            bm.verts.new((px, py, pz - radius)),
        ]
        rings.append(ring)

    for i in range(segments):
        r0 = rings[i]
        r1 = rings[i + 1]
        for k in range(4):
            kn = (k + 1) % 4
            bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))

    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    if mat:
        obj.data.materials.append(mat)
    return link_obj(obj, parent)


def add_irregular_disc(name: str, radii, z_bottom: float, z_top: float, mat=None, parent=None):
    """Creates a closed polygonal disc/ring with per-vertex radial profile."""
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    n = len(radii)
    bot_v = []
    top_v = []
    for i, (rx, ry) in enumerate(radii):
        ang = (i / n) * math.tau
        x = math.cos(ang) * rx
        y = math.sin(ang) * ry
        bot_v.append(bm.verts.new((x, y, z_bottom)))
        top_v.append(bm.verts.new((x, y, z_top)))

    bm.faces.new(top_v)
    bm.faces.new(list(reversed(bot_v)))
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((bot_v[i], bot_v[j], top_v[j], top_v[i]))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    if mat:
        obj.data.materials.append(mat)
    return link_obj(obj, parent)


def log_and_export(name: str):
    tris = 0
    for o in bpy.data.objects:
        if o.type == "MESH" and o.data:
            for p in o.data.polygons:
                tris += max(0, len(p.vertices) - 2)
    print(f"[PROP] {name}: {tris} tris")
    if tris > 1500:
        raise AssertionError(f"Prop {name} exceeded 1500 tris: {tris}")
    export_glb(out_file(name))


def build_shopfront_gali():
    reset_scene()
    m_wall = make_mat("GaliWall", (0.78, 0.69, 0.55, 1.0), roughness=0.88)
    m_plaster = make_mat("GaliPlaster", (0.62, 0.48, 0.36, 1.0), roughness=0.90)
    m_shutter = make_mat("ShopShutter", (0.24, 0.34, 0.45, 1.0), metallic=0.45, roughness=0.52)
    m_tin = make_mat("CorrugatedTin", (0.48, 0.45, 0.42, 1.0), metallic=0.55, roughness=0.62)
    m_rust = make_mat("CorrugatedRust", (0.52, 0.28, 0.16, 1.0), metallic=0.35, roughness=0.75)
    m_sign_bg = make_mat("SignYellow", (0.95, 0.78, 0.12, 1.0), roughness=0.38)
    m_sign_red = make_mat("SignHindiRed", (0.78, 0.12, 0.10, 1.0), roughness=0.40)
    m_sign_blue = make_mat("SignEngBlue", (0.09, 0.26, 0.56, 1.0), roughness=0.40)
    m_sign_white = make_mat("SignTextWhite", (0.94, 0.94, 0.92, 1.0), roughness=0.45)
    m_pole = make_mat("ConcretePole", (0.56, 0.56, 0.54, 1.0), roughness=0.88)
    m_wire = make_mat("BlackCable", (0.06, 0.06, 0.07, 1.0), roughness=0.70)
    m_insul = make_mat("CeramicInsulator", (0.85, 0.85, 0.82, 1.0), roughness=0.30)
    m_win = make_mat("UpperWindow", (0.12, 0.16, 0.22, 1.0), roughness=0.25)

    root = make_empty("ShopfrontGali")

    # Main masonry shop building (4m deep x 6m wide x 6.2m tall, front face at X = +2.0)
    add_box("BuildingBlock", (4.0, 6.0, 6.2), (0, 0, 3.1), (0, 0, 0), m_wall, root)
    add_box("ChabutraStep", (0.44, 4.4, 0.18), (2.18, 0, 0.09), (0, 0, 0), m_plaster, root)
    add_box("Pilaster_L", (0.16, 0.42, 3.6), (2.04, -2.55, 1.80), (0, 0, 0), m_plaster, root)
    add_box("Pilaster_R", (0.16, 0.42, 3.6), (2.04, 2.55, 1.80), (0, 0, 0), m_plaster, root)
    add_box("ParapetTrim", (0.20, 6.05, 0.22), (2.02, 0, 6.22), (0, 0, 0), m_plaster, root)

    # Roller shutter + shutter box hood + horizontal slat ribs
    add_box("Shutter", (0.10, 3.4, 2.35), (2.02, 0, 1.32), (0, 0, 0), m_shutter, root)
    add_box("ShutterHood", (0.24, 3.55, 0.26), (2.08, 0, 2.56), (0, 0, 0), m_shutter, root)
    for sz in (0.65, 1.15, 1.65, 2.10):
        add_box(f"ShutterRib_{sz:.2f}", (0.03, 3.36, 0.04), (2.08, 0, sz), (0, 0, 0), m_pole, root)

    # Upper floor window + balcony chhajja
    add_box("UpperWindow_L", (0.08, 1.25, 1.10), (2.02, -1.15, 4.75), (0, 0, 0), m_win, root)
    add_box("UpperWindow_R", (0.08, 1.25, 1.10), (2.02, 1.15, 4.75), (0, 0, 0), m_win, root)
    add_box("WinSill", (0.30, 4.10, 0.10), (2.12, 0, 4.16), (0, 0, 0), m_plaster, root)

    # Corrugated tin roofs: lower shopfront overhang + upper terrace chhajja shed
    add_corrugated_sheet("CorrugatedAwning", width_x=0.95, length_y=4.4, ribs=12, amp_z=0.022,
                         slope_deg_y=16.0, location=(2.46, 0, 2.66), mat=m_tin, parent=root)
    add_box("AwningStrut_L", (0.85, 0.05, 0.05), (2.40, -1.95, 2.52), (0, math.radians(24), 0), m_wire, root)
    add_box("AwningStrut_R", (0.85, 0.05, 0.05), (2.40, 1.95, 2.52), (0, math.radians(24), 0), m_wire, root)
    add_corrugated_sheet("CorrugatedTopRoof", width_x=0.72, length_y=5.9, ribs=14, amp_z=0.020,
                         slope_deg_y=12.0, location=(2.24, 0, 6.26), mat=m_rust, parent=root)

    # Bilingual Shop Sign Blocks (Hindi top red/yellow header + English lower blue/white strip + side blade sign)
    add_box("SignFrame", (0.14, 3.90, 0.92), (2.08, 0, 3.36), (0, 0, 0), m_sign_bg, root)
    add_box("SignHindiBand", (0.04, 3.66, 0.36), (2.16, 0, 3.56), (0, 0, 0), m_sign_red, root)
    # Stylized Devanagari top shirorekha + block glyphs
    add_box("HindiShirorekha", (0.02, 2.85, 0.035), (2.185, 0, 3.67), (0, 0, 0), m_sign_white, root)
    for hy in (-1.05, -0.45, 0.15, 0.75, 1.25):
        add_box(f"HindiGlyph_{hy:.2f}", (0.02, 0.36, 0.14), (2.185, hy, 3.55), (0, 0, 0), m_sign_white, root)
    # English lower band
    add_box("SignEngBand", (0.04, 3.66, 0.30), (2.16, 0, 3.12), (0, 0, 0), m_sign_blue, root)
    for ey in (-1.20, -0.45, 0.30, 1.05):
        add_box(f"EngWord_{ey:.2f}", (0.02, 0.55, 0.11), (2.185, ey, 3.12), (0, 0, 0), m_sign_white, root)
    # Perpendicular protruding blade sign
    add_box("BladeBracket", (0.55, 0.04, 0.04), (2.28, 2.15, 3.38), (0, 0, 0), m_wire, root)
    add_box("BladeSign", (0.48, 0.07, 0.65), (2.52, 2.15, 3.32), (0, 0, 0), m_sign_red, root)
    add_box("BladePanel", (0.38, 0.09, 0.24), (2.52, 2.15, 3.18), (0, 0, 0), m_sign_bg, root)

    # Patna Gali Electric Utility Pole + Insulators + Cable Loop + Overhead Wires
    pole_x, pole_y = 2.42, -2.62
    add_cone("ElectricPole", r1=0.10, r2=0.065, depth=5.40, segments=8,
             location=(pole_x, pole_y, 2.70), rotation=(0, 0, 0), mat=m_pole, parent=root)
    add_box("PoleCollar", (0.28, 0.28, 0.24), (pole_x, pole_y, 0.12), (0, 0, 0), m_plaster, root)
    add_box("PoleCrossArm", (0.90, 0.08, 0.08), (pole_x - 0.12, pole_y, 5.15), (0, 0, 0), m_tin, root)
    for ix in (pole_x - 0.42, pole_x - 0.10, pole_x + 0.24):
        add_cyl(f"Insulator_{ix:.2f}", radius=0.035, depth=0.11, segments=6,
                location=(ix, pole_y, 5.24), rotation=(0, 0, 0), mat=m_insul, parent=root)
        add_sagging_wire(f"MainWire_{ix:.2f}", (ix, -3.0, 5.28), (ix, 3.0, 5.28),
                         sag=0.18, segments=5, radius=0.010, mat=m_wire, parent=root)

    # Messy Indian street cable coil & service drop to shop meter box
    add_torus("PoleCableLoop", major_radius=0.18, minor_radius=0.022, major_seg=12, minor_seg=6,
              location=(pole_x + 0.08, pole_y, 3.65), rotation=(0, math.pi / 2, 0), mat=m_wire, parent=root)
    add_box("ShopMeterBox", (0.14, 0.26, 0.34), (2.06, -2.18, 2.15), (0, 0, 0), m_tin, root)
    add_sagging_wire("ServiceDropWire", (pole_x - 0.10, pole_y, 5.10), (2.06, -2.18, 2.35),
                     sag=0.22, segments=5, radius=0.009, mat=m_wire, parent=root)

    log_and_export("shopfront_gali.glb")


def build_pothole_patch():
    reset_scene()
    m_dust = make_mat("PotholeDust", (0.36, 0.31, 0.25, 1.0), roughness=0.92)
    m_rim = make_mat("PotholeRim", (0.15, 0.15, 0.16, 1.0), roughness=0.88)
    m_wet = make_mat("PotholeCore", (0.08, 0.07, 0.06, 1.0), roughness=0.20)
    m_chunk = make_mat("PotholeChunk", (0.20, 0.19, 0.18, 1.0), roughness=0.85)

    root = make_empty("PotholePatch")

    outer_radii = [
        (0.68, 0.54), (0.62, 0.58), (0.71, 0.49), (0.58, 0.55),
        (0.65, 0.52), (0.70, 0.57), (0.60, 0.50), (0.66, 0.56),
        (0.63, 0.48), (0.69, 0.53),
    ]
    rim_radii = [(rx * 0.80, ry * 0.78) for (rx, ry) in outer_radii]
    core_radii = [(rx * 0.56, ry * 0.54) for (rx, ry) in outer_radii]

    add_irregular_disc("DustApron", outer_radii, z_bottom=0.001, z_top=0.007, mat=m_dust, parent=root)
    add_irregular_disc("BrokenAsphaltRim", rim_radii, z_bottom=0.006, z_top=0.024, mat=m_rim, parent=root)
    add_irregular_disc("WetPuddleCore", core_radii, z_bottom=0.004, z_top=0.008, mat=m_wet, parent=root)

    chunks = [
        (0.32, 0.18, 0.018, (0.12, 0.08, 0.06)),
        (-0.28, -0.22, 0.018, (0.10, 0.09, 0.05)),
        (0.18, -0.30, 0.016, (0.09, 0.07, 0.04)),
        (-0.36, 0.14, 0.017, (0.11, 0.08, 0.05)),
        (0.02, 0.34, 0.015, (0.08, 0.07, 0.04)),
    ]
    for idx, (cx, cy, cz, sz) in enumerate(chunks):
        add_box(f"RubbleChunk_{idx}", sz, (cx, cy, cz), (0.1 * idx, 0.2 * idx, 0.4 * idx), m_chunk, root)

    log_and_export("pothole_patch.glb")


def build_highway_sign():
    reset_scene()
    m_steel = make_mat("NHSteel", (0.62, 0.65, 0.68, 1.0), metallic=0.70, roughness=0.35)
    m_concrete = make_mat("NHConcrete", (0.55, 0.55, 0.53, 1.0), roughness=0.88)
    m_green = make_mat("NHGreen", (0.03, 0.36, 0.15, 1.0), roughness=0.38)
    m_white = make_mat("NHWhite", (0.95, 0.95, 0.94, 1.0), roughness=0.32)
    m_yellow = make_mat("NHYellow", (0.95, 0.78, 0.08, 1.0), roughness=0.35)
    m_red = make_mat("NHRed", (0.88, 0.12, 0.10, 1.0), roughness=0.35)

    root = make_empty("HighwaySign")

    # Concrete plinths & twin galvanized posts (front faces -Y -> Godot +Z)
    for sx, label in ((-0.92, "L"), (0.92, "R")):
        add_box(f"Foot_{label}", (0.32, 0.32, 0.18), (sx, 0, 0.09), (0, 0, 0), m_concrete, root)
        add_cyl(f"Post_{label}", radius=0.055, depth=3.55, segments=10,
                location=(sx, 0, 1.92), rotation=(0, 0, 0), mat=m_steel, parent=root)
        add_cyl(f"ReflBand_{label}", radius=0.060, depth=0.22, segments=10,
                location=(sx, 0, 0.95), rotation=(0, 0, 0), mat=m_yellow, parent=root)

    # Rear horizontal mounting rails
    add_box("RearRail_Top", (2.30, 0.06, 0.08), (0, 0.06, 3.30), (0, 0, 0), m_steel, root)
    add_box("RearRail_Bot", (2.30, 0.06, 0.08), (0, 0.06, 2.45), (0, 0, 0), m_steel, root)

    # Main NH Green Sign Board (2.60m wide x 1.45m tall)
    add_box("SignBoard", (2.60, 0.06, 1.45), (0, 0, 2.88), (0, 0, 0), m_green, root)

    # Crisp white outer border on front (-Y)
    add_box("Border_T", (2.52, 0.015, 0.05), (0, -0.036, 3.55), (0, 0, 0), m_white, root)
    add_box("Border_B", (2.52, 0.015, 0.05), (0, -0.036, 2.21), (0, 0, 0), m_white, root)
    add_box("Border_L", (0.05, 0.015, 1.38), (-1.235, -0.036, 2.88), (0, 0, 0), m_white, root)
    add_box("Border_R", (0.05, 0.015, 1.38), (1.235, -0.036, 2.88), (0, 0, 0), m_white, root)

    # Yellow/White NH Route Shield Badge on top-left
    add_box("NHShield_Top", (0.36, 0.02, 0.14), (-0.86, -0.038, 3.34), (0, 0, 0), m_yellow, root)
    add_box("NHShield_Bot", (0.36, 0.02, 0.22), (-0.86, -0.038, 3.16), (0, 0, 0), m_white, root)

    # Destination text block bars + forward arrow
    add_box("DestText_1", (1.05, 0.02, 0.15), (0.05, -0.038, 3.24), (0, 0, 0), m_white, root)
    add_box("DestText_2", (0.85, 0.02, 0.12), (-0.05, -0.038, 2.94), (0, 0, 0), m_white, root)
    add_box("DestText_3", (0.65, 0.02, 0.11), (-0.15, -0.038, 2.58), (0, 0, 0), m_yellow, root)

    # Straight-ahead highway arrow
    add_box("ArrowShaft", (0.10, 0.02, 0.42), (0.86, -0.038, 3.04), (0, 0, 0), m_white, root)
    add_cone("ArrowHead", r1=0.14, r2=0.0, depth=0.22, segments=4,
             location=(0.86, -0.038, 3.34), rotation=(0, 0, math.pi / 4), mat=m_white, parent=root, smooth=False)

    # Circular Speed Limit Emblem at bottom-right
    add_cyl("SpeedLimitRing", radius=0.20, depth=0.02, segments=14,
            location=(0.86, -0.038, 2.50), rotation=(math.pi / 2, 0, 0), mat=m_red, parent=root)
    add_cyl("SpeedLimitCore", radius=0.14, depth=0.025, segments=14,
            location=(0.86, -0.041, 2.50), rotation=(math.pi / 2, 0, 0), mat=m_white, parent=root)

    log_and_export("highway_sign.glb")


def build_rto_arch():
    reset_scene()
    m_blue = make_mat("RTOBlue", (0.08, 0.24, 0.56, 1.0), metallic=0.35, roughness=0.42)
    m_yellow = make_mat("RTOYellow", (0.95, 0.76, 0.08, 1.0), roughness=0.40)
    m_black = make_mat("RTOBlack", (0.10, 0.10, 0.12, 1.0), roughness=0.65)
    m_white = make_mat("RTOWhite", (0.94, 0.94, 0.94, 1.0), roughness=0.35)
    m_saffron = make_mat("RTOSaffron", (0.94, 0.45, 0.08, 1.0), roughness=0.38)
    m_steel = make_mat("RTOSteel", (0.55, 0.58, 0.62, 1.0), metallic=0.65, roughness=0.35)
    m_beacon = make_mat("RTOBeaconGreen", (0.10, 0.92, 0.28, 1.0), emission=(0.10, 0.95, 0.30, 1.0), emission_strength=1.8)

    root = make_empty("RTOArch")

    # Clear span = 5.3m (pillars centered at X = +/- 2.85, clear height = 3.25m)
    for sx, label in ((-2.85, "L"), (2.85, "R")):
        add_box(f"Plinth_{label}", (0.56, 0.64, 0.52), (sx, 0, 0.26), (0, 0, 0), m_yellow, root)
        add_box(f"PlinthBand_{label}", (0.58, 0.66, 0.14), (sx, 0, 0.26), (0, 0, 0), m_black, root)
        add_box(f"Pillar_{label}", (0.34, 0.40, 3.45), (sx, 0, 2.24), (0, 0, 0), m_blue, root)
        add_box(f"PillarCap_{label}", (0.44, 0.50, 0.16), (sx, 0, 4.04), (0, 0, 0), m_yellow, root)
        add_cyl(f"Beacon_{label}", radius=0.09, depth=0.22, segments=10,
                location=(sx, 0, 4.23), rotation=(0, 0, 0), mat=m_beacon, parent=root)

    # Diagonal corner gusset braces
    add_box("Gusset_L", (0.12, 0.16, 0.90), (-2.38, 0, 3.08), (0, math.radians(-45), 0), m_steel, root)
    add_box("Gusset_R", (0.12, 0.16, 0.90), (2.38, 0, 3.08), (0, math.radians(45), 0), m_steel, root)

    # Overhead ADTT Gantry Beam & Dual-Sided Start/Finish Banner
    add_box("GantryBeam", (6.30, 0.44, 0.82), (0, 0, 3.68), (0, 0, 0), m_blue, root)
    add_box("GantryTopTrim", (6.36, 0.48, 0.10), (0, 0, 4.12), (0, 0, 0), m_saffron, root)

    for face_idx, y_off in enumerate((-0.23, 0.23)):
        tag = "F" if face_idx == 0 else "B"
        add_box(f"BannerWhite_{tag}", (4.40, 0.03, 0.58), (0, y_off, 3.66), (0, 0, 0), m_white, root)
        add_box(f"HeaderBar_{tag}", (4.30, 0.04, 0.14), (0, y_off, 3.84), (0, 0, 0), m_saffron, root)
        # Checkered start/finish blocks at banner ends
        for cx in (-2.55, 2.55):
            for row, cz in enumerate((3.50, 3.78)):
                mat_c = m_black if (row + (0 if cx < 0 else 1)) % 2 == 0 else m_white
                add_box(f"Check_{tag}_{cx:.1f}_{row}", (0.36, 0.04, 0.24), (cx, y_off, cz), (0, 0, 0), mat_c, root)
        # Stylized "ADTT START / FINISH" block bars
        for tx in (-1.35, -0.55, 0.25, 1.15):
            add_box(f"TextBlk_{tag}_{tx:.2f}", (0.58, 0.04, 0.14), (tx, y_off, 3.56), (0, 0, 0), m_blue, root)

    # Overhead ADTT sensor & camera pods
    for cx, label in ((-1.35, "L"), (1.35, "R")):
        add_box(f"SensorPod_{label}", (0.24, 0.30, 0.16), (cx, 0, 3.20), (0, 0, 0), m_steel, root)
        add_cyl(f"SensorLens_{label}", radius=0.045, depth=0.10, segments=8,
                location=(cx, -0.15, 3.18), rotation=(math.pi / 2, 0, 0), mat=m_beacon, parent=root)

    log_and_export("rto_arch.glb")


def build_vegetable_thela():
    reset_scene()
    m_wood = make_mat("ThelaWood", (0.45, 0.28, 0.14, 1.0), roughness=0.85)
    m_veg1 = make_mat("VegGreen", (0.18, 0.56, 0.16, 1.0), roughness=0.7)
    m_veg2 = make_mat("VegRed", (0.82, 0.18, 0.12, 1.0), roughness=0.6)
    m_veg3 = make_mat("VegYellow", (0.90, 0.72, 0.14, 1.0), roughness=0.65)
    m_tire = make_mat("ThelaWheel", (0.08, 0.08, 0.08, 1.0), roughness=0.8)

    root = make_empty("VegetableThela")
    add_box("CartBed", (0.98, 1.78, 0.14), (0, 0, 0.78), (0, 0, 0), m_wood, root)
    add_box("SideRim_L", (0.05, 1.78, 0.12), (-0.47, 0, 0.89), (0, 0, 0), m_wood, root)
    add_box("SideRim_R", (0.05, 1.78, 0.12), (0.47, 0, 0.89), (0, 0, 0), m_wood, root)
    add_box("Handle_L", (0.05, 0.38, 0.05), (-0.36, -1.04, 0.82), (0, 0, 0), m_wood, root)
    add_box("Handle_R", (0.05, 0.38, 0.05), (0.36, -1.04, 0.82), (0, 0, 0), m_wood, root)
    add_box("HandleBar", (0.76, 0.05, 0.05), (0, -1.21, 0.82), (0, 0, 0), m_wood, root)
    add_box("Axle_F", (0.92, 0.06, 0.06), (0, 0.62, 0.34), (0, 0, 0), m_wood, root)
    add_box("Axle_R", (0.92, 0.06, 0.06), (0, -0.62, 0.34), (0, 0, 0), m_wood, root)
    add_sphere("VegPile1", radius=0.34, segments=8, rings=6, scale=(1.0, 1.1, 0.55), location=(0, 0.42, 0.92), mat=m_veg1, parent=root)
    add_sphere("VegPile2", radius=0.32, segments=8, rings=6, scale=(1.0, 1.0, 0.52), location=(-0.12, -0.18, 0.91), mat=m_veg2, parent=root)
    add_sphere("VegPile3", radius=0.26, segments=8, rings=6, scale=(1.0, 1.0, 0.55), location=(0.18, -0.45, 0.90), mat=m_veg3, parent=root)
    for wx in (-0.46, 0.46):
        for wy in (0.62, -0.62):
            add_cyl(f"Wheel_{wx}_{wy}", 0.34, 0.06, 12, (wx, wy, 0.34), (0, math.pi / 2, 0), m_tire, root)
    log_and_export("vegetable_thela.glb")


def build_speed_breaker():
    reset_scene()
    m_yel = make_mat("BreakerYellow", (0.94, 0.74, 0.06, 1.0), roughness=0.65)
    m_blk = make_mat("BreakerBlack", (0.12, 0.12, 0.13, 1.0), roughness=0.75)
    root = make_empty("SpeedBreaker")
    for i in range(6):
        x = -1.5 + i * 0.60
        mat = m_yel if i % 2 == 0 else m_blk
        add_cyl(f"Seg_{i}", 0.11, 0.58, 10, (x, 0, 0.02), (0, math.pi / 2, 0), mat, root)
    log_and_export("speed_breaker.glb")


def build_highway_barricade():
    reset_scene()
    m_yellow = make_mat("BarricadeYellow", (0.95, 0.75, 0.05, 1.0), roughness=0.45)
    m_black = make_mat("BarricadeBlack", (0.10, 0.10, 0.12, 1.0), roughness=0.6)
    root = make_empty("HighwayBarricade")
    add_box("TopPanel", (1.60, 0.12, 0.45), (0, 0, 0.85), (0, 0, 0), m_yellow, root)
    add_box("Stripe", (1.40, 0.14, 0.14), (0, 0, 0.85), (0, 0, 0), m_black, root)
    add_box("Leg_L", (0.10, 0.55, 0.90), (-0.70, 0, 0.45), (0, 0, 0), m_black, root)
    add_box("Leg_R", (0.10, 0.55, 0.90), (0.70, 0, 0.45), (0, 0, 0), m_black, root)
    log_and_export("highway_barricade.glb")


def build_rto_cone():
    reset_scene()
    m_orange = make_mat("ConeOrange", (0.95, 0.35, 0.04, 1.0), roughness=0.4)
    m_white = make_mat("ConeWhite", (0.95, 0.95, 0.95, 1.0), roughness=0.4)
    root = make_empty("RTOCone")
    add_box("Base", (0.34, 0.34, 0.04), (0, 0, 0.02), (0, 0, 0), m_orange, root)
    add_cone("Body", r1=0.13, r2=0.035, depth=0.52, segments=12, location=(0, 0, 0.28), mat=m_orange, parent=root)
    add_cone("Band", r1=0.095, r2=0.072, depth=0.12, segments=12, location=(0, 0, 0.34), mat=m_white, parent=root)
    log_and_export("rto_cone.glb")


def build_rto_sensor_pole():
    reset_scene()
    m_pole = make_mat("PoleGrey", (0.55, 0.58, 0.62, 1.0), metallic=0.6, roughness=0.35)
    m_sensor = make_mat("SensorGreen", (0.10, 0.85, 0.25, 1.0), emission=(0.1, 0.9, 0.25, 1.0), emission_strength=1.2)
    root = make_empty("RTOSensorPole")
    add_cyl("Mast", 0.045, 2.40, 10, (0, 0, 1.20), (0, 0, 0), m_pole, root)
    add_box("Beacon", (0.16, 0.16, 0.16), (0, 0, 2.42), (0, 0, 0), m_sensor, root)
    log_and_export("rto_sensor_pole.glb")


def build_traffic_signal():
    reset_scene()
    m_pole = make_mat("SigPole", (0.18, 0.19, 0.20, 1.0), metallic=0.5, roughness=0.5)
    m_red = make_mat("SigRed", (0.95, 0.1, 0.1, 1.0), emission=(0.95, 0.1, 0.1, 1.0), emission_strength=2.0)
    m_amber = make_mat("SigAmber", (0.95, 0.65, 0.05, 1.0), emission=(0.95, 0.65, 0.05, 1.0), emission_strength=0.4)
    m_green = make_mat("SigGreen", (0.1, 0.9, 0.25, 1.0), emission=(0.1, 0.9, 0.25, 1.0), emission_strength=0.4)
    root = make_empty("TrafficSignal")
    add_cyl("Pole", 0.07, 4.2, 10, (0, 0, 2.1), (0, 0, 0), m_pole, root)
    add_box("Housing", (0.36, 0.28, 1.05), (0, 0, 3.85), (0, 0, 0), m_pole, root, bevel=0.02)
    add_cyl("LampRed", 0.10, 0.08, 12, (0, -0.13, 4.16), (math.pi / 2, 0, 0), m_red, root)
    add_cyl("LampAmber", 0.10, 0.08, 12, (0, -0.13, 3.85), (math.pi / 2, 0, 0), m_amber, root)
    add_cyl("LampGreen", 0.10, 0.08, 12, (0, -0.13, 3.54), (math.pi / 2, 0, 0), m_green, root)
    log_and_export("traffic_signal.glb")


def build_pedestrian():
    reset_scene()
    m_skin = make_mat("PedSkin", (0.64, 0.42, 0.28, 1.0), roughness=0.70)
    m_shirt = make_mat("PedShirt", (0.16, 0.42, 0.70, 1.0), roughness=0.75)
    m_collar = make_mat("PedCollar", (0.90, 0.90, 0.88, 1.0), roughness=0.65)
    m_pants = make_mat("PedPants", (0.14, 0.16, 0.22, 1.0), roughness=0.82)
    m_hair = make_mat("PedHair", (0.06, 0.05, 0.05, 1.0), roughness=0.85)
    m_shoe = make_mat("PedShoe", (0.10, 0.08, 0.07, 1.0), roughness=0.75)
    m_bag = make_mat("PedBag", (0.48, 0.28, 0.14, 1.0), roughness=0.78)

    root = make_empty("Pedestrian")

    # Striding legs + shoes (facing +Y)
    add_box("Foot_L", (0.10, 0.21, 0.07), (-0.11, 0.09, 0.035), (0, 0, 0), m_shoe, root)
    add_box("Foot_R", (0.10, 0.21, 0.07), (0.11, -0.04, 0.035), (0, 0, 0), m_shoe, root)

    add_cone("Shin_L", r1=0.065, r2=0.055, depth=0.40, segments=8,
             location=(-0.11, 0.04, 0.26), rotation=(math.radians(-6), 0, 0), mat=m_pants, parent=root)
    add_cone("Thigh_L", r1=0.072, r2=0.085, depth=0.42, segments=8,
             location=(-0.11, 0.02, 0.63), rotation=(math.radians(4), 0, 0), mat=m_pants, parent=root)

    add_cone("Shin_R", r1=0.065, r2=0.055, depth=0.40, segments=8,
             location=(0.11, -0.06, 0.26), rotation=(math.radians(8), 0, 0), mat=m_pants, parent=root)
    add_cone("Thigh_R", r1=0.072, r2=0.085, depth=0.42, segments=8,
             location=(0.11, -0.02, 0.63), rotation=(math.radians(-5), 0, 0), mat=m_pants, parent=root)

    # Pelvis & tapered torso + shirt collar
    add_box("Hips", (0.34, 0.20, 0.16), (0, 0, 0.84), (0, 0, 0), m_pants, root)
    add_cone("Torso", r1=0.165, r2=0.205, depth=0.50, segments=8,
             location=(0, 0, 1.15), rotation=(0, 0, math.pi / 8), mat=m_shirt, parent=root)
    add_cyl("Collar", radius=0.095, depth=0.06, segments=8, location=(0, 0.01, 1.41), mat=m_collar, parent=root)

    # Arms (slight natural swing & shoulder caps)
    add_sphere("Shoulder_L", radius=0.07, segments=6, rings=5, location=(-0.23, 0, 1.34), mat=m_shirt, parent=root)
    add_cone("UpperArm_L", r1=0.052, r2=0.062, depth=0.28, segments=8,
             location=(-0.25, -0.02, 1.20), rotation=(math.radians(8), math.radians(6), 0), mat=m_shirt, parent=root)
    add_cone("Forearm_L", r1=0.040, r2=0.050, depth=0.26, segments=8,
             location=(-0.26, 0.01, 0.96), rotation=(math.radians(-14), 0, 0), mat=m_skin, parent=root)

    add_sphere("Shoulder_R", radius=0.07, segments=6, rings=5, location=(0.23, 0, 1.34), mat=m_shirt, parent=root)
    add_cone("UpperArm_R", r1=0.052, r2=0.062, depth=0.28, segments=8,
             location=(0.25, 0.02, 1.20), rotation=(math.radians(-8), math.radians(-6), 0), mat=m_shirt, parent=root)
    add_cone("Forearm_R", r1=0.040, r2=0.050, depth=0.26, segments=8,
             location=(0.26, 0.07, 0.96), rotation=(math.radians(-18), 0, 0), mat=m_skin, parent=root)

    # Crossbody sling bag
    add_box("SlingBag", (0.10, 0.24, 0.28), (0.21, -0.02, 0.88), (0, math.radians(-8), 0), m_bag, root)
    add_box("SlingStrap", (0.36, 0.04, 0.44), (0.02, 0.09, 1.15), (0, math.radians(38), 0), m_bag, root)

    # Neck, oval head, hair cap, and nose direction cue (+Y)
    add_cyl("Neck", radius=0.055, depth=0.10, segments=8, location=(0, 0.01, 1.46), mat=m_skin, parent=root)
    add_sphere("Head", radius=0.115, segments=10, rings=7, scale=(0.90, 1.05, 1.12),
               location=(0, 0.02, 1.59), mat=m_skin, parent=root)
    add_sphere("HairCap", radius=0.118, segments=10, rings=6, scale=(0.94, 1.06, 0.72),
               location=(0, -0.01, 1.65), mat=m_hair, parent=root)
    add_box("Nose", (0.03, 0.04, 0.045), (0, 0.135, 1.58), (math.radians(-15), 0, 0), m_skin, root)

    log_and_export("pedestrian.glb")


def build_stray_cow():
    reset_scene()
    m_cow = make_mat("CowCream", (0.88, 0.85, 0.78, 1.0), roughness=0.80)
    m_patch = make_mat("CowBrownPatch", (0.42, 0.24, 0.12, 1.0), roughness=0.82)
    m_horn = make_mat("CowHorn", (0.30, 0.24, 0.18, 1.0), roughness=0.58)
    m_nose = make_mat("CowNose", (0.22, 0.16, 0.15, 1.0), roughness=0.45)
    m_hoof = make_mat("CowHoof", (0.14, 0.12, 0.10, 1.0), roughness=0.70)

    root = make_empty("StrayCow")

    # Contoured Indian Zebu cow torso (chest -> barrel belly -> hindquarters)
    add_sphere("Chest", radius=0.34, segments=10, rings=7, scale=(0.92, 1.25, 1.12),
               location=(0, 0.38, 0.92), mat=m_cow, parent=root)
    add_sphere("Belly", radius=0.35, segments=10, rings=7, scale=(0.96, 1.35, 1.06),
               location=(0, -0.05, 0.90), mat=m_cow, parent=root)
    add_sphere("Rump", radius=0.31, segments=10, rings=7, scale=(0.90, 1.10, 1.02),
               location=(0, -0.48, 0.93), mat=m_cow, parent=root)

    # Authentic Desi cow brown coat patches
    add_sphere("Patch_Side", radius=0.22, segments=8, rings=5, scale=(0.45, 1.2, 0.9),
               location=(-0.26, -0.05, 0.96), mat=m_patch, parent=root)
    add_sphere("Patch_Rump", radius=0.18, segments=8, rings=5, scale=(0.75, 0.9, 0.7),
               location=(0.14, -0.45, 1.06), mat=m_patch, parent=root)

    # Signature Zebu Shoulder Hump & Hanging Dewlap
    add_cone("ZebuHump", r1=0.20, r2=0.09, depth=0.34, segments=10,
             location=(0, 0.42, 1.38), rotation=(math.radians(-10), 0, 0), mat=m_cow, parent=root)
    add_box("Dewlap", (0.08, 0.44, 0.24), (0, 0.68, 0.76), (math.radians(-26), 0, 0), m_cow, root)

    # Arched Neck, Skull, Tapered Snout & Moist Nose Pad (facing +Y)
    add_cone("Neck", r1=0.21, r2=0.15, depth=0.46, segments=8,
             location=(0, 0.76, 1.06), rotation=(math.radians(58), 0, 0), mat=m_cow, parent=root)
    add_sphere("Skull", radius=0.16, segments=8, rings=6, scale=(0.92, 1.08, 0.95),
               location=(0, 0.98, 1.15), mat=m_cow, parent=root)
    add_cone("Snout", r1=0.13, r2=0.075, depth=0.28, segments=8,
             location=(0, 1.12, 1.02), rotation=(math.radians(122), 0, 0), mat=m_cow, parent=root)
    add_sphere("NosePad", radius=0.075, segments=8, rings=5, scale=(1.05, 0.75, 0.85),
               location=(0, 1.24, 0.94), mat=m_nose, parent=root)

    # Curved 2-segment Horns & Drooping Ears
    for side, sx in (("L", -1.0), ("R", 1.0)):
        add_cone(f"HornBase_{side}", r1=0.036, r2=0.024, depth=0.16, segments=6,
                 location=(sx * 0.14, 0.96, 1.28), rotation=(0, sx * math.radians(48), 0), mat=m_horn, parent=root)
        add_cone(f"HornTip_{side}", r1=0.024, r2=0.008, depth=0.14, segments=6,
                 location=(sx * 0.21, 0.97, 1.38), rotation=(math.radians(12), sx * math.radians(-18), 0), mat=m_horn, parent=root)
        add_cone(f"Ear_{side}", r1=0.05, r2=0.02, depth=0.20, segments=6,
                 location=(sx * 0.19, 0.94, 1.12), rotation=(0, sx * math.radians(115), 0), mat=m_patch, parent=root)

    # 4 Articulated-look Legs with Upper Muscle + Lower Cannon + Hooves
    for lx in (-0.19, 0.19):
        for ly in (0.48, -0.50):
            add_cone(f"LegUpper_{lx:.2f}_{ly:.2f}", r1=0.068, r2=0.095, depth=0.34, segments=8,
                     location=(lx, ly, 0.54), rotation=(0, 0, 0), mat=m_cow, parent=root)
            add_cyl(f"LegLower_{lx:.2f}_{ly:.2f}", radius=0.052, depth=0.34, segments=8,
                    location=(lx, ly, 0.22), rotation=(0, 0, 0), mat=m_cow, parent=root)
            add_cone(f"Hoof_{lx:.2f}_{ly:.2f}", r1=0.062, r2=0.050, depth=0.07, segments=8,
                     location=(lx, ly + 0.01, 0.035), rotation=(0, 0, 0), mat=m_hoof, parent=root)

    # Tail & Switch Tuft
    add_cone("TailShaft", r1=0.028, r2=0.015, depth=0.58, segments=6,
             location=(0, -0.80, 0.72), rotation=(math.radians(16), 0, 0), mat=m_cow, parent=root)
    add_cone("TailTuft", r1=0.016, r2=0.038, depth=0.14, segments=6,
             location=(0, -0.89, 0.40), rotation=(math.radians(8), 0, 0), mat=m_patch, parent=root)

    log_and_export("stray_cow.glb")


def build_stray_dog():
    reset_scene()
    m_dog = make_mat("DogTan", (0.68, 0.46, 0.22, 1.0), roughness=0.82)
    m_belly = make_mat("DogCream", (0.85, 0.74, 0.56, 1.0), roughness=0.82)
    m_dark = make_mat("DogDark", (0.12, 0.10, 0.09, 1.0), roughness=0.60)
    m_collar = make_mat("DogCollar", (0.78, 0.16, 0.14, 1.0), roughness=0.55)

    root = make_empty("StrayDog")

    # Athletic Indie dog torso (deep chest, tucked waist, haunch)
    add_sphere("Chest", radius=0.15, segments=8, rings=6, scale=(0.86, 1.25, 1.08),
               location=(0, 0.18, 0.37), mat=m_dog, parent=root)
    add_sphere("ChestPatch", radius=0.10, segments=8, rings=5, scale=(0.78, 0.90, 1.0),
               location=(0, 0.25, 0.32), mat=m_belly, parent=root)
    add_cyl("Waist", radius=0.11, depth=0.34, segments=8,
            location=(0, -0.04, 0.39), rotation=(math.pi / 2 - math.radians(6), 0, 0), mat=m_dog, parent=root)
    add_sphere("Rump", radius=0.13, segments=8, rings=6, scale=(0.84, 1.10, 0.96),
               location=(0, -0.22, 0.39), mat=m_dog, parent=root)

    # Neck, Skull, Tapered Snout, Nose & Pointed Indie Ears (+Y forward)
    add_cone("Neck", r1=0.105, r2=0.075, depth=0.22, segments=8,
             location=(0, 0.32, 0.48), rotation=(math.radians(42), 0, 0), mat=m_dog, parent=root)
    add_cyl("NeckBand", radius=0.088, depth=0.035, segments=8,
            location=(0, 0.30, 0.46), rotation=(math.radians(42), 0, 0), mat=m_collar, parent=root)
    add_sphere("Skull", radius=0.095, segments=8, rings=6, scale=(0.90, 1.05, 0.92),
               location=(0, 0.41, 0.56), mat=m_dog, parent=root)
    add_cone("Snout", r1=0.062, r2=0.032, depth=0.15, segments=8,
             location=(0, 0.52, 0.53), rotation=(math.radians(95), 0, 0), mat=m_dog, parent=root)
    add_sphere("NoseTip", radius=0.028, segments=6, rings=5, location=(0, 0.60, 0.53), mat=m_dark, parent=root)

    for side, sx in (("L", -1.0), ("R", 1.0)):
        add_cone(f"Ear_{side}", r1=0.036, r2=0.008, depth=0.11, segments=4,
                 location=(sx * 0.062, 0.39, 0.65), rotation=(math.radians(18), sx * math.radians(16), 0), mat=m_dark, parent=root, smooth=False)

    # 4 Legs + Paws
    for lx in (-0.09, 0.09):
        add_cone(f"FrontUpper_{lx:.2f}", r1=0.034, r2=0.048, depth=0.18, segments=6,
                 location=(lx, 0.22, 0.22), rotation=(math.radians(-6), 0, 0), mat=m_dog, parent=root)
        add_cyl(f"FrontLower_{lx:.2f}", radius=0.026, depth=0.16, segments=6,
                location=(lx, 0.23, 0.09), rotation=(0, 0, 0), mat=m_dog, parent=root)
        add_box(f"FrontPaw_{lx:.2f}", (0.055, 0.085, 0.035), (lx, 0.25, 0.018), (0, 0, 0), m_belly, root)

        add_cone(f"RearUpper_{lx:.2f}", r1=0.036, r2=0.058, depth=0.19, segments=6,
                 location=(lx, -0.22, 0.23), rotation=(math.radians(14), 0, 0), mat=m_dog, parent=root)
        add_cyl(f"RearLower_{lx:.2f}", radius=0.025, depth=0.16, segments=6,
                location=(lx, -0.25, 0.09), rotation=(math.radians(-8), 0, 0), mat=m_dog, parent=root)
        add_box(f"RearPaw_{lx:.2f}", (0.055, 0.085, 0.035), (lx, -0.23, 0.018), (0, 0, 0), m_belly, root)

    # Iconic Indian Street-Dog Curled Sickle Tail
    add_cone("Tail_1", r1=0.026, r2=0.020, depth=0.16, segments=6,
             location=(0, -0.35, 0.45), rotation=(math.radians(-55), 0, 0), mat=m_dog, parent=root)
    add_cone("Tail_2", r1=0.020, r2=0.014, depth=0.14, segments=6,
             location=(0, -0.39, 0.56), rotation=(math.radians(-12), 0, 0), mat=m_dog, parent=root)
    add_cone("Tail_3", r1=0.014, r2=0.008, depth=0.11, segments=6,
             location=(0, -0.34, 0.64), rotation=(math.radians(58), 0, 0), mat=m_belly, parent=root)

    log_and_export("stray_dog.glb")


if __name__ == "__main__":
    build_shopfront_gali()
    build_pothole_patch()
    build_highway_sign()
    build_rto_arch()
    build_vegetable_thela()
    build_speed_breaker()
    build_highway_barricade()
    build_rto_cone()
    build_rto_sensor_pole()
    build_traffic_signal()
    build_pedestrian()
    build_stray_cow()
    build_stray_dog()
