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
struct BikeConfig {
    base: Base<Resource>,
    #[export]
    #[init(val=GString::from("Bharat 150 Commuter"))]
    bike_name: GString,
    #[export]
    #[init(val = false)]
    kick_only_mode: bool,
    #[export]
    #[init(val = 215.0)]
    total_mass_kg: f64,
    #[export]
    #[init(val = 1.32)]
    wheelbase_m: f64,
    #[export]
    #[init(val = 0.29)]
    wheel_radius_m: f64,
    #[export]
    #[init(val = 0.54)]
    cg_height_m: f64,
    #[export]
    #[init(val = 35.0)]
    max_lean_deg: f64,
    #[export]
    #[init(val = 1300.0)]
    idle_rpm: f64,
    #[export]
    #[init(val = 820.0)]
    stall_rpm: f64,
    #[export]
    #[init(val = 9200.0)]
    max_rpm: f64,
    #[export]
    #[init(val = 13.8)]
    peak_torque_nm: f64,
    #[export]
    #[init(val = 0.14)]
    engine_inertia: f64,
    #[export]
    #[init(val = 1.8)]
    engine_friction_nm: f64,
    #[export]
    #[init(val=ratios())]
    gear_ratios: VarDictionary,
    #[export]
    #[init(val = 3.05)]
    primary_reduction: f64,
    #[export]
    #[init(val = 3.15)]
    final_drive_ratio: f64,
    #[export]
    #[init(val = 0.30)]
    clutch_free_play_end: f64,
    #[export]
    #[init(val = 0.65)]
    clutch_bite_end: f64,
    #[export]
    #[init(val = 38.0)]
    max_clutch_torque_nm: f64,
    #[export]
    #[init(val = 0.55)]
    min_kick_velocity: f64,
    #[export]
    #[init(val = 0.72)]
    cold_kick_velocity: f64,
    #[export]
    #[init(val = 0.02)]
    cold_blip_min_throttle: f64,
    #[export]
    #[init(val = 0.80)]
    flood_throttle_threshold: f64,
    #[export]
    #[init(val = 0.45)]
    shift_min_clutch_pulled: f64,
    #[export]
    #[init(val = 450.0)]
    shift_rev_match_band_rpm: f64,
    #[export]
    #[init(val = 950.0)]
    rev_mismatch_rpm_threshold: f64,
    #[export]
    #[init(val = 6.0)]
    rev_mismatch_min_speed_mps: f64,
    #[export]
    #[init(val = 2.4)]
    clutch_dump_release_rate: f64,
    #[export]
    #[init(val = 1650.0)]
    max_front_brake_n: f64,
    #[export]
    #[init(val = 780.0)]
    max_rear_brake_n: f64,
    #[export]
    #[init(val = 14.0)]
    front_washout_lean_deg: f64,
    #[export]
    #[init(val = 0.82)]
    front_washout_brake_threshold: f64,
    #[export]
    #[init(val = 10.0)]
    periscope_lean_deg: f64,
    #[export]
    #[init(val = 0.50)]
    periscope_brake_threshold: f64,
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
