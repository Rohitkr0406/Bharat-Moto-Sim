#![allow(non_snake_case)]
use crate::{hud::RideLayout, map::StreetMap, tracker::RideCoach, world::RideBuilder};
use godot::{
    classes::{
        CanvasLayer, Control, Engine, ICanvasLayer, InputEvent, PackedScene, Time,
        notify::NodeNotification,
    },
    prelude::*,
};
use std::collections::HashMap;
type C = Gd<Control>;
const SLIDERS: [(&str, &str, &str); 3] = [
    ("ClutchSlider", "_clutch_slider", "hud_clutch_pulled"),
    ("ThrottleSlider", "_throttle_slider", "hud_throttle"),
    ("FrontBrakeSlider", "_fbrake_slider", "hud_front_brake"),
];
const HOLD: [(&str, &str); 6] = [
    ("_btn_steer_l", "touch_steer_left"),
    ("_btn_steer_r", "touch_steer_right"),
    ("_rbrk_btn", "hud_rear_brake"),
    ("_horn_btn", "hud_horn"),
    ("_rev_walk_btn", "hud_reverse_walk"),
    ("_start_btn", "hud_self_start"),
];
const TAPS: [&str; 9] = [
    "_ind_l_btn",
    "_pass_btn",
    "_ind_r_btn",
    "_stand_btn",
    "_ign_btn",
    "_kill_btn",
    "_kick_unfold_btn",
    "_cfg_btn",
    "_zone_warp_btn",
];
fn color(hex: &str) -> Color {
    Color::from_html(hex).unwrap()
}
fn accent() -> Color {
    color("45f5d2")
}
fn green() -> Color {
    color("57f3a7")
}
fn red() -> Color {
    color("ff526b")
}
fn hit(c: C, p: Vector2, pad: f32) -> bool {
    c.is_visible_in_tree() && c.get_global_rect().grow(pad).contains_point(p)
}
fn paths(root: &C, key: &str) -> VarDictionary {
    let mut result = VarDictionary::new();
    for (k, v) in root.get_meta(key).to::<VarDictionary>().iter_shared() {
        result.set(&k, &root.get_node_as::<Node>(&v.to::<NodePath>()));
    }
    result
}
#[derive(GodotClass)]
#[class(base=CanvasLayer,init)]
struct CockpitHUD {
    base: Base<CanvasLayer>,
    bold: Option<Gd<Resource>>,
    semi: Option<Gd<Resource>>,
    #[var]
    bike_body: Option<Gd<Node3D>>,
    #[var]
    input_ctrl: Option<Gd<Node>>,
    #[var]
    view_rig: Option<Gd<Node>>,
    #[var]
    bench_control: Option<C>,
    #[var]
    customizer: Option<Gd<RideLayout>>,
    #[var]
    widgets: VarDictionary,
    #[var(get=get_edit_mode,set=set_edit_mode)]
    edit_mode: bool,
    #[var]
    _root: Option<C>,
    #[var]
    _gear_ladder_labels: VarDictionary,
    #[var]
    _free_roam_active: bool,
    #[var]
    #[init(val="CityArterial".into())]
    _free_roam_zone_id: GString,
    nodes: VarDictionary,
    zones: VarDictionary,
    holds: HashMap<i32, usize>,
    sliders: HashMap<i32, usize>,
    kick: Option<(i32, f32, u64)>,
    look: Option<i32>,
    connected: Option<Gd<Node>>,
    route: bool,
    coach: f64,
    recenter: f64,
    selected: String,
    drag: Option<Vector2>,
    top: bool,
    pulse: f64,
    chase: bool,
    glow: HashMap<InstanceId, Option<Color>>,
    clutch: f32,
    free: f32,
    bite: f32,
    engaged: bool,

