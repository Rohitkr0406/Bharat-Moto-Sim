use godot::prelude::*;

#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub(crate) struct RideMath {
    base: Base<RefCounted>,
}

#[godot_api]
impl RideMath {
    #[func]
    pub(crate) fn build_cell(
        modules: VarDictionary,
        props: VarDictionary,
        origin: Vector3,
    ) -> VarDictionary {
        // Operate on a private output map. The recipes stay read-only on the worker.
        let mut result = VarDictionary::new();
        for source in [modules, props] {
            for (key, value) in source.iter_shared() {
                if result.contains_key(&key) {
                    continue;
                }
                let id = key.to::<GString>().to_string();
                let shop = id.starts_with("patna_shopfront") || id.starts_with("patna_narrow_shop");
                let tint = id
                    .split('|')
                    .nth(1)
                    .and_then(|v| v.parse::<u8>().ok())
                    .unwrap_or(0);
                let mut entry = value.to::<VarDictionary>().duplicate_shallow();
                let buffer = Self::instances(
                    entry.at("xfs").to(),
                    entry.at("shutters").to(),
                    origin,
                    shop,
                    tint,
                );
                entry.set("buffer", &buffer);
                result.set(&key, &entry);
            }
        }
        result
    }

    fn instances(
        xfs: Array<Transform3D>,
        shutters: Array<i64>,
        origin: Vector3,
        shop: bool,
        tint: u8,
    ) -> PackedFloat32Array {
        let mut buffer = Vec::with_capacity(xfs.len() * 20);
        for (i, xf) in xfs.iter_shared().enumerate() {
            let o = xf.origin - origin;
            for (row, offset) in xf.basis.rows.iter().zip([o.x, o.y, o.z]) {
                buffer.extend([row.x, row.y, row.z, offset]);
            }
            let w = 0.89 + ((i * 37 + (o.z.abs() * 13.) as usize) % 17) as f32 * 0.01;
            buffer.extend([w, w * 0.99, w * 0.97, 1.]);
            let shutter = if shop { shutters.at(i) as f32 } else { 0. };
            buffer.extend([(shutter + 0.5) / 8., tint as f32 + 1., 0., 0.]);
        }
        PackedFloat32Array::from(buffer.as_slice())
    }

