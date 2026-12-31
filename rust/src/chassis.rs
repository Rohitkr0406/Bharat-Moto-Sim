use godot::prelude::*;

#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub(crate) struct Chassis {
    base: Base<RefCounted>,
}
fn lerp(a: f64, b: f64, t: f64) -> f64 {
    a + (b - a) * t.clamp(0., 1.)
}
fn sign(v: f64) -> f64 {
    if v == 0. { 0. } else { v.signum() }
}

#[godot_api]
impl Chassis {
    // Negative ray distance means that wheel has no ground contact.
    #[func]
    pub(crate) fn springs(
        front: f64,
        rear: f64,
        velocity: f64,
        compression: f64,
        dt: f64,
    ) -> PackedFloat64Array {
        let deflect = |d: f64| {
            if d < 0. {
                0.
            } else {
                ((0.58 - d) / 0.18).clamp(0., 1.)
            }
        };
        let force = |d: f64| {
            if d < 0. {
                0.
            } else {
                ((0.58 - d).clamp(0., 0.25) * 14500. - velocity * 950.).max(0.)
            }
        };
        let next = lerp(
            compression,
            deflect(rear),
            dt * if rear < 0. { 8. } else { 12. },
        );
        PackedFloat64Array::from(&[deflect(front), next, force(front) + force(rear)][..])
    }

    #[func]
    pub(crate) fn wheels(
        state: PackedFloat64Array,
        config: PackedFloat64Array,
        front: bool,
        rear: bool,
        gravel: bool,
        wet: bool,
        powered: bool,
        chirp: bool,
    ) -> PackedFloat64Array {
        let &[
            dt,
            torque,
            mass,
            grip,
            rate,
            gas,
            clutch,
            kmh,
            spin,
            fb,
            rb,
            lean,
            grade,
            susp,
            fork,
        ] = state.as_slice()
        else {
            return PackedFloat64Array::new();
        };
        let &[
            radius,
            max_f,
            max_r,
            per_lean,
            per_brake,
            wash_lean,
            wash_brake,
        ] = config.as_slice()
        else {
            return PackedFloat64Array::new();
        };
        let mut drive = 0.;
        let mut dump = false;
        if rear && torque != 0. {
            drive = torque / radius;
            let traction = mass * 9.81 * 0.68 * grip;
            dump = gravel
                && powered
                && ((rate > 2.2 && gas > 0.72 && clutch > 0.45)
                    || (gas > 0.82 && drive > traction * 0.82 && kmh < 32.));
            drive = if gravel && (dump || spin > 0.) {
                (drive * 0.68).clamp(-traction * 0.5, traction * 0.75)
            } else {
                drive.clamp(-traction * 0.5, traction)
            };
        }
        let mut brake = 0.;
        let mut dive = 0.;
        let mut flags = u8::from(dump);
        let slippery = wet || gravel;
        if front && fb > 0.02 {
            let mut avail = max_f * fb * grip;
            dive = fb * 0.52 * (kmh / 10.).clamp(0.45, 1.);
            if lean > per_lean && fb > per_brake && kmh > 16. {
                flags |= 2;
            }
            let penalty = ((lean - wash_lean) / 28.).clamp(0., 1.) * 0.25;
            let threshold = wash_brake * (1. - penalty) * if slippery { 0.72 } else { 1. };
            if lean > wash_lean && fb > threshold && kmh > 14. {
                flags |= 4;
            } else if slippery && fb > 0.78 && kmh > 12. {
                flags |= 8;
            }
            if flags & 12 != 0 {
                avail *= 0.42;
            }
            brake += avail;
        }
        let next_fork = if front {
            lerp(fork, (susp + dive).clamp(0., 1.), 26. * dt)
        } else {
            lerp(fork, 0., 8. * dt)
        };
        if chirp || (gravel && (dump || spin > 0.)) {
            flags |= 16;
        }
        if rear && rb > 0.02 {
            let bonus = if fb < 0.15 {
                1. + (grade.sin() * 0.70).clamp(0., 0.15)
            } else {
                1.
            };
            let mut avail = max_r * rb * grip * (1. - fb * 0.48).clamp(0.35, 1.) * bonus;
            if ((rb > 0.80 && fb > 0.55) || (rb > 0.85 && slippery)) && kmh > 12. {
                flags |= 16;
                avail *= 0.65;
            }
            brake += avail;
        }
        PackedFloat64Array::from(&[drive, brake, next_fork, flags as f64][..])
    }

    #[func]
    pub(crate) fn longitudinal(
        state: PackedFloat64Array,
        reverse: bool,
        ground: bool,
        ray: bool,
    ) -> PackedFloat64Array {
        let &[dt, mass, grade, forward, along, drive, brake, fb, rb, phase] = state.as_slice()
        else {
            return PackedFloat64Array::new();
        };
        let speed = forward.abs();
        let drag = if speed > 0.05 {
            (0.38 * speed * speed + 18.) * sign(forward)
        } else {
            0.
        };
        let slope = mass * 9.81 * grade.sin();
        let net = drive - slope - drag;
        let base = drive - (if ray { 0. } else { slope }) - drag;
        let mut stride = phase;
        let mut next = forward;
        let mut flags = 0u8;
        let force = if !ground {
            -drag
        } else if reverse && speed * 3.6 < 5.5 && fb < 0.35 && rb < 0.35 {
            flags = 1;
            stride += dt * 5.2;
            next = lerp(along, -0.82 * (0.72 + 0.28 * stride.sin().abs()), 8.5 * dt);
            if ray && grade.sin().abs() > 0.01 {
                slope
            } else {
                0.
            }
        } else if brake > 0. {
            if speed > 0.22 {
                base - sign(forward) * brake
            } else if brake >= net.abs() {
                flags = 2;
                if grade.abs() > 0.05 {
                    flags |= 4;
                }
                if ray && slope.abs() > 0.1 { slope } else { 0. }
            } else {
                base - sign(net) * brake
            }
        } else {
            if grade > 0.06 && forward < -0.25 {
                flags = 8;
            }
            base
        };
        PackedFloat64Array::from(&[force, next, stride, flags as f64][..])
    }

