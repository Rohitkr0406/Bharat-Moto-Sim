"""Author the Phase 1 Step 1A.1 Patna modular building sample kit in Blender 5.3:
  1. patna_shopfront_a        (4.0m W x 3.4m H x 4.0m D) - half-shuttered ground shopfront
  2. patna_shopfront_open_a   (4.0m W x 3.6m H x 4.0m D) - OPEN shopfront w/ raised shutter, shelves, goods, counter, interior LED strip
  3. patna_upper_balcony_a    (4.0m W x 3.2m H x 4.0m D) - upper floor w/ recessed balcony & iron grille
  4. patna_rooftop_tank_a     (4.0m W x 2.3m H x 4.0m D) - rooftop parapet + stairwell hood + 1000L tank

Step 1A.1 fixes:
  - True world-meter texel density on ALL sides (zero stretched/squished side walls!)
  - Concrete trim mapped cleanly without vertical stretching or woody streaks
  - UV2 lightmap unwrap (non-overlapping smart_project) on EVERY LOD0/LOD1/LOD2 mesh!
  - Updated UV_GLASS / UV_LED_STRIP for HarfBuzz Hindi/Hinglish signboard atlas
  - Max 2 materials per module, lean GLBs (export_image_format="NONE")
"""

import os
import math
import bpy
import bmesh
from mathutils import Vector, Matrix

_REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
TEX_DIR = os.path.join(_REPO_ROOT, "assets", "textures", "modular")
OUT_DIR = os.path.join(_REPO_ROOT, "assets", "models", "modular")

# UV band definitions matching revised build_patna_trim_sheet.py (Blender V=0 bottom, V=1 top)
BAND_LOWER_PLASTER = (0.00, 0.755, 1.00, 0.995)   # damp base at V=0.755, clean cream lime above
BAND_UPPER_PLASTER = (0.00, 0.505, 1.00, 0.745)   # neutral matte stucco (tinted in Godot per building!)
BAND_BRICK         = (0.00, 0.325, 1.00, 0.495)   # weathered Patna red brick + efflorescence
BAND_SHUTTER       = (0.00, 0.185, 1.00, 0.315)   # horizontal ribbed rolling shutter + rust/mud
BAND_CONCRETE      = (0.00, 0.085, 1.00, 0.175)   # matte poured concrete (no streaks!)
SWATCH_IRON        = (0.005, 0.005, 0.245, 0.075) # rusted dark iron grille/stand
SWATCH_TANK        = (0.255, 0.005, 0.495, 0.075) # sun-faded blue HDPE tank / shop jars
SWATCH_AWNING      = (0.505, 0.005, 0.745, 0.075) # faded teal corrugated tin awning
SWATCH_WOOD        = (0.755, 0.005, 0.995, 0.075) # aged dark teak wood (doors/shelves/counter only!)

# Material #2 UV regions (patna_glass_sign.png 1024x512, HarfBuzz Hindi/Hinglish)
UV_GLASS     = (0.01, 0.135, 0.49, 0.985)
UV_LED_STRIP = (0.02, 0.015, 0.48, 0.105)
UV_SIGN_0    = (0.505, 0.755, 0.995, 0.995)  # वर्मा किराना
UV_SIGN_1    = (0.505, 0.505, 0.995, 0.745)  # शर्मा हार्डवेयर & पेंट्स
UV_SIGN_2    = (0.505, 0.255, 0.995, 0.495)  # कदमकुआँ मेडिकल
UV_SIGN_3    = (0.505, 0.005, 0.995, 0.245)  # गुप्ता स्टेशनर्स


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_materials():
    m_trim = bpy.data.materials.new("Mat_PatnaTrim")
    m_trim.use_nodes = True
    nt = m_trim.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    img_alb = bpy.data.images.load(os.path.join(TEX_DIR, "patna_trim_albedo.png"), check_existing=True)
    img_alb.colorspace_settings.name = "sRGB"
    t_alb = nt.nodes.new("ShaderNodeTexImage"); t_alb.image = img_alb
    nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])

    img_nrm = bpy.data.images.load(os.path.join(TEX_DIR, "patna_trim_normal.png"), check_existing=True)
    img_nrm.colorspace_settings.name = "Non-Color"
    t_nrm = nt.nodes.new("ShaderNodeTexImage"); t_nrm.image = img_nrm
    nrm_node = nt.nodes.new("ShaderNodeNormalMap"); nrm_node.inputs["Strength"].default_value = 0.65
    nt.links.new(t_nrm.outputs["Color"], nrm_node.inputs["Color"])
    nt.links.new(nrm_node.outputs["Normal"], bsdf.inputs["Normal"])

    img_orm = bpy.data.images.load(os.path.join(TEX_DIR, "patna_trim_orm.png"), check_existing=True)
    img_orm.colorspace_settings.name = "Non-Color"
    t_orm = nt.nodes.new("ShaderNodeTexImage"); t_orm.image = img_orm
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(t_orm.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])

    m_glass = bpy.data.materials.new("Mat_PatnaGlassSign")
    m_glass.use_nodes = True
    nt2 = m_glass.node_tree
    nt2.nodes.clear()
    out2 = nt2.nodes.new("ShaderNodeOutputMaterial")
    bsdf2 = nt2.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf2.inputs["Roughness"].default_value = 0.42
    bsdf2.inputs["Metallic"].default_value = 0.08
    nt2.links.new(bsdf2.outputs["BSDF"], out2.inputs["Surface"])

    img_gs = bpy.data.images.load(os.path.join(TEX_DIR, "patna_glass_sign.png"), check_existing=True)
    img_gs.colorspace_settings.name = "sRGB"
    t_gs = nt2.nodes.new("ShaderNodeTexImage"); t_gs.image = img_gs
    nt2.links.new(t_gs.outputs["Color"], bsdf2.inputs["Base Color"])

    img_em = bpy.data.images.load(os.path.join(TEX_DIR, "patna_glass_sign_emit.png"), check_existing=True)
    img_em.colorspace_settings.name = "sRGB"
    t_em = nt2.nodes.new("ShaderNodeTexImage"); t_em.image = img_em
    nt2.links.new(t_em.outputs["Color"], bsdf2.inputs["Emission Color"])
    bsdf2.inputs["Emission Strength"].default_value = 0.25

    return m_trim, m_glass


