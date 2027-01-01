//! Runtime traffic body. The lane network and waypoint followers share the same pool.
#![allow(non_snake_case)]
use crate::{
    hazard::contact_shadow,
    lanes::LaneNetwork,
    meshes::{RideFleet, StaticMeshBatcher},
    registry::TrafficDirector,
    traffic::TrafficSpace,
};
use godot::{
    classes::{
        BoxShape3D, CharacterBody3D, ClassDb, CollisionShape3D, Engine, ICharacterBody3D, Os,
        PackedScene,
    },
    global::{randf, randf_range},
    prelude::*,
};
use std::{
    sync::atomic::{AtomicI64, Ordering::Relaxed},
    time::Instant,
};

const STRIDE: u64 = 6;
const FAR_INTERVAL: f64 = 0.10;
static COUNTERS: [AtomicI64; 6] = [const { AtomicI64::new(0) }; 6];
fn record(i: usize, start: Option<Instant>) {
    if let Some(t) = start {
        COUNTERS[i].fetch_add(t.elapsed().as_micros() as i64, Relaxed);
    }
}
fn flat(p: Vector3) -> Vector2 {
    Vector2::new(p.x, p.z)
}
fn horizontal(p: Vector3) -> Vector3 {
    Vector3::new(p.x, 0., p.z)
}
fn rgb(r: f32, g: f32, b: f32) -> Color {
    Color::from_rgba(r, g, b, 1.)
}
fn power(mat: &mut Gd<Resource>, v: f32) {
    mat.set("emission_energy_multiplier", &v.to_variant());
}
#[derive(Default)]
struct Model {
    wheels: Vec<Gd<Node3D>>,
    lamps: Vec<Gd<Node3D>>,
    heads: Vec<Gd<Resource>>,
    tails: Vec<Gd<Resource>>,
    flash: Option<Gd<Resource>>,
    light: Option<Gd<Node3D>>,
}
impl Model {
    fn update(&mut self, spin: f32, brake: bool) {
        for n in &mut self.wheels {
            n.rotate_x(-spin);
        }
        for t in &mut self.tails {
            power(t, if brake { 4.2 } else { 1.1 });
        }
    }
    fn cache(&mut self, root: &Gd<Node3D>, kind: &str, index: usize) {
        let paint = match kind {
            "indian_car" => Some(
                [
                    rgb(0.90, 0.90, 0.92),
                    rgb(0.68, 0.71, 0.74),
                    rgb(0.76, 0.14, 0.14),
                ][index],
            ),
            "indian_bus" => Some(
                [
                    rgb(0.10, 0.34, 0.68),
                    rgb(0.78, 0.16, 0.16),
                    rgb(0.14, 0.50, 0.28),
                ][index],
            ),
            "moving_scooter" | "wrong_side_scooter" | "scooter" => Some(
                [
                    rgb(0.12, 0.13, 0.16),
                    rgb(0.72, 0.14, 0.16),
                    rgb(0.14, 0.38, 0.68),
                ][index],
            ),
            _ => None,
        };
        for child in root
            .find_children_ex("*")
            .type_("Node3D")
            .owned(false)
            .done()
            .iter_shared()
        {
            let mut n = child.cast::<Node3D>();
            let name = n.get_name().to_string().to_lowercase();
            if name.starts_with("wheel") {
                self.wheels.push(n.clone());
            }
            if name.contains("headlight") || name.contains("lamp") {
                self.lamps.push(n.clone());
            }
            if !n.is_class("MeshInstance3D") {
                continue;
            }
            let tail = name.contains("tail") || name.contains("brake");
            let head = name.contains("headlight") || name.contains("headlamp");
            let body = ["body", "shell", "apron", "cowling", "hood"]
                .iter()
                .any(|s| name.contains(s));
            if !(tail || head || body && paint.is_some()) {
                continue;
            }
            let Ok(mut original) = n
                .call("get_active_material", &[0.to_variant()])
                .try_to::<Gd<Resource>>()
            else {
                continue;
            };
            if !original.is_class("StandardMaterial3D") {
                continue;
            }
            let mut m = original.call("duplicate", &[]).to::<Gd<Resource>>();
            if tail || head {
                m.set("emission_enabled", &true.to_variant());
                m.set(
                    "emission",
                    &if tail {
                        rgb(1., 0.08, 0.05)
                    } else {
                        rgb(1., 0.94, 0.72)
                    }
                    .to_variant(),
                );
                power(&mut m, if tail { 1.2 } else { 2. });
                if tail {
                    self.tails.push(m.clone());
                } else {
                    self.heads.push(m.clone());
                }
            }
            if body && let Some(color) = paint {
                let roughness = m.get("roughness").to::<f32>().min(0.38);
                m.set("albedo_color", &color.to_variant());
                m.set("roughness", &roughness.to_variant());
            }
            n.set("material_override", &m.to_variant());
        }
    }
    fn flasher(&mut self, mut parent: Gd<Node3D>, len: f32) {
        if self.flash.is_some() {
            return;
        }
        let pos = Vector3::new(0., 0.88, -len + 0.12);
        let db = ClassDb::singleton();
        let mut mat = db.instantiate("StandardMaterial3D").to::<Gd<Resource>>();
        mat.set("albedo_color", &rgb(1., 0.96, 0.82).to_variant());
        mat.set("emission_enabled", &true.to_variant());
        mat.set("emission", &rgb(1., 0.94, 0.70).to_variant());
        power(&mut mat, 0.);
        let mut sphere = db.instantiate("SphereMesh").to::<Gd<Resource>>();
        sphere.set("radius", &0.09.to_variant());
        sphere.set("height", &0.18.to_variant());
        let mut bulb = db.instantiate("MeshInstance3D").to::<Gd<Node3D>>();
        bulb.set_name("HeadlightFlashBulb");
        bulb.set("mesh", &sphere.to_variant());
        bulb.set("material_override", &mat.to_variant());
        bulb.set_position(pos);
        parent.add_child(&bulb);
        let mut light = db.instantiate("OmniLight3D").to::<Gd<Node3D>>();
        light.set_name("HeadlightFlashOmni");
        light.set("shadow_enabled", &false.to_variant());
        light.set("omni_range", &6.5.to_variant());
        light.set("light_color", &rgb(1., 0.94, 0.72).to_variant());
        light.set("light_energy", &0.0.to_variant());
        light.set_position(pos + Vector3::FORWARD * 0.18);
        parent.add_child(&light);
        self.flash = Some(mat);
        self.light = Some(light);
    }
}
#[derive(GodotClass)]
#[class(base=CharacterBody3D,init)]
pub(crate) struct TrafficAgent {
    base: Base<CharacterBody3D>,
    #[var]
    #[init(val="auto_rickshaw".into())]
    vehicle_type: GString,
    #[var]
    #[init(val = 7.5)]
    cruise_speed_mps: f64,
    #[var]
    wrong_side: bool,
    #[var]
    #[init(val = true)]
    loop_path: bool,
    #[var]
    #[init(val = 1.15)]
    max_lateral_offset: f64,
    #[var]
    #[init(val = 0.03)]
    climbing_grade_threshold: f64,
    #[var]
    forced_climbing: bool,
    #[var]
    lane_offset_from_center: f64,
    #[var]
    waypoints: Array<Vector3>,
    #[var]
    current_wp_idx: i32,
    #[var]
    lateral_offset: f64,
    #[var]
    bike_ref: Option<Gd<Node3D>>,
    #[var]
    is_climbing: bool,
    #[var]
    is_flashing_headlight: bool,
    #[var]
    current_blindspot_zone: GString,
    #[var]
    blindspot_dwell_sec: f64,
    #[var]
    is_sleeping: bool,
    #[var]
    reached_path_end: bool,
    #[var]
    is_far_mode: bool,
    #[var]
    stream: Option<Gd<Node>>,
    #[var]
    network: Option<Gd<LaneNetwork>>,
    #[var]
    #[init(val=-1)]
    lane_id: i32,
    #[var]
    lane_time: f64,
    #[var]
    _yield_timer: f64,
    #[var]
    _overtake_timer: f64,
    #[var]
    _overtake_target_offset: f64,
    #[var]
    _cached_leader_cap: f64,
    #[var]
    _has_cached_decision: bool,
    prev: i32,
    director: Option<Gd<TrafficDirector>>,
    #[init(val = 0.64)]
    width: f64,
    #[init(val = 1.275)]
    length: f64,
    yield_goal: f64,
    stop: f64,
    #[init(val = 12.)]
    cooldown: f64,
    weave: f64,
    phase: f64,
    freq: f64,
    flash: f64,
    blocked: i32,
    side_timer: f64,
    wait: f64,
    avoid: f64,
    avoid_goal: f64,
    start: Option<(Vector3, Vector3, i32, i32)>,
    slot: u64,
    tail: bool,
    oncoming: f64,
    safe: f64,
    desired: f64,
    far_cap: f64,
    hard: bool,
    far_cached: bool,
    far_time: f64,
    model: Model,
    debug: bool,
    samples: PackedFloat64Array,
}
#[godot_api]
impl ICharacterBody3D for TrafficAgent {
    fn ready(&mut self) {
        self.base_mut().add_to_group("traffic_vehicle");
        self.base_mut().set_collision_layer(2);
        self.base_mut().set_collision_mask(1);
        self.slot = self.id().unsigned_abs() % STRIDE;
        self.phase = randf() * std::f64::consts::TAU;
        self.freq = randf_range(0.85, 1.30);
        self.debug = Os::singleton().is_debug_build();
        if self.start.is_none() {
            self.capture_start_state();
        }
    }
    fn physics_process(&mut self, dt: f64) {
        self.advance_vehicle(dt);
    }
}
#[godot_api]
impl TrafficAgent {
    #[func]
    pub(crate) fn reset_profile() {
        for n in &COUNTERS {
            n.store(0, Relaxed);
        }
    }
    #[func]
    pub(crate) fn counter(i: i32) -> i64 {
        COUNTERS.get(i as usize).map_or(0, |n| n.load(Relaxed))
    }
    fn id(&self) -> i64 {
        self.to_gd().instance_id().to_i64()
    }
    fn pos(&self) -> Vector3 {
        self.base().get_global_position()
    }
    fn bike(&self) -> Option<Vector3> {
        self.bike_ref
            .as_ref()
            .filter(|b| b.is_instance_valid())
            .map(|b| b.get_global_position())
    }
    fn reset_cache(&mut self) {
        self._has_cached_decision = false;
        self._cached_leader_cap = self.cruise_speed_mps;
        self.tail = false;
        self.oncoming = 0.;
        self.safe = 0.;
        self.desired = 0.;
        self.far_cached = false;
        self.far_cap = self.cruise_speed_mps;
        self.hard = false;
        self.far_time = self.slot as f64 * (FAR_INTERVAL / STRIDE as f64);
    }
    #[func]
    fn capture_start_state(&mut self) {
        let (p, r) = if self.base().is_inside_tree() {
            (self.pos(), self.base().get_global_rotation())
        } else {
            (self.base().get_position(), self.base().get_rotation())
        };
        self.start = Some((p, r, self.current_wp_idx, self.prev));
    }
    #[func]
    fn bind_lane(&mut self, graph: Gd<LaneNetwork>, lane: i32) {
        self.stream = self
            .base()
            .get_parent()
            .and_then(|p| p.get_node_or_null("PatnaChunks"));
        self.network = Some(graph.clone());
        self.lane_id = lane;
        let radius = RideFleet::catalog()
            .at(&self.vehicle_type)
            .to::<VarDictionary>()
            .at("turn_radius")
            .to();
        let mut graph = graph;
        graph.bind_mut().enter(
            self.id(),
            lane,
            flat(self.pos()),
            self.length as f32,
            self.width as f32,
            radius,
        );
        let target = self.waypoints.at(1);
        self.base_mut().look_at(target);
    }
    fn clear_motion(&mut self) {
        self.base_mut().set_velocity(Vector3::ZERO);
        self.lateral_offset = 0.;
        self._yield_timer = 0.;
        self.yield_goal = 0.;
        self._overtake_timer = 0.;
        self._overtake_target_offset = 0.;
        self.stop = 0.;
        self.cooldown = 12.;
        self.weave = 0.;
        self.flash = 0.;
        self.avoid = 0.;
        self.blocked = 0;
        self.side_timer = 0.;
        self.is_climbing = false;
        self.is_flashing_headlight = false;
        self.current_blindspot_zone = GString::new();
        self.blindspot_dwell_sec = 0.;
        self.reset_cache();
    }
    #[func]
    fn reset_to_start(&mut self) {
        let Some((p, r, wp, prev)) = self.start else {
            return;
        };
        if self.base().is_inside_tree() {
            self.base_mut().set_global_position(p);
            self.base_mut().set_global_rotation(r);
        } else {
            self.base_mut().set_position(p);
            self.base_mut().set_rotation(r);
        }
        self.clear_motion();
        if let Some(net) = self.network.clone() {
            self.bind_lane(net, self.lane_id);
        }
        self.current_wp_idx = wp;
        self.prev = prev;
    }
    #[func]
    fn set_director(&mut self, d: Option<Gd<TrafficDirector>>) {
        self.director = d;
    }
    #[func]
    fn set_sleeping(&mut self, sleep: bool) {
        if self.is_sleeping == sleep
            && self.base().is_physics_processing() != sleep
            && self.base().is_processing() != sleep
        {
            return;
        }
        self.is_sleeping = sleep;
        self.base_mut().set_physics_process(!sleep);
        self.base_mut().set_process(!sleep);
        self.reset_cache();
        if sleep {
            self.base_mut().set_velocity(Vector3::ZERO);
            self.current_blindspot_zone = GString::new();
            self.blindspot_dwell_sec = 0.;
        }
    }
    #[func]
    fn set_pooled_inactive(&mut self) {
        if let Some(mut net) = self.network.take() {
            net.bind_mut().leave(self.id());
        }
        self.base_mut().set_visible(false);
        self.base_mut().set_collision_layer(0);
        self.set_sleeping(true);
        self.clear_motion();
        self.wait = 0.;
    }
    fn place(&mut self, pos: Vector3) {
        if !self.base().is_inside_tree() {
            self.base_mut().set_position(pos);
            return;
        }
        self.base_mut().set_global_position(pos);
        if self.waypoints.len() > 1 {
            let mut target = self.waypoints.at(1);
            target.y = pos.y;
            if pos.distance_squared_to(target) > 0.01 {
                self.base_mut().look_at(target);
            }
        }
    }
    #[func]
    fn reconfigure_for_pool(
        &mut self,
        points: Array<Vector3>,
        speed: f64,
        pos: Vector3,
        #[opt(default = false)] wrong: bool,
    ) {
        self.waypoints = points;
        self.cruise_speed_mps = speed;
        self.wrong_side = wrong || self.vehicle_type == "wrong_side_scooter";
        self.prev = 0;
        self.current_wp_idx = (self.waypoints.len() > 1) as i32;
        self.clear_motion();
        self.cooldown = randf_range(10., 22.);
        self.reached_path_end = false;
        self.place(pos);
        self.is_far_mode = self.base().is_inside_tree()
            && self
                .bike()
                .is_some_and(|p| pos.distance_squared_to(p) > 3025.);
        self.base_mut().set_collision_layer(2);
        self.base_mut().set_visible(true);
        self.set_sleeping(false);
        self.capture_start_state();
    }
    #[func]
    fn get_half_width(&self) -> f64 {
        self.width
    }
    #[func]
    fn get_half_length(&self) -> f64 {
        self.length
    }
    #[func]
    fn is_heavy_vehicle(&self) -> bool {
        self.vehicle_type == "indian_truck" || self.vehicle_type == "indian_bus"
    }
    #[func]
    fn is_two_wheeler(&self) -> bool {
        self.wrong_side
            || matches!(
                self.vehicle_type.to_string().as_str(),
                "wrong_side_scooter" | "two_wheeler" | "scooter"
            )
            || RideFleet::catalog()
                .get(&self.vehicle_type)
                .is_some_and(|x| {
                    x.to::<VarDictionary>().get("kind").is_some_and(|k| {
                        matches!(k.to::<GString>().to_string().as_str(), "moto" | "scooter")
                    })
                })
    }
    #[func]
    fn get_forward_dir(&self) -> Vector3 {
        let v = horizontal(-self.base().get_global_transform().basis.col_c());
        if v.length_squared() < 0.001 {
            Vector3::FORWARD
        } else {
            v.normalized()
        }
    }
    #[func]
    fn is_bike_in_blindspot(&self) -> bool {
        !self.current_blindspot_zone.is_empty()
    }
    fn size(&self) -> Vector3 {
        if let Some(row) = RideFleet::catalog().get(&self.vehicle_type) {
            let s = row.to::<VarDictionary>().at("size").to::<VarArray>();
            return Vector3::new(s.at(0).to(), s.at(1).to(), s.at(2).to());
        }
        match self.vehicle_type.to_string().as_str() {
            "indian_truck" => Vector3::new(2.3, 2.8, 7.6),
            "indian_bus" => Vector3::new(2.4, 2.8, 8.8),
            "indian_car" => Vector3::new(1.7, 1.45, 3.8),
            "e_rickshaw" => Vector3::new(1.05, 1.75, 2.4),
            "parked_scooter" => Vector3::new(0.65, 1.1, 1.65),
            "cycle_rickshaw" => Vector3::new(1.02, 1.72, 2.15),
            "wrong_side_scooter" | "two_wheeler" | "scooter" | "moving_scooter" => {
                Vector3::new(0.65, 1.25, 1.75)
            }
            _ => Vector3::new(1.28, 1.7, 2.55),
        }
    }
    #[func]
    fn setup_vehicle(
        &mut self,
        scene: Option<Gd<PackedScene>>,
        kind: GString,
        points: Array<Vector3>,
        speed: f64,
        bike: Option<Gd<Node3D>>,
        #[opt(default = false)] wrong: bool,
    ) {
        self.vehicle_type = kind.clone();
        self.waypoints = points;
        self.cruise_speed_mps = speed;
        self.bike_ref = bike;
        self.wrong_side |= wrong || kind == "wrong_side_scooter";
        self.prev = 0;
        self.current_wp_idx = (self.waypoints.len() > 1) as i32;
        if !self.waypoints.is_empty() {
            self.place(self.waypoints.at(0));
        }
        let size = self.size();
        self.width = size.x as f64 * 0.5;
        self.length = size.z as f64 * 0.5;
        if kind == "e_rickshaw" {
            self.max_lateral_offset = self.max_lateral_offset.min(0.58);
        } else if self.is_heavy_vehicle() {
            self.max_lateral_offset = self.max_lateral_offset.min(0.78);
        }
        let mut col = CollisionShape3D::new_alloc();
        let mut shape = BoxShape3D::new_gd();
        shape.set_size(size);
        col.set_shape(&shape);
        col.set_position(Vector3::UP * size.y * 0.5);
        self.base_mut().add_child(&col);
        let mut parent = self.to_gd().upcast::<Node3D>();
        if let Some(scene) = scene {
            if RideFleet::catalog().contains_key(&kind)
                && scene
                    .get_path()
                    .to_string()
                    .starts_with(&RideFleet::directory().to_string())
            {
                RideFleet::add_models(parent.clone(), kind.clone(), scene);
            } else {
                let inst = scene.instantiate().unwrap().cast::<Node3D>();
                parent.add_child(&inst);
                let index = self.id().unsigned_abs() as usize % 3;
                self.model.cache(&inst, &kind.to_string(), index);
                if StaticMeshBatcher::merge_subtree_into_single_mesh(
                    Some(inst),
                    GString::from(&format!("veh|{kind}|{index}")),
                    false,
                    95.,
                    1,
                )
                .is_some()
                {
                    self.model = Model::default();
                }
            }
        }
        contact_shadow(
            &mut parent,
            Vector2::new(size.x * 1.45, size.z * 1.25),
            true,
        );
        if self.is_two_wheeler() && kind != "parked_scooter" {
            self.model.flasher(parent, self.length as f32);
        }
        self.capture_start_state();
    }
    #[func]
    fn set_dusk_lights(&mut self, dusk: bool) {
        for m in &mut self.model.heads {
            power(m, if dusk { 4.6 } else { 1.8 });
        }
        for m in &mut self.model.tails {
            power(m, if dusk { 2.6 } else { 1. });
        }
    }
    #[func]
    fn notify_player_horn(&mut self, pos: Vector3) {
        let dir = self.bike_ref.as_ref().map_or(Vector3::FORWARD, |b| {
            -b.get_global_transform().basis.col_c()
        });
        self.notify_player_signal(pos, dir, true, false);
    }
    #[func]
    fn notify_player_signal(&mut self, pos: Vector3, dir: Vector3, horn: bool, high: bool) {
        if self.is_sleeping
            || self.vehicle_type == "parked_scooter"
            || self.pos().distance_to(pos) > if high { 34. } else { 26. }
        {
            return;
        }
        let f = self.get_forward_dir();
        let r = f.cross(Vector3::UP).normalized();
        let d = horizontal(pos - self.pos());
        let v = horizontal(dir);
        let opposite = self.wrong_side
            || f.dot(if v.length_squared() > 0.01 {
                v.normalized()
            } else {
                f
            }) < -0.45;
        if !opposite && d.dot(f) as f64 > self.length + 3.5 {
            return;
        }
        let side = if opposite && d.dot(r) >= 0. || d.dot(r) > 0.35 {
            -1.
        } else {
            1.
        };
        let amount = if self.vehicle_type == "e_rickshaw" {
            0.55
        } else if self.is_heavy_vehicle() {
            0.60
        } else {
            0.85
        };
        if horn || high {
            self.yield_goal = self._clamp_safe_lateral_offset(side * amount, f, r);
            self._yield_timer = 2.6;
            if horn && self.stop > 0.4 {
                self.stop = 0.25;
            }
        }
    }
    #[func]
    fn get_blindspot_zone_for(&self, p: Vector3) -> GString {
        if !self.is_heavy_vehicle() {
            return GString::new();
        }
        let f = self.get_forward_dir();
        let r = f.cross(Vector3::UP).normalized();
        let delta = p - self.pos();
        let d = delta.dot(f) as f64;
        let a = delta.dot(r) as f64;
        if d < -self.length + 0.3 && d > -(self.length + 7.5) && a.abs() < self.width + 0.55 {
            return "rear".into();
        }
        if d >= -(self.length + 0.5)
            && d <= self.length + 1.2
            && a.abs() > self.width
            && a.abs() < self.width + 2.4
        {
            return if a < 0. { "left" } else { "right" }.into();
        }
        GString::new()
    }
    fn lights(&mut self, f: Vector3) {
        if !self.is_two_wheeler() || self.vehicle_type == "parked_scooter" {
            return;
        }
        let mut flash = false;
        if self.wrong_side
            && let Some(p) = self.bike()
        {
            let d = horizontal(p - self.pos());
            if d.length() < 55. && d.dot(f) > -2. {
                let phase = self.flash % 0.72;
                flash = phase < 0.12 || (0.22..0.34).contains(&phase);
            } else if d.length() < 95. {
                flash = self.flash % 1.4 < 0.14;
            }
        }
        self.is_flashing_headlight = flash;
        if let Some(m) = &mut self.model.flash {
            power(m, if flash { 6.5 } else { 0. });
        }
        if let Some(n) = &mut self.model.light {
            n.set("light_energy", &(if flash { 2.6 } else { 0. }).to_variant());
        }
        for n in &mut self.model.lamps {
            if n.is_instance_valid() {
                n.set_visible(flash);
            }
        }
    }
    fn peers(&self, radius: f64) -> Array<Gd<Self>> {
        if let Some(mut d) = self.director.as_ref().filter(|n| n.is_instance_valid()).cloned() {
            return d.bind_mut().peers_in_radius(self.pos(), radius);
        }
        let mut result = Array::new();
        if self.base().is_inside_tree() {
            for n in self
                .base()
                .get_tree()
                .get_nodes_in_group("traffic_vehicle")
                .iter_shared()
            {
                if let Ok(car) = n.try_cast::<Self>() {
                    result.push(&car);
                }
            }
        }
        result
    }
    fn sample(
        &mut self,
        radius: f64,
        f: Vector3,
        limit: f64,
        skip_sleep: bool,
    ) -> PackedFloat64Array {
        let pos = self.pos();
        let id = self.id();
        let list = self.peers(radius);
        self.samples.resize(list.len() * 7);
        let mut i = 0;
        for car in list.iter_shared() {
            if !car.is_instance_valid() || car.instance_id().to_i64() == id {
                continue;
            }
            let other = car.bind();
            if skip_sleep && other.is_sleeping {
                continue;
            }
            let rel = horizontal(other.pos() - pos);
            if rel.length_squared() as f64 > limit {
                continue;
            }
            self.samples.as_mut_slice()[i..i + 7].copy_from_slice(&[
                rel.x as f64,
                rel.z as f64,
                self.width + other.width,
                self.length + other.length,
                other.get_forward_dir().dot(f) as f64,
                flat(car.get_velocity()).length() as f64,
                (id > car.instance_id().to_i64()) as i32 as f64,
            ]);
            i += 7;
        }
        self.samples.resize(i);
        self.samples.clone()
    }
    #[func]
    fn _evaluate_traffic_awareness(&mut self, f: Vector3, r: Vector3) -> VarDictionary {
        self.awareness(f, r, true)
    }
    #[func]
    fn _evaluate_close_peer_awareness(&mut self, f: Vector3, r: Vector3) -> VarDictionary {
        self.awareness(f, r, false)
    }
    fn awareness(&mut self, f: Vector3, r: Vector3, full: bool) -> VarDictionary {
        let limit = if full { 2025. } else { 36. };
        let samples = self.sample(if full { 45.5 } else { 6.5 }, f, limit, false);
        let mut result = TrafficSpace::awareness(
            samples,
            f,
            r,
            self.cruise_speed_mps,
            flat(self.base().get_velocity()).length() as f64,
            self.wrong_side,
            limit,
            36.,
            false,
        );
        if full
            && result.at("pass").to::<bool>()
            && self._overtake_timer <= 0.
            && self._yield_timer <= 0.
            && !self.is_heavy_vehicle()
            && self.vehicle_type != "e_rickshaw"
        {
            let max = (self.lane_offset_from_center - 0.35).max(0.);
            for side in [-1., 1.] {
                if side > 0. && max < 0.6 {
                    continue;
                }
                let target = (side * self.max_lateral_offset.min(1.05)).min(max);
                if self._is_overtake_corridor_clear(target, f, r, 22.) {
                    self._overtake_target_offset = target;
                    self._overtake_timer = 3.;
                    break;
                }
            }
        }
        result.remove("pass");
        result.remove("hard");
        result
    }
    #[func]
    fn _is_overtake_corridor_clear(&mut self, c: f64, f: Vector3, r: Vector3, range: f64) -> bool {
        if self.blocked != 0 && c * self.blocked as f64 > 0. {
            return false;
        }
        self.clear(c, f, r, range, true)
    }
    #[func]
    fn _is_lateral_position_clear(&mut self, c: f64, f: Vector3, r: Vector3) -> bool {
        self.clear(c, f, r, 0., false)
    }
    fn clear(&mut self, c: f64, f: Vector3, r: Vector3, range: f64, pass: bool) -> bool {
        let shift = c - self.lateral_offset;
        if let Some(p) = self.bike() {
            let d = horizontal(p - self.pos());
            let along = d.dot(f) as f64;
            let lat = (d.dot(r) as f64 - shift).abs();
            if pass {
                if along > -(self.length + 4.) && along < range && lat < self.width + 0.95 {
                    return false;
                }
            } else if along.abs() < self.length + 2.2 && lat < self.width + 0.65 {
                return false;
            }
        }
        let x = self.length + 4.4 + if pass { (range + 14.).max(3.) } else { 1.8 };
        let y = self.width + 1.2 + shift.abs() + if pass { 0.45 } else { 0.35 };
        let samples = self.sample(x.hypot(y) + 0.5, f, f64::INFINITY, false);
        TrafficSpace::clear_path(samples, f, r, shift, range, pass)
    }
    #[func]
    fn _clamp_safe_lateral_offset(&mut self, goal: f64, f: Vector3, r: Vector3) -> f64 {
        let max = if self.wrong_side {
            self.max_lateral_offset
        } else {
            self.max_lateral_offset
                .min((self.lane_offset_from_center - 0.35).max(0.))
        };
        let mut value = goal.clamp(-self.max_lateral_offset, max);
        if value * self.blocked as f64 > 0. {
            value = 0.;
        }
        for c in [value, value * 0.5, 0.] {
            if self._is_lateral_position_clear(c, f, r) {
                return c;
            }
        }
        0.
    }
    #[func]
    fn _compute_separation_push(&self) -> Vector3 {
        let mut points = PackedVector3Array::new();
        for other in self.peers(4.5).iter_shared() {
            if other.is_instance_valid()
                && other.instance_id().to_i64() != self.id()
                && !other.bind().is_sleeping
            {
                points.push(other.get_global_position());
            }
        }
        TrafficSpace::separate(self.pos(), points)
    }

