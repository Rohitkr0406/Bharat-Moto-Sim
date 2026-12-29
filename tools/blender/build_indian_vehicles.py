import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from common_mat import reset_scene, make_mat, make_empty, add_box, add_cyl, export_glb


def out_file(name: str) -> str:
    return os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "assets", "models", "vehicles", name))


def make_common_vehicle_mats():
    return {
        "headlight": make_mat(
            "VehicleHeadlight",
            (1.0, 0.96, 0.85, 1.0),
            roughness=0.1,
            emission=(1.0, 0.95, 0.82, 1.0),
            emission_strength=2.2,
        ),
        "taillight": make_mat(
            "VehicleTailBrake",
            (0.88, 0.05, 0.05, 1.0),
            roughness=0.18,
            emission=(0.95, 0.05, 0.05, 1.0),
            emission_strength=1.6,
        ),
        "blinker": make_mat(
            "VehicleBlinker",
            (1.0, 0.55, 0.05, 1.0),
            roughness=0.2,
            emission=(1.0, 0.55, 0.05, 1.0),
            emission_strength=0.45,
        ),
        "rim": make_mat("VehicleRim", (0.68, 0.70, 0.74, 1.0), metallic=0.8, roughness=0.28),
        "chrome": make_mat("VehicleChrome", (0.85, 0.87, 0.90, 1.0), metallic=0.92, roughness=0.16),
        "trim": make_mat("VehicleBlackTrim", (0.06, 0.06, 0.07, 1.0), roughness=0.65),
        "plate": make_mat("VehiclePlate", (0.94, 0.94, 0.92, 1.0), roughness=0.4),
        "plate_yellow": make_mat("VehiclePlateYellow", (0.96, 0.76, 0.08, 1.0), roughness=0.4),
    }


def add_wheel_with_hub(name: str, radius: float, width: float, segments: int, location, mat_tire, mat_rim, parent):
    add_cyl(name, radius, width, segments, location, (0, math.pi / 2, 0), mat_tire, parent)
    add_cyl(f"{name}_Hub", radius * 0.58, width + 0.014, max(8, segments - 4), location, (0, math.pi / 2, 0), mat_rim, parent)


def add_light_pair(prefix: str, x_offset: float, y: float, z: float, size, housing_mat, lens_mat, parent, rot_x=0.0):
    w, d, h = size
    for side, sx in (("L", -x_offset), ("R", x_offset)):
        add_box(f"{prefix}Housing_{side}", (w + 0.02, d, h + 0.02), (sx, y, z), (rot_x, 0, 0), housing_mat, parent)
        lens_y = y + (d * 0.35 if y >= 0 else -d * 0.35)
        add_box(f"{prefix}Lens_{side}", (w, d * 0.6, h), (sx, lens_y, z), (rot_x, 0, 0), lens_mat, parent)


def add_striped_bumper(prefix: str, width: float, depth: float, height: float, location, num_stripes: int, mat_a, mat_b, parent):
    x0, y0, z0 = location
    seg_w = width / num_stripes
    start_x = x0 - width * 0.5 + seg_w * 0.5
    for i in range(num_stripes):
        mat = mat_a if i % 2 == 0 else mat_b
        add_box(f"{prefix}_Seg{i}", (seg_w, depth, height), (start_x + i * seg_w, y0, z0), (0, 0, 0), mat, parent)


def add_mirrors(prefix: str, x_offset: float, y: float, z: float, stem_len: float, housing_size, mat_stem, mat_housing, parent):
    for side, sign in (("L", -1.0), ("R", 1.0)):
        add_cyl(
            f"{prefix}MirrorStem_{side}",
            0.009,
            stem_len,
            8,
            (sign * x_offset, y, z),
            (0, sign * math.radians(28), 0),
            mat_stem,
            parent,
        )
        add_box(
            f"{prefix}Mirror_{side}",
            housing_size,
            (sign * (x_offset + stem_len * 0.35), y, z + stem_len * 0.45),
            (0, 0, 0),
            mat_housing,
            parent,
        )


