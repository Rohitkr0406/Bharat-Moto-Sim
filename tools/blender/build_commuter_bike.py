import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(__file__))
from common_mat import (
    reset_scene, make_mat, make_empty, link_obj, add_box, add_cyl, add_torus, export_glb
)


def add_strut(name: str, p0, p1, radius: float, segments: int, mat, parent):
    """Create a cylinder connecting two 3D points p0 -> p1 in parent local space."""
    v0 = Vector(p0)
    v1 = Vector(p1)
    diff = v1 - v0
    length = diff.length
    if length < 1e-5:
        return None
    mid = (v0 + v1) * 0.5
    rot = diff.normalized().to_track_quat("Z", "Y").to_euler()
    return add_cyl(name, radius=radius, depth=length, segments=segments,
                   location=tuple(mid), rotation=tuple(rot), mat=mat, parent=parent)


def add_cable_path(prefix: str, points, radius: float, segments: int, mat, parent):
    """Create a smooth multi-segment cable housing along a list of 3D waypoints."""
    for i in range(len(points) - 1):
        add_strut(f"{prefix}_{i}", points[i], points[i + 1], radius, segments, mat, parent)


def add_mirror_quad(name: str, width: float, height: float, location=(0, 0, 0), rotation=(0, 0, 0), mat=None, parent=None):
    """Create a single-sided quad facing -Y (toward rider) with full [0..1] UV mapping."""
    hw = width * 0.5
    hh = height * 0.5
    bm = bmesh.new()
    v0 = bm.verts.new((-hw, 0.0, -hh))  # bottom-left
    v1 = bm.verts.new((hw, 0.0, -hh))   # bottom-right
    v2 = bm.verts.new((hw, 0.0, hh))    # top-right
    v3 = bm.verts.new((-hw, 0.0, hh))   # top-left
    face = bm.faces.new((v0, v1, v2, v3))  # normal points strictly -Y
    uv_layer = bm.loops.layers.uv.new("UVMap")
    for loop, uv in zip(face.loops, ((0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0))):
        loop[uv_layer].uv = uv

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    obj.location = location
    obj.rotation_euler = rotation
    if mat:
        obj.data.materials.append(mat)
    return link_obj(obj, parent)


def hb_to_fork(pt, rake: float):
    """Transform a point from Handlebar space (origin (0,0,0.11), rot (-rake,0,0)) into FrontFork space."""
    x, y, z = pt
    ang = -rake
    c = math.cos(ang)
    s = math.sin(ang)
    return (x, y * c - z * s, y * s + z * c + 0.11)


def add_sculpted_fuel_tank(name: str, mat, parent):
    """Build a sculpted 150cc commuter fuel tank with concave left/right knee recesses."""
    # Stations from rear seat junction (y=-0.06) to steering neck (y=+0.36)
    stations = [
        # (y, half_w, z_bot, z_top, recess_strength)
        (-0.06, 0.105, 0.70, 0.785, 0.25),
        (0.01,  0.128, 0.69, 0.815, 0.85),
        (0.08,  0.144, 0.68, 0.848, 1.00),
        (0.15,  0.158, 0.68, 0.872, 0.75),
        (0.22,  0.165, 0.68, 0.880, 0.25),
        (0.29,  0.152, 0.69, 0.872, 0.00),
        (0.34,  0.122, 0.70, 0.852, 0.00),
        (0.37,  0.082, 0.71, 0.830, 0.00),
    ]
    n_ring = 20

    bm = bmesh.new()
    rings = []

    for y_pos, half_w, z_bot, z_top, rec_str in stations:
        z_mid = 0.5 * (z_bot + z_top)
        half_h = 0.5 * (z_top - z_bot)
        ring = []
        for k in range(n_ring):
            theta = (2.0 * math.pi * k) / n_ring
            sx = math.cos(theta)
            sz = math.sin(theta)

            # Crowned top spine and slightly fuller shoulders
            crown = 0.88 if sz > 0.0 else 0.96
            x = sx * half_w * (crown + 0.12 * (1.0 - sz * sz))
            # Flatten underside slightly for frame backbone clearance
            if sz < -0.45:
                z_local = (-0.45 + (sz + 0.45) * 0.55) * half_h
            else:
                z_local = sz * half_h

            # Concave knee recess carved into lower-side flanks (|sx| > 0.45, sz in [-0.55, +0.42])
            if rec_str > 0.0 and abs(sx) > 0.35 and -0.60 < sz < 0.45:
                lat_mask = max(0.0, (abs(sx) - 0.35) / 0.65)
                vert_center = -0.06
                vert_dist = abs(sz - vert_center) / 0.52
                vert_mask = max(0.0, 1.0 - vert_dist * vert_dist)
                recess_depth = 0.034 * rec_str * lat_mask * vert_mask
                x -= math.copysign(recess_depth, x)

            ring.append(bm.verts.new((x, y_pos, z_mid + z_local)))
        rings.append(ring)

    # Connect rings with quads
    for i in range(len(rings) - 1):
        r0 = rings[i]
        r1 = rings[i + 1]
        for k in range(n_ring):
            kn = (k + 1) % n_ring
            bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))

    # Cap rear and front ends
    rear_center = bm.verts.new((0.0, stations[0][0] - 0.01, 0.5 * (stations[0][2] + stations[0][3])))
    front_center = bm.verts.new((0.0, stations[-1][0] + 0.01, 0.5 * (stations[-1][2] + stations[-1][3])))
    for k in range(n_ring):
        kn = (k + 1) % n_ring
        bm.faces.new((rings[0][kn], rings[0][k], rear_center))
        bm.faces.new((rings[-1][k], rings[-1][kn], front_center))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()

    for poly in mesh.polygons:
        poly.use_smooth = True

    obj = bpy.data.objects.new(name, mesh)
    if mat:
        obj.data.materials.append(mat)
    return link_obj(obj, parent)


