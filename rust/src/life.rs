// Keep existing Godot property names for tools and deterministic lane checks.
#![allow(non_snake_case)]
use crate::{
    lanes::LaneNetwork, map::StreetMap, meshes::RideFleet, population::Population, river::asset,
};
use godot::{
    classes::{ClassDb, InputEvent, Os, PackedScene},
    prelude::*,
};
use std::{
    sync::atomic::{AtomicI64, Ordering::Relaxed},
    time::Instant,
};

static WALK: AtomicI64 = AtomicI64::new(0);
static RECYCLE: AtomicI64 = AtomicI64::new(0);
static FRAMES: AtomicI64 = AtomicI64::new(0);
const CULL: f64 = 230.;
// Keep edge indices aligned with the source, including unusable short edges.
struct MarineEdge {
    routes: [Array<Vector3>; 2],
    service: bool,
    offset: f64,
    looping: bool,
}
struct RoadPick {
    points: Array<Vector3>,
    pos: Vector3,
    offset: f64,
    looping: bool,
    service: bool,
    roll: f64,
    speed: f64,
}
type Vehicle = Gd<crate::vehicle::TrafficAgent>;
fn random() -> Gd<RefCounted> {
    ClassDb::singleton()
        .instantiate("RandomNumberGenerator")
        .to()
}
fn flat(p: Vector3) -> Vector2 {
    Vector2::new(p.x, p.z)
}
fn xyz(p: Vector2) -> Vector3 {
    Vector3::new(p.x, 0., p.y)
}
fn number(d: &VarDictionary, k: &str) -> f64 {
    d.get(k).map_or(0., |v| v.to::<f64>())
}
#[derive(GodotClass)]
#[class(base=Node,init)]
pub(crate) struct CityLifeDirector {
    base: Base<Node>,
    #[var]
    #[init(val="patna".into())]
    city_mode: GString,
    #[var]
    world_origin: Vector3,
    #[var]
    bike_ref: Option<Gd<Node3D>>,
    #[var]
    traffic_director: Option<Gd<Node>>,
    #[var]
    _all_vehicles: Array<Vehicle>,
    #[var]
    _spawned_vehicles: Array<Vehicle>,
    #[var]
    #[init(val=random())]
    _rng: Gd<RefCounted>,
    #[var]
    fleet_counts: VarDictionary,
    #[var]
    network: Option<Gd<LaneNetwork>>,
    #[var]
    total_agents_allocated: i32,
    #[var]
    runtime_agents_allocated: i32,
    #[var]
    recycle_count: i32,
    root: Option<Gd<Node3D>>,
    loader: Option<Callable>,
    overlay: Option<Gd<Node3D>>,
    weights: Vec<f32>,
    lanes: Vec<(Vector3, Vector3, f64)>,
    edges: Array<VarDictionary>,
    marine_edges: Vec<Option<MarineEdge>>,
    pool: Vec<Vehicle>,
    walkers: Array<VarDictionary>,
    target: usize,
    dusk: bool,
    bounds: Option<(Vector2, Vector2)>,
    elapsed: f64,
    debug: bool,
}
#[godot_api]
impl INode for CityLifeDirector {
    fn ready(&mut self) {
        self.debug = Os::singleton().is_debug_build();
    }
    fn process(&mut self, dt: f64) {
        if self.target == 0 || self.root.is_none() {
            return;
        }
        let Some(mut bike) = self
            .bike_ref
            .as_ref()
            .filter(|b| b.is_instance_valid())
            .cloned()
        else {
            return;
        };
        let pos = bike.get_global_position();
        if let Some((lo, hi)) = self.bounds {
            let p = flat(pos);
            if p.distance_squared_to(p.clamp(lo, hi)) > 400. * 400. {
                return;
            }
        }
        let start = (self.debug || crate::hazard::PROFILE.load(Relaxed)).then(Instant::now);
        self.walk(dt, &mut bike, pos);
        let walked = start.map_or(0, |t| t.elapsed().as_micros() as i64);
        self.elapsed += dt;
        if self.elapsed >= 0.5 {
            self.elapsed = 0.;
            self.recycle(pos, start.is_some());
        }
        if let Some(t) = start {
            WALK.fetch_add(walked, Relaxed);
            RECYCLE.fetch_add(t.elapsed().as_micros() as i64 - walked, Relaxed);
            FRAMES.fetch_add(1, Relaxed);
        }
    }
    fn unhandled_key_input(&mut self, event: Gd<InputEvent>) {
        let Some(net) = &self.network else {
            return;
        };
        if !event.is_class("InputEventKey")
            || !event.is_pressed()
            || event.is_echo()
            || event.get("keycode").to::<i64>() != godot::global::Key::F7.ord() as i64
        {
            return;
        }
        if let Some(n) = self.overlay.as_mut() {
            let visible = !n.is_visible();
            n.set_visible(visible);
            return;
        }
        let db = ClassDb::singleton();
        let mut mesh = db.instantiate("ImmediateMesh").to::<Gd<Resource>>();
        mesh.call("surface_begin", &[1.to_variant()]);
        for &p in net.bind().lines().as_slice() {
            mesh.call(
                "surface_add_vertex",
                &[(xyz(p) + Vector3::UP * 0.25 - self.world_origin).to_variant()],
            );
        }
        mesh.call("surface_end", &[]);
        let mut overlay = db.instantiate("MeshInstance3D").to::<Gd<Node3D>>();
        let mut mat = db.instantiate("StandardMaterial3D").to::<Gd<Resource>>();
        mat.set("shading_mode", &0.to_variant());
        mat.set("albedo_color", &Color::CYAN.to_variant());
        overlay.set("mesh", &mesh.to_variant());
        overlay.set("material_override", &mat.to_variant());
        if let Some(root) = self.root.as_mut() {
            root.add_child(&overlay);
            self.overlay = Some(overlay);
        } else {
            overlay.free();
        }
    }
}
#[godot_api]
impl CityLifeDirector {
    #[func]
    pub(crate) fn reset_profile() {
        for counter in [&WALK, &RECYCLE, &FRAMES] {
            counter.store(0, Relaxed);
        }
    }
    #[func]
    pub(crate) fn walkers_us() -> i64 {
        WALK.load(Relaxed)
    }
    #[func]
    pub(crate) fn recycle_us() -> i64 {
        RECYCLE.load(Relaxed)
    }
    #[func]
    fn frames() -> i64 {
        FRAMES.load(Relaxed)
    }
    #[func]
    fn get_active_vehicle_count(&self) -> i64 {
        self._spawned_vehicles
            .iter_shared()
            .filter(|a| a.is_instance_valid())
            .count() as i64
    }
    #[func]
    fn get_active_walker_count(&self) -> i64 {
        self.walkers
            .iter_shared()
            .filter(|w| {
                w.at("node")
                    .try_to::<Gd<Node3D>>()
                    .is_ok_and(|n| n.is_instance_valid())
            })
            .count() as i64
    }
    #[func]
    fn get_pooled_vehicle_count(&self) -> i64 {
        self.pool.iter().filter(|a| a.is_instance_valid()).count() as i64
    }
    #[func]
    fn set_dusk_mode(&mut self, dusk: bool) {
        self.dusk = dusk;
        for mut a in self
            ._all_vehicles
            .iter_shared()
            .filter(|a| a.is_instance_valid())
        {
            a.call("set_dusk_lights", &[dusk.to_variant()]);
        }
    }
    #[func]
    fn build_lanes(&mut self) {
        let graph = StreetMap::patna();
        let map = graph.bind();
        let nodes = map.nodes_data();
        let ids = nodes.keys_array();
        let origin = flat(self.world_origin);
        self.edges = map.edges_data();
        self.weights.clear();
        self.lanes.clear();
        let mut total = 0f64;
        let mut network = LaneNetwork::new_gd();
        for e in self.edges.iter_shared() {
            let a = e.at("from");
            let b = e.at("to");
            let da = nodes.at(&a).to::<VarDictionary>();
            let db = nodes.at(&b).to::<VarDictionary>();
            let p = da.at("pos").to::<Vector2>();
            let q = db.at("pos").to::<Vector2>();
            let w = number(&e, "width");
            network.bind_mut().road(
                ids.find(&a, None).unwrap() as i32,
                ids.find(&b, None).unwrap() as i32,
                p + origin,
                q + origin,
                w as f32,
                number(&da, "radius") as f32,
                number(&db, "radius") as f32,
            );
            total += p.distance_to(q) as f64 * if w > 9. { 1.6 } else { 1. };
            self.weights.push(total as f32);
        }
        // Junction setbacks move both ends of paired lanes. Cache only the
        // final geometry used by the network for driving and spawn scoring.
        network.bind_mut().connect_lanes();
        for e in self.edges.iter_shared() {
            let w = number(&e, "width");
            for _ in 0..2 {
                let ends = network.bind().endpoints(self.lanes.len() as i32);
                let y = self.world_origin.y;
                self.lanes.push((
                    Vector3::new(ends.x, y, ends.y),
                    Vector3::new(ends.z, y, ends.w),
                    (w * 0.24).clamp(0.87, 2.5),
                ));
            }
        }
        self.network = Some(network);
    }
    #[func]
    fn setup(
        &mut self,
        root: Gd<Node3D>,
        mode: GString,
        origin: Vector3,
        bike: Option<Gd<Node3D>>,
        td: Option<Gd<Node>>,
        loader: Callable,
        #[opt(default = 1.)] density: f64,
    ) {
        self.root = Some(root);
        self.city_mode = mode;
        self.world_origin = origin;
        self.bike_ref = bike;
        self.traffic_director = td;
        self.loader = Some(loader);
        self._rng.set("seed", &918273.to_variant());
        self.total_agents_allocated = 0;
        self.runtime_agents_allocated = 0;
        self.recycle_count = 0;
        let scale = |count: f64| (count * density.clamp(0.35, 1.25)).round() as usize;
        // StreetMap holds only a weak engine ID. Pin the graph during setup,
        // then keep just the derived routes for the lifetime of this district.
        let district = match self.city_mode.to_string().as_str() {
            "patna" => Some(StreetMap::patna()),
            "marine_drive" => Some(StreetMap::marine()),
            _ => None,
        };
        let (vehicles, people) = match self.city_mode.to_string().as_str() {
            "patna" => {
                self.build_lanes();
                (7 + scale(34.), scale(30.))
            }
            "marine_drive" => {
                let map = district.as_ref().unwrap().bind();
                self.edges = map.edges_data();
                self.marine_edges = self
                    .edges
                    .iter_shared()
                    .map(|edge| {
                        let a = map.position_3d(edge.at("from").to());
                        let b = map.position_3d(edge.at("to").to());
                        if a.distance_to(b) < 20. {
                            return None;
                        }
                        let divided = edge.get("divided").is_some_and(|v| v.to::<bool>());
                        let offset = (number(&edge, "width") * 0.24).clamp(1.5, 4.2);
                        Some(MarineEdge {
                            routes: [false, true].map(|reverse| {
                                Population::route(origin, a, b, offset, reverse, divided)
                            }),
                            service: edge.at("tier").to::<GString>() == "service",
                            offset,
                            looping: !divided,
                        })
                    })
                    .collect();
                (scale(30.), scale(26.))
            }
            "city_arterial" => (scale(14.), scale(16.)),
            _ => return,
        };
        let shift = flat(origin);
        self.bounds = if self.edges.is_empty() {
            Some((
                shift + Vector2::new(-16., -270.),
                shift + Vector2::new(16., 10.),
            ))
        } else {
            let map = district.as_ref().unwrap().bind();
            let mut lo = Vector2::splat(f32::INFINITY);
            let mut hi = -lo;
            for (id, _) in map.nodes_data().iter_shared() {
                let p = shift
                    + if self.network.is_some() {
                        map.point(id.to())
                    } else {
                        flat(map.position_3d(id.to()))
                    };
                lo = Vector2::new(lo.x.min(p.x), lo.y.min(p.y));
                hi = Vector2::new(hi.x.max(p.x), hi.y.max(p.y));
            }
            Some((lo, hi))
        };
        self.target = vehicles;
        self.populate();
        for i in 0..people {
            self.spawn_walker(i);
        }
    }

