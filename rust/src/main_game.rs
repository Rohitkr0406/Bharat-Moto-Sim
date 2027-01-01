#![allow(non_snake_case)]
use crate::{
    career::CareerRecord, session::RideSession, storage::RideFiles, tracker::RideCoach,
    world::RideBuilder,
};
use godot::{
    classes::{ClassDb, Control, Engine, InputEvent, PackedScene, Time, notify::NodeNotification},
    global::Key,
    prelude::*,
};
type N = Gd<Node>;
type D = VarDictionary;
type V = Variant;
const SAVE: &str = "user://career_progress.json";
#[derive(GodotClass)]
#[class(base=Node,init)]
struct Main {
    base: Base<Node>,
    #[var]
    ui: D,
    #[var]
    plan: D,
    #[var]
    _session: Option<Gd<RideSession>>,
    #[var]
    _progress: D,
    #[var]
    _bench_snapshot: D,
    #[var]
    _showroom: Option<N>,
    #[var]
    _menu_layer: Option<N>,
    #[var]
    _ride_bar_layer: Option<N>,
    #[var]
    _pause_layer: Option<N>,
    #[var]
    _settings_layer: Option<N>,
    #[var]
    _handbook_layer: Option<N>,
    #[var]
    _debrief_layer: Option<N>,
    #[var]
    _quit_confirm_layer: Option<N>,
    #[var]
    _hud_preview_layer: Option<N>,
    #[var]
    _loading_layer: Option<N>,
    #[var]
    _loading_title_lbl: Option<N>,
    #[var]
    _loading_sub_lbl: Option<N>,
    #[var]
    _loading_in_progress: bool,
    #[var]
    _debug_stats: Option<N>,
    #[var]
    _settings_panel: Option<N>,
    #[var]
    _pause_panel: Option<N>,
    #[var]
    _handbook_panel: Option<N>,
    #[var]
    _debrief_panel: Option<N>,
    #[var]
    _quit_confirm_panel: Option<N>,
    #[var]
    _debrief_lbl: Option<N>,
    #[var]
    _career_stats_lbl: Option<N>,
    #[var]
    _rto_badge_lbl: Option<N>,
    #[var]
    #[init(val="free_roam".into())]
    _active_menu_tab: GString,
    #[var]
    #[init(val="DaldaliGali".into())]
    _selected_free_roam_zone: GString,
    #[var]
    _selected_career_idx: i64,
    #[var]
    _context_line_lbl: Option<N>,
    #[var]
    _ride_now_btn: Option<N>,
    #[var]
    _debrief_stamp_lbl: Option<N>,
    #[var]
    _debrief_title_lbl: Option<N>,
    #[var]
    _debrief_bars_box: Option<N>,
    #[var]
    _debrief_chips_box: Option<N>,
    #[var]
    _pause_lesson_lbl: Option<N>,
    #[var]
    _kick_chk: Option<N>,
    #[var]
    _mir_chk: Option<N>,
    #[var]
    _coach_chk: Option<N>,
    #[var]
    _fps_chk: Option<N>,
    #[var]
    _edit_hud_btn: Option<N>,
    #[var]
    _settings_menu_btn: Option<N>,
    #[var]
    _settings_close_btn: Option<N>,
    #[var]
    _handbook_title_lbl: Option<N>,
    #[var]
    _handbook_diagram: Option<N>,
    #[var]
    _handbook_tips_box: Option<N>,
    #[var]
    _handbook_idx: i64,
    #[var]
    _handbook_prev_btn: Option<N>,
    #[var]
    _handbook_next_btn: Option<N>,
    #[var]
    _world_container: Option<N>,
    #[var]
    #[init(val = true)]
    _native_bike: bool,
    #[var]
    _rain: bool,
    #[var]
    _bike: Option<N>,
    #[var]
    _cockpit: Option<N>,
    #[var]
    _audio: Option<N>,
    #[var]
    _input: Option<N>,
    #[var]
    _hud: Option<N>,
    #[var]
    _hud_preview: Option<N>,
    #[var]
    _input_preview: Option<N>,
    #[var]
    _traffic: Option<N>,
    #[var]
    _lessons: Option<N>,
    #[var]
    _builder: Option<N>,
    #[var]
    #[init(val = true)]
    _tilt_enabled: bool,
    #[var]
    _selected_mode: i64,
    #[var]
    _kick_only_override: bool,
    #[var]
    #[init(val = true)]
    _mirrors_enabled: bool,
    #[var]
    #[init(val = true)]
    _coach_enabled: bool,
    #[var]
    _fps_overlay_enabled: bool,
    #[var]
    #[init(val = true)]
    _city_ambience_enabled: bool,
    #[var]
    #[init(val = 0.75)]
    _render_scale_3d: f64,
    #[var]
    _scale_opt: Option<N>,
    #[var]
    _quality_opt: Option<N>,
    #[var]
    _active_lesson_idx: i64,
    #[var]
    _session_active: bool,
    #[var]
    _perf_frames_left: i64,
    #[var]
    _perf_last_usec: i64,
    #[var]
    _load_start: i64,
    #[var]
    _load_last: i64,
    #[var]
    _smooth_frames: i64,
    #[var]
    _load_action: GString,
}
fn make(class: &str) -> N {
    ClassDb::singleton().instantiate(class).to()
}
fn static_call(class: &str, m: &str, a: &[V]) -> V {
    ClassDb::singleton().class_call_static(class, m, a)
}
fn now() -> i64 {
    Time::singleton().get_ticks_usec() as i64
}
fn col(s: &str) -> Color {
    Color::from_html(s).unwrap()
}
fn accent() -> Color {
    col("45f5d2")
}
fn text(d: &D, k: &str) -> String {
    d.get(k)
        .map_or_else(String::new, |v| v.stringify().to_string())
}
fn num(d: &D, k: &str) -> i64 {
    d.get(k).map_or(0, |v| {
        v.try_to::<i64>().unwrap_or_else(|_| v.to::<f64>() as i64)
    })
}
fn flag(d: &D, k: &str) -> bool {
    d.get(k).is_some_and(|v| v.to())
}
fn resolve(root: &N, v: V) -> V {
    match v.get_type() {
        VariantType::NODE_PATH => root.get_node_as::<Node>(&v.to::<NodePath>()).to_variant(),
        VariantType::DICTIONARY => {
            let mut out = D::new();
            for (k, val) in v.to::<D>().iter_shared() {
                out.set(&k, &resolve(root, val))
            }
            out.to_variant()
        }
        VariantType::ARRAY => {
            let mut out = VarArray::new();
            for val in v.to::<VarArray>().iter_shared() {
                out.push(&resolve(root, val))
            }
            out.to_variant()
        }
        _ => v,
    }
}
struct App(N);
impl App {
    fn n(&self, k: &str) -> N {
        self.0.get(k).to()
    }
    fn opt(&self, k: &str) -> Option<N> {
        self.0
            .get(k)
            .try_to::<N>()
            .ok()
            .filter(|n| n.is_instance_valid())
    }
    fn b(&self, k: &str) -> bool {
        self.0.get(k).to()
    }
    fn i(&self, k: &str) -> i32 {
        self.0.get(k).to()
    }
    fn s(&self, k: &str) -> GString {
        self.0.get(k).to()
    }
    fn put(&mut self, k: &str, v: impl ToGodot) {
        self.0.set(k, &v.to_variant())
    }
    fn refs(&self) -> D {
        self.0.get("ui").to()
    }
    fn visible(&self, k: &str) -> bool {
        self.n(k).get("visible").to()
    }
    fn show(&self, k: &str, v: bool) {
        self.n(k).set("visible", &v.to_variant())
    }
    fn label(&self, k: &str, v: &str) {
        self.n(k).set("text", &v.to_variant())
    }
    fn zone(&self) -> D {
        RideCoach::zone_info(RideCoach::districts(), self.s("_selected_free_roam_zone"))
    }
    fn lesson(&self) -> D {
        RideCoach::curriculum()
            .at(self.i("_active_lesson_idx") as usize)
            .to()
    }
    fn init(&mut self) {
        let mut tree = self.0.get_tree();
        tree.call("set_auto_accept_quit", &[false.to_variant()]);
        tree.call("set_quit_on_go_back", &[false.to_variant()]);
        self.put("_session", RideSession::new_gd());
        self.0.call("load_progress", &[SAVE.to_variant()]);
        self.scale(0.75);
        for (key, class) in [
            ("", "MotoNative"),
            ("_debug_stats", "DebugStatsOverlay"),
            ("_showroom", "GarageShowroom"),
            ("_builder", "RideBuilder"),
            ("_lessons", "RideCoach"),
            ("_traffic", "TrafficDirector"),
            ("_world_container", "Node3D"),
        ] {
            let mut n = make(class);
            if !key.is_empty() {
                self.put(key, n.clone())
            }
            if key == "_debug_stats" {
                for (prop, m) in [
                    ("bench_snapshot_cb", "_bench_take_snapshot"),
                    ("bench_apply_cb", "_bench_apply_phase"),
                    ("bench_restore_cb", "_bench_restore_snapshot"),
                ] {
                    n.set(prop, &self.0.callable(m).to_variant())
                }
            }
            if key == "_world_container" {
                n.set_name("ActiveWorld")
            }
            if key == "_showroom" {
                n.set_name("GarageShowroom")
            }
            self.0.add_child(&n);
            if key == "_lessons" {
                for sig in ["lesson_updated", "lesson_completed"] {
                    n.connect(sig, &self.0.callable(sig));
                }
            }
        }
        let root = load::<PackedScene>("res://scenes/ui/Interface.tscn")
            .instantiate()
            .unwrap();
        let mut refs = resolve(&root, root.get_meta("controls")).to::<D>();
        for (k, v) in refs.iter_shared() {
            if v.get_type() == VariantType::OBJECT {
                self.0.set(&StringName::from(&k.to::<GString>()), &v)
            }
        }
        let mut stack = vec![root.clone()];
        while let Some(mut n) = stack.pop() {
            stack.extend(n.get_children().iter_shared());
            if !n.has_meta("action") {
                continue;
            }
            let a = n.get_meta("action").to::<VarArray>();
            let key = a.at(0).to::<GString>();
            let sig = a.at(1).to::<GString>();
            let arg = a.at(2);
            let m = if sig == "pressed" { "press" } else { "change" };
            n.connect(
                &StringName::from(&sig),
                &self.0.callable(m).bindv(&varray![&key, &arg]),
            );
            if key == "item" {
                refs.set(format!("tab{}", arg.stringify()).as_str(), &n)
            } else if arg.is_nil() {
                refs.set(&key, &n)
            }
        }
        self.put("ui", refs);
        self.0.add_child(&root);
        self.n("_handbook_diagram")
            .connect("draw", &self.0.callable("diagram"));
        self.menu();
        self.progress();
        self.settings_ui();
        if Engine::singleton()
            .get_singleton("DisplayServer")
            .unwrap()
            .call("get_name", &[])
            .to::<GString>()
            != "headless"
        {
            let mut p = make("RidePrefetch");
            p.call(
                "configure",
                &[
                    static_call("BuildingKit", "mesh_keys", &[]),
                    static_call("BuildingKit", "directory", &[]),
                    self.0.callable("prepare").to_variant(),
                    self.0.callable("mesh").to_variant(),
                    self.0.callable("materials").to_variant(),
                    crate::map::StreetMap::patna()
                        .bind()
                        .default_spawn(Vector3::ZERO)
                        .origin
                        .to_variant(),
                ],
            );
            self.0.add_child(&p);
        }
    }
    fn scale(&mut self, v: f64) {
        self.put("_render_scale_3d", v);
        self.0
            .get_viewport()
            .unwrap()
            .set("scaling_3d_scale", &v.to_variant());
    }
    fn pause(&self, on: bool) {
        RideSession::controls(self.0.clone(), on);
        self.0.get_tree().set_pause(on);
        self.show("_pause_layer", on);
        if on {
            let l = self.lesson();
            let msg = if text(&l, "id") == "FREE_ROAM" {
                format!(
                    "FREE ROAM • {} — Explore all 5 districts freely",
                    text(&self.zone(), "title")
                )
            } else {
                format!("{}\n{}", text(&l, "title"), text(&l, "objective"))
            };
            self.label("_pause_lesson_lbl", &msg);
        }
    }
    fn settings(&mut self, on: bool) {
        if on {
            self.settings_ui()
        }
        if self.b("_session_active") && !self.visible("_pause_layer") {
            RideSession::controls(self.0.clone(), on);
            self.0.get_tree().set_pause(on)
        }
        self.show("_settings_layer", on)
    }
    fn preview(&mut self, on: bool, restore: bool) {
        for k in ["_hud_preview", "_input_preview"] {
            if let Some(mut n) = self.opt(k) {
                if k == "_hud_preview" && n.get("edit_mode").to::<bool>() {
                    n.call("set_edit_mode", &[false.to_variant()]);
                }
                n.queue_free();
                self.0.set(k, &V::nil())
            }
        }
        self.show("_hud_preview_layer", on);
        if restore && !self.b("_session_active") {
            self.show("_menu_layer", true)
        }
        if !on {
            return;
        }
        self.show("_menu_layer", false);
        let mode = self.i("_selected_mode");
        let mut input = make("RideInput");
        input.set("control_mode", &mode.to_variant());
        input.set(
            "tilt_override",
            &(self.b("_tilt_enabled") as i32).to_variant(),
        );
        self.0.add_child(&input);
        self.put("_input_preview", input.clone());
        let mut h = make("CockpitHUD");
        h.set("input_ctrl", &input.to_variant());
        h.connect("open_settings_requested", &self.0.callable("open_settings"));
        self.put("_hud_preview", h.clone());
        self.0.add_child(&h);
        h.call(
            "set_fps_overlay_visible",
            &[self.0.get("_fps_overlay_enabled")],
        );
        h.call("set_edit_mode", &[true.to_variant()]);
        let name = static_call("RideInput", "mode_to_name", &[mode.to_variant()]);
        self.n("_hud_preview_layer")
            .get_node_as::<Node>("PreviewHint")
            .set(
                "text",
                &format!("HUD LAYOUT PREVIEW ({})", name.stringify()).to_variant(),
            );
    }
    fn back(&mut self) -> bool {
        if self.visible("_quit_confirm_layer") {
            self.0.get_tree().quit()
        } else if self.visible("_handbook_layer") {
            self.show("_handbook_layer", false)
        } else if self.visible("_settings_layer") {
            self.settings(false)
        } else if self.opt("_hud_preview").is_some() {
            self.preview(false, true)
        } else if self.b("_session_active") {
            if self.visible("_debrief_layer") {
                self.garage()
            } else if let Some(mut h) = self.opt("_hud").filter(|n| n.get("edit_mode").to()) {
                h.call("set_edit_mode", &[false.to_variant()]);
            } else {
                self.pause(!self.visible("_pause_layer"))
            }
        } else if self.visible("_menu_layer") {
            self.show("_quit_confirm_layer", true)
        } else {
            return false;
        }
        true
    }
    fn garage(&mut self) {
        RideSession::leave(self.0.clone());
        self.n("_showroom")
            .call("set_showroom_active", &[true.to_variant()]);
        self.progress();
        self.menu();
        self.show("_menu_layer", true)
    }
    fn timing(&mut self, action: &str) {
        let t = now();
        self.put("_load_start", t);
        self.put("_load_last", t);
        self.put("_load_action", action);
        self.put("_smooth_frames", 0);
    }
    fn start(&mut self, idx: i32, zone: GString) {
        if self.b("_loading_in_progress") {
            return;
        }
        self.timing("start");
        self.put("_loading_in_progress", true);
        let plan = RideSession::plan(self.0.clone(), idx, RideCoach::curriculum(), zone);
        let free = flag(&plan, "free");
        let title = if free {
            format!("LOADING {}", text(&plan, "zone").to_uppercase())
        } else {
            "LOADING LESSON".into()
        };
        self.label("_loading_title_lbl", &title);
        self.label(
            "_loading_sub_lbl",
            &if free {
                "Building roads, modular buildings & traffic...".into()
            } else {
                text(&self.lesson(), "title")
            },
        );
        self.show("_loading_layer", true);
        self.put("plan", plan);
        self.0.get_tree().call(
            "connect",
            &[
                "process_frame".to_variant(),
                self.0.callable("finish_loading").to_variant(),
                4.to_variant(),
            ],
        );
    }
    fn launch(&mut self, restart: bool) {
        let start = self.0.get("_load_start").to();
        let mut t = start;
        let n = self.0.clone();
        let lesson = self.lesson();
        let kick = self.b("_kick_only_override") || flag(&lesson, "kick_only");
        let mut session = n.get("_session").to::<Gd<RideSession>>();
        if !restart {
            t = RideBuilder::perf_mark("loading_frame".into(), t);
            RideSession::leave(n.clone());
            t = RideBuilder::perf_mark("teardown".into(), t);
        }
        RideSession::enter(n.clone(), restart);
        if !restart {
            let plan = n.get("plan").to::<D>();
            let free = flag(&plan, "free");
            let zone = plan.at("zone").to::<GString>();
            let body = if self.b("_native_bike") {
                make("MotorcycleBody")
            } else {
                load::<Resource>("res://tests/ReferenceBike.gd")
                    .call("new", &[])
                    .to()
            };
            RideSession::mount(
                n.clone(),
                body,
                ClassDb::singleton().instantiate("BikeConfig").to(),
                make("CockpitAnimator"),
                make("RideSound"),
                make("RideInput"),
                make("CockpitHUD"),
                kick,
                RideBuilder::get_mirror_update_stride(RideBuilder::quality()),
            );
            t = RideBuilder::perf_mark("bike_and_hud".into(), t);
            let built = RideSession::build(n.clone(), lesson.at("world").to(), free, zone.clone());
            t = RideBuilder::perf_mark("build_world".into(), t);
            if !built.contains_key("root") {
                // A failed builder may still own the partially assembled zone.
                for mut child in self.n("_builder").get_children().iter_shared() {
                    child.queue_free();
                }
                self.put("_loading_in_progress", false);
                self.put("_load_action", "");
                self.show("_loading_layer", false);
                self.garage();
                self.label(
                    "_context_line_lbl",
                    "Could not load ride. Please try again.",
                );
                return;
            }
            let cycle = RideBuilder::mood() == "cycle";
            session.bind_mut().attach(
                n.clone(),
                built,
                free,
                zone,
                (cycle || self.b("_rain")).then(|| make("RideWeather")),
                cycle,
                RideBuilder::quality() == "high",
            );
            t = RideBuilder::perf_mark("add_world_to_tree".into(), t);
        }
        session.bind().reset_bike(n.clone(), kick);
        if restart {
            t = RideBuilder::perf_mark("restart_bike".into(), t)
        }
        RideSession::reset_traffic(n.clone(), restart);
        if restart {
            t = RideBuilder::perf_mark("restart_traffic".into(), t)
        }
        session.bind().launch(n.clone(), restart);
        self.show("_loading_layer", false);
        self.put("_loading_in_progress", false);
        if !restart {
            self.n("_debug_stats")
                .call("set_session_active", &[true.to_variant()]);
        }
        RideBuilder::perf_mark(
            if restart {
                "restart_hud_lesson"
            } else {
                "lesson_start"
            }
            .into(),
            t,
        );
        self.put(
            "_perf_last_usec",
            RideBuilder::perf_mark(
                if restart {
                    "TOTAL_restart_session"
                } else {
                    "TOTAL_start_session"
                }
                .into(),
                start,
            ),
        );
        self.put("_perf_frames_left", 10);
    }
    fn restart(&mut self) {
        if self.b("_loading_in_progress") {
            return;
        }
        if self.opt("_bike").is_none() || self.n("_world_container").get_child_count() == 0 {
            self.start(
                self.i("_active_lesson_idx"),
                self.s("_selected_free_roam_zone"),
            );
            return;
        }
        self.timing("restart");
        self.launch(true)
    }
}
fn tint(mut n: N, c: Color) {
    n.call(
        "add_theme_color_override",
        &["font_color".to_variant(), c.to_variant()],
    );
}
fn style(mut n: N, key: &str, active: bool, filled: bool) {
    let mut sb = ClassDb::singleton()
        .instantiate("StyleBoxFlat")
        .to::<Gd<Resource>>();
    let bg = if key == "panel" {
        Color::TRANSPARENT_BLACK
    } else if filled && active {
        accent()
    } else {
        col("101b34ef")
    };
    sb.set("bg_color", &bg.to_variant());
    sb.set(
        "border_color",
        &if active { accent() } else { col("34486b") }.to_variant(),
    );
    sb.call(
        "set_border_width_all",
        &[if active && !filled { 3 } else { 1 }.to_variant()],
    );
    sb.call("set_corner_radius_all", &[3.to_variant()]);
    n.call(
        "add_theme_stylebox_override",
        &[key.to_variant(), sb.to_variant()],
    );
    if filled {
        tint(n, if active { col("101b34") } else { Color::WHITE })
    }
}
fn clear(n: &mut N) {
    for mut child in n.get_children().iter_shared() {
        n.remove_child(&child);
        child.queue_free()
    }
}
fn star(mut n: N, on: bool) {
    let file = if on { "star_on" } else { "star_off" };
    n.set(
        "texture",
        &load::<Resource>(&format!("res://assets/textures/icons/{file}.png")).to_variant(),
    );
    n.set(
        "modulate",
        &if on { accent() } else { col("6b758ab8") }.to_variant(),
    );
}
fn stars(mut n: N, count: i64, size: f32) {
    clear(&mut n);
    for i in 0..3 {
        let mut icon = make("TextureRect");
        icon.set("custom_minimum_size", &Vector2::splat(size).to_variant());
        icon.set("expand_mode", &1.to_variant());
        star(icon.clone(), i < count);
        n.add_child(&icon)
    }
}
impl App {
    fn menu(&self) {
        let refs = self.refs();
        let tab = self.s("_active_menu_tab");
        let selected = self.s("_selected_free_roam_zone");
        let idx = self.i("_selected_career_idx");
        for (k, v) in refs.at("_menu_tab_btns").to::<D>().iter_shared() {
            let d = v.to::<D>();
            let on = k == tab.to_variant();
            refs.at("_menu_tab_views")
                .to::<D>()
                .at(&k)
                .to::<N>()
                .set("visible", &on.to_variant());
            d.at("stripe").to::<N>().set(
                "color",
                &if on {
                    accent()
                } else {
                    Color::TRANSPARENT_BLACK
                }
                .to_variant(),
            );
            style(d.at("btn").to(), "normal", on, false);
            tint(d.at("label").to(), if on { accent() } else { Color::WHITE });
        }
        for (key, button) in [("_fr_zone_btns", "btn"), ("_lesson_cards", "button")] {
            for (k, v) in refs.at(key).to::<D>().iter_shared() {
                let row = v.to::<D>();
                let active = if key == "_fr_zone_btns" {
                    k == selected.to_variant()
                } else {
                    num(&row, "idx") == idx as i64
                };
                style(row.at(button).to(), "normal", active, false);
                style(row.at("frame").to(), "panel", active, false)
            }
        }
        self.n("_showroom")
            .call("set_camera_preset", &[tab.to_variant()]);
        let msg = match tab.to_string().as_str() {
            "free_roam" => {
                let z = self.zone();
                format!("{} — {}", text(&z, "title"), text(&z, "description"))
            }
            "career" => {
                let d = RideCoach::curriculum().at(idx as usize).to::<D>();
                format!("{} — {}", text(&d, "title"), text(&d, "objective"))
            }
            _ => "Official Indian RTO ADTT — Zero line touches, foot-downs or stalls".into(),
        };
        self.label("_context_line_lbl", &msg);
    }
    fn progress(&self) {
        let refs = self.refs();
        if refs.is_empty() {
            return;
        }
        let cards = refs.at("_lesson_cards").to::<D>();
        let progress = self.0.get("_progress").to::<D>();
        let (mut total, mut completed, mut count) = (0, 0, 0);
        for (i, l) in RideCoach::curriculum().iter_shared().enumerate() {
            let id = text(&l.to(), "id");
            if id == "FREE_ROAM" {
                continue;
            }
            let p = CareerRecord::lesson(progress.clone(), id.as_str().into());
            let best = num(&p, "best_stars");
            let passed = flag(&p, "completed");
            let attempts = num(&p, "attempts");
            let faults = num(&p, "best_faults").max(0);
            count += 1;
            total += best;
            completed += passed as i32;
            if let Some(v) = cards.get(id.as_str()) {
                let card = v.to::<D>();
                stars(card.at("stars_box").to(), best, 16.);
                let mut tag = card.at("tag_lbl").to::<N>();
                let msg = if passed {
                    format!("CLEARED • {faults} FAULTS")
                } else if attempts == 0 {
                    format!("STAGE {:02} • READY", i + 1)
                } else {
                    format!("ATTEMPTS: {attempts}")
                };
                tag.set("text", &msg.to_variant());
                tint(tag, if passed { col("57f3a7") } else { accent() });
            }
            if id == "L06_rto_license" {
                let d = refs.at("_rto_exam_card_refs").to::<D>();
                let ok = flag(&p, "rto_passed");
                stars(d.at("stars_box").to(), best, 18.);
                let mut status = d.at("status_lbl").to::<N>();
                status.set(
                    "text",
                    &if ok {
                        "STATUS: MCWG LICENSE APPROVED"
                    } else {
                        "STATUS: EXAM PENDING"
                    }
                    .to_variant(),
                );
                tint(status, if ok { col("57f3a7") } else { accent() });
                d.at("meta_lbl").to::<N>().set(
                    "text",
                    &if ok {
                        format!("Best faults {faults} • Attempts {attempts}")
                    } else {
                        format!("Attempts {attempts} • Zero faults required to pass")
                    }
                    .to_variant(),
                );
            }
        }
        self.label(
            "_career_stats_lbl",
            &format!("{total} / {} ★  ({completed}/{count})", count * 3),
        );
        let ok = flag(&progress, "rto_license_earned");
        self.label(
            "_rto_badge_lbl",
            if ok { "RTO PASSED" } else { "RTO PENDING" },
        );
        tint(
            self.n("_rto_badge_lbl"),
            if ok { col("57f3a7") } else { accent() },
        );
    }
    fn settings_ui(&self) {
        let refs = self.refs();
        for (k, v) in refs.at("_mode_buttons").to::<D>().iter_shared() {
            style(
                v.to(),
                "normal",
                k.to::<i32>() == self.i("_selected_mode"),
                true,
            )
        }
        for (k, prop) in [
            ("_kick_chk", "_kick_only_override"),
            ("_mir_chk", "_mirrors_enabled"),
            ("_coach_chk", "_coach_enabled"),
            ("_fps_chk", "_fps_overlay_enabled"),
        ] {
            self.n(k).call("set_pressed_no_signal", &[self.0.get(prop)]);
        }
        let ride = self.b("_session_active");
        self.show("_settings_menu_btn", ride);
        self.label("_settings_close_btn", if ride { "Resume" } else { "Close" });
        self.n("_edit_hud_btn").set("disabled", &false.to_variant());
        self.n("_scale_opt").call(
            "select",
            &[((self.0.get("_render_scale_3d").to::<f64>() >= 0.99) as i32).to_variant()],
        );
        self.n("_quality_opt").call(
            "select",
            &[match RideBuilder::quality().to_string().as_str() {
                "low" => 0,
                "high" => 2,
                _ => 1,
            }
            .to_variant()],
        );
    }
    fn handbook(&mut self, i: i32) {
        let i = i.clamp(0, 4);
        self.put("_handbook_idx", i);
        let root = self.0.get_node_as::<Node>("Interface");
        let topic = root
            .get_meta("topics")
            .to::<VarArray>()
            .at(i as usize)
            .to::<D>();
        self.label("_handbook_title_lbl", &text(&topic, "title"));
        let mut tips = self.n("_handbook_tips_box");
        clear(&mut tips);
        let mut sample = load::<PackedScene>(&format!("res://scenes/ui/Tips{i}.tscn"))
            .instantiate()
            .unwrap();
        for c in sample.get_children().iter_shared() {
            sample.remove_child(&c);
            tips.add_child(&c)
        }
        sample.free();
        for (j, v) in self
            .refs()
            .at("_handbook_topic_btns")
            .to::<VarArray>()
            .iter_shared()
            .enumerate()
        {
            style(v.to(), "normal", j as i32 == i, true)
        }
        self.n("_handbook_prev_btn")
            .set("disabled", &(i == 0).to_variant());
        self.n("_handbook_next_btn")
            .set("disabled", &(i == 4).to_variant());
        self.show("_handbook_layer", true);
        self.n("_handbook_diagram").call("queue_redraw", &[]);
    }
    fn press(&mut self, key: &str, arg: V) {
        let idx = arg.try_to::<i32>().unwrap_or_default();
        match key {
            "hb_btn" | "handbook_btn" => self.handbook(0),
            "tb" => self.handbook(idx),
            "_handbook_prev_btn" => self.handbook(self.i("_handbook_idx") - 1),
            "_handbook_next_btn" => self.handbook(self.i("_handbook_idx") + 1),
            "close_btn" => self.show("_handbook_layer", false),
            "cfg_btn" | "settings_btn" => self.settings(true),
            "_settings_close_btn" => self.settings(false),
            "menu_btn" | "menu" | "_settings_menu_btn" => self.garage(),
            "cancel_btn" => self.show("_quit_confirm_layer", false),
            "exit_btn" => self.0.get_tree().quit(),
            "tbtn" => {
                self.put("_active_menu_tab", arg);
                self.menu()
            }
            "zbtn" => {
                if self.0.get("_selected_free_roam_zone") == arg {
                    self.start(RideCoach::free_index(RideCoach::curriculum()), arg.to())
                } else {
                    self.put("_selected_free_roam_zone", arg);
                    self.menu()
                }
            }
            "btn" => {
                if self.i("_selected_career_idx") == idx {
                    self.start(idx, GString::new())
                } else {
                    self.put("_selected_career_idx", idx);
                    self.menu()
                }
            }
            "rto_btn" => self.start(idx, GString::new()),
            "_ride_now_btn" => match self.s("_active_menu_tab").to_string().as_str() {
                "free_roam" => self.start(
                    RideCoach::free_index(RideCoach::curriculum()),
                    self.s("_selected_free_roam_zone"),
                ),
                "career" => self.start(self.i("_selected_career_idx"), GString::new()),
                _ => {
                    let i = RideCoach::curriculum()
                        .iter_shared()
                        .position(|r| text(&r.to(), "id") == "L06_rto_license")
                        .unwrap();
                    self.start(i as i32, GString::new())
                }
            },
            "restart_btn" | "retry" => self.restart(),
            "pause_btn" => self.pause(!self.visible("_pause_layer")),
            "resume_btn" => self.pause(false),
            "camera" => {
                self.n("_cockpit").call("toggle_camera", &[]);
                self.pause(false)
            }
            "item" => self.refs().at("tabs").to::<N>().set("current_tab", &arg),
            "b" => {
                self.put("_selected_mode", idx);
                for k in ["_input", "_input_preview"] {
                    if let Some(mut input) = self.opt(k) {
                        input.call("set_control_mode", &[idx.to_variant()]);
                    }
                }
                self.settings_ui()
            }
            "layout" | "_edit_hud_btn" => {
                self.show("_settings_layer", false);
                self.pause(false);
                if let Some(mut h) = self.opt("_hud") {
                    h.call("set_edit_mode", &[true.to_variant()]);
                } else {
                    self.preview(true, false)
                }
            }
            "bench_btn" => {
                self.show("_settings_layer", false);
                self.pause(false);
                let mut stats = self.n("_debug_stats");
                stats.call("set_overlay_enabled", &[true.to_variant()]);
                self.refs()
                    .at("dbg_chk")
                    .to::<N>()
                    .call("set_pressed_no_signal", &[true.to_variant()]);
                stats.call("start_bench", &[10f64.to_variant()]);
            }
            _ => godot_warn!("Unknown button {key}"),
        }
    }
    fn change(&mut self, key: &str, v: V) {
        let idx = v.try_to::<i32>().unwrap_or_default() as usize;
        let preset = ["low", "medium", "high"][idx.min(2)];
        match key {
            "drag_area" => {
                let e = v.to::<Gd<InputEvent>>();
                if e.is_class("InputEventScreenDrag")
                    || (e.is_class("InputEventMouseMotion")
                        && e.get("button_mask").to::<i32>() & 1 != 0)
                {
                    self.n("_showroom").call(
                        "add_orbit_drag",
                        &[e.get("relative").to::<Vector2>().x.to_variant()],
                    );
                }
            }
            "tabs" => {
                for i in 0..6 {
                    style(
                        self.refs().at(format!("tab{i}").as_str()).to(),
                        "normal",
                        i == idx,
                        true,
                    )
                }
            }
            "tilt" => {
                self.put("_tilt_enabled", v.clone());
                for k in ["_input", "_input_preview"] {
                    if let Some(mut n) = self.opt(k) {
                        n.call("set_tilt_enabled", &[v.clone()]);
                    }
                }
                for k in ["_hud", "_hud_preview"] {
                    if let Some(mut n) = self.opt(k) {
                        n.call("_reset_all_touch_inputs", &[]);
                        n.call("_apply_current_layout", &[]);
                    }
                }
            }
            "_kick_chk" => {
                self.put("_kick_only_override", v.clone());
                if let Some(b) = self.opt("_bike") {
                    b.get("config")
                        .to::<Gd<Resource>>()
                        .set("kick_only_mode", &v)
                }
            }
            "_mir_chk" => {
                self.put("_mirrors_enabled", v.clone());
                if let Some(mut n) = self.opt("_cockpit") {
                    n.set("mirrors_enabled", &v)
                }
            }
            "rain" => self.put("_rain", v),
            "center" | "gain" => {
                static_call(
                    "CockpitAnimator",
                    if key == "center" {
                        "change_auto_center"
                    } else {
                        "change_sensitivity"
                    },
                    &[v],
                );
            }
            "_coach_chk" => {
                self.put("_coach_enabled", v.clone());
                if let Some(mut n) = self.opt("_bike") {
                    n.set_meta("beginner_coach_enabled", &v)
                }
                if let Some(mut h) = self.opt("_hud") {
                    h.call("set_coach_visible", &[v]);
                }
            }
            "_fps_chk" => {
                self.put("_fps_overlay_enabled", v.clone());
                if let Some(mut h) = self.opt("_hud") {
                    h.call("set_fps_overlay_visible", &[v]);
                }
            }
            "dbg_chk" => {
                self.n("_debug_stats").call("set_overlay_enabled", &[v]);
            }
            "amb_chk" => {
                self.put("_city_ambience_enabled", v.clone());
                if let Some(mut n) = self.opt("_audio") {
                    n.set("city_ambience_enabled", &v)
                }
            }
            "_quality_opt" => {
                RideBuilder::apply_quality_preset(self.opt("_world_container"), preset.into());
                if let Some(mut rig) = self.opt("_cockpit") {
                    rig.set(
                        "mirror_update_stride",
                        &RideBuilder::get_mirror_update_stride(preset.into()).to_variant(),
                    )
                }
            }
            "gfx_opt" => RideBuilder::set_density(preset.into()),
            "tod_opt" => {
                RideBuilder::set_mood(["morning", "golden_hour", "dusk", "cycle"][idx].into())
            }
            "_scale_opt" => self.scale(if idx == 0 { 0.75 } else { 1. }),
            _ => godot_warn!("Unknown setting {key}"),
        }
    }
}
#[godot_api]
impl INode for Main {
    fn ready(&mut self) {
        let mut app = App(self.to_gd().upcast());
        let _guard = self.base_mut();
        app.init();
    }
    fn process(&mut self, _delta: f64) {
        if !self._load_action.is_empty() && self._session_active {
            let t = now();
            self._smooth_frames = if t - self._load_last <= 50000 {
                self._smooth_frames + 1
            } else {
                0
            };
            self._load_last = t;
            if self._smooth_frames >= 10 {
                godot_print!(
                    "PERF load {} smooth10_ms={:.1}",
                    self._load_action,
                    (t - self._load_start) as f64 / 1000.
                );
                self._load_action = GString::new();
            }
        }
        if self._perf_frames_left > 0 {
            self._perf_last_usec = RideBuilder::perf_mark(
                format!("frame_{}", 11 - self._perf_frames_left)
                    .as_str()
                    .into(),
                self._perf_last_usec,
            );
            self._perf_frames_left -= 1;
        }
        if self
            ._hud_preview
            .as_ref()
            .is_some_and(|h| !h.get("edit_mode").to::<bool>())
        {
            let mut app = App(self.to_gd().upcast());
            let _guard = self.base_mut();
            app.preview(false, true)
        }
    }
    fn on_notification(&mut self, n: NodeNotification) {
        if !matches!(
            n,
            NodeNotification::WM_CLOSE_REQUEST | NodeNotification::WM_GO_BACK_REQUEST
        ) || !self.base().is_inside_tree()
        {
            return;
        }
        match n {
            NodeNotification::WM_CLOSE_REQUEST => self.base().get_tree().quit(),
            NodeNotification::WM_GO_BACK_REQUEST if !self.ui.is_empty() => {
                if self._session_active
                    && self
                        ._hud
                        .clone()
                        .is_some_and(|mut h| h.call("has_active_ride_touches", &[]).to())
                {
                    return;
                }
                let mut a = App(self.to_gd().upcast());
                let _guard = self.base_mut();
                a.back();
            }
            _ => (),
        }
    }
    fn unhandled_input(&mut self, e: Gd<InputEvent>) {
        let mut vp = self.base().get_viewport().unwrap();
        if e.is_class("InputEventKey")
            && e.is_pressed()
            && !e.is_echo()
            && e.get("keycode").to::<i32>() == Key::F3.ord()
        {
            if let Some(stats) = self._debug_stats.as_mut() {
                stats.call("toggle", &[]);
            }
            vp.set_input_as_handled();
        } else if e.is_action_pressed("ui_cancel") {
            let mut a = App(self.to_gd().upcast());
            let _guard = self.base_mut();
            if a.back() {
                vp.set_input_as_handled()
            }
        }
    }
}
#[godot_api]
impl Main {
    #[func]
    fn load_progress(
        &mut self,
        #[opt(default = "user://career_progress.json")] path: GString,
    ) -> bool {
        let data = RideFiles::read_map(path).try_to::<D>();
        let ok = data.is_ok();
        self._progress = CareerRecord::restore(data.unwrap_or_default());
        ok
    }
    #[func]
    fn save_progress(&self, #[opt(default = "user://career_progress.json")] path: GString
    ) -> bool {
        RideFiles::write_map(path, self._progress.clone())
    }
    #[func]
    fn get_lesson_progress(&self, id: GString) -> D {
        CareerRecord::lesson(self._progress.clone(), id)
    }
    #[func]
    fn record_lesson_result(
        &mut self,
        summary: D,
        #[opt(default = "user://career_progress.json")] path: GString,
    ) -> D {
        let mut result = CareerRecord::record(self._progress.clone(), summary);
        if result.is_empty() {
            result.set("is_new_best_stars", false);
            result.set("is_new_rto_pass", false)
        } else {
            self.save_progress(path);
            let app = App(self.to_gd().upcast());
            let _guard = self.base_mut();
            app.progress()
        }
        result
    }
    #[func]
    fn prepare(&self) {
        crate::kit::BuildingKit::ensure_loaded()
    }
    #[func]
    fn mesh(&self, k: GString, t: i32, s: i32) -> Option<Gd<Resource>> {
        crate::kit::BuildingKit::get_variant_mesh(k, t, s)
    }
    #[func]
    fn materials(&self) -> V {
        static_call("RideWorld", "street_materials", &[])
    }
    #[func(gd_self)]
    fn press(this: Gd<Self>, key: GString, arg: V) {
        App(this.upcast()).press(&key.to_string(), arg)
    }
    #[func(gd_self)]
    fn change(this: Gd<Self>, v: V, key: GString, _arg: V) {
        App(this.upcast()).change(&key.to_string(), v)
    }
    #[func(gd_self)]
    fn _set_paused(this: Gd<Self>, paused: bool) {
        App(this.upcast()).pause(paused)
    }
    #[func(gd_self)]
    fn _handle_back_action(this: Gd<Self>) -> bool {
        App(this.upcast()).back()
    }
    #[func(gd_self)]
    fn _exit_menu_hud_preview(this: Gd<Self>, #[opt(default = true)] restore: bool) {
        App(this.upcast()).preview(false, restore)
    }
    #[func(gd_self)]
    fn open_settings(this: Gd<Self>) {
        let mut app = App(this.upcast());
        if app.opt("_hud_preview").is_some() {
            app.preview(false, true)
        }
        app.settings(true)
    }
    #[func(gd_self)]
    fn start_free_roam(this: Gd<Self>, #[opt(default = "CityArterial")] zone: GString) {
        App(this.upcast()).start(RideCoach::free_index(RideCoach::curriculum()), zone)
    }
    #[func(gd_self)]
    fn _start_session(this: Gd<Self>, idx: i32, #[opt(default = "")] zone: GString) {
        App(this.upcast()).start(idx, zone)
    }
    #[func(gd_self)]
    fn finish_loading(this: Gd<Self>) {
        App(this.upcast()).launch(false)
    }
    #[func(gd_self)]
    fn _restart_session(this: Gd<Self>) {
        App(this.upcast()).restart()
    }
    #[func(gd_self)]
    fn _teardown_session(this: Gd<Self>) {
        RideSession::leave(this.upcast())
    }
    #[func(gd_self)]
    fn _return_to_main_menu(this: Gd<Self>) {
        App(this.upcast()).garage()
    }
    #[func]
    fn _connect_ride_hud(&self) {
        let mut hud = self._hud.clone().unwrap();
        for (sig, m) in [
            ("open_settings_requested", "open_settings"),
            ("exit_to_menu_requested", "_return_to_main_menu"),
            ("camera_toggle_requested", "camera"),
            ("shoulder_check_changed", "shoulder"),
            ("mode_changed", "mode"),
            ("zone_warp_requested", "zone_changed"),
        ] {
            hud.connect(sig, &self.base().callable(m));
        }
    }
    #[func]
    fn camera(&mut self) {
        if let Some(n) = self._cockpit.as_mut() {
            n.call("toggle_camera", &[]);
        }
    }
    #[func]
    fn shoulder(&mut self, dir: i32) {
        if let Some(n) = self._cockpit.as_mut() {
            n.set("shoulder_check_dir", &dir.to_variant())
        }
    }
    #[func]
    fn mode(&mut self, m: i64) {
        self._selected_mode = m
    }
    #[func(gd_self)]
    fn warp(this: Gd<Self>, id: GString) {
        // Use the same teleport and feedback path as the HUD's zone buttons.
        let app = App(this.upcast());
        if let Some(mut hud) = app.opt("_hud")
            && hud.get("_free_roam_active").to::<bool>()
            && RideCoach::districts()
                .iter_shared()
                .any(|row| row.at("id").to::<GString>() == id)
        {
            hud.call("warp", &[id.to_variant()]);
        }
    }
    #[func(gd_self)]
    fn zone_changed(this: Gd<Self>, id: GString) {
        let mut app = App(this.upcast());
        app.put("_selected_free_roam_zone", id.clone());
        app.n("_traffic")
            .call("update_sleep_states", &[true.to_variant()]);
    }
    #[func]
    fn lesson_updated(&mut self, title: GString, goal: GString) {
        if let Some(h) = self._hud.as_mut() {
            h.call(
                "set_lesson_status",
                &[title.to_variant(), goal.to_variant()],
            );
        }
    }
    #[func]
    fn diagram(&self) {
        let mut c = self._handbook_diagram.clone().unwrap().cast::<Control>();
        let size = c.get_size();
        if size.x < 40. || size.y < 40. {
            return;
        }
        let ops = self
            .base()
            .get_node_as::<Node>("Interface")
            .get_meta("diagrams")
            .to::<VarArray>()
            .at(self._handbook_idx as usize)
            .to::<VarArray>();
        c.call(
            "draw_set_transform",
            &[
                Vector2::ZERO.to_variant(),
                0f64.to_variant(),
                (size / Vector2::new(500., 320.)).to_variant(),
            ],
        );
        for v in ops.iter_shared() {
            let a = v.to::<VarArray>();
            let name = a.at(0).to::<GString>().to_string();
            if matches!(
                name.as_str(),
                "draw_rect"
                    | "draw_arc"
                    | "draw_circle"
                    | "draw_line"
                    | "draw_string"
                    | "draw_polyline"
                    | "draw_colored_polygon"
            ) {
                let args = a.at(1).to::<VarArray>().iter_shared().collect::<Vec<_>>();
                c.call(name.as_str(), &args);
            }
        }
    }
    #[func(gd_self)]
    fn lesson_completed(mut this: Gd<Self>, summary: D) {
        let delta = this
            .bind_mut()
            .record_lesson_result(summary.clone(), SAVE.into());
        App(this.upcast()).debrief(summary, delta)
    }
    #[func]
    fn _bench_take_snapshot(&mut self) {
        let Some(world) = self._world_container.clone() else {
            return;
        };
        let traffic = self._traffic.clone().unwrap();
        let mut snap = D::new();
        let mut proc = D::new();
        proc.set(&traffic, traffic.is_processing());
        let mut lights = D::new();
        let mut glow = D::new();
        let mut stack = vec![world];
        while let Some(n) = stack.pop() {
            stack.extend(n.get_children().iter_shared());
            if n.is_class("CityLifeDirector") {
                proc.set(&n, n.is_processing())
            }
            if n.is_class("DirectionalLight3D") {
                lights.set(&n, &n.get("shadow_enabled"))
            }
            if n.is_class("WorldEnvironment") {
                if let Ok(env) = n.get("environment").try_to::<Gd<Resource>>() {
                    glow.set(&env, &env.get("glow_enabled"))
                }
            }
        }
        let mut actors = D::new();
        let cars = traffic
            .get("agents")
            .to::<Array<Gd<crate::vehicle::TrafficAgent>>>();
        let hazards = traffic
            .get("hazards")
            .to::<Array<Gd<crate::hazard::GaliHazardAI>>>();
        for a in cars
            .iter_shared()
            .map(|a| a.upcast::<Node>())
            .chain(hazards.iter_shared().map(|a| a.upcast::<Node>()))
        {
            if a.is_instance_valid() {
                actors.set(&a, &varray![&a.get("visible"), &a.get("is_sleeping")]);
            }
        }
        snap.set("actors", &actors);
        snap.set("proc", &proc);
        snap.set("shadow_enabled", &lights);
        snap.set("glow_enabled", &glow);
        snap.set(
            "scale",
            &self.base().get_viewport().unwrap().get("scaling_3d_scale"),
        );
        if let Some(rig) = &self._cockpit {
            snap.set("mirrors", &rig.get("mirrors_enabled"))
        }
        self._bench_snapshot = snap;
        if let Some(stats) = self._debug_stats.as_mut() {
            stats.set(
                "bench_context_label",
                &format!(
                    "{} {:.2}",
                    RideBuilder::quality().to_string().to_uppercase(),
                    self._render_scale_3d
                )
                .to_variant(),
            );
        }
    }
    #[func]
    fn _bench_restore_snapshot(&self) {
        self._bench_apply_phase("baseline".into())
    }
    #[func]
    fn _bench_apply_phase(&self, phase: GString) {
        let d = &self._bench_snapshot;
        if d.is_empty() {
            return;
        }
        let off = phase == "traffic_hazards_off";
        for (key, p) in [
            ("shadow_enabled", "shadows_off"),
            ("glow_enabled", "glow_off"),
        ] {
            for (k, v) in d.at(key).to::<D>().iter_shared() {
                if let Ok(mut n) = k.try_to::<Gd<Object>>() {
                    if n.is_instance_valid() {
                        n.set(key, &if phase == p { false.to_variant() } else { v })
                    }
                }
            }
        }
        if let (Some(mut rig), Some(v)) = (self._cockpit.clone(), d.get("mirrors")) {
            rig.set(
                "mirrors_enabled",
                &if phase == "mirrors_off" {
                    false.to_variant()
                } else {
                    v
                },
            )
        }
        self.base().get_viewport().unwrap().set(
            "scaling_3d_scale",
            &if phase == "render_scale_0.7" {
                0.7.to_variant()
            } else {
                d.at("scale")
            },
        );
        for (k, v) in d.at("proc").to::<D>().iter_shared() {
            if let Ok(mut n) = k.try_to::<N>() {
                if n.is_instance_valid() {
                    n.set_process(!off && v.to())
                }
            }
        }
        for (k, v) in d.at("actors").to::<D>().iter_shared() {
            if let Ok(mut n) = k.try_to::<N>() {
                if n.is_instance_valid() {
                    let state = v.to::<VarArray>();
                    n.set("visible", &(!off && state.at(0).to::<bool>()).to_variant());
                    n.call(
                        "set_sleeping",
                        &[(off || state.at(1).to::<bool>()).to_variant()],
                    );
                }
            }
        }
        if !off {
            if let Some(mut traffic) = self._traffic.clone() {
                traffic.call("update_sleep_states", &[true.to_variant()]);
            }
        }
    }
}
fn caption(s: &str, c: Color) -> N {
    let mut n = make("Label");
    n.set("text", &s.to_variant());
    n.set(
        "theme_override_fonts/font",
        &load::<Resource>("res://assets/fonts/race-Barlow-SemiBold.ttf").to_variant(),
    );
    n.set("theme_override_font_sizes/font_size", &15.to_variant());
    tint(n.clone(), c);
    n
}
fn score(mut root: N, title: &str, v: i64, c: Color) {
    let mut row = make("HBoxContainer");
    let mut label = caption(title, Color::WHITE);
    label.set("custom_minimum_size", &Vector2::new(190., 22.).to_variant());
    row.add_child(&label);
    let mut bar = make("ProgressBar");
    bar.set("show_percentage", &false.to_variant());
    bar.set("size_flags_horizontal", &3.to_variant());
    bar.set("value", &v.to_variant());
    let mut fill = ClassDb::singleton()
        .instantiate("StyleBoxFlat")
        .to::<Gd<Resource>>();
    fill.set("bg_color", &c.to_variant());
    bar.set("theme_override_styles/fill", &fill.to_variant());
    row.add_child(&bar);
    row.add_child(&caption(&format!("{v}/100"), c));
    root.add_child(&row)
}
impl App {
    fn debrief(&self, d: D, delta: D) {
        self.pause(false);
        self.show("_ride_bar_layer", false);
        RideSession::controls(self.0.clone(), true);
        let count = num(&d, "stars").clamp(0, 3);
        let passed = flag(&d, "rto_passed");
        let rto = flag(&d, "rto_mode");
        let green = col("57f3a7");
        let red = col("ff526b");
        for (i, n) in self
            .refs()
            .at("_debrief_star_rects")
            .to::<VarArray>()
            .iter_shared()
            .enumerate()
        {
            star(n.to(), (i as i64) < count)
        }
        self.label("_debrief_title_lbl", &text(&d, "lesson_title"));
        let (stamp, c) = if rto && passed {
            (
                if flag(&delta, "is_new_rto_pass") {
                    "RTO LICENSE PASSED • NEW BADGE UNLOCKED!"
                } else {
                    "RTO LICENSE PASSED"
                }
                .into(),
                green,
            )
        } else if rto {
            (
                format!("RTO TEST FAILED ({})", text(&d, "rto_fail_reason")),
                red,
            )
        } else {
            (
                format!(
                    "LESSON CLEARED ({count} / 3 STARS){}",
                    if flag(&delta, "is_new_best_stars") {
                        " • NEW BEST!"
                    } else {
                        ""
                    }
                ),
                accent(),
            )
        };
        self.label("_debrief_stamp_lbl", &stamp);
        tint(self.n("_debrief_stamp_lbl"), c);
        let mut bars = self.n("_debrief_bars_box");
        let mut chips = self.n("_debrief_chips_box");
        clear(&mut bars);
        clear(&mut chips);
        let faults = num(&d, "total_faults");
        score(
            bars.clone(),
            "Clean Riding Score",
            (100 - 18 * faults).clamp(0, 100),
            if faults == 0 { green } else { accent() },
        );
        let map = |k: &str| {
            d.get(k)
                .and_then(|v| v.try_to::<D>().ok())
                .unwrap_or_default()
        };
        let sections = map("rto_sections");
        if rto && !sections.is_empty() {
            score(
                bars.clone(),
                "Overall ADTT Score",
                num(&d, "rto_total_score"),
                if passed { green } else { red },
            );
            for (_, v) in sections.iter_shared() {
                if let Ok(sec) = v.try_to::<D>() {
                    score(
                        bars.clone(),
                        &text(&sec, "label"),
                        num(&sec, "score"),
                        match text(&sec, "status").as_str() {
                            "passed" => green,
                            "failed" => red,
                            _ => col("acbcda"),
                        },
                    )
                }
            }
        }
        for (k, v) in map("milestones").iter_shared() {
            let s = if let Ok(row) = v.try_to::<D>() {
                format!("✓ {} (x{})", text(&row, "label"), num(&row, "count").max(1))
            } else {
                format!("✓ {}", k.stringify())
            };
            chips.add_child(&caption(&s, green))
        }
        let errors = map("faults");
        if errors.is_empty() {
            chips.add_child(&caption("Zero Faults", green))
        }
        for (k, v) in errors.iter_shared() {
            chips.add_child(&caption(
                &format!("{}: {}", k.stringify(), v.stringify()),
                red,
            ))
        }
        self.label("_debrief_lbl", &format!("Total Faults: {faults}"));
        self.show("_debrief_layer", true);
    }
}
