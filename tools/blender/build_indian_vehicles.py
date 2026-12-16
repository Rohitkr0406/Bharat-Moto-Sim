import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from common_mat import reset_scene, make_mat, make_empty, add_box, add_cyl, export_glb


def out_file(name: str) -> str:
    return os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "assets", "models", "vehicles", name))


def build_auto_rickshaw():
    reset_scene()
    m_yellow = make_mat("AutoYellow", (0.95, 0.72, 0.05, 1.0), metallic=0.2, roughness=0.35)
    m_green = make_mat("AutoGreen", (0.06, 0.42, 0.16, 1.0), metallic=0.2, roughness=0.4)
    m_roof = make_mat("AutoCanvas", (0.12, 0.12, 0.13, 1.0), roughness=0.85)
    m_tire = make_mat("AutoTire", (0.05, 0.05, 0.05, 1.0), roughness=0.85)
    m_glass = make_mat("AutoGlass", (0.20, 0.35, 0.42, 1.0), metallic=0.1, roughness=0.1)

    root = make_empty("AutoRickshaw")
    # Body ~2.6m long, 1.3m wide, 1.7m tall
    add_box("LowerBody", (1.28, 2.10, 0.55), (0, -0.10, 0.52), (0, 0, 0), m_green, root, bevel=0.03)
    add_box("FrontCowl", (0.85, 0.55, 0.65), (0, 1.02, 0.58), (math.radians(-12), 0, 0), m_yellow, root, bevel=0.04)
    add_box("Windshield", (0.82, 0.04, 0.50), (0, 0.92, 1.12), (math.radians(-18), 0, 0), m_glass, root)
    add_box("CanopyTop", (1.30, 2.15, 0.12), (0, -0.05, 1.66), (0, 0, 0), m_roof, root, bevel=0.03)
    add_box("BackPanel", (1.26, 0.10, 0.95), (0, -1.10, 1.15), (0, 0, 0), m_yellow, root)
    for sx in (-0.61, 0.61):
        add_cyl(f"Pillar_{sx}", 0.025, 0.95, 8, (sx, 0.65, 1.20), (0, 0, 0), m_yellow, root)
        add_cyl(f"RearPillar_{sx}", 0.025, 0.95, 8, (sx, -1.05, 1.20), (0, 0, 0), m_yellow, root)
    # 3 small wheels (front center, rear left/right)
    add_cyl("Wheel_F", 0.21, 0.12, 14, (0, 1.05, 0.21), (0, math.pi / 2, 0), m_tire, root)
    add_cyl("Wheel_RL", 0.21, 0.14, 14, (-0.58, -0.82, 0.21), (0, math.pi / 2, 0), m_tire, root)
    add_cyl("Wheel_RR", 0.21, 0.14, 14, (0.58, -0.82, 0.21), (0, math.pi / 2, 0), m_tire, root)
    export_glb(out_file("auto_rickshaw.glb"))


def build_e_rickshaw():
    reset_scene()
    m_blue = make_mat("ERickBlue", (0.08, 0.36, 0.78, 1.0), metallic=0.25, roughness=0.35)
    m_white = make_mat("ERickWhite", (0.88, 0.90, 0.92, 1.0), roughness=0.5)
    m_metal = make_mat("ERickSteel", (0.4, 0.42, 0.45, 1.0), metallic=0.7, roughness=0.35)
    m_tire = make_mat("ERickTire", (0.05, 0.05, 0.05, 1.0), roughness=0.85)

    root = make_empty("ERickshaw")
    # Narrower ~1.05m wide, 2.5m long (classic Patna gali e-rickshaw!)
    add_box("ChassisDeck", (1.02, 1.75, 0.25), (0, -0.15, 0.38), (0, 0, 0), m_blue, root, bevel=0.02)
    add_box("DriverBench", (0.65, 0.40, 0.20), (0, 0.40, 0.56), (0, 0, 0), m_white, root)
    add_box("PassengerBench_L", (0.35, 1.05, 0.22), (-0.32, -0.45, 0.56), (0, 0, 0), m_white, root)
    add_box("PassengerBench_R", (0.35, 1.05, 0.22), (0.32, -0.45, 0.56), (0, 0, 0), m_white, root)
    add_box("FrontApron", (0.72, 0.38, 0.72), (0, 0.88, 0.65), (math.radians(-10), 0, 0), m_blue, root, bevel=0.03)
    add_box("RoofCanopy", (1.05, 1.95, 0.06), (0, -0.08, 1.72), (0, 0, 0), m_white, root, bevel=0.015)
    for sx in (-0.48, 0.48):
        for sy in (0.65, -0.95):
            add_cyl(f"Pole_{sx}_{sy}", 0.018, 1.25, 8, (sx, sy, 1.12), (0, 0, 0), m_metal, root)
    add_cyl("Wheel_F", 0.22, 0.10, 14, (0, 0.98, 0.22), (0, math.pi / 2, 0), m_tire, root)
    add_cyl("Wheel_RL", 0.22, 0.12, 14, (-0.48, -0.78, 0.22), (0, math.pi / 2, 0), m_tire, root)
    add_cyl("Wheel_RR", 0.22, 0.12, 14, (0.48, -0.78, 0.22), (0, math.pi / 2, 0), m_tire, root)
    export_glb(out_file("e_rickshaw.glb"))