    fn roll(&mut self) -> f64 {
        self._rng.call("randf", &[]).to()
    }
    fn range(&mut self, lo: f64, hi: f64) -> f64 {
        self._rng
            .call("randf_range", &[lo.to_variant(), hi.to_variant()])
            .to()
    }
    fn draw(&mut self) -> usize {
        self._rng.call("randi", &[]).to::<i64>() as usize
    }

    fn draw_lane(&mut self) -> Option<usize> {
        let pick = self.roll() * *self.weights.last()? as f64;
        let edge = self
            .weights
            .partition_point(|&w| (w as f64) < pick)
            .min(self.weights.len() - 1);
        Some(
            edge * 2
                + self
                    ._rng
                    .call("randi_range", &[0.to_variant(), 1.to_variant()])
                    .to::<i32>() as usize,
        )
    }

    // Score recycled routes on the stack. Only materialize the winning Godot
    // route. Retain the exact RNG sequence used for initial fleet selection.
    fn pooled_route(&mut self, bike: Vector3, fwd: Vector3, occupied: &[Vector3]) -> VarDictionary {
        let mut best = None;
        let mut score = -1e9;
        for _ in 0..80 {
            let Some(lane) = self.draw_lane() else { break };
            let (a, b, _) = self.lanes[lane];
            self.roll();
            self.range(0.9, 1.1);
            let p = a.lerp(b, self.range(0.08, 0.9) as f32);
            let (rank, ideal) = Population::rank_values(p, bike, fwd, true, 60., 200., CULL);
            if rank > score && occupied.iter().all(|q| q.distance_squared_to(p) >= 81.) {
                best = Some((lane, p));
                score = rank;
                if ideal {
                    break;
                }
            }
        }
        let mut row = VarDictionary::new();
        if let Some((lane, p)) = best {
            let (a, b, off) = self.lanes[lane];
            let route: Array<Vector3> = array![a, b];
            row.set("wps", &route);
            row.set("start_p", p);
            row.set("lane", lane as i32);
            row.set("lane_off", off);
            row.set("model_path", "vehicles/auto_rickshaw.glb");
            row.set("v_type", "auto_rickshaw");
            row.set("speed_mps", 7.);
            row.set("loop_path", true);
            row.set("wrong_side", false);
        }
        row
    }

