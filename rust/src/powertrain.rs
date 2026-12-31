use godot::prelude::*;
#[derive(GodotClass)]
#[class(base=RefCounted,init)]
struct Powertrain {
    base: Base<RefCounted>,
}

#[godot_api]
impl Powertrain {
    #[func]
    fn clutch(release: f64, free: f64, bite: f64) -> f64 {
        if release <= free {
            return 0.;
        }
        if release >= bite {
            return 1.;
        }
        let t = (release - free) / (bite - free);
        t * t * (3. - 2. * t)
    }

    #[func]
    fn shift(
        running: bool,
        pulled: f64,
        required: f64,
        gear: i32,
        speed: f64,
        wheel: f64,
        ratio: f64,
        rpm: f64,
        band: f64,
    ) -> bool {
        !running
            || pulled >= required
            || (gear != 0
                && speed >= 2.
                && (rpm - (wheel * 60. / std::f64::consts::TAU * ratio).max(0.)).abs() <= band)
    }

    // Map each rejected kick to the existing HUD reason and drivetrain event.
    #[func]
    fn kick(
        running: bool,
        ignition: bool,
        kill: bool,
        stand: bool,
        gear: i32,
        engagement: f64,
        velocity: f64,
        throttle: f64,
        cold: bool,
        limits: PackedFloat64Array,
    ) -> i32 {
        let &[min, flood, blip, cold_min] = limits.as_slice() else {
            return -1;
        };
        if running {
            1
        } else if !ignition {
            2
        } else if !kill {
            3
        } else if stand && gear != 0 {
            4
        } else if gear != 0 && engagement > 0.15 {
            5
        } else if velocity < min {
            6
        } else if throttle > flood {
            7
        } else if cold && throttle < blip && velocity < cold_min {
            8
        } else {
            0
        }
    }

    #[func]
    fn starter(
        kick_only: bool,
        hold: bool,
        running: bool,
        enabled: bool,
        stand: bool,
        gear: i32,
        clutch: f64,
        flooded: bool,
        timer: f64,
        dt: f64,
    ) -> i32 {
        if kick_only {
            0
        } else if !hold || running {
            1
        } else if !enabled {
            2
        } else if gear != 0 && stand {
            3
        } else if gear != 0 && clutch > 0.15 {
            4
        } else if timer + dt >= if flooded { 0.75 } else { 0.35 } {
            6
        } else {
            5
        }
    }