def build_auto_rickshaw():
    reset_scene()
    m_yellow = make_mat("AutoYellow", (0.95, 0.72, 0.05, 1.0), metallic=0.2, roughness=0.35)
    m_green = make_mat("AutoGreen", (0.06, 0.42, 0.16, 1.0), metallic=0.2, roughness=0.4)
    m_roof = make_mat("AutoCanvas", (0.12, 0.12, 0.13, 1.0), roughness=0.85)
    m_tire = make_mat("AutoTire", (0.05, 0.05, 0.05, 1.0), roughness=0.85)
    m_glass = make_mat("AutoGlass", (0.20, 0.35, 0.42, 1.0), metallic=0.1, roughness=0.1)
    cm = make_common_vehicle_mats()

    root = make_empty("AutoRickshaw")
    # Body ~2.6m long, 1.3m wide, 1.7m tall
    add_box("LowerBody", (1.28, 2.10, 0.55), (0, -0.10, 0.52), (0, 0, 0), m_green, root, bevel=0.03)
    add_box("FrontCowl", (0.85, 0.55, 0.65), (0, 1.02, 0.58), (math.radians(-12), 0, 0), m_yellow, root, bevel=0.04)
    add_box("Windshield", (0.82, 0.04, 0.50), (0, 0.92, 1.12), (math.radians(-18), 0, 0), m_glass, root)
    add_box("CanopyTop", (1.30, 2.15, 0.12), (0, -0.05, 1.66), (0, 0, 0), m_roof, root, bevel=0.03)
    add_box("BackPanel", (1.26, 0.10, 0.95), (0, -1.10, 1.15), (0, 0, 0), m_yellow, root)
    add_box("FrontFender", (0.22, 0.36, 0.08), (0, 1.05, 0.43), (math.radians(-10), 0, 0), m_yellow, root)
    add_box("DriverSeat", (0.42, 0.32, 0.12), (0, 0.50, 0.62), (0, 0, 0), cm["trim"], root)
    add_box("RearSeat", (1.06, 0.40, 0.14), (0, -0.78, 0.64), (0, 0, 0), cm["trim"], root)
    add_cyl("HandleBar", 0.016, 0.58, 8, (0, 0.80, 0.92), (0, math.pi / 2, 0), cm["chrome"], root)

    for sx in (-0.61, 0.61):
        add_cyl(f"Pillar_{sx}", 0.025, 0.95, 8, (sx, 0.65, 1.20), (0, 0, 0), m_yellow, root)
        add_cyl(f"RearPillar_{sx}", 0.025, 0.95, 8, (sx, -1.05, 1.20), (0, 0, 0), m_yellow, root)

    # Classic Indian central round headlight + front amber blinkers + mirrors
    add_cyl("HeadlightHousing", 0.095, 0.08, 12, (0, 1.29, 0.68), (math.pi / 2, 0, 0), cm["trim"], root)
    add_cyl("HeadlightLens", 0.078, 0.04, 12, (0, 1.32, 0.68), (math.pi / 2, 0, 0), cm["headlight"], root)
    add_light_pair("FrontBlinker", 0.32, 1.23, 0.72, (0.07, 0.04, 0.05), cm["trim"], cm["blinker"], root)
    add_mirrors("Auto", 0.44, 0.86, 1.06, 0.14, (0.09, 0.03, 0.06), cm["trim"], cm["trim"], root)

    # Rear brake/tail lights, blinkers & yellow commercial number plate
    add_light_pair("TailLight", 0.48, -1.16, 0.62, (0.14, 0.05, 0.07), cm["trim"], cm["taillight"], root)
    add_light_pair("RearBlinker", 0.56, -1.16, 0.53, (0.08, 0.04, 0.05), cm["trim"], cm["blinker"], root)
    add_box("RearPlate", (0.26, 0.02, 0.11), (0, -1.16, 0.56), (0, 0, 0), cm["plate_yellow"], root)

    # Yellow-black striped bumpers (front & rear)
    add_striped_bumper("FrontStripedBumper", 0.90, 0.08, 0.09, (0, 1.28, 0.30), 7, m_yellow, cm["trim"], root)
    add_striped_bumper("RearStripedBumper", 1.26, 0.08, 0.10, (0, -1.21, 0.30), 9, m_yellow, cm["trim"], root)
    add_box("RearBumperMount_L", (0.05, 0.12, 0.05), (-0.45, -1.15, 0.30), (0, 0, 0), cm["trim"], root)
    add_box("RearBumperMount_R", (0.05, 0.12, 0.05), (0.45, -1.15, 0.30), (0, 0, 0), cm["trim"], root)

    # 3 small wheels (front center, rear left/right)
    add_wheel_with_hub("Wheel_F", 0.21, 0.12, 14, (0, 1.05, 0.21), m_tire, cm["rim"], root)
    add_wheel_with_hub("Wheel_RL", 0.21, 0.14, 14, (-0.58, -0.82, 0.21), m_tire, cm["rim"], root)
    add_wheel_with_hub("Wheel_RR", 0.21, 0.14, 14, (0.58, -0.82, 0.21), m_tire, cm["rim"], root)
    export_glb(out_file("auto_rickshaw.glb"))


