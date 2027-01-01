use crate::{meshes::StaticMeshBatcher, population::Population, rules::RideRules};
use godot::{
    classes::{
        BoxShape3D, CharacterBody3D, ClassDb, CollisionShape3D, ICharacterBody3D, Os, PackedScene,
        ResourceLoader,
    },
    prelude::*,
};
use std::{
    sync::atomic::{AtomicBool, AtomicI64, Ordering::Relaxed},
    time::Instant,
};

pub(crate) static PROFILE: AtomicBool = AtomicBool::new(false);
static TICKS: AtomicI64 = AtomicI64::new(0);
static MICROS: AtomicI64 = AtomicI64::new(0);

#[derive(GodotClass)]
#[class(base=CharacterBody3D,init)]
pub(crate) struct GaliHazardAI {
    base: Base<CharacterBody3D>,
    #[var]
    kind: i32,
    #[var]
    #[init(val = 12.5)]
    trigger_distance_m: f64,
    #[var]
    #[init(val = 22.)]
    peek_distance_m: f64,
    #[var]
    #[init(val = 0.52)]
    peek_offset_m: f64,
    #[var]
    #[init(val=Vector3::RIGHT)]
    cross_direction: Vector3,
    #[var]
    #[init(val = 2.6)]
    cross_distance_m: f64,
    #[var]
    #[init(val = 1.45)]
    cow_block_distance_m: f64,
    #[var]
    #[init(val = 21.)]
    cow_block_start_m: f64,
    #[var]
    #[init(val = 0.95)]
    cow_persistent_horn_sec: f64,
    #[var]
    #[init(val = true)]
    beginner_coach_active: bool,
    #[var]
    alerted_by_horn: bool,
    #[var]
    triggered: bool,
    #[var]
    completed: bool,
    #[var]
    bike_ref: Option<Gd<Node3D>>,
    #[var]
    phase: i32,
    #[var]
    horn_persistence_progress: f64,
    #[var]
    is_sleeping: bool,
    start_pos: Vector3,
    start_rot: Vector3,
    moved: f64,
    walk: f32,
    feed: f64,
    held: f64,
    yielded: bool,
    hints: [bool; 2],
    door: Option<Gd<Node3D>>,
    model: Option<Gd<Node3D>>,
    limbs: [Option<Gd<Node3D>>; 4],
    head: Option<Gd<Node3D>>,
    debug: bool,
}
#[godot_api]
impl ICharacterBody3D for GaliHazardAI {
    fn ready(&mut self) {
        self.debug = Os::singleton().is_debug_build();
        self.base_mut().add_to_group("gali_hazard");
        self.base_mut().set_collision_layer(2);
        self.base_mut().set_collision_mask(1);
        self.remember();
    }
    fn physics_process(&mut self, dt: f64) {
        self.advance_hazard(dt);
    }
}

fn rotate_y(node: &mut Gd<Node3D>, y: f32) {
    let mut r = node.get_rotation();
    r.y = y;
    node.set_rotation(r);
}

#[godot_api]
impl GaliHazardAI {
    #[constant]
    const PEDESTRIAN: i32 = 0;
    #[constant]
    const STRAY_COW: i32 = 1;
    #[constant]
    const STRAY_DOG: i32 = 2;
    #[constant]
    const CAR_DOOR: i32 = 3;
    #[constant]
    const IDLE: i32 = 0;
    #[constant]
    const PEEKING: i32 = 1;
    #[constant]
    const BLOCKING: i32 = 2;
    #[constant]
    const DARTING: i32 = 3;
    #[constant]
    const YIELDING: i32 = 4;
    #[constant]
    const HOLDING: i32 = 5;
    #[constant]
    const COMPLETED: i32 = 6;

    #[signal]
    fn hazard_evaded_safely(hazard_name: GString);
    #[signal]
    fn hazard_surprise_triggered(hazard_name: GString);

    #[func]
    pub(crate) fn profile(enabled: bool) {
        PROFILE.store(enabled, Relaxed);
    }
    #[func]
    pub(crate) fn profile_us() -> i64 {
        MICROS.load(Relaxed)
    }
    #[func]
    pub(crate) fn profile_ticks() -> i64 {
        TICKS.load(Relaxed)
    }
    #[func]
    pub(crate) fn reset_profile() {
        MICROS.store(0, Relaxed);
        TICKS.store(0, Relaxed);
    }