    // State is exchanged once per simulation tick. Godot owns the tuning resource
    // and sends fresh ratios each tick to allow live config changes and resets.
    #[func]
    fn advance(
        input: PackedFloat64Array,
        tuning: PackedFloat64Array,
        running: bool,
        stand: bool,
        braking: bool,
        bite: bool,
        armed: bool,
    ) -> PackedFloat64Array {
        let &[
            dt,
            throttle,
            wheel,
            speed,
            grade,
            gear,
            rpm,
            release,
            prev,
            c,
            fast,
            dump,
            low,
        ] = input.as_slice()
        else {
            return PackedFloat64Array::new();
        };
        let &[
            ratio,
            first,
            idle,
            limit,
            stall,
            peak,
            friction,
            capacity,
            inertia,
            rate,
            threshold,
            min_speed,
        ] = tuning.as_slice()
        else {
            return PackedFloat64Array::new();
        };
        // rpm, torque, risk, fast release, dump timer, low timer, mismatch, chirp gap, stall code
        let mut out = [
            rpm,
            0.,
            0.,
            fast,
            dump,
            low,
            if armed { 1. } else { 0. },
            0.,
            0.,
        ];
        let pack = |a: &[f64; 9]| PackedFloat64Array::from(&a[..]);
        if !running {
            out[0] = rpm.signum() * (rpm.abs() - 3500. * dt).max(0.);
            out[3] = 0.;
            out[4] = 0.;
            out[6] = 0.;
            return pack(&out);
        }
        if stand && gear != 0. {
            out[8] = 1.;
            return pack(&out);
        }
        let coupled = (wheel * 60. / std::f64::consts::TAU * ratio).max(0.);
        let change = release - prev;
        out[3] = if change / dt.max(0.0001) > rate && change > 0. {
            (fast + change).min(1.)
        } else {
            (fast - 3.5 * dt).max(0.)
        };
        if gear == 1.
            && !braking
            && out[3] > 0.30
            && release > 0.58
            && speed < 2.2
            && throttle < 0.35
        {
            out[4] += dt;
            if change >= 0.45 || out[4] >= 0.05 {
                out[8] = 2.;
                return pack(&out);
            }
        } else {
            out[4] = 0.;
        }
        if gear == 0. || c <= 0.001 {
            let target = idle + throttle * (limit - idle);
            out[0] = (rpm + (target - rpm) * if throttle > 0.05 { 5.5 } else { 3.2 } * dt)
                .clamp(0., limit);
            out[5] = 0.;
            return pack(&out);
        }
        let mut spike = 0.;
        if armed {
            let gap = coupled - rpm;
            if gap < threshold * 0.75 {
                out[6] = 0.;
            } else if !bite && c >= 0.75 {
                out[6] = 0.;
                if speed >= min_speed && gap >= threshold && coupled > idle + 1100. {
                    out[7] = gap;
                    spike = -(gap * 0.0028).clamp(1.5, 6.5);
                }
            }
        }
        let combustion = torque(rpm, throttle, idle, stall, limit, peak);
        let net = combustion + ((idle - rpm) * 0.018).clamp(0., 5.5) - friction;
        let (next, torque) = crate::dynamics::couple(
            [
                rpm, coupled, c, capacity, net, throttle, idle, spike, first, ratio, grade, gear,
                speed, inertia, dt, limit,
            ],
            bite,
            braking,
        );
        out[0] = next;
        out[1] = torque;
        if c > 0.25 {
            out[2] = ((stall + 280. - next) / 380.).clamp(0., 1.);
        }
        if c > 0.30 && next < stall {
            out[5] += dt;
            if out[5] >= if braking { 0.08 } else { 0.14 } {
                out[8] = if braking {
                    3.
                } else if gear >= 2. && speed < 2.5 {
                    4.
                } else {
                    5.
                };
            }
        } else {
            out[5] = 0.;
        }
        pack(&out)
    }

    // X denotes side-stand stall, Y arms the next clutch engagement,
    // Z gives the immediate mismatch chirp in RPM.
    #[func]
    fn engagement(
        previous: i32,
        target: i32,
        down: bool,
        running: bool,
        stand: bool,
        bite: bool,
        engaged: f64,
        speed: f64,
        wheel: f64,
        ratio: f64,
        rpm: f64,
        min_speed: f64,
        threshold: f64,
        idle: f64,
    ) -> PackedFloat64Array {
        if !running || target == 0 {
            return PackedFloat64Array::from(&[0., 0., 0.]);
        }
        if stand {
            return PackedFloat64Array::from(&[1., 0., 0.]);
        }
        let arm = down && (previous > target || (previous == 0 && speed >= min_speed));
        let coupled = (wheel * 60. / std::f64::consts::TAU * ratio).max(0.);
        let gap = coupled - rpm;
        let chirp = arm
            && !bite
            && engaged >= 0.75
            && speed >= min_speed
            && gap >= threshold
            && coupled > idle + 1100.;
        PackedFloat64Array::from(&[0., if arm { 1. } else { 0. }, if chirp { gap } else { 0. }])
    }
}

fn torque(rpm: f64, throttle: f64, idle: f64, stall: f64, limit: f64, peak: f64) -> f64 {
    if rpm < 400. {
        0.
    } else {
        let norm = ((rpm - 800.) / 5200.).clamp(0., 1.);
        let mut curve =
            (0.45 + 0.65 * (norm * std::f64::consts::PI * 0.72).sin()).clamp(0.15, 1.05);
        if rpm < stall {
            curve *= ((rpm - 400.) / (stall - 400.)).clamp(0., 1.) * 0.65;
        }
        if rpm > limit - 600. {
            curve *= ((limit - rpm) / 600.).clamp(0., 1.);
        }
        (peak * throttle * curve + ((idle + 200. - rpm) / 250.).clamp(0., 1.) * 2.6).max(0.)
    }
}

fn ratios() -> VarDictionary {
    let mut gears = VarDictionary::new();
    for (i, ratio) in [0., 2.95, 1.85, 1.35, 1.08, 0.91].into_iter().enumerate() {
        gears.set(i as i32, ratio);
    }
    gears
}