class KitBuilder:
    def __init__(self, name: str, m_trim, m_glass):
        self.name = name
        self.m_trim = m_trim
        self.m_glass = m_glass
        self.bm = bmesh.new()
        self.uv_layer = self.bm.loops.layers.uv.new("UVMap")

    def _project_box_uv(self, faces, uv_rect, u_span=4.0, v_span=3.4, u_off=0.0, v_off=0.0, force_full=False, wrap_u=True):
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

            # World-meter texel-density box projection (identical density on front & side walls!)
            # Shift by floor(min_u) ONCE per face so a 4.0m quad spans [0.0, 1.0] instead of wrapping 1.0 -> 0.0!
            raw_uvs = []
            for l in f.loops:
                co = l.vert.co
                if ay >= ax and ay >= az:
                    lu = (co.x + 2.0 + u_off) / max(u_span, 0.01)
                    lv = (co.z - v_off) / max(v_span, 0.01)
                elif ax >= az:
                    lu = (co.y + u_off) / max(u_span, 0.01)
                    lv = (co.z - v_off) / max(v_span, 0.01)
                else:
                    lu = (co.x + 2.0 + u_off) / max(u_span, 0.01)
                    lv = (co.y - v_off) / max(v_span, 0.01)
                raw_uvs.append((lu, lv))
            u_shift = math.floor(min(p[0] for p in raw_uvs)) if wrap_u else 0.0
            for l, (lu, lv) in zip(f.loops, raw_uvs):
                if wrap_u:
                    lu = lu - u_shift
                else:
                    lu = max(0.0, min(1.0, lu))
                lv = max(0.02, min(0.98, lv))
                l[self.uv_layer].uv = (u0 + max(0.0, min(1.0, lu)) * du, v0 + lv * dv)

    def add_box(self, size, center, uv_rect, mat_idx=0, bevel=0.0, bevel_seg=1, rot_x=0.0, rot_y=0.0, rot_z=0.0, u_span=4.0, v_span=3.4, u_off=0.0, v_off=0.0, force_full=False, wrap_u=True):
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
        vset = set(ret["verts"])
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
        # Keep concrete trim proportional (never vertically stretched/striped)
        if uv_rect == BAND_CONCRETE and not force_full and u_span == 4.0 and v_span == 3.4:
            u_span = 2.4
            v_span = 0.85
            v_off = center[2] - sz * 0.5
        self._project_box_uv(faces, uv_rect, u_span=u_span, v_span=v_span, u_off=u_off, v_off=v_off, force_full=force_full, wrap_u=wrap_u)
        return faces

    def add_sign_plate(self, size, center, uv_rect, mat_idx=1):
        """Thin signboard box where ONLY the front (-Y) face carries signboard text; edges stay clean concrete!"""
        faces = self.add_box(size, center, BAND_CONCRETE, mat_idx=0)
        for f in faces:
            if f.normal.y < -0.8:
                f.material_index = mat_idx
                self._project_box_uv([f], uv_rect, force_full=True)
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
        cx, cy, cz = center
        profile = [
            (0.00, 0.00), (0.50, 0.00), (0.52, 0.14),
            (0.55, 0.18), (0.55, 0.24), (0.52, 0.28),
            (0.52, 0.44), (0.555, 0.48), (0.555, 0.54),
            (0.52, 0.58), (0.52, 0.74), (0.555, 0.78),
            (0.555, 0.84), (0.52, 0.88), (0.49, 1.00),
            (0.32, 1.06), (0.26, 1.09), (0.27, 1.15), (0.00, 1.16),
        ]
        rings = []
        for r, h in profile:
            if r < 1e-4:
                rings.append([self.bm.verts.new((cx, cy, cz + h))])
            else:
                rings.append([self.bm.verts.new((cx + math.cos((i / segs) * math.tau) * r, cy + math.sin((i / segs) * math.tau) * r, cz + h)) for i in range(segs)])
        u0, v0, u1, v1 = uv_rect
        du, dv = u1 - u0, v1 - v0
        for ri in range(len(rings) - 1):
            rA, rB = rings[ri], rings[ri + 1]
            v_a = v0 + (ri / (len(rings) - 1)) * dv
            v_b = v0 + ((ri + 1) / (len(rings) - 1)) * dv
            if len(rA) == 1:
                for i in range(segs):
                    f = self.bm.faces.new((rA[0], rB[(i + 1) % segs], rB[i]))
                    f.material_index = mat_idx; f.smooth = True
                    for l in f.loops: l[self.uv_layer].uv = (u0 + 0.5 * du, v_a)
            elif len(rB) == 1:
                for i in range(segs):
                    f = self.bm.faces.new((rA[i], rA[(i + 1) % segs], rB[0]))
                    f.material_index = mat_idx; f.smooth = True
                    for l in f.loops: l[self.uv_layer].uv = (u0 + 0.5 * du, v_b)
            else:
                for i in range(segs):
                    j = (i + 1) % segs
                    f = self.bm.faces.new((rA[i], rA[j], rB[j], rB[i]))
                    f.material_index = mat_idx; f.smooth = True
                    ua = u0 + (i / segs) * du; ub = u0 + ((i + 1) / segs) * du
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

        # Generate non-overlapping UV2 lightmap channel (ready for Godot LightmapGI in Step 1B!)
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        uv2 = mesh.uv_layers.new(name="UV2")
        mesh.uv_layers.active = uv2
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.02, scale_to_bounds=True)
        bpy.ops.object.mode_set(mode="OBJECT")
        # Restore primary UVMap as active for rendering/export
        mesh.uv_layers.active = mesh.uv_layers["UVMap"]
        mesh.uv_layers["UVMap"].active_render = True

        tris = sum(max(len(p.vertices) - 2, 1) for p in mesh.polygons)
        mats_used = len(set(p.material_index for p in mesh.polygons))
        has_uv2 = ("UV2" in mesh.uv_layers)
        print(f"  [BUILD] {self.name:30s} | verts={len(mesh.vertices):4d} | tris={tris:4d} | mats={mats_used} | uv2={has_uv2}")
        return obj, tris, mats_used