    fn remember(&mut self) {
        let (p, r) = if self.base().is_inside_tree() {
            (
                self.base().get_global_position(),
                self.base().get_global_rotation(),
            )
        } else {
            (self.base().get_position(), self.base().get_rotation())
        };
        self.start_pos = p;
        self.start_rot = r;
    }
    fn clear_state(&mut self) {
        self.alerted_by_horn = false;
        self.triggered = false;
        self.completed = false;
        self.phase = Self::IDLE;
        self.horn_persistence_progress = 0.;
        self.moved = 0.;
        self.walk = 0.;
        self.feed = 0.;
        self.held = 0.;
        self.yielded = false;
        self.hints = [false; 2];
    }
    #[func]
    fn reset_to_start(&mut self) {
        let (p, r) = (self.start_pos, self.start_rot);
        if self.base().is_inside_tree() {
            self.base_mut().set_global_position(p);
            self.base_mut().set_global_rotation(r);
        } else {
            self.base_mut().set_position(p);
            self.base_mut().set_rotation(r);
        }
        self.base_mut().set_velocity(Vector3::ZERO);
        self.clear_state();
        for n in [&mut self.door, &mut self.model, &mut self.head]
            .into_iter()
            .flatten()
        {
            rotate_y(n, 0.);
        }
        for limb in self.limbs.iter_mut().flatten() {
            let mut r = limb.get_rotation();
            r.x = 0.;
            limb.set_rotation(r);
        }
    }
    #[func]
    fn setup_hazard(
        &mut self,
        scene: Option<Gd<PackedScene>>,
        kind: i32,
        dir: Vector3,
        bike: Option<Gd<Node3D>>,
    ) {
        self.kind = kind;
        self.bike_ref = bike;
        self.cross_direction = if dir.length_squared() > 0.0001 {
            dir.normalized()
        } else {
            Vector3::RIGHT
        };
        self.remember();
        self.clear_state();
        let size = match kind {
            Self::STRAY_COW => Vector3::new(0.7, 1.35, 1.65),
            Self::STRAY_DOG => Vector3::new(0.35, 0.55, 0.75),
            Self::CAR_DOOR => Vector3::new(0.85, 1.25, 1.),
            _ => Vector3::new(0.45, 1.65, 0.45),
        };
        let mut shape = BoxShape3D::new_gd();
        shape.set_size(size);
        let mut col = CollisionShape3D::new_alloc();
        col.set_shape(&shape);
        col.set_position(Vector3::UP * size.y * 0.5);
        self.base_mut().add_child(&col);
        if let Some(inst) = scene.and_then(|s| s.instantiate()) {
            self.base_mut().add_child(&inst);
            let model = inst.cast::<Node3D>();
            let find = |key: &str| {
                model
                    .find_child_ex(key)
                    .owned(false)
                    .done()
                    .and_then(|n| n.try_cast::<Node3D>().ok())
            };
            if kind == Self::CAR_DOOR {
                self.door = find("RightFrontDoor");
            } else if StaticMeshBatcher::merge_subtree_into_single_mesh(
                Some(model.clone()),
                format!("haz|{kind}").as_str().into(),
                false,
                85.,
                1,
            )
            .is_none()
            {
                self.limbs = ["Leg_L", "Leg_R", "Arm_L", "Arm_R"].map(find);
                self.head = find("Head");
            }
            self.model = Some(model);
        }
        if kind != Self::CAR_DOOR {
            self.shadow(size);
        }
    }
    fn shadow(&mut self, size: Vector3) {
        if self.base().get_node_or_null("ContactShadow").is_some() {
            return;
        }
        let dims = Vector2::new((size.x * 1.85).max(0.85), (size.z * 1.65).max(0.85));
        contact_shadow(&mut self.to_gd().upcast(), dims, true);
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
        if sleep {
            self.base_mut().set_velocity(Vector3::ZERO);
        }
    }
    #[func]
    fn notify_horn(&mut self, pos: Vector3) -> bool {
        if self.is_sleeping || self.completed {
            return false;
        }
        let d = self.base().get_global_position().distance_to(pos);
        match Population::warning(
            d as f64,
            self.kind == Self::STRAY_COW,
            self.yielded,
            self.triggered,
        ) {
            1 => self.feed = 0.28,
            2 => {
                self.alerted_by_horn = true;
                if matches!(self.phase, Self::PEEKING | Self::IDLE) {
                    self.phase = Self::HOLDING;
                }
                return true;
            }
            _ => {}
        }
        false
    }
    fn hint(&mut self, bike: &mut Gd<Node3D>, i: usize) {
        if self.hints[i] || !self.beginner_coach_active {
            return;
        }
        if bike.has_meta("beginner_coach_enabled") {
            if !bike.get_meta("beginner_coach_enabled").to::<bool>() {
                return;
            }
        } else if self.base().is_inside_tree()
            && self
                .base()
                .get_tree()
                .get_current_scene()
                .is_some_and(|s| s.get("_coach_enabled").try_to::<bool>().ok() == Some(false))
        {
            return;
        }
        self.hints[i] = true;
        let (key, msg) = if i == 0 {
            (
                "cow_blocking_gali",
                "Stray cow blocking half the gali! Hold Horn persistently to nudge it aside.",
            )
        } else {
            (
                "cow_horn_yield",
                "Persistent horn worked! Stray cow is clearing the gali.",
            )
        };
        bike.emit_signal("coach_feedback", &[key.to_variant(), msg.to_variant()]);
    }
    #[func]
    fn advance_hazard(&mut self, dt: f64) {
        if self.is_sleeping || self.completed {
            return;
        }
        let Some(bike) = self.bike_ref.as_ref().filter(|b| b.is_instance_valid()).cloned() else {
            return;
        };
        let start = (self.debug || PROFILE.load(Relaxed)).then(Instant::now);
        self.advance(dt, bike);
        if let Some(t) = start {
            MICROS.fetch_add(t.elapsed().as_micros() as i64, Relaxed);
            TICKS.fetch_add(1, Relaxed);
        }
    }
    fn advance(&mut self, dt: f64, mut bike: Gd<Node3D>) {
        let pos = bike.get_global_position();
        if bike.get("horn_pressed").to::<bool>() {
            self.notify_horn(pos);
        }
        let dist = self.base().get_global_position().distance_to(pos) as f64;
        let cow = self.kind == Self::STRAY_COW;
        let door = self.kind == Self::CAR_DOOR;
        if cow && !self.yielded && (self.feed > 0. || self.held > 0.) {
            let v = RideRules::horn(self.feed, self.held, self.cow_persistent_horn_sec, dt);
            self.feed = v[0];
            self.held = v[1];
            self.horn_persistence_progress = v[2];
            if v[3] != 0. {
                self.yielded = true;
                self.alerted_by_horn = true;
                self.phase = Self::YIELDING;
                self.hint(&mut bike, 1);
            }
        }
        let event = Population::hazard(
            self.phase,
            cow,
            door,
            self.triggered,
            self.alerted_by_horn,
            self.yielded,
            dist,
            self.peek_distance_m,
            self.trigger_distance_m,
            self.cow_block_start_m,
        );
        if self.phase != Self::BLOCKING && event.x == Self::BLOCKING {
            self.hint(&mut bike, 0);
        }
        self.phase = event.x;
        if event.y != 0 {
            self.triggered = true;
            let signal = if event.y > 0 {
                "hazard_evaded_safely"
            } else {
                "hazard_surprise_triggered"
            };
            let name = self.base().get_name().to_string();
            self.base_mut().emit_signal(signal, &[name.to_variant()]);
        }
        if door {
            if self.triggered {
                self.completed = if let Some(p) = self.door.as_mut() {
                    let target = if self.alerted_by_horn { 0.25 } else { 1.15 };
                    let y = p.get_rotation().y.lerp(target, 6.5 * dt as f32);
                    rotate_y(p, y);
                    (y - target).abs() < 0.03
                } else {
                    dist > self.trigger_distance_m + 6.
                };
                if self.completed {
                    self.phase = Self::COMPLETED;
                }
            }
            return;
        }
        let m = if cow {
            RideRules::cow(
                self.phase,
                dt,
                dist,
                self.trigger_distance_m,
                self.triggered,
                self.moved,
                self.cow_block_distance_m.min(self.cross_distance_m),
            )
        } else {
            RideRules::crossing(
                self.phase,
                self.kind == Self::STRAY_DOG,
                dt,
                dist,
                self.trigger_distance_m,
                self.triggered,
                self.moved,
                self.cross_distance_m,
                self.peek_offset_m,
            )
        };
        if cow && let Some(model) = self.model.as_mut() {
            let blocked = self.phase == Self::BLOCKING && m[0] == 0.;
            if blocked || matches!(self.phase, Self::YIELDING | Self::HOLDING) {
                let y = if blocked && self.horn_persistence_progress > 0.05 {
                    0.
                } else {
                    model.get_rotation().y.lerp(0., 6. * dt as f32)
                };
                rotate_y(model, y);
            }
        }
        self.moved = m[1];
        self.phase = m[2] as i32;
        self.completed = self.phase == Self::COMPLETED;
        let velocity = self.cross_direction * m[0] as f32;
        self.base_mut().set_velocity(velocity);
        if m[0] != 0. && (cow || !self.completed) {
            self.face(self.cross_direction * m[0].signum() as f32);
            self.base_mut().move_and_slide();
        } else if !cow && self.phase == Self::PEEKING {
            let mut dir = pos - self.base().get_global_position();
            dir.y = 0.;
            if dir.length_squared() > 0.04 {
                self.face(dir);
            }
        }
        if !cow {
            self.animate(dt as f32);
        }
    }
    fn face(&mut self, mut dir: Vector3) {
        dir.y = 0.;
        if !self.base().is_inside_tree() || dir.length_squared() < 0.0001 {
            return;
        }
        let target = self.base().get_global_position() + dir.normalized();
        self.base_mut().look_at(target);
    }
    fn animate(&mut self, dt: f32) {
        let v = self.base().get_velocity();
        let speed = Vector2::new(v.x, v.z).length();
        let walking = speed > 0.15;
        self.walk += dt
            * if walking {
                (speed * 3.8).clamp(3.5, 11.)
            } else {
                1.8
            };
        let swing = self.walk.sin() * 0.48;
        for (limb, mult) in self.limbs.iter_mut().zip([1., -1., -0.72, 0.72]) {
            if let Some(l) = limb {
                let mut r = l.get_rotation();
                r.x = if walking {
                    swing * mult
                } else {
                    r.x.lerp(0., 8. * dt)
                };
                l.set_rotation(r);
            }
        }
        if !walking && let Some(head) = self.head.as_mut() {
            rotate_y(head, (self.walk * 0.7).sin() * 0.18);
        }
    }
}

pub(crate) fn contact_shadow(parent: &mut Gd<Node3D>, size: Vector2, double: bool) {
    let path = "res://assets/textures/pbr/contact_shadow.png";
    let mut loader = ResourceLoader::singleton();
    if !loader.exists(path) {
        return;
    }
    let db = ClassDb::singleton();
    let mut mat = db.instantiate("StandardMaterial3D").to::<Gd<Resource>>();
    mat.set("albedo_texture", &loader.load(path).to_variant());
    for (key, value) in [
        ("transparency", 1),
        ("shading_mode", 0),
        ("cull_mode", if double { 2 } else { 0 }),
    ] {
        mat.set(key, &value.to_variant());
    }
    let mut plane = db.instantiate("PlaneMesh").to::<Gd<Resource>>();
    plane.set("size", &size.to_variant());
    plane.set("material", &mat.to_variant());
    let mut shadow = db.instantiate("MeshInstance3D").to::<Gd<Node3D>>();
    shadow.set_name("ContactShadow");
    shadow.set("mesh", &plane.to_variant());
    shadow.set_position(Vector3::UP * 0.025);
    shadow.set("cast_shadow", &0.to_variant());
    parent.add_child(&shadow);
}
