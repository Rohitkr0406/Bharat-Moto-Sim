use godot::prelude::*;
use std::collections::HashMap;

#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub(crate) struct TrafficSpace {
    base: Base<RefCounted>,
    heads: HashMap<(i32, i32), usize>,
    next: Vec<Option<usize>>,
    inv: f64,
}

#[godot_api]
impl TrafficSpace {
    // Insert in reverse registration order. Linked indices preserve bucket iteration
    // order without allocating a vector for each occupied cell every frame.
    #[func]
    pub(crate) fn rebuild(&mut self, positions: PackedVector3Array, inv: f64) {
        self.inv = inv;
        self.heads.clear();
        self.next.clear();
        for (i, p) in positions.as_slice().iter().enumerate() {
            let key = (
                ((p.x as f64) * inv).floor() as i32,
                ((p.z as f64) * inv).floor() as i32,
            );
            self.next.push(self.heads.insert(key, i));
        }
    }
    #[func]
    pub(crate) fn nearby(&self, pos: Vector3, radius: f64) -> PackedInt32Array {
        let cell = |v: f64| (v * self.inv).floor() as i32;
        let mut out = PackedInt32Array::new();
        for x in cell(pos.x as f64 - radius)..=cell(pos.x as f64 + radius) {
            for z in cell(pos.z as f64 - radius)..=cell(pos.z as f64 + radius) {
                let mut index = self.heads.get(&(x, z)).copied();
                while let Some(i) = index {
                    out.push(i as i32);
                    index = self.next[i];
                }
            }
        }
        out
    }

    // Records contain displacement X/Z, combined half width/length, heading
    // alignment, peer speed and instance-order priority. Evaluate live positions
    // even when the spatial index was built earlier in this tick.
    #[func]
    pub(crate) fn awareness(
        peers: PackedFloat64Array,
        fwd: Vector3,
        right: Vector3,
        cruise: f64,
        speed: f64,
        wrong: bool,
        limit: f64,
        close_sq: f64,
        far: bool,
    ) -> VarDictionary {
        let mut cap = cruise;
        let mut hard = false;
        let mut tail = false;
        let mut close = false;
        let mut avoid = 0.0;
        let mut nearest = 999.0;
        let mut leader = cruise;
        for row in peers.as_slice().chunks_exact(7) {
            let rel = Vector3::new(row[0] as f32, 0., row[1] as f32);
            let sq = rel.length_squared() as f64;
            if sq > limit {
                continue;
            }
            close |= sq <= close_sq;
            let d = rel.dot(fwd) as f64;
            let lateral = rel.dot(right) as f64;
            let a = lateral.abs();
            let (w, l, dot, v, yields) = (row[2], row[3], row[4], row[5], row[6] != 0.);
            if far {
                if dot > 0.45 && d > 0. && a < w + 0.45 {
                    let gap = d - l;
                    if gap < 2.2 {
                        hard = true;
                        cap = 0.;
                        break;
                    }
                    let safe = 3.2 + speed * 1.05;
                    if gap < safe {
                        cap = cap.min(v * ((gap - 2.2) / (safe - 2.2).max(0.5)).clamp(0., 1.));
                    }
                } else if dot.abs() <= 0.45 && d > -0.5 && d < l + 6.5 && a < l + 1. {
                    if (a < w + 1.2 && d < l + 2.8) || (yields && d < l + 5.5) {
                        hard = d < l + 2.8;
                        cap = 0.;
                    }
                } else if dot < -0.45 && d > 0. && d < l + 4.5 && a < w + 0.35 && yields {
                    hard = d < l + 2.4;
                    cap = 0.;
                }
                continue;
            }
            tail |= d < 0. && d > -(l + 6.5) && a < w + 0.45;
            let dist = rel.length() as f64;
            if dot > 0.45 && d > 0. && a < w + 0.45 {
                let gap = d - l;
                if gap < nearest {
                    nearest = gap;
                    leader = v;
                }
                let safe = 2.6 + speed * 0.65;
                if gap < safe {
                    cap = cap.min(v * ((gap - 1.8) / (safe - 1.8).max(0.5)).clamp(0., 1.));
                }
                if gap < 1.6 {
                    cap = 0.;
                }
            } else if dot.abs() <= 0.45 && d > -0.5 && d < l + 5.5 && a < w + 3. {
                if dist < l + 2.2 || (v > 1.5 && yields) {
                    cap = cap.min(if d < l + 1.8 { 0. } else { cruise * 0.25 });
                }
            } else if dot < -0.45 && d > 0. && d < l + 24. && a < w + 0.35 {
                avoid = if wrong && lateral < 0. { 0.65 } else { -0.65 };
                if d < l + 2.5 && a < w + 0.10 {
                    cap = cap.min(if yields { 0. } else { cruise * 0.45 });
                } else if d < l + 5.5 {
                    cap = cap.min(cruise * 0.55);
                }
            }
            if dist < 2.2 && d > -0.25 && yields {
                cap = 0.;
            }
        }
        let mut out = VarDictionary::new();
        out.set("leader_cap", cap);
        out.set("hard", hard);
        out.set("has_tailgater", tail);
        out.set("has_close_peer", close);
        out.set("oncoming_avoid", avoid);
        out.set(
            "pass",
            nearest > 1.5 && nearest < 14. && cruise > leader + 1.8 && !wrong,
        );
        out
    }