    fn road_pick(&mut self, seed: usize) -> Option<RoadPick> {
        let city = self.city_mode == "city_arterial";
        let (points, offset, service, looping) = if city {
            let reverse = self.roll() < 0.5;
            let off = self.range(2.2, 4.);
            (
                Population::route(
                    self.world_origin,
                    Vector3::new(0., 0., -18.),
                    Vector3::new(0., 0., -255.),
                    off,
                    reverse,
                    false,
                ),
                off,
                false,
                true,
            )
        } else {
            if self.marine_edges.is_empty() {
                return None;
            }
            let i = (seed * 5 + self.draw()) % self.marine_edges.len();
            // Short edges consume only the index draw.
            self.marine_edges[i].as_ref()?;
            let reverse = self.roll() < 0.5;
            let edge = self.marine_edges[i].as_ref()?;
            (
                edge.routes[reverse as usize].clone(),
                edge.offset,
                edge.service,
                edge.looping,
            )
        };
        if points.len() < 2 {
            return None;
        }
        let roll = self.roll();
        let (_, low, high) = Population::vehicle_values(city, service, roll);
        let speed = self.range(low, high);
        let pos = points
            .at(0)
            .lerp(points.at(1), self.range(0.08, 0.9) as f32);
        Some(RoadPick {
            points,
            pos,
            offset,
            looping,
            service,
            roll,
            speed,
        })
    }

