use godot::prelude::*;

#[derive(GodotClass)]
#[class(base=RefCounted,init)]
struct BikeMath {
    base: Base<RefCounted>,
}

#[godot_api]
impl BikeMath {
    // The caller handles ignition, shift events and stall timers in both modes.
    #[func]
    fn couple(state: PackedFloat64Array, biting: bool, braking: bool) -> PackedFloat64Array {
        let &[
            rpm,
            wheel,
            c,
            capacity,
            net,
            throttle,
            idle,
            spike,
            first,
            ratio,
            grade,
            gear,
            speed,
            inertia,
            dt,
            limit,
        ] = state.as_slice()
        else {
            panic!("invalid coupling state")
        };
        let gap = rpm - wheel;
        let cap = capacity * c;
        let mut torque = (net + gap * 0.011 * c).clamp(-cap, cap);
        if throttle < 0.04 && wheel > idle + 350. {
            torque = torque.min(-((wheel - idle) * 0.0018).clamp(0.25, 4.2) * c);
        }
        torque = (torque + spike).clamp(-cap, cap);
        let difficulty = (first / ratio.max(0.5)).powf(1.55);
        let base = if gear == 1. { 1.8 } else { 3.6 * difficulty };
        let launch = (1. - (speed / 2.8).clamp(0., 1.)) * (base + grade.sin().max(0.) * 20.) * c;
        let holding = braking && (!biting || (c > 0.8 && throttle < 0.04));
        let drag = launch
            + gap.max(0.) * 0.0028 * difficulty * c
            + if holding && speed < 2.2 { 6.5 * c } else { 0. };
        let lock = if wheel > rpm {
            c * if biting { 0.45 } else { 1. }
        } else if !biting || holding {
            c
        } else if gear >= 2. && speed < 2.2 {
            (c.powf(1.4) * 0.55 * difficulty * 0.5).clamp(0., 1.)
        } else {
            0.
        };
        let delta = (net - drag) / inertia * 9.549 * dt;
        let next = (rpm + delta * (1. - 0.6 * lock) - gap * (lock * 12. * dt).clamp(0., 0.85))
            .clamp(0., limit);
        PackedFloat64Array::from(&[next, torque * ratio][..])
    }

    #[func]
    fn steering(
        kmh: f64,
        input: f64,
        max: f64,
        stable: bool,
        lean: f64,
        bar: f64,
        dt: f64,
    ) -> PackedFloat64Array {
        let smooth = |start: f64, width: f64| {
            let t = ((kmh - start) / width).clamp(0., 1.);
            t * t * (3. - 2. * t)
        };
        let blend = if stable {
            smooth(11., 13.)
        } else {
            smooth(8., 14.)
        };
        let direct = input * (7.5 + 24.5 * (1. - blend));
        let target =
            input * max * ((kmh - 4.) / 30.).clamp(0., 1.) * if stable { 0.78 } else { 1. };
        let error = target - lean;
        let kick = if error.abs() > 1.2 {
            -(error / 18.).clamp(-1., 1.) * 6.5
        } else {
            0.
        };
        let trail = (lean / max.max(1.)).clamp(-1., 1.) * 3.5;
        let desired = direct + (trail + kick - direct) * smooth(20., 8.);
        PackedFloat64Array::from(
            &[
                blend,
                target,
                bar + (desired - bar) * (11. * dt).clamp(0., 1.),
            ][..],
        )
    }

    #[func]
    fn lateral(v: f64, mass: f64, grip: f64, front: bool, rear: bool) -> f64 {
        let (damping, traction) = if front {
            (0.28, 0.35)
        } else if rear {
            (0.62, 0.72)
        } else {
            (1., 1.)
        };
        let limit = mass * 9.81 * 1.15 * grip * traction;
        (v * mass * (11. * grip * damping)).clamp(-limit, limit)
    }

    #[func]
    fn yaw(
        forward: f64,
        speed: f64,
        base: f64,
        bar: f64,
        lean: f64,
        blend: f64,
        grip: f64,
        stable: bool,
        lift: bool,
        skid: bool,
    ) -> f64 {
        let direct = forward / base * (-bar).to_radians().tan() * if stable { 1.15 } else { 1. };
        let turn = 9.81 * (-lean).to_radians().tan() / speed.max(3.) * if lift { 0.42 } else { 1. };
        let traction = if skid {
            0.38
        } else if speed * 3.6 > 28. && lean.abs() > (grip * 0.92).atan().to_degrees() {
            0.78
        } else {
            1.
        };
        (direct + (turn - direct) * blend) * grip.clamp(0.45, 1.) * traction
    }
}
