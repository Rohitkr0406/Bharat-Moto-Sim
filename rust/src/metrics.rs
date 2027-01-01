use crate::{
    hazard::GaliHazardAI as Hazard, life::CityLifeDirector as City,
    registry::TrafficDirector as Director, vehicle::TrafficAgent as Car,
};
use godot::{
    classes::{
        Button, CanvasLayer, ClassDb, Engine, ICanvasLayer, Label, Os, PackedScene,
        RenderingServer, SceneTree, Time, notify::NodeNotification,
        rendering_server::RenderingInfo as Info,
    },
    prelude::*,
};
const PHASES: [&str; 6] = [
    "baseline",
    "traffic_hazards_off",
    "glow_off",
    "shadows_off",
    "mirrors_off",
    "render_scale_0.7",
];
const TABLE: &str = "BenchResultsTable";
const GRID: &str = "BenchResultsTable/Layout/Grid";
fn info(key: Info) -> u64 {
    RenderingServer::singleton().get_rendering_info(key)
}
fn monitor_id(name: &str) -> i64 {
    ClassDb::singleton().class_get_integer_constant("Performance", name)
}
fn monitor(perf: &mut Gd<Object>, id: i64) -> f64 {
    perf.call("get_monitor", &[id.to_variant()]).to()
}
fn performance() -> Gd<Object> {
    Engine::singleton().get_singleton("Performance").unwrap()
}
fn build() -> &'static str {
    if Os::singleton().is_debug_build() {
        "DEBUG"
    } else {
        "RELEASE"
    }
}
fn snap(v: f64, n: f64) -> f64 {
    (v * n).round() / n
}
#[derive(Default)]
struct Sample {
    elapsed: f64,
    frames: i64,
    worst: f64,
    phys: f64,
    proc: f64,
    dc: u64,
    tris: u64,
}
impl Sample {
    fn add(&mut self, elapsed: f64, ms: f64, phys: f64, proc: f64, dc: u64, tris: u64) {
        self.elapsed += elapsed;
        self.frames += 1;
        self.worst = self.worst.max(ms);
        self.phys += phys;
        self.proc += proc;
        self.dc += dc;
        self.tris += tris;
    }
    fn fps(&self) -> f64 {
        self.frames as f64 / self.elapsed.max(0.001)
    }
    fn finish(&self, phase: &str) -> VarDictionary {
        let n = self.frames.max(1) as f64;
        let mut result = VarDictionary::new();
        let sec = snap(self.elapsed, 100.);
        let fps = snap(self.fps(), 10.);
        let worst = snap(self.worst, 10.);
        let phys = snap(self.phys / n, 100.);
        let proc = snap(self.proc / n, 100.);
        let dc = (self.dc as f64 / n).round() as i64;
        let tris = (self.tris as f64 / n).round() as i64;
        result.set("phase", phase);
        result.set("frames", self.frames);
        result.set("avg_dc", dc);
        result.set("avg_tris", tris);
        for (key, value) in [
            ("sec", sec),
            ("avg_fps", fps),
            ("worst_ms", worst),
            ("avg_phys_ms", phys),
            ("avg_proc_ms", proc),
        ] {
            result.set(key, value);
        }
        godot_print!(
            "PERF BENCH phase={} sec={:.2} frames={} avg_fps={:.1} worst_ms={:.1} avg_phys_ms={:.2} avg_proc_ms={:.2} avg_dc={} avg_tris={}",
            phase,
            sec,
            self.frames,
            fps,
            worst,
            phys,
            proc,
            dc,
            tris
        );
        result
    }
}
#[allow(non_snake_case)]
mod panel {
    use super::*;
    #[derive(GodotClass)]
    #[class(base=CanvasLayer,init)]
    pub(crate) struct DebugStatsOverlay {
        base: Base<CanvasLayer>,
        #[var]
        _bench_btn: Option<Gd<Button>>,
        #[var]
        bench_context_label: GString,
        #[var]
        #[init(val=Callable::invalid())]
        bench_apply_cb: Callable,
        #[var]
        #[init(val=Callable::invalid())]
        bench_restore_cb: Callable,
        #[var]
        #[init(val=Callable::invalid())]
        bench_snapshot_cb: Callable,
        #[var]
        bench_last_results: Array<VarDictionary>,
        #[var(get=get_overlay_enabled,set=set_overlay_enabled)]
        overlay_enabled: bool,
        #[var(get=get_session_active,set=set_session_active)]
        session_active: bool,
        phase: Option<usize>,
        duration: f64,
        settle: i32,
        bench: Sample,
        window: Sample,
        prev: u64,
        start_physics: u64,
        last: [i64; 5],
        wall_samples: Vec<f64>,
        peak_draws: u64,
        peak_tris: u64,
        timer: f64,
        perf: Option<Gd<Object>>,
        physics_id: i64,
        process_id: i64,
        debug: bool,
    }
    #[godot_api]
    impl ICanvasLayer for DebugStatsOverlay {
        fn ready(&mut self) {
            self.base_mut().set_layer(95);
            self.base_mut().set_name("DebugStatsOverlay");
            self.debug = Os::singleton().is_debug_build();
            self.perf = Some(performance());
            self.physics_id = monitor_id("TIME_PHYSICS_PROCESS");
            self.process_id = monitor_id("TIME_PROCESS");
            let mut metrics = godot::tools::load::<PackedScene>("res://scenes/ui/Metrics.tscn")
                .instantiate()
                .unwrap();
            for n in metrics.get_children().iter_shared() {
                metrics.remove_child(&n);
                self.base_mut().add_child(&n);
            }
            metrics.free();
            let mut btn = self.base().get_node_as::<Button>("DebugBenchButton");
            btn.connect("pressed", &self.to_gd().callable("switch_bench"));
            self._bench_btn = Some(btn);
            let mut close = self.node("BenchResultsTable/Layout/Header/Close");
            close.connect("pressed", &self.to_gd().callable("close_table"));
            self.show("Stats", self.overlay_enabled);
            self.prev = Time::singleton().get_ticks_usec();
        }
        fn exit_tree(&mut self) {
            Hazard::profile(false);
        }
        fn on_notification(&mut self, n: NodeNotification) {
            if !self.session_active || !self.overlay_enabled {
                return;
            }
            let event = match n {
                NodeNotification::PAUSED => "tree_paused",
                NodeNotification::UNPAUSED => "tree_resumed",
                NodeNotification::APPLICATION_PAUSED => "app_background",
                NodeNotification::APPLICATION_RESUMED => "app_foreground",
                _ => return,
            };
            godot_print!("PERF event {}", event);
        }
        fn process(&mut self, dt: f64) {
            if self.overlay_enabled {
                self.timer += dt;
                if self.timer >= 0.25 {
                    self.timer = 0.;
                    self.refresh();
                }
            }
            let now = Time::singleton().get_ticks_usec();
            let prev = std::mem::replace(&mut self.prev, now);
            if !self.session_active || !(self.debug || self.overlay_enabled) {
                return;
            }
            let wall = if prev > 0 {
                now.saturating_sub(prev) as f64 / 1000.
            } else {
                dt * 1000.
            };
            let ms = wall.max(dt * 1000.);
            let elapsed = (wall / 1000.).clamp(0., 2.);
            let totals = [
                Car::counter(0),
                Hazard::profile_us(),
                Director::profile_us(),
                City::walkers_us() + City::recycle_us(),
                City::recycle_us(),
            ];
            if wall > 50. && self.phase.is_none() {
                godot_print!(
                    "PERF cost vehicles_us={} hazards_us={} director_us={} city_us={} recycle_us={} walk_us={}",
                    totals[0] - self.last[0],
                    totals[1] - self.last[1],
                    totals[2] - self.last[2],
                    totals[3] - self.last[3],
                    totals[4] - self.last[4],
                    totals[3] - self.last[3] - (totals[4] - self.last[4])
                );
                godot_print!("PERF hitch t_ms={} wall_ms={:.2}", now / 1000, wall);
            }
            self.last = totals;
            if self.base().get_tree().is_paused() && self.phase.is_none() {
                return;
            }
            let perf = self.perf.as_mut().unwrap();
            let phys = monitor(perf, self.physics_id) * 1000.;
            let proc = monitor(perf, self.process_id) * 1000.;
            let dc = info(Info::TOTAL_DRAW_CALLS_IN_FRAME);
            let tris = info(Info::TOTAL_PRIMITIVES_IN_FRAME);
            self.wall_samples.push(wall);
            self.peak_draws = self.peak_draws.max(dc);
            self.peak_tris = self.peak_tris.max(tris);
            self.window.add(elapsed, ms, phys, proc, dc, tris);
            if self.window.elapsed >= 2. {
                let engine = Engine::singleton();
                let frames = engine
                    .get_physics_frames()
                    .saturating_sub(self.start_physics)
                    .max(1);
                let n = self.window.frames as f64;
                self.wall_samples.sort_unstable_by(f64::total_cmp);
                let percentile = |p: f64| self.wall_samples[(p * n).ceil() as usize - 1];
                godot_print!(
                    "PERF window frames={} p50_ms={:.2} p95_ms={:.2} p99_ms={:.2} mean_dc={:.1} peak_dc={} mean_tris={:.0} peak_tris={} bench={}",
                    self.window.frames,
                    percentile(0.50),
                    percentile(0.95),
                    percentile(0.99),
                    self.window.dc as f64 / n,
                    self.peak_draws,
                    self.window.tris as f64 / n,
                    self.peak_tris,
                    self.phase.is_some()
                );
                let pf = 1. / (frames as f64 * 1000.);
                let fr = 1. / (n * 1000.);
                godot_print!(
                    "PERF tick fps={:.1} worst_ms={:.1} physics_ms={:.2} process_ms={:.2} draw_calls={} tris={}",
                    self.window.fps(),
                    self.window.worst,
                    self.window.phys / n,
                    self.window.proc / n,
                    dc,
                    tris
                );
                godot_print!(
                    "PERF SPLIT pf={} fr={} | veh={:.2}ms/t (t={} aw={:.2} lat={:.2} mv={:.2} sep={:.2}) haz={:.2}ms/t (t={}) td={:.2}ms/f cld={:.2}ms/f (walk={:.2} rec={:.2})",
                    frames,
                    self.window.frames,
                    totals[0] as f64 * pf,
                    Car::counter(1),
                    Car::counter(2) as f64 * pf,
                    Car::counter(3) as f64 * pf,
                    Car::counter(4) as f64 * pf,
                    Car::counter(5) as f64 * pf,
                    totals[1] as f64 * pf,
                    Hazard::profile_ticks(),
                    totals[2] as f64 * fr,
                    totals[3] as f64 * fr,
                    City::walkers_us() as f64 * fr,
                    City::recycle_us() as f64 * fr
                );
                self.reset_window();
            }
            if let Some(i) = self.phase {
                self.text(
                    "Status",
                    &format!(
                        "BENCH {}/{}: {} ({:.0}s)",
                        i + 1,
                        PHASES.len(),
                        PHASES[i],
                        (self.duration - self.bench.elapsed).max(0.)
                    ),
                );
                if self.settle > 0 {
                    self.settle -= 1;
                    return;
                }
                self.bench.add(elapsed, ms, phys, proc, dc, tris);
                if self.bench.elapsed >= self.duration {
                    self.bench_last_results.push(&self.bench.finish(PHASES[i]));
                    self.next(i + 1);
                }
            }
        }
    }
    #[godot_api]
    impl DebugStatsOverlay {
        #[func]
        fn _tools_visible(&self) -> bool {
            self.debug || self.overlay_enabled
        }
        #[func]
        fn get_overlay_enabled(&self) -> bool {
            self.overlay_enabled
        }
        #[func]
        fn get_session_active(&self) -> bool {
            self.session_active
        }