    #[var]
    _dash_rpm: f64,
    #[var]
    _dash_max_rpm: f64,
    #[var]
    _dash_stall_rpm: f64,
    #[var]
    _dash_stall_risk: f64,
    #[var]
    _dash_speed_kmh: f64,
    #[var]
    _dash_gear_label: GString,
    #[var]
    _dash_gear_num: i32,
    #[var]
    _dash_engine_running: bool,
    #[var]
    _dash_ignition_on: bool,
    #[var]
    _dash_kill_run: bool,
    #[var]
    _dash_stand_down: bool,
    #[var]
    _dash_in_bite: bool,
    #[var]
    _dash_ind_left: bool,
    #[var]
    _dash_ind_right: bool,
    #[var]
    _dash_high_beam: bool,
    #[var]
    _dash_mode_short: GString,
    #[var]
    _ind_l_btn: Option<C>,
    #[var]
    _ind_r_btn: Option<C>,
    #[var]
    _pass_btn: Option<C>,
    #[var]
    _stand_btn: Option<C>,
    #[var]
    _ign_btn: Option<C>,
    #[var]
    _kill_btn: Option<C>,
    #[var]
    _kick_unfold_btn: Option<C>,
    #[var]
    _start_btn: Option<C>,
    #[var]
    _dash_canvas: Option<C>,
    #[var]
    _zone_warp_btn: Option<C>,
    #[var]
    _fps_panel: Option<C>,
}
#[godot_api]
impl ICanvasLayer for CockpitHUD {
    fn ready(&mut self) {
        self.base_mut().set_layer(10);
        self.bold = Some(load(
            "res://assets/fonts/race-BarlowCondensed-ExtraBoldItalic.ttf",
        ));
        self.semi = Some(load("res://assets/fonts/race-Barlow-SemiBold.ttf"));
        let r = load::<PackedScene>("res://scenes/ui/Cockpit.tscn").instantiate_as::<Control>();
        self.nodes = paths(&r, "controls");
        self.widgets = paths(&r, "widgets");
        self.zones = paths(&r, "_zone_warp_buttons");
        self._gear_ladder_labels = paths(&r, "_gear_ladder_labels");
        self._ind_l_btn = Some(self.c("_ind_l_btn"));
        self._ind_r_btn = Some(self.c("_ind_r_btn"));
        self._pass_btn = Some(self.c("_pass_btn"));
        self._stand_btn = Some(self.c("_stand_btn"));
        self._ign_btn = Some(self.c("_ign_btn"));
        self._kill_btn = Some(self.c("_kill_btn"));
        self._kick_unfold_btn = Some(self.c("_kick_unfold_btn"));
        self._start_btn = Some(self.c("_start_btn"));
        self._dash_canvas = Some(self.c("_dash_canvas"));
        self._zone_warp_btn = Some(self.c("_zone_warp_btn"));
        self._fps_panel = Some(self.c("_fps_panel"));
        self._root = Some(r.clone());
        self.base_mut().add_child(&r);
        let mut l = RideLayout::new_gd();
        for i in 0..3 {
            l.bind_mut().load_layout(i, GString::new());
        }
        self.customizer = Some(l);
        for key in TAPS
            .into_iter()
            .chain(["_hide_button", "dock", "reset_btn", "done_btn"])
        {
            self.c(key).connect("pressed", &self.cb("tap", key));
        }
        for (k, v) in self.zones.iter_shared() {
            v.to::<C>()
                .connect("pressed", &self.cb("warp", &k.to::<GString>().to_string()));
        }
        for (k, v) in self.widgets.iter_shared() {
            v.to::<C>().connect(
                "gui_input",
                &self.cb("edit_input", &k.to::<GString>().to_string()),
            );
        }
        for key in [
            "_dash_canvas",
            "_editor_grid_overlay",
            "rev_ico",
            "_throttle_bar_canvas",
            "_fbrake_bar_canvas",
            "_clutch_bar_canvas",
        ] {
            self.c(key).connect("draw", &self.cb("paint", key));
        }
        for key in ["scale", "opacity"] {
            self.c(&format!("_editor_{key}_slider"))
                .connect("value_changed", &self.cb("resize_widget", key));
        }
        self.c("_editor_snap_btn")
            .connect("toggled", &self.base().callable("snap"));
        self.nav()
            .connect("landmark_warp_requested", &self.base().callable("landmark"));
        if let Some(mut b) = self.bike_body.clone() {
            b.connect("coach_feedback", &self.base().callable("feedback"));
        }
        self.base().get_viewport().unwrap().connect(
            "size_changed",
            &self.base().callable("_apply_current_layout"),
        );
        let cb = self.base().callable("visibility_reset");
        self.base_mut().connect("visibility_changed", &cb);
        self.link();
        self.base_mut().call_deferred("_apply_current_layout", &[]);
    }
    fn process(&mut self, d: f64) {
        self.advance_hud(d)
    }
    fn exit_tree(&mut self) {
        self._reset_all_touch_inputs()
    }
    fn on_notification(&mut self, n: NodeNotification) {
        if matches!(
            n,
            NodeNotification::APPLICATION_FOCUS_OUT
                | NodeNotification::WM_WINDOW_FOCUS_OUT
                | NodeNotification::APPLICATION_PAUSED
        ) {
            self._reset_all_touch_inputs()
        }
    }
    fn unhandled_input(&mut self, e: Gd<InputEvent>) {
        if !self.edit_mode
            && self.base().is_visible()
            && e.is_class("InputEventScreenTouch")
            && e.is_pressed()
            && self.look.is_none()
        {
            if let Some(r) = self.view_rig.as_mut() {
                self.look = Some(e.get("index").to());
                r.set("looking", &true.to_variant());
            }
        }
    }
    fn input(&mut self, e: Gd<InputEvent>) {
        if self.edit_mode || !self._root.as_ref().is_some_and(|r| r.is_visible_in_tree()) {
            return;
        }
        let touch = e.is_class("InputEventScreenTouch");
        if !touch && !e.is_class("InputEventScreenDrag") {
            return;
        }
        let id = e.get("index").to();
        let p = e.get("position").to::<Vector2>();
        let handled = if touch {
            if e.is_pressed() && !e.is_canceled() {
                self.press(id, p)
            } else {
                if self.look == Some(id) {
                    self.look = None;
                    if let Some(r) = self.view_rig.as_mut() {
                        r.set("looking", &false.to_variant());
                    }
                }
                self.release(id)
            }
        } else if self.look == Some(id) {
            if let Some(r) = self.view_rig.as_mut() {
                r.call("drag_view", &[e.get("relative")]);
            }
            true
        } else if let Some((_, y, _)) = self.kick.filter(|k| k.0 == id) {
            self.c("_kick_bar")
                .set("value", &((p.y - y) / 48.).clamp(0., 1.).to_variant());
            true
        } else if let Some(&i) = self.sliders.get(&id) {
            self.slide(i, p.y);
            true
        } else {
            false
        };
        if handled {
            self.base().get_viewport().unwrap().set_input_as_handled();
        }
    }
}
#[godot_api]
impl CockpitHUD {
    #[signal]
    fn open_settings_requested();
    #[signal]
    fn exit_to_menu_requested();
    #[signal]
    fn camera_toggle_requested();
    #[signal]
    fn shoulder_check_changed(dir: i32);
    #[signal]
    fn mode_changed(new_mode: i32);
    #[signal]
    fn zone_warp_requested(zone_id: GString);
    fn cb(&self, m: &str, key: &str) -> Callable {
        self.base().callable(m).bindv(&varray![key])
    }
    fn c(&self, key: &str) -> C {
        self.nodes.at(key).to()
    }
    fn nav(&self) -> Gd<Node> {
        self.nodes.at("_navigator").to()
    }
    fn w(&self, key: &str) -> C {
        self.widgets.at(key).to()
    }
    fn layout(&self) -> Gd<RideLayout> {
        self.customizer.clone().unwrap()
    }
    fn vp(&self) -> Vector2 {
        self.base().get_viewport().unwrap().get_visible_rect().size
    }
    fn mode(&self) -> i32 {
        self.input_ctrl
            .as_ref()
            .map_or(0, |i| i.get("control_mode").to())
    }
    fn cfg(&self) -> VarDictionary {
        self.layout().bind_mut().get_mode_layout(self.mode())
    }
    fn drive(&self) -> Option<Gd<RefCounted>> {
        self.bike_body.as_ref()?.get("drivetrain").try_to().ok()
    }
    fn link(&mut self) {
        if self.connected == self.input_ctrl {
            return;
        }
        for (s, m) in [
            ("control_mode_changed", "mode_update"),
            ("tilt_recentered", "zeroed"),
        ] {
            let cb = self.base().callable(m);
            if let Some(old) = self.connected.as_mut().filter(|n| n.is_instance_valid()) {
                old.disconnect(s, &cb);
            }
            if let Some(new) = self.input_ctrl.as_mut() {
                new.connect(s, &cb);
            }
        }
        self.connected = self.input_ctrl.clone();
    }
    #[func]
    fn visibility_reset(&mut self) {
        if !self.base().is_visible() {
            self._reset_all_touch_inputs()
        }
    }
    #[func]
    fn mode_update(&mut self, m: i32, _name: GString) {
        self._reset_all_touch_inputs();
        self._apply_current_layout();
        self.base_mut()
            .emit_signal("mode_changed", &[m.to_variant()]);
    }
    #[func]
    fn zeroed(&mut self, _roll: f64) {
        self.recenter = 0.9;
        self._set_btn_active(self.c("_recenter_btn"), true, green());
    }
    #[func]
    fn has_active_ride_touches(&self) -> bool {
        self.kick.is_some() || !self.holds.is_empty() || !self.sliders.is_empty()
    }
    fn value(&self, i: usize, v: f32) {
        let mut s = self.c(SLIDERS[i].1);
        s.call("set_value_no_signal", &[v.to_variant()]);
        if let Some(mut n) = self.input_ctrl.as_ref().filter(|n| n.is_instance_valid()).cloned() {
            n.set(SLIDERS[i].2, &s.get("value"));
        }
    }
    fn slide(&self, i: usize, y: f32) {
        let r = self.c(SLIDERS[i].1).get_global_rect();
        let pad = (r.size.y * 0.06).clamp(4., 10.);
        self.value(
            i,
            1. - ((y - r.position.y - pad) / (r.size.y - 2. * pad).max(1.)).clamp(0., 1.),
        );
    }
    fn press(&mut self, id: i32, p: Vector2) -> bool {
        if self.bike_body.is_some() && hit(self.c("_kick_track"), p, 6.) {
            self.kick = Some((id, p.y, Time::singleton().get_ticks_msec()));
            self.c("_kick_bar").set("value", &0.to_variant());
            return true;
        }
        if hit(self.c("_clutch_pull_btn"), p, 4.) {
            self.sliders.retain(|_, i| *i != 0);
            self.value(0, 1.);
            return true;
        }
        for (i, (k, _, _)) in SLIDERS.iter().enumerate() {
            if hit(self.w(k), p, 3.) {
                self.sliders.retain(|_, j| i != *j);
                self.sliders.insert(id, i);
                self.slide(i, p.y);
                return true;
            }
        }
        for (i, (k, _)) in HOLD.iter().enumerate() {
            let b = self.c(k);
            if !b.get("disabled").to::<bool>() && hit(b, p, 6.) {
                self.holds.insert(id, i);
                self.sync();
                return true;
            }
        }
        for (k, m) in [("_g_up_btn", "shift_up"), ("_g_dn_btn", "shift_down")] {
            if hit(self.c(k), p, 6.) {
                if let Some(mut dt) = self.drive() {
                    let _guard = self.base_mut();
                    dt.call(m, &[]);
                }
                return true;
            }
        }
        if hit(self.c("_recenter_btn"), p, 6.) {
            if let Some(mut input) = self.input_ctrl.clone() {
                let _guard = self.base_mut();
                input.call("recenter_tilt", &[]);
            }
            return true;
        }
        if id > 0 {
            for k in TAPS {
                if hit(self.c(k), p, 4.) {
                    self.tap(k.into());
                    return true;
                }
            }
            let zone = self
                .zones
                .iter_shared()
                .find(|(_, v)| hit(v.to(), p, 2.))
                .map(|(k, _)| k.to::<GString>());
            if let Some(k) = zone {
                self.warp(k);
                return true;
            }
        }
        false
    }
    fn release(&mut self, id: i32) -> bool {
        let mut used = false;
        if let Some((_, _, t)) = self.kick.filter(|k| k.0 == id) {
            self.kick = None;
            used = true;
            let mut bar = self.c("_kick_bar");
            let v = bar.get("value").to::<f64>();
            bar.set("value", &0.to_variant());
            if v > 0.2 {
                let dt = ((Time::singleton().get_ticks_msec() - t) as f64 * 0.001).max(0.04);
                if let (Some(mut drive), Some(mut b)) = (self.drive(), self.bike_body.clone()) {
                    let _guard = self.base_mut();
                    drive.call("unfold_kick_lever", &[true.to_variant()]);
                    b.call(
                        "trigger_kick_start",
                        &[(v / (dt * 1.6)).clamp(0., 1.2).to_variant()],
                    );
                }
            }
        }
        if let Some(i) = self.sliders.remove(&id) {
            if i != 0 {
                self.value(i, 0.)
            }
            used = true
        }
        if self.holds.remove(&id).is_some() {
            self.sync();
            used = true
        }
        used
    }
    fn sync(&mut self) {
        for (i, (key, prop)) in HOLD.into_iter().enumerate() {
            let on = self.holds.values().any(|j| *j == i);
            if let Some(input) = self.input_ctrl.as_mut().filter(|n| n.is_instance_valid()) {
                input.set(
                    prop,
                    &if i == 2 {
                        (on as i32 as f64).to_variant()
                    } else {
                        on.to_variant()
                    },
                );
            }
            self._set_btn_active(
                self.c(key),
                on,
                match i {
                    2 => red(),
                    5 => green(),
                    _ => accent(),
                },
            );
        }
    }
    #[func]
    fn _reset_all_touch_inputs(&mut self) {
        self.look = None;
        self.holds.clear();
        self.sliders.clear();
        self.kick = None;
        if let Some(v) = self.view_rig.as_mut().filter(|v| v.is_instance_valid()) {
            v.set("looking", &false.to_variant());
        }
        if !self._root.as_ref().is_some_and(|n| n.is_instance_valid()) {
            return;
        }
        self.c("_kick_bar").set("value", &0.to_variant());
        self.value(1, 0.);
        self.value(2, 0.);
        self.sync();
    }
    #[func]
    fn reset_for_restart(&mut self) {
        self._reset_all_touch_inputs();
        self.value(0, 1.);
        self.coach = 0.;
        self.recenter = 0.;
        self.c("_coach_panel").hide();
        self.c("_zone_warp_drawer").hide();
        self.c("_coach_lbl").set("text", &"".to_variant());
    }

