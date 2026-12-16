import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from common_mat import reset_scene, make_mat, make_empty, add_box, add_cyl, export_glb


def out_file(name: str) -> str:
    return os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "assets", "models", "props", name))


def build_shopfront_gali():
    reset_scene()
    m_wall = make_mat("GaliWall", (0.76, 0.68, 0.56, 1.0), roughness=0.85)
    m_shutter = make_mat("ShopShutter", (0.28, 0.36, 0.46, 1.0), metallic=0.45, roughness=0.5)
    m_awning = make_mat("ShopAwning", (0.78, 0.20, 0.14, 1.0), roughness=0.7)
    m_sign = make_mat("ShopSign", (0.95, 0.80, 0.16, 1.0), roughness=0.4)

    root = make_empty("ShopfrontGali")
    add_box("BuildingBlock", (4.0, 6.0, 6.2), (0, 0, 3.1), (0, 0, 0), m_wall, root)
    add_box("Shutter", (0.12, 3.2, 2.4), (2.02, 0, 1.2), (0, 0, 0), m_shutter, root)
    add_box("Awning", (1.10, 3.6, 0.08), (2.52, 0, 2.55), (0, math.radians(16), 0), m_awning, root)
    add_box("SignBoard", (0.15, 3.4, 0.65), (2.08, 0, 3.05), (0, 0, 0), m_sign, root)
    export_glb(out_file("shopfront_gali.glb"))


def build_vegetable_thela():
    reset_scene()
    m_wood = make_mat("ThelaWood", (0.45, 0.28, 0.14, 1.0), roughness=0.85)
    m_veg1 = make_mat("VegGreen", (0.18, 0.56, 0.16, 1.0), roughness=0.7)
    m_veg2 = make_mat("VegRed", (0.82, 0.18, 0.12, 1.0), roughness=0.6)
    m_tire = make_mat("ThelaWheel", (0.08, 0.08, 0.08, 1.0), roughness=0.8)

    root = make_empty("VegetableThela")
    add_box("CartBed", (0.98, 1.75, 0.16), (0, 0, 0.78), (0, 0, 0), m_wood, root)
    add_box("VegPile1", (0.72, 0.65, 0.26), (0, 0.35, 0.96), (0, 0, 0), m_veg1, root, bevel=0.05)
    add_box("VegPile2", (0.72, 0.65, 0.24), (0, -0.35, 0.95), (0, 0, 0), m_veg2, root, bevel=0.05)
    for wx in (-0.45, 0.45):
        for wy in (0.65, -0.65):
            add_cyl(f"Wheel_{wx}_{wy}", 0.34, 0.06, 14, (wx, wy, 0.34), (0, math.pi / 2, 0), m_tire, root)
    export_glb(out_file("vegetable_thela.glb"))


def build_speed_breaker():
    reset_scene()
    m_yel = make_mat("BreakerYellow", (0.94, 0.74, 0.06, 1.0), roughness=0.65)
    m_blk = make_mat("BreakerBlack", (0.12, 0.12, 0.13, 1.0), roughness=0.75)
    root = make_empty("SpeedBreaker")
    for i in range(6):
        x = -1.5 + i * 0.60
        mat = m_yel if i % 2 == 0 else m_blk
        add_cyl(f"Seg_{i}", 0.11, 0.58, 10, (x, 0, 0.02), (0, math.pi / 2, 0), mat, root)
    export_glb(out_file("speed_breaker.glb"))


def build_highway_barricade():
    reset_scene()
    m_yellow = make_mat("BarricadeYellow", (0.95, 0.75, 0.05, 1.0), roughness=0.45)
    m_black = make_mat("BarricadeBlack", (0.10, 0.10, 0.12, 1.0), roughness=0.6)
    root = make_empty("HighwayBarricade")
    add_box("TopPanel", (1.60, 0.12, 0.45), (0, 0, 0.85), (0, 0, 0), m_yellow, root)
    add_box("Stripe", (1.40, 0.14, 0.14), (0, 0, 0.85), (0, 0, 0), m_black, root)
    add_box("Leg_L", (0.10, 0.55, 0.90), (-0.70, 0, 0.45), (0, 0, 0), m_black, root)
    add_box("Leg_R", (0.10, 0.55, 0.90), (0.70, 0, 0.45), (0, 0, 0), m_black, root)
    export_glb(out_file("highway_barricade.glb"))


def build_rto_cone():
    reset_scene()
    m_orange = make_mat("ConeOrange", (0.95, 0.35, 0.04, 1.0), roughness=0.4)
    m_white = make_mat("ConeWhite", (0.95, 0.95, 0.95, 1.0), roughness=0.4)
    root = make_empty("RTOCone")
    add_box("Base", (0.34, 0.34, 0.04), (0, 0, 0.02), (0, 0, 0), m_orange, root)
    add_cyl("Body", 0.11, 0.52, 12, (0, 0, 0.28), (0, 0, 0), m_orange, root)
    add_cyl("Band", 0.115, 0.11, 12, (0, 0, 0.34), (0, 0, 0), m_white, root)
    export_glb(out_file("rto_cone.glb"))


