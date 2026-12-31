use godot::prelude::*;
use std::collections::HashMap;
use std::f32::consts::TAU;

#[derive(Default)]
struct Lane {
    from: i32,
    to: i32,
    end: Vector2,
    start: Vector2,
    center: Vector2,
    ring: f32,
    width: f32,
    exits: Vec<(usize, Vec<Vector2>)>,
    visits: u32,
}

fn rot(v: Vector2) -> Vector2 {
    Vector2::new(-v.y, v.x)
}
fn unit(a: f32) -> Vector2 {
    Vector2::new(a.cos(), a.sin())
}

fn cubic(out: &mut Vec<Vector2>, a: Vector2, b: Vector2, c: Vector2, d: Vector2) {
    for i in 1..=20 {
        let t = i as f32 / 20.;
        let u = 1. - t;
        out.push(a * (u * u * u) + b * (3. * u * u * t) + c * (3. * t * t * u) + d * (t * t * t));
    }
}

fn join(a: &Lane, b: &Lane) -> Vec<Vector2> {
    let mut points = vec![a.end];
    let f = (a.end - a.start).normalized();
    let g = (b.end - b.start).normalized();
    if a.ring > 0. {
        let radius = a.ring * 0.73;
        let start = (-f).angle() + 0.42;
        let sweep = (g.angle() - 0.42 - start).rem_euclid(TAU);
        let enter = unit(start);
        let exit = unit(start + sweep);
        let p = a.center + enter * radius;
        let q = a.center + exit * radius;
        let k = a.ring * 0.21;
        cubic(&mut points, a.end, a.end + f * k, p - rot(enter) * k, p);
        let n = (sweep * 18.).ceil() as usize;
        for i in 1..=n {
            points.push(a.center + unit(start + sweep * i as f32 / n as f32) * radius);
        }
        cubic(&mut points, q, q + rot(exit) * k, b.start - g * k, b.start);
    } else if a.from == b.to {
        let mid = (a.end + b.start) * 0.5;
        let arm = a.end - mid;
        for i in 1..=36 {
            let theta = TAU * i as f32 / 72.;
            points.push(mid + arm * theta.cos() + f * (arm.length() * theta.sin()));
        }
    } else {
        let k = (b.start - a.end).length() * 0.4;
        cubic(&mut points, a.end, a.end + f * k, b.start - g * k, b.start);
    }
    points
}

#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub(crate) struct LaneNetwork {
    base: Base<RefCounted>,
    lanes: Vec<Lane>,
    locks: HashMap<i32, (i64, f64)>,
    cars: HashMap<i64, Car>,
}

#[derive(Default, Clone)]
struct Car {
    lane: usize,
    turn: Option<usize>,
    index: usize,
    pos: Vector2,
    dir: Vector2,
    speed: f32,
    length: f32,
    width: f32,
    clock: f64,
    radius: f32,
}

#[godot_api]
impl LaneNetwork {
    #[func]
    pub(crate) fn road(&mut self, from: i32, to: i32, a: Vector2, b: Vector2, width: f32, ra: f32, rb: f32) {
        let d = (b - a).normalized();
        let left = -rot(d) * (width * 0.24).clamp(0.87, 2.5);
        let cut = |r: f32| {
            if r > 0. {
                r + 1.
            } else {
                (width * 0.85).clamp(5., 7.).min((b - a).length() * 0.3)
            }
        };
        let x = a + d * cut(ra);
        let y = b - d * cut(rb);
        self.lanes.push(Lane {
            from,
            to,
            start: x + left,
            end: y + left,
            center: b,
            ring: rb,
            width,
            ..Default::default()
        });
        self.lanes.push(Lane {
            from: to,
            to: from,
            start: y - left,
            end: x - left,
            center: a,
            ring: ra,
            width,
            ..Default::default()
        });
    }

    #[func]
    pub(crate) fn connect_lanes(&mut self) -> i32 {
        // Shallow forks share pavement well beyond an ordinary stop line.
        let mut setbacks = vec![0f32; self.lanes.len()];
        for (i, a) in self.lanes.iter().enumerate() {
            for b in &self.lanes {
                if a.to != b.to || a.from == b.from || a.ring > 0. {
                    continue;
                }
                let u = (a.end - a.start).normalized();
                let v = (b.end - b.start).normalized();
                let angle = u.angle_to(v).abs();
                if angle < 0.8 {
                    let span = (0.24 * (a.width + b.width) + 2.5) / angle.sin().max(0.1);
                    let extra =
                        (span - (a.end - a.center).dot(-u)).min((a.end - a.start).length() * 0.35);
                    setbacks[i] = setbacks[i].max(extra);
                }
            }
        }
        for (i, &dist) in setbacks.iter().enumerate() {
            let dir = (self.lanes[i].end - self.lanes[i].start).normalized();
            self.lanes[i].end -= dir * dist;
            self.lanes[i ^ 1].start -= dir * dist;
        }
        let mut count = 0;
        for i in 0..self.lanes.len() {
            let a = &self.lanes[i];
            let mut exits = vec![];
            for (j, b) in self.lanes.iter().enumerate() {
                if b.from == a.to && b.to != a.from {
                    exits.push((j, join(a, b)));
                }
            }
            if exits.is_empty() {
                exits.push((i ^ 1, join(a, &self.lanes[i ^ 1])));
            }
            count += exits.len() as i32;
            self.lanes[i].exits = exits;
        }
        count
    }