def build_indian_car():
    reset_scene()
    m_body = make_mat("CarSilver", (0.72, 0.74, 0.78, 1.0), metallic=0.55, roughness=0.28)
    m_glass = make_mat("CarGlass", (0.10, 0.15, 0.22, 1.0), metallic=0.2, roughness=0.08)
    m_tire = make_mat("CarTire", (0.04, 0.04, 0.04, 1.0), roughness=0.85)
    m_trim = make_mat("CarTrim", (0.08, 0.08, 0.09, 1.0), roughness=0.6)

    root = make_empty("IndianCar")
    add_box("LowerHull", (1.68, 3.80, 0.65), (0, 0, 0.56), (0, 0, 0), m_body, root, bevel=0.06)
    add_box("Cabin", (1.46, 2.05, 0.58), (0, -0.25, 1.14), (0, 0, 0), m_glass, root, bevel=0.05)
    add_box("Roof", (1.42, 1.65, 0.08), (0, -0.32, 1.44), (0, 0, 0), m_body, root, bevel=0.02)
    add_box("Bumper_F", (1.70, 0.18, 0.25), (0, 1.88, 0.36), (0, 0, 0), m_trim, root, bevel=0.02)
    add_box("Bumper_R", (1.70, 0.18, 0.25), (0, -1.88, 0.38), (0, 0, 0), m_trim, root, bevel=0.02)

    # Articulated front doors for sudden door-opening hazard!
    door_l = make_empty("LeftFrontDoor", (-0.84, 0.55, 0.65), (0, 0, 0), root)
    add_box("DoorMesh_L", (0.06, 0.95, 0.58), (0, -0.45, 0), (0, 0, 0), m_body, door_l, bevel=0.01)
    door_r = make_empty("RightFrontDoor", (0.84, 0.55, 0.65), (0, 0, 0), root)
    add_box("DoorMesh_R", (0.06, 0.95, 0.58), (0, -0.45, 0), (0, 0, 0), m_body, door_r, bevel=0.01)

    for wx in (-0.78, 0.78):
        for wy in (1.22, -1.22):
            add_cyl(f"Wheel_{wx}_{wy}", 0.31, 0.20, 16, (wx, wy, 0.31), (0, math.pi / 2, 0), m_tire, root)
    export_glb(out_file("indian_car.glb"))


