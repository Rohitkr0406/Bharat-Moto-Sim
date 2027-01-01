use crate::{hazard::GaliHazardAI, population::Population, traffic::TrafficSpace};
use godot::{
    classes::{Engine, Os, Time},
    prelude::*,
};
use std::{
    sync::atomic::{AtomicI64, Ordering::Relaxed},
    time::Instant,
};

type Car = Gd<crate::vehicle::TrafficAgent>;
static FRAMES: AtomicI64 = AtomicI64::new(0);
static MICROS: AtomicI64 = AtomicI64::new(0);
#[derive(Default)]
struct Cooldowns {
    horn: f64,
    beam: f64,
    blind: f64,
    pass: f64,
    wrong: f64,
    clean: f64,
}
impl Cooldowns {
    fn step(&mut self, dt: f64) {
        for t in [
            &mut self.horn,
            &mut self.beam,
            &mut self.blind,
            &mut self.pass,
            &mut self.wrong,
            &mut self.clean,
        ] {
            *t = (*t - dt).max(0.);
        }
    }
}
fn forward(mut f: Vector3) -> Vector3 {
    f.y = 0.;
    if f.length_squared() < 0.001 {
        Vector3::FORWARD
    } else {
        f.normalized()
    }
}
fn coach(bike: &mut Gd<Node3D>, code: &str, msg: &str) {
    bike.emit_signal("coach_feedback", &[code.to_variant(), msg.to_variant()]);
}
fn sleeping(node: &Object) -> bool {
    node.get("is_sleeping").to()
}

#[derive(GodotClass)]
#[class(base=Node,init)]
pub(crate) struct TrafficDirector {
    base: Base<Node>,
    #[var]
    bike_body: Option<Gd<Node3D>>,
    #[var]
    agents: Array<Car>,
    #[var]
    hazards: Array<Gd<GaliHazardAI>>,
    #[var]
    #[init(val = true)]
    use_spatial_grid: bool,
    space: Option<Gd<TrafficSpace>>,
    indexed: Vec<Car>,
    positions: PackedVector3Array,
    frame: Option<u64>,
    sleep_timer: f64,
    candidate: Option<Car>,
    signaled: bool,
    high: bool,
    #[init(val=-10.)]
    last: f64,
    cd: Cooldowns,
    debug: bool,
}
#[godot_api]
impl INode for TrafficDirector {
    fn ready(&mut self) {
        self.base_mut().set_physics_process_priority(-10);
        self.debug = Os::singleton().is_debug_build();
    }
    fn physics_process(&mut self, _dt: f64) {
        if self.use_spatial_grid {
            self.rebuild_spatial_grid();
        }
    }
    fn process(&mut self, dt: f64) {
        self.advance_traffic(dt);
    }
}