    fn road_row(&self, pick: RoadPick) -> VarDictionary {
        let data = Population::vehicle(self.city_mode == "city_arterial", pick.service, pick.roll);
        let mut row = VarDictionary::new();
        // A vehicle owns its waypoints. Never hand out the cached array.
        row.set("wps", &pick.points.duplicate_shallow());
        row.set("start_p", pick.pos);
        row.set("lane", -1);
        row.set("lane_off", pick.offset);
        row.set("model_path", &data.at("path"));
        row.set("v_type", &data.at("kind"));
        row.set("speed_mps", pick.speed);
        row.set("loop_path", pick.looping);
        row.set("wrong_side", false);
        row
    }

    fn sample(&mut self, seed: usize) -> Option<VarDictionary> {
        if self.network.is_none() {
            let pick = self.road_pick(seed)?;
            return Some(self.road_row(pick));
        }
        let index = self.draw_lane()?;
        let edge = self.edges.at(index / 2);
        let (a, b, off) = self.lanes[index];
        let wps: Array<Vector3> = array![a, b];
        let roll = self.roll();
        let factor = self.range(0.9, 1.1);
        let catalog = RideFleet::catalog();
        let kind = Population::fleet(
            catalog.clone(),
            self.fleet_counts.clone(),
            edge.at("tier").to(),
            roll,
        );
        let data = catalog.at(&kind).to::<VarDictionary>();
        let path = GString::from(&format!(
            "vehicles/fleet/{}_0.glb",
            data.at("model").to::<GString>()
        ));
        let speed = number(&data, "speed") * factor;
        let lane = index as i32;
        let pos = a.lerp(b, self.range(0.08, 0.9) as f32);
        let mut row = VarDictionary::new();
        row.set("wps", &wps);
        row.set("start_p", pos);
        row.set("lane", lane);
        row.set("lane_off", off);
        row.set("model_path", &path);
        row.set("v_type", &kind);
        row.set("speed_mps", speed);
        row.set("loop_path", true);
        row.set("wrong_side", false);
        Some(row)
    }