def build_e_rickshaw():
    reset_scene()
    m_blue = make_mat("ERickBlue", (0.08, 0.36, 0.78, 1.0), metallic=0.25, roughness=0.35)
    m_white = make_mat("ERickWhite", (0.88, 0.90, 0.92, 1.0), roughness=0.5)
    m_metal = make_mat("ERickSteel", (0.4, 0.42, 0.45, 1.0), metallic=0.7, roughness=0.35)
    m_battery = make_mat("ERickBattery", (0.14, 0.16, 0.20, 1.0), metallic=0.15, roughness=0.55)
    m_batt_accent = make_mat("ERickBattAccent", (0.10, 0.65, 0.28, 1.0), roughness=0.4)
    m_tire = make_mat("ERickTire", (0.05, 0.05, 0.05, 1.0), roughness=0.85)
    m_glass = make_mat("ERickGlass", (0.20, 0.36, 0.44, 1.0), metallic=0.1, roughness=0.1)
    cm = make_common_vehicle_mats()

    root = make_empty("ERickshaw")
    # Narrower ~1.05m wide, 2.5m long (classic Patna gali e-rickshaw!)
    add_box("ChassisDeck", (1.02, 1.75, 0.22), (0, -0.15, 0.38), (0, 0, 0), m_blue, root, bevel=0.02)
    add_box("DriverBench", (0.65, 0.40, 0.18), (0, 0.40, 0.56), (0, 0, 0), m_white, root)
    add_box("PassengerBench_L", (0.34, 1.02, 0.20), (-0.33, -0.45, 0.57), (0, 0, 0), m_white, root)
    add_box("PassengerBench_R", (0.34, 1.02, 0.20), (0.33, -0.45, 0.57), (0, 0, 0), m_white, root)
    add_box("FrontApron", (0.72, 0.38, 0.72), (0, 0.88, 0.65), (math.radians(-10), 0, 0), m_blue, root, bevel=0.03)
    add_box("Windshield", (0.72, 0.03, 0.56), (0, 0.76, 1.28), (math.radians(-12), 0, 0), m_glass, root)
    add_box("RoofCanopy", (1.05, 1.95, 0.06), (0, -0.08, 1.72), (0, 0, 0), m_white, root, bevel=0.015)
    add_box("RoofFrontVisor", (0.98, 0.18, 0.08), (0, 0.86, 1.69), (math.radians(14), 0, 0), m_blue, root)
    add_box("FrontFender", (0.18, 0.32, 0.06), (0, 0.98, 0.44), (math.radians(-10), 0, 0), m_blue, root)
    add_cyl("HandleBar", 0.015, 0.56, 8, (0, 0.70, 0.95), (0, math.pi / 2, 0), m_metal, root)

    for sx in (-0.48, 0.48):
        for sy in (0.65, -0.95):
            add_cyl(f"Pole_{sx}_{sy}", 0.018, 1.25, 8, (sx, sy, 1.12), (0, 0, 0), m_metal, root)

    # Under-seat / central Battery Box (4-battery bank housing with charge badge)
    add_box("BatteryBox", (0.56, 0.72, 0.24), (0, -0.45, 0.31), (0, 0, 0), m_battery, root)
    add_box("BatteryBoxFrame", (0.60, 0.76, 0.05), (0, -0.45, 0.21), (0, 0, 0), cm["trim"], root)
    add_box("BatteryChargeStripe_L", (0.02, 0.44, 0.06), (-0.29, -0.45, 0.34), (0, 0, 0), m_batt_accent, root)
    add_box("BatteryChargeStripe_R", (0.02, 0.44, 0.06), (0.29, -0.45, 0.34), (0, 0, 0), m_batt_accent, root)

    # Passenger Grab Rails (side waist rails, overhead ceiling grab rails, rear entry upright handles)
    for side, sx in (("L", -0.48), ("R", 0.48)):
        add_cyl(f"PassengerGrabRail_{side}", 0.014, 1.02, 8, (sx, -0.44, 0.88), (math.pi / 2, 0, 0), cm["chrome"], root)
        add_cyl(f"OverheadGrabRail_{side}", 0.012, 1.10, 8, (sx * 0.65, -0.42, 1.63), (math.pi / 2, 0, 0), cm["chrome"], root)
        add_cyl(f"EntryGrabHandle_{side}", 0.013, 0.45, 8, (sx * 0.85, -1.03, 0.90), (0, 0, 0), cm["chrome"], root)
    add_cyl("RearBackrestRail", 0.014, 0.96, 8, (0, -0.96, 0.82), (0, math.pi / 2, 0), cm["chrome"], root)

    # Headlight, front blinkers & mirrors
    add_box("HeadlightHousing", (0.19, 0.06, 0.11), (0, 1.06, 0.74), (math.radians(-10), 0, 0), cm["trim"], root)
    add_box("HeadlightLens", (0.16, 0.03, 0.085), (0, 1.09, 0.74), (math.radians(-10), 0, 0), cm["headlight"], root)
    add_light_pair("FrontBlinker", 0.25, 1.05, 0.76, (0.06, 0.04, 0.05), cm["trim"], cm["blinker"], root)
    add_mirrors("ERick", 0.38, 0.72, 1.08, 0.13, (0.08, 0.03, 0.055), m_metal, cm["trim"], root)

    # Rear brake/tail lights, blinkers, rear bumper & plate
    add_light_pair("TailLight", 0.38, -1.03, 0.48, (0.12, 0.05, 0.07), cm["trim"], cm["taillight"], root)
    add_light_pair("RearBlinker", 0.46, -1.03, 0.40, (0.07, 0.04, 0.05), cm["trim"], cm["blinker"], root)
    add_box("RearBumper", (0.98, 0.06, 0.07), (0, -1.06, 0.27), (0, 0, 0), cm["trim"], root)
    add_box("RearPlate", (0.22, 0.02, 0.10), (0, -1.04, 0.44), (0, 0, 0), cm["plate"], root)

    add_wheel_with_hub("Wheel_F", 0.22, 0.10, 14, (0, 0.98, 0.22), m_tire, cm["rim"], root)
    add_wheel_with_hub("Wheel_RL", 0.22, 0.12, 14, (-0.48, -0.78, 0.22), m_tire, cm["rim"], root)
    add_wheel_with_hub("Wheel_RR", 0.22, 0.12, 14, (0.48, -0.78, 0.22), m_tire, cm["rim"], root)
    export_glb(out_file("e_rickshaw.glb"))