/// Default 150 cc commuter. Every bike owns its own mutable gear table.
#[derive(GodotClass)]
#[class(base=Resource,init)]
pub(crate) struct BikeConfig {
    pub(crate) base: Base<Resource>,
    #[export]
    #[init(val=GString::from("Bharat 150 Commuter"))]
    pub(crate) bike_name: GString,
    #[export]
    #[init(val = false)]
    pub(crate) kick_only_mode: bool,
    #[export]
    #[init(val = 215.0)]
    pub(crate) total_mass_kg: f64,
    #[export]
    #[init(val = 1.32)]
    pub(crate) wheelbase_m: f64,
    #[export]
    #[init(val = 0.29)]
    pub(crate) wheel_radius_m: f64,
    #[export]
    #[init(val = 0.54)]
    pub(crate) cg_height_m: f64,
    #[export]
    #[init(val = 35.0)]
    pub(crate) max_lean_deg: f64,
    #[export]
    #[init(val = 1300.0)]
    pub(crate) idle_rpm: f64,
    #[export]
    #[init(val = 820.0)]
    pub(crate) stall_rpm: f64,
    #[export]
    #[init(val = 9200.0)]
    pub(crate) max_rpm: f64,
    #[export]
    #[init(val = 13.8)]
    pub(crate) peak_torque_nm: f64,
    #[export]
    #[init(val = 0.14)]
    pub(crate) engine_inertia: f64,
    #[export]
    #[init(val = 1.8)]
    pub(crate) engine_friction_nm: f64,
    #[export]
    #[init(val=ratios())]
    pub(crate) gear_ratios: VarDictionary,
    #[export]
    #[init(val = 3.05)]
    pub(crate) primary_reduction: f64,
    #[export]
    #[init(val = 3.15)]
    pub(crate) final_drive_ratio: f64,
    #[export]
    #[init(val = 0.30)]
    pub(crate) clutch_free_play_end: f64,
    #[export]
    #[init(val = 0.65)]
    pub(crate) clutch_bite_end: f64,
    #[export]
    #[init(val = 38.0)]
    pub(crate) max_clutch_torque_nm: f64,
    #[export]
    #[init(val = 0.55)]
    pub(crate) min_kick_velocity: f64,
    #[export]
    #[init(val = 0.72)]
    pub(crate) cold_kick_velocity: f64,
    #[export]
    #[init(val = 0.02)]
    pub(crate) cold_blip_min_throttle: f64,
    #[export]
    #[init(val = 0.80)]
    pub(crate) flood_throttle_threshold: f64,
    #[export]
    #[init(val = 0.45)]
    pub(crate) shift_min_clutch_pulled: f64,
    #[export]
    #[init(val = 450.0)]
    pub(crate) shift_rev_match_band_rpm: f64,
    #[export]
    #[init(val = 950.0)]
    pub(crate) rev_mismatch_rpm_threshold: f64,
    #[export]
    #[init(val = 6.0)]
    pub(crate) rev_mismatch_min_speed_mps: f64,
    #[export]
    #[init(val = 2.4)]
    pub(crate) clutch_dump_release_rate: f64,
    #[export]
    #[init(val = 1650.0)]
    pub(crate) max_front_brake_n: f64,
    #[export]
    #[init(val = 780.0)]
    pub(crate) max_rear_brake_n: f64,
    #[export]
    #[init(val = 14.0)]
    pub(crate) front_washout_lean_deg: f64,
    #[export]
    #[init(val = 0.82)]
    pub(crate) front_washout_brake_threshold: f64,
    #[export]
    #[init(val = 10.0)]
    pub(crate) periscope_lean_deg: f64,
    #[export]
    #[init(val = 0.50)]
    pub(crate) periscope_brake_threshold: f64,
}
#[godot_api]
impl BikeConfig {
    #[func]
    fn get_total_ratio(&self, gear: i32) -> f64 {
        self.gear_ratios
            .get(gear)
            .and_then(|v| {
                v.try_to::<f64>()
                    .ok()
                    .or_else(|| v.try_to::<i64>().ok().map(|x| x as f64))
            })
            .unwrap_or(0.)
            * self.primary_reduction
            * self.final_drive_ratio
    }
    #[func]
    fn compute_engine_torque(&self, rpm: f64, throttle: f64) -> f64 {
        torque(
            rpm,
            throttle,
            self.idle_rpm,
            self.stall_rpm,
            self.max_rpm,
            self.peak_torque_nm,
        )
    }
    #[func]
    fn compute_clutch_engagement(&self, release: f64) -> f64 {
        Powertrain::clutch(release, self.clutch_free_play_end, self.clutch_bite_end)
    }
}

