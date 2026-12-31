#![allow(non_snake_case)]
use crate::{
    chassis::Chassis,
    dynamics::BikeMath,
    powertrain::{BikeConfig, transmission::RideTransmission},
};
use godot::{
    classes::{BoxShape3D, CollisionShape3D, IRigidBody3D, RayCast3D, RigidBody3D},
    prelude::*,
};
fn planar(v: Vector3, fallback: Vector3) -> Vector3 {
    let flat = Vector3::new(v.x, 0., v.z);
    if flat.length_squared() < 0.001 {
        fallback
    } else {
        flat.normalized()
    }
}
fn data(values: &[(&str, Variant)]) -> VarDictionary {
    let mut out = VarDictionary::new();
    for (k, v) in values {
        out.set(*k, v);
    }
    out
}
#[derive(GodotClass)]
#[class(base=RigidBody3D)]
struct MotorcycleBody {
    base: Base<RigidBody3D>,
    #[var]
    use_native: bool,
    #[var]
    config: Option<Gd<BikeConfig>>,
    #[var]
    drivetrain: Option<Gd<RideTransmission>>,
    #[var]
    front_ray: Option<Gd<RayCast3D>>,
    #[var]
    rear_ray: Option<Gd<RayCast3D>>,
    #[var]
    steer_input: f64,
    #[var]
    throttle_input: f64,
    #[var]
    front_brake_input: f64,
    #[var]
    rear_brake_input: f64,
    #[var]
    clutch_lever_input: f64,
    #[var]
    reverse_walk_input: bool,
    #[var]
    left_indicator_on: bool,
    #[var]
    right_indicator_on: bool,
    #[var]
    headlight_high_beam: bool,
    #[var]
    horn_pressed: bool,
    #[var]
    speed_mps: f64,
    #[var]
    speed_kmh: f64,
    #[var]
    forward_speed_mps: f64,
    #[var]
    lean_angle_deg: f64,
    #[var]
    target_lean_deg: f64,
    #[var]
    steer_angle_deg: f64,
    #[var]
    fork_compression: f64,
    #[var]
    rear_compression: f64,
    #[var]
    front_wheel_spin_rad: f64,
    #[var]
    rear_wheel_spin_rad: f64,
    #[var]
    front_grounded: bool,
    #[var]
    rear_grounded: bool,
    #[var]
    current_surface: GString,
    #[var]
    road_grade_rad: f64,
    #[var]
    front_skid: bool,
    #[var]
    rear_skid: bool,
    #[var]
    periscoping_active: bool,
    #[var]
    foot_down_active: bool,
    #[var]
    walking_backward: bool,
    #[var]
    walk_step_phase: f64,
    #[var]
    tip_over_risk: f64,
    #[var]
    has_crashed: bool,
    #[var]
    pre_turn_speed_warning: bool,
    #[var]
    rear_drag_stability_active: bool,
    #[var]
    hill_hold_active: bool,
    #[var]
    peg_scrape_active: bool,
    #[var]
    kick_sweep_progress: f64,
    _kick_sweep_timer: f64,
    _prev_in_bite: bool,
    _last_stall_emitted: GString,
    _indicator_timer: f64,
    #[var]
    indicator_blink_state: bool,
    _last_speed_breaker_time: f64,
    _sim_time: f64,
    _feedback_cooldowns: VarDictionary,
    _last_chirp_count: i32,
    _chirp_skid_timer: f64,
    _gravel_spin_timer: f64,
    _prev_throttle_input: f64,
    _was_shift_grind: bool,
    _last_shift_grind_count: i32,
    _last_collision_time: f64,
    _impact_timer: f64,
    _impact_yaw_vel: f64,
    _last_safe_transform: Transform3D,
    _has_safe_transform: bool,
}
#[godot_api]
impl IRigidBody3D for MotorcycleBody {
    fn init(base: Base<RigidBody3D>) -> Self {
        // The editor inspects default properties without a live physics world.
        let config =
            (!godot::classes::Engine::singleton().is_editor_hint()).then(BikeConfig::new_gd);
        let drivetrain = config.clone().map(RideTransmission::create);
        Self {
            base,
            config,
            drivetrain,
            use_native: true,
            front_ray: None,
            rear_ray: None,
            steer_input: Default::default(),
            throttle_input: Default::default(),
            front_brake_input: Default::default(),
            rear_brake_input: Default::default(),
            clutch_lever_input: Default::default(),
            reverse_walk_input: Default::default(),
            left_indicator_on: Default::default(),
            right_indicator_on: Default::default(),
            headlight_high_beam: Default::default(),
            horn_pressed: Default::default(),
            speed_mps: Default::default(),
            speed_kmh: Default::default(),
            forward_speed_mps: Default::default(),
            lean_angle_deg: Default::default(),
            target_lean_deg: Default::default(),
            steer_angle_deg: Default::default(),
            fork_compression: Default::default(),
            rear_compression: Default::default(),
            front_wheel_spin_rad: Default::default(),
            rear_wheel_spin_rad: Default::default(),
            front_grounded: Default::default(),
            rear_grounded: Default::default(),
            current_surface: "asphalt".into(),
            road_grade_rad: Default::default(),
            front_skid: Default::default(),
            rear_skid: Default::default(),
            periscoping_active: Default::default(),
            foot_down_active: Default::default(),
            walking_backward: Default::default(),
            walk_step_phase: Default::default(),
            tip_over_risk: Default::default(),
            has_crashed: Default::default(),
            pre_turn_speed_warning: Default::default(),
            rear_drag_stability_active: Default::default(),
            hill_hold_active: Default::default(),
            peg_scrape_active: Default::default(),
            kick_sweep_progress: Default::default(),
            _kick_sweep_timer: Default::default(),
            _prev_in_bite: Default::default(),
            _last_stall_emitted: Default::default(),
            _indicator_timer: Default::default(),
            indicator_blink_state: Default::default(),
            _last_speed_breaker_time: -10.,
            _sim_time: Default::default(),
            _feedback_cooldowns: Default::default(),
            _last_chirp_count: Default::default(),
            _chirp_skid_timer: Default::default(),
            _gravel_spin_timer: Default::default(),
            _prev_throttle_input: Default::default(),
            _was_shift_grind: Default::default(),
            _last_shift_grind_count: Default::default(),
            _last_collision_time: -10.,
            _impact_timer: Default::default(),
            _impact_yaw_vel: Default::default(),
            _last_safe_transform: Default::default(),
            _has_safe_transform: Default::default(),
        }
    }
    fn ready(&mut self) {
        if !self.use_native {
            self.base_mut().call("reference_ready", &[]);
            return;
        }
        self.ensure_drive();
        let mass = self.config.as_ref().unwrap().bind().total_mass_kg as f32;
        let cb = self.to_gd().callable("_on_body_entered");
        {
            let mut body = self.base_mut();
            body.set_mass(mass);
            body.set_can_sleep(false);
            body.set_angular_damp(2.5);
            body.set_linear_damp(0.05);
            for key in [
                "lock_rotation",
                "axis_lock_angular_x",
                "axis_lock_angular_z",
            ] {
                body.set(key, &false.to_variant());
            }
            body.set_collision_mask(7);
            if !body.is_connected("body_entered", &cb) {
                body.connect("body_entered", &cb);
            }
            body.set_contact_monitor(true);
            body.set_max_contacts_reported(4);
        }
        self.suspension();
    }
    fn physics_process(&mut self, dt: f64) {
        self.advance_bike(dt);
    }
}
#[godot_api]
impl MotorcycleBody {
    #[signal]
    fn drivetrain_event(event_name: GString, payload: VarDictionary);
    #[signal]
    fn coach_feedback(code: GString, message: GString);
    #[signal]
    fn riding_fault(fault_code: GString, details: VarDictionary);
    fn ensure_drive(&mut self) {
        let cfg = self.config.get_or_insert_with(BikeConfig::new_gd);
        if !self
            .drivetrain
            .as_ref()
            .is_some_and(|d| d.bind().config.as_ref() == Some(cfg))
        {
            self.drivetrain = Some(RideTransmission::create(cfg.clone()));
        }
    }
    fn transform(&self) -> Transform3D {
        if self.base().is_inside_tree() {
            self.base().get_global_transform()
        } else {
            self.base().get_transform()
        }
    }
    fn place(&mut self, t: Transform3D) {
        if self.base().is_inside_tree() {
            self.base_mut().set_global_transform(t);
        } else {
            self.base_mut().set_transform(t);
        }
    }
    fn force(&mut self, v: Vector3) {
        if self.base().is_inside_tree() {
            self.base_mut().apply_central_force(v);
        }
    }
    fn impulse(&mut self, v: Vector3) {
        if self.base().is_inside_tree() {
            self.base_mut().apply_central_impulse(v);
        }
    }
    fn ray(&mut self, name: &str, z: f32) -> Gd<RayCast3D> {
        if let Some(n) = self.base().get_node_or_null(name) {
            return n.cast();
        }
        let mut r = RayCast3D::new_alloc();
        r.set_name(name);
        r.set_position(Vector3::new(0., 0.5, z));
        r.set_target_position(Vector3::DOWN * 0.64);
        r.set_enabled(true);
        self.base_mut().add_child(&r);
        r
    }
    fn suspension(&mut self) {
        if self.base().get_node_or_null("BodyCollider").is_none() {
            let mut col = CollisionShape3D::new_alloc();
            col.set_name("BodyCollider");
            let mut shape = BoxShape3D::new_gd();
            shape.set_size(Vector3::new(0.46, 0.85, 1.55));
            col.set_shape(&shape);
            col.set_position(Vector3::UP * 0.62);
            self.base_mut().add_child(&col);
        }
        self.front_ray = Some(self.ray("FrontRay", -0.66));
        self.rear_ray = Some(self.ray("RearRay", 0.66));
    }
    fn event(&mut self, key: &str, details: VarDictionary) {
        self.base_mut().emit_signal(
            "drivetrain_event",
            &[key.to_variant(), details.to_variant()],
        );
    }
    fn fault(&mut self, key: &str, details: VarDictionary) {
        self.base_mut()
            .emit_signal("riding_fault", &[key.to_variant(), details.to_variant()]);
    }
    fn coach(&mut self, key: &str, msg: &str) {
        self.base_mut()
            .emit_signal("coach_feedback", &[key.to_variant(), msg.to_variant()]);
    }
    fn allow(&mut self, key: &str, interval: f64) -> bool {
        if self._sim_time
            - self
                ._feedback_cooldowns
                .get(key)
                .map_or(-100., |v| v.to::<f64>())
            < interval
        {
            return false;
        }
        self._feedback_cooldowns.set(key, self._sim_time);
        true
    }
    fn feedback(
        &mut self,
        key: &str,
        msg: &str,
        fault: &str,
        details: VarDictionary,
        interval: f64,
    ) {
        if self.allow(key, interval) {
            self.coach(key, msg);
            if !fault.is_empty() {
                self.fault(fault, details);
            }
        }
    }
    fn upright(&mut self) {
        self.base_mut().set_linear_velocity(Vector3::ZERO);
        self.base_mut().set_angular_velocity(Vector3::ZERO);
        self.lean_angle_deg = 0.;
        self.target_lean_deg = 0.;
        self.steer_angle_deg = 0.;
        self.front_skid = false;
        self.rear_skid = false;
        self.periscoping_active = false;
    }
    #[func]
    fn reset_bike(&mut self, t: Transform3D) {
        if !self.use_native {
            self.base_mut().call("reference_reset", &[t.to_variant()]);
            return;
        }
        self.ensure_drive();
        self.place(t);
        self.upright();
        self.fork_compression = 0.;
        self.rear_compression = 0.;
        self.foot_down_active = false;
        self.walking_backward = false;
        self.walk_step_phase = 0.;
        self.reverse_walk_input = false;
        self.has_crashed = false;
        self.tip_over_risk = 0.;
        self.pre_turn_speed_warning = false;
        self.rear_drag_stability_active = false;
        self.hill_hold_active = false;
        self.peg_scrape_active = false;
        self._sim_time = 0.;
        self._last_speed_breaker_time = -10.;
        self._feedback_cooldowns.clear();
        self._last_stall_emitted = GString::new();
        self._last_chirp_count = 0;
        self._chirp_skid_timer = 0.;
        self._gravel_spin_timer = 0.;
        self._prev_throttle_input = 0.;
        self._was_shift_grind = false;
        self._last_shift_grind_count = 0;
        self._last_collision_time = -10.;
        self._impact_timer = 0.;
        self._impact_yaw_vel = 0.;
        self._last_safe_transform = t;
        self._has_safe_transform = true;
        self.road_grade_rad = (-(t.basis.col_c().y as f64)).clamp(-0.6, 0.6).asin();
        self.drivetrain.as_mut().unwrap().bind_mut().reset();
    }
    #[func]
    fn trigger_kick_start(&mut self, velocity: f64) -> VarDictionary {
        if !self.use_native {
            return self
                .base_mut()
                .call("reference_kick", &[velocity.to_variant()])
                .to();
        }
        self.ensure_drive();
        self._kick_sweep_timer = 0.35;
        let res = self
            .drivetrain
            .as_mut()
            .unwrap()
            .bind_mut()
            .drive_kick(velocity, self.throttle_input);
        if res.get("lurch").is_some_and(|v| v.to::<bool>()) {
            self.impulse(-self.transform().basis.col_c() * 240.);
            self.coach(
                "kick_in_gear",
                "Shifted in gear! Pull clutch or shift to Neutral (N) before kick-starting.",
            );
            self.fault("kick_in_gear", data(&[]));
        } else if !res.get("started").is_some_and(|v| v.to::<bool>()) {
            let reason = res
                .get("reason")
                .map(|v| v.stringify().to_string())
                .unwrap_or_default();
            let text = match reason.as_str() {
                "ignition_off" => "Turn the Ignition Key ON first.",
                "kill_switch_off" => "Flip the red Engine Kill Switch to RUN.",
                "side_stand_in_gear" => "Retract the Side Stand before starting in gear.",
                "weak_kick" => "Kick faster! Swipe down briskly on the Kick Lever.",
                "cold_needs_throttle_blip" => {
                    "Cold engine—give 10% throttle while swiping the kick lever down!"
                }
                "flooded_throttle" => {
                    "Too much throttle flooded the engine! Keep throttle closed or ~10%."
                }
                _ => "",
            };
            if !text.is_empty() {
                self.coach(&reason, text);
            }
        }
        self.event("kick_attempt", res.clone());
        res
    }
    fn surface(&mut self) -> GString {
        let hit = [&self.rear_ray, &self.front_ray]
            .into_iter()
            .flatten()
            .find(|r| r.is_colliding())
            .and_then(|r| r.get_collider())
            .and_then(|o| o.try_cast::<Node>().ok());
        if let Some(n) = hit {
            if n.is_in_group("surface_speed_breaker") {
                if self._sim_time - self._last_speed_breaker_time > 0.45 && self.speed_kmh > 8. {
                    self._last_speed_breaker_time = self._sim_time;
                    self.impulse(Vector3::UP * (self.speed_kmh * 7.5).clamp(40., 260.) as f32);
                    self.event(
                        "speed_breaker_hit",
                        data(&[("speed_kmh", self.speed_kmh.to_variant())]),
                    );
                    if self.speed_kmh > 26. {
                        self.feedback(
                            "speed_breaker_fast",
                            "Too fast over speed-breaker! Slow down & use half-clutch.",
                            "",
                            data(&[]),
                            1.8,
                        );
                    }
                }
                return "speed_breaker".into();
            }
            if n.is_in_group("surface_gravel") {
                return "gravel".into();
            }
            if n.is_in_group("surface_wet") {
                return "wet".into();
            }
            if n.is_in_group("surface_pothole") {
                if self.speed_kmh > 22. {
                    self.event(
                        "pothole_hit",
                        data(&[("speed_kmh", self.speed_kmh.to_variant())]),
                    );
                }
                return "gravel".into();
            }
        }
        "asphalt".into()
    }
    #[func]
    fn _on_body_entered(&mut self, body: Gd<Node>) {
        if !self.use_native {
            self.base_mut()
                .call("reference_contact", &[body.to_variant()]);
            return;
        }
        let tree = self.base().is_inside_tree();
        if body.is_in_group("road_barrier") {
            if tree {
                let mut v = self.base().get_linear_velocity();
                v.y = v.y.min(0.05);
                self.base_mut().set_linear_velocity(v);
            }
            return;
        }
        if !["traffic_vehicle", "gali_hazard", "world_obstacle"]
            .iter()
            .any(|&g| body.is_in_group(g))
            || self.speed_kmh <= 4.5
            || self._sim_time - self._last_collision_time <= 0.6
        {
            return;
        }
        self._last_collision_time = self._sim_time;
        self.has_crashed = true;
        let t = self.transform();
        let f = planar(-t.basis.col_c(), Vector3::FORWARD);
        let r = planar(t.basis.col_a(), Vector3::RIGHT);
        let x = if tree {
            body.clone()
                .try_cast::<Node3D>()
                .map_or(0., |n| (n.get_global_position() - t.origin).dot(r) as f64)
        } else {
            0.
        };
        if tree {
            let v = Chassis::deflect(self.base().get_linear_velocity(), f);
            self.base_mut().set_linear_velocity(v);
        }
        let v = Chassis::collision(
            x,
            self.speed_mps,
            self.lean_angle_deg,
            self.config.as_ref().unwrap().bind().max_lean_deg,
        );
        let mass = self.base().get_mass();
        self.impulse((-f * v[0] as f32 + r * v[1] as f32) * mass);
        self._impact_timer = 0.20;
        self._impact_yaw_vel = v[2];
        self.lean_angle_deg = v[3];
        self.fault(
            "collision",
            data(&[
                ("target", body.get_name().to_variant()),
                ("speed_kmh", self.speed_kmh.to_variant()),
            ]),
        );
        self.coach(
            "collision",
            &format!(
                "Collision at {:.0} km/h! Maintain safe clearance & use horn before blind spots.",
                self.speed_kmh
            ),
        );
        self.event(
            "collision",
            data(&[("speed_kmh", self.speed_kmh.to_variant())]),
        );
    }
    fn transmission(&mut self, dt: f64, slope: Vector3, radius: f64) {
        let mut drive = self.drivetrain.clone().unwrap();
        {
            let mut d = drive.bind_mut();
            d.drive_clutch(self.clutch_lever_input);
            d.drive_step(
                dt,
                self.throttle_input,
                self.forward_speed_mps / radius,
                self.speed_mps,
                self.front_brake_input > 0.12 || self.rear_brake_input > 0.12,
                self.road_grade_rad,
            );
        }
        // Copy event state before calling listeners, which can read the drivetrain.
        let d = drive.bind();
        let bite = d.in_biting_zone;
        let lurch = d.last_lurch_impulse;
        let chirps = d.rev_mismatch_chirp_count;
        let gap = d.last_rev_mismatch_rpm_gap;
        let grinds = d.shift_grind_count;
        let grinding = d.last_event == "shift_grind_no_clutch";
        let running = d.engine_running;
        let reason = d.last_stall_reason.clone();
        let gear = d.current_gear;
        drop(d);
        let label = || drive.bind().get_gear_label();
        if bite && !self._prev_in_bite {
            self.event(
                "entered_biting_zone",
                data(&[("gear", label().to_variant())]),
            );
        }
        self._prev_in_bite = bite;
        if lurch > 0. && self.rear_grounded {
            self.impulse(slope * lurch as f32 * 65.);
        }
        if chirps > self._last_chirp_count {
            self._last_chirp_count = chirps;
            if self.rear_grounded {
                self._chirp_skid_timer = 0.18;
            }
            self.event(
                "rev_mismatch_chirp",
                data(&[
                    ("gear", label().to_variant()),
                    ("rpm_gap", gap.to_variant()),
                ]),
            );
            self.feedback(
                "rev_mismatch_chirp",
                "Rear tire chirped on downshift! Blip throttle or ease through the Biting Zone.",
                "",
                data(&[]),
                1.8,
            );
        }
        if grinds > self._last_shift_grind_count || grinding && !self._was_shift_grind {
            self._last_shift_grind_count = grinds;
            self._was_shift_grind = grinding;
            self.event(
                "shift_grind_no_clutch",
                data(&[("gear", label().to_variant())]),
            );
            self.feedback(
                "shift_grind_no_clutch",
                "Pull the Clutch lever before shifting gears!",
                "shift_without_clutch",
                data(&[("gear", gear.to_variant())]),
                1.2,
            );
        } else if !grinding {
            self._was_shift_grind = false;
        }
        if running {
            self._last_stall_emitted = GString::new();
        } else if !reason.is_empty() && reason != self._last_stall_emitted {
            self._last_stall_emitted = reason.clone();
            let key = reason.to_string();
            self.event(
                "stalled",
                data(&[
                    ("reason", reason.to_variant()),
                    ("gear", label().to_variant()),
                ]),
            );
            self.fault(
                &format!("stall_{key}"),
                data(&[("gear", gear.to_variant())]),
            );
            let text=match key.as_str(){
 "braked_without_clutch"=>"Stalled! Pull the Clutch BEFORE coming to a stop in gear.".to_string(),
 "high_gear_launch"=>format!("Stalled in {} gear! After stopping, downshift to 1st before releasing clutch.",label()),
 "clutch_dump"=>"Clutch released too fast! Pause inside the green Biting Zone and add gentle throttle.".to_string(),
 "side_stand_in_gear"=>"Engine cut off: retract the Side Stand before shifting into gear.".to_string(),
 _=>"Engine stalled! Pull clutch, ease through the Biting Zone with 15% throttle.".to_string()
 };
            self.coach(&key, &text);
        }
    }