def build_indian_car():
    reset_scene()
    m_body = make_mat("CarSilver", (0.72, 0.74, 0.78, 1.0), metallic=0.55, roughness=0.28)
    m_glass = make_mat("CarGlass", (0.10, 0.15, 0.22, 1.0), metallic=0.2, roughness=0.08)
    m_tire = make_mat("CarTire", (0.04, 0.04, 0.04, 1.0), roughness=0.85)
    m_trim = make_mat("CarTrim", (0.08, 0.08, 0.09, 1.0), roughness=0.6)
    cm = make_common_vehicle_mats()

    root = make_empty("IndianCar")
    add_box("LowerHull", (1.68, 3.80, 0.65), (0, 0, 0.56), (0, 0, 0), m_body, root, bevel=0.06)
    add_box("Cabin", (1.46, 2.05, 0.58), (0, -0.25, 1.14), (0, 0, 0), m_glass, root, bevel=0.05)
    add_box("Roof", (1.42, 1.65, 0.08), (0, -0.32, 1.44), (0, 0, 0), m_body, root, bevel=0.02)
    add_box("Bumper_F", (1.70, 0.18, 0.25), (0, 1.88, 0.36), (0, 0, 0), m_trim, root, bevel=0.02)
    add_box("Bumper_R", (1.70, 0.18, 0.25), (0, -1.88, 0.38), (0, 0, 0), m_trim, root, bevel=0.02)

    # Front grille, headlights, front blinkers & plate
    add_box("FrontGrille", (0.74, 0.06, 0.19), (0, 1.91, 0.62), (0, 0, 0), m_trim, root)
    add_box("GrilleChromeBar", (0.70, 0.02, 0.03), (0, 1.94, 0.65), (0, 0, 0), cm["chrome"], root)
    add_light_pair("Headlight", 0.58, 1.89, 0.66, (0.26, 0.06, 0.13), m_trim, cm["headlight"], root)
    add_light_pair("FrontBlinker", 0.74, 1.88, 0.66, (0.07, 0.05, 0.11), m_trim, cm["blinker"], root)
    add_box("Plate_F", (0.34, 0.02, 0.09), (0, 1.98, 0.37), (0, 0, 0), cm["plate"], root)

    # Rear brake/tail lights, high-mount stop lamp & plate
    add_light_pair("TailLight", 0.60, -1.89, 0.70, (0.28, 0.06, 0.14), m_trim, cm["taillight"], root)
    add_light_pair("RearBlinker", 0.75, -1.89, 0.70, (0.07, 0.05, 0.12), m_trim, cm["blinker"], root)
    add_box("HighMountStopLight", (0.32, 0.04, 0.04), (0, -1.27, 1.38), (0, 0, 0), cm["taillight"], root)
    add_box("Plate_R", (0.34, 0.02, 0.09), (0, -1.98, 0.39), (0, 0, 0), cm["plate"], root)

    # Articulated front doors for sudden door-opening hazard! (Keep exact pivot names & positions)
    door_l = make_empty("LeftFrontDoor", (-0.84, 0.55, 0.65), (0, 0, 0), root)
    add_box("DoorMesh_L", (0.06, 0.95, 0.58), (0, -0.45, 0), (0, 0, 0), m_body, door_l, bevel=0.01)
    add_box("DoorHandle_L", (0.03, 0.14, 0.035), (-0.04, -0.78, 0.10), (0, 0, 0), m_trim, door_l)
    add_box("SideMirror_L", (0.14, 0.07, 0.09), (-0.09, -0.05, 0.28), (0, 0, 0), m_body, door_l)

    door_r = make_empty("RightFrontDoor", (0.84, 0.55, 0.65), (0, 0, 0), root)
    add_box("DoorMesh_R", (0.06, 0.95, 0.58), (0, -0.45, 0), (0, 0, 0), m_body, door_r, bevel=0.01)
    add_box("DoorHandle_R", (0.03, 0.14, 0.035), (0.04, -0.78, 0.10), (0, 0, 0), m_trim, door_r)
    add_box("SideMirror_R", (0.14, 0.07, 0.09), (0.09, -0.05, 0.28), (0, 0, 0), m_body, door_r)

    for wx in (-0.78, 0.78):
        for wy in (1.22, -1.22):
            add_wheel_with_hub(f"Wheel_{wx}_{wy}", 0.31, 0.20, 16, (wx, wy, 0.31), m_tire, cm["rim"], root)
    export_glb(out_file("indian_car.glb"))