    #[func]
    pub(crate) fn section(code: GString, active: GString) -> GString {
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
    pub(crate) fn stars(faults: i32, failed: bool) -> i32 {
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
    pub(crate) fn milestones(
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

    #[func]
    pub(crate) fn turn(distance: f64, side: GString, left: bool, right: bool) -> i32 {
        if distance >= 6. {
            return 0;
        }
        if (side == "left" && left) || (side == "right" && right) {
            1
        } else {
            -1
        }
    }

    #[func]
    pub(crate) fn checkpoint(index: i32, total: i32, free: bool, distance: f64) -> i32 {
        if !free && index < total && distance < 4.5 {
            index + 1
        } else {
            index
        }
    }

    #[func]
    pub(crate) fn slope_time(
        timer: f64,
        dt: f64,
        grade: f64,
        speed: f64,
        rear: f64,
        bite: bool,
    ) -> f64 {
        if grade > 0.08 && speed < 2.2 && (rear > 0.15 || bite) {
            timer + dt.max(0.)
        } else {
            timer
        }
    }

    #[func]
    pub(crate) fn plank(on_plank: bool, entered: bool, grounded: bool, distance: f64) -> i32 {
        if on_plank {
            1
        } else if entered && grounded && distance > 4.8 {
            -1
        } else {
            0
        }
    }

    #[func]
    fn fault(code: GString, score: i32, fatal_code: bool) -> i32 {
        // -1 is an immediate failure. A zero only fails the section.
        if fatal_code || code.to_string().starts_with("stall_") {
            -1
        } else {
            (score - Self::penalty(code)).max(0)
        }
    }

    #[func]
    pub(crate) fn tally(faults: VarDictionary, stalls_only: bool) -> i64 {
        faults
            .iter_shared()
            .filter(|(key, _)| {
                !stalls_only || key.to::<GString>().to_string().starts_with("stall_")
            })
            .map(|(_, v)| v.to::<i64>())
            .sum()
    }

    #[func]
    pub(crate) fn finalize(sections: VarDictionary, failed: bool) -> i32 {
        let mut total = 0;
        for (_, item) in sections.iter_shared() {
            let mut row = item.to::<VarDictionary>();
            let status = row.at("status").to::<GString>().to_string();
            if status == "pending" || status == "in_progress" {
                if failed {
                    row.set(
                        "status",
                        if status == "pending" {
                            "not_reached"
                        } else {
                            "failed"
                        },
                    );
                    if status == "pending" || row.at("score").to::<i32>() == 100 {
                        row.set("score", 0);
                    }
                } else {
                    row.set("status", "passed");
                }
            }
            total += row.at("score").to::<i32>();
        }
        total
    }

    #[func]
    pub(crate) fn record_fault(
        mut faults: VarDictionary,
        mut log: Array<VarDictionary>,
        rows: VarDictionary,
        code: GString,
        details: VarDictionary,
        section: GString,
        time: i64,
        rto: bool,
        fatal_code: bool,
    ) -> bool {
        let count = faults.get(&code).map(|v| v.to::<i64>()).unwrap_or(0);
        faults.set(&code, count + 1);
        let mut event = VarDictionary::new();
        event.set("code", &code);
        event.set("details", &details);
        event.set("t_ms", time);
        log.push(&event);
        if !rto {
            return false;
        }
        let Some(item) = rows.get(&section) else {
            return Self::fault(code, 100, fatal_code) < 0;
        };
        let mut row = item.to::<VarDictionary>();
        let n = row.at("faults").to::<i64>();
        row.set("faults", n + 1);
        row.at("notes").to::<VarArray>().push(&code.to_variant());
        let score = Self::fault(code, row.at("score").to(), fatal_code);
        row.set("score", score.max(0));
        if score <= 0 {
            row.set("status", "failed");
        }
        score < 0
    }

    #[func]
    pub(crate) fn schedule_cells(
        records: VarDictionary,
        active: VarDictionary,
        focus: Vector2,
        side: f32,
        radius: f32,
        evict: f32,
        busy: bool,
        pending: Vector2i,
        mut remove: Array<Vector2i>,
    ) -> Array<Vector2i> {
        let center = |k: Vector2i| Vector2::new(k.x as f32 + 0.5, k.y as f32 + 0.5) * side;
        for (key, _) in active.iter_shared() {
            let k = key.to::<Vector2i>();
            if center(k).distance_to(focus) > evict {
                remove.push(k);
            }
        }
        let mut cells = Vec::new();
        for (key, _) in records.iter_shared() {
            let k = key.to::<Vector2i>();
            if active.contains_key(k) || (busy && k == pending) {
                continue;
            }
            let c = center(k);
            if c.distance_to(focus) <= radius {
                cells.push((c.distance_squared_to(focus), k));
            }
        }
        cells.sort_by(|a, b| a.0.total_cmp(&b.0));
        let mut queue = Array::new();
        for (_, k) in cells {
            queue.push(k);
        }
        queue
    }

    #[func]
    pub(crate) fn section_rows(labels: VarDictionary, rto: bool) -> VarDictionary {
        let mut rows = VarDictionary::new();
        for (key, label) in labels.iter_shared() {
            let mut row = VarDictionary::new();
            row.set("label", &label);
            row.set(
                "status",
                if rto && key.to::<GString>() == "figure_8" {
                    "in_progress"
                } else {
                    "pending"
                },
            );
            row.set("score", 100);
            row.set("faults", 0);
            row.set("notes", &VarArray::new());
            rows.set(&key, &row);
        }
        rows
    }

    #[func]
    pub(crate) fn report_counts(faults: VarDictionary) -> VarDictionary {
        let mut counts = VarDictionary::new();
        for (field, code) in [
            ("line_touches", "rto_line_touch"),
            ("foot_downs", "rto_foot_down"),
            ("slope_rollbacks", "rto_slope_rollback"),
            ("plank_offs", "rto_plank_off"),
            ("cone_hits", "cone_hit"),
            ("red_light_violations", "red_light_violation"),
        ] {
            counts.set(
                field,
                faults.get(code).map(|v| v.to::<i64>()).unwrap_or_default(),
            );
        }
        counts.set("stalls", Self::tally(faults, true));
        counts
    }

    #[func]
    pub(crate) fn report_scores(rows: VarDictionary, faults: VarDictionary) -> VarDictionary {
        let mut scores = Self::report_counts(faults);
        let _ = scores.remove("plank_offs");
        for id in ["figure_8", "balance_plank", "slope_hold", "t_junction"] {
            let value = rows
                .get(id)
                .and_then(|v| v.to::<VarDictionary>().get("score"))
                .map(|v| v.to::<i64>())
                .unwrap_or_default();
            scores.set(id, value);
        }
        scores
    }
}