    #[func]
    fn _pick_edge_spec(&mut self, seed: i64, recycling: bool) -> VarDictionary {
        let bike = self.bike_ref.as_ref().filter(|b| b.is_instance_valid());
        let pos = bike.map_or(self.world_origin, |b| b.get_global_position());
        let mut fwd = bike.map_or(Vector3::FORWARD, |b| {
            -b.get_global_transform().basis.col_c()
        });
        fwd.y = 0.;
        fwd = if fwd.length_squared() > 0.001 {
            fwd.normalized()
        } else {
            Vector3::FORWARD
        };
        let missing = bike.is_none();
        let lanes = self.network.is_some();
        let gap = if lanes { 9. } else { 4.2 };
        let attempts = if lanes {
            80
        } else if recycling {
            24
        } else {
            4
        };
        let mut best = VarDictionary::new();
        let mut score = -1e9;
        // The registry cannot change during candidate selection.
        let mut occupied = Vec::new();
        if let Some(td) = &self.traffic_director {
            for a in td
                .get("agents")
                .to::<godot::builtin::AnyArray>()
                .iter_shared()
            {
                if let Ok(n) = a.try_to::<Vehicle>()
                    && n.is_instance_valid()
                    && !n.get("is_sleeping").to::<bool>()
                {
                    occupied.push(n.get_global_position());
                }
            }
        }
        occupied.extend(
            self._spawned_vehicles
                .iter_shared()
                .filter(|n| n.is_instance_valid())
                .map(|n| n.get_global_position()),
        );
        if recycling {
            if lanes {
                return self.pooled_route(pos, fwd, &occupied);
            }
            let mut winner = None;
            for attempt in 0..attempts {
                let Some(pick) = self.road_pick(seed as usize + attempt * 13) else {
                    continue;
                };
                let p = pick.pos;
                let (rank, ideal) = Population::rank_values(p, pos, fwd, false, 60., 200., CULL);
                if rank > score
                    && occupied
                        .iter()
                        .all(|q| q.distance_squared_to(p) >= gap * gap)
                {
                    score = rank;
                    winner = Some(pick);
                    if ideal {
                        break;
                    }
                }
            }
            return winner.map_or_else(VarDictionary::new, |pick| self.road_row(pick));
        }
        for attempt in 0..attempts {
            let Some(row) = self.sample(seed as usize + attempt * 13) else {
                continue;
            };
            let p = row.at("start_p").to::<Vector3>();
            if occupied
                .iter()
                .all(|q| q.distance_squared_to(p) >= gap * gap)
            {
                if missing || pos.distance_to(p) >= 9.5 {
                    return row;
                }
                best = row;
            }
        }
        best
    }