def build_indian_truck():
    reset_scene()
    m_cab = make_mat("TruckSaffron", (0.88, 0.42, 0.06, 1.0), metallic=0.25, roughness=0.4)
    m_bed = make_mat("TruckBrown", (0.42, 0.24, 0.10, 1.0), roughness=0.7)
    m_stripe = make_mat("TruckGreen", (0.10, 0.55, 0.22, 1.0), roughness=0.5)
    m_yellow = make_mat("TruckYellow", (0.96, 0.76, 0.06, 1.0), roughness=0.45)
    m_red = make_mat("TruckRed", (0.82, 0.10, 0.08, 1.0), roughness=0.45)
    m_glass = make_mat("TruckGlass", (0.12, 0.18, 0.24, 1.0), roughness=0.1)
    m_tire = make_mat("TruckTire", (0.04, 0.04, 0.04, 1.0), roughness=0.88)
    cm = make_common_vehicle_mats()

    root = make_empty("IndianTruck")
    add_box("CabBody", (2.25, 2.05, 1.85), (0, 2.35, 1.45), (0, 0, 0), m_cab, root, bevel=0.05)
    add_box("CabGlass", (2.05, 0.08, 0.65), (0, 3.38, 1.85), (0, 0, 0), m_glass, root)
    add_box("CargoBox", (2.35, 5.20, 2.25), (0, -1.40, 1.85), (0, 0, 0), m_bed, root, bevel=0.03)

    # Cab front details: grille, steel bumper, dual headlights, blinkers, roof crown & mirrors
    add_box("CabGrille", (1.35, 0.06, 0.48), (0, 3.39, 1.15), (0, 0, 0), cm["trim"], root)
    add_box("CabGrilleBar", (1.30, 0.02, 0.05), (0, 3.42, 1.15), (0, 0, 0), cm["chrome"], root)
    add_box("FrontBumper", (2.28, 0.18, 0.24), (0, 3.40, 0.62), (0, 0, 0), cm["trim"], root)
    add_light_pair("Headlight", 0.86, 3.38, 0.88, (0.28, 0.06, 0.16), cm["trim"], cm["headlight"], root)
    add_light_pair("FrontBlinker", 1.04, 3.37, 0.88, (0.08, 0.05, 0.14), cm["trim"], cm["blinker"], root)
    add_box("CabRoofVisor", (2.10, 0.42, 0.24), (0, 3.16, 2.48), (0, 0, 0), m_stripe, root)
    add_box("CabRoofAccent", (1.50, 0.04, 0.14), (0, 3.38, 2.48), (0, 0, 0), m_yellow, root)
    for mx in (-0.80, 0.0, 0.80):
        add_box(f"CabMarker_{mx}", (0.08, 0.06, 0.05), (mx, 3.34, 2.61), (0, 0, 0), cm["blinker"], root)
    add_mirrors("Truck", 1.16, 3.12, 1.72, 0.24, (0.10, 0.06, 0.24), cm["trim"], cm["trim"], root)

    # Side chassis fuel tank & underrun guards
    add_cyl("FuelTank", 0.24, 0.95, 10, (-0.98, 0.55, 0.62), (math.pi / 2, 0, 0), cm["trim"], root)
    add_box("SideGuard_L", (0.06, 1.80, 0.12), (-1.12, -1.65, 0.58), (0, 0, 0), cm["trim"], root)
    add_box("SideGuard_R", (0.06, 1.80, 0.12), (1.12, -1.65, 0.58), (0, 0, 0), cm["trim"], root)

    # Rear 'HORN OK PLEASE' decorated signboard, striped rear bumper, brake/tail lights & mudflaps
    add_box("RearSignStrip", (2.22, 0.06, 0.44), (0, -4.02, 1.18), (0, 0, 0), m_stripe, root)
    add_box("HornOkYellowBoard", (2.06, 0.03, 0.34), (0, -4.05, 1.18), (0, 0, 0), m_yellow, root)
    # "HORN" left plaque, center "OK" medallion, "PLEASE" right plaque
    add_box("HornPlaque", (0.58, 0.02, 0.18), (-0.64, -4.07, 1.18), (0, 0, 0), m_red, root)
    add_box("OkMedallion", (0.34, 0.025, 0.24), (0.0, -4.07, 1.18), (0, 0, 0), cm["plate"], root)
    add_box("OkRedBorder", (0.40, 0.02, 0.28), (0.0, -4.065, 1.18), (0, 0, 0), m_red, root)
    add_box("PleasePlaque", (0.58, 0.02, 0.18), (0.64, -4.07, 1.18), (0, 0, 0), m_stripe, root)
    add_box("HornOkTopArch", (1.20, 0.03, 0.12), (0, -4.04, 1.50), (0, 0, 0), m_cab, root)

    # Rear brake/tail lights & blinkers
    add_light_pair("TailLight", 0.86, -4.04, 0.74, (0.28, 0.06, 0.12), cm["trim"], cm["taillight"], root)
    add_light_pair("RearBlinker", 1.05, -4.04, 0.74, (0.09, 0.05, 0.12), cm["trim"], cm["blinker"], root)
    add_box("RearPlate", (0.36, 0.02, 0.12), (0, -4.04, 0.74), (0, 0, 0), cm["plate_yellow"], root)

    # Striped hazard rear bumper & mudflaps behind rear tires
    add_striped_bumper("RearStripedBumper", 2.24, 0.12, 0.16, (0, -4.08, 0.48), 9, m_yellow, cm["trim"], root)
    for side, sx in (("L", -1.02), ("R", 1.02)):
        add_box(f"Mudflap_{side}", (0.34, 0.04, 0.42), (sx, -3.14, 0.30), (math.radians(8), 0, 0), cm["trim"], root)
        add_box(f"MudflapReflector_{side}", (0.26, 0.02, 0.06), (sx, -3.165, 0.20), (math.radians(8), 0, 0), cm["taillight"], root)

    for wx in (-1.02, 1.02):
        for wy in (2.50, -0.80, -2.50):
            add_wheel_with_hub(f"Wheel_{wx}_{wy}", 0.48, 0.28, 16, (wx, wy, 0.48), m_tire, cm["rim"], root)
    export_glb(out_file("indian_truck.glb"))


