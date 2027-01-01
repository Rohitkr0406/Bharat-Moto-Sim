use godot::prelude::*;

#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub(crate) struct Population {
    base: Base<RefCounted>,
}

#[godot_api]
impl Population {
    #[func]
    pub(crate) fn fleet(
        catalog: VarDictionary,
        counts: VarDictionary,
        tier: GString,
        roll: f64,
    ) -> GString {
        let mut eligible = Vec::new();
        let mut total = 0.;
        for (key, value) in catalog.iter_shared() {
            let spec = value.to::<VarDictionary>();
            if !spec
                .at("tiers")
                .to::<VarArray>()
                .iter_shared()
                .any(|v| v.to::<GString>() == tier)
            {
                continue;
            }
            let id = key.to::<GString>();
            if !counts.contains_key(&id) {
                return id;
            }
            let weight = spec.at("weight").to::<f64>();
            total += weight;
            eligible.push((id, weight));
        }
        let mut draw = roll * total;
        let mut result = GString::new();
        for (id, weight) in eligible {
            result = id;
            draw -= weight;
            if draw <= 0. {
                break;
            }
        }
        result
    }

    #[func]
    pub(crate) fn route(
        origin: Vector3,
        a: Vector3,
        b: Vector3,
        offset: f64,
        reverse: bool,
        divided: bool,
    ) -> Array<Vector3> {
        let delta = Vector2::new(b.x - a.x, b.z - a.z);
        let mut out = Array::new();
        if delta.length_squared() == 0. {
            return out;
        }
        let dir = delta.normalized();
        let point = |p: Vector3, k: f64| {
            origin
                + Vector3::new(
                    (p.x as f64 - dir.y as f64 * k) as f32,
                    p.y,
                    (p.z as f64 + dir.x as f64 * k) as f32,
                )
        };
        let path = [
            point(a, -offset),
            point(b, -offset),
            point(b, offset),
            point(a, offset),
        ];
        for i in 0..if divided { 2 } else { 4 } {
            out.push(path[(i + if reverse { 2 } else { 0 }) % 4]);
        }
        out
    }

    #[func]
    pub(crate) fn vehicle(city: bool, service: bool, roll: f64) -> VarDictionary {
        let (id, low, high) = Self::vehicle_values(city, service, roll);
        let model = if id == "moving_scooter" {
            "moving_scooter_with_rider"
        } else {
            id
        };
        let mut result = VarDictionary::new();
        result.set("kind", id);
        result.set(
            "path",
            &GString::from(format!("vehicles/{model}.glb").as_str()),
        );
        result.set("low", low);
        result.set("high", high);
        result
    }

    // One call per crowd. Godot owns the nodes and emits collision events.
    #[func]
    pub(crate) fn walk(
        walkers: Array<VarDictionary>,
        dt: f64,
        has_bike: bool,
        bike: Vector3,
        kmh: f64,
    ) {
        for mut w in walkers.iter_shared() {
            let a: Vector3 = w.at("a").to();
            let b: Vector3 = w.at("b").to();
            let speed: f64 = w.at("speed").to();
            let mut dir: f64 = w.at("dir").to();
            let mut t =
                w.at("t").to::<f64>() + speed / (a.distance_to(b) as f64).max(1.) * dt * dir;
            if t >= 1. {
                t = 1.;
                dir = -1.;
            } else if t <= 0. {
                t = 0.;
                dir = 1.;
            }
            let pos = a.lerp(b, t as f32);
            let mut cd = (w.get("bump_cd").map(|v| v.to::<f64>()).unwrap_or_default() - dt).max(0.);
            let mut offset = w
                .get("bump_off")
                .map(|v| v.to::<Vector3>())
                .unwrap_or_default()
                .lerp(Vector3::ZERO, (dt * 2.5).min(1.) as f32);
            let mut diff = pos - bike;
            diff.y = 0.;
            let mut hit = false;
            if has_bike && (diff.length_squared() as f64) < 1.32 {
                offset = if diff.length_squared() > 0.001 {
                    diff.normalized()
                } else {
                    Vector3::RIGHT
                } * 1.15;
                dir = -dir;
                if cd <= 0. && kmh > 4.5 {
                    cd = 1.6;
                    hit = true;
                }
            }
            let phase = w.at("phase").to::<f64>() + dt * speed * 4.4;
            w.set("t", t);
            w.set("dir", dir);
            w.set("phase", phase);
            w.set("swing", phase.sin() * 0.44);
            w.set("bump_cd", cd);
            w.set("bump_off", offset);
            w.set("position", pos + offset);
            w.set("heading", (b - a) * (dir as f32));
            w.set("hit", hit);
            w.set("crash", hit && kmh > 10.);
        }
    }

    #[func]
    pub(crate) fn recycle(distance: f64, end: bool, seen: bool, network: bool, cull: f64) -> bool {
        (end || distance > cull) && (!network || (!seen && distance > 60.))
    }

    #[func]
    pub(crate) fn rank(
        pos: Vector3,
        bike: Vector3,
        forward: Vector3,
        network: bool,
        min: f64,
        max: f64,
        cull: f64,
    ) -> PackedFloat64Array {
        let (score, ideal) = Self::rank_values(pos, bike, forward, network, min, max, cull);
        PackedFloat64Array::from(&[score, if ideal { 1. } else { 0. }])
    }

