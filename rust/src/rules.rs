use godot::prelude::*;

#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub(crate) struct RideRules {
    base: Base<RefCounted>,
}

#[godot_api]
impl RideRules {
    #[func]
    pub(crate) fn riding_fault(code: GString, rto: bool, target: GString) -> GString {
        match code.to_string().as_str() {
            "stopped_with_bars_turned" if rto => "rto_foot_down".into(),
            "shift_grind_no_clutch" => "shift_without_clutch".into(),
            "collision" => {
                let target = target.to_string().to_lowercase();
                if ["cone", "sensor_pole", "sensorpole"]
                    .iter()
                    .any(|key| target.contains(key))
                {
                    "cone_hit".into()
                } else {
                    code
                }
            }
            _ => code,
        }
    }

    // Low four bits mark completed sections, high bits select the next section.
    #[func]
    pub(crate) fn sections(checkpoint: i32, total: i32) -> i32 {
        match checkpoint {
            2 => 1 | 32,
            3 => 2 | 64,
            4 if total > 4 => 4 | 128,
            4 => 4 | 8,
            n if n >= 5 && n >= total => 8,
            _ => 0,
        }
    }

    #[func]
    pub(crate) fn finish_section(
        mut row: VarDictionary,
        passed: bool,
        penalty: i32,
        note: GString,
    ) {
        if row.at("status").to::<GString>() == "failed" {
            return;
        }
        let score = (row.at("score").to::<i64>() - i64::from(penalty.max(0))).max(0);
        if !note.is_empty() {
            row.at("notes").to::<VarArray>().push(&note.to_variant());
        }
        row.set("score", if passed { score } else { 0 });
        row.set(
            "status",
            if passed && score > 0 {
                "passed"
            } else {
                "failed"
            },
        );
    }

    #[func]
    pub(crate) fn score(rows: VarDictionary) -> i32 {
        let total: i32 = ["figure_8", "balance_plank", "slope_hold", "t_junction"]
            .iter()
            .filter_map(|name| rows.get(*name))
            .map(|v| v.to::<VarDictionary>().at("score").to::<i32>())
            .sum();
        (total + 2) / 4
    }

    #[func]
    pub(crate) fn milestone(
        mut milestones: VarDictionary,
        code: GString,
        label: GString,
        details: VarDictionary,
        time: i64,
    ) -> bool {
        let first = !milestones.contains_key(&code);
        let mut entry = milestones
            .get(&code)
            .map(|v| v.to::<VarDictionary>())
            .unwrap_or_default();
        let count = entry.get("count").map(|n| n.to::<i64>()).unwrap_or(0);
        entry.set("count", count + 1);
        if first {
            entry.set("label", if label.is_empty() { &code } else { &label });
        }
        if first || !details.is_empty() {
            entry.set("details", &details.duplicate_shallow());
        }
        entry.set("t_ms", time);
        if first {
            milestones.set(&code, &entry);
        }
        first
    }

    #[func]
    pub(crate) fn horn(feed: f64, held: f64, threshold: f64, dt: f64) -> PackedFloat64Array {
        let next = if feed > 0. {
            held + dt
        } else {
            (held - dt * 0.45).max(0.)
        };
        PackedFloat64Array::from(
            &[
                (feed - dt).max(0.),
                next,
                (next / threshold).clamp(0., 1.),
                if feed > 0. && next >= threshold {
                    1.
                } else {
                    0.
                },
            ][..],
        )
    }

    // Return signed speed, progress and the next HazardPhase. Motion is applied
    // in Godot by CharacterBody3D so collision callbacks stay on the main thread.
    #[func]
    pub(crate) fn crossing(
        phase: i32,
        dog: bool,
        dt: f64,
        distance: f64,
        trigger: f64,
        triggered: bool,
        moved: f64,
        cross: f64,
        peek: f64,
    ) -> PackedFloat64Array {
        let mut speed = 0.;
        let mut next = moved;
        let mut state = phase;
        match phase {
            1 => {
                let goal = if dog {
                    0.45_f64.min(cross * 0.30)
                } else {
                    peek.min(cross * 0.35)
                };
                if moved < goal {
                    let step = ((if dog { 1.45 } else { 1.05 }) * dt).min(goal - moved);
                    speed = step / dt.max(0.0001);
                    next += step;
                }
            }
            5 if moved > 0.12 => {
                let step = (0.95 * dt).min(moved - 0.10);
                next -= step;
                speed = -step / dt.max(0.0001);
            }
            5 if triggered && distance > trigger + 6. => state = 6,
            3 if moved < cross => {
                speed = if dog { 4.2 } else { 2.45 };
                next += (speed * dt).min(cross - moved);
            }
            3 => state = 6,
            _ => {}
        }
        PackedFloat64Array::from(&[speed, next, state as f64][..])
    }

