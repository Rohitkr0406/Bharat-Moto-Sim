"""Author the 3 Phase 1 Step 1A sample Patna modular building pieces in Blender 5.3:
  1. patna_shopfront_a       (4.0m W x 3.4m H x 4.0m D) - ground floor shopfront
  2. patna_upper_balcony_a   (4.0m W x 3.2m H x 4.0m D) - upper floor w/ recessed balcony & iron grille
  3. patna_rooftop_tank_a    (4.0m W x 2.3m H x 4.0m D) - rooftop parapet + stairwell hood + 1000L tank

Strict budgets:
  - Target 1,500 - 3,000 triangles at LOD0 per module (+ LOD1 & LOD2)
  - Max 2 materials per module: Mat_PatnaTrim (2048 PBR trim sheet) + Mat_PatnaGlassSign (glass + signboards)
  - Exact 4.0m horizontal / 3.4m + 3.2m vertical grid snap (front facade plane at Blender Y=0 facing -Y -> Godot Z=0 facing +Z)
"""

import os
import sys
import math
import bpy
import bmesh
from mathutils import Vector, Matrix

TEX_DIR = r"c:\Users\rks93\Downloads\Bike_simulator\assets\textures\modular"
OUT_DIR = r"c:\Users\rks93\Downloads\Bike_simulator\assets\models\modular"

# UV band definitions matching build_patna_trim_sheet.py (Blender V=0 bottom, V=1 top)
BAND_LOWER_PLASTER = (0.00, 0.755, 1.00, 0.995)   # damp base at V=0.755, top lintel at V=0.995
BAND_UPPER_PLASTER = (0.00, 0.505, 1.00, 0.745)   # ochre/cream/rose rain-streaked plaster
BAND_BRICK         = (0.00, 0.325, 1.00, 0.495)   # weathered Patna red brick
BAND_SHUTTER       = (0.00, 0.185, 1.00, 0.315)   # horizontal ribbed rolling shutter
BAND_CONCRETE      = (0.00, 0.085, 1.00, 0.175)   # concrete cornice / chhajja / coping
SWATCH_IRON        = (0.005, 0.005, 0.245, 0.075) # rusted dark iron grille/stand
SWATCH_TANK        = (0.255, 0.005, 0.495, 0.075) # sun-faded blue HDPE tank
SWATCH_AWNING      = (0.505, 0.005, 0.745, 0.075) # faded teal corrugated tin awning
SWATCH_WOOD        = (0.755, 0.005, 0.995, 0.075) # aged dark teak wood

# Material #2 UV regions (patna_glass_sign.png 1024x512)
UV_GLASS  = (0.01, 0.02, 0.49, 0.98)
UV_SIGN_0 = (0.505, 0.755, 0.995, 0.995)  # VERMA KIRANA (top strip in PIL -> V 0.75..1.0)
UV_SIGN_1 = (0.505, 0.505, 0.995, 0.745)  # SHARMA HARDWARE
UV_SIGN_2 = (0.505, 0.255, 0.995, 0.495)  # KADAMKUAN MEDICAL
UV_SIGN_3 = (0.505, 0.005, 0.995, 0.245)  # GUPTA STATIONERS


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_materials():
    # Material 1: Shared 2048x2048 weathered Patna Trim Sheet (Albedo + Normal + ORM)
    m_trim = bpy.data.materials.new("Mat_PatnaTrim")
    nt = m_trim.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    # Albedo
    img_alb = bpy.data.images.load(os.path.join(TEX_DIR, "patna_trim_albedo.png"), check_existing=True)
    img_alb.colorspace_settings.name = "sRGB"
    t_alb = nt.nodes.new("ShaderNodeTexImage")
    t_alb.image = img_alb
    nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])

    # Normal (OpenGL)
    img_nrm = bpy.data.images.load(os.path.join(TEX_DIR, "patna_trim_normal.png"), check_existing=True)
    img_nrm.colorspace_settings.name = "Non-Color"
    t_nrm = nt.nodes.new("ShaderNodeTexImage")
    t_nrm.image = img_nrm
    nrm_node = nt.nodes.new("ShaderNodeNormalMap")
    nrm_node.inputs["Strength"].default_value = 1.0
    nt.links.new(t_nrm.outputs["Color"], nrm_node.inputs["Color"])
    nt.links.new(nrm_node.outputs["Normal"], bsdf.inputs["Normal"])

    # ORM packed (R=AO, G=Roughness, B=Metallic)
    img_orm = bpy.data.images.load(os.path.join(TEX_DIR, "patna_trim_orm.png"), check_existing=True)
    img_orm.colorspace_settings.name = "Non-Color"
    t_orm = nt.nodes.new("ShaderNodeTexImage")
    t_orm.image = img_orm
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(t_orm.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])

    # Material 2: Shared Glass + Invented Shop Signboards (with subtle emissive map for dusk)
    m_glass = bpy.data.materials.new("Mat_PatnaGlassSign")
    nt2 = m_glass.node_tree
    nt2.nodes.clear()
    out2 = nt2.nodes.new("ShaderNodeOutputMaterial")
    bsdf2 = nt2.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf2.inputs["Roughness"].default_value = 0.24
    bsdf2.inputs["Metallic"].default_value = 0.12
    nt2.links.new(bsdf2.outputs["BSDF"], out2.inputs["Surface"])

    img_gs = bpy.data.images.load(os.path.join(TEX_DIR, "patna_glass_sign.png"), check_existing=True)
    img_gs.colorspace_settings.name = "sRGB"
    t_gs = nt2.nodes.new("ShaderNodeTexImage")
    t_gs.image = img_gs
    nt2.links.new(t_gs.outputs["Color"], bsdf2.inputs["Base Color"])

    img_em = bpy.data.images.load(os.path.join(TEX_DIR, "patna_glass_sign_emit.png"), check_existing=True)
    img_em.colorspace_settings.name = "sRGB"
    t_em = nt2.nodes.new("ShaderNodeTexImage")
    t_em.image = img_em
    nt2.links.new(t_em.outputs["Color"], bsdf2.inputs["Emission Color"])
    bsdf2.inputs["Emission Strength"].default_value = 0.35

    return m_trim, m_glass