# ==============================================================================
# MODULE 1: HALF-SHUTTERED GROUND SHOPFRONT (4.0m W x 3.4m H x 4.0m D)
# ==============================================================================
def build_shopfront(lod: int, m_trim, m_glass, sign_idx=0):
    name = "patna_shopfront_a" + ("" if lod == 0 else f"_lod{lod}")
    kb = KitBuilder(name, m_trim, m_glass)
    bv = 0.020 if lod == 0 else 0.0
    bseg = 2 if lod == 0 else 1

    kb.add_box((4.0, 3.28, 3.40), (0.0, 2.36, 1.70), BAND_LOWER_PLASTER, bevel=bv if lod == 0 else 0.0, bevel_seg=1)
    kb.add_box((0.52, 0.72, 3.40), (-1.74, 0.36, 1.70), BAND_LOWER_PLASTER, bevel=bv, bevel_seg=bseg, u_off=0.2)
    kb.add_box((0.52, 0.72, 3.40), (1.74, 0.36, 1.70), BAND_LOWER_PLASTER, bevel=bv, bevel_seg=bseg, u_off=1.7)
    kb.add_box((2.96, 0.72, 0.88), (0.0, 0.36, 2.96), BAND_LOWER_PLASTER, bevel=bv, bevel_seg=bseg, u_off=0.8)

    kb.add_box((4.02, 0.90, 0.24), (0.0, 0.16, 0.12), BAND_CONCRETE, bevel=bv, bevel_seg=bseg)
    if lod <= 1:
        kb.add_box((3.04, 0.34, 0.12), (0.0, -0.32, 0.06), BAND_CONCRETE, bevel=0.014 if lod == 0 else 0.0, bevel_seg=1)
        kb.add_box((4.06, 0.82, 0.14), (0.0, 0.28, 3.33), BAND_CONCRETE, bevel=0.016 if lod == 0 else 0.0, bevel_seg=bseg)

    kb.add_box((2.76, 0.08, 0.92), (0.0, 0.70, 0.68), UV_GLASS, mat_idx=1, force_full=True)
    kb.add_box((2.82, 0.08, 1.44), (0.0, 0.56, 1.74), BAND_SHUTTER, force_full=True)
    if lod == 0:
        for si in range(11):
            kb.add_box((2.82, 0.04, 0.075), (0.0, 0.515, 1.09 + si * 0.125), BAND_SHUTTER, bevel=0.007, bevel_seg=1, force_full=True)
        kb.add_box((2.86, 0.09, 0.07), (0.0, 0.52, 1.02), SWATCH_IRON, bevel=0.007, bevel_seg=1, force_full=True)
        for lx in [-0.72, 0.72]:
            kb.add_box((0.12, 0.08, 0.10), (lx, 0.47, 1.02), SWATCH_IRON, force_full=True)
        kb.add_box((2.94, 0.30, 0.26), (0.0, 0.50, 2.46), BAND_CONCRETE, bevel=0.014, bevel_seg=1)
        for gx in [-1.43, 1.43]:
            kb.add_box((0.09, 0.12, 2.34), (gx, 0.53, 1.38), SWATCH_IRON, bevel=0.006, bevel_seg=1, force_full=True)
        kb.add_box((2.68, 0.36, 0.08), (0.0, 0.58, 0.72), SWATCH_WOOD, bevel=0.01, bevel_seg=1, force_full=True)
        kb.add_box((2.68, 0.10, 0.48), (0.0, 0.64, 0.46), BAND_BRICK, u_span=2.8, v_span=0.9)

    sign_uv = [UV_SIGN_0, UV_SIGN_1, UV_SIGN_2, UV_SIGN_3][sign_idx % 4]
    kb.add_box((3.62, 0.14, 0.68), (0.0, -0.14, 2.86), BAND_CONCRETE, bevel=0.014 if lod == 0 else 0.0, bevel_seg=1)
    kb.add_sign_plate((3.48, 0.03, 0.60), (0.0, -0.22, 2.86), sign_uv, mat_idx=1)
    if lod <= 1:
        kb.add_box((3.72, 0.92, 0.06), (0.0, -0.44, 2.36), SWATCH_AWNING, rot_x=0.22, bevel=0.008 if lod == 0 else 0.0, bevel_seg=1, force_full=True)
        if lod == 0:
            for ri in range(13):
                kb.add_box((0.04, 0.90, 0.035), (-1.68 + ri * 0.28, -0.44, 2.39), SWATCH_AWNING, rot_x=0.22, force_full=True)
            for sx in [-1.62, 1.62]:
                kb.add_cyl(0.022, 0.88, (sx, -0.34, 2.12), 8, SWATCH_IRON, rot_x=-0.88)
            kb.add_box((0.28, 0.12, 0.36), (-1.74, -0.06, 1.65), SWATCH_IRON, bevel=0.01, bevel_seg=1, force_full=True)
            kb.add_cyl(0.048, 3.40, (1.82, -0.06, 1.70), 8, BAND_CONCRETE)
            for cz in [0.55, 1.65, 2.75]:
                kb.add_box((0.14, 0.10, 0.05), (1.82, -0.03, cz), SWATCH_IRON, force_full=True)
            kb.add_cyl(0.018, 2.05, (-1.64, -0.02, 2.38), 6, SWATCH_IRON)

    return kb.build_object()


