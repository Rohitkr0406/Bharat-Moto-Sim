use godot::classes::{ClassDb, INode3D, Node3D, Resource, node::ProcessMode};
use godot::prelude::*;

#[derive(GodotClass)]
#[class(base=Node3D,init)]
struct RideWeather {
    base: Base<Node3D>,
    bike: Option<Gd<Node3D>>,
    rain: Option<Gd<Node3D>>,
    sun: Option<Gd<Node>>,
    lamp: Option<Gd<Node3D>>,
    sky: Option<Gd<Resource>>,
    elapsed: f64,
    next: f64,
}
fn color(rgb: u32) -> Color {
    Color::from_rgba8((rgb >> 16) as u8, (rgb >> 8) as u8, rgb as u8, 255)
}
pub(crate) fn resource(name: &str, props: &[(&str, Variant)]) -> Gd<Resource> {
    let mut r = ClassDb::singleton().instantiate(name).to::<Gd<Resource>>();
    for (key, value) in props {
        r.set(*key, value);
    }
    r
}

#[godot_api]
impl RideWeather {
    #[func]
    fn setup(&mut self, mut bike: Gd<Node3D>, rain: bool, cycle: bool, high: bool) {
        self.base_mut().set_process_mode(ProcessMode::PAUSABLE);
        if cycle {
            let parent = self.base().get_parent();
            if let Some(root) = parent {
                let find = |name: &str| {
                    root.find_children_ex("*")
                        .type_(name)
                        .owned(false)
                        .done()
                        .get(0)
                };
                if let (Some(sun), Some(world)) =
                    (find("DirectionalLight3D"), find("WorldEnvironment"))
                {
                    if let Ok(mut env) = world.get("environment").try_to::<Gd<Resource>>() {
                        env.set("ambient_light_source", &2.to_variant());
                        let mut lamp = ClassDb::singleton()
                            .instantiate("SpotLight3D")
                            .to::<Gd<Node3D>>();
                        lamp.set("spot_range", &36.0.to_variant());
                        lamp.set("spot_angle", &25.0.to_variant());
                        lamp.set("spot_attenuation", &1.4.to_variant());
                        lamp.set("light_color", &color(0xfff0c6).to_variant());
                        bike.add_child(&lamp);
                        lamp.set_position(Vector3::new(0., 0.85, -1.12));
                        lamp.set_rotation_degrees(Vector3::new(-8., 0., 0.));
                        self.lamp = Some(lamp);
                        self.sky = Some(env);
                        self.sun = Some(sun);
                    }
                }
            }
        }
        if rain {
            let mut drops = ClassDb::singleton()
                .instantiate("GPUParticles3D")
                .to::<Gd<Node3D>>();
            drops.set("amount", &(if high { 1200 } else { 600 }).to_variant());
            drops.set("lifetime", &0.85.to_variant());
            drops.set(
                "visibility_aabb",
                &Aabb::new(Vector3::new(-16., -16., -16.), Vector3::new(32., 24., 32.))
                    .to_variant(),
            );
            drops.set("cast_shadow", &0.to_variant());
            let particles = resource(
                "ParticleProcessMaterial",
                &[
                    ("emission_shape", 3.to_variant()),
                    (
                        "emission_box_extents",
                        Vector3::new(10., 0.5, 10.).to_variant(),
                    ),
                    ("direction", Vector3::new(0.07, -1., 0.).to_variant()),
                    ("spread", 2.0.to_variant()),
                    ("initial_velocity_min", 13.0.to_variant()),
                    ("initial_velocity_max", 17.0.to_variant()),
                ],
            );
            let mat = resource(
                "StandardMaterial3D",
                &[
                    ("shading_mode", 0.to_variant()),
                    ("billboard_mode", 2.to_variant()),
                    ("transparency", 1.to_variant()),
                    (
                        "albedo_color",
                        Color::from_rgba(0.78, 0.87, 1., 0.45).to_variant(),
                    ),
                ],
            );
            let streak = resource(
                "QuadMesh",
                &[
                    ("size", Vector2::new(0.012, 0.28).to_variant()),
                    ("material", mat.to_variant()),
                ],
            );
            drops.set("process_material", &particles.to_variant());
            drops.set("draw_pass_1", &streak.to_variant());
            self.base_mut().add_child(&drops);
            self.rain = Some(drops);
        }
        self.bike = Some(bike);
    }
}
#[godot_api]
impl INode3D for RideWeather {
    fn process(&mut self, dt: f64) {
        if let (Some(drops), Some(bike)) = (&mut self.rain, &self.bike) {
            if bike.is_instance_valid() {
                drops.set_global_position(
                    bike.get_global_position()
                        + Vector3::UP * 9.
                        + bike.get("linear_velocity").to::<Vector3>() * 0.44,
                );
            }
        }
        let (Some(sun), Some(env), Some(lamp)) = (&mut self.sun, &mut self.sky, &mut self.lamp)
        else {
            return;
        };
        self.elapsed += dt;
        if self.elapsed < self.next || !sun.is_instance_valid() || !lamp.is_instance_valid() {
            return;
        }
        self.next = self.elapsed + 0.2;
        let phase = self.elapsed * std::f64::consts::TAU / 360.;
        let t = ((phase.cos() + 0.6) / 1.3).clamp(0., 1.);
        let day = t * t * (3. - 2. * t);
        let twilight = 4. * day * (1. - day);
        let mix = |a, b| color(a).lerp(color(b), day);
        sun.set(
            "rotation_degrees",
            &Vector3::new(
                (-18. - 34. * day) as f32,
                (-40. + 65. * phase.sin()) as f32,
                0.,
            )
            .to_variant(),
        );
        sun.set("light_energy", &(0.22 + 1.24 * day).to_variant());
        sun.set(
            "light_color",
            &mix(0x7999dd, 0xfff4e7)
                .lerp(color(0xff9858), twilight)
                .to_variant(),
        );
        lamp.set("light_energy", &((1. - day) * 4.).to_variant());
        env.set("ambient_light_color", &mix(0x99b4e1, 0xfff5ea).to_variant());
        env.set("ambient_light_energy", &(0.55 + 0.05 * day).to_variant());
        env.set(
            "background_energy_multiplier",
            &(0.065 + 0.935 * day).to_variant(),
        );
        env.set(
            "fog_light_color",
            &mix(0x152543, 0xc5d2de)
                .lerp(color(0xbd7760), twilight)
                .to_variant(),
        );
    }
}