    #[func]
    fn tap(&mut self, id: GString) {
        let k = id.to_string();
        let k = k.as_str();
        match k {
            "done_btn" => self.set_edit_mode(false),
            "dock" => {
                self.top = !self.top;
                self._apply_current_layout()
            }
            "reset_btn" => {
                self.layout().bind_mut().reset_mode_default(self.mode());
                self.set_edit_mode(true)
            }
            "_hide_button" => {
                if !self.selected.is_empty() {
                    let mut row = self.row();
                    let hide = !hidden(&row);
                    row.set("hidden", hide);
                    self.label(k, if hide { "SHOW" } else { "HIDE" });
                    self._apply_current_layout()
                }
            }
            _ if self.edit_mode => (),
            "_cfg_btn" => {
                self.base_mut().emit_signal("open_settings_requested", &[]);
            }
            "_zone_warp_btn" => {
                if self._free_roam_active {
                    let mut c = self.c("_zone_warp_drawer");
                    let show = !c.is_visible();
                    c.set_visible(show);
                }
            }
            "_ind_l_btn" | "_ind_r_btn" | "_pass_btn" => {
                if let Some(b) = self.bike_body.as_mut() {
                    let (key, other) = match k {
                        "_ind_l_btn" => ("left_indicator_on", "right_indicator_on"),
                        "_ind_r_btn" => ("right_indicator_on", "left_indicator_on"),
                        _ => ("headlight_high_beam", ""),
                    };
                    let on = !b.get(key).to::<bool>();
                    b.set(key, &on.to_variant());
                    if on && !other.is_empty() {
                        b.set(other, &false.to_variant());
                    }
                }
            }
            _ => {
                if let Some(mut dt) = self.drive() {
                    let (m, prop) = match k {
                        "_stand_btn" => ("set_side_stand", "side_stand_down"),
                        "_ign_btn" => ("set_ignition", "ignition_on"),
                        "_kill_btn" => ("set_kill_switch", "kill_switch_run"),
                        "_kick_unfold_btn" => ("unfold_kick_lever", "kick_lever_unfolded"),
                        _ => return,
                    };
                    let on = !dt.get(prop).to::<bool>();
                    let _guard = self.base_mut();
                    dt.call(m, &[on.to_variant()]);
                }
            }
        }
    }
    fn label(&self, id: &str, s: &str) {
        self.c(id).set("text", &s.to_variant())
    }
    #[func]
    fn _set_btn_active(&mut self, mut btn: C, on: bool, col: Color) {
        let state = on.then_some(col);
        if self.glow.insert(btn.instance_id(), state).flatten() == state {
            return;
        }
        let mut style = btn.get_meta("norm_style").to::<Gd<Resource>>();
        if on {
            style = style.duplicate_resource();
            style.set(
                "bg_color",
                &Color::from_rgba(
                    col.r * 0.22 + 0.05,
                    col.g * 0.22 + 0.05,
                    col.b * 0.22 + 0.05,
                    0.84,
                )
                .to_variant(),
            );
            style.set("border_color", &col.to_variant());
            style.call("set_border_width_all", &[2.to_variant()]);
        }
        for key in ["normal", "hover"] {
            btn.call(
                "add_theme_stylebox_override",
                &[key.to_variant(), style.to_variant()],
            );
        }
    }
    #[func]
    fn set_coach_visible(&self, on: bool) {
        self.c("_coach_panel").set_visible(on && self.coach > 0.)
    }
    #[func]
    fn set_fps_overlay_visible(&self, on: bool) {
        self.c("_fps_panel").set_visible(on)
    }
    #[func]
    fn feedback(&mut self, _code: GString, msg: GString) {
        self.coach = 3.2;
        self.label("_coach_lbl", &msg.to_string());
        let mut c = self.c("_coach_panel");
        c.set_modulate(Color::WHITE);
        c.show();
    }
    fn title(&self) -> String {
        for row in RideCoach::districts().iter_shared() {
            if row.at("id").to::<GString>() == self._free_roam_zone_id {
                return row.at("title").to::<GString>().to_string();
            }
        }
        self._free_roam_zone_id.to_string()
    }
    #[func]
    fn set_free_roam_mode(&mut self, on: bool, #[opt(default = "CityArterial")] zone: GString) {
        self._free_roam_active = on;
        if !zone.is_empty() {
            self._free_roam_zone_id = zone
        }
        self.c("_zone_warp_btn").set_visible(on);
        if !on {
            self.c("_zone_warp_drawer").hide()
        }
    }
    #[func]
    fn set_lesson_status(&mut self, title: GString, objective: GString) {
        let free = title.to_string().to_lowercase().contains("free roam");
        self.set_free_roam_mode(free, self._free_roam_zone_id.clone());
        self.route = !title.is_empty();
        self.c("_lesson_banner").set_visible(self.route);
        self.label(
            "_lesson_tag_lbl",
            if free { "FREE ROAM" } else { "OBJECTIVE" },
        );
        self.label(
            "_lesson_title_lbl",
            &if free {
                self.title()
            } else {
                title.to_string()
            },
        );
        self.label(
            "_lesson_objective_lbl",
            &if free {
                "Open roads • 5 districts".into()
            } else {
                objective.to_string()
            },
        );
    }
    #[func]
    fn landmark(&mut self, _id: GString, p: Vector3) {
        if self._free_roam_active {
            if let Some(mut b) = self.bike_body.clone() {
                let mut tf = b.get_global_transform();
                tf.origin = p;
                let _guard = self.base_mut();
                b.call("reset_bike", &[tf.to_variant()]);
            }
        }
    }
    #[func]
    fn warp(&mut self, zone: GString) {
        self.c("_zone_warp_drawer").hide();
        self._free_roam_zone_id = zone.clone();
        if let Some(mut b) = self.bike_body.clone() {
            let _guard = self.base_mut();
            b.call(
                "reset_bike",
                &[RideBuilder::get_free_roam_spawn_for_zone(zone.clone()).to_variant()],
            );
        }
        let parent = self.base().get_parent().unwrap();
        for mut n in parent.get_children().iter_shared() {
            if n.is_class("RideCoach") {
                let _guard = self.base_mut();
                n.call("set_free_roam_zone", &[zone.to_variant()]);
            }
        }
        self.set_lesson_status("Free Roam".into(), GString::new());
        self.feedback(
            "zone_warp".into(),
            format!("Warped to {}", self.title()).as_str().into(),
        );
        self.base_mut()
            .emit_signal("zone_warp_requested", &[zone.to_variant()]);
    }
    #[func]
    fn get_edit_mode(&self) -> bool {
        self.edit_mode
    }
    #[func]
    fn set_edit_mode(&mut self, on: bool) {
        self.edit_mode = on;
        self._reset_all_touch_inputs();
        self.selected.clear();
        self.drag = None;
        for k in ["_editor_grid_overlay", "_editor_bar"] {
            self.c(k).set_visible(on)
        }
        self.c("_hide_button").set("disabled", &true.to_variant());
        if on {
            self.c("_zone_warp_drawer").hide();
            self.label(
                "_editor_sel_lbl",
                "HUD EDIT MODE — Tap any control to move or resize",
            );
            self.c("_editor_snap_btn").call(
                "set_pressed_no_signal",
                &[self.layout().get("grid_snap_enabled")],
            );
        } else {
            self.layout()
                .bind_mut()
                .save_layout(self.mode(), GString::new());
        }
        for (_, v) in self.widgets.iter_shared() {
            let mut stack = vec![v.to::<Gd<Node>>()];
            while let Some(n) = stack.pop() {
                for mut child in n.get_children().iter_shared() {
                    if child.is_class("BaseButton") || child.is_class("Slider") {
                        if !child.has_meta("original_filter") {
                            let filter = child.get("mouse_filter");
                            child.set_meta("original_filter", &filter);
                        }
                        let filter = if on {
                            2.to_variant()
                        } else {
                            child.get_meta("original_filter")
                        };
                        child.set("mouse_filter", &filter);
                    }
                    stack.push(child);
                }
            }
        }
        self._apply_current_layout();
        self.styles(1.);
    }
    fn styles(&self, p: f32) {
        for (k, v) in self.widgets.iter_shared() {
            let c = v.to::<C>();
            let mut sb = panel(&c);
            let selected = k.to::<GString>().to_string() == self.selected;
            let (bg, rim, width) = if !self.edit_mode {
                (
                    c.get_meta("base_bg").to(),
                    c.get_meta("base_border").to(),
                    1,
                )
            } else if selected {
                (
                    color("241f14db"),
                    accent().lerp(Color::WHITE, 0.25 * p as f64),
                    3,
                )
            } else {
                (color("14171fb8"), color("ffffff6b"), 2)
            };
            sb.set("bg_color", &bg.to_variant());
            sb.set("border_color", &rim.to_variant());
            sb.call("set_border_width_all", &[width.to_variant()]);
        }
    }
    fn row(&self) -> VarDictionary {
        self.cfg().at(self.selected.as_str()).to()
    }
    #[func]
    fn snap(&self, on: bool) {
        self.layout().set("grid_snap_enabled", &on.to_variant());
        self.c("_editor_grid_overlay").queue_redraw();
    }
    #[func]
    fn edit_input(&mut self, e: Gd<InputEvent>, id: GString) {
        if !self.edit_mode {
            return;
        }
        let key = id.to_string();
        let mut c = self.w(&key);
        let touch = e.is_class("InputEventScreenTouch");
        let mouse = e.is_class("InputEventMouseButton");
        let p = if touch || e.is_class("InputEventScreenDrag") {
            c.accept_event();
            c.get_global_transform_with_canvas() * e.get("position").to::<Vector2>()
        } else if mouse || e.is_class("InputEventMouseMotion") {
            e.get("global_position").to()
        } else {
            return;
        };
        if mouse && e.get("button_index").to::<i32>() != 1 {
            return;
        }
        if touch || mouse {
            if e.is_pressed() && !e.is_canceled() {
                self.selected = key;
                self.drag = Some(c.get_position() - p);
                let row = self.row();
                self.c("_hide_button").set("disabled", &false.to_variant());
                self.label("_hide_button", if hidden(&row) { "SHOW" } else { "HIDE" });
                self.label("_editor_sel_lbl", &format!("EDITING: {}", self.selected));
                for k in ["scale", "opacity"] {
                    self.c(&format!("_editor_{k}_slider"))
                        .call("set_value_no_signal", &[row.at(k)]);
                }
                self.styles(1.)
            } else {
                self.drag = None
            }
        } else if self.selected == key {
            if let Some(d) = self.drag {
                let center = (p + d + extent(&c) * c.get_scale() * 0.5) / self.vp();
                let mut row = self.row();
                row.set("nx", center.x);
                row.set("ny", center.y);
                self.place(row)
            }
        }
    }
    #[func]
    fn resize_widget(&self, v: f64, key: GString) {
        if !self.selected.is_empty() {
            let mut r = self.row();
            r.set(&key, v);
            self.place(r)
        }
    }
    fn place(&self, row: VarDictionary) {
        let mode = self.mode();
        let mut l = self.layout();
        let mut l = l.bind_mut();
        l.set_widget_transform(
            mode,
            self.selected.as_str().into(),
            row.at("nx").to(),
            row.at("ny").to(),
            row.at("scale").to(),
            row.at("opacity").to(),
        );
        l.apply_to_controls(mode, self.widgets.clone(), self.vp());
    }