        fn node(&self, path: &str) -> Gd<Node> {
            self.base().get_node_as::<Node>(path)
        }
        fn show(&self, path: &str, visible: bool) {
            if self._bench_btn.is_some() {
                self.node(path).set("visible", &visible.to_variant());
            }
        }
        fn text(&self, path: &str, text: &str) {
            self.node(path).set("text", &text.to_variant());
        }
        fn visibility(&self) {
            Hazard::profile(self.session_active && self.overlay_enabled);
            self.show(
                "DebugBenchButton",
                self.session_active && (self.overlay_enabled || self.debug),
            );
        }
        fn reset_window(&mut self) {
            Director::reset_prof_counters();
            self.last = [0; 5];
            self.start_physics = Engine::singleton().get_physics_frames();
            self.window = Sample::default();
            self.wall_samples.clear();
            self.peak_draws = 0;
            self.peak_tris = 0;
        }
        #[func]
        fn set_session_active(&mut self, active: bool) {
            self.session_active = active;
            self.visibility();
            if !active {
                self.cancel_bench();
                self.close_table();
            }
            self.reset_window();
            self.prev = Time::singleton().get_ticks_usec();
            if self.phase.is_none() {
                self.show("Status", false);
            }
        }
        #[func]
        fn set_overlay_enabled(&mut self, on: bool) {
            self.reset_window();
            self.overlay_enabled = on;
            self.visibility();
            self.show("Stats", on);
            if on && self._bench_btn.is_some() {
                self.refresh();
            }
        }
        #[func]
        fn toggle(&mut self) {
            self.set_overlay_enabled(!self.overlay_enabled);
        }
        #[func]
        fn switch_bench(&mut self) {
            if self.phase.is_some() {
                self.cancel_bench();
            } else {
                self.start_bench(10.);
            }
        }
        #[func]
        fn is_bench_running(&self) -> bool {
            self.phase.is_some()
        }
        #[func]
        fn close_table(&self) {
            self.show(TABLE, false);
        }
        #[func]
        fn start_bench(&mut self, #[opt(default = 10.)] duration: f64) {
            if !(self.debug || self.overlay_enabled) || self.phase.is_some() {
                return;
            }
            if !self.session_active {
                godot_print!("PERF BENCH skipped (no active session)");
                return;
            }
            self.duration = duration.max(0.1);
            self.bench_last_results.clear();
            self.close_table();
            if self.bench_snapshot_cb.is_valid() {
                // Main writes bench_context_label back to this overlay synchronously.
                let snapshot = self.bench_snapshot_cb.clone();
                let _guard = self.base_mut();
                snapshot.callv(&VarArray::new());
            }
            godot_print!(
                "PERF BENCH START build={} phases={} phase_sec={:.1} {}",
                build(),
                PHASES.len(),
                self.duration,
                self.bench_context_label
            );
            self.next(0);
        }
        fn restore(&mut self) {
            self.phase = None;
            if self.bench_restore_cb.is_valid() {
                self.bench_restore_cb.callv(&VarArray::new());
            }
            self.text("DebugBenchButton", "BENCH");
        }
        #[func]
        fn cancel_bench(&mut self) {
            if self.phase.is_none() {
                return;
            }
            self.restore();
            self.show("Status", false);
            godot_print!("PERF BENCH CANCELLED (settings restored)");
        }
        fn next(&mut self, index: usize) {
            if let Some(&phase) = PHASES.get(index) {
                self.phase = Some(index);
                if self.bench_apply_cb.is_valid() {
                    self.bench_apply_cb.callv(&varray![phase]);
                }
                self.bench = Sample::default();
                self.settle = 2;
                self.text("DebugBenchButton", "STOP");
                self.text(
                    "Status",
                    &format!("BENCH {}/{}: {}", index + 1, PHASES.len(), phase),
                );
            } else {
                self.restore();
                self.text("Status", "BENCH DONE");
                self.table();
                godot_print!("PERF BENCH DONE (settings restored)");
            }
            self.show("Status", true);
        }
        fn table(&self) {
            let mut grid = self.node(GRID);
            for mut n in grid.get_children().iter_shared() {
                n.queue_free();
            }
            let extra = if self.bench_context_label.is_empty() {
                String::new()
            } else {
                format!(" — {}", self.bench_context_label)
            };
            self.text(
                "BenchResultsTable/Layout/Header/Title",
                &format!("BENCH RESULTS ({}){}", build(), extra),
            );
            let mut row = |cells: [String; 7], color: Color| {
                for (i, s) in cells.iter().enumerate() {
                    let mut cell = Label::new_alloc();
                    cell.set_text(s);
                    cell.set("mouse_filter", &2.to_variant());
                    cell.add_theme_font_size_override("font_size", 12);
                    cell.add_theme_color_override("font_color", color);
                    if i > 0 {
                        cell.set("horizontal_alignment", &2.to_variant());
                    }
                    grid.add_child(&cell);
                }
            };
            row(
                ["Phase", "FPS", "Worst", "Phys", "Proc", "DC", "Tris"].map(String::from),
                Color::from_rgba(0.98, 0.82, 0.28, 1.),
            );
            for d in self.bench_last_results.iter_shared() {
                let phase = d.at("phase").to::<GString>().to_string();
                let fps = d.at("avg_fps").to::<f64>();
                let color = if phase != "baseline" {
                    Color::from_rgba(0.92, 0.95, 0.98, 1.)
                } else if fps >= 30. {
                    Color::from_rgba(0.5, 0.95, 0.65, 1.)
                } else if fps >= 25. {
                    Color::from_rgba(0.98, 0.84, 0.35, 1.)
                } else {
                    Color::from_rgba(0.98, 0.45, 0.4, 1.)
                };
                row(
                    [
                        phase
                            .replace("traffic_hazards_off", "traffic_off")
                            .replace("render_scale_0.7", "scale_0.7"),
                        format!("{fps:.1}"),
                        format!("{:.1}ms", d.at("worst_ms").to::<f64>()),
                        format!("{:.2}ms", d.at("avg_phys_ms").to::<f64>()),
                        format!("{:.1}ms", d.at("avg_proc_ms").to::<f64>()),
                        d.at("avg_dc").stringify().to_string(),
                        format!("{:.0}k", d.at("avg_tris").to::<i64>() as f64 / 1000.),
                    ],
                    color,
                );
            }
            self.show(TABLE, true);
        }
        #[func]
        fn gather_stats(tree: Option<Gd<SceneTree>>) -> VarDictionary {
            let mut result = VarDictionary::new();
            let fps = Engine::singleton().get_frames_per_second();
            result.set("fps", fps);
            result.set(
                "frame_ms",
                if fps > 0.01 {
                    snap(1000. / fps, 10.)
                } else {
                    0.
                },
            );
            for (key, id) in [
                ("draw_calls", Info::TOTAL_DRAW_CALLS_IN_FRAME),
                ("primitives", Info::TOTAL_PRIMITIVES_IN_FRAME),
                ("objects_in_frame", Info::TOTAL_OBJECTS_IN_FRAME),
            ] {
                result.set(key, info(id) as i64);
            }
            for (key, id) in [
                ("vram_mb", Info::VIDEO_MEM_USED),
                ("tex_mb", Info::TEXTURE_MEM_USED),
                ("buf_mb", Info::BUFFER_MEM_USED),
            ] {
                result.set(key, snap(info(id) as f64 / 1048576., 10.));
            }
            result.set(
                "nodes",
                if tree.is_some() {
                    monitor(&mut performance(), monitor_id("OBJECT_NODE_COUNT")) as i64
                } else {
                    0
                },
            );
            result
        }
        fn refresh(&self) {
            let d = Self::gather_stats(Some(self.base().get_tree()));
            let value = |key: &str| d.at(key).stringify().to_string();
            let flag = |key: &str, n: i64| {
                if d.at(key).to::<i64>() < n {
                    "OK"
                } else {
                    "OVER"
                }
            };
            self.text("Stats/Values",&format!("FPS: {} ({} ms)\nDraw Calls: {} [{} <500]\nPrimitives: {} [{} <350k]\nObjects: {} | Nodes: {}\nVRAM: {} MB (Tex {} | Buf {})",d.at("fps").to::<f64>() as i64,value("frame_ms"),value("draw_calls"),flag("draw_calls",500),value("primitives"),flag("primitives",350000),value("objects_in_frame"),value("nodes"),value("vram_mb"),value("tex_mb"),value("buf_mb")));
        }
    }
}