// Retain Godot's existing underscore-prefixed telemetry property names.
#[allow(non_snake_case)]
pub(crate) mod transmission {
    use super::*;
    const GEARS: [i32; 6] = [1, 0, 2, 3, 4, 5];
    #[derive(GodotClass)]
    #[class(base=RefCounted,init)]
    pub(crate) struct RideTransmission {
        pub(crate) base: Base<RefCounted>,
        #[var]
        pub(crate) config: Option<Gd<BikeConfig>>,
        #[var]
        #[init(val = true)]
        pub(crate) use_native: bool,
        #[var]
        pub(crate) ignition_on: bool,
        #[var]
        pub(crate) kill_switch_run: bool,
        #[var]
        pub(crate) side_stand_down: bool,
        #[var]
        pub(crate) engine_running: bool,
        #[var]
        pub(crate) cold_engine: bool,
        #[var]
        pub(crate) gear_order_idx: i32,
        #[var]
        pub(crate) current_gear: i32,
        #[var]
        pub(crate) clutch_lever_pulled: f64,
        #[var]
        pub(crate) clutch_release: f64,
        #[var]
        pub(crate) clutch_engagement: f64,
        #[var]
        pub(crate) in_biting_zone: bool,
        #[var]
        pub(crate) kick_lever_unfolded: bool,
        #[var]
        pub(crate) starter_cranking: bool,
        #[var]
        pub(crate) _crank_timer: f64,
        #[var]
        pub(crate) engine_rpm: f64,
        #[var]
        pub(crate) output_wheel_torque_nm: f64,
        #[var]
        pub(crate) stall_risk: f64,
        #[var]
        pub(crate) last_stall_reason: GString,
        #[var]
        pub(crate) last_event: GString,
        #[var]
        pub(crate) last_lurch_impulse: f64,
        #[var]
        pub(crate) rev_mismatch_chirp_count: i32,
        #[var]
        pub(crate) last_rev_mismatch_rpm_gap: f64,
        #[var]
        pub(crate) shift_grind_count: i32,
        #[var]
        pub(crate) _prev_clutch_release: f64,
        #[var]
        pub(crate) _low_rpm_timer: f64,
        #[var]
        pub(crate) _clutch_dump_timer: f64,
        #[var]
        pub(crate) _recent_fast_release: f64,
        #[var]
        pub(crate) _downshift_mismatch_armed: bool,
        #[var]
        pub(crate) _last_wheel_angular_vel_rad: f64,
        #[var]
        pub(crate) _last_bike_speed_mps: f64,
    }
    #[godot_api]
    impl RideTransmission {
        #[func]
        pub(crate) fn create(config: Gd<BikeConfig>) -> Gd<Self> {
            let mut dt = Self::new_gd();
            {
                let mut v = dt.bind_mut();
                v.config = Some(config);
                v.reset();
            }
            dt
        }