    #[func]
    pub(crate) fn balance(
        state: PackedFloat64Array,
        skid: bool,
        lift: bool,
        walk: bool,
        ground: bool,
        stable: bool,
    ) -> PackedFloat64Array {
        let &[kmh, input, lean, target, bar, fb, dt] = state.as_slice() else {
            return PackedFloat64Array::new();
        };
        let mut risk = 0_f64;
        let mut aim = target;
        let mut foot = walk;
        let mut warn = false;
        if skid {
            aim += sign(if lean.abs() > 0.5 { lean } else { input }) * 14.;
            risk = (lean.abs() / 38.).clamp(0.25, 1.);
        } else if lift {
            aim *= 0.35;
        }
        if walk {
            aim = (input * 3.).clamp(-3.5, 3.5);
        } else if kmh < 2.5 && ground {
            if bar.abs() > 12. {
                let tipping = ((bar.abs() - 12.) / 16.).clamp(0., 1.);
                risk = risk.max(tipping);
                aim += sign(bar) * tipping * 22. * (1. + fb * 0.45);
                warn = tipping > 0.20 || lean.abs() > 5.;
                foot = warn;
            } else if lean.abs() > 5. && !stable {
                foot = true;
            }
        } else if kmh < 3.6 && ground && lean.abs() > 11. && !stable {
            foot = true;
            risk = risk.max(((lean.abs() - 11.) / 14.).clamp(0.15, 0.7));
        }
        let next = lerp(lean, aim, dt * if stable { 4.8 } else { 6.5 });
        PackedFloat64Array::from(
            &[
                aim,
                next,
                risk,
                u8::from(foot) as f64,
                u8::from(warn) as f64,
            ][..],
        )
    }

    #[func]
    pub(crate) fn attitude(
        old: Vector3,
        dt: f64,
        yaw: f64,
        rear: f64,
        fork: f64,
        grade: f64,
        lean: f64,
    ) -> Vector3 {
        let pitch = ((rear - fork) * 0.14).clamp(-0.14, 0.14);
        Vector3::new(
            lerp(old.x as f64, pitch + grade, 14. * dt) as f32,
            (old.y as f64 + yaw * dt) as f32,
            lerp(old.z as f64, (-lean).to_radians(), 14. * dt) as f32,
        )
    }

    #[func]
    pub(crate) fn collision(offset: f64, speed: f64, lean: f64, max: f64) -> PackedFloat64Array {
        let side = if offset.abs() > 0.05 {
            -sign(offset)
        } else {
            1.
        };
        PackedFloat64Array::from(
            &[
                (speed * 0.12).clamp(0.25, 0.90),
                side * (speed * 0.10).clamp(0.20, 0.65),
                side * (speed * 0.25).clamp(0.8, 2.2),
                (lean + side * 7.5).clamp(-max, max),
            ][..],
        )
    }

    #[func]
    pub(crate) fn rear_stability(gear: i32, bite: bool, clutch: f64, kmh: f64, rear: f64, front: f64) -> bool {
        gear != 0
            && (bite || (clutch > 0.05 && clutch < 0.85))
            && kmh < 18.
            && rear > 0.08
            && rear < 0.65
            && front < 0.20
    }

    #[func]
    pub(crate) fn turn_warning(input: f64, target: f64, lean: f64, kmh: f64, grip: f64, brake: f64) -> i32 {
        if ((input.abs() > 0.55 && target.abs() > 18.) || lean.abs() > 20.)
            && kmh > 36. * grip.sqrt()
            && brake < 0.15
        {
            if kmh > 46. * grip.sqrt() { 2 } else { 1 }
        } else {
            0
        }
    }

    #[func]
    pub(crate) fn contact(
        normal: Vector3,
        grounded: bool,
        flat: Vector3,
        forward: Vector3,
        velocity: Vector3,
        previous: f64,
        dt: f64,
    ) -> PackedFloat64Array {
        let valid = grounded && normal.length_squared() > 0.001;
        let n = if valid {
            normal.normalized()
        } else {
            Vector3::UP
        };
        let grade = if grounded {
            let sine = if valid { -n.dot(flat) } else { forward.y };
            (sine as f64).clamp(-0.6, 0.6).asin()
        } else {
            lerp(previous, 0., 1.5 * dt)
        };
        let projected = flat - n * flat.dot(n);
        let slope = if projected.length_squared() > 0.001 {
            projected.normalized()
        } else {
            flat
        };
        let speed = velocity.dot(if grounded { slope } else { forward }) as f64;
        PackedFloat64Array::from(&[
            n.x as f64,
            n.y as f64,
            n.z as f64,
            slope.x as f64,
            slope.y as f64,
            slope.z as f64,
            grade,
            speed,
        ])
    }
    #[func]
    pub(crate) fn deflect(mut velocity: Vector3, forward: Vector3) -> Vector3 {
        let into = velocity.dot(forward);
        if into > 0. {
            velocity -= forward * ((into as f64 * 0.65) as f32);
        }
        velocity.y = velocity.y.min(0.35);
        velocity
    }
    #[func]
    pub(crate) fn grip(surface: GString) -> f64 {
        match surface.to_string().as_str() {
            "gravel" => 0.62,
            "wet" => 0.70,
            "speed_breaker" => 0.85,
            _ => 1.,
        }
    }
}