#[godot_api]
impl TrafficDirector {
    #[func]
    fn advance_traffic(&mut self, dt: f64) {
        let Some(mut bike) = self.bike_body.as_ref().filter(|b| b.is_instance_valid()).cloned() else {
            return;
        };
        let start = (self.debug || crate::hazard::PROFILE.load(Relaxed)).then(Instant::now);
        self.cd.step(dt);
        self.sleep_timer += dt;
        if self.sleep_timer >= 0.25 {
            self.sleep_timer = 0.;
            self.update_sleep_states(false);
        }
        let pos = bike.get_global_position();
        let fwd = forward(-bike.get_global_transform().basis.col_c());
        let now = Time::singleton().get_ticks_msec() as f64 * 0.001;
        let high = bike.get("headlight_high_beam").to::<bool>();
        let edge = high && !self.high;
        self.high = high;
        let horn = bike.get("horn_pressed").to::<bool>() && self.cd.horn <= 0.;
        if horn || edge || (high && self.cd.beam <= 0.) {
            if horn {
                self.cd.horn = 0.25;
            } else {
                self.cd.beam = 0.45;
            }
            self.last = now;
            for mut a in self.get_active_agents().iter_shared() {
                if !sleeping(&a) {
                    // A signal can synchronously query peers for a safe lateral move.
                    let _guard = self.base_mut();
                    a.call(
                        "notify_player_signal",
                        &[
                            pos.to_variant(),
                            fwd.to_variant(),
                            horn.to_variant(),
                            high.to_variant(),
                        ],
                    );
                }
            }
            if horn {
                for mut h in self.hazards.iter_shared().filter(|h| h.is_instance_valid()) {
                    if !sleeping(&h) {
                        h.call("notify_horn", &[pos.to_variant()]);
                    }
                }
            }
        }
        self.monitor(&mut bike, pos, fwd, now - self.last <= 2.4);
        if let Some(t) = start {
            MICROS.fetch_add(t.elapsed().as_micros() as i64, Relaxed);
            FRAMES.fetch_add(1, Relaxed);
        }
    }
    #[constant]
    const SLEEP_DIST_M: i32 = 400;
    #[constant]
    const WAKE_DIST_M: i32 = 350;
    #[constant]
    const GRID_CELL_SIZE: i32 = 24;
    #[signal]
    fn blindspot_warning(agent: Car, zone: GString);
    #[signal]
    fn overtake_clearance_changed(is_clear: bool, details: VarDictionary);
    #[func]
    pub(crate) fn profile_us() -> i64 {
        MICROS.load(Relaxed)
    }
    #[func]
    fn profile_frames() -> i64 {
        FRAMES.load(Relaxed)
    }
    #[func]
    pub(crate) fn reset_prof_counters() {
        crate::vehicle::TrafficAgent::reset_profile();
        crate::life::CityLifeDirector::reset_profile();
        GaliHazardAI::reset_profile();
        MICROS.store(0, Relaxed);
        FRAMES.store(0, Relaxed);
    }
    #[func]
    fn register_agent(&mut self, a: Option<Car>) {
        if let Some(mut a) = a {
            if !self.agents.contains(&a) {
                self.agents.push(&a);
            }
            a.call("set_director", &[self.to_gd().to_variant()]);
            self.frame = None;
        }
    }
    #[func]
    fn unregister_agent(&mut self, a: Option<Car>) {
        if let Some(mut a) = a {
            self.agents.erase(&a);
            if self.candidate.as_ref() == Some(&a) {
                self.clear_candidate();
            }
            a.call("set_director", &[Variant::nil()]);
            self.frame = None;
        }
    }
    #[func]
    fn register_hazard(&mut self, h: Option<Gd<GaliHazardAI>>) {
        if let Some(mut h) = h
            && !self.hazards.contains(&h)
        {
            self.hazards.push(&h);
            for (signal, method) in [
                ("hazard_evaded_safely", "evaded"),
                ("hazard_surprise_triggered", "surprise"),
            ] {
                let cb = self.to_gd().callable(method);
                if !h.is_connected(signal, &cb) {
                    h.connect(signal, &cb);
                }
            }
        }
    }
    fn clear_candidate(&mut self) {
        self.candidate = None;
        self.signaled = false;
    }
    #[func]
    fn clear_all(&mut self) {
        self.agents.clear();
        self.hazards.clear();
        self.clear_candidate();
        self.indexed.clear();
        self.positions.clear();
        self.frame = None;
    }
    #[func]
    fn reset_all(&mut self) {
        self.cd = Cooldowns::default();
        self.high = false;
        self.last = -10.;
        self.sleep_timer = 0.;
        self.clear_candidate();
        self.prune();
        self.frame = None;
        for mut a in self.agents.iter_shared() {
            a.call("reset_to_start", &[]);
        }
        for mut h in self.hazards.iter_shared() {
            h.call("reset_to_start", &[]);
        }
    }
    fn prune(&mut self) {
        for i in (0..self.agents.len()).rev() {
            if !self.agents.at(i).is_instance_valid() {
                self.agents.remove(i);
                self.frame = None;
            }
        }
        for i in (0..self.hazards.len()).rev() {
            if !self.hazards.at(i).is_instance_valid() {
                self.hazards.remove(i);
            }
        }
    }
    #[func]
    fn get_sleep_counts(&mut self) -> VarDictionary {
        self.prune();
        let mut result = VarDictionary::new();
        result.set("agents_total", self.agents.len() as i64);
        result.set("hazards_total", self.hazards.len() as i64);
        result.set(
            "agents_sleeping",
            self.agents.iter_shared().filter(|a| sleeping(a)).count() as i64,
        );
        result.set(
            "hazards_sleeping",
            self.hazards.iter_shared().filter(|a| sleeping(a)).count() as i64,
        );
        result
    }
    #[func]
    fn get_active_agents(&mut self) -> Array<Car> {
        self.prune();
        self.agents.clone()
    }
    #[func]
    fn rebuild_spatial_grid(&mut self) {
        self.prune();
        self.indexed.clear();
        self.positions.clear();
        for i in (0..self.agents.len()).rev() {
            let a = self.agents.at(i);
            if a.is_inside_tree() {
                self.positions.push(a.get_global_position());
                self.indexed.push(a);
            }
        }
        self.space
            .get_or_insert_with(TrafficSpace::new_gd)
            .bind_mut()
            .rebuild(self.positions.clone(), 1. / Self::GRID_CELL_SIZE as f64);
        self.frame = Some(Engine::singleton().get_physics_frames());
    }
    #[func]
    fn fill_peers_in_radius(&mut self, pos: Vector3, radius: f64, mut out: Array<Car>) {
        out.clear();
        for a in self.peers_in_radius(pos, radius).iter_shared() {
            out.push(&a);
        }
    }
    pub(crate) fn peers_in_radius(&mut self, pos: Vector3, radius: f64) -> Array<Car> {
        if !self.use_spatial_grid {
            return self.get_active_agents();
        }
        if self.frame != Some(Engine::singleton().get_physics_frames()) {
            self.rebuild_spatial_grid();
        }
        let mut result = Array::new();
        for &i in self
            .space
            .as_ref()
            .unwrap()
            .bind()
            .nearby(pos, radius)
            .as_slice()
        {
            result.push(&self.indexed[i as usize]);
        }
        result
    }
    #[func]
    fn update_sleep_states(&mut self, #[opt(default = false)] force: bool) {
        let Some(b) = self.bike_body.as_ref().filter(|b| b.is_instance_valid()) else {
            return;
        };
        let pos = b.get_global_position();
        self.prune();
        for mut n in self
            .agents
            .iter_shared()
            .map(|a| a.upcast::<Node3D>())
            .chain(self.hazards.iter_shared().map(|h| h.upcast::<Node3D>()))
        {
            if !n.is_inside_tree() {
                continue;
            }
            let d = n.get_global_position().distance_squared_to(pos);
            let inactive = if !n.is_class("GaliHazardAI")
                && let Ok(stream) = n.get("stream").try_to::<Gd<Node>>()
                && stream.is_instance_valid()
            {
                let p = n.get_position();
                let side = crate::chunks::PatnaStream::SIDE_METRES as f32;
                let k = Vector2i::new((p.x / side).floor() as i32, (p.z / side).floor() as i32);
                stream.get("records").to::<VarDictionary>().contains_key(k)
                    && !stream.get("active").to::<VarDictionary>().contains_key(k)
            } else {
                false
            };
            let sleep = inactive || d > (Self::SLEEP_DIST_M * Self::SLEEP_DIST_M) as f32;
            if force
                || inactive
                || (!sleeping(&n) && sleep)
                || (sleeping(&n) && d < (Self::WAKE_DIST_M * Self::WAKE_DIST_M) as f32)
            {
                n.call("set_sleeping", &[sleep.to_variant()]);
            }
        }
        if self
            .candidate
            .as_ref()
            .is_some_and(|a| !a.is_instance_valid() || sleeping(a))
        {
            self.clear_candidate();
        }
    }
    #[func]
    fn check_overtaking_clearance(
        &mut self,
        pos: Vector3,
        dir: Vector3,
        #[opt(default = 1.)] side: f64,
        #[opt(default = 45.)] range: f64,
        #[opt(default = 2.6)] width: f64,
    ) -> VarDictionary {
        let fwd = forward(dir);
        let right = fwd.cross(Vector3::UP).normalized();
        let center = if side >= 0. { width } else { -width };
        let mut closest = range + 20.;
        let mut blocker = None;
        let mut oncoming = false;
        let mut reason = String::from("ok");
        for mut a in self.get_active_agents().iter_shared() {
            if sleeping(&a) {
                continue;
            }
            let kind = a.get("vehicle_type").to::<GString>().to_string();
            if kind == "parked_scooter" {
                continue;
            }
            let rel = a.get_global_position() - pos;
            let d = rel.dot(fwd) as f64;
            let opposite = a.get("wrong_side").to::<bool>()
                || a.call("get_forward_dir", &[]).to::<Vector3>().dot(fwd) < -0.45;
            if d < -(a.call("get_half_length", &[]).to::<f64>() + 3.)
                || d > range + if opposite { 14. } else { 0. }
            {
                continue;
            }
            if d < closest
                && (rel.dot(right) as f64 - center).abs()
                    < a.call("get_half_width", &[]).to::<f64>() + 1.15
            {
                closest = d;
                blocker = Some(a);
                oncoming = opposite;
                let name = kind.replace('_', " ");
                reason = if opposite {
                    format!("Oncoming {name}")
                } else {
                    format!("Vehicle ({name})")
                };
            }
        }
        let mut result = VarDictionary::new();
        result.set("clear", blocker.is_none());
        result.set("distance", if blocker.is_some() { closest } else { range });
        result.set("blocker", &blocker.to_variant());
        result.set("is_oncoming", oncoming);
        result.set("reason", reason.as_str());
        result
    }
    fn monitor(&mut self, bike: &mut Gd<Node3D>, pos: Vector3, fwd: Vector3, recent: bool) {
        let right = fwd.cross(Vector3::UP).normalized();
        let speed = bike.get("speed_mps").to::<f64>();
        let left = bike.get("left_indicator_on").to::<bool>();
        let turn = bike.get("right_indicator_on").to::<bool>();
        let signaling = left || turn || self.high;
        for mut a in self.get_active_agents().iter_shared() {
            if sleeping(&a) {
                continue;
            }
            let mut rel = a.get_global_position() - pos;
            rel.y = 0.;
            let v = a.get_velocity();
            let zone = a.get("current_blindspot_zone").to::<GString>().to_string();
            let flags = Population::coach(
                rel,
                fwd,
                right,
                a.call("get_forward_dir", &[]).to::<Vector3>().dot(fwd) as f64,
                a.call("get_half_width", &[]).to(),
                Vector2::new(v.x, v.z).length() as f64,
                speed,
                a.call("is_heavy_vehicle", &[]).to(),
                a.get("vehicle_type").to::<GString>() == "parked_scooter",
                a.get("wrong_side").to(),
                a.get("blindspot_dwell_sec").to(),
                !zone.is_empty(),
                recent,
            );
            if flags & 1 != 0 && self.cd.blind <= 0. {
                self.cd.blind = 6.5;
                self.base_mut()
                    .emit_signal("blindspot_warning", &[a.to_variant(), zone.to_variant()]);
                let msg = if zone == "rear" {
                    "Heavy vehicle rear blindspot! Drop back or shift to check mirrors before overtaking.".to_string()
                } else {
                    format!(
                        "Truck {zone} blindspot! Don't linger beside heavy vehicles — pass decisively or drop back."
                    )
                };
                coach(bike, "truck_blindspot", &msg);
            }
            if flags & 2 != 0 && self.cd.wrong <= 0. {
                self.cd.wrong = 8.;
                coach(
                    bike,
                    "wrong_side_ahead",
                    "Wrong-side two-wheeler flashing headlights ahead! Ease throttle & keep safe clearance.",
                );
            }
            if flags & 4 != 0 {
                self.candidate = Some(a);
                self.signaled = signaling || recent;
            }
        }
        let Some(a) = self.candidate.as_ref().filter(|a| a.is_instance_valid()).cloned() else {
            return;
        };
        let mut rel = a.get_global_position() - pos;
        rel.y = 0.;
        let state = Population::pass_state(
            rel,
            fwd,
            right,
            bike.get("speed_kmh").to(),
            left,
            turn,
            self.high,
            bike.get("has_crashed").to(),
        );
        if signaling {
            self.signaled = true;
            if state.x != 0 {
                let data = self.check_overtaking_clearance(pos, fwd, state.x as f64, 42., 2.6);
                if !data.at("clear").to::<bool>()
                    && data.at("blocker") != a.to_variant()
                    && self.cd.pass <= 0.
                {
                    self.cd.pass = 4.5;
                    self.base_mut().emit_signal(
                        "overtake_clearance_changed",
                        &[false.to_variant(), data.to_variant()],
                    );
                    let reason = data.at("reason").to::<GString>();
                    let dist = data.at("distance").to::<f64>().max(1.);
                    coach(
                        bike,
                        "unsafe_overtake",
                        &format!(
                            "Unsafe overtake! {reason} {dist:.0}m ahead — hold lane & check mirrors."
                        ),
                    );
                }
            }
        }
        if state.y > 0 && self.signaled && self.cd.clean <= 0. {
            self.cd.clean = 8.;
            coach(
                bike,
                "overtake_clean",
                "Clean overtake with safe clearance & signal!",
            );
        }
        if state.y != 0 {
            self.clear_candidate();
        }
    }
    #[func]
    fn evaded(&self, _name: GString) {
        if let Some(mut bike) = self.bike_body.as_ref().filter(|b| b.is_instance_valid()).cloned() {
            coach(
                &mut bike,
                "blind_spot_horn_ok",
                "Good defensive horn! Blind-spot hazard paused safely.",
            );
        }
    }
    #[func]
    fn surprise(&self, _name: GString) {
        if let Some(mut bike) = self.bike_body.as_ref().filter(|b| b.is_instance_valid()).cloned() {
            let kmh = bike.get("speed_kmh").to::<f64>();
            if kmh > 18. {
                coach(
                    &mut bike,
                    "blind_spot_surprise",
                    "Sudden pop-out! Brake progressively (70% Front + 30% Rear) & pull Clutch!",
                );
                let mut detail = VarDictionary::new();
                detail.set("speed_kmh", kmh);
                bike.emit_signal(
                    "riding_fault",
                    &["blind_spot_no_horn".to_variant(), detail.to_variant()],
                );
            }
        }
    }
}