    #[func]
    pub(crate) fn lines(&self) -> PackedVector2Array {
        let mut pts = vec![];
        for a in &self.lanes {
            pts.extend([a.start, a.end]);
            for (_, curve) in &a.exits {
                for seg in curve.windows(2) {
                    pts.extend(seg);
                }
            }
        }
        PackedVector2Array::from(pts.as_slice())
    }

    #[func]
    pub(crate) fn endpoints(&self, lane: i32) -> Vector4 {
        let a = &self.lanes[lane as usize];
        Vector4::new(a.start.x, a.start.y, a.end.x, a.end.y)
    }

    #[func]
    pub(crate) fn enter(&mut self, id: i64, lane: i32, pos: Vector2, length: f32, width: f32, radius: f32) {
        self.leave(id);
        let a = &mut self.lanes[lane as usize];
        a.visits += 1;
        self.cars.insert(
            id,
            Car {
                lane: lane as usize,
                pos,
                dir: (a.end - a.start).normalized(),
                length,
                width,
                radius,
                ..Default::default()
            },
        );
    }

    #[func]
    pub(crate) fn leave(&mut self, id: i64) {
        self.locks.retain(|_, v| v.0 != id);
        self.cars.remove(&id);
    }
    // IDM with a comfortable braking rate of 3 m/s².
    fn idm(v: f32, desired: f32, gap: f32, lead: f32) -> f32 {
        let safe = 0.9 + (v * 0.95 + v * (v - lead) / 4.9).max(0.);
        (2. * (1. - (v / desired.max(0.1)).powi(4) - (safe / gap.max(0.1)).powi(2))).max(-7.)
    }