def build_indian_bus():
    reset_scene()
    m_red = make_mat("BusRed", (0.78, 0.12, 0.12, 1.0), metallic=0.2, roughness=0.38)
    m_cream = make_mat("BusCream", (0.90, 0.86, 0.72, 1.0), roughness=0.45)
    m_glass = make_mat("BusGlass", (0.10, 0.14, 0.18, 1.0), roughness=0.1)
    m_tire = make_mat("BusTire", (0.04, 0.04, 0.04, 1.0), roughness=0.88)
    m_dest_glow = make_mat(
        "BusDestinationLED",
        (1.0, 0.72, 0.18, 1.0),
        roughness=0.15,
        emission=(1.0, 0.68, 0.12, 1.0),
        emission_strength=1.5,
    )
    cm = make_common_vehicle_mats()

    root = make_empty("IndianBus")
    add_box("BusLower", (2.40, 8.80, 1.15), (0, 0, 1.05), (0, 0, 0), m_red, root, bevel=0.05)
    add_box("BusWindows", (2.34, 8.40, 0.85), (0, 0, 2.02), (0, 0, 0), m_glass, root)
    add_box("BusRoof", (2.36, 8.60, 0.45), (0, 0, 2.66), (0, 0, 0), m_cream, root, bevel=0.08)

    # Window pillars along both sides + front windshield center divider
    for wy in (-3.2, -1.6, 0.0, 1.6, 3.2):
        add_box(f"SidePillar_L_{wy}", (0.04, 0.12, 0.86), (-1.18, wy, 2.02), (0, 0, 0), m_cream, root)
        add_box(f"SidePillar_R_{wy}", (0.04, 0.12, 0.86), (1.18, wy, 2.02), (0, 0, 0), m_cream, root)
    add_box("WindshieldCenterPillar", (0.07, 0.05, 0.86), (0, 4.21, 2.02), (0, 0, 0), m_cream, root)
    add_box("SideDoorPanel_L", (0.04, 0.92, 1.88), (-1.21, 3.25, 1.46), (0, 0, 0), m_cream, root)

    # Front destination header box (illuminated route display above windshield)
    add_box("DestinationHeaderHousing", (1.64, 0.18, 0.30), (0, 4.35, 2.58), (0, 0, 0), cm["trim"], root)
    add_box("DestinationHeaderGlow", (1.48, 0.04, 0.21), (0, 4.44, 2.58), (0, 0, 0), m_dest_glow, root)
    add_box("DestinationRouteBadge", (0.30, 0.02, 0.18), (-0.54, 4.46, 2.58), (0, 0, 0), m_red, root)
    add_box("DestinationTextBar_1", (0.96, 0.02, 0.05), (0.16, 4.46, 2.62), (0, 0, 0), cm["trim"], root)
    add_box("DestinationTextBar_2", (0.72, 0.02, 0.04), (0.04, 4.46, 2.53), (0, 0, 0), cm["trim"], root)

    # Front grille, bumper, headlights, blinkers & mirrors
    add_box("FrontBumper", (2.42, 0.16, 0.22), (0, 4.42, 0.54), (0, 0, 0), cm["trim"], root)
    add_box("FrontGrille", (1.16, 0.05, 0.34), (0, 4.41, 0.96), (0, 0, 0), cm["trim"], root)
    add_box("FrontGrilleBar", (1.10, 0.02, 0.04), (0, 4.44, 0.96), (0, 0, 0), cm["chrome"], root)
    add_light_pair("Headlight", 0.88, 4.40, 0.88, (0.28, 0.06, 0.15), cm["trim"], cm["headlight"], root)
    add_light_pair("FrontBlinker", 1.07, 4.39, 0.88, (0.08, 0.05, 0.13), cm["trim"], cm["blinker"], root)
    add_box("Plate_F", (0.38, 0.02, 0.11), (0, 4.50, 0.56), (0, 0, 0), cm["plate_yellow"], root)
    add_mirrors("Bus", 1.22, 4.18, 1.82, 0.26, (0.10, 0.06, 0.24), cm["trim"], cm["trim"], root)

    # Rear brake/tail lights, upper brake lamps, blinkers & bumper
    add_box("RearBumper", (2.42, 0.16, 0.22), (0, -4.42, 0.54), (0, 0, 0), cm["trim"], root)
    add_light_pair("TailLight", 0.92, -4.40, 0.92, (0.22, 0.06, 0.24), cm["trim"], cm["taillight"], root)
    add_light_pair("RearBlinker", 1.08, -4.40, 0.92, (0.08, 0.05, 0.20), cm["trim"], cm["blinker"], root)
    add_light_pair("UpperBrakeLight", 0.96, -4.32, 2.66, (0.18, 0.05, 0.09), cm["trim"], cm["taillight"], root)
    add_box("Plate_R", (0.38, 0.02, 0.11), (0, -4.50, 0.56), (0, 0, 0), cm["plate_yellow"], root)

    for wx in (-1.08, 1.08):
        for wy in (2.80, -2.50):
            add_wheel_with_hub(f"Wheel_{wx}_{wy}", 0.48, 0.28, 16, (wx, wy, 0.48), m_tire, cm["rim"], root)
    export_glb(out_file("indian_bus.glb"))