        #[func(gd_self)]
        fn set_clutch_lever(mut this: Gd<Self>, pulled: f64) {
            if this.bind().use_native {
                return this.bind_mut().drive_clutch(pulled);
            }
            this.call("reference_set_clutch_lever", &[pulled.to_variant()]);
        }
        #[func(gd_self)]
        fn shift_up(mut this: Gd<Self>) -> bool {
            if this.bind().use_native {
                return this.bind_mut().drive_shift(1);
            }
            this.call("reference_shift_up", &[]).to()
        }
        #[func(gd_self)]
        fn shift_down(mut this: Gd<Self>) -> bool {
            if this.bind().use_native {
                return this.bind_mut().drive_shift(-1);
            }
            this.call("reference_shift_down", &[]).to()
        }
        #[func(gd_self)]
        fn attempt_kick_start(
            mut this: Gd<Self>,
            swipe_velocity: f64,
            throttle: f64,
        ) -> VarDictionary {
            if this.bind().use_native {
                return this.bind_mut().drive_kick(swipe_velocity, throttle);
            }
            this.call(
                "reference_attempt_kick_start",
                &[swipe_velocity.to_variant(), throttle.to_variant()],
            )
            .to()
        }
        #[func(gd_self)]
        fn update_electric_starter(
            mut this: Gd<Self>,
            dt: f64,
            holding_start: bool,
            throttle: f64,
        ) -> bool {
            if this.bind().use_native {
                return this.bind_mut().drive_starter(dt, holding_start, throttle);
            }
            this.call(
                "reference_update_electric_starter",
                &[
                    dt.to_variant(),
                    holding_start.to_variant(),
                    throttle.to_variant(),
                ],
            )
            .to()
        }
        #[func(gd_self)]
        fn step(
            mut this: Gd<Self>,
            dt: f64,
            throttle: f64,
            wheel_angular_vel_rad: f64,
            bike_speed_mps: f64,
            is_braking: bool,
            #[opt(default = 0.0)] road_grade_rad: f64,
        ) {
            if this.bind().use_native {
                return this.bind_mut().drive_step(
                    dt,
                    throttle,
                    wheel_angular_vel_rad,
                    bike_speed_mps,
                    is_braking,
                    road_grade_rad,
                );
            }
            this.call(
                "reference_step",
                &[
                    dt.to_variant(),
                    throttle.to_variant(),
                    wheel_angular_vel_rad.to_variant(),
                    bike_speed_mps.to_variant(),
                    is_braking.to_variant(),
                    road_grade_rad.to_variant(),
                ],
            );
        }