    #[func]
    pub(crate) fn gyro(
        sample: PackedFloat64Array,
        tuning: PackedFloat64Array,
    ) -> PackedFloat64Array {
        use std::f64::consts::{PI, TAU};
        let &[raw, prev, roll, rate, gyro, delta] = sample.as_slice() else {
            return PackedFloat64Array::new();
        };
        let &[derivative, lo, hi, deadzone, boost] = tuning.as_slice() else {
            return PackedFloat64Array::new();
        };
        let wrap = |v: f64| (v + PI).rem_euclid(TAU) - PI;
        let dt = delta.max(0.0001);
        let error = wrap(raw - roll);
        let inst = wrap(raw - prev) / dt;
        let filtered = rate + (inst - rate) * (1. - (-TAU * derivative * dt).exp());
        let adapt = ((filtered.abs().max(gyro.abs() * 0.65) - 0.18) / 1.6)
            .max((error.abs() - 0.03) / 0.16)
            .clamp(0., 1.);
        let mut cutoff = lo + (hi - lo) * adapt;
        if roll.abs() > deadzone * 0.5
            && error.signum() != roll.signum()
            && filtered.abs() > 0.22
            && error.abs() > 0.025
        {
            cutoff = (hi * 1.4).min(cutoff * boost);
        }
        PackedFloat64Array::from(
            &[
                wrap(roll + error * (1. - (-TAU * cutoff * dt).exp())),
                filtered,
            ][..],
        )
    }

    #[func]
    pub(crate) fn response(input: f64, speed: f64, lo: f64, hi: f64, min: f64, shape: f64) -> f64 {
        let t = ((speed - lo) / (hi - lo).max(1.)).clamp(0., 1.);
        let scale = 1. + (min - 1.) * (t * t * (3. - 2. * t));
        let v = input.clamp(-1., 1.);
        let mag = v.abs();
        (v.signum() * (mag + (mag * mag - mag) * shape.clamp(0., 1.)) * scale).clamp(-1., 1.)
    }

    #[func]
    pub(crate) fn touch(
        left: bool,
        right: bool,
        prior: f64,
        dt: f64,
        rise: f64,
        release: f64,
    ) -> f64 {
        let target = (i32::from(right) - i32::from(left)) as f64;
        let reversing = target != 0. && target.signum() != prior.signum() && prior.abs() > 0.05;
        let step = if target == 0. || reversing {
            release
        } else {
            rise
        } * dt;
        prior + (target - prior).clamp(-step, step)
    }

    #[func]
    pub(crate) fn cow(
        phase: i32,
        dt: f64,
        dist: f64,
        trigger: f64,
        triggered: bool,
        moved: f64,
        limit: f64,
    ) -> PackedFloat64Array {
        let mut speed = 0.;
        let mut next = moved;
        let mut state = phase;
        match phase {
            4 if moved > 0.08 => {
                let step = (1.05 * dt).min(moved);
                next -= step;
                speed = -step / dt.max(0.0001);
            }
            4 => state = 5,
            5 if triggered && dist > trigger + 6. => state = 6,
            2 if moved < limit => {
                next += (1.15 * dt).min(limit - moved);
                speed = 1.15;
            }
            2 if triggered && dist > trigger + 8. => state = 6,
            _ => {}
        }
        PackedFloat64Array::from(&[speed, next, state as f64][..])
    }

    #[func]
    pub(crate) fn controls(
        dt: f64,
        throttle: f64,
        front: f64,
        clutch: f64,
        gas_key: bool,
        front_key: bool,
        rear_key: bool,
        clutch_key: bool,
        hud_gas: f64,
        hud_front: f64,
        hud_rear: f64,
        hud_clutch: f64,
    ) -> PackedFloat64Array {
        let ramp = |v: f64, active: bool, rate: f64| {
            if active {
                (v + rate * dt).min(1.)
            } else {
                (v - rate * dt).max(0.)
            }
        };
        let gas = ramp(throttle, gas_key, 4.);
        let brake = ramp(front, front_key, 4.5);
        let lever = ramp(clutch, clutch_key, 3.2);
        PackedFloat64Array::from(&[
            gas,
            brake,
            lever,
            gas.max(hud_gas),
            brake.max(hud_front),
            if rear_key { 1. } else { hud_rear },
            if clutch_key || lever > 0.01 {
                hud_clutch.max(lever)
            } else {
                hud_clutch
            },
        ])
    }
}