# ==============================================================================
# MODULE 2: OPEN-SHOP VARIANT (4.0m W x 3.6m H x 4.0m D)
# Raised shutter, deep lit interior, 3-tier shelves w/ goods, sales counter, LED tube!
# ==============================================================================
def bake_interior_ao(obj, cavity_depth: float, cavity_half_w: float, floor_z: float, ceil_z: float, lod: int = 0):
    """Bake soft vertex-color AO into open-shop cavity so floor, back wall, corners,
    and wall-meets-floor crease read clearly darker than the sunlit front step (zero runtime lights).
    """
    mesh = obj.data
    if lod <= 1:
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bm.faces.ensure_lookup_table()
        # Subdivide only large structural cavity shell planes (floor, back wall, side walls, soffit) for smooth contact shadows.
        def _cut_plane(p_co, p_no):
            cut_faces = [
                f for f in bm.faces
                if f.calc_area() > 0.35
                and any(
                    v.co.y >= -0.02 and v.co.y <= cavity_depth + 0.08
                    and abs(v.co.x) <= cavity_half_w + 0.16
                    and v.co.z >= floor_z - 0.04 and v.co.z <= ceil_z + 0.10
                    for v in f.verts
                )
            ]
            if not cut_faces:
                return
            geom = list(set(cut_faces) | {e for f in cut_faces for e in f.edges} | {v for f in cut_faces for v in f.verts})
            bmesh.ops.bisect_plane(bm, geom=geom, plane_co=p_co, plane_no=p_no, clear_inner=False, clear_outer=False)

        for y_cut in ((0.35, 0.90, 1.45) if lod == 0 else (0.90,)):
            if y_cut < cavity_depth - 0.12:
                _cut_plane((0.0, y_cut, 0.0), (0.0, 1.0, 0.0))
        for z_cut in ((floor_z + 0.18, floor_z + 0.44, ceil_z - 0.36) if lod == 0 else (floor_z + 0.30, ceil_z - 0.36)):
            if floor_z + 0.05 < z_cut < ceil_z - 0.05:
                _cut_plane((0.0, 0.0, z_cut), (0.0, 0.0, 1.0))
        for x_cut in (-cavity_half_w + 0.30, cavity_half_w - 0.30):
            _cut_plane((x_cut, 0.0, 0.0), (1.0, 0.0, 0.0))
        bm.normal_update()
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()

    # Remove stale color attributes if any, then author CORNER BYTE_COLOR "Col" (exported as glTF COLOR_0)
    while len(mesh.color_attributes) > 0:
        mesh.color_attributes.remove(mesh.color_attributes[0])
    col_attr = mesh.color_attributes.new(name="Col", type="BYTE_COLOR", domain="CORNER")

    def _smoothstep(t: float) -> float:
        t = max(0.0, min(1.0, t))
        return t * t * (3.0 - 2.0 * t)

    min_ao = 1.0
    max_ao = 0.0
    for poly in mesh.polygons:
        for li in poly.loop_indices:
            vi = mesh.loops[li].vertex_index
            co = mesh.vertices[vi].co
            if co.y <= 0.04 or abs(co.x) > cavity_half_w + 0.10 or co.z < floor_z - 0.04 or co.z > ceil_z + 0.08:
                ao = 1.0
            else:
                d = max(0.0, min(1.0, (co.y - 0.04) / max(cavity_depth - 0.04, 0.1)))
                ao = 1.0 - 0.70 * (d ** 0.85)
                cx = max(0.0, min(1.0, abs(co.x) / max(cavity_half_w, 0.1)))
                corner = max(0.0, (cx - 0.56) / 0.44) ** 1.25
                ao *= (1.0 - 0.34 * corner * (0.35 + 0.65 * d))
                dz_floor = max(0.0, co.z - floor_z)
                if dz_floor < 0.44:
                    fl_mul = 0.46 + 0.54 * _smoothstep(dz_floor / 0.44)
                    fl_w = min(1.0, d * 1.45)
                    ao *= (1.0 - fl_w) + fl_mul * fl_w
                dz_ceil = max(0.0, ceil_z - co.z)
                if dz_ceil < 0.38:
                    ao *= 0.64 + 0.36 * _smoothstep(dz_ceil / 0.38)
                if co.y >= cavity_depth - 0.30 and dz_floor < 0.24:
                    ao *= 0.72
                ao = max(0.20, min(1.0, ao))
            col_attr.data[li].color = (ao, ao, ao, 1.0)
            if ao < min_ao:
                min_ao = ao
            if ao > max_ao:
                max_ao = ao
    print(f"  [AO] {obj.name:30s} | range=[{min_ao:.2f}, {max_ao:.2f}] | tris={sum(max(len(p.vertices)-2,1) for p in mesh.polygons)}")