class KitBuilder:
    """Fast bmesh builder mapping every primitive directly into exact trim-sheet UV bands."""

    def __init__(self, name: str, m_trim, m_glass):
        self.name = name
        self.m_trim = m_trim
        self.m_glass = m_glass
        self.bm = bmesh.new()
        self.uv_layer = self.bm.loops.layers.uv.new("UVMap")

    def _project_box_uv(self, faces, uv_rect, u_span=4.0, v_span=3.4, u_off=0.0, v_clamp=True, force_full=False):
        u0, v0, u1, v1 = uv_rect
        du = u1 - u0
        dv = v1 - v0
        for f in faces:
            n = f.normal
            ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
            coords = [l.vert.co for l in f.loops]
            if force_full:
                if ay >= ax and ay >= az:
                    xs = [c.x for c in coords]; zs = [c.z for c in coords]
                    xmin, xmax = min(xs), max(xs); zmin, zmax = min(zs), max(zs)
                    for l in f.loops:
                        tx = (l.vert.co.x - xmin) / max(xmax - xmin, 1e-4)
                        tz = (l.vert.co.z - zmin) / max(zmax - zmin, 1e-4)
                        if n.y > 0:
                            tx = 1.0 - tx
                        l[self.uv_layer].uv = (u0 + tx * du, v0 + tz * dv)
                elif ax >= az:
                    ys = [c.y for c in coords]; zs = [c.z for c in coords]
                    ymin, ymax = min(ys), max(ys); zmin, zmax = min(zs), max(zs)
                    for l in f.loops:
                        ty = (l.vert.co.y - ymin) / max(ymax - ymin, 1e-4)
                        tz = (l.vert.co.z - zmin) / max(zmax - zmin, 1e-4)
                        l[self.uv_layer].uv = (u0 + ty * du, v0 + tz * dv)
                else:
                    xs = [c.x for c in coords]; ys = [c.y for c in coords]
                    xmin, xmax = min(xs), max(xs); ymin, ymax = min(ys), max(ys)
                    for l in f.loops:
                        tx = (l.vert.co.x - xmin) / max(xmax - xmin, 1e-4)
                        ty = (l.vert.co.y - ymin) / max(ymax - ymin, 1e-4)
                        l[self.uv_layer].uv = (u0 + tx * du, v0 + ty * dv)
                continue

            for l in f.loops:
                co = l.vert.co
                if ay >= ax and ay >= az:
                    lu = ((co.x + 2.0 + u_off) / max(u_span, 0.01))
                    lv = (co.z / max(v_span, 0.01))
                elif ax >= az:
                    lu = ((co.y + u_off) / max(u_span, 0.01))
                    lv = (co.z / max(v_span, 0.01))
                else:
                    lu = ((co.x + 2.0 + u_off) / max(u_span, 0.01))
                    lv = ((co.y) / max(v_span, 0.01))
                if v_clamp:
                    lu = max(0.0, min(1.0, lu))
                    lv = max(0.0, min(1.0, lv))
                else:
                    lu = lu - math.floor(lu)
                    lv = max(0.0, min(1.0, lv))
                l[self.uv_layer].uv = (u0 + lu * du, v0 + lv * dv)

    def add_box(self, size, center, uv_rect, mat_idx=0, bevel=0.0, bevel_seg=1, rot_x=0.0, rot_y=0.0, rot_z=0.0, u_span=4.0, v_span=3.4, u_off=0.0, force_full=False, v_clamp=True):
        sx, sy, sz = size
        xf = Matrix.Translation(Vector(center))
        if rot_z != 0.0:
            xf = xf @ Matrix.Rotation(rot_z, 4, "Z")
        if rot_y != 0.0:
            xf = xf @ Matrix.Rotation(rot_y, 4, "Y")
        if rot_x != 0.0:
            xf = xf @ Matrix.Rotation(rot_x, 4, "X")
        xf = xf @ Matrix.Diagonal((sx, sy, sz, 1.0))

        pre_faces = set(self.bm.faces)
        ret = bmesh.ops.create_cube(self.bm, size=1.0, matrix=xf)
        verts = ret["verts"]
        vset = set(verts)
        edges = [e for e in self.bm.edges if e.verts[0] in vset and e.verts[1] in vset]
        if bevel > 0.0:
            bmesh.ops.bevel(
                self.bm,
                geom=edges,
                offset=bevel,
                segments=bevel_seg,
                profile=0.5,
                affect="EDGES",
                clamp_overlap=True,
            )
        faces = [f for f in self.bm.faces if f not in pre_faces and f.is_valid]
        for f in faces:
            f.material_index = mat_idx
            f.smooth = False
        self.bm.normal_update()
        self._project_box_uv(faces, uv_rect, u_span=u_span, v_span=v_span, u_off=u_off, v_clamp=v_clamp, force_full=force_full)
        return faces

    def add_cyl(self, radius, depth, center, segs, uv_rect, mat_idx=0, rot_x=0.0, rot_y=0.0, smooth=True):
        xf = Matrix.Translation(Vector(center))
        if rot_y != 0.0:
            xf = xf @ Matrix.Rotation(rot_y, 4, "Y")
        if rot_x != 0.0:
            xf = xf @ Matrix.Rotation(rot_x, 4, "X")
        ret = bmesh.ops.create_cone(
            self.bm,
            cap_ends=True,
            cap_tris=False,
            segments=segs,
            radius1=radius,
            radius2=radius,
            depth=depth,
            matrix=xf,
        )
        vset = set(ret["verts"])
        faces = [f for f in self.bm.faces if all(v in vset for v in f.verts)]
        for f in faces:
            f.material_index = mat_idx
            f.smooth = smooth
        self.bm.normal_update()
        self._project_box_uv(faces, uv_rect, force_full=True)
        return faces

    def add_lathe_tank(self, center, segs, uv_rect, mat_idx=0):
        """1000L ribbed Sintex-style rooftop HDPE water tank."""
        cx, cy, cz = center
        profile = [
            (0.00, 0.00),
            (0.50, 0.00),
            (0.52, 0.14),
            (0.55, 0.18),  # structural rib 1
            (0.55, 0.24),
            (0.52, 0.28),
            (0.52, 0.44),
            (0.555, 0.48), # rib 2
            (0.555, 0.54),
            (0.52, 0.58),
            (0.52, 0.74),
            (0.555, 0.78), # rib 3
            (0.555, 0.84),
            (0.52, 0.88),
            (0.49, 1.00),
            (0.32, 1.06),  # shoulder
            (0.26, 1.09),  # threaded lid collar
            (0.27, 1.15),  # lid cap
            (0.00, 1.16),
        ]
        rings = []
        for r, h in profile:
            if r < 1e-4:
                v = self.bm.verts.new((cx, cy, cz + h))
                rings.append([v])
            else:
                ring = []
                for i in range(segs):
                    ang = (i / segs) * math.tau
                    ring.append(self.bm.verts.new((cx + math.cos(ang) * r, cy + math.sin(ang) * r, cz + h)))
                rings.append(ring)
        u0, v0, u1, v1 = uv_rect
        du, dv = u1 - u0, v1 - v0
        for ri in range(len(rings) - 1):
            rA = rings[ri]
            rB = rings[ri + 1]
            v_a = v0 + (ri / (len(rings) - 1)) * dv
            v_b = v0 + ((ri + 1) / (len(rings) - 1)) * dv
            if len(rA) == 1:
                for i in range(segs):
                    f = self.bm.faces.new((rA[0], rB[(i + 1) % segs], rB[i]))
                    f.material_index = mat_idx
                    f.smooth = True
                    for l in f.loops:
                        l[self.uv_layer].uv = (u0 + 0.5 * du, v_a)
            elif len(rB) == 1:
                for i in range(segs):
                    f = self.bm.faces.new((rA[i], rA[(i + 1) % segs], rB[0]))
                    f.material_index = mat_idx
                    f.smooth = True
                    for l in f.loops:
                        l[self.uv_layer].uv = (u0 + 0.5 * du, v_b)
            else:
                for i in range(segs):
                    j = (i + 1) % segs
                    f = self.bm.faces.new((rA[i], rA[j], rB[j], rB[i]))
                    f.material_index = mat_idx
                    f.smooth = True
                    ua = u0 + (i / segs) * du
                    ub = u0 + ((i + 1) / segs) * du
                    f.loops[0][self.uv_layer].uv = (ua, v_a)
                    f.loops[1][self.uv_layer].uv = (ub, v_a)
                    f.loops[2][self.uv_layer].uv = (ub, v_b)
                    f.loops[3][self.uv_layer].uv = (ua, v_b)

    def build_object(self):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        mesh = bpy.data.meshes.new(self.name + "_Mesh")
        self.bm.to_mesh(mesh)
        self.bm.free()
        obj = bpy.data.objects.new(self.name, mesh)
        obj.data.materials.append(self.m_trim)
        obj.data.materials.append(self.m_glass)
        bpy.context.scene.collection.objects.link(obj)
        # Compute exact stats
        tris = sum(max(len(p.vertices) - 2, 1) for p in mesh.polygons)
        mats_used = len(set(p.material_index for p in mesh.polygons))
        print(f"  [BUILD] {self.name:30s} | verts={len(mesh.vertices):4d} | tris={tris:4d} | mats={mats_used}")
        return obj, tris, mats_used