def build_wheel(name: str, parent, tire_mat, rim_mat, disc_mat):
    root = make_empty(name, (0, 0, 0), (0, 0, 0), parent)
    # Tire torus around X axis (Blender Y-forward, Z-up -> rotate 90 deg around Y)
    add_torus(f"{name}_Tire", major_radius=0.235, minor_radius=0.055, major_seg=26, minor_seg=10,
              location=(0, 0, 0), rotation=(0, math.pi / 2, 0), mat=tire_mat, parent=root)
    # Alloy rim barrel & hub
    add_cyl(f"{name}_Hub", radius=0.045, depth=0.11, segments=14,
            location=(0, 0, 0), rotation=(0, math.pi / 2, 0), mat=rim_mat, parent=root)
    # 5 alloy spokes
    for i in range(5):
        ang = i * (2.0 * math.pi / 5.0)
        add_box(f"{name}_Spoke_{i}", size=(0.025, 0.024, 0.36),
                location=(0, 0, 0), rotation=(ang, 0, 0), mat=rim_mat, parent=root)
    # Brake disc
    add_cyl(f"{name}_Disc", radius=0.125, depth=0.008, segments=20,
            location=(0.055, 0, 0), rotation=(0, math.pi / 2, 0), mat=disc_mat, parent=root)
    return root