def build_shopfront_open(lod: int, m_trim, m_glass, sign_idx=1):
    name = "patna_shopfront_open_a" + ("" if lod == 0 else f"_lod{lod}")
    kb = KitBuilder(name, m_trim, m_glass)
    bv = 0.020 if lod == 0 else 0.0
    bseg = 2 if lod == 0 else 1

    # Deep recessed interior cavity (Y: 0.0..1.90, X: -1.48..+1.48, Z: 0.24..2.66)
    kb.add_box((4.0, 2.10, 3.60), (0.0, 2.95, 1.80), BAND_LOWER_PLASTER, bevel=bv if lod == 0 else 0.0, bevel_seg=1)
    # Left & right thick side piers flanking open shopfront
    kb.add_box((0.52, 1.90, 3.60), (-1.74, 0.95, 1.80), BAND_LOWER_PLASTER, bevel=bv, bevel_seg=bseg, u_off=0.6)
    kb.add_box((0.52, 1.90, 3.60), (1.74, 0.95, 1.80), BAND_LOWER_PLASTER, bevel=bv, bevel_seg=bseg, u_off=2.1)
    # Overhead lintel beam above open bay (Z: 2.66..3.60)
    kb.add_box((2.96, 1.90, 0.94), (0.0, 0.95, 3.13), BAND_LOWER_PLASTER, bevel=bv, bevel_seg=bseg, u_off=1.1)

    # Plinth floor slab extending into interior + concrete front entry step
    kb.add_box((4.02, 2.04, 0.24), (0.0, 0.88, 0.12), BAND_CONCRETE, bevel=bv, bevel_seg=bseg)
    if lod <= 1:
        kb.add_box((3.04, 0.36, 0.12), (0.0, -0.32, 0.06), BAND_CONCRETE, bevel=0.014 if lod == 0 else 0.0, bevel_seg=1)
        kb.add_box((4.06, 0.82, 0.14), (0.0, 0.28, 3.53), BAND_CONCRETE, bevel=0.016 if lod == 0 else 0.0, bevel_seg=bseg)

    # Raised shutter drum hood + bottom 2 rolled slats peeking out at top of bay!
    kb.add_box((2.94, 0.32, 0.28), (0.0, 0.24, 2.60), BAND_CONCRETE, bevel=0.012 if lod == 0 else 0.0, bevel_seg=1)
    kb.add_box((2.82, 0.08, 0.22), (0.0, 0.26, 2.38), BAND_SHUTTER, force_full=True)
    if lod == 0:
        kb.add_box((2.86, 0.09, 0.07), (0.0, 0.24, 2.26), SWATCH_IRON, bevel=0.006, bevel_seg=1, force_full=True)
        for gx in [-1.43, 1.43]:
            kb.add_box((0.09, 0.12, 2.42), (gx, 0.26, 1.44), SWATCH_IRON, force_full=True)

    # Interior 3-tier back wall shelving + goods (boxes, jars, grain sacks, cartons!)
    for sz in [0.95, 1.48, 2.02]:
        kb.add_box((2.76, 0.38, 0.05), (0.0, 1.66, sz), SWATCH_WOOD, force_full=True)
    if lod <= 1:
        # Shelf vertical uprights
        for ux in [-1.32, -0.44, 0.44, 1.32]:
            kb.add_box((0.05, 0.38, 1.85), (ux, 1.66, 1.24), SWATCH_WOOD, force_full=True)
        # Stocked goods along shelves (diverse trim swatches -> zero extra materials!)
        goods_swatches = [SWATCH_TANK, SWATCH_AWNING, BAND_BRICK, BAND_LOWER_PLASTER, BAND_UPPER_PLASTER]
        if lod == 0:
            for si, sz in enumerate([0.98, 1.51, 2.05]):
                for gi in range(7):
                    gx = -1.16 + gi * 0.38
                    gw = 0.24 + ((si * 3 + gi) % 3) * 0.04
                    gh = 0.22 + ((si + gi * 2) % 3) * 0.07
                    sw = goods_swatches[(si * 2 + gi) % len(goods_swatches)]
                    kb.add_box((gw, 0.24, gh), (gx, 1.62, sz + gh * 0.5), sw, force_full=True)
            # Side left interior shelf & extra rice/flour sacks near base
            for sz in [1.05, 1.58]:
                kb.add_box((0.34, 0.88, 0.05), (-1.28, 1.05, sz), SWATCH_WOOD, force_full=True)
            for si in range(3):
                kb.add_box((0.26, 0.26, 0.36), (-1.12, 0.80 + si * 0.32, 0.42), BAND_LOWER_PLASTER, bevel=0.04, bevel_seg=1, force_full=True)
        else:
            # LOD1 simplified goods blocks
            for si, sz in enumerate([1.12, 1.66, 2.18]):
                kb.add_box((2.40, 0.24, 0.26), (0.0, 1.62, sz), goods_swatches[si % len(goods_swatches)], force_full=True)

    # Sales counter (left 2/3 of opening, leaving walk-in doorway gap on the right!)
    kb.add_box((1.92, 0.54, 0.88), (-0.48, 0.72, 0.68), BAND_LOWER_PLASTER, bevel=0.015 if lod == 0 else 0.0, bevel_seg=1)
    kb.add_box((2.00, 0.64, 0.07), (-0.48, 0.72, 1.15), SWATCH_WOOD, bevel=0.012 if lod == 0 else 0.0, bevel_seg=1, force_full=True)
    if lod == 0:
        # Counterfront brick accent + jars & electronic scale on countertop!
        kb.add_box((1.84, 0.06, 0.72), (-0.48, 0.44, 0.68), BAND_BRICK, u_span=2.0, v_span=0.9)
        for jx in [-1.18, -0.94, -0.70]:
            kb.add_cyl(0.065, 0.22, (jx, 0.68, 1.29), 8, SWATCH_TANK)
        kb.add_box((0.28, 0.26, 0.14), (0.14, 0.72, 1.25), SWATCH_IRON, bevel=0.008, bevel_seg=1, force_full=True)

    # Suspended interior warm-white LED tube light batten (glows cleanly at dusk!)
    kb.add_box((1.85, 0.10, 0.08), (0.0, 0.92, 2.48), UV_LED_STRIP, mat_idx=1, force_full=True)
    if lod == 0:
        kb.add_box((1.85, 0.10, 0.05), (0.0, 1.56, 2.50), UV_LED_STRIP, mat_idx=1, force_full=True)

    # Hindi/Hinglish signboard fascia (defaults to UV_SIGN_1: शर्मा हार्डवेयर & पेंट्स)
    sign_uv = [UV_SIGN_0, UV_SIGN_1, UV_SIGN_2, UV_SIGN_3][sign_idx % 4]
    kb.add_box((3.62, 0.14, 0.68), (0.0, -0.14, 3.06), BAND_CONCRETE, bevel=0.014 if lod == 0 else 0.0, bevel_seg=1)
    kb.add_sign_plate((3.48, 0.03, 0.60), (0.0, -0.22, 3.06), sign_uv, mat_idx=1)
    if lod <= 1:
        kb.add_box((3.72, 0.92, 0.06), (0.0, -0.44, 2.56), SWATCH_AWNING, rot_x=0.22, bevel=0.008 if lod == 0 else 0.0, bevel_seg=1, force_full=True)
        if lod == 0:
            for ri in range(13):
                kb.add_box((0.04, 0.90, 0.035), (-1.68 + ri * 0.28, -0.44, 2.59), SWATCH_AWNING, rot_x=0.22, force_full=True)
            for sx in [-1.62, 1.62]:
                kb.add_cyl(0.022, 0.88, (sx, -0.34, 2.32), 8, SWATCH_IRON, rot_x=-0.88)
            kb.add_cyl(0.048, 3.60, (1.82, -0.06, 1.80), 8, BAND_CONCRETE)
            for cz in [0.60, 1.80, 3.00]:
                kb.add_box((0.14, 0.10, 0.05), (1.82, -0.03, cz), SWATCH_IRON, force_full=True)

    obj, tris, mats = kb.build_object()
    bake_interior_ao(obj, cavity_depth=1.90, cavity_half_w=1.48, floor_z=0.24, ceil_z=2.66, lod=lod)
    tris = sum(max(len(p.vertices) - 2, 1) for p in obj.data.polygons)
    return obj, tris, mats