        #[func]
        pub(crate) fn reset(&mut self) {
            self.ignition_on = false;
            self.kill_switch_run = true;
            self.side_stand_down = true;
            self.engine_running = false;
            self.cold_engine = true;
            self.gear_order_idx = 1;
            self.current_gear = 0;
            self.clutch_lever_pulled = 0.0;
            self.clutch_release = 1.0;
            self.clutch_engagement = 1.0;
            self.in_biting_zone = false;
            self.kick_lever_unfolded = false;
            self.starter_cranking = false;
            self._crank_timer = 0.0;
            self.engine_rpm = 0.0;
            self.output_wheel_torque_nm = 0.0;
            self.stall_risk = 0.0;
            self.last_stall_reason = GString::new();
            self.last_event = GString::new();
            self.last_lurch_impulse = 0.0;
            self.rev_mismatch_chirp_count = 0;
            self.last_rev_mismatch_rpm_gap = 0.0;
            self.shift_grind_count = 0;
            self._prev_clutch_release = 1.0;
            self._low_rpm_timer = 0.0;
            self._clutch_dump_timer = 0.0;
            self._recent_fast_release = 0.0;
            self._downshift_mismatch_armed = false;
            self._last_wheel_angular_vel_rad = 0.0;
            self._last_bike_speed_mps = 0.0;
        }
        pub(crate) fn drive_clutch(&mut self, pulled: f64) {
            let cfg = self.config.as_ref().unwrap().bind();
            self.clutch_lever_pulled = pulled.clamp(0., 1.);
            self.clutch_release = 1. - self.clutch_lever_pulled;
            self.clutch_engagement = Powertrain::clutch(
                self.clutch_release,
                cfg.clutch_free_play_end,
                cfg.clutch_bite_end,
            );
            self.in_biting_zone = self.clutch_release > cfg.clutch_free_play_end
                && self.clutch_release < cfg.clutch_bite_end;
        }
        fn drive_shift(&mut self, direction: i32) -> bool {
            let index = self.gear_order_idx + direction;
            let Some(&target) = GEARS.get(index as usize) else {
                return false;
            };
            let c = self.config.as_ref().unwrap().bind();
            let ratio = c.get_total_ratio(target);
            if !Powertrain::shift(
                self.engine_running,
                self.clutch_lever_pulled,
                c.shift_min_clutch_pulled,
                target,
                self._last_bike_speed_mps,
                self._last_wheel_angular_vel_rad,
                ratio,
                self.engine_rpm,
                c.shift_rev_match_band_rpm,
            ) {
                self.shift_grind_count += 1;
                self.last_event = "shift_grind_no_clutch".into();
                return false;
            }
            let r = Powertrain::engagement(
                self.current_gear,
                target,
                direction < 0,
                self.engine_running,
                self.side_stand_down,
                self.in_biting_zone,
                self.clutch_engagement,
                self._last_bike_speed_mps,
                self._last_wheel_angular_vel_rad,
                ratio,
                self.engine_rpm,
                c.rev_mismatch_min_speed_mps,
                c.rev_mismatch_rpm_threshold,
                c.idle_rpm,
            );
            drop(c);
            self.gear_order_idx = index;
            self.current_gear = target;
            self.last_event = GString::from(&format!("shifted_to_{}", self.get_gear_label()));
            self._downshift_mismatch_armed = r[1] != 0.;
            if r[0] != 0. {
                self.stall("side_stand_in_gear");
            } else if r[2] != 0. {
                self.chirp(r[2]);
            }
            true
        }
        #[func]
        fn shift_to_neutral(&mut self) {
            self.gear_order_idx = 1;
            self.current_gear = 0;
            self._downshift_mismatch_armed = false;
            self.last_event = "shifted_to_N".into();
        }
        #[func]
        pub(crate) fn get_gear_label(&self) -> GString {
            if self.current_gear == 0 {
                "N".into()
            } else {
                GString::from(&self.current_gear.to_string())
            }
        }
        #[func]
        fn set_side_stand(&mut self, down: bool) {
            self.side_stand_down = down;
            if down && self.current_gear != 0 && self.engine_running {
                self.stall("side_stand_in_gear");
            }
        }
        #[func]
        fn set_ignition(&mut self, on: bool) {
            self.ignition_on = on;
            if !on && self.engine_running {
                self.engine_running = false;
                self.engine_rpm = 0.;
                self.last_event = "ignition_off".into();
            }
        }
        #[func]
        fn set_kill_switch(&mut self, run: bool) {
            self.kill_switch_run = run;
            if !run && self.engine_running {
                self.engine_running = false;
                self.engine_rpm = 0.;
                self.last_event = "kill_switch_off".into();
            }
        }
        #[func]
        fn unfold_kick_lever(&mut self, unfolded: bool) {
            self.kick_lever_unfolded = unfolded;
        }
        pub(crate) fn drive_kick(&mut self, velocity: f64, throttle: f64) -> VarDictionary {
            const EVENTS: [&str; 9] = [
                "kick_started",
                "kick_ignored_running",
                "kick_fail_ignition_off",
                "kick_fail_kill_switch",
                "kick_fail_side_stand",
                "kick_fail_in_gear_lurch",
                "kick_fail_weak",
                "kick_fail_flooded",
                "kick_fail_cold_needs_blip",
            ];
            const REASONS: [&str; 9] = [
                "ok",
                "already_running",
                "ignition_off",
                "kill_switch_off",
                "side_stand_in_gear",
                "kick_in_gear_no_clutch",
                "weak_kick",
                "flooded_throttle",
                "cold_needs_throttle_blip",
            ];
            self.last_lurch_impulse = 0.;
            let c = self.config.as_ref().unwrap().bind();
            let refusal = Powertrain::kick(
                self.engine_running,
                self.ignition_on,
                self.kill_switch_run,
                self.side_stand_down,
                self.current_gear,
                self.clutch_engagement,
                velocity,
                throttle,
                self.cold_engine,
                PackedFloat64Array::from(
                    &[
                        c.min_kick_velocity,
                        c.flood_throttle_threshold,
                        c.cold_blip_min_throttle,
                        c.cold_kick_velocity,
                    ][..],
                ),
            ) as usize;
            let mut out = VarDictionary::new();
            out.set("started", refusal == 0);
            out.set("reason", REASONS[refusal]);
            self.last_event = EVENTS[refusal].into();
            if refusal == 5 {
                self.last_lurch_impulse = 1.6;
                out.set("lurch", true);
            }
            if refusal == 0 {
                self.engine_running = true;
                self.cold_engine = false;
                self.engine_rpm = c.idle_rpm + 900. + throttle.clamp(0., 0.5) * 1400.;
                self._low_rpm_timer = 0.;
                self.last_stall_reason = GString::new();
            }
            out
        }
        fn drive_starter(&mut self, dt: f64, holding: bool, throttle: f64) -> bool {
            let c = self.config.as_ref().unwrap().bind();
            let stage = Powertrain::starter(
                c.kick_only_mode,
                holding,
                self.engine_running,
                self.ignition_on && self.kill_switch_run,
                self.side_stand_down,
                self.current_gear,
                self.clutch_engagement,
                throttle > c.flood_throttle_threshold,
                self._crank_timer,
                dt,
            );
            self.starter_cranking = stage == 5;
            match stage {
                1 => self._crank_timer = 0.,
                2 => self.last_event = "start_fail_ignition_or_kill".into(),
                3 => self.last_event = "start_fail_side_stand".into(),
                4 => self.last_event = "start_fail_pull_clutch_or_neutral".into(),
                5 => self._crank_timer += dt,
                6 => {
                    self.engine_running = true;
                    self.cold_engine = false;
                    self.engine_rpm = c.idle_rpm + 700.;
                    self._low_rpm_timer = 0.;
                    self._crank_timer = 0.;
                    self.last_stall_reason = GString::new();
                    self.last_event = "electric_started".into();
                }
                _ => {}
            }
            stage == 6
        }
        pub(crate) fn drive_step(
            &mut self,
            dt: f64,
            throttle: f64,
            wheel: f64,
            speed: f64,
            braking: bool,
            grade: f64,
        ) {
            self.last_lurch_impulse = 0.;
            self._last_wheel_angular_vel_rad = wheel;
            self._last_bike_speed_mps = speed;
            let c = self.config.as_ref().unwrap().bind();
            let r = Powertrain::advance(
                PackedFloat64Array::from(
                    &[
                        dt,
                        throttle.clamp(0., 1.),
                        wheel,
                        speed,
                        grade,
                        self.current_gear as f64,
                        self.engine_rpm,
                        self.clutch_release,
                        self._prev_clutch_release,
                        self.clutch_engagement,
                        self._recent_fast_release,
                        self._clutch_dump_timer,
                        self._low_rpm_timer,
                    ][..],
                ),
                PackedFloat64Array::from(
                    &[
                        c.get_total_ratio(self.current_gear),
                        c.get_total_ratio(1),
                        c.idle_rpm,
                        c.max_rpm,
                        c.stall_rpm,
                        c.peak_torque_nm,
                        c.engine_friction_nm,
                        c.max_clutch_torque_nm,
                        c.engine_inertia,
                        c.clutch_dump_release_rate,
                        c.rev_mismatch_rpm_threshold,
                        c.rev_mismatch_min_speed_mps,
                    ][..],
                ),
                self.engine_running,
                self.side_stand_down,
                braking,
                self.in_biting_zone,
                self._downshift_mismatch_armed,
            );
            drop(c);
            self._prev_clutch_release = self.clutch_release;
            self.engine_rpm = r[0];
            self.output_wheel_torque_nm = r[1];
            self.stall_risk = r[2];
            self._recent_fast_release = r[3];
            self._clutch_dump_timer = r[4];
            self._low_rpm_timer = r[5];
            self._downshift_mismatch_armed = r[6] != 0.;
            if r[7] > 0. {
                self.chirp(r[7]);
            }
            let failure = r[8] as usize;
            if failure != 0 {
                self.last_lurch_impulse = match failure {
                    1 => 0.,
                    2 => 2.4,
                    _ => 1.8,
                };
                self.stall(
                    [
                        "",
                        "side_stand_in_gear",
                        "clutch_dump",
                        "braked_without_clutch",
                        "high_gear_launch",
                        "insufficient_throttle_at_bite",
                    ][failure],
                );
            }
        }
        fn chirp(&mut self, gap: f64) {
            self._downshift_mismatch_armed = false;
            self.rev_mismatch_chirp_count += 1;
            self.last_rev_mismatch_rpm_gap = gap;
            self.last_event = "rev_mismatch_chirp".into();
        }
        fn stall(&mut self, reason: &str) {
            self.engine_running = false;
            self.engine_rpm = 0.;
            self.output_wheel_torque_nm = 0.;
            self.stall_risk = 1.;
            self._downshift_mismatch_armed = false;
            self.last_stall_reason = reason.into();
            self.last_event = GString::from(&format!("stalled:{reason}"));
        }
    }
}