    pub(crate) fn rank_values(
        pos: Vector3,
        bike: Vector3,
        forward: Vector3,
        network: bool,
        min: f64,
        max: f64,
        cull: f64,
    ) -> (f64, bool) {
        let distance = pos.distance_to(bike) as f64;
        let delta = Vector3::new(pos.x - bike.x, 0., pos.z - bike.z);
        let seen = delta.length_squared() > 0. && (delta.normalized().dot(forward) as f64) > 0.35;
        if distance < 20. || (network && (distance < 60. || seen)) {
            return (f64::NEG_INFINITY, false);
        }
        let preferred = distance >= min && distance <= max;
        let mut score = if preferred {
            100.
        } else if distance >= 40. && distance <= cull - 10. {
            40.
        } else {
            -(distance - 120.).abs() * 0.2
        };
        if !seen {
            score += 30.;
        }
        score -= (distance - 115.).abs() * 0.1;
        (score, preferred && !seen)
    }

    #[func]
    pub(crate) fn warning(distance: f64, cow: bool, yielded: bool, triggered: bool) -> i32 {
        if distance > 26. {
            return 0;
        }
        if cow {
            return if !yielded && distance >= 2. { 1 } else { 0 };
        }
        if !triggered && distance >= 5. { 2 } else { 0 }
    }

    // Phase IDs mirror GaliHazardAI.HazardPhase. The second value is the
    // one-shot outcome: safe (+1), surprise (-1), or no trigger (0).
    #[func]
    pub(crate) fn hazard(
        mut phase: i32,
        cow: bool,
        door: bool,
        triggered: bool,
        alerted: bool,
        yielded: bool,
        d: f64,
        peek: f64,
        trigger: f64,
        block: f64,
    ) -> Vector2i {
        if cow {
            if !yielded && d <= block && phase == 0 {
                phase = 2;
            }
        } else if !door && !triggered {
            if alerted {
                phase = 5;
            } else if d <= peek && phase == 0 {
                phase = 1;
            }
        }
        if triggered || d > trigger {
            return Vector2i::new(phase, 0);
        }
        let safe = alerted || (cow && yielded);
        if !cow {
            phase = if safe { 5 } else { 3 };
        }
        Vector2i::new(phase, if safe { 1 } else { -1 })
    }

    #[func]
    pub(crate) fn coach(
        rel: Vector3,
        fwd: Vector3,
        right: Vector3,
        alignment: f64,
        width: f64,
        peer_speed: f64,
        speed: f64,
        heavy: bool,
        parked: bool,
        wrong: bool,
        dwell: f64,
        in_zone: bool,
        signaled: bool,
    ) -> i32 {
        let d = rel.dot(fwd) as f64;
        let lat = rel.dot(right).abs() as f64;
        let mut flags = 0;
        if heavy && in_zone && dwell >= 1.1 && speed * 3.6 > 8. && !signaled {
            flags |= 1;
        }
        if wrong && d > 3. && d < 34. && lat < 5.5 && speed * 3.6 > 18. {
            flags |= 2;
        }
        if alignment > 0.45
            && !parked
            && d > 2.5
            && d < 16.
            && lat < width + 0.9
            && (speed > peer_speed + 1.5 || heavy)
        {
            flags |= 4;
        }
        flags
    }

    #[func]
    pub(crate) fn pass_state(
        rel: Vector3,
        fwd: Vector3,
        right: Vector3,
        kmh: f64,
        left: bool,
        right_signal: bool,
        beam: bool,
        crashed: bool,
    ) -> Vector2i {
        let d = rel.dot(fwd) as f64;
        let side = if (left || right_signal || beam) && d > 0. && d < 18. && kmh > 20. {
            if right_signal {
                1
            } else if left || rel.dot(right) >= 0. {
                -1
            } else {
                1
            }
        } else {
            0
        };
        let status = if d < -7. && kmh > 22. && !crashed {
            1
        } else if rel.length() > 40. {
            -1
        } else {
            0
        };
        Vector2i::new(side, status)
    }
}

impl Population {
    pub(crate) fn vehicle_values(city: bool, service: bool, roll: f64) -> (&'static str, f64, f64) {
        if city {
            if roll < 0.32 {
                ("moving_scooter", 7., 10.5)
            } else if roll < 0.58 {
                ("auto_rickshaw", 6.2, 8.2)
            } else if roll < 0.80 {
                ("indian_car", 8.5, 12.)
            } else {
                ("e_rickshaw", 4.5, 6.)
            }
        } else if service {
            if roll < 0.45 {
                ("auto_rickshaw", 7., 10.)
            } else if roll < 0.80 {
                ("moving_scooter", 8.5, 11.5)
            } else {
                ("e_rickshaw", 5., 6.8)
            }
        } else if roll < 0.42 {
            ("indian_car", 15., 22.)
        } else if roll < 0.65 {
            ("moving_scooter", 12., 17.5)
        } else if roll < 0.82 {
            ("indian_bus", 12.5, 16.5)
        } else {
            ("indian_truck", 10.5, 14.5)
        }
    }
}