def build_rto_sensor_pole():
    reset_scene()
    m_pole = make_mat("PoleGrey", (0.55, 0.58, 0.62, 1.0), metallic=0.6, roughness=0.35)
    m_sensor = make_mat("SensorGreen", (0.10, 0.85, 0.25, 1.0), emission=(0.1, 0.9, 0.25, 1.0), emission_strength=1.2)
    root = make_empty("RTOSensorPole")
    add_cyl("Mast", 0.045, 2.40, 10, (0, 0, 1.20), (0, 0, 0), m_pole, root)
    add_box("Beacon", (0.16, 0.16, 0.16), (0, 0, 2.42), (0, 0, 0), m_sensor, root)
    export_glb(out_file("rto_sensor_pole.glb"))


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
    export_glb(out_file("traffic_signal.glb"))


def build_pedestrian():
    reset_scene()
    m_skin = make_mat("PedSkin", (0.68, 0.45, 0.30, 1.0), roughness=0.7)
    m_shirt = make_mat("PedShirt", (0.16, 0.44, 0.72, 1.0), roughness=0.75)
    m_pants = make_mat("PedPants", (0.14, 0.16, 0.22, 1.0), roughness=0.8)
    root = make_empty("Pedestrian")
    add_box("Leg_L", (0.14, 0.14, 0.78), (-0.11, 0, 0.39), (0, 0, 0), m_pants, root)
    add_box("Leg_R", (0.14, 0.14, 0.78), (0.11, 0, 0.39), (0, 0, 0), m_pants, root)
    add_box("Torso", (0.40, 0.22, 0.56), (0, 0, 1.06), (0, 0, 0), m_shirt, root, bevel=0.02)
    add_box("Arm_L", (0.11, 0.11, 0.52), (-0.27, 0, 1.05), (0, 0, 0), m_skin, root)
    add_box("Arm_R", (0.11, 0.11, 0.52), (0.27, 0, 1.05), (0, 0, 0), m_skin, root)
    add_cyl("Head", 0.12, 0.24, 12, (0, 0, 1.52), (0, 0, 0), m_skin, root)
    export_glb(out_file("pedestrian.glb"))


def build_stray_cow():
    reset_scene()
    m_cow = make_mat("CowWhite", (0.86, 0.84, 0.78, 1.0), roughness=0.8)
    m_horn = make_mat("CowHorn", (0.35, 0.28, 0.22, 1.0), roughness=0.6)
    root = make_empty("StrayCow")
    add_box("Body", (0.62, 1.55, 0.72), (0, 0, 0.92), (0, 0, 0), m_cow, root, bevel=0.06)
    add_box("Hump", (0.36, 0.42, 0.28), (0, 0.38, 1.32), (0, 0, 0), m_cow, root, bevel=0.04)
    add_box("NeckHead", (0.32, 0.55, 0.36), (0, 0.88, 1.08), (math.radians(24), 0, 0), m_cow, root, bevel=0.04)
    add_cyl("Horn_L", 0.03, 0.22, 8, (-0.14, 0.96, 1.32), (0, math.radians(-28), 0), m_horn, root)
    add_cyl("Horn_R", 0.03, 0.22, 8, (0.14, 0.96, 1.32), (0, math.radians(28), 0), m_horn, root)
    for lx in (-0.20, 0.20):
        for ly in (0.55, -0.55):
            add_cyl(f"Leg_{lx}_{ly}", 0.07, 0.65, 8, (lx, ly, 0.32), (0, 0, 0), m_cow, root)
    export_glb(out_file("stray_cow.glb"))


def build_stray_dog():
    reset_scene()
    m_dog = make_mat("DogBrown", (0.62, 0.42, 0.20, 1.0), roughness=0.82)
    root = make_empty("StrayDog")
    add_box("Body", (0.26, 0.68, 0.28), (0, 0, 0.38), (0, 0, 0), m_dog, root, bevel=0.03)
    add_box("Head", (0.18, 0.26, 0.18), (0, 0.42, 0.52), (0, 0, 0), m_dog, root, bevel=0.02)
    add_box("Tail", (0.05, 0.28, 0.05), (0, -0.44, 0.48), (math.radians(35), 0, 0), m_dog, root)
    for lx in (-0.09, 0.09):
        for ly in (0.24, -0.24):
            add_cyl(f"Leg_{lx}_{ly}", 0.035, 0.28, 8, (lx, ly, 0.14), (0, 0, 0), m_dog, root)
    export_glb(out_file("stray_dog.glb"))


if __name__ == "__main__":
    build_shopfront_gali()
    build_vegetable_thela()
    build_speed_breaker()
    build_highway_barricade()
    build_rto_cone()
    build_rto_sensor_pole()
    build_traffic_signal()
    build_pedestrian()
    build_stray_cow()
    build_stray_dog()