    #[func]
    pub(crate) fn drive(
        &mut self,
        id: i64,
        dt: f32,
        cruise: f32,
        bike: Vector2,
        bike_vel: Vector2,
        now: f64,
    ) -> Vector4 {
        let Some(mut c) = self.cars.remove(&id) else {
            return Vector4::ZERO;
        };
        let saved = c.clone();
        let initial = c.pos;
        let a = &self.lanes[c.lane];
        let distance = (a.end - c.pos).length();
        let mut gap = 1000.;
        let mut lead = 0.;
        let mut target = cruise;
        let mut observe = |p: Vector2, v: Vector2, length: f32, width: f32| {
            let r = p - c.pos;
            let forward = r.dot(c.dir);
            if forward > 0. && r.dot(rot(c.dir)).abs() < width + c.width + 0.12 {
                let free = forward - length - c.length;
                if free < gap {
                    gap = free;
                    lead = v.dot(c.dir).max(0.);
                }
            }
        };
        observe(bike, bike_vel, 1., 0.42);
        for other in self.cars.values() {
            let rel = other.pos - c.pos;
            let cross = c.dir.cross(other.dir);
            if cross.abs() > 0.15 && rel.length_squared() < 400. && other.speed > 0.25 {
                let mine = rel.cross(other.dir) / cross;
                let theirs = rel.cross(c.dir) / cross;
                if mine > 0.
                    && theirs > -other.length
                    && theirs < mine
                    && theirs < other.speed * 3.0
                {
                    observe(
                        c.pos + c.dir * mine,
                        Vector2::ZERO,
                        other.width + 0.35,
                        other.width,
                    );
                }
            }
            if other.lane != c.lane && !c.turn.is_some_and(|ix| a.exits[ix].0 == other.lane) {
                continue;
            }
            if other.dir.dot(c.dir) < 0.4 {
                continue;
            }
            observe(
                other.pos,
                other.dir * other.speed,
                other.length,
                other.width,
            );
        }
        if c.turn.is_none() && distance < 20. + c.length {
            let exit = a
                .exits
                .iter()
                .enumerate()
                .filter(|(_, (j, _))| {
                    let next = &self.lanes[*j];
                    let min_width = if c.length > 3. {
                        7.
                    } else if c.width > 0.75 {
                        4.2
                    } else {
                        0.
                    };
                    if !next
                        .exits
                        .iter()
                        .any(|(k, _)| self.lanes[*k].width >= min_width)
                    {
                        return false;
                    }
                    next.width
                        >= if c.length > 3. {
                            7.
                        } else if c.width > 0.75 {
                            4.2
                        } else {
                            0.
                        }
                })
                .min_by_key(|(_, (j, _))| {
                    let dest = &self.lanes[*j];
                    let blocked =
                        dest.width < 4.2 && self.cars.values().any(|o| o.lane == (*j ^ 1));
                    let turn = c.dir.angle_to((dest.end - dest.start).normalized()).abs();
                    let sharp = c.radius * (turn * 0.5).tan()
                        > (a.end - a.center)
                            .length()
                            .min((dest.start - a.center).length());
                    self.lanes[*j].visits
                        + if blocked {
                            100000
                        } else if sharp {
                            1000
                        } else {
                            0
                        }
                });
            if let Some((ix, (j, path))) = exit {
                let dest = &self.lanes[*j];
                let narrow = dest.width < 4.2
                    && self
                        .cars
                        .values()
                        .any(|o| o.lane == (*j ^ 1) && (o.pos - dest.start).length() > 8.0);
                let held = (a.ring == 0.
                    && self.cars.values().any(|o| {
                        let Some(other_ix) = o.turn else { return false };
                        let incoming = &self.lanes[o.lane];
                        if incoming.to != a.to {
                            return false;
                        }
                        let remaining = &incoming.exits[other_ix].1[o.index..];
                        let clearance = c.width + o.width + 0.7;
                        path.iter().any(|p| {
                            remaining
                                .iter()
                                .any(|q| (*p - *q).length_squared() < clearance * clearance)
                        })
                    }))
                    || self
                        .locks
                        .get(&a.to)
                        .is_some_and(|&(owner, until)| owner != id && until > now);
                let ring_busy = a.ring > 0.
                    && self.cars.values().any(|o| {
                        o.turn.is_some()
                            && self.lanes[o.lane].to == a.to
                            && (o.pos - a.end).length() < 12.
                    });
                let queued = self
                    .cars
                    .values()
                    .any(|o| o.lane == c.lane && (a.end - o.pos).length() < distance);
                let priority = self.cars.values().any(|o| {
                    o.lane != c.lane
                        && self.lanes[o.lane].to == a.to
                        && o.turn.is_none()
                        && o.clock > c.clock + 0.5
                        && (o.pos - self.lanes[o.lane].end).length() < o.length + 4.
                });
                if narrow || held || ring_busy || queued || priority {
                    gap = gap.min(distance - c.length);
                    lead = 0.;
                } else if distance < c.length + 2.5 {
                    self.locks.insert(a.to, (id, now + 1.0));
                    c.turn = Some(ix);
                }
            } else {
                gap = gap.min(distance - c.length);
                lead = 0.;
            }
            target = target.min((10. + 4. * distance).sqrt());
        }
        let curve = c.turn.map(|ix| &a.exits[ix].1);
        if let Some(path) = curve {
            target = target.min(if a.ring > 0. { 5.5 } else { 5.0 });
            if c.index > 0 && c.index + 1 < path.len() {
                let u = path[c.index] - path[c.index - 1];
                let w = path[c.index + 1] - path[c.index];
                let radius = u.length() / u.angle_to(w).abs().max(0.001);
                target = target.min((2.5 * radius).sqrt().max(1.));
            }
        }
        c.speed = (c.speed + dt * Self::idm(c.speed, target, gap, lead))
            .max(0.)
            .min(gap.max(0.) / dt.max(0.001));
        let mut travel = c.speed * dt;
        while travel > 0. {
            let point = curve.map_or(a.end, |p| p[c.index]);
            let delta = point - c.pos;
            let len = delta.length();
            if len > 0.00001 {
                c.dir = delta / len;
            }
            if len > travel {
                c.pos += c.dir * travel;
                break;
            }
            c.pos = point;
            travel -= len;
            let Some(ix) = c.turn else { break };
            c.index += 1;
            if c.index == a.exits[ix].1.len() {
                c.lane = a.exits[ix].0;
                c.turn = None;
                c.index = 0;
                self.lanes[c.lane].visits += 1;
                break;
            }
        }
        let step = c.pos - initial;
        if step.length_squared() > 1e-6 {
            c.dir = step.normalized();
        }
        for other in self.cars.values() {
            let d = c.pos - other.pos;
            if d.length_squared() > 100. {
                continue;
            }
            let overlap = [c.dir, rot(c.dir), other.dir, rot(other.dir)]
                .iter()
                .all(|&axis| {
                    let reach = |v: &Car| {
                        axis.dot(v.dir).abs() * v.length + axis.dot(rot(v.dir)).abs() * v.width
                    };
                    d.dot(axis).abs() < reach(&c) + reach(other) + 0.015
                });
            if overlap {
                if c.lane != saved.lane {
                    self.lanes[c.lane].visits -= 1;
                }
                c = saved;
                c.speed = 0.;
                break;
            }
        }
        if c.speed < 0.1 {
            c.clock += dt as f64;
        } else {
            c.clock = 0.;
        }
        let result = Vector4::new(c.pos.x, c.pos.y, (-c.dir.x).atan2(-c.dir.y), c.speed);
        self.cars.insert(id, c);
        result
    }

    #[func]
    fn used_edges(&self) -> i32 {
        self.lanes
            .chunks(2)
            .filter(|pair| pair.iter().any(|a| a.visits > 0))
            .count() as i32
    }
}