# ==============================================================================
# MODULE 3: UPPER FLOOR W/ RECESSED BALCONY & IRON GRILLE (4.0m W x 3.2m H x 4.0m D)
# ==============================================================================
def build_upper_balcony(lod: int, m_trim, m_glass):
    name = "patna_upper_balcony_a" + ("" if lod == 0 else f"_lod{lod}")
    kb = KitBuilder(name, m_trim, m_glass)
    bv = 0.018 if lod == 0 else 0.0
    bseg = 2 if lod == 0 else 1

    kb.add_box((4.0, 3.04, 3.20), (0.0, 2.48, 1.60), BAND_UPPER_PLASTER, bevel=bv if lod == 0 else 0.0, bevel_seg=1, u_off=0.5, v_span=3.2)
    kb.add_box((1.04, 0.96, 3.20), (1.48, 0.48, 1.60), BAND_UPPER_PLASTER, bevel=bv, bevel_seg=bseg, u_off=1.9, v_span=3.2)
    kb.add_box((0.24, 0.96, 3.20), (-1.88, 0.48, 1.60), BAND_UPPER_PLASTER, bevel=bv, bevel_seg=bseg, u_off=0.1, v_span=3.2)

    kb.add_box((4.02, 1.24, 0.16), (0.0, 0.34, 0.08), BAND_CONCRETE, bevel=bv, bevel_seg=bseg)
    kb.add_box((4.04, 1.26, 0.18), (0.0, 0.33, 3.11), BAND_CONCRETE, bevel=bv, bevel_seg=bseg)

    kb.add_box((2.72, 0.18, 0.44), (-0.40, -0.18, 0.38), BAND_BRICK, bevel=0.012 if lod == 0 else 0.0, bevel_seg=1, u_span=3.4, v_span=0.9)
    kb.add_box((2.76, 0.24, 0.08), (-0.40, -0.18, 0.63), BAND_CONCRETE, bevel=0.010 if lod == 0 else 0.0, bevel_seg=1)

    if lod == 0:
        for rz in [0.70, 0.98, 1.26]:
            kb.add_box((2.72, 0.04, 0.04), (-0.40, -0.18, rz), SWATCH_IRON, bevel=0.004, bevel_seg=1, force_full=True)
        for pi in range(15):
            kb.add_box((0.028, 0.028, 0.58), (-1.70 + pi * 0.185, -0.18, 0.97), SWATCH_IRON, force_full=True)
        for px in [-1.72, -0.40, 0.90]:
            kb.add_box((0.045, 0.045, 2.40), (px, -0.18, 1.84), SWATCH_IRON, force_full=True)
    elif lod == 1:
        kb.add_box((2.72, 0.04, 0.05), (-0.40, -0.18, 1.26), SWATCH_IRON, force_full=True)
        kb.add_box((2.72, 0.04, 0.04), (-0.40, -0.18, 0.96), SWATCH_IRON, force_full=True)
        for pi in range(7):
            kb.add_box((0.032, 0.032, 0.60), (-1.68 + pi * 0.42, -0.18, 0.97), SWATCH_IRON, force_full=True)
    else:
        kb.add_box((2.72, 0.05, 0.58), (-0.40, -0.18, 0.96), SWATCH_IRON, force_full=True)

    kb.add_box((0.92, 0.06, 2.06), (-0.90, 0.95, 1.19), SWATCH_WOOD, force_full=True)
    kb.add_box((0.68, 0.04, 0.90), (-0.90, 0.91, 1.62), UV_GLASS, mat_idx=1, force_full=True)
    if lod <= 1:
        for fx in [-1.36, -0.44]:
            kb.add_box((0.09, 0.14, 2.08), (fx, 0.91, 1.20), BAND_CONCRETE, bevel=0.01 if lod == 0 else 0.0, bevel_seg=1)
        kb.add_box((1.02, 0.14, 0.10), (-0.90, 0.91, 2.26), BAND_CONCRETE, bevel=0.01 if lod == 0 else 0.0, bevel_seg=1)

    kb.add_box((0.86, 0.05, 1.24), (0.36, 0.94, 1.54), UV_GLASS, mat_idx=1, force_full=True)
    if lod <= 1:
        for fx in [-0.07, 0.79]:
            kb.add_box((0.07, 0.12, 1.28), (fx, 0.91, 1.54), SWATCH_WOOD, force_full=True)
        kb.add_box((0.92, 0.12, 0.07), (0.36, 0.91, 2.18), SWATCH_WOOD, force_full=True)
        kb.add_box((0.92, 0.14, 0.08), (0.36, 0.89, 0.90), BAND_CONCRETE)
        if lod == 0:
            kb.add_box((0.045, 0.08, 1.22), (0.36, 0.91, 1.54), SWATCH_WOOD, force_full=True)
            kb.add_box((0.84, 0.08, 0.045), (0.36, 0.91, 1.56), SWATCH_WOOD, force_full=True)
            kb.add_box((2.46, 0.44, 0.09), (-0.28, 0.74, 2.40), BAND_CONCRETE, rot_x=0.14, bevel=0.012, bevel_seg=1)

    kb.add_box((0.64, 0.05, 1.12), (1.48, -0.01, 1.64), UV_GLASS, mat_idx=1, force_full=True)
    if lod <= 1:
        for fx in [1.14, 1.82]:
            kb.add_box((0.07, 0.12, 1.18), (fx, -0.04, 1.64), SWATCH_WOOD, force_full=True)
        kb.add_box((0.76, 0.12, 0.07), (1.48, -0.04, 2.24), SWATCH_WOOD, force_full=True)
        kb.add_box((0.78, 0.16, 0.09), (1.48, -0.06, 1.04), BAND_CONCRETE)
        kb.add_box((0.92, 0.42, 0.085), (1.48, -0.19, 2.38), BAND_CONCRETE, rot_x=0.18, bevel=0.012 if lod == 0 else 0.0, bevel_seg=1)
        if lod == 0:
            kb.add_box((0.04, 0.08, 1.12), (1.48, -0.04, 1.64), SWATCH_WOOD, force_full=True)
            for gz in [1.30, 1.64, 1.98]:
                kb.add_box((0.66, 0.025, 0.025), (1.48, -0.07, gz), SWATCH_IRON, force_full=True)
            kb.add_box((0.64, 0.28, 0.46), (1.42, -0.18, 0.56), BAND_CONCRETE, bevel=0.014, bevel_seg=1)
            kb.add_cyl(0.15, 0.05, (1.30, -0.32, 0.56), 12, SWATCH_IRON, rot_x=math.pi * 0.5)
            for bx in [1.18, 1.66]:
                kb.add_box((0.04, 0.30, 0.04), (bx, -0.16, 0.32), SWATCH_IRON, force_full=True)
            kb.add_cyl(0.048, 3.20, (1.82, -0.06, 1.60), 8, BAND_CONCRETE)
            for cz in [0.5, 1.6, 2.7]:
                kb.add_box((0.14, 0.10, 0.05), (1.82, -0.03, cz), SWATCH_IRON, force_full=True)

    return kb.build_object()


