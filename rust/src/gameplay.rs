use godot::prelude::*;

#[derive(GodotClass)]
#[class(base=RefCounted,init)]
struct RideMath {
    base: Base<RefCounted>,
}

#[godot_api]
impl RideMath {
    #[func]
    fn instances(
        xfs: Array<Transform3D>,
        shutters: Array<i64>,
        origin: Vector3,
        shop: bool,
    ) -> PackedFloat32Array {
        let mut buffer = Vec::with_capacity(xfs.len() * if shop { 20 } else { 16 });
        for (i, xf) in xfs.iter_shared().enumerate() {
            let o = xf.origin - origin;
            for (row, offset) in xf.basis.rows.iter().zip([o.x, o.y, o.z]) {
                buffer.extend([row.x, row.y, row.z, offset]);
            }
            let w = 0.89 + ((i * 37 + (o.z.abs() * 13.) as usize) % 17) as f32 * 0.01;
            buffer.extend([w, w * 0.99, w * 0.97, 1.]);
            if shop {
                buffer.extend([(shutters.at(i) as f32 + 0.5) / 8., 0., 0., 0.]);
            }
        }
        PackedFloat32Array::from(buffer.as_slice())
    }

    #[func]
    fn section(code: GString, active: GString) -> GString {
        match code.to_string().as_str() {
            "rto_slope_rollback" => "slope_hold".into(),
            "rto_plank_off" => "balance_plank".into(),
            "missed_indicator" | "rto_t_junction_violation" | "red_light_violation" => {
                "t_junction".into()
            }
            _ => active,
        }
    }

    #[func]
    fn penalty(code: GString) -> i32 {
        match code.to_string().as_str() {
            "missed_indicator" => 40,
            "front_wheel_washout" => 25,
            "mid_turn_front_brake_grab" | "shift_without_clutch" | "shift_grind_no_clutch" => 20,
            _ => 15,
        }
    }

    #[func]
    fn stars(faults: i32, failed: bool) -> i32 {
        if failed {
            0
        } else {
            match faults {
                0 => 3,
                1..=2 => 2,
                3..=5 => 1,
                _ => 0,
            }
        }
    }

    // Bit flags preserve milestone state between ticks. Bits 4 and 5 are edge events.
    #[func]
    fn milestones(
        flags: i32,
        run: bool,
        gear: i32,
        speed: f64,
        clutch: f64,
        bar: f64,
        bite: bool,
        stalls: i32,
        previous: i32,
    ) -> i32 {
        let mut state = flags;
        if run && gear >= 1 && speed >= 12. {
            state |= 1;
            if speed >= 18. && clutch < 0.30 {
                state &= !2;
            }
        }
        if state & 1 != 0 {
            if speed > 2. && speed < 20. && clutch >= 0.65 {
                state |= 2;
            }
            if speed <= 1.8 {
                if run && (state & 2 != 0 || clutch >= 0.65) && bar.abs() <= 12. {
                    state |= 16;
                }
                state = (state & !11) | 4 | 64;
            }
        }
        if state & 4 != 0 {
            if gear == 1 && bite {
                state |= 8;
            }
            if run && gear == 1 && speed >= 10. {
                if stalls == previous {
                    state = (state & !4) | 32;
                } else {
                    state = (state & !8) | 64;
                }
            }
        }
        state
    }
}