def build_bike(out_path: str):
    reset_scene()

    # Materials (Clean Stylized Indian 150cc Commuter Bike)
    mat_paint = make_mat("TankRed", (0.76, 0.07, 0.09, 1.0), metallic=0.45, roughness=0.26)
    mat_frame = make_mat("FrameBlack", (0.06, 0.06, 0.07, 1.0), metallic=0.35, roughness=0.48)
    mat_engine = make_mat("EngineSilver", (0.58, 0.60, 0.63, 1.0), metallic=0.75, roughness=0.34)
    mat_chrome = make_mat("Chrome", (0.86, 0.88, 0.90, 1.0), metallic=0.95, roughness=0.14)
    mat_rubber = make_mat("RubberBlack", (0.04, 0.04, 0.045, 1.0), metallic=0.0, roughness=0.82)
    mat_cable = make_mat("CableSheath", (0.08, 0.08, 0.09, 1.0), metallic=0.05, roughness=0.62)
    mat_seat = make_mat("SeatLeather", (0.09, 0.08, 0.085, 1.0), metallic=0.0, roughness=0.68)
    mat_rim = make_mat("AlloyGunmetal", (0.18, 0.19, 0.21, 1.0), metallic=0.75, roughness=0.32)
    mat_glass = make_mat("DashGlass", (0.05, 0.09, 0.14, 1.0), metallic=0.1, roughness=0.12)
    mat_lcd = make_mat("DashLCD", (0.08, 0.22, 0.28, 1.0), metallic=0.05, roughness=0.18,
                       emission=(0.12, 0.45, 0.55, 1.0), emission_strength=0.45)
    mat_mirror = make_mat("MirrorSurface", (0.72, 0.78, 0.82, 1.0), metallic=0.9, roughness=0.06)

    # Exterior lamps (separate materials so CockpitAnimator can drive L/R/Head/Tail independently)
    mat_headlight = make_mat("HeadlightEmit", (1.0, 0.96, 0.85, 1.0), roughness=0.1,
                             emission=(1.0, 0.95, 0.82, 1.0), emission_strength=2.5)
    mat_tail = make_mat("TailEmit", (0.9, 0.05, 0.05, 1.0), roughness=0.2,
                        emission=(0.95, 0.05, 0.05, 1.0), emission_strength=1.5)
    mat_blinker_l = make_mat("AmberBlinkerLeft", (1.0, 0.55, 0.05, 1.0), roughness=0.2,
                             emission=(1.0, 0.55, 0.05, 1.0), emission_strength=0.15)
    mat_blinker_r = make_mat("AmberBlinkerRight", (1.0, 0.55, 0.05, 1.0), roughness=0.2,
                             emission=(1.0, 0.55, 0.05, 1.0), emission_strength=0.15)

    # Separate Dashboard LED telltale materials on InstrumentCluster
    mat_led_neutral = make_mat("DashNeutralEmit", (0.10, 0.95, 0.25, 1.0), roughness=0.15,
                               emission=(0.10, 1.00, 0.25, 1.0), emission_strength=1.8)
    mat_led_turn_l = make_mat("DashTurnLeftEmit", (1.00, 0.60, 0.05, 1.0), roughness=0.15,
                              emission=(1.00, 0.60, 0.05, 1.0), emission_strength=0.15)
    mat_led_turn_r = make_mat("DashTurnRightEmit", (1.00, 0.60, 0.05, 1.0), roughness=0.15,
                              emission=(1.00, 0.60, 0.05, 1.0), emission_strength=0.15)
    mat_led_highbeam = make_mat("DashHighBeamEmit", (0.12, 0.48, 1.00, 1.0), roughness=0.15,
                                emission=(0.15, 0.52, 1.00, 1.0), emission_strength=0.15)
    mat_led_sidestand = make_mat("DashSideStandEmit", (1.00, 0.16, 0.08, 1.0), roughness=0.15,
                                 emission=(1.00, 0.16, 0.08, 1.0), emission_strength=1.4)

    # Root at rear-axle ground contact center (0, 0, 0), +Y forward, +Z up, +X right
    # Wheelbase = 1.32 m: Rear wheel at Y = -0.66, Front wheel at Y = +0.66, axle Z = 0.29
    bike_root = make_empty("CommuterBikeRoot", (0, 0, 0))
    chassis = make_empty("Chassis", (0, 0, 0), (0, 0, 0), bike_root)

    # Frame spine, downtube, subframe & swingarm
    add_box("MainSpine", (0.09, 0.95, 0.10), (0, 0.02, 0.62), (math.radians(-16), 0, 0), mat_frame, chassis)
    add_box("DownTube", (0.08, 0.08, 0.52), (0, 0.34, 0.48), (math.radians(22), 0, 0), mat_frame, chassis)
    add_box("SwingArm_L", (0.04, 0.54, 0.06), (-0.11, -0.39, 0.31), (math.radians(-4), 0, 0), mat_frame, chassis)
    add_box("SwingArm_R", (0.04, 0.54, 0.06), (0.11, -0.39, 0.31), (math.radians(-4), 0, 0), mat_frame, chassis)
    add_cyl("BikeHorn", 0.036, 0.022, 14, (-0.055, 0.34, 0.43), (math.pi / 2, 0, math.radians(-12)), mat_frame, chassis)

    # Engine block + air-cooled cylinder fins + clutch actuator arm
    add_box("CrankCase", (0.24, 0.32, 0.22), (0, 0.02, 0.35), (0, 0, 0), mat_engine, chassis, bevel=0.015)
    add_box("CylinderBlock", (0.16, 0.16, 0.20), (0, 0.08, 0.53), (math.radians(12), 0, 0), mat_engine, chassis, bevel=0.008)
    for idx, z_fin in enumerate((0.47, 0.50, 0.53, 0.56, 0.59)):
        y_fin = 0.08 + (z_fin - 0.53) * math.tan(math.radians(12))
        add_box(f"CylinderFin_{idx}", (0.188, 0.185, 0.007), (0, y_fin, z_fin), (math.radians(12), 0, 0), mat_engine, chassis)
    add_box("ClutchActuatorArm", (0.022, 0.055, 0.016), (-0.105, -0.05, 0.42), (math.radians(-18), 0, 0), mat_chrome, chassis)

    # Exhaust pipe + muffler on right side
    add_cyl("ExhaustHeader", 0.022, 0.45, 10, (0.13, 0.02, 0.30), (math.radians(68), 0, 0), mat_chrome, chassis)
    add_cyl("MufflerBody", 0.052, 0.62, 14, (0.16, -0.45, 0.28), (math.radians(84), 0, 0), mat_frame, chassis)
    add_cyl("MufflerShield", 0.056, 0.42, 12, (0.17, -0.44, 0.28), (math.radians(84), 0, 0), mat_chrome, chassis)

    # Sculpted fuel tank with concave knee recesses, forward shrouds & flush fuel cap
    add_sculpted_fuel_tank("FuelTankMain", mat_paint, chassis)
    add_box("TankShroud_L", (0.024, 0.16, 0.12), (-0.158, 0.24, 0.75), (math.radians(-14), 0, math.radians(-10)), mat_frame, chassis, bevel=0.005)
    add_box("TankShroud_R", (0.024, 0.16, 0.12), (0.158, 0.24, 0.75), (math.radians(-14), 0, math.radians(10)), mat_frame, chassis, bevel=0.005)
    add_box("TankKneePad_L", (0.018, 0.19, 0.095), (-0.114, 0.08, 0.75), (0, 0, math.radians(10)), mat_rubber, chassis, bevel=0.005)
    add_box("TankKneePad_R", (0.018, 0.19, 0.095), (0.114, 0.08, 0.75), (0, 0, math.radians(-10)), mat_rubber, chassis, bevel=0.005)
    add_cyl("FuelCapRing", 0.050, 0.010, 16, (0, 0.20, 0.876), (0, 0, 0), mat_rim, chassis)
    add_cyl("FuelCap", 0.038, 0.014, 14, (0, 0.20, 0.882), (0, 0, 0), mat_chrome, chassis)

    # Commuter seat, twin rear shocks, pillion grab rail & tail cowl
    add_box("RiderSeat", (0.25, 0.66, 0.10), (0, -0.34, 0.74), (math.radians(4), 0, 0), mat_seat, chassis, bevel=0.025)
    add_box("SidePanel_L", (0.04, 0.36, 0.16), (-0.13, -0.18, 0.63), (0, 0, 0), mat_paint, chassis, bevel=0.01)
    add_box("SidePanel_R", (0.04, 0.36, 0.16), (0.13, -0.18, 0.63), (0, 0, 0), mat_paint, chassis, bevel=0.01)
    add_box("TailCowl", (0.20, 0.28, 0.10), (0, -0.72, 0.78), (math.radians(12), 0, 0), mat_paint, chassis, bevel=0.015)
    add_box("RearMudguard", (0.15, 0.26, 0.04), (0, -0.84, 0.62), (math.radians(-42), 0, 0), mat_frame, chassis)
    add_box("TailBrakeGlow", (0.12, 0.04, 0.05), (0, -0.86, 0.78), (0, 0, 0), mat_tail, chassis)
    add_box("RearBlinker_L", (0.042, 0.035, 0.028), (-0.11, -0.84, 0.71), (0, 0, 0), mat_blinker_l, chassis)
    add_box("RearBlinker_R", (0.042, 0.035, 0.028), (0.11, -0.84, 0.71), (0, 0, 0), mat_blinker_r, chassis)

    # Pillion Grab Rail & Rear Twin Shock Absorbers
    add_strut("GrabRail_L", (-0.11, -0.66, 0.79), (-0.09, -0.84, 0.83), 0.011, 8, mat_rim, chassis)
    add_strut("GrabRail_R", (0.11, -0.66, 0.79), (0.09, -0.84, 0.83), 0.011, 8, mat_rim, chassis)
    add_strut("GrabRail_Rear", (-0.09, -0.84, 0.83), (0.09, -0.84, 0.83), 0.011, 8, mat_rim, chassis)
    for side, sx in (("L", -1.0), ("R", 1.0)):
        add_strut(f"RearShock_{side}", (sx * 0.125, -0.58, 0.33), (sx * 0.115, -0.49, 0.67), 0.014, 10, mat_chrome, chassis)
        add_strut(f"RearShockSpring_{side}", (sx * 0.122, -0.555, 0.415), (sx * 0.117, -0.51, 0.59), 0.024, 10, mat_frame, chassis)

    # Chain Guard, Front Sprocket Cover & Drive Chain (Left side)
    add_box("FrontSprocketCover", (0.045, 0.12, 0.13), (-0.122, -0.11, 0.34), (0, 0, 0), mat_engine, chassis, bevel=0.008)
    add_box("ChainGuardUpper", (0.042, 0.51, 0.028), (-0.120, -0.39, 0.392), (math.radians(4), 0, 0), mat_frame, chassis, bevel=0.004)
    add_box("ChainGuardSkirt", (0.010, 0.49, 0.042), (-0.138, -0.39, 0.372), (math.radians(4), 0, 0), mat_frame, chassis)
    add_box("ChainGuardRearCap", (0.038, 0.075, 0.075), (-0.120, -0.65, 0.345), (math.radians(-18), 0, 0), mat_frame, chassis, bevel=0.005)
    add_strut("DriveChainUpper", (-0.088, -0.12, 0.385), (-0.074, -0.66, 0.378), 0.009, 6, mat_rim, chassis)
    add_strut("DriveChainLower", (-0.088, -0.12, 0.285), (-0.074, -0.66, 0.205), 0.009, 6, mat_rim, chassis)

    # Footpegs, Gear Shifter (Left), Rear Brake Pedal (Right), Side Stand with Footpad (Left), Kick Starter (Right)
    add_cyl("Footpeg_L", 0.018, 0.12, 10, (-0.19, -0.05, 0.30), (0, math.pi / 2, 0), mat_rubber, chassis)
    add_cyl("Footpeg_R", 0.018, 0.12, 10, (0.19, -0.05, 0.30), (0, math.pi / 2, 0), mat_rubber, chassis)

    gear_pedal = make_empty("GearShifterPedal", (-0.16, 0.02, 0.29), (0, 0, 0), chassis)
    add_box("GearArm", (0.015, 0.12, 0.018), (0, 0.05, 0), (0, 0, 0), mat_chrome, gear_pedal)
    add_cyl("GearToe", 0.014, 0.05, 10, (-0.03, 0.11, 0), (0, math.pi / 2, 0), mat_rubber, gear_pedal)

    rear_brake = make_empty("RearBrakePedal", (0.16, 0.02, 0.29), (0, 0, 0), chassis)
    add_box("RearBrakeArm", (0.015, 0.13, 0.018), (0, 0.06, 0), (0, 0, 0), mat_chrome, rear_brake)
    add_box("RearBrakePad", (0.045, 0.035, 0.015), (0.02, 0.12, 0.008), (0, 0, 0), mat_chrome, rear_brake)

    # Side Stand with Kickstand Footpad & Toe Tang (sits flat at CockpitAnimator rotation.x = +0.45 rad)
    side_stand = make_empty("SideStand", (-0.13, -0.14, 0.25), (0, 0, 0), chassis)
    add_box("SideStandBracket", (0.028, 0.032, 0.032), (0, 0, 0), (0, 0, 0), mat_frame, side_stand)
    stand_tip = (-0.040, -0.235, -0.135)
    add_strut("SideStandLeg", (0.0, 0.0, 0.0), stand_tip, 0.013, 10, mat_frame, side_stand)
    add_box("SideStandFootpad", (0.048, 0.058, 0.011), stand_tip, (math.radians(-26), 0, 0), mat_frame, side_stand, bevel=0.003)
    add_strut("SideStandToeTang", (-0.028, -0.165, -0.095), (-0.072, -0.175, -0.095), 0.006, 8, mat_chrome, side_stand)

    # Interactive Kick-Starter Assembly (Right side behind crank)
    kick_pivot = make_empty("KickStarterPivot", (0.15, -0.10, 0.34), (0, 0, 0), chassis)
    kick_arm = make_empty("KickStarterArm", (0, 0, 0), (0, 0, 0), kick_pivot)
    add_box("KickShaft", (0.02, 0.02, 0.22), (0.03, 0, 0.10), (math.radians(-10), 0, 0), mat_chrome, kick_arm)
    add_cyl("KickPedalRubber", 0.016, 0.075, 10, (0.065, 0.01, 0.20), (0, math.pi / 2, 0), mat_rubber, kick_arm)

    # Rear wheel + Left-side Rear Sprocket
    rear_wheel_mount = make_empty("RearWheel", (0, -0.66, 0.29), (0, 0, 0), bike_root)
    build_wheel("RearWheelMesh", rear_wheel_mount, mat_rubber, mat_rim, mat_chrome)
    add_cyl("RearSprocket", radius=0.092, depth=0.008, segments=22,
            location=(-0.068, 0, 0), rotation=(0, math.pi / 2, 0), mat=mat_rim, parent=rear_wheel_mount)
    add_cyl("RearSprocketHub", radius=0.046, depth=0.014, segments=14,
            location=(-0.066, 0, 0), rotation=(0, math.pi / 2, 0), mat=mat_engine, parent=rear_wheel_mount)

    # Steering Head / Front Fork Assembly (24 degree rake at Y = +0.44, Z = 0.78)
    rake = math.radians(24)
    front_fork = make_empty("FrontFork", (0, 0.44, 0.78), (rake, 0, 0), bike_root)
    # Fork stanchions down toward front axle
    add_cyl("ForkTube_L", 0.022, 0.64, 12, (-0.10, 0.0, -0.26), (0, 0, 0), mat_chrome, front_fork)
    add_cyl("ForkTube_R", 0.022, 0.64, 12, (0.10, 0.0, -0.26), (0, 0, 0), mat_chrome, front_fork)
    add_box("TripleClampTop", (0.25, 0.09, 0.025), (0, 0, 0.06), (0, 0, 0), mat_frame, front_fork)
    add_box("FrontFender", (0.14, 0.32, 0.05), (0, 0.04, -0.28), (math.radians(-18), 0, 0), mat_paint, front_fork, bevel=0.01)
    add_box("FrontBrakeCaliper", (0.042, 0.075, 0.065), (0.064, -0.055, -0.44), (0, 0, 0), mat_engine, front_fork, bevel=0.006)

    # Headlight Cowl + Blinkers attached to fork
    add_box("HeadlightCowl", (0.23, 0.16, 0.20), (0, 0.11, -0.02), (math.radians(-20), 0, 0), mat_paint, front_fork, bevel=0.025)
    add_box("HeadlightGlow", (0.15, 0.03, 0.10), (0, 0.18, -0.02), (math.radians(-20), 0, 0), mat_headlight, front_fork)
    add_box("LeftBlinkerGlow", (0.05, 0.04, 0.035), (-0.15, 0.10, 0.02), (0, 0, 0), mat_blinker_l, front_fork)
    add_box("RightBlinkerGlow", (0.05, 0.04, 0.035), (0.15, 0.10, 0.02), (0, 0, 0), mat_blinker_r, front_fork)

    # Cockpit Instrument Cluster (mounted on fork facing rider)
    cluster = make_empty("InstrumentCluster", (0, 0.06, 0.12), (math.radians(-40), 0, 0), front_fork)
    add_box("ClusterHousing", (0.205, 0.042, 0.115), (0, 0, 0), (0, 0, 0), mat_frame, cluster, bevel=0.008)
    add_box("ClusterVisor", (0.190, 0.030, 0.012), (0, -0.024, 0.054), (math.radians(10), 0, 0), mat_frame, cluster)
    add_box("ClusterScreen", (0.176, 0.010, 0.088), (0, -0.020, -0.002), (0, 0, 0), mat_glass, cluster)
    add_box("ClusterBezelPlate", (0.168, 0.004, 0.080), (0, -0.0238, -0.002), (0, 0, 0), mat_frame, cluster)

    # Analog Speedo Dial + Digital LCD window on InstrumentCluster face (-Y side)
    add_torus("SpeedoRing", major_radius=0.028, minor_radius=0.0025, major_seg=18, minor_seg=6,
              location=(-0.038, -0.0255, -0.009), rotation=(math.pi / 2, 0, 0), mat=mat_chrome, parent=cluster)
    add_cyl("SpeedoDial", radius=0.026, depth=0.002, segments=16,
            location=(-0.038, -0.0250, -0.009), rotation=(math.pi / 2, 0, 0), mat=mat_glass, parent=cluster)
    add_box("SpeedoNeedle", (0.003, 0.002, 0.020), (-0.043, -0.0268, -0.005), (0, math.radians(32), 0), mat_paint, cluster)
    add_box("DigitalLCD", (0.058, 0.003, 0.042), (0.042, -0.0252, -0.009), (0, 0, 0), mat_lcd, cluster)

    # 5 Separate Crisp Telltale LEDs along top strip of InstrumentCluster
    add_box("LeftTurnLED", (0.015, 0.005, 0.009), (-0.064, -0.0265, 0.030), (0, 0, 0), mat_led_turn_l, cluster)
    add_cyl("HighBeamLED", radius=0.0052, depth=0.005, segments=12,
            location=(-0.032, -0.0265, 0.030), rotation=(math.pi / 2, 0, 0), mat=mat_led_highbeam, parent=cluster)
    add_cyl("NeutralLED", radius=0.0062, depth=0.005, segments=12,
            location=(0.0, -0.0265, 0.030), rotation=(math.pi / 2, 0, 0), mat=mat_led_neutral, parent=cluster)
    add_cyl("SideStandLED", radius=0.0052, depth=0.005, segments=12,
            location=(0.032, -0.0265, 0.030), rotation=(math.pi / 2, 0, 0), mat=mat_led_sidestand, parent=cluster)
    add_box("RightTurnLED", (0.015, 0.005, 0.009), (0.064, -0.0265, 0.030), (0, 0, 0), mat_led_turn_r, cluster)

    # Handlebars & Controls (Total width ~0.74m)
    handlebar = make_empty("Handlebar", (0, 0.0, 0.11), (-rake, 0, 0), front_fork)
    add_cyl("BarCenter", 0.013, 0.26, 12, (0, 0, 0.02), (0, math.pi / 2, 0), mat_chrome, handlebar)
    add_cyl("BarLeft", 0.013, 0.26, 12, (-0.24, -0.04, 0.035), (0, math.radians(82), math.radians(-14)), mat_chrome, handlebar)
    add_cyl("BarRight", 0.013, 0.26, 12, (0.24, -0.04, 0.035), (0, math.radians(82), math.radians(14)), mat_chrome, handlebar)

    # Grips
    add_cyl("GripLeft", 0.019, 0.12, 12, (-0.31, -0.058, 0.044), (0, math.radians(82), math.radians(-14)), mat_rubber, handlebar)
    throttle = make_empty("ThrottleGrip", (0.31, -0.058, 0.044), (0, math.radians(82), math.radians(14)), handlebar)
    add_cyl("ThrottleRubber", 0.020, 0.12, 12, (0, 0, 0), (0, 0, 0), mat_rubber, throttle)

    # Switch Cubes & Lever Perches / Master Cylinder
    add_box("SwitchCube_L", (0.045, 0.05, 0.055), (-0.23, -0.04, 0.035), (0, 0, 0), mat_frame, handlebar, bevel=0.005)
    add_box("SwitchCube_R", (0.045, 0.05, 0.055), (0.23, -0.04, 0.035), (0, 0, 0), mat_frame, handlebar, bevel=0.005)
    add_box("ClutchPerch", (0.034, 0.032, 0.028), (-0.215, -0.015, 0.040), (0, 0, 0), mat_frame, handlebar, bevel=0.004)
    add_box("BrakeMasterCyl", (0.046, 0.040, 0.034), (0.215, -0.015, 0.042), (0, 0, 0), mat_frame, handlebar, bevel=0.005)
    add_cyl("ClutchAdjusterBarrel", 0.007, 0.026, 8, (-0.195, 0.005, 0.040), (0, math.radians(78), math.radians(18)), mat_chrome, handlebar)

    # Articulated Clutch Lever (Left) & Front Brake Lever (Right)
    clutch_lever = make_empty("ClutchLever", (-0.23, -0.01, 0.04), (0, 0, 0), handlebar)
    add_box("ClutchBlade", (0.13, 0.014, 0.018), (-0.065, 0.03, 0), (0, 0, math.radians(14)), mat_chrome, clutch_lever, bevel=0.003)

    front_brake_lever = make_empty("FrontBrakeLever", (0.23, -0.01, 0.04), (0, 0, 0), handlebar)
    add_box("FrontBrakeBlade", (0.13, 0.014, 0.018), (0.065, 0.03, 0), (0, 0, math.radians(-14)), mat_chrome, front_brake_lever, bevel=0.003)

    # Front-Brake Cable/Hose Housing (Handlebar Master Cylinder -> Fork Stanchion Clamp -> FrontBrakeCaliper)
    brake_pts = [
        hb_to_fork((0.195, 0.008, 0.040), rake),
        (0.155, 0.065, 0.060),
        (0.120, 0.055, -0.050),
        (0.112, 0.040, -0.180),
        (0.105, 0.022, -0.320),
        (0.072, -0.045, -0.430),
    ]
    add_cable_path("FrontBrakeCable", brake_pts, radius=0.0055, segments=8, mat=mat_cable, parent=front_fork)
    add_box("BrakeHoseClamp", (0.026, 0.028, 0.016), (0.108, 0.025, -0.180), (0, 0, 0), mat_rubber, front_fork)

    # Clutch Cable Housing (Upper loop on FrontFork from ClutchPerch -> Steering Head Guide, then Chassis -> ClutchActuatorArm)
    clutch_upper_pts = [
        hb_to_fork((-0.185, 0.012, 0.040), rake),
        (-0.125, 0.068, 0.065),
        (-0.070, 0.065, 0.000),
        (-0.048, 0.035, -0.095),
    ]
    add_cable_path("ClutchCableUpper", clutch_upper_pts, radius=0.0055, segments=8, mat=mat_cable, parent=front_fork)
    add_cyl("ClutchCableGuide", 0.010, 0.020, 8, (-0.055, 0.042, -0.065), (0, math.radians(20), 0), mat_rubber, front_fork)

    clutch_lower_pts = [
        (-0.050, 0.37, 0.68),
        (-0.055, 0.30, 0.56),
        (-0.075, 0.20, 0.47),
        (-0.102, 0.08, 0.44),
        (-0.105, -0.04, 0.42),
    ]
    add_cable_path("ClutchCableLower", clutch_lower_pts, radius=0.0055, segments=8, mat=mat_cable, parent=chassis)

    # Side Mirrors (Left & Right housings + single-sided [0..1] UV-mapped MirrorGlass quads facing -Y)
    add_cyl("MirrorStem_L", 0.007, 0.15, 8, (-0.24, -0.02, 0.12), (0, math.radians(-22), 0), mat_frame, handlebar)
    add_box("MirrorHousing_L", (0.13, 0.035, 0.075), (-0.30, -0.01, 0.19), (0, 0, math.radians(12)), mat_frame, handlebar, bevel=0.008)
    add_mirror_quad("LeftMirrorGlass", 0.115, 0.062, (-0.30, -0.029, 0.19), (0, 0, math.radians(12)), mat_mirror, handlebar)

    add_cyl("MirrorStem_R", 0.007, 0.15, 8, (0.24, -0.02, 0.12), (0, math.radians(22), 0), mat_frame, handlebar)
    add_box("MirrorHousing_R", (0.13, 0.035, 0.075), (0.30, -0.01, 0.19), (0, 0, math.radians(-12)), mat_frame, handlebar, bevel=0.008)
    add_mirror_quad("RightMirrorGlass", 0.115, 0.062, (0.30, -0.029, 0.19), (0, 0, math.radians(-12)), mat_mirror, handlebar)

    # Front Wheel (at Y = +0.66, Z = 0.29 in world -> relative to FrontFork, offset down ~0.538)
    front_wheel_mount = make_empty("FrontWheel", (0, 0.0, -0.538), (-rake, 0, 0), front_fork)
    build_wheel("FrontWheelMesh", front_wheel_mount, mat_rubber, mat_rim, mat_chrome)

    export_glb(out_path)


if __name__ == "__main__":
    default_out = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "assets", "models", "commuter_bike.glb"))
    build_bike(default_out)
