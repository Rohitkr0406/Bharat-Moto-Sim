//! Keep the original scene property names for existing Godot clients.
#![allow(non_snake_case)]
use godot::classes::{ClassDb, INode3D, Node3D, PackedScene, ResourceLoader};
use godot::prelude::*;

#[derive(GodotClass)]
#[class(base=Node3D,init)]
struct GarageShowroom {
    base: Base<Node3D>,
    #[var]
    _cam: Option<Gd<Node3D>>,
    #[var]
    _turntable_pivot: Option<Gd<Node3D>>,
    #[var]
    _bike_inst: Option<Gd<Node3D>>,
    environment: Option<Gd<Node>>,
    active: bool,
    time: f64,
    drag: f64,
    target: Shot,
    current: Shot,
}
#[derive(Clone, Copy)]
struct Shot {
    yaw: f64,
    pitch: f64,
    distance: f64,
    focus: Vector3,
}
impl Default for Shot {
    fn default() -> Self {
        Self {
            yaw: 2.52,
            pitch: -0.16,
            distance: 2.85,
            focus: v(0.24, 0.72, 0.17),
        }
    }
}
fn v(x: f32, y: f32, z: f32) -> Vector3 {
    Vector3::new(x, y, z)
}
fn rgb(r: f32, g: f32, b: f32) -> Color {
    Color::from_rgb(r, g, b)
}
fn material(color: Color, metal: f64, rough: f64) -> Gd<Resource> {
    resource(
        "StandardMaterial3D",
        &[
            ("albedo_color", color.to_variant()),
            ("metallic", metal.to_variant()),
            ("roughness", rough.to_variant()),
        ],
    )
}
use crate::weather::resource;
fn spatial(class: &str, name: &str, pos: Vector3) -> Gd<Node3D> {
    let mut n = ClassDb::singleton().instantiate(class).to::<Gd<Node3D>>();
    n.set_name(name);
    n.set_position(pos);
    n
}
fn mesh(root: &mut Gd<Node3D>, id: &str, geometry: Gd<Resource>, pos: Vector3, mat: &Gd<Resource>) {
    let mut n = spatial("MeshInstance3D", id, pos);
    n.set("mesh", &geometry.to_variant());
    n.set("material_override", &mat.to_variant());
    root.add_child(&n);
}
fn block(root: &mut Gd<Node3D>, id: &str, size: Vector3, pos: Vector3, mat: &Gd<Resource>) {
    mesh(
        root,
        id,
        resource("BoxMesh", &[("size", size.to_variant())]),
        pos,
        mat,
    );
}
fn cylinder(top: f64, bottom: f64, height: f64) -> Gd<Resource> {
    resource(
        "CylinderMesh",
        &[
            ("top_radius", top.to_variant()),
            ("bottom_radius", bottom.to_variant()),
            ("height", height.to_variant()),
            ("radial_segments", 40.to_variant()),
        ],
    )
}
fn bay(root: &mut Gd<Node3D>) -> Gd<Node3D> {
    let mut concrete = material(rgb(0.24, 0.27, 0.32), 0.10, 0.68);
    let mut loader = ResourceLoader::singleton();
    for (key, path) in [
        (
            "albedo_texture",
            "res://assets/textures/pbr/concrete_clean.png",
        ),
        (
            "normal_texture",
            "res://assets/textures/pbr/concrete_normal.png",
        ),
    ] {
        if loader.exists(path) {
            if let Some(texture) = loader.load(path) {
                concrete.set(key, &texture.to_variant());
                if key == "normal_texture" {
                    concrete.set("normal_enabled", &true.to_variant());
                    concrete.set("normal_scale", &0.65.to_variant());
                }
            }
        }
    }
    concrete.set("uv1_scale", &v(4., 4., 1.).to_variant());
    block(
        root,
        "GarageConcreteFloor",
        v(16., 0.12, 16.),
        v(0., -0.06, 0.),
        &concrete,
    );
    let wall = material(rgb(0.102, 0.114, 0.141), 0.15, 0.72);
    let steel = material(rgb(0.18, 0.205, 0.245), 0.78, 0.38);
    let saffron = material(rgb(0.961, 0.620, 0.043), 0., 0.62);
    let white = material(rgb(0.898, 0.906, 0.922), 0., 0.65);
    let led = resource(
        "StandardMaterial3D",
        &[
            ("albedo_color", rgb(1., 0.95, 0.86).to_variant()),
            ("emission_enabled", true.to_variant()),
            ("emission", rgb(1., 0.92, 0.78).to_variant()),
            ("emission_energy_multiplier", 2.0.to_variant()),
        ],
    );
    block(
        root,
        "BayWallNorth",
        v(16.0, 6.0, 0.3),
        v(0.0, 3.0, -6.2),
        &wall,
    );
    block(
        root,
        "BayWallSouth",
        v(16.0, 6.0, 0.3),
        v(0.0, 3.0, 6.8),
        &wall,
    );
    block(
        root,
        "BayWallWest",
        v(0.3, 6.0, 14.0),
        v(-6.4, 3.0, 0.2),
        &wall,
    );
    block(
        root,
        "BayWallEast",
        v(0.3, 6.0, 14.0),
        v(6.4, 3.0, 0.2),
        &wall,
    );
    block(
        root,
        "BayCeiling",
        v(16.0, 0.25, 14.0),
        v(0.0, 5.4, 0.2),
        &wall,
    );
    block(
        root,
        "SteelColN_0",
        v(0.28, 5.4, 0.32),
        v(-4.5, 2.7, -5.92),
        &steel,
    );
    block(
        root,
        "SteelColN_5",
        v(0.28, 5.4, 0.32),
        v(0.0, 2.7, -5.92),
        &steel,
    );
    block(
        root,
        "SteelColN_9",
        v(0.28, 5.4, 0.32),
        v(4.5, 2.7, -5.92),
        &steel,
    );
    block(
        root,
        "SteelColW_1",
        v(0.32, 5.4, 0.28),
        v(-6.12, 2.7, -3.6),
        &steel,
    );
    block(
        root,
        "SteelColW_5",
        v(0.32, 5.4, 0.28),
        v(-6.12, 2.7, 0.0),
        &steel,
    );
    block(
        root,
        "SteelColW_8",
        v(0.32, 5.4, 0.28),
        v(-6.12, 2.7, 3.6),
        &steel,
    );
    block(
        root,
        "SteelColE_1",
        v(0.32, 5.4, 0.28),
        v(6.12, 2.7, -3.6),
        &steel,
    );
    block(
        root,
        "SteelColE_5",
        v(0.32, 5.4, 0.28),
        v(6.12, 2.7, 0.0),
        &steel,
    );
    block(
        root,
        "SteelColE_8",
        v(0.32, 5.4, 0.28),
        v(6.12, 2.7, 3.6),
        &steel,
    );
    block(
        root,
        "RoofTruss_1",
        v(12.6, 0.22, 0.24),
        v(0.0, 5.15, -3.6),
        &steel,
    );
    block(
        root,
        "RoofTruss_5",
        v(12.6, 0.22, 0.24),
        v(0.0, 5.15, 0.0),
        &steel,
    );
    block(
        root,
        "RoofTruss_8",
        v(12.6, 0.22, 0.24),
        v(0.0, 5.15, 3.6),
        &steel,
    );
    block(
        root,
        "BayStripeN",
        v(5.6, 0.004, 0.08),
        v(0.0, 0.002, -3.2),
        &saffron,
    );
    block(
        root,
        "BayStripeW",
        v(0.08, 0.004, 5.6),
        v(-2.8, 0.002, -0.4),
        &white,
    );
    block(
        root,
        "BayStripeE",
        v(0.08, 0.004, 5.6),
        v(2.8, 0.002, -0.4),
        &white,
    );
    block(
        root,
        "CeilingLightHousing_-22",
        v(3.6, 0.08, 0.22),
        v(0.0, 4.96, -2.2),
        &steel,
    );
    block(
        root,
        "CeilingLightHousing_6",
        v(3.6, 0.08, 0.22),
        v(0.0, 4.96, 0.6),
        &steel,
    );
    block(
        root,
        "CeilingLightHousing_32",
        v(3.6, 0.08, 0.22),
        v(0.0, 4.96, 3.2),
        &steel,
    );
    block(
        root,
        "CeilingLEDStrip_-22",
        v(3.4, 0.03, 0.14),
        v(0.0, 4.91, -2.2),
        &led,
    );
    block(
        root,
        "CeilingLEDStrip_6",
        v(3.4, 0.03, 0.14),
        v(0.0, 4.91, 0.6),
        &led,
    );
    block(
        root,
        "CeilingLEDStrip_32",
        v(3.4, 0.03, 0.14),
        v(0.0, 4.91, 3.2),
        &led,
    );
    mesh(
        root,
        "TurntableSteelCollar",
        cylinder(1.88, 2.02, 0.07),
        v(0., 0.035, 0.),
        &steel,
    );
    let mut pivot = spatial("Node3D", "TurntablePivot", v(0., 0.07, 0.));
    root.add_child(&pivot);
    let deck = material(rgb(0.11, 0.125, 0.15), 0.22, 0.66);
    mesh(
        &mut pivot,
        "TurntableAsphaltDeck",
        cylinder(1.82, 1.84, 0.03),
        v(0., 0.015, 0.),
        &deck,
    );
    block(
        &mut pivot,
        "DeckCenterLine",
        v(0.06, 0.004, 3.1),
        v(0., 0.032, 0.),
        &white,
    );
    for (id, x) in [("DeckStripeL", -0.68), ("DeckStripeR", 0.68)] {
        block(
            &mut pivot,
            id,
            v(0.09, 0.004, 2.6),
            v(x, 0.032, 0.),
            &saffron,
        );
    }
    block(
        &mut pivot,
        "DeckStopBarF",
        v(1.1, 0.004, 0.08),
        v(0., 0.032, -1.25),
        &saffron,
    );
    block(
        &mut pivot,
        "DeckStopBarR",
        v(1.1, 0.004, 0.08),
        v(0., 0.032, 1.25),
        &white,
    );
    pivot
}
fn environment() -> Gd<Node> {
    let env = resource(
        "Environment",
        &[
            ("background_mode", 1.to_variant()),
            ("background_color", rgb(0.102, 0.114, 0.141).to_variant()),
            ("ambient_light_source", 2.to_variant()),
            ("ambient_light_color", rgb(0.32, 0.36, 0.42).to_variant()),
            ("ambient_light_energy", 1.05.to_variant()),
            ("tonemap_mode", 2.to_variant()),
            ("tonemap_exposure", 1.08.to_variant()),
            ("glow_enabled", true.to_variant()),
            ("glow_intensity", 0.25.to_variant()),
            ("glow_bloom", 0.06.to_variant()),
            ("glow_hdr_threshold", 1.15.to_variant()),
            ("adjustment_enabled", true.to_variant()),
            ("adjustment_contrast", 1.08.to_variant()),
            ("adjustment_saturation", 1.16.to_variant()),
            ("fog_enabled", true.to_variant()),
            ("fog_light_color", rgb(0.12, 0.135, 0.165).to_variant()),
            ("fog_density", 0.016.to_variant()),
        ],
    );
    let mut world = ClassDb::singleton()
        .instantiate("WorldEnvironment")
        .to::<Gd<Node>>();
    world.set_name("ShowroomEnv");
    world.set("environment", &env.to_variant());
    world
}
fn lights(root: &mut Gd<Node3D>) {
    for (class, name, pos, col, energy) in [
        (
            "SpotLight3D",
            "WorkshopWarmKeySpot",
            v(2.8, 3.9, 3.5),
            rgb(1., 0.92, 0.80),
            5.5,
        ),
        (
            "DirectionalLight3D",
            "WorkshopOverheadKey",
            Vector3::ZERO,
            rgb(1., 0.95, 0.88),
            1.05,
        ),
        (
            "SpotLight3D",
            "SteelRimSpot",
            v(-3., 2.5, -3.2),
            rgb(0.76, 0.85, 0.98),
            4.6,
        ),
        (
            "OmniLight3D",
            "BayBounceFill",
            v(-1.8, 2.4, 2.2),
            rgb(0.84, 0.87, 0.92),
            1.25,
        ),
    ] {
        let mut lamp = spatial(class, name, pos);
        lamp.set("light_color", &col.to_variant());
        lamp.set("light_energy", &energy.to_variant());
        lamp.set("shadow_enabled", &false.to_variant());
        root.add_child(&lamp);
        match class {
            "SpotLight3D" => {
                let key = name == "WorkshopWarmKeySpot";
                lamp.set("spot_range", &(if key { 14. } else { 12. }).to_variant());
                lamp.set("spot_angle", &(if key { 52. } else { 48. }).to_variant());
                if key {
                    lamp.set("spot_attenuation", &0.65.to_variant());
                }
                lamp.look_at(v(0., if key { 0.72 } else { 0.75 }, 0.));
            }
            "DirectionalLight3D" => lamp.set_rotation_degrees(v(-56., 28., 0.)),
            _ => lamp.set("omni_range", &12.0.to_variant()),
        }
    }
}
fn motorcycle(pivot: &mut Gd<Node3D>) -> Option<Gd<Node3D>> {
    let mut bike = ResourceLoader::singleton()
        .load("res://assets/models/commuter_bike.glb")?
        .cast::<PackedScene>()
        .instantiate()?
        .cast::<Node3D>();
    bike.set_name("ShowroomBike");
    bike.set_position(v(0., 0.03, 0.));
    let mut rot = bike.get_rotation();
    rot.y = 0.;
    bike.set_rotation(rot);
    pivot.add_child(&bike);
    for (name, col, level) in [
        ("HeadlightGlow", rgb(1., 0.94, 0.82), 1.8),
        ("TailBrakeGlow", rgb(0.95, 0.14, 0.08), 1.5),
    ] {
        if let Some(mut node) = bike.find_child_ex(name).owned(false).done() {
            if let Ok(mut original) = node
                .call("get_active_material", &[0.to_variant()])
                .try_to::<Gd<Resource>>()
            {
                if original.is_class("StandardMaterial3D") {
                    let mut mat = original.call("duplicate", &[]).to::<Gd<Resource>>();
                    mat.set("emission_enabled", &true.to_variant());
                    mat.set("emission", &col.to_variant());
                    mat.set("emission_energy_multiplier", &level.to_variant());
                    node.set("material_override", &mat.to_variant());
                }
            }
        }
    }
    Some(bike)
}
#[godot_api]
impl INode3D for GarageShowroom {
    fn ready(&mut self) {
        let mut root = self.to_gd().upcast::<Node3D>();
        self.environment = Some(environment());
        let mut pivot = bay(&mut root);
        lights(&mut root);
        self._bike_inst = motorcycle(&mut pivot);
        self._turntable_pivot = Some(pivot);
        let mut camera = spatial("Camera3D", "ShowroomCamera", Vector3::ZERO);
        camera.set("fov", &40.0.to_variant());
        camera.set("near", &0.1.to_variant());
        camera.set("far", &50.0.to_variant());
        root.add_child(&camera);
        self._cam = Some(camera);
        self.update(1.);
        self.set_showroom_active(true);
    }
    fn exit_tree(&mut self) {
        if let Some(env) = self.environment.as_mut() {
            if env.is_instance_valid() && env.get_parent().is_none() {
                env.queue_free();
            }
        }
    }
    fn process(&mut self, dt: f64) {
        self.advance_showroom(dt);
    }
}
#[godot_api]
impl GarageShowroom {
    #[func]
    fn advance_showroom(&mut self, dt: f64) {
        if !self.active {
            return;
        }
        self.time += dt;
        if let Some(pivot) = self._turntable_pivot.as_mut() {
            pivot.rotate_y((9.5_f64.to_radians() * dt) as f32);
        }
        self.drag *= 1. - (dt * 0.55).clamp(0., 1.);
        self.update((dt * 4.2).clamp(0., 1.));
    }
    #[func]
    fn set_showroom_active(&mut self, active: bool) {
        self.active = active;
        self.base_mut().set_visible(active);
        self.base_mut().set_process(active);
        if let Some(camera) = self._cam.as_mut() {
            camera.set("current", &active.to_variant());
        }
        if let Some(env) = self.environment.clone() {
            if active && env.get_parent().is_none() {
                self.base_mut().add_child(&env);
            } else if !active && env.get_parent() == Some(self.to_gd().upcast::<Node>()) {
                self.base_mut().remove_child(&env);
            }
        }
    }
    #[func]
    fn set_camera_preset(&mut self, id: GString) {
        self.target = match id.to_string().as_str() {
            "career" => Shot {
                yaw: 2.18,
                pitch: -0.15,
                distance: 2.82,
                focus: v(0.20, 0.71, 0.12),
            },
            "rto" => Shot {
                yaw: 1.70,
                pitch: -0.13,
                distance: 2.92,
                focus: v(0.08, 0.70, 0.18),
            },
            _ => Shot::default(),
        };
    }
    #[func]
    fn add_orbit_drag(&mut self, x: f64) {
        self.drag = (self.drag - x * 0.006).clamp(-1.2, 1.2);
    }
}
impl GarageShowroom {
    fn update(&mut self, t: f64) {
        let Some(camera) = self._cam.as_mut() else {
            return;
        };
        let c = &mut self.current;
        c.yaw += (self.target.yaw + self.drag - c.yaw) * t;
        c.pitch += (self.target.pitch - c.pitch) * t;
        c.distance += (self.target.distance - c.distance) * t;
        c.focus = c.focus.lerp(self.target.focus, t as f32);
        let y = c.yaw + (self.time * 0.30).sin() * 0.08;
        let p = c.pitch + (self.time * 0.45).sin() * 0.018;
        let offset = v(
            (y.sin() * p.cos()) as f32,
            -p.sin() as f32,
            (y.cos() * p.cos()) as f32,
        ) * (c.distance as f32);
        camera.set_global_position(c.focus + offset);
        camera.look_at(c.focus);
    }
}