    #[func]
    pub(crate) fn clear_path(
        peers: PackedFloat64Array,
        fwd: Vector3,
        right: Vector3,
        shift: f64,
        ahead: f64,
        passing: bool,
    ) -> bool {
        peers.as_slice().chunks_exact(7).all(|r| {
            let rel = Vector3::new(r[0] as f32, 0., r[1] as f32);
            let d = rel.dot(fwd) as f64;
            let a = (rel.dot(right) as f64 - shift).abs();
            let (w, l) = (r[2], r[3]);
            if passing {
                let range = ahead + if r[4] < -0.45 { 14. } else { 0. };
                !(d > -(l + 3.) && d < l + range && a < w + 0.45)
            } else {
                !(d.abs() < l + 1.8 && a < w + 0.35)
            }
        })
    }
    #[func]
    pub(crate) fn separate(pos: Vector3, others: PackedVector3Array) -> Vector3 {
        let mut push = Vector3::ZERO;
        for other in others.as_slice() {
            let mut diff = pos - *other;
            diff.y = 0.;
            let sq = diff.length_squared() as f64;
            if sq < 1.65 * 1.65 {
                let d = sq.sqrt();
                let dir = if d > 0.001 {
                    diff / (d as f32)
                } else {
                    Vector3::RIGHT
                };
                push += dir * (((1.65 - d) * 0.75) as f32);
            }
        }
        push
    }

    #[func]
    pub(crate) fn segment(
        points: Array<Vector3>,
        prev: i32,
        current: i32,
        pos: Vector3,
        repeat: bool,
    ) -> VarDictionary {
        let mut out = VarDictionary::new();
        out.set("valid", false);
        let (mut prev, mut current) = (prev as usize, current as usize);
        if prev >= points.len() || current >= points.len() {
            return out;
        }
        let flat = |p: Vector3| Vector3::new(p.x, 0., p.z);
        for step in 0..2 {
            let (a, b) = (points.at(prev), points.at(current));
            let line = flat(b - a);
            let len = line.length() as f64;
            let remaining = flat(b - pos);
            let (dir, along) = if len > 0.05 || step == 1 {
                if len < 0.05 {
                    return out;
                }
                let dir = line / (len as f32);
                (dir, flat(pos - a).dot(dir) as f64)
            } else {
                if remaining.length_squared() == 0. {
                    return out;
                }
                (remaining.normalized(), 0.)
            };
            if step == 0 && (along >= len - 1.5 || (remaining.length() as f64) < 1.8) {
                if current + 1 >= points.len() && !repeat {
                    out.set("finished", true);
                    return out;
                }
                prev = current;
                current = (current + 1) % points.len();
                out.set("previous", prev as i64);
                out.set("current", current as i64);
                continue;
            }
            out.set("valid", true);
            out.set("fwd", dir);
            out.set("right", dir.cross(Vector3::UP).normalized());
            out.set("prev_wp", a);
            out.set("target_wp", b);
            out.set("len", len);
            out.set("along", along);
            break;
        }
        out
    }