def build_parked_scooter():
    reset_scene()
    m_white = make_mat("ScooterWhite", (0.86, 0.86, 0.88, 1.0), metallic=0.3, roughness=0.3)
    m_seat = make_mat("ScooterSeat", (0.10, 0.09, 0.09, 1.0), roughness=0.7)
    m_tire = make_mat("ScooterTire", (0.05, 0.05, 0.05, 1.0), roughness=0.85)
    cm = make_common_vehicle_mats()

    root = make_empty("ParkedScooter")
    add_box("Floorboard", (0.36, 0.62, 0.14), (0, 0.10, 0.28), (0, 0, 0), m_white, root, bevel=0.02)
    add_box("RearBody", (0.40, 0.72, 0.40), (0, -0.35, 0.52), (0, 0, 0), m_white, root, bevel=0.05)
    add_box("Seat", (0.28, 0.62, 0.09), (0, -0.30, 0.76), (0, 0, 0), m_seat, root, bevel=0.02)
    add_box("FrontApron", (0.36, 0.22, 0.68), (0, 0.48, 0.62), (math.radians(-14), 0, 0), m_white, root, bevel=0.03)
    add_box("FrontFender", (0.15, 0.26, 0.06), (0, 0.56, 0.38), (math.radians(-12), 0, 0), m_white, root)
    add_box("RearMudguard", (0.14, 0.20, 0.05), (0, -0.74, 0.44), (math.radians(-35), 0, 0), cm["trim"], root)
    add_cyl("Bar", 0.025, 0.64, 10, (0, 0.42, 0.98), (0, math.pi / 2, 0), m_white, root)
    add_box("HandlebarCowl", (0.26, 0.14, 0.14), (0, 0.45, 0.99), (0, 0, 0), m_white, root)

    # Headlight on handlebar cowl + front apron blinkers + mirrors
    add_box("HeadlightBezel", (0.17, 0.05, 0.11), (0, 0.52, 0.99), (math.radians(-10), 0, 0), cm["trim"], root)
    add_box("HeadlightLens", (0.14, 0.03, 0.085), (0, 0.54, 0.99), (math.radians(-10), 0, 0), cm["headlight"], root)
    add_light_pair("FrontBlinker", 0.15, 0.56, 0.68, (0.05, 0.04, 0.06), cm["trim"], cm["blinker"], root)
    add_mirrors("Scooter", 0.22, 0.42, 1.06, 0.12, (0.08, 0.025, 0.055), cm["trim"], cm["trim"], root)

    # Rear brake/tail light, rear blinkers, pillion grab rail, exhaust & side stand
    add_box("TailLightHousing", (0.16, 0.05, 0.09), (0, -0.71, 0.60), (0, 0, 0), cm["trim"], root)
    add_box("TailLightLens", (0.13, 0.03, 0.07), (0, -0.73, 0.60), (0, 0, 0), cm["taillight"], root)
    add_light_pair("RearBlinker", 0.13, -0.71, 0.60, (0.045, 0.04, 0.06), cm["trim"], cm["blinker"], root)
    add_box("RearPlate", (0.15, 0.02, 0.08), (0, -0.76, 0.46), (0, 0, 0), cm["plate"], root)
    add_box("GrabRail_Rear", (0.24, 0.04, 0.03), (0, -0.68, 0.76), (0, 0, 0), cm["rim"], root)
    add_cyl("Muffler", 0.045, 0.44, 10, (0.17, -0.45, 0.25), (math.radians(82), 0, 0), cm["trim"], root)
    add_cyl("SideStand", 0.012, 0.24, 8, (-0.13, -0.10, 0.12), (0, math.radians(24), 0), cm["trim"], root)

    add_wheel_with_hub("Wheel_F", 0.20, 0.09, 12, (0, 0.55, 0.20), m_tire, cm["rim"], root)
    add_wheel_with_hub("Wheel_R", 0.20, 0.09, 12, (0, -0.58, 0.20), m_tire, cm["rim"], root)
    export_glb(out_file("parked_scooter.glb"))