    fn tilt(&self) -> bool {
        self.input_ctrl
            .clone()
            .is_none_or(|mut n| n.call("uses_tilt", &[]).to())
    }
    #[func]
    fn _apply_current_layout(&mut self) {
        self.link();
        let vp = self.vp();
        if vp.x < 10. {
            return;
        }
        let s = RideLayout::responsive(vp) as f32;
        let m = (vp.x.min(vp.y) * 0.012).clamp(8., 20.);
        let mut dash = self.c("_dash_panel");
        dash.set_scale(Vector2::splat(s * 0.72));
        let size = extent(&dash) * s * 0.72;
        let x = (vp.x - size.x) * 0.5;
        dash.set_position(Vector2::new(x, vp.y * 0.81 - size.y));
        for key in [
            "_editor_bar",
            "_coach_panel",
            "_fps_panel",
            "_zone_warp_drawer",
        ] {
            self.c(key).set_scale(Vector2::splat(s))
        }
        let mut fps = self.c("_fps_panel");
        let fx = (x + size.x + 8.).min(vp.x - extent(&fps).x * s - m);
        fps.set_position(Vector2::new(fx, m));
        let mut bar = self.c("_editor_bar");
        width(&mut bar, 540f32.min((vp.x - 2. * m) / s));
        let bw = extent(&bar).x * s;
        bar.set_position(Vector2::new(
            (vp.x - bw) * 0.5,
            if self.top { m } else { vp.y * 0.31 },
        ));
        let mut coach = self.c("_coach_panel");
        width(&mut coach, 330f32.min(vp.x * 0.28 / s));
        coach.set_position(Vector2::new(m, vp.y * 0.32));
        self.layout()
            .bind_mut()
            .apply_to_controls(self.mode(), self.widgets.clone(), vp);
        let cfg = self.cfg();
        let tilt = self.tilt();
        for (k, v) in self.widgets.iter_shared() {
            let id = k.to::<GString>().to_string();
            let mut c = v.to::<C>();
            let row = cfg.at(&k).to::<VarDictionary>();
            let hide = hidden(&row);
            let visible = match id.as_str() {
                "Map" | "Warp" | "Route" | "Bench" => self.edit_mode,
                "RecenterTiltBtn" => tilt && (self.edit_mode || !hide),
                "SteerButtons" => self.edit_mode || (!hide && !tilt),
                _ => self.edit_mode || !hide,
            };
            c.set_visible(visible);
            if self.edit_mode && hide {
                let mut modulate = c.get_modulate();
                modulate.a = 0.35;
                c.set_modulate(modulate)
            }
            if id == "RecenterTiltBtn"
                && self.chase
                && tilt
                && !self.edit_mode
                && row.at("ny").to::<f32>() > 0.5
            {
                let size = extent(&c) * c.get_scale();
                let min = Vector2::splat(m);
                c.set_position(
                    (vp * Vector2::new(0.89, 0.22) - size * 0.5)
                        .clamp(min, vmax(vp - size - min, min)),
                );
            }
        }
        if self.edit_mode {
            self.c("_editor_grid_overlay").queue_redraw()
        }
        self.extras();
    }
    fn extras(&self) {
        let cfg = self.cfg();
        for (id, actual, active) in [
            ("Route", "_lesson_banner", self.route),
            ("Warp", "_zone_warp_btn", self._free_roam_active),
            ("Map", "_minimap", self.nav().get("map_active").to()),
            ("Bench", "", true),
        ] {
            let (mut c, active) = if id == "Bench" {
                let Some(btn) = self.bench_control.as_ref().filter(|n| n.is_instance_valid()).cloned() else {
                    continue;
                };
                let Some(mut overlay) = btn.get_parent() else {
                    continue;
                };
                (
                    btn,
                    overlay.get("session_active").to::<bool>()
                        && overlay.call("_tools_visible", &[]).to(),
                )
            } else {
                (self.c(actual), active)
            };
            let proxy = self.w(id);
            c.set_visible(active && !self.edit_mode && !hidden(&cfg.at(id).to()));
            c.set_position(proxy.get_position());
            c.set_scale(proxy.get_scale());
            c.set_modulate(proxy.get_modulate());
        }
        let mut drawer = self.c("_zone_warp_drawer");
        let limit = vmax(
            self.vp() - drawer.get_size() * drawer.get_scale(),
            Vector2::ZERO,
        );
        drawer.set_position(
            (self.c("_zone_warp_btn").get_position() + Vector2::new(0., 50.))
                .clamp(Vector2::ZERO, limit),
        );
    }
    fn map(&mut self, b: &Gd<Node3D>) {
        let free = self._free_roam_active;
        if free {
            let zone = RideBuilder::get_zone_for_position(b.get_global_position());
            if zone != self._free_roam_zone_id {
                self._free_roam_zone_id = zone;
                self.label("_lesson_title_lbl", &self.title());
            }
        }
        let (active, marine, origin) = if free {
            match self._free_roam_zone_id.to_string().as_str() {
                "DaldaliGali" => (true, false, RideBuilder::patna_origin()),
                "MarineDrive" | "IndianHighway" => (true, true, RideBuilder::marine_origin()),
                _ => (false, false, Vector3::ZERO),
            }
        } else {
            let root = self.base().get_tree().get_root().unwrap();
            let has = |key: &str| root.find_child_ex(key).owned(false).done().is_some();
            let sea = has("MarineDriveWorld");
            (sea || has("PatnaDaldaliWorld"), sea, Vector3::ZERO)
        };
        let mode = if marine { "marine_drive" } else { "patna" };
        let mut nav = self.nav();
        if nav.get("bike_body") != b.to_variant() {
            nav.set("bike_body", &b.to_variant())
        }
        if nav.get("map_active").to::<bool>() != active
            || nav.get("map_origin").to::<Vector3>() != origin
            || nav.get("map_mode").to::<GString>() != mode
            || nav.get("allow_warp").to::<bool>() != free
        {
            let map = if marine {
                StreetMap::marine()
            } else {
                StreetMap::patna()
            };
            nav.call(
                "set_map_context",
                &[
                    origin.to_variant(),
                    active.to_variant(),
                    free.to_variant(),
                    mode.to_variant(),
                    map.to_variant(),
                ],
            );
        }
    }
    #[func]
    fn advance_hud(&mut self, d: f64) {
        self.link();
        self.extras();
        let chase = self
            .view_rig
            .as_ref()
            .and_then(|r| r.get("chase_cam").try_to::<Gd<Node>>().ok())
            .is_some_and(|n| n.get("current").to());
        if self.chase != chase {
            self.chase = chase;
            self._apply_current_layout()
        }
        if self.c("_fps_panel").is_visible() {
            let fps = Engine::singleton().get_frames_per_second() as i32;
            self.label("_fps_lbl", &format!("{fps} FPS"));
            self.c("_fps_lbl").add_theme_color_override(
                "font_color",
                if fps >= 50 {
                    green()
                } else if fps >= 30 {
                    accent()
                } else {
                    red()
                },
            );
        }
        if self.edit_mode && !self.selected.is_empty() {
            self.pulse += d * 4.5;
            self.styles(0.5 + 0.5 * self.pulse.sin() as f32);
        }
        if self.recenter > 0. {
            self.recenter -= d;
            if self.recenter <= 0. {
                self._set_btn_active(self.c("_recenter_btn"), false, accent())
            }
        }
        if self.coach > 0. {
            self.coach -= d;
            let mut panel = self.c("_coach_panel");
            panel.set_modulate(Color::from_rgba(
                1.,
                1.,
                1.,
                (self.coach / 0.45).clamp(0., 1.) as f32,
            ));
            if self.coach <= 0. {
                panel.hide()
            }
        }
        if let (Some(b), Some(dt)) = (self.bike_body.clone(), self.drive()) {
            self.map(&b);
            let hud = self.to_gd().upcast();
            let _guard = self.base_mut();
            RideLayout::dashboard(
                hud,
                b.upcast(),
                dt,
                green(),
                accent(),
                red(),
                color("4bbdff"),
            );
        } else {
            self._update_clutch_needle_and_fills(None);
            self.c("_dash_canvas").queue_redraw();
        }
    }
    #[func]
    fn _update_clutch_needle_and_fills(&mut self, dt: Option<Gd<RefCounted>>) {
        let cfg = dt
            .as_ref()
            .and_then(|t| t.get("config").try_to::<Gd<Resource>>().ok());
        self.free = cfg
            .as_ref()
            .map_or(0.30, |c| c.get("clutch_free_play_end").to());
        self.bite = cfg.as_ref().map_or(0.65, |c| c.get("clutch_bite_end").to());
        self.clutch = (1.
            - dt.as_ref().map_or_else(
                || self.c("_clutch_slider").get("value").to::<f32>(),
                |t| t.get("clutch_lever_pulled").to(),
            ))
        .clamp(0., 1.);
        let bite = self.clutch > self.free && self.clutch < self.bite;
        self.engaged = bite && self._dash_gear_num != 0 && self._dash_engine_running;
        let pct = (self.clutch * 100.).round();
        let low = self.clutch <= self.free;
        self.label(
            "_clutch_zone_lbl",
            &if low {
                "CLUTCH".into()
            } else if bite {
                format!("BITE {pct}%")
            } else {
                format!("ENG {pct}%")
            },
        );
        self.c("_clutch_zone_lbl").add_theme_color_override(
            "font_color",
            if self.engaged {
                green()
            } else if low {
                Color::WHITE
            } else {
                accent()
            },
        );
        for (i, k) in [
            "_clutch_bar_canvas",
            "_throttle_bar_canvas",
            "_fbrake_bar_canvas",
        ]
        .into_iter()
        .enumerate()
        {
            let mut canvas = self.c(k);
            let val = if i == 0 {
                self.clutch
            } else {
                self.c(SLIDERS[i].1).get("value").to()
            };
            let state = Vector2::new(val, (i == 0 && self.engaged) as i32 as f32);
            if !canvas.has_meta("painted")
                || canvas
                    .get_meta("painted")
                    .to::<Vector2>()
                    .distance_to(state)
                    > 0.004
            {
                canvas.set_meta("painted", &state.to_variant());
                canvas.queue_redraw();
            }
            if !self.edit_mode {
                let mut sb = panel(&self.w(SLIDERS[i].0));
                let col = if i == 0 && self.engaged {
                    green()
                } else if self.sliders.values().any(|j| *j == i) {
                    if i == 2 { red() } else { accent() }
                } else {
                    color("ffffff24")
                };
                if sb.get("border_color").to::<Color>() != col {
                    sb.set("border_color", &col.to_variant());
                }
            }
        }
    }