def build_indian_truck():
    reset_scene()
    m_cab = make_mat("TruckSaffron", (0.88, 0.42, 0.06, 1.0), metallic=0.25, roughness=0.4)
    m_bed = make_mat("TruckBrown", (0.42, 0.24, 0.10, 1.0), roughness=0.7)
    m_stripe = make_mat("TruckGreen", (0.10, 0.55, 0.22, 1.0), roughness=0.5)
    m_glass = make_mat("TruckGlass", (0.12, 0.18, 0.24, 1.0), roughness=0.1)
    m_tire = make_mat("TruckTire", (0.04, 0.04, 0.04, 1.0), roughness=0.88)

    root = make_empty("IndianTruck")
    add_box("CabBody", (2.25, 2.05, 1.85), (0, 2.35, 1.45), (0, 0, 0), m_cab, root, bevel=0.05)
    add_box("CabGlass", (2.05, 0.08, 0.65), (0, 3.38, 1.85), (0, 0, 0), m_glass, root)
    add_box("CargoBox", (2.35, 5.20, 2.25), (0, -1.40, 1.85), (0, 0, 0), m_bed, root, bevel=0.03)
    add_box("RearSignStrip", (2.20, 0.06, 0.38), (0, -4.02, 1.15), (0, 0, 0), m_stripe, root)
    for wx in (-1.02, 1.02):
        for wy in (2.50, -0.80, -2.50):
            add_cyl(f"Wheel_{wx}_{wy}", 0.48, 0.28, 16, (wx, wy, 0.48), (0, math.pi / 2, 0), m_tire, root)
    export_glb(out_file("indian_truck.glb"))


def build_indian_bus():
    reset_scene()
    m_red = make_mat("BusRed", (0.78, 0.12, 0.12, 1.0), metallic=0.2, roughness=0.38)
    m_cream = make_mat("BusCream", (0.90, 0.86, 0.72, 1.0), roughness=0.45)
    m_glass = make_mat("BusGlass", (0.10, 0.14, 0.18, 1.0), roughness=0.1)
    m_tire = make_mat("BusTire", (0.04, 0.04, 0.04, 1.0), roughness=0.88)

    root = make_empty("IndianBus")
    add_box("BusLower", (2.40, 8.80, 1.15), (0, 0, 1.05), (0, 0, 0), m_red, root, bevel=0.05)
    add_box("BusWindows", (2.34, 8.40, 0.85), (0, 0, 2.02), (0, 0, 0), m_glass, root)
    add_box("BusRoof", (2.36, 8.60, 0.45), (0, 0, 2.66), (0, 0, 0), m_cream, root, bevel=0.08)
    for wx in (-1.08, 1.08):
        for wy in (2.80, -2.50):
            add_cyl(f"Wheel_{wx}_{wy}", 0.48, 0.28, 16, (wx, wy, 0.48), (0, math.pi / 2, 0), m_tire, root)
    export_glb(out_file("indian_bus.glb"))


def build_parked_scooter():
    reset_scene()
    m_white = make_mat("ScooterWhite", (0.86, 0.86, 0.88, 1.0), metallic=0.3, roughness=0.3)
    m_seat = make_mat("ScooterSeat", (0.10, 0.09, 0.09, 1.0), roughness=0.7)
    m_tire = make_mat("ScooterTire", (0.05, 0.05, 0.05, 1.0), roughness=0.85)
    root = make_empty("ParkedScooter")
    add_box("Floorboard", (0.36, 0.62, 0.14), (0, 0.10, 0.28), (0, 0, 0), m_white, root, bevel=0.02)
    add_box("RearBody", (0.40, 0.72, 0.40), (0, -0.35, 0.52), (0, 0, 0), m_white, root, bevel=0.05)
    add_box("Seat", (0.28, 0.62, 0.09), (0, -0.30, 0.76), (0, 0, 0), m_seat, root, bevel=0.02)
    add_box("FrontApron", (0.36, 0.22, 0.68), (0, 0.48, 0.62), (math.radians(-14), 0, 0), m_white, root, bevel=0.03)
    add_cyl("Bar", 0.025, 0.64, 10, (0, 0.42, 0.98), (0, math.pi / 2, 0), m_white, root)
    add_cyl("Wheel_F", 0.20, 0.09, 12, (0, 0.55, 0.20), (0, math.pi / 2, 0), m_tire, root)
    add_cyl("Wheel_R", 0.20, 0.09, 12, (0, -0.58, 0.20), (0, math.pi / 2, 0), m_tire, root)
    export_glb(out_file("parked_scooter.glb"))


if __name__ == "__main__":
    build_auto_rickshaw()
    build_e_rickshaw()
    build_indian_car()
    build_indian_truck()
    build_indian_bus()
    build_parked_scooter()
