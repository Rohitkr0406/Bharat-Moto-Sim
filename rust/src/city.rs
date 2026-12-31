use crate::{
    course::plan_at,
    river::{actor, asset},
    weather::resource,
};
use godot::{classes::PackedScene, prelude::*};
use std::collections::HashMap;
#[derive(GodotClass)]
#[class(base=Node,init)]
struct CitySignal {
    base: Base<Node>,
    coach: Option<Gd<Node>>,
    elapsed: f64,
    phase: usize,
    triggered: bool,
    x: f32,
    lamps: Vec<(usize, Gd<Resource>)>,
    cross: Vec<(Gd<Node3D>, f64)>,
}
#[godot_api]
impl CitySignal {
    fn register(&mut self, holder: Gd<Node>) {
        for (i, name) in ["LampGreen", "LampAmber", "LampRed"].iter().enumerate() {
            let Some(mut part) = holder.find_child_ex(*name).owned(false).done() else {
                continue;
            };
            let mut mat = part
                .get("mesh")
                .try_to::<Gd<Resource>>()
                .ok()
                .and_then(|mut mesh| {
                    if mesh.call("get_surface_count", &[]).to::<i32>() == 0 {
                        return None;
                    }
                    mesh.call("surface_get_material", &[0.to_variant()])
                        .try_to::<Gd<Resource>>()
                        .ok()
                })
                .filter(|m| m.is_class("StandardMaterial3D"))
                .map(|mut m| m.call("duplicate", &[]).to::<Gd<Resource>>())
                .unwrap_or_else(|| resource("StandardMaterial3D", &[]));
            mat.set("emission_enabled", &true.to_variant());
            part.set("material_override", &mat.to_variant());
            self.lamps.push((i, mat));
        }
    }
    fn update(&mut self) {
        self.phase = if self.elapsed >= 10. {
            2
        } else if self.elapsed >= 8. {
            1
        } else {
            0
        };
        if self.phase != 2 {
            self.triggered = false;
        }
        for (i, m) in &mut self.lamps {
            let lit = *i == self.phase;
            let c = [
                Color::from_rgba(0.12, 0.94, 0.28, 1.),
                Color::from_rgba(0.98, 0.68, 0.06, 1.),
                Color::from_rgba(0.98, 0.12, 0.10, 1.),
            ][*i];
            m.set(
                "albedo_color",
                &(if lit { c } else { c * 0.22 }).to_variant(),
            );
            m.set("emission", &c.to_variant());
            m.set(
                "emission_energy_multiplier",
                &(if lit { 3.2 } else { 0.06 }).to_variant(),
            );
        }
    }
    #[func]
    fn crossed(&mut self, mut body: Gd<Node>) {
        if self.phase != 2
            || self.triggered
            || !body.has_method("reset_bike")
            || !body.has_signal("riding_fault")
        {
            return;
        }
        self.triggered = true;
        let mut coach = self.coach.clone();
        let _guard = self.base_mut();
        if let Some(c) = coach.as_mut().filter(|c| c.is_instance_valid()) {
            c.call("red_light", &[VarDictionary::new().to_variant()]);
        } else {
            body.emit_signal(
                "coach_feedback",
                &[
                    "red_light_violation".to_variant(),
                    "Ran a RED traffic signal! Stop behind the white stop line.".to_variant(),
                ],
            );
        }
    }
}
#[godot_api]
impl INode for CitySignal {
    fn process(&mut self, delta: f64) {
        if delta > 0. {
            let old = self.elapsed;
            self.elapsed = (self.elapsed + delta) % 17.;
            if self.elapsed < old
                || old < 8. && self.elapsed >= 8.
                || old < 10. && self.elapsed >= 10.
            {
                self.update();
            }
        }
        for (vehicle, base) in &mut self.cross {
            if !vehicle.is_instance_valid() {
                continue;
            }
            let dx = vehicle.get_position().x - self.x;
            let wait = self.phase != 2
                && dx.abs() > 6.8
                && dx.abs() < 12.2
                && vehicle.call("get_forward_dir", &[]).to::<Vector3>().x * (-dx) > 0.2;
            vehicle.set(
                "cruise_speed_mps",
                &(if wait { 0. } else { *base }).to_variant(),
            );
        }
    }
}
pub(crate) fn build(
    mut parent: Gd<Node3D>,
    origin: Vector3,
    model: Callable,
    bike: Variant,
    traffic: Variant,
    coach: Option<Gd<Node>>,
    solo: bool,
    density: f64,
    dusk: bool,
    actors: VarArray,
    highway: bool,
) -> VarDictionary {
    let path = match (highway, solo && origin.is_zero_approx()) {
        (true, true) => "res://scenes/worlds/HighwaySolo.scn",
        (true, false) => "res://scenes/worlds/HighwayFree.scn",
        (false, true) => "res://scenes/worlds/CitySolo.scn",
        (false, false) => "res://scenes/worlds/CityFree.scn",
    };
    let mut root = godot::tools::load::<PackedScene>(path)
        .instantiate()
        .unwrap()
        .cast::<Node3D>();
    let plan = plan_at(&root, origin);
    let mut signals = HashMap::new();
    let mut markers = Vec::new();
    for item in root.get_children().iter_shared() {
        let mut n = item.cast::<Node3D>();
        let p = n.get_position() + origin;
        n.set_position(p);
        if n.has_meta("lamps") {
            let mut signal = CitySignal::new_alloc();
            {
                let mut ctrl = signal.bind_mut();
                ctrl.coach = coach.clone();
                ctrl.x = p.x;
                ctrl.elapsed = n.get_meta("offset").to();
                for name in n.get_meta("lamps").to::<VarArray>().iter_shared() {
                    ctrl.register(root.get_node_as::<Node>(&name.stringify().to_string()));
                }
                ctrl.update();
            }
            n.get_node_as::<Node>("RedLightSensor")
                .connect("body_entered", &signal.callable("crossed"));
            n.add_child(&signal);
            signals.insert(n.get_name().to_string(), signal);
        } else if n.has_meta("vehicle") || n.has_meta("hazard") {
            root.remove_child(&n);
            markers.push(n);
        }
    }
    parent.add_child(&root);
    let mut director = traffic.try_to::<Gd<Node>>().ok();
    for marker in markers {
        if marker.has_meta("vehicle") {
            let v = marker.get_meta("vehicle").to::<VarArray>();
            let mut points = v.at(2).to::<Array<Vector3>>().duplicate_shallow();
            for i in 0..points.len() {
                let p = points.at(i) + origin;
                points.set(i, p);
            }
            let mut agent = actor(&actors, 0);
            root.add_child(&agent);
            agent.call(
                "setup_vehicle",
                &[
                    asset(&model, v.at(0).to()),
                    v.at(1),
                    points.to_variant(),
                    v.at(3),
                    bike.clone(),
                    v.at(4),
                ],
            );
            if let Some(td) = director.as_mut() {
                td.call("register_agent", &[agent.to_variant()]);
            }
            if marker.has_meta("cross_signal") {
                let key = marker.get_meta("cross_signal").stringify().to_string();
                if let Some(ctrl) = signals.get_mut(&key) {
                    ctrl.bind_mut().cross.push((agent.cast(), v.at(3).to()));
                }
            }
        } else {
            let v = marker.get_meta("hazard").to::<VarArray>();
            let mut h = crate::hazard::GaliHazardAI::new_alloc();
            h.set("position", &marker.get_position().to_variant());
            root.add_child(&h);
            h.call(
                "setup_hazard",
                &[asset(&model, v.at(0).to()), v.at(1), v.at(2), bike.clone()],
            );
            if marker.get_rotation() != Vector3::ZERO {
                h.set("rotation", &marker.get_rotation().to_variant());
            }
            if let Some(td) = director.as_mut() {
                td.call("register_hazard", &[h.to_variant()]);
            }
        }
        marker.free();
    }
    if !highway {
        let mut life = crate::life::CityLifeDirector::new_alloc();
        life.set_name("CityArterialLifeDirector");
        root.add_child(&life);
        life.call(
            "setup",
            &[
                root.to_variant(),
                "city_arterial".to_variant(),
                origin.to_variant(),
                bike,
                traffic,
                model.to_variant(),
                density.to_variant(),
            ],
        );
        if dusk {
            life.call("set_dusk_mode", &[true.to_variant()]);
        }
    }
    plan
}
