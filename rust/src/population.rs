use godot::prelude::*;

#[derive(GodotClass)]
#[class(base=RefCounted,init)]
struct Population {
    base: Base<RefCounted>,
}

#[godot_api]
impl Population {
    #[func]
    fn fleet(catalog: VarDictionary, counts: VarDictionary, tier: GString, roll: f64) -> GString {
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
    fn route(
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
    fn vehicle(city: bool, service: bool, roll: f64) -> VarDictionary {
        let (id, low, high) = if city {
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
        };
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
    fn walk(walkers: Array<VarDictionary>, dt: f64, has_bike: bool, bike: Vector3, kmh: f64) {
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
}