# ==============================================================================
# MODULE 4: ROOFTOP PARAPET + STAIRWELL HOOD + 1000L WATER TANK (4.0m W x 4.0m D)
# ==============================================================================
def build_rooftop_tank(lod: int, m_trim, m_glass):
    name = "patna_rooftop_tank_a" + ("" if lod == 0 else f"_lod{lod}")
    kb = KitBuilder(name, m_trim, m_glass)
    bv = 0.018 if lod == 0 else 0.0
    bseg = 2 if lod == 0 else 1

    kb.add_box((4.08, 4.18, 0.20), (0.0, 1.91, 0.10), BAND_CONCRETE, bevel=bv, bevel_seg=bseg)

    kb.add_box((4.00, 0.24, 0.98), (0.0, 0.04, 0.69), BAND_BRICK, bevel=bv if lod == 0 else 0.0, bevel_seg=1, v_span=1.2)
    kb.add_box((4.00, 0.24, 0.98), (0.0, 3.88, 0.69), BAND_BRICK, v_span=1.2)
    kb.add_box((0.24, 3.64, 0.98), (-1.88, 1.96, 0.69), BAND_BRICK, v_span=1.2)
    kb.add_box((0.24, 3.64, 0.98), (1.88, 1.96, 0.69), BAND_BRICK, v_span=1.2)

    kb.add_box((4.10, 0.34, 0.10), (0.0, 0.04, 1.22), BAND_CONCRETE, bevel=0.012 if lod == 0 else 0.0, bevel_seg=bseg)
    kb.add_box((4.10, 0.34, 0.10), (0.0, 3.88, 1.22), BAND_CONCRETE)
    kb.add_box((0.34, 3.68, 0.10), (-1.88, 1.96, 1.22), BAND_CONCRETE)
    kb.add_box((0.34, 3.68, 0.10), (1.88, 1.96, 1.22), BAND_CONCRETE)

    if lod <= 1:
        for px in [-1.86, 0.0, 1.86]:
            kb.add_box((0.34, 0.32, 1.16), (px, 0.02, 0.78), BAND_UPPER_PLASTER, bevel=0.012 if lod == 0 else 0.0, bevel_seg=1, u_span=2.0, v_span=1.4, v_off=0.2)
            kb.add_box((0.40, 0.38, 0.09), (px, 0.02, 1.40), BAND_CONCRETE, bevel=0.010 if lod == 0 else 0.0, bevel_seg=1)
        for sx in [-0.95, 1.82]:
            kb.add_cyl(0.055, 0.42, (sx, -0.14, 0.34), 8, BAND_CONCRETE, rot_x=math.pi * 0.5)

    kb.add_box((1.62, 1.84, 1.98), (-0.86, 2.76, 1.19), BAND_LOWER_PLASTER, bevel=bv if lod == 0 else 0.0, bevel_seg=1, v_span=2.2, v_off=0.2)
    kb.add_box((1.88, 2.10, 0.14), (-0.86, 2.76, 2.22), BAND_CONCRETE, bevel=0.014 if lod == 0 else 0.0, bevel_seg=bseg)
    if lod <= 1:
        kb.add_box((0.78, 0.08, 1.56), (-0.86, 1.81, 0.98), SWATCH_WOOD, force_full=True)
        kb.add_box((0.92, 0.12, 0.09), (-0.86, 1.79, 1.80), BAND_CONCRETE)
        for dx in [-1.28, -0.44]:
            kb.add_box((0.08, 0.12, 1.58), (dx, 1.79, 0.99), BAND_CONCRETE)
        kb.add_box((0.46, 0.06, 0.24), (-0.86, 1.80, 1.96), SWATCH_IRON, force_full=True)

    tx, ty = 0.92, 1.52
    stand_h = 0.92
    if lod <= 1:
        for lx in [-0.46, 0.46]:
            for ly in [-0.46, 0.46]:
                kb.add_box((0.06, 0.06, stand_h), (tx + lx, ty + ly, 0.20 + stand_h * 0.5), SWATCH_IRON, force_full=True)
        for ly in [-0.46, 0.0, 0.46]:
            kb.add_box((1.02, 0.06, 0.06), (tx, ty + ly, 0.20 + stand_h), SWATCH_IRON, force_full=True)
        if lod == 0:
            for lx in [-0.46, 0.46]:
                kb.add_box((0.05, 0.96, 0.05), (tx + lx, ty, 0.20 + stand_h * 0.45), SWATCH_IRON, force_full=True)
    else:
        kb.add_box((0.96, 0.96, stand_h), (tx, ty, 0.20 + stand_h * 0.5), SWATCH_IRON, force_full=True)

    tank_segs = 18 if lod == 0 else (10 if lod == 1 else 8)
    kb.add_lathe_tank((tx, ty, 0.20 + stand_h + 0.02), tank_segs, SWATCH_TANK)
    if lod == 0:
        kb.add_cyl(0.032, 1.15, (tx + 0.58, ty - 0.12, 0.20 + stand_h + 0.18), 8, BAND_CONCRETE, rot_y=math.pi * 0.5)
        kb.add_cyl(0.032, 1.25, (tx + 0.90, ty - 0.72, 0.20 + stand_h + 0.18), 8, BAND_CONCRETE, rot_x=math.pi * 0.5)
        kb.add_cyl(0.042, 0.96, (1.82, 0.18, 0.68), 8, BAND_CONCRETE)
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

    print("=== Building Phase 1 Step 1A.1 Patna Modular Sample Kit (UV2 + Texel Density + Open Shop) ===")
    modules = []
    for builder_fn in [build_shopfront, build_shopfront_open, build_upper_balcony, build_rooftop_tank]:
        for lod in [0, 1, 2]:
            obj, tris, mats = builder_fn(lod, m_trim, m_glass)
            out_glb = os.path.join(OUT_DIR, obj.name + ".glb")
            export_single(obj, out_glb)
            modules.append((obj.name, tris, mats, os.path.getsize(out_glb)))
            bpy.data.objects.remove(obj, do_unlink=True)

    print("\n=== Export Summary ===")
    for name, tris, mats, fsize in modules:
        print(f"  {name:32s} | tris={tris:4d} | mats={mats} | size={fsize // 1024:4d} KB")


if __name__ == "__main__":
    main()
