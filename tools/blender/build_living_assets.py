"""Blender 5.3 batch asset generator for Bharat Moto Sim — Living City Overhaul.

Exports crisp, grounded, mobile-ready GLBs with proper pivots, smooth normals,
and authentic Indian street / waterfront / crowd / vehicle materials:
  vehicles/moving_scooter_with_rider.glb
  vehicles/cycle_rickshaw.glb
  props/ped_kurta.glb
  props/ped_saree.glb
  props/ped_shirt.glb
  props/ped_student.glb
  props/sitting_cow.glb
  props/chai_stall.glb
  props/plastic_chairs_table.glb
  props/neem_tree.glb
  props/peepal_tree.glb
  props/palm_tree.glb
  props/bougainvillea_bush.glb
  props/street_light_modern.glb
  props/bunting_festoon.glb
  props/flex_board_coaching.glb
  props/wooden_ganga_boat.glb
  props/pigeon_bird.glb
  props/vegetable_thela.glb  (upgraded rich multi-color produce version)
"""
import math
import os
import sys
import bpy
from mathutils import Vector, Euler

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
MODELS_DIR = os.path.abspath(os.path.join(SCRIPT_DIR, "..", "..", "assets", "models"))
VEH_DIR = os.path.join(MODELS_DIR, "vehicles")
PROP_DIR = os.path.join(MODELS_DIR, "props")
os.makedirs(VEH_DIR, exist_ok=True)
os.makedirs(PROP_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, color, roughness=0.72, metallic=0.0, emission=None, emission_strength=0.0):
    m = bpy.data.materials.new(name=name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (*color, 1.0)
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
        if emission is not None and emission_strength > 0.0:
            bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
            bsdf.inputs["Emission Strength"].default_value = emission_strength
    return m


def assign_mat(obj, mat):
    if obj.data.materials:
        obj.data.materials[0] = mat
    else:
        obj.data.materials.append(mat)


def add_box(name, size, loc, rot=(0, 0, 0), mat=None, parent=None, bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0.0:
        mod = obj.modifiers.new(name="Bevel", type="BEVEL")
        mod.width = bevel
        mod.segments = 2
        bpy.ops.object.modifier_apply(modifier=mod.name)
    if mat:
        assign_mat(obj, mat)
    if parent:
        obj.parent = parent
    return obj


def add_cyl(name, radius, depth, loc, rot=(0, 0, 0), verts=10, mat=None, parent=None):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    bpy.ops.object.shade_smooth()
    if mat:
        assign_mat(obj, mat)
    if parent:
        obj.parent = parent
    return obj


def add_sphere(name, radius, loc, scale=(1, 1, 1), segs=12, rings=8, mat=None, parent=None):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=rings, radius=radius, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    bpy.ops.object.shade_smooth()
    if mat:
        assign_mat(obj, mat)
    if parent:
        obj.parent = parent
    return obj


def make_empty(name, loc=(0, 0, 0), parent=None):
    e = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(e)
    e.location = loc
    if parent:
        e.parent = parent
    return e


def export_glb(path):
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        export_apply=True,
        export_yup=True,
        export_materials="EXPORT",
    )
    print(f"[GLB] {os.path.basename(path)} ({os.path.getsize(path)} bytes)")


# ---------------------------------------------------------------------------
# 1. Articulated Indian Pedestrians (4 distinct outfits with named pivots!)
# ---------------------------------------------------------------------------
def build_pedestrian(filename, top_col, bot_col, skin_col, hair_col, is_saree=False, has_pack=False, dupatta_col=None):
    clear_scene()
    m_top = make_mat("Top", top_col, 0.86)
    m_bot = make_mat("Bottom", bot_col, 0.88)
    m_skin = make_mat("Skin", skin_col, 0.72)
    m_hair = make_mat("Hair", hair_col, 0.80)
    m_shoe = make_mat("Shoe", (0.12, 0.10, 0.09), 0.58)
    m_pack = make_mat("Pack", (0.18, 0.24, 0.36), 0.82)
    m_dup = make_mat("Dupatta", dupatta_col or (0.94, 0.72, 0.14), 0.80)

    root = make_empty("PedestrianRoot")

    # Legs (named Leg_L, Leg_R for live walk-cycle swing in GaliHazardAI.gd)
    leg_l = make_empty("Leg_L", (-0.10, 0.0, 0.84), root)
    leg_r = make_empty("Leg_R", (0.10, 0.0, 0.84), root)
    if is_saree:
        add_cyl("Skirt", 0.22, 0.76, (0.0, 0.0, 0.44), verts=10, mat=m_bot, parent=root)
        add_box("Foot_L", (0.10, 0.20, 0.08), (0.0, 0.03, -0.79), mat=m_shoe, parent=leg_l)
        add_box("Foot_R", (0.10, 0.20, 0.08), (0.0, 0.03, -0.79), mat=m_shoe, parent=leg_r)
    else:
        add_cyl("Thigh_L", 0.072, 0.40, (0.0, 0.0, -0.20), verts=8, mat=m_bot, parent=leg_l)
        add_cyl("Calf_L", 0.060, 0.40, (0.0, 0.0, -0.58), verts=8, mat=m_bot, parent=leg_l)
        add_box("Shoe_L", (0.10, 0.21, 0.08), (0.0, 0.04, -0.79), mat=m_shoe, parent=leg_l)

        add_cyl("Thigh_R", 0.072, 0.40, (0.0, 0.0, -0.20), verts=8, mat=m_bot, parent=leg_r)
        add_cyl("Calf_R", 0.060, 0.40, (0.0, 0.0, -0.58), verts=8, mat=m_bot, parent=leg_r)
        add_box("Shoe_R", (0.10, 0.21, 0.08), (0.0, 0.04, -0.79), mat=m_shoe, parent=leg_r)

    # Torso
    add_box("Torso", (0.36, 0.22, 0.50), (0.0, 0.0, 1.12), mat=m_top, parent=root, bevel=0.04)
    if is_saree:
        add_box("Pallu", (0.16, 0.25, 0.54), (-0.11, 0.0, 1.14), rot=(0.0, 0.25, 0.10), mat=m_dup, parent=root, bevel=0.02)
    elif dupatta_col is not None:
        add_box("KurtaSkirt", (0.38, 0.24, 0.30), (0.0, 0.0, 0.80), mat=m_top, parent=root, bevel=0.03)
        add_box("Scarf", (0.20, 0.24, 0.14), (0.0, 0.01, 1.32), mat=m_dup, parent=root, bevel=0.02)

    if has_pack:
        add_box("Backpack", (0.28, 0.15, 0.38), (0.0, -0.17, 1.14), mat=m_pack, parent=root, bevel=0.03)

    # Arms (named Arm_L, Arm_R)
    arm_l = make_empty("Arm_L", (-0.23, 0.0, 1.32), root)
    arm_r = make_empty("Arm_R", (0.23, 0.0, 1.32), root)
    add_cyl("UpperArm_L", 0.052, 0.46, (0.0, 0.0, -0.23), verts=8, mat=m_top, parent=arm_l)
    add_sphere("Hand_L", 0.046, (0.0, 0.0, -0.49), mat=m_skin, parent=arm_l)
    add_cyl("UpperArm_R", 0.052, 0.46, (0.0, 0.0, -0.23), verts=8, mat=m_top, parent=arm_r)
    add_sphere("Hand_R", 0.046, (0.0, 0.0, -0.49), mat=m_skin, parent=arm_r)

    # Head & Hair
    head = make_empty("Head", (0.0, 0.0, 1.46), root)
    add_cyl("Neck", 0.055, 0.10, (0.0, 0.0, 0.0), verts=8, mat=m_skin, parent=head)
    add_sphere("Skull", 0.125, (0.0, 0.0, 0.14), scale=(0.92, 0.98, 1.06), segs=12, rings=8, mat=m_skin, parent=head)
    add_sphere("HairCap", 0.130, (0.0, -0.02, 0.18), scale=(0.94, 0.95, 0.85), segs=12, rings=8, mat=m_hair, parent=head)

    export_glb(os.path.join(PROP_DIR, filename))


# ---------------------------------------------------------------------------
# 2. Sitting Stray Cow (resting along Patna drains/stalls)
# ---------------------------------------------------------------------------
def build_sitting_cow():
    clear_scene()
    m_body = make_mat("CowHide", (0.86, 0.80, 0.70), 0.88)
    m_spot = make_mat("CowSpot", (0.42, 0.28, 0.18), 0.88)
    m_hoof = make_mat("Hoof", (0.18, 0.15, 0.13), 0.75)
    m_horn = make_mat("Horn", (0.72, 0.68, 0.56), 0.62)

    root = make_empty("SittingCowRoot")
    # Resting torso flush on ground (z ~ 0.34)
    add_sphere("Body", 0.38, (0.0, -0.10, 0.38), scale=(0.95, 1.65, 0.86), segs=12, rings=8, mat=m_body, parent=root)
    add_sphere("Hump", 0.20, (0.0, 0.22, 0.66), scale=(0.82, 0.95, 0.78), segs=10, rings=6, mat=m_spot, parent=root)
    # Folded legs tucked beneath
    for sx in (-0.28, 0.28):
        add_box("FrontLeg", (0.14, 0.44, 0.14), (sx, 0.34, 0.10), rot=(0.0, 0.0, 0.15 if sx < 0 else -0.15), mat=m_body, parent=root, bevel=0.03)
        add_box("RearLeg", (0.16, 0.50, 0.16), (sx, -0.44, 0.11), mat=m_spot, parent=root, bevel=0.03)
    # Head raised calmly chewing
    head = make_empty("Head", (0.0, 0.62, 0.56), root)
    add_cyl("Neck", 0.17, 0.38, (0.0, 0.06, 0.06), rot=(math.radians(50), 0, 0), verts=10, mat=m_body, parent=head)
    add_box("Snout", (0.24, 0.40, 0.24), (0.0, 0.24, 0.20), mat=m_body, parent=head, bevel=0.05)
    add_box("Muzzle", (0.20, 0.10, 0.16), (0.0, 0.43, 0.16), mat=m_hoof, parent=head, bevel=0.03)
    for sx in (-0.11, 0.11):
        add_cyl("Horn", 0.025, 0.16, (sx, 0.10, 0.35), rot=(math.radians(-20), math.radians(24 if sx > 0 else -24), 0), verts=6, mat=m_horn, parent=head)
        add_box("Ear", (0.14, 0.06, 0.06), (sx * 1.4, 0.10, 0.24), mat=m_spot, parent=head, bevel=0.01)

    export_glb(os.path.join(PROP_DIR, "sitting_cow.glb"))


# ---------------------------------------------------------------------------
# 3. Moving Scooter WITH Rider (zero ghost riderless scooters!)
# ---------------------------------------------------------------------------
def build_moving_scooter_with_rider():
    clear_scene()
    m_body = make_mat("ScooterBody", (0.16, 0.40, 0.68), 0.28, 0.28)
    m_dark = make_mat("ScooterDark", (0.10, 0.11, 0.13), 0.72)
    m_tire = make_mat("Tire", (0.07, 0.07, 0.08), 0.86)
    m_rim = make_mat("Rim", (0.68, 0.70, 0.74), 0.35, 0.72)
    m_head = make_mat("HeadlightGlow", (1.0, 0.96, 0.82), 0.1, emission=(1.0, 0.94, 0.76), emission_strength=3.5)
    m_tail = make_mat("TailGlow", (0.95, 0.08, 0.06), 0.15, emission=(1.0, 0.08, 0.06), emission_strength=2.4)
    m_jacket = make_mat("RiderJacket", (0.20, 0.22, 0.26), 0.72)
    m_jeans = make_mat("RiderJeans", (0.12, 0.18, 0.30), 0.88)
    m_helmet = make_mat("Helmet", (0.14, 0.15, 0.18), 0.20, 0.32)
    m_visor = make_mat("Visor", (0.04, 0.06, 0.09), 0.04, 0.92)
    m_pack = make_mat("Pack", (0.76, 0.36, 0.10), 0.78)

    root = make_empty("ScooterRoot")
    # Wheels (separate named nodes for spin)
    for wname, wy in (("Wheel_F", 0.62), ("Wheel_R", -0.58)):
        w = make_empty(wname, (0.0, wy, 0.24), root)
        add_cyl(wname + "_Tire", 0.24, 0.11, (0, 0, 0), rot=(0, math.pi / 2, 0), verts=14, mat=m_tire, parent=w)
        add_cyl(wname + "_Rim", 0.14, 0.12, (0, 0, 0), rot=(0, math.pi / 2, 0), verts=10, mat=m_rim, parent=w)

    # Scooter body
    add_box("Floorboard", (0.36, 0.56, 0.06), (0.0, 0.06, 0.28), mat=m_dark, parent=root, bevel=0.015)
    add_box("FrontApron", (0.40, 0.26, 0.64), (0.0, 0.44, 0.56), rot=(math.radians(-14), 0, 0), mat=m_body, parent=root, bevel=0.04)
    add_box("RearBody", (0.38, 0.78, 0.38), (0.0, -0.36, 0.50), mat=m_body, parent=root, bevel=0.05)
    add_box("Seat", (0.32, 0.66, 0.10), (0.0, -0.28, 0.73), mat=m_dark, parent=root, bevel=0.03)
    add_box("HeadCowling", (0.30, 0.18, 0.20), (0.0, 0.38, 0.96), mat=m_body, parent=root, bevel=0.03)
    add_cyl("Bar", 0.018, 0.66, (0.0, 0.34, 0.96), rot=(0, math.pi / 2, 0), verts=8, mat=m_dark, parent=root)
    add_box("HeadlightGlow", (0.16, 0.06, 0.11), (0.0, 0.48, 0.96), mat=m_head, parent=root)
    add_box("TailGlow", (0.18, 0.04, 0.08), (0.0, -0.76, 0.60), mat=m_tail, parent=root)

    # Seated Rider
    add_box("Pelvis", (0.28, 0.22, 0.14), (0.0, -0.18, 0.82), mat=m_jeans, parent=root, bevel=0.04)
    add_box("Torso", (0.34, 0.22, 0.48), (0.0, -0.10, 1.12), rot=(math.radians(-12), 0, 0), mat=m_jacket, parent=root, bevel=0.04)
    add_box("Backpack", (0.24, 0.13, 0.34), (0.0, -0.27, 1.14), rot=(math.radians(-12), 0, 0), mat=m_pack, parent=root, bevel=0.03)
    add_sphere("Helmet", 0.135, (0.0, -0.02, 1.48), scale=(0.94, 1.0, 1.06), segs=12, rings=8, mat=m_helmet, parent=root)
    add_sphere("Visor", 0.125, (0.0, 0.02, 1.48), scale=(0.96, 0.85, 0.62), segs=10, rings=6, mat=m_visor, parent=root)
    for sx in (-1.0, 1.0):
        add_cyl("Arm", 0.052, 0.46, (sx * 0.24, 0.14, 1.12), rot=(math.radians(66), 0, math.radians(-sx * 16)), verts=8, mat=m_jacket, parent=root)
        add_cyl("Thigh", 0.070, 0.38, (sx * 0.15, 0.02, 0.72), rot=(math.radians(74), 0, 0), verts=8, mat=m_jeans, parent=root)
        add_cyl("Shin", 0.058, 0.40, (sx * 0.15, 0.16, 0.48), rot=(math.radians(10), 0, 0), verts=8, mat=m_jeans, parent=root)

    export_glb(os.path.join(VEH_DIR, "moving_scooter_with_rider.glb"))


# ---------------------------------------------------------------------------
# 4. Patna Pedal Cycle-Rickshaw (with canopy & pedaler!)
# ---------------------------------------------------------------------------
def build_cycle_rickshaw():
    clear_scene()
    m_metal = make_mat("Frame", (0.14, 0.44, 0.28), 0.45, 0.55)
    m_tire = make_mat("Tire", (0.08, 0.08, 0.09), 0.86)
    m_hood = make_mat("Hood", (0.18, 0.20, 0.24), 0.82)
    m_seat = make_mat("Seat", (0.76, 0.16, 0.16), 0.62)
    m_shirt = make_mat("PedalerShirt", (0.82, 0.78, 0.68), 0.86)
    m_pant = make_mat("PedalerPant", (0.18, 0.22, 0.28), 0.88)
    m_skin = make_mat("Skin", (0.52, 0.36, 0.26), 0.74)

    root = make_empty("CycleRickshawRoot")
    for wname, pos in (("Wheel_F", (0.0, 0.90, 0.36)), ("Wheel_RL", (-0.54, -0.52, 0.36)), ("Wheel_RR", (0.54, -0.52, 0.36))):
        w = make_empty(wname, pos, root)
        add_cyl(wname + "_Tire", 0.36, 0.06, (0, 0, 0), rot=(0, math.pi / 2, 0), verts=14, mat=m_tire, parent=w)
        add_cyl(wname + "_Hub", 0.07, 0.09, (0, 0, 0), rot=(0, math.pi / 2, 0), verts=8, mat=m_metal, parent=w)

    # Rear passenger carriage & folding canopy
    add_box("Deck", (0.98, 0.92, 0.08), (0.0, -0.52, 0.46), mat=m_metal, parent=root)
    add_box("Seat", (0.92, 0.48, 0.12), (0.0, -0.68, 0.72), mat=m_seat, parent=root, bevel=0.02)
    add_box("Backrest", (0.94, 0.10, 0.56), (0.0, -0.94, 1.02), mat=m_seat, parent=root, bevel=0.02)
    add_box("HoodTop", (1.02, 0.88, 0.08), (0.0, -0.54, 1.66), mat=m_hood, parent=root, bevel=0.02)
    for sx in (-0.48, 0.48):
        add_cyl("HoodPost", 0.022, 0.96, (sx, -0.88, 1.18), verts=6, mat=m_metal, parent=root)
        add_cyl("HoodFront", 0.022, 0.96, (sx, -0.18, 1.18), verts=6, mat=m_metal, parent=root)
    # Front bicycle frame & pedaler
    add_box("Spine", (0.06, 1.05, 0.08), (0.0, 0.32, 0.62), mat=m_metal, parent=root)
    add_cyl("Handlebar", 0.020, 0.62, (0.0, 0.78, 1.00), rot=(0, math.pi / 2, 0), verts=8, mat=m_metal, parent=root)
    add_box("PedalerTorso", (0.30, 0.20, 0.44), (0.0, 0.34, 1.12), rot=(math.radians(-18), 0, 0), mat=m_shirt, parent=root, bevel=0.04)
    add_sphere("PedalerHead", 0.11, (0.0, 0.44, 1.44), segs=10, rings=6, mat=m_skin, parent=root)
    add_cyl("PedalerLegL", 0.06, 0.42, (-0.12, 0.38, 0.68), mat=m_pant, parent=root)
    add_cyl("PedalerLegR", 0.06, 0.42, (0.12, 0.30, 0.60), mat=m_pant, parent=root)

    export_glb(os.path.join(VEH_DIR, "cycle_rickshaw.glb"))


# ---------------------------------------------------------------------------
# 5. Street Life Props: Chai Stall, Upgraded Vegetable Thela, Plastic Chairs
# ---------------------------------------------------------------------------
def build_chai_stall():
    clear_scene()
    m_wood = make_mat("Wood", (0.44, 0.28, 0.16), 0.88)
    m_steel = make_mat("Steel", (0.74, 0.76, 0.78), 0.28, 0.82)
    m_brass = make_mat("Brass", (0.82, 0.62, 0.18), 0.32, 0.80)
    m_tarp = make_mat("Tarp", (0.12, 0.38, 0.74), 0.78)
    m_trim = make_mat("TarpTrim", (0.94, 0.54, 0.12), 0.76)

    root = make_empty("ChaiStallRoot")
    add_box("Counter", (1.65, 0.72, 0.90), (0.0, 0.0, 0.45), mat=m_wood, parent=root, bevel=0.02)
    add_box("CounterTop", (1.72, 0.78, 0.05), (0.0, 0.0, 0.92), mat=m_steel, parent=root)
    # Brass chai kettle & stove
    add_box("Stove", (0.36, 0.32, 0.12), (-0.42, 0.0, 1.00), mat=m_steel, parent=root)
    add_cyl("Kettle", 0.13, 0.24, (-0.42, 0.0, 1.18), verts=10, mat=m_brass, parent=root)
    # Glass snack jars
    for ix in (0.16, 0.42, 0.64):
        add_cyl("Jar", 0.08, 0.22, (ix, 0.10, 1.05), verts=8, mat=m_trim, parent=root)
    # Poles + colorful umbrella tarp canopy
    for sx in (-0.82, 0.82):
        for sy in (-0.36, 0.36):
            add_cyl("Pole", 0.028, 2.25, (sx, sy, 1.12), verts=6, mat=m_wood, parent=root)
    add_box("Canopy", (2.15, 1.38, 0.08), (0.0, 0.0, 2.26), rot=(math.radians(5), 0, 0), mat=m_tarp, parent=root, bevel=0.02)
    add_box("CanopyValance", (2.16, 0.06, 0.22), (0.0, 0.69, 2.15), mat=m_trim, parent=root)

    export_glb(os.path.join(PROP_DIR, "chai_stall.glb"))


def build_plastic_chairs_table():
    clear_scene()
    m_red = make_mat("ChairRed", (0.78, 0.18, 0.14), 0.42)
    m_blue = make_mat("ChairBlue", (0.14, 0.36, 0.72), 0.42)
    m_tbl = make_mat("TableWhite", (0.86, 0.84, 0.78), 0.50)

    root = make_empty("ChairsTableRoot")
    add_box("TableTop", (0.76, 0.76, 0.05), (0.0, 0.0, 0.68), mat=m_tbl, parent=root, bevel=0.02)
    for sx in (-0.32, 0.32):
        for sy in (-0.32, 0.32):
            add_cyl("TLeg", 0.025, 0.68, (sx, sy, 0.34), verts=6, mat=m_tbl, parent=root)
    for cx, cy, ry, mc in ((-0.72, 0.0, math.pi / 2, m_red), (0.72, 0.0, -math.pi / 2, m_blue), (0.0, -0.72, 0.0, m_red)):
        c = make_empty("Chair", (cx, cy, 0.0), root)
        c.rotation_euler = (0, 0, ry)
        add_box("Seat", (0.44, 0.42, 0.05), (0, 0, 0.44), mat=mc, parent=c, bevel=0.01)
        add_box("Back", (0.44, 0.05, 0.42), (0, -0.20, 0.66), mat=mc, parent=c, bevel=0.01)
        for lx in (-0.18, 0.18):
            for ly in (-0.17, 0.17):
                add_cyl("CLeg", 0.018, 0.44, (lx, ly, 0.22), verts=6, mat=mc, parent=c)

    export_glb(os.path.join(PROP_DIR, "plastic_chairs_table.glb"))


def build_upgraded_vegetable_thela():
    clear_scene()
    m_wood = make_mat("Wood", (0.48, 0.32, 0.18), 0.90)
    m_wheel = make_mat("Wheel", (0.14, 0.14, 0.15), 0.80)
    m_tomato = make_mat("Tomato", (0.86, 0.16, 0.12), 0.58)
    m_potato = make_mat("Potato", (0.68, 0.50, 0.26), 0.88)
    m_green = make_mat("Greens", (0.18, 0.56, 0.18), 0.84)
    m_onion = make_mat("Onion", (0.62, 0.22, 0.34), 0.72)
    m_banana = make_mat("Banana", (0.94, 0.78, 0.14), 0.62)

    root = make_empty("ThelaRoot")
    add_box("Bed", (0.96, 1.82, 0.10), (0.0, 0.0, 0.78), mat=m_wood, parent=root, bevel=0.01)
    for sx in (-0.46, 0.46):
        add_box("Side", (0.05, 1.82, 0.22), (sx, 0.0, 0.90), mat=m_wood, parent=root)
        add_cyl("Leg", 0.035, 0.74, (sx * 0.92, -0.76, 0.37), verts=6, mat=m_wood, parent=root)
        add_cyl("Wheel", 0.32, 0.07, (sx * 1.12, 0.28, 0.32), rot=(0, math.pi / 2, 0), verts=12, mat=m_wheel, parent=root)
    add_cyl("Handle", 0.028, 0.90, (0.0, -1.02, 0.86), rot=(0, math.pi / 2, 0), verts=8, mat=m_wood, parent=root)

    # Multi-color dense heaped produce mounds
    piles = [
        ((-0.22, 0.56, 0.94), m_tomato, (0.20, 0.26, 0.16)),
        ((0.22, 0.56, 0.95), m_potato, (0.20, 0.26, 0.17)),
        ((-0.22, 0.04, 0.95), m_green, (0.22, 0.28, 0.18)),
        ((0.22, 0.04, 0.94), m_onion, (0.20, 0.26, 0.16)),
        ((0.0, -0.52, 0.96), m_banana, (0.36, 0.28, 0.17)),
    ]
    for loc, mat, sc in piles:
        add_sphere("Produce", 1.0, loc, scale=sc, segs=10, rings=6, mat=mat, parent=root)

    export_glb(os.path.join(PROP_DIR, "vegetable_thela.glb"))


# ---------------------------------------------------------------------------
# 6. Realistic Multi-Branch Trees & Flowering Shrubs (Replaces Sphere Sticks!)
# ---------------------------------------------------------------------------
def build_neem_tree():
    clear_scene()
    m_bark = make_mat("Bark", (0.32, 0.23, 0.15), 0.94)
    m_leaf1 = make_mat("LeafDark", (0.14, 0.36, 0.13), 0.84)
    m_leaf2 = make_mat("LeafMid", (0.22, 0.48, 0.18), 0.82)
    m_leaf3 = make_mat("LeafSun", (0.30, 0.56, 0.22), 0.80)

    root = make_empty("NeemTreeRoot")
    add_cyl("Trunk", 0.24, 3.1, (0.0, 0.0, 1.55), verts=8, mat=m_bark, parent=root)
    # Spreading main branches
    branches = [
        ((0.65, 0.2, 3.3), (0.15, -0.55, 0.0), 1.9),
        ((-0.65, -0.2, 3.4), (-0.15, 0.52, 0.0), 1.8),
        ((0.1, 0.65, 3.5), (0.48, 0.08, 0.0), 1.8),
    ]
    for loc, rot, ln in branches:
        add_cyl("Branch", 0.11, ln, loc, rot=rot, verts=6, mat=m_bark, parent=root)
    # Layered organic canopy lobes (7 asymmetric overlapping clusters)
    clusters = [
        ((0.0, 0.0, 5.2), (1.85, 1.75, 1.25), m_leaf2),
        ((1.35, 0.45, 4.4), (1.35, 1.20, 1.00), m_leaf1),
        ((-1.25, -0.35, 4.5), (1.40, 1.25, 1.05), m_leaf1),
        ((0.25, 1.25, 4.7), (1.25, 1.15, 0.95), m_leaf3),
        ((-0.35, -1.20, 4.8), (1.20, 1.10, 0.95), m_leaf2),
        ((0.95, -0.75, 5.3), (1.10, 1.05, 0.85), m_leaf3),
        ((-0.75, 0.85, 5.4), (1.05, 0.95, 0.82), m_leaf3),
    ]
    for loc, sc, m in clusters:
        add_sphere("Canopy", 1.0, loc, scale=sc, segs=9, rings=6, mat=m, parent=root)

    export_glb(os.path.join(PROP_DIR, "neem_tree.glb"))


def build_peepal_tree():
    clear_scene()
    m_bark = make_mat("Bark", (0.38, 0.30, 0.22), 0.94)
    m_leaf1 = make_mat("PeepalDark", (0.12, 0.34, 0.14), 0.84)
    m_leaf2 = make_mat("PeepalLight", (0.26, 0.54, 0.20), 0.82)

    root = make_empty("PeepalTreeRoot")
    add_cyl("Trunk", 0.34, 3.6, (0.0, 0.0, 1.80), verts=9, mat=m_bark, parent=root)
    clusters = [
        ((0.0, 0.0, 5.9), (2.4, 2.2, 1.45), m_leaf1),
        ((1.7, 0.5, 5.0), (1.6, 1.4, 1.15), m_leaf2),
        ((-1.6, -0.4, 5.1), (1.6, 1.5, 1.20), m_leaf1),
        ((0.3, -1.6, 5.3), (1.5, 1.4, 1.10), m_leaf2),
        ((-0.4, 1.5, 5.4), (1.5, 1.3, 1.15), m_leaf2),
        ((0.0, 0.0, 6.8), (1.45, 1.35, 1.0), m_leaf2),
    ]
    for loc, sc, m in clusters:
        add_sphere("Canopy", 1.0, loc, scale=sc, segs=9, rings=6, mat=m, parent=root)

    export_glb(os.path.join(PROP_DIR, "peepal_tree.glb"))


def build_palm_tree():
    clear_scene()
    m_trunk = make_mat("PalmTrunk", (0.42, 0.34, 0.24), 0.94)
    m_frond = make_mat("PalmFrond", (0.18, 0.46, 0.16), 0.82)

    root = make_empty("PalmTreeRoot")
    # Gently curved segmented trunk (~7.2m tall)
    for i in range(6):
        z = i * 1.18 + 0.60
        x = math.sin(i * 0.22) * 0.38
        r = 0.22 - i * 0.018
        add_cyl("Seg", r, 1.24, (x, 0.0, z), rot=(0, math.radians(-5), 0), verts=8, mat=m_trunk, parent=root)
    top_x = math.sin(5 * 0.22) * 0.38
    top_z = 7.1
    # 9 arching fronds radiating from crown
    for k in range(9):
        ang = (k / 9.0) * math.tau
        pitch = math.radians(68 if k % 2 == 0 else 50)
        fx = top_x + math.cos(ang) * 1.25
        fy = math.sin(ang) * 1.25
        fz = top_z - (0.35 if k % 2 == 0 else 0.05)
        add_box("Frond", (2.6, 0.34, 0.06), (fx, fy, fz), rot=(0.0, pitch - math.pi / 2, ang), mat=m_frond, parent=root, bevel=0.01)

    export_glb(os.path.join(PROP_DIR, "palm_tree.glb"))


def build_bougainvillea_bush():
    clear_scene()
    m_leaf = make_mat("BushGreen", (0.15, 0.38, 0.14), 0.88)
    m_flower = make_mat("Magenta", (0.86, 0.12, 0.48), 0.68)

    root = make_empty("BushRoot")
    add_sphere("LeafA", 0.58, (0.0, 0.0, 0.46), scale=(1.2, 0.95, 0.78), segs=9, rings=6, mat=m_leaf, parent=root)
    add_sphere("LeafB", 0.44, (0.50, 0.12, 0.38), scale=(1.1, 0.9, 0.75), segs=8, rings=6, mat=m_leaf, parent=root)
    add_sphere("LeafC", 0.46, (-0.48, -0.10, 0.40), scale=(1.05, 0.95, 0.76), segs=8, rings=6, mat=m_leaf, parent=root)
    for loc in ((0.18, 0.25, 0.72), (-0.28, 0.16, 0.66), (0.48, -0.10, 0.58), (-0.52, -0.04, 0.56), (0.0, -0.22, 0.68)):
        add_sphere("Blossom", 0.19, loc, scale=(1.1, 1.0, 0.7), segs=7, rings=5, mat=m_flower, parent=root)

    export_glb(os.path.join(PROP_DIR, "bougainvillea_bush.glb"))


# ---------------------------------------------------------------------------
# 7. Street Lighting, Bunting Festoons, Coaching Flex Boards, Boats & Birds
# ---------------------------------------------------------------------------
def build_street_light():
    clear_scene()
    m_pole = make_mat("PoleSteel", (0.36, 0.40, 0.44), 0.42, 0.72)
    m_lamp = make_mat("WarmLED", (1.0, 0.88, 0.58), 0.2, emission=(1.0, 0.84, 0.48), emission_strength=3.6)

    root = make_empty("StreetLightRoot")
    add_cyl("Pole", 0.085, 6.4, (0.0, 0.0, 3.2), verts=8, mat=m_pole, parent=root)
    add_box("Arm", (1.55, 0.09, 0.09), (0.72, 0.0, 6.32), rot=(0, math.radians(-10), 0), mat=m_pole, parent=root)
    add_box("Fixture", (0.48, 0.22, 0.08), (1.42, 0.0, 6.44), mat=m_pole, parent=root)
    add_box("LampGlow", (0.40, 0.16, 0.05), (1.42, 0.0, 6.39), mat=m_lamp, parent=root)

    export_glb(os.path.join(PROP_DIR, "street_light_modern.glb"))


def build_bunting_festoon():
    clear_scene()
    colors = [(0.94, 0.46, 0.08), (0.94, 0.80, 0.12), (0.86, 0.16, 0.20), (0.14, 0.62, 0.30)]
    m_rope = make_mat("Rope", (0.12, 0.12, 0.12), 0.88)
    mats = [make_mat(f"Flag{i}", c, 0.80) for i, c in enumerate(colors)]

    root = make_empty("BuntingRoot")
    add_box("Wire", (5.8, 0.03, 0.03), (0.0, 0.0, 0.0), mat=m_rope, parent=root)
    for i in range(11):
        x = -2.5 + i * 0.50
        sag = -0.24 * (1.0 - (x / 2.9) ** 2)
        add_box("Pennant", (0.28, 0.03, 0.34), (x, 0.0, sag - 0.18), mat=mats[i % len(mats)], parent=root)

    export_glb(os.path.join(PROP_DIR, "bunting_festoon.glb"))


def build_flex_board():
    clear_scene()
    m_frame = make_mat("Frame", (0.22, 0.24, 0.28), 0.52, 0.62)
    m_face = make_mat("FlexBlue", (0.08, 0.22, 0.56), 0.42)
    m_accent = make_mat("FlexGold", (0.96, 0.72, 0.10), 0.42, emission=(0.96, 0.72, 0.10), emission_strength=0.45)

    root = make_empty("FlexBoardRoot")
    for sx in (-1.15, 1.15):
        add_cyl("Post", 0.06, 4.2, (sx, 0.0, 2.1), verts=8, mat=m_frame, parent=root)
    add_box("Board", (2.8, 0.14, 1.45), (0.0, 0.0, 3.6), mat=m_face, parent=root)
    add_box("StripeTop", (2.82, 0.16, 0.20), (0.0, 0.0, 4.18), mat=m_accent, parent=root)
    add_box("StripeBot", (2.82, 0.16, 0.16), (0.0, 0.0, 2.98), mat=m_accent, parent=root)

    export_glb(os.path.join(PROP_DIR, "flex_board_coaching.glb"))


def build_wooden_ganga_boat():
    clear_scene()
    m_wood = make_mat("HullWood", (0.34, 0.22, 0.14), 0.88)
    m_trim = make_mat("BoatTrim", (0.78, 0.22, 0.14), 0.74)
    m_tarp = make_mat("Canopy", (0.14, 0.44, 0.68), 0.82)

    root = make_empty("BoatRoot")
    add_box("HullMid", (1.6, 4.2, 0.65), (0.0, 0.0, 0.30), mat=m_wood, parent=root, bevel=0.14)
    add_box("Bow", (1.0, 1.4, 0.72), (0.0, 2.5, 0.42), rot=(math.radians(16), 0, 0), mat=m_wood, parent=root, bevel=0.14)
    add_box("Stern", (1.0, 1.2, 0.68), (0.0, -2.4, 0.40), rot=(math.radians(-14), 0, 0), mat=m_wood, parent=root, bevel=0.14)
    add_box("TrimBand", (1.66, 4.0, 0.14), (0.0, 0.0, 0.54), mat=m_trim, parent=root)
    add_box("Roof", (1.42, 2.2, 0.08), (0.0, -0.2, 1.55), mat=m_tarp, parent=root, bevel=0.02)
    for sx in (-0.64, 0.64):
        for sy in (-1.1, 0.7):
            add_cyl("Post", 0.035, 1.0, (sx, sy, 1.06), verts=6, mat=m_wood, parent=root)

    export_glb(os.path.join(PROP_DIR, "wooden_ganga_boat.glb"))


def build_pigeon_bird():
    clear_scene()
    m_bird = make_mat("Bird", (0.28, 0.31, 0.36), 0.82)
    root = make_empty("BirdRoot")
    add_sphere("Body", 0.10, (0.0, 0.0, 0.0), scale=(0.8, 1.7, 0.65), segs=6, rings=4, mat=m_bird, parent=root)
    add_box("WingL", (0.58, 0.22, 0.03), (-0.30, 0.02, 0.07), rot=(0, math.radians(-18), 0), mat=m_bird, parent=root)
    add_box("WingR", (0.58, 0.22, 0.03), (0.30, 0.02, 0.07), rot=(0, math.radians(18), 0), mat=m_bird, parent=root)
    export_glb(os.path.join(PROP_DIR, "pigeon_bird.glb"))


if __name__ == "__main__":
    print("=== Building Living City Assets (Bharat Moto Sim) ===")
    build_pedestrian("ped_kurta.glb", (0.90, 0.86, 0.76), (0.86, 0.84, 0.78), (0.56, 0.38, 0.27), (0.08, 0.07, 0.06), dupatta_col=(0.88, 0.42, 0.12))
    build_pedestrian("ped_saree.glb", (0.82, 0.16, 0.28), (0.76, 0.14, 0.24), (0.60, 0.42, 0.30), (0.06, 0.05, 0.05), is_saree=True, dupatta_col=(0.94, 0.72, 0.14))
    build_pedestrian("ped_shirt.glb", (0.18, 0.42, 0.68), (0.14, 0.18, 0.26), (0.52, 0.35, 0.24), (0.08, 0.07, 0.06))
    build_pedestrian("ped_student.glb", (0.88, 0.90, 0.94), (0.16, 0.20, 0.28), (0.58, 0.40, 0.28), (0.07, 0.06, 0.05), has_pack=True)
    build_sitting_cow()
    build_moving_scooter_with_rider()
    build_cycle_rickshaw()
    build_chai_stall()
    build_plastic_chairs_table()
    build_upgraded_vegetable_thela()
    build_neem_tree()
    build_peepal_tree()
    build_palm_tree()
    build_bougainvillea_bush()
    build_street_light()
    build_bunting_festoon()
    build_flex_board()
    build_wooden_ganga_boat()
    build_pigeon_bird()
    print("=== ALL 19 LIVING CITY GLBs EXPORTED ===")