# ==============================================================================
# MODULE 1: GROUND-FLOOR SHOPFRONT (4.0m W x 3.4m H x 4.0m D)
# ==============================================================================
def build_shopfront(lod: int, m_trim, m_glass, sign_idx=0):
    name = f"patna_shopfront_a" + ("" if lod == 0 else f"_lod{lod}")
    kb = KitBuilder(name, m_trim, m_glass)
    bv = 0.022 if lod == 0 else 0.0
    bseg = 2 if lod == 0 else 1

    # Structural side & rear shell (leaves recessed shop bay open at front Y=0..0.72)
    kb.add_box((4.0, 3.28, 3.40), (0.0, 2.36, 1.70), BAND_LOWER_PLASTER, bevel=bv if lod == 0 else 0.0, bevel_seg=1)
    # Left & right beveled pilasters framing the recessed shutter bay (bay opening X: -1.48..+1.48)
    kb.add_box((0.52, 0.72, 3.40), (-1.74, 0.36, 1.70), BAND_LOWER_PLASTER, bevel=bv, bevel_seg=bseg, u_off=0.2)
    kb.add_box((0.52, 0.72, 3.40), (1.74, 0.36, 1.70), BAND_LOWER_PLASTER, bevel=bv, bevel_seg=bseg, u_off=1.7)
    # Overhead lintel beam spanning top of shutter bay (Z: 2.52..3.40)
    kb.add_box((2.96, 0.72, 0.88), (0.0, 0.36, 2.96), BAND_LOWER_PLASTER, bevel=bv, bevel_seg=bseg, u_off=0.8)

    # Stepped weathered concrete plinth & front drain apron
    kb.add_box((4.02, 0.90, 0.24), (0.0, 0.16, 0.12), BAND_CONCRETE, bevel=bv, bevel_seg=bseg)
    if lod <= 1:
        kb.add_box((3.04, 0.34, 0.12), (0.0, -0.32, 0.06), BAND_CONCRETE, bevel=0.015 if lod == 0 else 0.0, bevel_seg=1)
        # Side concrete fascia drip band along Z=3.34 (clean stack seam with Module 2!)
        kb.add_box((4.06, 0.82, 0.14), (0.0, 0.28, 3.33), BAND_CONCRETE, bevel=0.018 if lod == 0 else 0.0, bevel_seg=bseg)

    # Recessed rolling shutter bay (back interior wall / dark glass opening at Y=0.72)
    # Dark interior wall visible under the partially raised shutter
    kb.add_box((2.76, 0.08, 0.92), (0.0, 0.70, 0.68), UV_GLASS, mat_idx=1, force_full=True)
    # Partially raised corrugated rolling shutter (Z: 1.02..2.46)
    kb.add_box((2.82, 0.08, 1.44), (0.0, 0.56, 1.74), BAND_SHUTTER, force_full=True)
    if lod == 0:
        # Real 3D horizontal shutter slats for crisp close-up shadow relief!
        for si in range(11):
            sz = 1.09 + si * 0.125
            kb.add_box((2.82, 0.04, 0.075), (0.0, 0.515, sz), BAND_SHUTTER, bevel=0.008, bevel_seg=1, force_full=True)
        # Bottom T-rail handle & twin steel lock clasps
        kb.add_box((2.86, 0.09, 0.07), (0.0, 0.52, 1.02), SWATCH_IRON, bevel=0.008, bevel_seg=1, force_full=True)
        for lx in [-0.72, 0.72]:
            kb.add_box((0.12, 0.08, 0.10), (lx, 0.47, 1.02), SWATCH_IRON, force_full=True)
        # Shutter drum housing box overhead
        kb.add_box((2.94, 0.30, 0.26), (0.0, 0.50, 2.46), BAND_CONCRETE, bevel=0.014, bevel_seg=1, force_full=True)
        # Left & right vertical steel shutter guide tracks
        for gx in [-1.43, 1.43]:
            kb.add_box((0.09, 0.12, 2.34), (gx, 0.53, 1.38), SWATCH_IRON, bevel=0.006, bevel_seg=1, force_full=True)
        # Shop wooden counter lip slightly inside dark open slot
        kb.add_box((2.68, 0.36, 0.08), (0.0, 0.58, 0.72), SWATCH_WOOD, bevel=0.01, bevel_seg=1, force_full=True)
        kb.add_box((2.68, 0.10, 0.48), (0.0, 0.64, 0.46), BAND_BRICK, u_span=2.8, v_span=0.9)

    # Projecting weathered shop signboard fascia (Material #2 UV_SIGN_*)
    sign_uv = [UV_SIGN_0, UV_SIGN_1, UV_SIGN_2, UV_SIGN_3][sign_idx % 4]
    kb.add_box((3.62, 0.14, 0.68), (0.0, -0.14, 2.86), BAND_CONCRETE, bevel=0.015 if lod == 0 else 0.0, bevel_seg=1, force_full=True)
    kb.add_box((3.48, 0.05, 0.60), (0.0, -0.22, 2.86), sign_uv, mat_idx=1, force_full=True)
    if lod <= 1:
        # Angled corrugated tin rain awning projecting out over sidewalk
        kb.add_box((3.72, 0.92, 0.06), (0.0, -0.44, 2.36), SWATCH_AWNING, rot_x=0.22, bevel=0.008 if lod == 0 else 0.0, bevel_seg=1, force_full=True)
        if lod == 0:
            # Corrugation ribs on awning for grazing sun highlights
            for ri in range(13):
                rx = -1.68 + ri * 0.28
                kb.add_box((0.04, 0.90, 0.035), (rx, -0.44, 2.39), SWATCH_AWNING, rot_x=0.22, force_full=True)
            # Diagonal rusted iron pipe struts bracing awning to pilasters
            for sx in [-1.62, 1.62]:
                kb.add_cyl(0.022, 0.88, (sx, -0.34, 2.12), 8, SWATCH_IRON, rot_x=-0.88)
            # Pilaster meter box & rainwater downpipe aligning across floors at X=+1.82
            kb.add_box((0.28, 0.12, 0.36), (-1.74, -0.06, 1.65), SWATCH_IRON, bevel=0.01, bevel_seg=1, force_full=True)
            kb.add_cyl(0.048, 3.40, (1.82, -0.06, 1.70), 8, BAND_CONCRETE)
            for cz in [0.55, 1.65, 2.75]:
                kb.add_box((0.14, 0.10, 0.05), (1.82, -0.03, cz), SWATCH_IRON, force_full=True)
            # Thin conduit pipe next to meter box
            kb.add_cyl(0.018, 2.05, (-1.64, -0.02, 2.38), 6, SWATCH_IRON)

    return kb.build_object()