# New fleet uses a single UV palette, including paint slots for runtime variants.
def build_fleet():
    import json
    import bpy
    from mathutils import Vector, Euler
    output = out_file("fleet")
    os.makedirs(output, exist_ok=True)
    with open(os.path.join(output, "catalog.json"), encoding="utf8") as src:
        catalog = json.load(src)
    colors = ["181b24","51586a","c8cbd0","294760","ffc754","bd3725","058370","f3ead0",
              "296fb1","593b30","d29b72","e9992f","f9f5cd","930f25","379693","956439"]
    image = bpy.data.images.new("Fleet", width=256, height=16)
    image.pixels = [component for y in range(16) for col in colors for x in range(16)
                    for component in (*[int(col[i:i+2],16)/255 for i in (0,2,4)],1)]
    image.filepath_raw = os.path.join(output, "palette.png")
    image.file_format = "PNG"
    image.save()

    for name, spec in catalog.items():
        w,h,length = spec["size"]
        kind = spec["kind"]
        for lod in range(3):
            verts, faces, paint = [], [], []
            def shape(x,y,z,dx,dy,dz,color,n=4,angle=0,wheel=False,taper=1):
                base = len(verts)
                for side in [-1,1]:
                    for j in range(n):
                        a = (j+0.5)*math.tau/n
                        r = (taper if side>0 else 1) / (math.sqrt(2) if n==4 else 2)
                        u,v = r*math.cos(a),r*math.sin(a)
                        point = Vector((side/2,u,v) if wheel else (u,v,side/2))
                        point = Vector((point.x*dx,point.y*dy,point.z*dz))
                        point.rotate(Euler((angle,0,0)))
                        verts.append(tuple(point+Vector((x,y,z))))
                faces.append(tuple(base+j for j in reversed(range(n))))
                faces.append(tuple(base+n+j for j in range(n)))
                for j in range(n):
                    k=(j+1)%n
                    faces.append((base+j,base+k,base+n+k,base+n+j))
                paint.extend([color]*(n+2))

            bike=kind in ("moto","scooter")
            three=kind in ("auto","cycle")
            radius=0.255 if bike or three else min(0.48,h*0.215)
            for front in [-1,1]:
                single=bike or (three and front==1)
                for sign in ([0] if single else [-1,1]):
                    x,y=sign*w*0.41,front*(length/2-radius-0.12)
                    wid=0.14 if single else w*0.155
                    shape(x,y,radius,wid,2*radius,2*radius,0,[16,8,5][lod],wheel=True)
                    if lod<2:
                        shape(x,y,radius,wid+0.012,radius*1.22,radius*1.22,2,[10,6][lod],wheel=True)
            if bike:
                lean=0.54 if name=="sport" else 0.10 if name=="cruiser" else 0.24
                shape(0,-0.18,0.52,0.42,1.03,0.37,5,taper=0.74)
                shape(0,-0.25,0.74,0.39,0.86,0.11,0)
                shape(0,0.49,0.59,0.27,0.14,0.78,2,angle=0.26)
                shape(0,0.41,0.91,0.4,0.26,0.19,12)
                if kind=="scooter":
                    shape(0,0.36,0.6,0.47,0.21,0.68,5,angle=0.22)
                    shape(0,0.18,0.32,0.44,0.66,0.10,0)
                else:
                    shape(0,0.16,0.74,0.44,0.52,0.34,5,n=8 if lod<2 else 4,taper=0.64)
                shape(0,0,1.05,0.44,0.31,0.61,8,angle=-lean,taper=1.13)
                shape(0,lean*0.57,1.48,0.34,0.36,0.34,0,n=8 if lod<2 else 4,taper=0.72)
                if lod<2:
                    shape(0,0.38,0.98,w,0.055,0.055,1)
                    shape(0,lean*0.57+0.151,1.48,0.3,0.08,0.13,3)
                    shape(0.22,-0.35,0.30,0.10,0.69,0.12,2)
                    shape(0,-0.68,0.65,0.25,0.055,0.10,13)
                    for side in [-1,1]:
                        shape(side*0.22,0.19,1.1,0.12,0.50,0.13,8,angle=-0.65)
                        shape(side*0.21,0.01,0.55,0.15,0.23,0.55,1,angle=0.25)
                    if name=="sport": shape(0,0.41,1.05,0.44,0.22,0.27,3,angle=0.52)
                    if name=="cruiser": shape(0,-0.6,0.89,0.36,0.1,0.33,0)
                    if name=="vintage": shape(0,-0.62,0.76,0.44,0.37,0.13,15)
                    if name=="city_scooter": shape(0,-0.61,0.91,0.42,0.32,0.29,1)
            elif name=="cycle_rickshaw":
                shape(0,-0.47,0.60,w,0.88,0.34,6)
                shape(0,-0.83,0.92,w,0.12,0.62,13)
                shape(0,-0.5,1.54,w,0.98,0.10,11)
                shape(0,0.31,0.38,0.12,1.22,0.12,1)
                shape(0,0.67,0.64,0.10,0.10,0.85,2,angle=0.15)
                shape(0,0.31,1.04,0.38,0.28,0.62,8,angle=-0.34)
                shape(0,0.44,1.48,0.27,0.25,0.31,10)
                for side in [-1,1]:
                    shape(side*0.43,-0.8,1.20,0.046,0.05,0.68,1)
                    shape(side*0.13,0.29,0.59,0.12,0.16,0.46,0,angle=0.35)
                    if lod<2:
                        shape(side*0.18,0.52,1.15,0.11,0.47,0.11,8,angle=-0.45)
            elif name=="e_rickshaw":
                shape(0,0,0.45,w,length,0.26,5)
                shape(0,0,1.69,w,length,0.10,7)
                shape(0,0.94,1.11,w,0.08,1.12,3,angle=0.12)
                shape(0,-1.04,0.91,w,0.15,0.84,5)
                for side in [-1,1]:
                    for y in [-1.06,0.34]:
                        shape(side*0.47,y,1.05,0.05,0.06,1.2,2)
                    if lod<2:
                        shape(side*0.38,-0.38,0.70,0.26,1.21,0.15,0)
                        shape(side*0.31,1.07,0.62,0.19,0.13,0.13,12)
            else:
                tall=three or kind in ("bus","truck")
                roof=length*(0.96 if tall else 0.54 if name=="sedan" else 0.72)
                shape(0,0,h*0.39,w,length,h*0.39,6 if three else 5,taper=0.96)
                shape(0,-length*0.06,h*0.745,w*0.94,roof,h*0.40,3,taper=0.93 if tall else 0.71)
                shape(0,-length*0.06,h*0.955,w*(0.98 if tall else 0.74),roof*(1 if tall else 0.78),h*0.09,4 if three else 5)
                if lod<2:
                    for side in [-1,1]:
                        shape(side*w*0.33,length*0.5,h*0.43,w*0.22,0.08,0.13,12)
                        shape(side*w*0.35,-length*0.5,h*0.43,w*0.18,0.08,0.15,13)
                        for i in range(6 if kind=="bus" else 1):
                            shape(side*w*0.42,-roof*0.39+i*roof/7 if kind=="bus" else -0.09,h*0.73,w*0.09,0.085,h*0.42,1)
                    shape(0,length/2,h*0.36,w*0.44,0.05,h*0.17,0)
                    shape(0,-length/2,h*0.31,0.42,0.05,0.15,4)
                    if kind=="truck": shape(0,-length*0.15,h*0.73,w,length*0.73,h*0.65,15)
                    if kind=="cycle": shape(0,0.49,1.33,0.37,0.24,0.66,8)
                    if lod==0:
                        for i in range(4):
                            shape(0,length/2+0.03,h*0.31+i*0.04,w*0.4,0.02,0.012,2)
            mesh=bpy.data.meshes.new(name)
            mesh.from_pydata(verts,[],faces)
            mesh.update()
            uv=mesh.uv_layers.new()
            for poly,col in zip(mesh.polygons,paint):
                for i in poly.loop_indices:
                    uv.data[i].uv=((col+0.5)/16,0.5)
            mesh.calc_loop_triangles()
            count=len(mesh.loop_triangles)
            assert count <= [5000,1200,200][lod], (name,lod,count)
            obj=bpy.data.objects.new(name,mesh)
            bpy.context.collection.objects.link(obj)
            bpy.ops.object.select_all(action="DESELECT")
            obj.select_set(True)
            bpy.context.view_layer.objects.active=obj
            path=os.path.join(output, f"{name}_{lod}.glb")
            bpy.ops.export_scene.gltf(filepath=path,use_selection=True,export_format="GLB",export_materials="NONE")
            print("FLEET", name,lod,count)
            bpy.data.objects.remove(obj,do_unlink=True)


if __name__ == "__main__":
    if "--fleet" in sys.argv:
        build_fleet()
    else:
        build_auto_rickshaw()
        build_e_rickshaw()
        build_indian_car()
        build_indian_truck()
        build_indian_bus()
        build_parked_scooter()