    #[func]
    fn paint(&self, key: GString) {
        let k = key.to_string();
        let mut c = self.c(&k);
        let Vector2 { x: w, y: h } = c.get_size();
        if w < 6. || h < 10. {
            return;
        }
        match k.as_str() {
            "_dash_canvas" => self.dash(c, w, h),
            "_editor_grid_overlay" => {
                let snap = self.layout().get("grid_snap_enabled").to::<bool>();
                let step = RideLayout::grid_step() as f32;
                let count = (1. / step).round() as i32;
                for i in 1..count {
                    let t = i as f32 * step;
                    let col = if i * 2 == count {
                        if snap {
                            color("45f5d273")
                        } else {
                            color("45f5d23d")
                        }
                    } else if i % 4 == 0 {
                        if snap {
                            color("ffffff38")
                        } else {
                            color("ffffff19")
                        }
                    } else if snap {
                        color("ffffff17")
                    } else {
                        continue;
                    };
                    line(
                        &mut c,
                        Vector2::new(t * w, 0.),
                        Vector2::new(t * w, h),
                        col,
                        1.,
                    );
                    line(
                        &mut c,
                        Vector2::new(0., t * h),
                        Vector2::new(w, t * h),
                        col,
                        1.,
                    );
                }
            }
            "rev_ico" => {
                for (y, col) in [(2., Color::WHITE), (10., accent())] {
                    let mid = Vector2::new(w / 2., y + 8.);
                    for x in [4., w - 4.] {
                        line(&mut c, Vector2::new(x, y), mid, col, 2.6)
                    }
                }
            }
            "_clutch_bar_canvas" => {
                let zone = if self.engaged { green() } else { accent() };
                let inside = self.clutch > self.free && self.clutch < self.bite;
                let mut tint = zone;
                tint.a = if inside { 0.24 } else { 0.14 };
                for (x, width, col) in [(2., w - 4., tint), (2., 4., zone), (w - 6., 4., zone)] {
                    rect(
                        &mut c,
                        x,
                        self.free * h,
                        width,
                        (self.bite - self.free) * h,
                        col,
                    )
                }
                for y in [self.free * h, self.bite * h] {
                    rect(&mut c, 2., y, w - 4., 1., zone)
                }
                let cursor = if inside {
                    zone
                } else if self.clutch >= self.bite {
                    accent()
                } else {
                    Color::WHITE
                };
                let mut fill = cursor;
                fill.a = 0.5;
                if self.clutch * h > 1. {
                    rect(
                        &mut c,
                        8.,
                        1.,
                        w - 16.,
                        self.clutch * h - 1.,
                        if self.clutch <= self.free {
                            color("8cadD159")
                        } else {
                            fill
                        },
                    )
                }
                for i in 1..4 {
                    rect(
                        &mut c,
                        w * 0.3,
                        h * i as f32 / 4.,
                        w * 0.4,
                        1.,
                        color("ffffff24"),
                    )
                }
                rect(
                    &mut c,
                    2.,
                    (self.clutch * (h - 5.)).clamp(1., h - 6.),
                    w - 4.,
                    5.,
                    cursor,
                )
            }
            _ => {
                let (slider, low, high) = if k == "_throttle_bar_canvas" {
                    ("_throttle_slider", green(), accent())
                } else {
                    ("_fbrake_slider", accent(), red())
                };
                let val = self.c(slider).get("value").to::<f32>();
                rect(&mut c, 0., 0., w, h, color("0b0d11eb"));
                let sh = (h - 33.) / 10.;
                for i in 0..10 {
                    let frac = (i + 1) as f64 / 10.;
                    let col = if val > 0.01 && (i as f32) < val * 10. {
                        low.lerp(high, frac)
                    } else {
                        color("212630d9")
                    };
                    rect(&mut c, 4., h - (i + 1) as f32 * (sh + 3.), w - 8., sh, col)
                }
                rect(
                    &mut c,
                    2.,
                    ((1. - val) * (h - 5.)).clamp(1., h - 6.),
                    w - 4.,
                    4.5,
                    if val > 0.01 {
                        low.lerp(high, val as f64)
                    } else {
                        color("8c99add9")
                    },
                )
            }
        }
    }
    fn dash(&self, mut c: C, w: f32, h: f32) {
        rect(&mut c, 0., 0., w, h, color("081127cf"));
        rect(&mut c, 0., 0., w, 2., accent());
        rect(&mut c, 154., 12., 1., h - 24., color("34486b"));
        let dim = color("6b758a48");
        for (right, on) in [(false, self._dash_ind_left), (true, self._dash_ind_right)] {
            let mut points = PackedVector2Array::new();
            for (x, y) in [
                (14., 32.),
                (28., 22.),
                (28., 28.),
                (38., 28.),
                (38., 36.),
                (28., 36.),
                (28., 42.),
            ] {
                points.push(Vector2::new(if right { w - x } else { x }, y));
            }
            c.call(
                "draw_colored_polygon",
                &[
                    points.to_variant(),
                    if on { accent() } else { dim }.to_variant(),
                ],
            );
        }
        for (k, x, col) in [
            (
                "_pass_btn",
                16.,
                if self._dash_high_beam {
                    color("4bbdff")
                } else {
                    dim
                },
            ),
            (
                "_stand_btn",
                w - 37.,
                if self._dash_stand_down { red() } else { dim },
            ),
            (
                "_ign_btn",
                w - 63.,
                if self._dash_ignition_on && self._dash_kill_run {
                    green()
                } else {
                    red()
                },
            ),
        ] {
            let icon = self
                .c(k)
                .find_child_ex("IconTex")
                .owned(false)
                .done()
                .map_or_else(Variant::nil, |n| n.get("texture"));
            if !icon.is_nil() {
                c.call(
                    "draw_texture_rect",
                    &[
                        icon,
                        Rect2::new(Vector2::new(x, 52.), Vector2::splat(22.)).to_variant(),
                        false.to_variant(),
                        col.to_variant(),
                    ],
                );
            }
        }
        let gear = if self._dash_gear_num == 0 {
            green()
        } else {
            accent()
        };
        rect(&mut c, 164., 14., 50., 52., gear);
        rect(&mut c, 165., 15., 48., 50., color("0d0f14"));
        let muted = color("acbcda");
        let (status, col) = if !self._dash_engine_running {
            (if self._dash_ignition_on { "OFF" } else { "KEY" }, red())
        } else if self._dash_in_bite && self._dash_gear_num != 0 {
            ("BITE", green())
        } else if self._dash_stall_risk > 0.45 {
            ("STALL", red())
        } else {
            ("GEAR", muted)
        };
        let lit = if self._dash_engine_running && self._dash_rpm > 50. {
            (18. * self._dash_rpm / self._dash_max_rpm.max(1.)).ceil() as i32
        } else {
            0
        };
        for i in 0..18 {
            let col = if i >= lit {
                color("212630e6")
            } else if i >= 14
                || self._dash_stall_risk > 0.45
                || self._dash_rpm < self._dash_stall_rpm + 220.
            {
                red()
            } else if i >= 10 {
                accent()
            } else {
                color("e0ebf5")
            };
            let sh = if i >= 14 { 19. } else { 16. };
            rect(&mut c, 226. + i as f32 * 10.47, 34. - sh, 7.97, sh, col)
        }
        let mut text = |x: f32, y: f32, s: &str, align: i32, width: f32, size: i32, col: Color| {
            let font = if size > 30 { &self.bold } else { &self.semi };
            c.call(
                "draw_string",
                &[
                    font.to_variant(),
                    Vector2::new(x, y).to_variant(),
                    s.to_variant(),
                    align.to_variant(),
                    width.to_variant(),
                    size.to_variant(),
                    col.to_variant(),
                ],
            );
        };
        let mode = match self.mode() {
            0 if self.tilt() => "TILT",
            0 => "STD",
            1 => "THUMB",
            _ => "CLAW",
        };
        text(
            46.,
            52.,
            &format!("{:.0}", self._dash_speed_kmh),
            2,
            96.,
            44,
            Color::WHITE,
        );
        text(46., 74., &format!("{mode} · KM/H"), 2, 96., 13, muted);
        text(
            164.,
            54.,
            &self._dash_gear_label.to_string(),
            1,
            50.,
            38,
            gear,
        );
        text(164., 81., status, 1, 50., 12, col);
        for (i, s) in ["0", "3", "6", "9k"].iter().enumerate() {
            text(
                226. + i as f32 * 55.,
                48.,
                s,
                1,
                22.,
                12,
                if i == 3 { red() } else { muted },
            )
        }
        for (i, g) in [1, 0, 2, 3, 4, 5].into_iter().enumerate() {
            text(
                226. + i as f32 * 31.,
                76.,
                if g == 0 {
                    "N"
                } else {
                    ["", "1", "2", "3", "4", "5"][g as usize]
                },
                1,
                31.,
                15,
                if g == self._dash_gear_num {
                    gear
                } else {
                    muted
                },
            )
        }
    }
}

fn hidden(r: &VarDictionary) -> bool {
    r.get("hidden").is_some_and(|v| v.to())
}
fn extent(c: &C) -> Vector2 {
    vmax(c.get_size(), c.get_custom_minimum_size())
}
fn width(c: &mut C, w: f32) {
    let mut size = c.get_custom_minimum_size();
    size.x = w;
    c.set_custom_minimum_size(size);
}
fn panel(c: &C) -> Gd<Resource> {
    c.get("theme_override_styles/panel").to()
}

fn vmax(a: Vector2, b: Vector2) -> Vector2 {
    Vector2::new(a.x.max(b.x), a.y.max(b.y))
}
fn rect(c: &mut C, x: f32, y: f32, w: f32, h: f32, col: Color) {
    c.call(
        "draw_rect",
        &[
            Rect2::new(Vector2::new(x, y), Vector2::new(w, h)).to_variant(),
            col.to_variant(),
        ],
    );
}
fn line(c: &mut C, a: Vector2, b: Vector2, col: Color, w: f32) {
    c.call(
        "draw_line",
        &[
            a.to_variant(),
            b.to_variant(),
            col.to_variant(),
            w.to_variant(),
            true.to_variant(),
        ],
    );
}