# ==============================================================================
# MODULE 2: UPPER FLOOR W/ RECESSED BALCONY & IRON GRILLE (4.0m W x 3.2m H x 4.0m D)
# ==============================================================================
def build_upper_balcony(lod: int, m_trim, m_glass):
    name = "patna_upper_balcony_a" + ("" if lod == 0 else f"_lod{lod}")
    kb = KitBuilder(name, m_trim, m_glass)
    bv = 0.020 if lod == 0 else 0.0
    bseg = 2 if lod == 0 else 1

    # Rear main wall mass behind balcony alcove (Y: 0.96..4.00)
    kb.add_box((4.0, 3.04, 3.20), (0.0, 2.48, 1.60), BAND_UPPER_PLASTER, bevel=bv if lod == 0 else 0.0, bevel_seg=1, u_off=0.5, v_span=3.2)
    # Side wing wall right (X: +0.96..+2.00, solid bedroom bay!)
    kb.add_box((1.04, 0.96, 3.20), (1.48, 0.48, 1.60), BAND_UPPER_PLASTER, bevel=bv, bevel_seg=bseg, u_off=1.9, v_span=3.2)
    # Narrow left partition framing balcony alcove (X: -2.00..-1.76)
    kb.add_box((0.24, 0.96, 3.20), (-1.88, 0.48, 1.60), BAND_UPPER_PLASTER, bevel=bv, bevel_seg=bseg, u_off=0.1, v_span=3.2)

    # Balcony floor slab & ceiling soffit + slight cantilever overhang (0.28m front!)
    kb.add_box((4.02, 1.24, 0.16), (0.0, 0.34, 0.08), BAND_CONCRETE, bevel=bv, bevel_seg=bseg)
    kb.add_box((4.04, 1.26, 0.18), (0.0, 0.33, 3.11), BAND_CONCRETE, bevel=bv, bevel_seg=bseg)

    # Balcony masonry dado parapet (bottom 0.44m) + concrete coping rail
    kb.add_box((2.72, 0.18, 0.44), (-0.40, -0.18, 0.38), BAND_BRICK, bevel=0.014 if lod == 0 else 0.0, bevel_seg=1, u_span=2.8, v_span=1.0)
    kb.add_box((2.76, 0.24, 0.08), (-0.40, -0.18, 0.63), BAND_CONCRETE, bevel=0.012 if lod == 0 else 0.0, bevel_seg=1, force_full=True)

    # Welded Indian iron balcony grille / railing (Z: 0.67..1.28)
    if lod == 0:
        # Top, mid, and bottom horizontal steel bars
        for rz in [0.70, 0.98, 1.26]:
            kb.add_box((2.72, 0.04, 0.04), (-0.40, -0.18, rz), SWATCH_IRON, bevel=0.004, bevel_seg=1, force_full=True)
        # Vertical square pickets spaced evenly across 2.72m
        for pi in range(15):
            px = -1.70 + pi * 0.185
            kb.add_box((0.028, 0.028, 0.58), (px, -0.18, 0.97), SWATCH_IRON, force_full=True)
        # Corner security posts rising full height to soffit (real Patna balcony cage look!)
        for px in [-1.72, -0.40, 0.90]:
            kb.add_box((0.045, 0.045, 2.40), (px, -0.18, 1.84), SWATCH_IRON, force_full=True)
    elif lod == 1:
        kb.add_box((2.72, 0.04, 0.05), (-0.40, -0.18, 1.26), SWATCH_IRON, force_full=True)
        kb.add_box((2.72, 0.04, 0.04), (-0.40, -0.18, 0.96), SWATCH_IRON, force_full=True)
        for pi in range(7):
            px = -1.68 + pi * 0.42
            kb.add_box((0.032, 0.032, 0.60), (px, -0.18, 0.97), SWATCH_IRON, force_full=True)
    else:
        # LOD2 simplified rail band
        kb.add_box((2.72, 0.05, 0.58), (-0.40, -0.18, 0.96), SWATCH_IRON, force_full=True)

    # Recessed balcony doorway (X: -1.35..-0.45, Z: 0.16..2.22)
    kb.add_box((0.92, 0.06, 2.06), (-0.90, 0.95, 1.19), SWATCH_WOOD, force_full=True)
    kb.add_box((0.68, 0.04, 0.90), (-0.90, 0.91, 1.62), UV_GLASS, mat_idx=1, force_full=True)
    if lod <= 1:
        # Beveled door frame
        for fx in [-1.36, -0.44]:
            kb.add_box((0.09, 0.14, 2.08), (fx, 0.91, 1.20), BAND_CONCRETE, bevel=0.01 if lod == 0 else 0.0, bevel_seg=1, force_full=True)
        kb.add_box((1.02, 0.14, 0.10), (-0.90, 0.91, 2.26), BAND_CONCRETE, bevel=0.01 if lod == 0 else 0.0, bevel_seg=1, force_full=True)

    # Balcony casement window (X: -0.05..+0.78, Z: 0.92..2.18)
    kb.add_box((0.86, 0.05, 1.24), (0.36, 0.94, 1.54), UV_GLASS, mat_idx=1, force_full=True)
    if lod <= 1:
        # Frame + mullion + transom
        for fx in [-0.07, 0.79]:
            kb.add_box((0.07, 0.12, 1.28), (fx, 0.91, 1.54), SWATCH_WOOD, force_full=True)
        kb.add_box((0.92, 0.12, 0.07), (0.36, 0.91, 2.18), SWATCH_WOOD, force_full=True)
        kb.add_box((0.92, 0.14, 0.08), (0.36, 0.89, 0.90), BAND_CONCRETE, force_full=True)
        if lod == 0:
            kb.add_box((0.045, 0.08, 1.22), (0.36, 0.91, 1.54), SWATCH_WOOD, force_full=True)
            kb.add_box((0.84, 0.08, 0.045), (0.36, 0.91, 1.56), SWATCH_WOOD, force_full=True)
            # Extruded concrete balcony chhajja sunshade above door & window
            kb.add_box((2.46, 0.44, 0.09), (-0.28, 0.74, 2.40), BAND_CONCRETE, rot_x=0.14, bevel=0.012, bevel_seg=1, force_full=True)

    # Right wing bedroom window (X: +1.18..+1.78, Z: 1.05..2.22) + extruded chhajja + iron grille + AC unit!
    kb.add_box((0.64, 0.05, 1.12), (1.48, -0.01, 1.64), UV_GLASS, mat_idx=1, force_full=True)
    if lod <= 1:
        for fx in [1.14, 1.82]:
            kb.add_box((0.07, 0.12, 1.18), (fx, -0.04, 1.64), SWATCH_WOOD, force_full=True)
        kb.add_box((0.76, 0.12, 0.07), (1.48, -0.04, 2.24), SWATCH_WOOD, force_full=True)
        kb.add_box((0.78, 0.16, 0.09), (1.48, -0.06, 1.04), BAND_CONCRETE, force_full=True)
        # Extruded sloped chhajja overhead
        kb.add_box((0.92, 0.42, 0.085), (1.48, -0.19, 2.38), BAND_CONCRETE, rot_x=0.18, bevel=0.012 if lod == 0 else 0.0, bevel_seg=1, force_full=True)
        if lod == 0:
            kb.add_box((0.04, 0.08, 1.12), (1.48, -0.04, 1.64), SWATCH_WOOD, force_full=True)
            for gz in [1.30, 1.64, 1.98]:
                kb.add_box((0.66, 0.025, 0.025), (1.48, -0.07, gz), SWATCH_IRON, force_full=True)
            # Split-AC outdoor unit below bedroom window on L-brackets
            kb.add_box((0.64, 0.28, 0.46), (1.42, -0.18, 0.56), BAND_CONCRETE, bevel=0.014, bevel_seg=1, force_full=True)
            kb.add_cyl(0.15, 0.05, (1.30, -0.32, 0.56), 12, SWATCH_IRON, rot_x=math.pi * 0.5)
            for bx in [1.18, 1.66]:
                kb.add_box((0.04, 0.30, 0.04), (bx, -0.16, 0.32), SWATCH_IRON, force_full=True)
            # Vertical rainwater downpipe aligning with Module 1 & Module 3 at X=+1.82
            kb.add_cyl(0.048, 3.20, (1.82, -0.06, 1.60), 8, BAND_CONCRETE)
            for cz in [0.5, 1.6, 2.7]:
                kb.add_box((0.14, 0.10, 0.05), (1.82, -0.03, cz), SWATCH_IRON, force_full=True)

    return kb.build_object()