    #[func]
    pub(crate) fn advance_far(
        mut seg: VarDictionary,
        velocity: Vector3,
        target: f64,
        heavy: bool,
        stop: bool,
        dt: f64,
        offset: f64,
        wait: f64,
    ) -> VarDictionary {
        let f: Vector3 = seg.at("fwd").to();
        let r: Vector3 = seg.at("right").to();
        let a: Vector3 = seg.at("prev_wp").to();
        let b: Vector3 = seg.at("target_wp").to();
        let len: f64 = seg.at("len").to();
        let along: f64 = seg.at("along").to();
        let speed = Vector2::new(velocity.x, velocity.z).length() as f64;
        let rate = match (target > speed, heavy) {
            (true, true) => 3.5,
            (true, false) => 6.5,
            (false, true) => 10.,
            _ => 14.,
        };
        let next = if stop {
            0.
        } else {
            speed + (target - speed).clamp(-rate * dt, rate * dt)
        };
        let distance = (along + next * dt).clamp(0., len);
        let lateral = offset - offset * 2. * dt;
        let mut position = a + f * (distance as f32) + r * (lateral as f32);
        let dy = b.y as f64 - a.y as f64;
        if dy.abs() > 0.02 {
            position.y = (a.y as f64 + dy * distance / len.max(0.1)) as f32;
        }
        let mut vel = f * (next as f32);
        vel.y = velocity.y;
        seg.set("position", position);
        seg.set("velocity", vel);
        seg.set("turn", next > 0.1);
        seg.set("offset", lateral);
        seg.set("wait", if target < 0.25 { wait + dt } else { 0. });
        seg
    }

    #[func]
    pub(crate) fn advance_near(
        mut seg: VarDictionary,
        pos: Vector3,
        mut velocity: Vector3,
        cruise: f64,
        mut cap: f64,
        dt: f64,
        offset: f64,
        heavy: bool,
        hill: PackedFloat64Array,
        wait: f64,
        wrong: bool,
        yielding: bool,
        bike: Vector3,
        extent: Vector2,
    ) -> VarDictionary {
        let f: Vector3 = seg.at("fwd").to();
        let r: Vector3 = seg.at("right").to();
        let a: Vector3 = seg.at("prev_wp").to();
        let b: Vector3 = seg.at("target_wp").to();
        let len: f64 = seg.at("len").to();
        let along: f64 = seg.at("along").to();
        let ahead = (along + (cruise * 0.55).clamp(2.5, 6.5)).min(len);
        let ray = Vector3::new(a.x, pos.y, a.z) + f * (ahead as f32) + r * (offset as f32) - pos;
        let dir = if ray.length_squared() > 0.001 {
            ray.normalized()
        } else {
            f
        };
        let (grade, threshold, forced) = (hill[0], hill[1], hill[2] != 0.);
        let climbing = heavy && (grade > threshold || forced);
        let mut target = cruise;
        if climbing {
            target *= (1. - grade.max(if forced { 0.08 } else { 0. }) * 3.4).clamp(0.4, 0.75);
        }
        let blocked = if cap < 0.25 { wait + dt } else { 0. };
        if blocked > 4.5 {
            cap = 1.4;
        }
        target = target.min(cap);
        if wrong && yielding {
            target = target.min(cruise * 0.70);
        }
        let mut rel = bike - pos;
        rel.y = 0.;
        let d = rel.dot(f) as f64;
        if d > 0. && d < 12. && (rel.dot(r).abs() as f64) < extent.x as f64 + 0.85 {
            let clearance = extent.y as f64 + if wrong { 2.4 } else { 2.8 };
            target = target.min(if d < clearance {
                0.
            } else if wrong {
                cruise * 0.45
            } else {
                cruise * 0.35
            });
        }
        velocity.y = 0.;
        let speed = velocity.length() as f64;
        let rate = match (target > speed, heavy) {
            (true, true) => 3.,
            (true, false) => 6.5,
            (false, true) => 6.5,
            _ => 11.,
        };
        let mut next = velocity.move_toward(dir * (target as f32), (rate * dt) as f32);
        seg.set(
            "turn",
            next.length_squared() > 0.08 && dir.length_squared() > 0.01,
        );
        let dy = b.y as f64 - a.y as f64;
        if dy.abs() > 0.02 {
            let height = a.y as f64 + dy * (along / len.max(0.1)).clamp(0., 1.);
            next.y = ((height - pos.y as f64) * 8.).clamp(-4., 4.) as f32;
        }
        seg.set("velocity", next);
        seg.set("heading", dir);
        seg.set("wait", blocked);
        seg.set("climbing", climbing);
        seg.set("brake", target < speed - 0.8 || target < 0.25);
        seg
    }
}
