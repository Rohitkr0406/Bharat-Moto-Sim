import os
import sys
import bpy

ROOT_MODELS = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "assets", "models"))

REQUIRED_BIKE_NODES = {
    "Chassis",
    "FrontFork",
    "Handlebar",
    "ClutchLever",
    "FrontBrakeLever",
    "ThrottleGrip",
    "LeftMirrorGlass",
    "RightMirrorGlass",
    "InstrumentCluster",
    "NeutralLED",
    "LeftTurnLED",
    "RightTurnLED",
    "HighBeamLED",
    "SideStandLED",
    "FrontWheel",
    "RearWheel",
    "RearBrakePedal",
    "GearShifterPedal",
    "SideStand",
    "KickStarterPivot",
    "KickStarterArm",
    "HeadlightGlow",
    "LeftBlinkerGlow",
    "RightBlinkerGlow",
    "TailBrakeGlow",
}

REQUIRED_CAR_NODES = {
    "LeftFrontDoor",
    "RightFrontDoor",
}


def inspect_glb(filepath: str, max_tris: int, required_nodes=None):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=filepath)
    objs = list(bpy.data.objects)
    names = {o.name for o in objs}
    tris = 0
    for o in objs:
        if o.type == "MESH" and o.data:
            for p in o.data.polygons:
                tris += max(0, len(p.vertices) - 2)
    print(f"[VERIFY] {os.path.relpath(filepath, ROOT_MODELS)}: {len(objs)} objects, {tris} tris (budget <= {max_tris})")
    if tris == 0 or tris > max_tris:
        raise AssertionError(f"Triangle budget violation for {filepath}: {tris} (max {max_tris})")
    if required_nodes:
        missing = sorted(required_nodes - names)
        if missing:
            raise AssertionError(f"Missing required articulated nodes in {filepath}: {missing}")
    if os.path.basename(filepath) == "commuter_bike.glb":
        for mirror_name in ("LeftMirrorGlass", "RightMirrorGlass"):
            m_obj = bpy.data.objects.get(mirror_name)
            if not m_obj or m_obj.type != "MESH" or not m_obj.data:
                raise AssertionError(f"Mirror mesh invalid: {mirror_name}")
            mirror_tris = sum(max(0, len(p.vertices) - 2) for p in m_obj.data.polygons)
            if mirror_tris != 2:
                raise AssertionError(f"{mirror_name} expected single quad (2 tris), got {mirror_tris} tris")
            if not m_obj.data.uv_layers.active:
                raise AssertionError(f"{mirror_name} missing UV layer")
            uvs = [d.uv for d in m_obj.data.uv_layers.active.data]
            us = [round(uv.x, 3) for uv in uvs]
            vs = [round(uv.y, 3) for uv in uvs]
            if min(us) > 0.01 or max(us) < 0.99 or min(vs) > 0.01 or max(vs) < 0.99:
                raise AssertionError(f"{mirror_name} UVs must span [0..1], got u={us}, v={vs}")


if __name__ == "__main__":
    inspect_glb(os.path.join(ROOT_MODELS, "commuter_bike.glb"), 15000, REQUIRED_BIKE_NODES)
    for v in ["auto_rickshaw.glb", "e_rickshaw.glb", "indian_car.glb", "indian_truck.glb", "indian_bus.glb", "parked_scooter.glb"]:
        req = REQUIRED_CAR_NODES if v == "indian_car.glb" else None
        inspect_glb(os.path.join(ROOT_MODELS, "vehicles", v), 3500, req)
    for p in [
        "shopfront_gali.glb",
        "vegetable_thela.glb",
        "speed_breaker.glb",
        "highway_barricade.glb",
        "rto_cone.glb",
        "rto_sensor_pole.glb",
        "traffic_signal.glb",
        "pedestrian.glb",
        "stray_cow.glb",
        "stray_dog.glb",
        "pothole_patch.glb",
        "highway_sign.glb",
        "rto_arch.glb",
    ]:
        inspect_glb(os.path.join(ROOT_MODELS, "props", p), 1500)
    print("[VERIFY] All GLB assets passed geometry & hierarchy verification.")