    fn move_separate(&mut self, profile: bool) {
        let start = profile.then(Instant::now);
        self.base_mut().move_and_slide();
        record(4, start);
        let start = profile.then(Instant::now);
        let push = self._compute_separation_push();
        if push.length_squared() > 0.0001 {
            let p = self.pos();
            self.base_mut()
                .call("move_and_collide", &[push.to_variant()]);
            if self.pos().distance_squared_to(p) < 0.0004 {
                let back = self.get_forward_dir() * -0.25;
                self.base_mut()
                    .call("move_and_collide", &[back.to_variant()]);
            }
        }
        record(5, start);
    }
    fn obstacles(&mut self, f: Vector3, r: Vector3) {
        let mut side_found = false;
        let mut avoided = false;
        for i in 0..self.base().get_slide_collision_count() {
            let mut hit = self
                .base_mut()
                .call("get_slide_collision", &[i.to_variant()])
                .to::<Gd<RefCounted>>();
            let body = hit.call("get_collider", &[]).try_to::<Gd<Node>>();
            if let Ok(n) = &body
                && n.is_class("PhysicsBody3D")
                && (n.is_in_group("surface_pothole") || n.is_in_group("surface_speed_breaker"))
            {
                self.base_mut()
                    .call("add_collision_exception_with", &[n.to_variant()]);
            }
            let normal = hit.call("get_normal", &[]).to::<Vector3>();
            let side = normal.dot(r);
            if !side_found && side.abs() > 0.45 {
                self.blocked = if side < 0. { 1 } else { -1 };
                self.side_timer = 0.70;
                side_found = true;
            }
            if !avoided
                && body.is_ok_and(|n| n.is_class("StaticBody3D") && n.is_in_group("world_obstacle"))
                && normal.dot(f) <= -0.5
            {
                let delta = hit.call("get_position", &[]).to::<Vector3>() - self.pos();
                let step = if delta.dot(r) > 0.25 { -0.5 } else { 0.5 };
                let max = if self.wrong_side {
                    self.max_lateral_offset
                } else {
                    self.max_lateral_offset.min(self.lane_offset_from_center)
                };
                self.avoid_goal = (self.lateral_offset + step).clamp(-self.max_lateral_offset, max);
                self.avoid = 2.;
                avoided = true;
            }
        }
    }
    #[func]
    fn advance_vehicle(&mut self, dt: f64) {
        if self.is_sleeping || self.waypoints.len() < 2 || self.vehicle_type == "parked_scooter" {
            return;
        }
        let profile = self.debug || crate::hazard::PROFILE.load(Relaxed);
        let start = profile.then(Instant::now);
        self.drive(dt, profile);
        if profile {
            record(0, start);
            COUNTERS[1].fetch_add(1, Relaxed);
        }
    }
    fn drive(&mut self, dt: f64, profile: bool) {
        let bike = self.bike();
        let vel = self.base().get_velocity();
        let pos = self.pos();
        if let Some(mut net) = self.network.clone() {
            self.lane_time += dt;
            let p = bike.unwrap_or(Vector3::ONE * 1e5);
            let v = self
                .bike_ref
                .as_ref()
                .filter(|b| b.is_instance_valid())
                .map_or(Vector3::ZERO, |b| b.get("linear_velocity").to());
            let pose = net.bind_mut().drive(
                self.id(),
                dt as f32,
                self.cruise_speed_mps as f32,
                flat(p),
                flat(v),
                self.lane_time,
            );
            let next = Vector3::new(pose.x, pos.y, pose.y);
            self.base_mut().set_global_position(next);
            self.base_mut().set_global_rotation(Vector3::UP * pose.z);
            if p.distance_squared_to(next) < 3025. {
                self.model
                    .update(pose.w * dt as f32 / 0.30, pose.w < vel.length() - 0.025);
            }
            let heading = -self.base().get_global_transform().basis.col_c();
            self.base_mut().set_velocity(heading * pose.w);
            return;
        }
        let dist = bike.map_or(-1., |p| flat(p - pos).length_squared());
        if self.is_far_mode && dist < 2025. {
            self.is_far_mode = false;
            self.reset_cache();
        } else if !self.is_far_mode && dist > 3025. {
            self.is_far_mode = true;
            self.far_cached = false;
            self.far_cap = self.cruise_speed_mps;
            self.hard = false;
            self.far_time = self.slot as f64 * (FAR_INTERVAL / STRIDE as f64);
        }
        self._yield_timer = (self._yield_timer - dt).max(0.);
        self._overtake_timer = (self._overtake_timer - dt).max(0.);
        if self.is_far_mode {
            self.stop = (self.stop - dt).max(0.);
            self.is_climbing = false;
            self.is_flashing_headlight = false;
            self.current_blindspot_zone = GString::new();
            self.blindspot_dwell_sec = 0.;
        } else {
            self.weave += dt;
            self.flash += dt;
            self.side_timer = (self.side_timer - dt).max(0.);
            if self.side_timer <= 0. {
                self.blocked = 0;
            }
        }
        let seg = TrafficSpace::segment(
            self.waypoints.clone(),
            self.prev,
            self.current_wp_idx,
            pos,
            self.loop_path,
        );
        if let Some(i) = seg.get("current") {
            self.prev = seg.at("previous").to();
            self.current_wp_idx = i.to();
        }
        if seg.get("finished").is_some_and(|v| v.to::<bool>()) {
            self.reached_path_end = true;
        }
        if !seg.at("valid").to::<bool>() {
            let rate = if self.is_far_mode { 10. } else { 8. };
            self.base_mut()
                .set_velocity(vel.move_toward(Vector3::ZERO, rate * dt as f32));
            if !self.is_far_mode {
                self.move_separate(profile);
            }
            return;
        }
        let f = seg.at("fwd").to::<Vector3>();
        let r = seg.at("right").to::<Vector3>();
        if self.is_far_mode {
            self.far_time -= dt;
            if !self.far_cached || self.far_time <= 0. {
                if self.far_time <= 0. {
                    self.far_time = FAR_INTERVAL;
                }
                let t = profile.then(Instant::now);
                let speed = flat(vel).length() as f64;
                let radius = (self.length + 4.4 + speed * 1.6 + 6.).max(24.);
                let peers = self.sample(radius, f, f64::INFINITY, true);
                let res = TrafficSpace::awareness(
                    peers,
                    f,
                    r,
                    self.cruise_speed_mps,
                    speed,
                    self.wrong_side,
                    f64::INFINITY,
                    36.,
                    true,
                );
                self.hard = res.at("hard").to();
                self.far_cap = res.at("leader_cap").to();
                self.far_cached = true;
                record(2, t);
            }
            let m = TrafficSpace::advance_far(
                seg,
                vel,
                self.cruise_speed_mps.min(self.far_cap),
                self.is_heavy_vehicle(),
                self.hard,
                dt,
                self.lateral_offset,
                self.wait,
            );
            self.wait = m.at("wait").to();
            self.lateral_offset = m.at("offset").to();
            self.base_mut().set_velocity(m.at("velocity").to());
            let next = m.at("position").to::<Vector3>();
            self.base_mut().set_global_position(next);
            if m.at("turn").to::<bool>() {
                self.base_mut().look_at(next + horizontal(f));
            }
            return;
        }
        let grade = (seg.at("target_wp").to::<Vector3>().y - seg.at("prev_wp").to::<Vector3>().y)
            as f64
            / seg.at("len").to::<f64>().max(1.);
        if self.is_heavy_vehicle()
            && let Some(p) = bike
        {
            self.current_blindspot_zone = self.get_blindspot_zone_for(p);
            if self.is_bike_in_blindspot() {
                self.blindspot_dwell_sec += dt;
            } else {
                self.blindspot_dwell_sec = (self.blindspot_dwell_sec - 2. * dt).max(0.);
            }
        } else {
            self.current_blindspot_zone = GString::new();
            self.blindspot_dwell_sec = 0.;
        }
        self.lights(f);
        let full = !self._has_cached_decision
            || (Engine::singleton().get_physics_frames() + self.slot) % STRIDE == 0;
        let t = profile.then(Instant::now);
        let aw = self.awareness(f, r, full);
        let mut cap = aw.at("leader_cap").to::<f64>();
        let mut tail = aw.at("has_tailgater").to::<bool>();
        let mut avoid = aw.at("oncoming_avoid").to::<f64>();
        let close = !full && aw.at("has_close_peer").to::<bool>();
        if full {
            self._cached_leader_cap = cap;
            self.tail = tail;
            self.oncoming = avoid;
            self._has_cached_decision = true;
        } else {
            cap = cap.min(self._cached_leader_cap);
            tail |= self.tail;
            if avoid.abs() <= 0.05 {
                avoid = self.oncoming;
            }
        }
        record(2, t);
        if (self.vehicle_type == "auto_rickshaw" || self.vehicle_type == "e_rickshaw")
            && !self.wrong_side
        {
            self.cooldown -= dt;
            if self.cooldown <= 0. {
                if !tail
                    && !bike.is_some_and(|b| b.distance_to(pos) < 8.)
                    && self._yield_timer <= 0.
                {
                    self.stop = 2.2;
                    self.yield_goal = self._clamp_safe_lateral_offset(0.35, f, r);
                }
                self.cooldown = randf_range(14., 26.);
            }
        }
        if self.stop > 0. {
            self.stop -= dt;
            self.lateral_offset += (self.yield_goal - self.lateral_offset) * 3. * dt;
            self.base_mut()
                .set_velocity(vel.move_toward(Vector3::ZERO, 11. * dt as f32));
            self.move_separate(profile);
            return;
        }
        let desired = if self._yield_timer > 0. {
            self.yield_goal
        } else if self._overtake_timer > 0. {
            self._overtake_target_offset
        } else if avoid.abs() > 0.05 {
            avoid
        } else if self.vehicle_type == "e_rickshaw" {
            (self.weave * self.freq + self.phase).sin() * 0.28
        } else {
            0.
        };
        let t = profile.then(Instant::now);
        if full
            || close
            || (0.0..=42.25).contains(&dist)
            || self.blocked != 0
            || (desired - self.desired).abs() > 0.05
        {
            self.safe = self._clamp_safe_lateral_offset(desired, f, r);
            self.desired = desired;
        }
        record(3, t);
        let mut safe = self.safe;
        if self.avoid > 0. {
            self.avoid -= dt;
            if self._is_lateral_position_clear(self.avoid_goal, f, r) {
                safe = self.avoid_goal;
            }
        }
        self.lateral_offset += (safe - self.lateral_offset) * 4.2 * dt;
        let hill = PackedFloat64Array::from(&[
            grade,
            self.climbing_grade_threshold,
            self.forced_climbing as i32 as f64,
        ]);
        let m = TrafficSpace::advance_near(
            seg,
            pos,
            vel,
            self.cruise_speed_mps,
            cap,
            dt,
            self.lateral_offset,
            self.is_heavy_vehicle(),
            hill,
            self.wait,
            self.wrong_side,
            self._yield_timer > 0.,
            bike.unwrap_or(pos),
            Vector2::new(self.width as f32, self.length as f32),
        );
        self.is_climbing = m.at("climbing").to();
        self.wait = m.at("wait").to();
        self.base_mut().set_velocity(m.at("velocity").to());
        if m.at("turn").to::<bool>() {
            self.base_mut()
                .look_at(pos + horizontal(m.at("heading").to()));
        }
        self.move_separate(profile);
        self.obstacles(f, r);
        let speed = flat(self.base().get_velocity()).length();
        self.model.update(
            if speed > 0.05 {
                speed / 0.30 * dt as f32
            } else {
                0.
            },
            m.at("brake").to(),
        );
    }
}