# ==============================================================================
# MODULE 3: ROOFTOP PARAPET + STAIRWELL HOOD + 1000L WATER TANK (4.0m W x 4.0m D)
# ==============================================================================
def build_rooftop_tank(lod: int, m_trim, m_glass):
    name = "patna_rooftop_tank_a" + ("" if lod == 0 else f"_lod{lod}")
    kb = KitBuilder(name, m_trim, m_glass)
    bv = 0.020 if lod == 0 else 0.0
    bseg = 2 if lod == 0 else 1

    # Continuous cantilevered concrete roof slab & drip cornice (seamless match w/ Module 2 top!)
    kb.add_box((4.08, 4.18, 0.20), (0.0, 1.91, 0.10), BAND_CONCRETE, bevel=bv, bevel_seg=bseg)

    # Exposed weathered Patna brick perimeter parapet walls (Z: 0.20..1.18)
    kb.add_box((4.00, 0.24, 0.98), (0.0, 0.04, 0.69), BAND_BRICK, bevel=bv if lod == 0 else 0.0, bevel_seg=1, v_span=1.2)
    kb.add_box((4.00, 0.24, 0.98), (0.0, 3.88, 0.69), BAND_BRICK, v_span=1.2)
    kb.add_box((0.24, 3.64, 0.98), (-1.88, 1.96, 0.69), BAND_BRICK, v_span=1.2)
    kb.add_box((0.24, 3.64, 0.98), (1.88, 1.96, 0.69), BAND_BRICK, v_span=1.2)

    # Chamfered concrete coping stones capping parapet walls
    kb.add_box((4.10, 0.34, 0.10), (0.0, 0.04, 1.22), BAND_CONCRETE, bevel=0.014 if lod == 0 else 0.0, bevel_seg=bseg)
    kb.add_box((4.10, 0.34, 0.10), (0.0, 3.88, 1.22), BAND_CONCRETE)
    kb.add_box((0.34, 3.68, 0.10), (-1.88, 1.96, 1.22), BAND_CONCRETE)
    kb.add_box((0.34, 3.68, 0.10), (1.88, 1.96, 1.22), BAND_CONCRETE)

    if lod <= 1:
        # Stepped front decorative pilasters & rainwater scupper spouts
        for px in [-1.86, 0.0, 1.86]:
            kb.add_box((0.34, 0.32, 1.16), (px, 0.02, 0.78), BAND_UPPER_PLASTER, bevel=0.014 if lod == 0 else 0.0, bevel_seg=1, force_full=True)
            kb.add_box((0.40, 0.38, 0.09), (px, 0.02, 1.40), BAND_CONCRETE, bevel=0.012 if lod == 0 else 0.0, bevel_seg=1, force_full=True)
        for sx in [-0.95, 1.82]:
            kb.add_cyl(0.055, 0.42, (sx, -0.14, 0.34), 8, BAND_CONCRETE, rot_x=math.pi * 0.5)

    # Stairwell mumty hood (back-left X: -1.65..-0.05, Y: 1.85..3.70, Z: 0.20..2.18)
    kb.add_box((1.62, 1.84, 1.98), (-0.86, 2.76, 1.19), BAND_LOWER_PLASTER, bevel=bv if lod == 0 else 0.0, bevel_seg=1, v_span=2.2)
    # Overhanging concrete stairwell roof slab
    kb.add_box((1.88, 2.10, 0.14), (-0.86, 2.76, 2.22), BAND_CONCRETE, bevel=0.016 if lod == 0 else 0.0, bevel_seg=bseg)
    if lod <= 1:
        # Recessed teak terrace access door + concrete frame
        kb.add_box((0.78, 0.08, 1.56), (-0.86, 1.81, 0.98), SWATCH_WOOD, force_full=True)
        kb.add_box((0.92, 0.12, 0.09), (-0.86, 1.79, 1.80), BAND_CONCRETE, force_full=True)
        for dx in [-1.28, -0.44]:
            kb.add_box((0.08, 0.12, 1.58), (dx, 1.79, 0.99), BAND_CONCRETE, force_full=True)
        # Small louvered vent grille
        kb.add_box((0.46, 0.06, 0.24), (-0.86, 1.80, 1.96), SWATCH_IRON, force_full=True)

    # Elevated steel angle-iron water tank stand (front-right X: +0.92, Y: 1.52)
    tx, ty = 0.92, 1.52
    stand_h = 0.92
    if lod <= 1:
        for lx in [-0.46, 0.46]:
            for ly in [-0.46, 0.46]:
                kb.add_box((0.06, 0.06, stand_h), (tx + lx, ty + ly, 0.20 + stand_h * 0.5), SWATCH_IRON, force_full=True)
        # Top platform cross-beams
        for ly in [-0.46, 0.0, 0.46]:
            kb.add_box((1.02, 0.06, 0.06), (tx, ty + ly, 0.20 + stand_h), SWATCH_IRON, force_full=True)
        if lod == 0:
            for lx in [-0.46, 0.46]:
                kb.add_box((0.05, 0.96, 0.05), (tx + lx, ty, 0.20 + stand_h * 0.45), SWATCH_IRON, force_full=True)
    else:
        kb.add_box((0.96, 0.96, stand_h), (tx, ty, 0.20 + stand_h * 0.5), SWATCH_IRON, force_full=True)

    # 1000L ribbed blue HDPE rooftop water tank
    tank_segs = 18 if lod == 0 else (10 if lod == 1 else 8)
    kb.add_lathe_tank((tx, ty, 0.20 + stand_h + 0.02), tank_segs, SWATCH_TANK)
    if lod == 0:
        # PVC outlet pipe running from tank base down toward front parapet downpipe
        kb.add_cyl(0.032, 1.15, (tx + 0.58, ty - 0.12, 0.20 + stand_h + 0.18), 8, BAND_CONCRETE, rot_y=math.pi * 0.5)
        kb.add_cyl(0.032, 1.25, (tx + 0.90, ty - 0.72, 0.20 + stand_h + 0.18), 8, BAND_CONCRETE, rot_x=math.pi * 0.5)
        kb.add_cyl(0.042, 0.96, (1.82, 0.18, 0.68), 8, BAND_CONCRETE)
        # Rebar / antenna clothesline pole stub sticking out of parapet pilaster
        kb.add_cyl(0.022, 0.72, (-1.86, 0.02, 1.78), 6, SWATCH_IRON)
        kb.add_cyl(0.022, 0.72, (0.0, 0.02, 1.78), 6, SWATCH_IRON)
        kb.add_cyl(0.008, 1.88, (-0.93, 0.02, 2.02), 6, SWATCH_IRON, rot_y=math.pi * 0.5)

    return kb.build_object()


def export_single(obj, out_path):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format="NONE",
    )


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    reset_scene()
    m_trim, m_glass = make_materials()

    print("=== Building Phase 1 Step 1A Patna Modular Sample Kit ===")
    modules = []
    for builder_fn in [build_shopfront, build_upper_balcony, build_rooftop_tank]:
        for lod in [0, 1, 2]:
            obj, tris, mats = builder_fn(lod, m_trim, m_glass)
            out_glb = os.path.join(OUT_DIR, obj.name + ".glb")
            export_single(obj, out_glb)
            modules.append((obj.name, tris, mats, os.path.getsize(out_glb)))
            bpy.data.objects.remove(obj, do_unlink=True)

    # Also export 3 extra sign-variant shopfronts (Wait: keep Step 1A strictly 3 base modules;
    # the test row swaps UV/signboard variant inside Godot using our 2nd material or 1 extra build?
    # Let's stick strictly to the 3 sample modules requested!)
    print("\n=== Export Summary ===")
    for name, tris, mats, fsize in modules:
        print(f"  {name:32s} | tris={tris:4d} | mats={mats} | size={fsize // 1024:4d} KB")


if __name__ == "__main__":
    main()
