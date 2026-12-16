import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from common_mat import (
    reset_scene, make_mat, make_empty, add_box, add_cyl, add_torus, export_glb
)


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
    mat_seat = make_mat("SeatLeather", (0.09, 0.08, 0.085, 1.0), metallic=0.0, roughness=0.68)
    mat_rim = make_mat("AlloyGunmetal", (0.18, 0.19, 0.21, 1.0), metallic=0.75, roughness=0.32)
    mat_glass = make_mat("DashGlass", (0.05, 0.09, 0.14, 1.0), metallic=0.1, roughness=0.12)
    mat_mirror = make_mat("MirrorSurface", (0.72, 0.78, 0.82, 1.0), metallic=0.9, roughness=0.06)
    mat_headlight = make_mat("HeadlightEmit", (1.0, 0.96, 0.85, 1.0), roughness=0.1,
                             emission=(1.0, 0.95, 0.82, 1.0), emission_strength=2.5)
    mat_tail = make_mat("TailEmit", (0.9, 0.05, 0.05, 1.0), roughness=0.2,
                        emission=(0.95, 0.05, 0.05, 1.0), emission_strength=1.5)
    mat_blinker = make_mat("AmberBlinker", (1.0, 0.55, 0.05, 1.0), roughness=0.2,
                           emission=(1.0, 0.55, 0.05, 1.0), emission_strength=0.2)

    # Root at rear-axle ground contact center (0, 0, 0), +Y forward, +Z up, +X right
    # Wheelbase = 1.32 m: Rear wheel at Y = -0.66, Front wheel at Y = +0.66, axle Z = 0.29
    bike_root = make_empty("CommuterBikeRoot", (0, 0, 0))
    chassis = make_empty("Chassis", (0, 0, 0), (0, 0, 0), bike_root)

    # Frame spine & swingarm
    add_box("MainSpine", (0.09, 0.95, 0.10), (0, 0.02, 0.62), (math.radians(-16), 0, 0), mat_frame, chassis)
    add_box("DownTube", (0.08, 0.08, 0.52), (0, 0.34, 0.48), (math.radians(22), 0, 0), mat_frame, chassis)
    add_box("SwingArm_L", (0.04, 0.54, 0.06), (-0.11, -0.39, 0.31), (math.radians(-4), 0, 0), mat_frame, chassis)
    add_box("SwingArm_R", (0.04, 0.54, 0.06), (0.11, -0.39, 0.31), (math.radians(-4), 0, 0), mat_frame, chassis)

    # Engine block + cylinder head with cooling fins
    add_box("CrankCase", (0.24, 0.32, 0.22), (0, 0.02, 0.35), (0, 0, 0), mat_engine, chassis, bevel=0.015)
    add_box("CylinderBlock", (0.16, 0.16, 0.20), (0, 0.08, 0.53), (math.radians(12), 0, 0), mat_engine, chassis, bevel=0.008)
    # Exhaust pipe + muffler on right side
    add_cyl("ExhaustHeader", 0.022, 0.45, 10, (0.13, 0.02, 0.30), (math.radians(68), 0, 0), mat_chrome, chassis)
    add_cyl("MufflerBody", 0.052, 0.62, 14, (0.16, -0.45, 0.28), (math.radians(84), 0, 0), mat_frame, chassis)
    add_cyl("MufflerShield", 0.056, 0.42, 12, (0.17, -0.44, 0.28), (math.radians(84), 0, 0), mat_chrome, chassis)

    # Fuel tank (sculpted multi-block commuter silhouette) & shrouds
    add_box("FuelTankMain", (0.28, 0.46, 0.19), (0, 0.14, 0.78), (math.radians(-6), 0, 0), mat_paint, chassis, bevel=0.035)
    add_box("TankKneePad_L", (0.03, 0.22, 0.11), (-0.14, 0.10, 0.74), (0, 0, math.radians(8)), mat_rubber, chassis, bevel=0.006)
    add_box("TankKneePad_R", (0.03, 0.22, 0.11), (0.14, 0.10, 0.74), (0, 0, math.radians(-8)), mat_rubber, chassis, bevel=0.006)
    add_cyl("FuelCap", 0.042, 0.018, 14, (0, 0.20, 0.88), (0, 0, 0), mat_chrome, chassis)

    # Commuter seat & tail cowl
    add_box("RiderSeat", (0.25, 0.66, 0.10), (0, -0.34, 0.74), (math.radians(4), 0, 0), mat_seat, chassis, bevel=0.025)
    add_box("SidePanel_L", (0.04, 0.36, 0.16), (-0.13, -0.18, 0.63), (0, 0, 0), mat_paint, chassis, bevel=0.01)
    add_box("SidePanel_R", (0.04, 0.36, 0.16), (0.13, -0.18, 0.63), (0, 0, 0), mat_paint, chassis, bevel=0.01)
    add_box("TailCowl", (0.20, 0.28, 0.10), (0, -0.72, 0.78), (math.radians(12), 0, 0), mat_paint, chassis, bevel=0.015)
    add_box("RearMudguard", (0.15, 0.26, 0.04), (0, -0.84, 0.62), (math.radians(-42), 0, 0), mat_frame, chassis)
    add_box("TailBrakeGlow", (0.12, 0.04, 0.05), (0, -0.86, 0.78), (0, 0, 0), mat_tail, chassis)

    # Footpegs, Gear Shifter (Left), Rear Brake Pedal (Right), Side Stand (Left), Kick Starter (Right)
    add_cyl("Footpeg_L", 0.018, 0.12, 10, (-0.19, -0.05, 0.30), (0, math.pi / 2, 0), mat_rubber, chassis)
    add_cyl("Footpeg_R", 0.018, 0.12, 10, (0.19, -0.05, 0.30), (0, math.pi / 2, 0), mat_rubber, chassis)

    gear_pedal = make_empty("GearShifterPedal", (-0.16, 0.02, 0.29), (0, 0, 0), chassis)
    add_box("GearArm", (0.015, 0.12, 0.018), (0, 0.05, 0), (0, 0, 0), mat_chrome, gear_pedal)
    add_cyl("GearToe", 0.014, 0.05, 10, (-0.03, 0.11, 0), (0, math.pi / 2, 0), mat_rubber, gear_pedal)

    rear_brake = make_empty("RearBrakePedal", (0.16, 0.02, 0.29), (0, 0, 0), chassis)
    add_box("RearBrakeArm", (0.015, 0.13, 0.018), (0, 0.06, 0), (0, 0, 0), mat_chrome, rear_brake)
    add_box("RearBrakePad", (0.045, 0.035, 0.015), (0.02, 0.12, 0.008), (0, 0, 0), mat_chrome, rear_brake)

    side_stand = make_empty("SideStand", (-0.13, -0.14, 0.25), (0, 0, 0), chassis)
    add_cyl("SideStandLeg", 0.014, 0.28, 10, (0, -0.12, -0.04), (math.radians(72), 0, 0), mat_frame, side_stand)

    # Interactive Kick-Starter Assembly (Right side behind crank)
    kick_pivot = make_empty("KickStarterPivot", (0.15, -0.10, 0.34), (0, 0, 0), chassis)
    kick_arm = make_empty("KickStarterArm", (0, 0, 0), (0, 0, 0), kick_pivot)
    add_box("KickShaft", (0.02, 0.02, 0.22), (0.03, 0, 0.10), (math.radians(-10), 0, 0), mat_chrome, kick_arm)
    add_cyl("KickPedalRubber", 0.016, 0.075, 10, (0.065, 0.01, 0.20), (0, math.pi / 2, 0), mat_rubber, kick_arm)

    # Rear wheel
    rear_wheel_mount = make_empty("RearWheel", (0, -0.66, 0.29), (0, 0, 0), bike_root)
    build_wheel("RearWheelMesh", rear_wheel_mount, mat_rubber, mat_rim, mat_chrome)

    # Steering Head / Front Fork Assembly (24 degree rake at Y = +0.44, Z = 0.78)
    rake = math.radians(24)
    front_fork = make_empty("FrontFork", (0, 0.44, 0.78), (rake, 0, 0), bike_root)
    # Fork stanchions down toward front axle
    add_cyl("ForkTube_L", 0.022, 0.64, 12, (-0.10, 0.0, -0.26), (0, 0, 0), mat_chrome, front_fork)
    add_cyl("ForkTube_R", 0.022, 0.64, 12, (0.10, 0.0, -0.26), (0, 0, 0), mat_chrome, front_fork)
    add_box("TripleClampTop", (0.25, 0.09, 0.025), (0, 0, 0.06), (0, 0, 0), mat_frame, front_fork)
    add_box("FrontFender", (0.14, 0.32, 0.05), (0, 0.04, -0.28), (math.radians(-18), 0, 0), mat_paint, front_fork, bevel=0.01)

    # Headlight Cowl + Blinkers attached to fork
    add_box("HeadlightCowl", (0.23, 0.16, 0.20), (0, 0.11, -0.02), (math.radians(-20), 0, 0), mat_paint, front_fork, bevel=0.025)
    add_box("HeadlightGlow", (0.15, 0.03, 0.10), (0, 0.18, -0.02), (math.radians(-20), 0, 0), mat_headlight, front_fork)
    add_box("LeftBlinkerGlow", (0.05, 0.04, 0.035), (-0.15, 0.10, 0.02), (0, 0, 0), mat_blinker, front_fork)
    add_box("RightBlinkerGlow", (0.05, 0.04, 0.035), (0.15, 0.10, 0.02), (0, 0, 0), mat_blinker, front_fork)

    # Cockpit Instrument Cluster (mounted on fork so rider sees Speed, RPM, Gear, Neutral, Blinkers clearly)
    cluster = make_empty("InstrumentCluster", (0, 0.06, 0.12), (math.radians(-38), 0, 0), front_fork)
    add_box("ClusterHousing", (0.20, 0.04, 0.11), (0, 0, 0), (0, 0, 0), mat_frame, cluster, bevel=0.008)
    add_box("ClusterScreen", (0.17, 0.01, 0.085), (0, -0.02, 0), (0, 0, 0), mat_glass, cluster)

    # Handlebars & Controls (Total width ~0.74m)
    handlebar = make_empty("Handlebar", (0, 0.0, 0.11), (-rake, 0, 0), front_fork)
    add_cyl("BarCenter", 0.013, 0.26, 12, (0, 0, 0.02), (0, math.pi / 2, 0), mat_chrome, handlebar)
    add_cyl("BarLeft", 0.013, 0.26, 12, (-0.24, -0.04, 0.035), (0, math.radians(82), math.radians(-14)), mat_chrome, handlebar)
    add_cyl("BarRight", 0.013, 0.26, 12, (0.24, -0.04, 0.035), (0, math.radians(82), math.radians(14)), mat_chrome, handlebar)

    # Grips
    add_cyl("GripLeft", 0.019, 0.12, 12, (-0.31, -0.058, 0.044), (0, math.radians(82), math.radians(-14)), mat_rubber, handlebar)
    throttle = make_empty("ThrottleGrip", (0.31, -0.058, 0.044), (0, math.radians(82), math.radians(14)), handlebar)
    add_cyl("ThrottleRubber", 0.020, 0.12, 12, (0, 0, 0), (0, 0, 0), mat_rubber, throttle)

    # Switch Cubes (Left: Indicator/Horn/Pass, Right: KillSwitch/SelfStart)
    add_box("SwitchCube_L", (0.045, 0.05, 0.055), (-0.23, -0.04, 0.035), (0, 0, 0), mat_frame, handlebar, bevel=0.005)
    add_box("SwitchCube_R", (0.045, 0.05, 0.055), (0.23, -0.04, 0.035), (0, 0, 0), mat_frame, handlebar, bevel=0.005)

    # Articulated Clutch Lever (Left) & Front Brake Lever (Right)
    clutch_lever = make_empty("ClutchLever", (-0.23, -0.01, 0.04), (0, 0, 0), handlebar)
    add_box("ClutchBlade", (0.13, 0.014, 0.018), (-0.065, 0.03, 0), (0, 0, math.radians(14)), mat_chrome, clutch_lever, bevel=0.003)

    front_brake_lever = make_empty("FrontBrakeLever", (0.23, -0.01, 0.04), (0, 0, 0), handlebar)
    add_box("FrontBrakeBlade", (0.13, 0.014, 0.018), (0.065, 0.03, 0), (0, 0, math.radians(-14)), mat_chrome, front_brake_lever, bevel=0.003)

    # Side Mirrors (Left & Right housings + MirrorGlass planes for SubViewport textures)
    add_cyl("MirrorStem_L", 0.007, 0.15, 8, (-0.24, -0.02, 0.12), (0, math.radians(-22), 0), mat_frame, handlebar)
    add_box("MirrorHousing_L", (0.13, 0.035, 0.075), (-0.30, -0.01, 0.19), (0, 0, math.radians(12)), mat_frame, handlebar, bevel=0.008)
    add_box("LeftMirrorGlass", (0.115, 0.006, 0.062), (-0.30, -0.028, 0.19), (0, 0, math.radians(12)), mat_mirror, handlebar)

    add_cyl("MirrorStem_R", 0.007, 0.15, 8, (0.24, -0.02, 0.12), (0, math.radians(22), 0), mat_frame, handlebar)
    add_box("MirrorHousing_R", (0.13, 0.035, 0.075), (0.30, -0.01, 0.19), (0, 0, math.radians(-12)), mat_frame, handlebar, bevel=0.008)
    add_box("RightMirrorGlass", (0.115, 0.006, 0.062), (0.30, -0.028, 0.19), (0, 0, math.radians(-12)), mat_mirror, handlebar)

    # Front Wheel (at Y = +0.66, Z = 0.29 in world -> relative to FrontFork, offset down ~0.538)
    front_wheel_mount = make_empty("FrontWheel", (0, 0.0, -0.538), (-rake, 0, 0), front_fork)
    build_wheel("FrontWheelMesh", front_wheel_mount, mat_rubber, mat_rim, mat_chrome)

    export_glb(out_path)


if __name__ == "__main__":
    default_out = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "assets", "models", "commuter_bike.glb"))
    build_bike(default_out)