    fn steer(&mut self, dt: f64, grip: f64, ground: bool) {
        let drive = self.drivetrain.as_ref().unwrap().bind();
        self.rear_drag_stability_active = Chassis::rear_stability(
            drive.current_gear,
            drive.in_biting_zone,
            drive.clutch_engagement,
            self.speed_kmh,
            self.rear_brake_input,
            self.front_brake_input,
        );
        drop(drive);
        let stable = self.rear_drag_stability_active;
        let steer = BikeMath::steering(
            self.speed_kmh,
            self.steer_input,
            self.config.as_ref().unwrap().bind().max_lean_deg,
            stable,
            self.lean_angle_deg,
            self.steer_angle_deg,
            dt,
        );
        self.target_lean_deg = steer[1];
        self.steer_angle_deg = steer[2];
        let warning = Chassis::turn_warning(
            self.steer_input,
            self.target_lean_deg,
            self.lean_angle_deg,
            self.speed_kmh,
            grip,
            self.front_brake_input,
        );
        self.pre_turn_speed_warning = warning != 0;
        if warning != 0 {
            self.feedback(
                "pre_turn_speed",
                &format!(
                    "Too fast ({:.0} km/h) entering sharp turn! Slow down BEFORE leaning.",
                    self.speed_kmh
                ),
                if warning == 2 {
                    "overspeed_corner_entry"
                } else {
                    ""
                },
                data(&[
                    ("speed_kmh", self.speed_kmh.to_variant()),
                    ("target_lean_deg", self.target_lean_deg.to_variant()),
                ]),
                2.4,
            );
        }
        let balance = Chassis::balance(
            PackedFloat64Array::from(&[
                self.speed_kmh,
                self.steer_input,
                self.lean_angle_deg,
                self.target_lean_deg,
                self.steer_angle_deg,
                self.front_brake_input,
                dt,
            ]),
            self.front_skid,
            self.periscoping_active,
            self.walking_backward,
            ground,
            stable,
        );
        self.target_lean_deg = balance[0];
        self.lean_angle_deg = balance[1];
        self.tip_over_risk = balance[2];
        self.foot_down_active = balance[3] != 0.;
        if balance[4] != 0. {
            self.feedback(
                "stopped_bars_turned",
                "Straighten your handlebars right before stopping so the bike doesn't tip!",
                "stopped_with_bars_turned",
                data(&[("steer_deg", self.steer_angle_deg.to_variant())]),
                2.,
            );
        }
        let lean = self.lean_angle_deg.abs();
        self.peg_scrape_active = ground && lean > 32. && self.speed_kmh > 18.;
        if self.peg_scrape_active {
            if self.allow("_peg_ev", 1.2) {
                self.event("peg_scrape", data(&[("lean_deg", lean.to_variant())]));
            }
            self.feedback(
                "peg_scrape",
                &format!(
                    "Footpeg scraping ({lean:.0}° lean)! Ease lean angle to preserve clearance."
                ),
                "",
                data(&[]),
                2.,
            );
        }
        let mut yaw = if self.forward_speed_mps.abs() > 0.25 {
            BikeMath::yaw(
                self.forward_speed_mps,
                self.speed_mps,
                self.config.as_ref().unwrap().bind().wheelbase_m,
                self.steer_angle_deg,
                self.lean_angle_deg,
                steer[0],
                grip,
                stable,
                self.periscoping_active,
                self.front_skid,
            )
        } else {
            0.
        };
        if self._impact_timer > 0. {
            yaw += self._impact_yaw_vel * (self._impact_timer / 0.20);
        }
        let mut t = self.transform();
        let angles = Chassis::attitude(
            t.basis.get_euler(),
            dt,
            yaw,
            self.rear_compression,
            self.fork_compression,
            self.road_grade_rad,
            self.lean_angle_deg,
        );
        t.basis = Basis::from_euler(EulerOrder::YXZ, angles).orthonormalized();
        self.place(t);
        self.base_mut().set_angular_velocity(Vector3::ZERO);
    }
    fn speed(&mut self, forward: f64) {
        self.forward_speed_mps = forward;
        self.speed_mps = forward.abs();
        self.speed_kmh = self.speed_mps * 3.6;
    }
    #[func]
    fn advance_bike(&mut self, dt: f64) {
        if !self.use_native {
            self.base_mut().call("reference_tick", &[dt.to_variant()]);
            return;
        }
        if dt <= 0. {
            return;
        }
        self._sim_time += dt;
        for t in [
            &mut self._chirp_skid_timer,
            &mut self._gravel_spin_timer,
            &mut self._impact_timer,
        ] {
            *t = (*t - dt).max(0.);
        }
        if self._impact_timer <= 0. {
            self._impact_yaw_vel = 0.;
        }
        self.ensure_drive();
        if self.front_ray.is_none() || self.rear_ray.is_none() {
            self.suspension();
        }
        let tree = self.base().is_inside_tree();
        let t = self.transform();
        if tree && t.origin.y < -2.5 && self._has_safe_transform {
            self.place(self._last_safe_transform);
            self.upright();
            self.feedback(
                "out_of_bounds_respawn",
                "Left road boundary! Respawned at last safe position.",
                "off_road_fall",
                data(&[]),
                2.,
            );
            return;
        }
        self.kick_sweep_progress = if self._kick_sweep_timer > 0. {
            self._kick_sweep_timer = (self._kick_sweep_timer - dt).max(0.);
            ((1. - self._kick_sweep_timer / 0.35) * std::f64::consts::PI).sin()
        } else {
            0.
        };
        if self.left_indicator_on || self.right_indicator_on {
            self._indicator_timer += dt;
            if self._indicator_timer >= 0.38 {
                self._indicator_timer = 0.;
                self.indicator_blink_state = !self.indicator_blink_state;
                self.event(
                    "indicator_tick",
                    data(&[("on", self.indicator_blink_state.to_variant())]),
                );
            }
        } else {
            self._indicator_timer = 0.;
            self.indicator_blink_state = false;
        }
        let forward = -t.basis.col_c();
        let f = planar(forward, Vector3::FORWARD);
        let r = planar(t.basis.col_a(), Vector3::RIGHT);
        let mut normals = Vector3::ZERO;
        let mut distances = [-1.; 2];
        if tree {
            for (i, ray) in [&mut self.front_ray, &mut self.rear_ray]
                .into_iter()
                .enumerate()
            {
                let ray = ray.as_mut().unwrap();
                ray.force_raycast_update();
                if ray.is_colliding() {
                    normals += ray.get_collision_normal();
                    distances[i] =
                        ray.get_global_position()
                            .distance_to(ray.get_collision_point()) as f64;
                }
            }
            self.front_grounded = distances[0] >= 0.;
            self.rear_grounded = distances[1] >= 0.;
        }
        let ground = self.front_grounded || self.rear_grounded;
        let c = Chassis::contact(
            normals,
            ground,
            f,
            forward,
            self.base().get_linear_velocity(),
            self.road_grade_rad,
            dt,
        );
        let normal = Vector3::new(c[0] as f32, c[1] as f32, c[2] as f32);
        let slope = Vector3::new(c[3] as f32, c[4] as f32, c[5] as f32);
        self.road_grade_rad = c[6];
        self.speed(c[7]);
        if tree {
            self.current_surface = self.surface();
        }
        let grip = Chassis::grip(self.current_surface.clone());
        if tree
            && self.front_grounded
            && self.rear_grounded
            && t.origin.y > -1.
            && self.lean_angle_deg.abs() < 28.
            && !self.has_crashed
        {
            self._last_safe_transform = Transform3D::new(
                Basis::from_axis_angle(Vector3::UP, t.basis.get_euler().y),
                t.origin + Vector3::UP * 0.12,
            );
            self._has_safe_transform = true;
        }
        let springs = Chassis::springs(
            distances[0],
            distances[1],
            self.base().get_linear_velocity().dot(normal) as f64,
            self.rear_compression,
            dt,
        );
        self.rear_compression = springs[1];
        if springs[2] > 0. {
            self.force(normal * springs[2] as f32);
        }
        let radius = self.config.as_ref().unwrap().bind().wheel_radius_m;
        self.transmission(dt, slope, radius);
        let rate = (self.throttle_input - self._prev_throttle_input) / dt.max(0.001);
        self._prev_throttle_input = self.throttle_input;
        let lean = self.lean_angle_deg.abs();
        let mass = self.base().get_mass() as f64;
        let gravel = self.current_surface == "gravel";
        let wheels = {
            let drive = self.drivetrain.as_ref().unwrap().bind();
            let cfg = self.config.as_ref().unwrap().bind();
            Chassis::wheels(
                PackedFloat64Array::from(&[
                    dt,
                    drive.output_wheel_torque_nm,
                    mass,
                    grip,
                    rate,
                    self.throttle_input,
                    drive.clutch_engagement,
                    self.speed_kmh,
                    self._gravel_spin_timer,
                    self.front_brake_input,
                    self.rear_brake_input,
                    lean,
                    self.road_grade_rad,
                    springs[0],
                    self.fork_compression,
                ]),
                PackedFloat64Array::from(&[
                    radius,
                    cfg.max_front_brake_n,
                    cfg.max_rear_brake_n,
                    cfg.periscope_lean_deg,
                    cfg.periscope_brake_threshold,
                    cfg.front_washout_lean_deg,
                    cfg.front_washout_brake_threshold,
                ]),
                self.front_grounded,
                self.rear_grounded,
                gravel,
                self.current_surface == "wet",
                drive.engine_running && drive.current_gear != 0,
                self._chirp_skid_timer > 0.,
            )
        };
        let flags = wheels[3] as i32;
        if flags & 1 != 0 {
            self._gravel_spin_timer = 0.28;
            self.feedback(
                "gravel_wheelspin",
                "Rear tire spinning on gravel! Roll on throttle smoothly.",
                "",
                data(&[]),
                2.,
            );
        }
        self.front_skid = flags & 12 != 0;
        self.rear_skid = flags & 16 != 0;
        self.periscoping_active = flags & 2 != 0;
        self.fork_compression = wheels[2];
        if self.periscoping_active {
            self.feedback(
                "mid_turn_front_brake",
                "Don't grab front brake mid-turn! Brake BEFORE the corner.",
                "mid_turn_front_brake_grab",
                data(&[("lean", lean.to_variant())]),
                2.2,
            );
        }
        if flags & 12 != 0 {
            let details = data(&[
                ("surface", self.current_surface.to_variant()),
                ("lean", lean.to_variant()),
            ]);
            if flags & 4 != 0 {
                self.feedback(
                    "front_washout",
                    "Front tire washed out! Ease off front brake while leaned.",
                    "front_wheel_washout",
                    details,
                    2.2,
                );
            } else {
                self.feedback(
                    "front_lockup_slippery",
                    &format!(
                        "Front wheel locked on {}! Modulate front brake gently.",
                        self.current_surface
                    ),
                    "front_wheel_lockup",
                    details,
                    2.2,
                );
            }
        }
        let mut v = self.base().get_linear_velocity();
        let l = Chassis::longitudinal(
            PackedFloat64Array::from(&[
                dt,
                mass,
                self.road_grade_rad,
                self.forward_speed_mps,
                v.dot(slope) as f64,
                wheels[0],
                wheels[1],
                self.front_brake_input,
                self.rear_brake_input,
                self.walk_step_phase,
            ]),
            self.reverse_walk_input,
            ground,
            tree && ground,
        );
        let mode = l[3] as i32;
        self.walking_backward = mode & 1 != 0;
        self.hill_hold_active = mode & 4 != 0;
        if self.walking_backward {
            self.walk_step_phase = l[2];
            self.speed(l[1]);
            let walk = slope * l[1] as f32;
            v.x = walk.x;
            v.z = walk.z;
            self.base_mut().set_linear_velocity(v);
        }
        if l[0] != 0. {
            self.force((if ground { slope } else { f }) * l[0] as f32);
        }
        if mode & 2 != 0 {
            v.x = 0.;
            v.z = 0.;
            self.base_mut().set_linear_velocity(v);
        }
        if mode & 8 != 0 {
            self.feedback(
                "slope_rollback",
                "Rolling back on slope! Hold Rear Brake until clutch reaches the Biting Zone.",
                "",
                data(&[]),
                2.5,
            );
        }
        self.steer(dt, grip, ground);
        if ground {
            let lat = BikeMath::lateral(
                self.base().get_linear_velocity().dot(r) as f64,
                mass,
                grip,
                self.front_skid,
                self.rear_skid,
            );
            self.force(-r * lat as f32);
        }
        let spin = self.forward_speed_mps / radius * dt;
        self.front_wheel_spin_rad += spin * if self.front_skid { 0.1 } else { 1. };
        self.rear_wheel_spin_rad += spin
            * if self._gravel_spin_timer > 0. && gravel {
                2.4
            } else if self.rear_skid {
                0.2
            } else {
                1.
            };
    }
}