    fn configure(&mut self, mut ag: Vehicle, row: VarDictionary, initial: bool) {
        let pos = row.at("start_p").to::<Vector3>();
        ag.set("lane_offset_from_center", &row.at("lane_off"));
        ag.set("loop_path", &row.at("loop_path"));
        if initial {
            let scene = asset(self.loader.as_ref().unwrap(), row.at("model_path").to());
            ag.call(
                "setup_vehicle",
                &[
                    scene,
                    row.at("v_type"),
                    row.at("wps"),
                    row.at("speed_mps"),
                    self.bike_ref.to_variant(),
                    row.at("wrong_side"),
                ],
            );
            ag.set_global_position(pos);
        } else {
            let speed = if self.network.is_some() {
                ag.get("cruise_speed_mps")
            } else {
                row.at("speed_mps")
            };
            ag.call(
                "reconfigure_for_pool",
                &[row.at("wps"), speed, pos.to_variant(), row.at("wrong_side")],
            );
        }
        if let Some(net) = &self.network {
            ag.call("bind_lane", &[net.to_variant(), row.at("lane")]);
            if initial {
                self.fleet_counts.set(&ag.get("vehicle_type"), true);
            }
        }
        if initial {
            ag.call("capture_start_state", &[]);
            self._all_vehicles.push(&ag);
        }
        if !initial || self.dusk {
            ag.call("set_dusk_lights", &[self.dusk.to_variant()]);
        }
        if initial
            && self
                .bike_ref
                .as_ref()
                .is_some_and(|b| b.get_global_position().distance_to(pos) < 9.5)
        {
            ag.call("set_pooled_inactive", &[]);
            self.pool.push(ag);
        } else {
            if let Some(td) = self.traffic_director.as_mut() {
                td.call("register_agent", &[ag.to_variant()]);
            }
            self._spawned_vehicles.push(&ag);
        }
    }
    fn populate(&mut self) {
        for i in 0..self.target.saturating_sub(self._all_vehicles.len()) {
            let row = self._pick_edge_spec(i as i64, false);
            if row.is_empty() {
                continue;
            }
            let ag = crate::vehicle::TrafficAgent::new_alloc();
            self.root.as_mut().unwrap().add_child(&ag);
            self.total_agents_allocated += 1;
            self.configure(ag, row, true);
        }
    }
    fn recycle(&mut self, bike: Vector3, profile: bool) {
        let start = profile.then(Instant::now);
        let elapsed = || start.map_or(0, |t| t.elapsed().as_micros());
        let mut pick_us = 0;
        let mut configure_us = 0;
        let mut picks = 0;
        let cam = self.base().get_viewport().and_then(|v| v.get_camera_3d());
        let seen = |p| cam.as_ref().is_some_and(|c| c.is_position_in_frustum(p));
        let mut alive = Array::new();
        for mut ag in self
            ._spawned_vehicles
            .iter_shared()
            .filter(|a| a.is_instance_valid())
        {
            let p = ag.get_global_position();
            let distance = p.distance_to(bike) as f64;
            let end = ag.get("reached_path_end").to::<bool>();
            // Frustum queries are needed only for otherwise eligible Patna vehicles.
            let visible =
                self.network.is_some() && distance > 60. && (end || distance > CULL) && seen(p);
            if Population::recycle(distance, end, visible, self.network.is_some(), CULL) {
                if let Some(td) = self.traffic_director.as_mut() {
                    td.call("unregister_agent", &[ag.to_variant()]);
                }
                ag.call("set_pooled_inactive", &[]);
                self.pool.push(ag);
                self.recycle_count += 1;
            } else {
                alive.push(&ag);
            }
        }
        self._spawned_vehicles = alive;
        let scan_us = elapsed();
        let mut count = 0;
        while !self.pool.is_empty() && self._spawned_vehicles.len() < self.target && count < 4 {
            let begin = elapsed();
            let seed = self.draw();
            let row = self._pick_edge_spec(seed as i64, true);
            pick_us += elapsed() - begin;
            picks += 1;
            if row.is_empty() {
                break;
            }
            let pos = row.at("start_p").to::<Vector3>();
            let ag = self.pool.last().unwrap();
            if !ag.is_instance_valid() {
                self.pool.pop();
                continue;
            }
            if self.network.is_some() {
                let tier = self
                    .edges
                    .at((row.at("lane").to::<i32>() >> 1) as usize)
                    .at("tier");
                let spec = RideFleet::catalog()
                    .at(&ag.get("vehicle_type"))
                    .to::<VarDictionary>();
                if !spec.at("tiers").to::<VarArray>().contains(&tier) || seen(pos) {
                    break;
                }
            }
            if pos.distance_to(bike) > 220. {
                break;
            }
            let ag = self.pool.pop().unwrap();
            let begin = elapsed();
            self.configure(ag, row, false);
            configure_us += elapsed() - begin;
            count += 1;
        }
        let total = elapsed();
        if total >= 2000 {
            godot_print!(
                "PERF recycle zone={} total_us={} scan_us={} pick_us={} configure_us={} picks={} placed={} pooled={}",
                self.city_mode,
                total,
                scan_us,
                pick_us,
                configure_us,
                picks,
                count,
                self.pool.len()
            );
        }
    }
    fn spawn_walker(&mut self, i: usize) {
        let side = if i % 2 == 0 { -1. } else { 1. };
        let (a, b) = match self.city_mode.to_string().as_str() {
            "patna" => {
                let idx = (i * 3 + self.draw()) % self.edges.len();
                let e = self.edges.at(idx);
                let graph = StreetMap::patna();
                let map = graph.bind();
                let a = map.point(e.at("from").to());
                let b = map.point(e.at("to").to());
                if a.distance_to(b) < 12. {
                    return;
                }
                let d = (b - a).normalized();
                let offset = Vector2::new(-d.y, d.x)
                    * side
                    * (number(&e, "width") * 0.5 + self.range(0.65, 1.35)) as f32;
                (xyz(a + offset), xyz(b + offset))
            }
            "marine_drive" => {
                let x = self.range(160., 960.) as f32;
                let span = self.range(40., 95.) as f32;
                let p = StreetMap::marine().bind().position_3d("kurji_park".into());
                let z = p.z + if i % 3 == 0 { 12.2 } else { -11.5 };
                (
                    Vector3::new(x, p.y, z + self.range(-0.6, 0.6) as f32),
                    Vector3::new(x + span, p.y, z + self.range(-0.6, 0.6) as f32),
                )
            }
            _ => {
                let x = side * self.range(6.4, 7.6) as f32;
                let z = self.range(-14., -140.) as f32;
                (
                    Vector3::new(x, 0., z),
                    Vector3::new(x, 0., z - self.range(35., 90.) as f32),
                )
            }
        };
        let a = self.world_origin + a;
        let b = self.world_origin + b;
        let path = [
            "props/ped_kurta.glb",
            "props/ped_saree.glb",
            "props/ped_shirt.glb",
            "props/ped_student.glb",
        ][i % 4];
        let Ok(scene) =
            asset(self.loader.as_ref().unwrap(), path.into()).try_to::<Gd<PackedScene>>()
        else {
            return;
        };
        let mut holder = Node3D::new_alloc();
        holder.set_name(&format!("CityWalker_{i}"));
        let inst = scene.instantiate().unwrap();
        crate::meshes::batch_walker(&inst, path);
        holder.add_child(&inst);
        crate::hazard::contact_shadow(&mut holder, Vector2::splat(0.85), false);
        let t = self.roll();
        holder.set_position(a.lerp(b, t as f32));
        self.root.as_mut().unwrap().add_child(&holder);
        let mut row = VarDictionary::new();
        row.set("node", &holder);
        row.set("a", a);
        row.set("b", b);
        row.set("t", t);
        row.set("dir", if self.roll() < 0.5 { 1. } else { -1. });
        row.set("speed", self.range(1.05, 1.65));
        row.set("phase", self.roll() * std::f64::consts::TAU);
        for (key, name) in [
            ("leg_l", "Leg_L"),
            ("leg_r", "Leg_R"),
            ("arm_l", "Arm_L"),
            ("arm_r", "Arm_R"),
        ] {
            row.set(
                key,
                &inst.find_child_ex(name).owned(false).done().to_variant(),
            );
        }
        self.walkers.push(&row);
    }
    fn walk(&self, dt: f64, bike: &mut Gd<Node3D>, pos: Vector3) {
        let speed = bike.get("speed_kmh");
        Population::walk(self.walkers.clone(), dt, true, pos, speed.to());
        for w in self.walkers.iter_shared() {
            let Ok(mut node) = w.at("node").try_to::<Gd<Node3D>>() else {
                continue;
            };
            if !node.is_instance_valid() {
                continue;
            }
            if w.at("hit").to::<bool>() {
                if w.at("crash").to::<bool>() {
                    bike.set("has_crashed", &true.to_variant());
                }
                let mut fault = VarDictionary::new();
                fault.set("target", &node.get_name());
                fault.set("speed_kmh", &speed);
                bike.emit_signal(
                    "riding_fault",
                    &["collision".to_variant(), fault.to_variant()],
                );
                bike.emit_signal(
                    "coach_feedback",
                    &[
                        "collision".to_variant(),
                        "Watch out for pedestrians! Slow down & use your horn near sidewalks."
                            .to_variant(),
                    ],
                );
            }
            let p = w.at("position").to::<Vector3>();
            node.set_position(p);
            let dir = w.at("heading").to::<Vector3>();
            if dir.length_squared() > 0.01 {
                node.look_at(p + dir);
            }
            let swing = w.at("swing").to::<f32>();
            for (key, m) in [
                ("leg_l", 1.),
                ("leg_r", -1.),
                ("arm_l", -0.65),
                ("arm_r", 0.65),
            ] {
                if let Ok(mut limb) = w.at(key).try_to::<Gd<Node3D>>() {
                    let mut r = limb.get_rotation();
                    r.x = swing * m;
                    limb.set_rotation(r);
                }
            }
        }
    }
}
