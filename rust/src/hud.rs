use godot::prelude::*;
const PRESET_0: &[(&str, f64, f64, f64, f64)] = &[
    ("Route", 0.086, 0.066, 1.0, 0.92),
    ("Warp", 0.255, 0.046, 1.0, 0.92),
    ("Map", 0.069, 0.222, 1.0, 0.92),
    ("Bench", 0.251, 0.119, 1.0, 0.92),
    ("Stand", 0.405, 0.93, 0.9, 0.94),
    ("Key", 0.468, 0.93, 0.9, 0.94),
    ("Kill", 0.532, 0.93, 0.9, 0.94),
    ("SelfStart", 0.595, 0.93, 0.9, 0.94),
    ("SwitchCluster", 0.22, 0.92, 0.9, 0.94),
    ("HornBtn", 0.24, 0.74, 1.0, 0.95),
    ("KickStartWidget", 0.74, 0.9, 0.9, 0.94),
    ("ReverseWalkBtn", 0.74, 0.74, 0.94, 0.94),
    ("ViewCluster", 0.957, 0.146, 0.9, 0.9),
    ("RecenterTiltBtn", 0.89, 0.146, 0.92, 0.94),
];
const PRESET_1: &[(&str, f64, f64, f64, f64)] = &[
    ("ClutchSlider", 0.07, 0.52, 1.0, 0.95),
    ("GearButtons", 0.16, 0.52, 0.95, 0.95),
    ("SteerButtons", 0.14, 0.8, 0.85, 0.95),
    ("ThrottleSlider", 0.93, 0.54, 1.02, 0.95),
    ("FrontBrakeSlider", 0.84, 0.54, 0.98, 0.95),
    ("RearBrakePedal", 0.84, 0.86, 0.96, 0.95),
];
const PRESET_2: &[(&str, f64, f64, f64, f64)] = &[
    ("SteerButtons", 0.13, 0.8, 1.08, 0.95),
    ("ClutchSlider", 0.07, 0.42, 0.95, 0.95),
    ("GearButtons", 0.17, 0.44, 0.95, 0.95),
    ("HornBtn", 0.24, 0.74, 0.95, 0.95),
    ("SwitchCluster", 0.31, 0.92, 0.85, 0.92),
    ("KickStartWidget", 0.71, 0.91, 0.86, 0.92),
    ("ReverseWalkBtn", 0.71, 0.75, 0.92, 0.94),
    ("ThrottleSlider", 0.93, 0.58, 1.02, 0.95),
    ("FrontBrakeSlider", 0.84, 0.52, 0.95, 0.95),
    ("RearBrakePedal", 0.84, 0.84, 0.96, 0.95),
];
const PRESET_3: &[(&str, f64, f64, f64, f64)] = &[
    ("ClutchSlider", 0.07, 0.36, 0.95, 0.95),
    ("GearButtons", 0.17, 0.34, 0.92, 0.95),
    ("SteerButtons", 0.13, 0.8, 1.1, 0.95),
    ("FrontBrakeSlider", 0.84, 0.32, 0.98, 0.95),
    ("RearBrakePedal", 0.74, 0.3, 0.94, 0.95),
    ("HornBtn", 0.74, 0.48, 0.94, 0.95),
    ("ThrottleSlider", 0.92, 0.74, 1.05, 0.95),
    ("SwitchCluster", 0.31, 0.92, 0.85, 0.9),
    ("KickStartWidget", 0.69, 0.91, 0.86, 0.9),
    ("ReverseWalkBtn", 0.69, 0.74, 0.92, 0.94),
];
#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub(crate) struct RideLayout {
    base: Base<RefCounted>,
    #[var]
    grid_snap_enabled: bool,
    layouts: VarDictionary,
}
fn value(row: &VarDictionary, key: &str, fallback: f64) -> f64 {
    row.get(key)
        .and_then(|v| {
            v.try_to::<f64>()
                .ok()
                .or_else(|| v.try_to::<i64>().ok().map(|x| x as f64))
        })
        .filter(|n| n.is_finite())
        .unwrap_or(fallback)
}
fn widget(x: f64, y: f64, size: f64, alpha: f64) -> VarDictionary {
    let mut row = VarDictionary::new();
    row.set("nx", x);
    row.set("ny", y);
    row.set("scale", size);
    row.set("opacity", alpha);
    row
}
fn sanitized(old: &VarDictionary, x: f64, y: f64, size: f64, alpha: f64) -> VarDictionary {
    let mut row = widget(
        x.clamp(0.04, 0.96),
        y.clamp(0.06, 0.94),
        size.clamp(RideLayout::min_scale(), RideLayout::max_scale()),
        alpha.clamp(RideLayout::min_opacity(), RideLayout::max_opacity()),
    );
    row.set(
        "hidden",
        old.get("hidden")
            .and_then(|v| v.try_to::<bool>().ok())
            .unwrap_or(false),
    );
    row
}
#[godot_api]
impl RideLayout {
    #[func]
    fn min_scale() -> f64 {
        0.60
    }
    #[func]
    fn max_scale() -> f64 {
        1.80
    }
    #[func]
    fn min_opacity() -> f64 {
        0.30
    }
    #[func]
    fn max_opacity() -> f64 {
        1.00
    }
    #[func]
    pub(crate) fn grid_step() -> f64 {
        0.025
    }
    #[func]
    fn preset(mode: i32) -> VarDictionary {
        let mut result = VarDictionary::new();
        let extra = match mode {
            1 => PRESET_2,
            2 => PRESET_3,
            _ => PRESET_1,
        };
        for &(id, x, y, s, a) in PRESET_0.iter().chain(extra) {
            result.set(id, &widget(x, y, s, a));
        }
        result
    }
    #[func]
    fn snap(v: f64) -> f64 {
        (v / Self::grid_step() + 0.5).floor() * Self::grid_step()
    }
    #[func]
    pub(crate) fn responsive(view: Vector2) -> f64 {
        if view.x <= 1. || view.y <= 1. {
            1.
        } else {
            (view.x as f64 / 1280.)
                .min(view.y as f64 / 720.)
                .clamp(0.72, 1.25)
        }
    }
    #[func]
    fn edit(mut map: VarDictionary, id: GString, x: f64, y: f64, s: f64, a: f64, snap: bool) {
        let old = map
            .get(&id)
            .and_then(|v| v.try_to::<VarDictionary>().ok())
            .unwrap_or_default();
        let grid = |v| if snap { Self::snap(v) } else { v };
        map.set(&id, &sanitized(&old, grid(x), grid(y), s, a));
    }
    #[func]
    fn restore(defaults: VarDictionary, parsed: VarDictionary) -> VarDictionary {
        let mut out = VarDictionary::new();
        let cluster = parsed
            .get("IgnitionCluster")
            .and_then(|v| v.try_to::<VarDictionary>().ok());
        for (key, entry) in defaults.iter_shared() {
            let base = entry.to::<VarDictionary>();
            let id = key.to::<GString>().to_string();
            let mut row = parsed
                .get(&key)
                .and_then(|v| v.try_to::<VarDictionary>().ok());
            if !parsed.contains_key(&key)
                && matches!(id.as_str(), "Stand" | "Key" | "Kill" | "SelfStart")
            {
                if let Some(legacy) = cluster.as_ref() {
                    let mut r = legacy.duplicate_shallow();
                    r.set(
                        "nx",
                        value(legacy, "nx", 0.5).clamp(0.16, 0.84) + value(&base, "nx", 0.5) - 0.5,
                    );
                    row = Some(r);
                }
            }
            let cfg = match row {
                Some(raw) => sanitized(
                    &raw,
                    value(&raw, "nx", value(&base, "nx", 0.5)),
                    value(&raw, "ny", value(&base, "ny", 0.5)),
                    value(&raw, "scale", 1.),
                    value(&raw, "opacity", 0.92),
                ),
                None => base.duplicate_shallow(),
            };
            out.set(&key, &cfg);
        }
        out
    }
    #[func]
    fn place(layout: VarDictionary, widgets: VarDictionary, view: Vector2) {
        let responsive = Self::responsive(view);
        let margin = (view.x.min(view.y) as f64 * 0.012).clamp(8., 20.);
        for (key, v) in widgets.iter_shared() {
            let Ok(mut control) = v.try_to::<Gd<Node>>() else {
                continue;
            };
            if !control.is_instance_valid() || !control.is_class("Control") {
                continue;
            }
            let Some(cfg) = layout.get(&key) else {
                continue;
            };
            let row = cfg.to::<VarDictionary>();
            let scale = (value(&row, "scale", 1.).clamp(Self::min_scale(), Self::max_scale())
                * responsive)
                .clamp(0.45, 2.25);
            control.set("scale", &(Vector2::ONE * (scale as f32)).to_variant());
            let mut tint = control.get("modulate").to::<Color>();
            tint.a =
                value(&row, "opacity", 0.92).clamp(Self::min_opacity(), Self::max_opacity()) as f32;
            control.set("modulate", &tint.to_variant());
            let size = control.get("size").to::<Vector2>();
            let min = control.get("custom_minimum_size").to::<Vector2>();
            let coord = |axis: &str, screen: f32, base: f32| {
                let extent = base as f64 * scale;
                (value(&row, axis, 0.5) * screen as f64 - extent * 0.5)
                    .clamp(margin, (screen as f64 - extent - margin).max(margin))
                    as f32
            };
            let pos = Vector2::new(
                coord("nx", view.x, size.x.max(min.x)),
                coord("ny", view.y, size.y.max(min.y)),
            );
            control.set("position", &pos.to_variant());
        }
    }

    #[func]
    pub(crate) fn dashboard(
        mut hud: Gd<Node>,
        bike: Gd<Node>,
        mut drive: Gd<RefCounted>,
        green: Color,
        accent: Color,
        red: Color,
        blue: Color,
    ) {
        for (target, key) in [
            ("_dash_gear_num", "current_gear"),
            ("_dash_rpm", "engine_rpm"),
            ("_dash_stall_risk", "stall_risk"),
            ("_dash_engine_running", "engine_running"),
            ("_dash_ignition_on", "ignition_on"),
            ("_dash_kill_run", "kill_switch_run"),
            ("_dash_stand_down", "side_stand_down"),
            ("_dash_in_bite", "in_biting_zone"),
        ] {
            hud.set(target, &drive.get(key));
        }
        hud.set("_dash_speed_kmh", &bike.get("speed_kmh"));
        hud.set("_dash_gear_label", &drive.call("get_gear_label", &[]));
        let cfg = drive.get("config").try_to::<Gd<Resource>>().ok();
        for (target, key, fallback) in [
            ("_dash_max_rpm", "max_rpm", 9200.),
            ("_dash_stall_rpm", "stall_rpm", 820.),
        ] {
            hud.set(
                target,
                &cfg.as_ref()
                    .map(|c| c.get(key))
                    .unwrap_or_else(|| fallback.to_variant()),
            );
        }
        let blink = bike.get("indicator_blink_state").to::<bool>();
        let left = blink && bike.get("left_indicator_on").to::<bool>();
        let right = blink && bike.get("right_indicator_on").to::<bool>();
        let high = bike.get("headlight_high_beam").to::<bool>();
        hud.set("_dash_ind_left", &left.to_variant());
        hud.set("_dash_ind_right", &right.to_variant());
        hud.set("_dash_high_beam", &high.to_variant());
        if let Ok(mut canvas) = hud.get("_dash_canvas").try_to::<Gd<Node>>() {
            canvas.call("queue_redraw", &[]);
        }
        let gear = drive.get("current_gear").to::<i32>();
        for (key, item) in hud
            .get("_gear_ladder_labels")
            .to::<VarDictionary>()
            .iter_shared()
        {
            if let Ok(mut label) = item.try_to::<Gd<Node>>() {
                let color = if key.to::<i32>() != gear {
                    Color::from_rgba(0.45, 0.49, 0.56, 0.78)
                } else if gear == 0 {
                    green
                } else {
                    accent
                };
                label.call(
                    "add_theme_color_override",
                    &["font_color".to_variant(), color.to_variant()],
                );
            }
        }
        hud.call("_update_clutch_needle_and_fills", &[drive.to_variant()]);
        if let Ok(mut root) = hud.get("_root").try_to::<Gd<Node>>() {
            if !root.get("visible").to::<bool>() {
                root.set("visible", &true.to_variant());
            }
        }
        for (id, on, color) in [
            ("_ind_l_btn", left, accent),
            ("_ind_r_btn", right, accent),
            ("_pass_btn", high, blue),
            ("_stand_btn", drive.get("side_stand_down").to(), red),
            ("_ign_btn", drive.get("ignition_on").to(), green),
            ("_kill_btn", !drive.get("kill_switch_run").to::<bool>(), red),
            (
                "_kick_unfold_btn",
                drive.get("kick_lever_unfolded").to(),
                accent,
            ),
        ] {
            let button = hud.get(id);
            hud.call(
                "_set_btn_active",
                &[button, on.to_variant(), color.to_variant()],
            );
        }
        if let (Some(config), Ok(mut start)) = (cfg, hud.get("_start_btn").try_to::<Gd<Node>>()) {
            start.set("disabled", &config.get("kick_only_mode"));
        }
    }

    #[func]
    pub(crate) fn reset_mode_default(&mut self, mode: i32) {
        self.layouts.set(mode, &Self::preset(mode));
    }
    #[func]
    fn reset_all_defaults(&mut self) {
        for mode in 0..3 {
            self.reset_mode_default(mode);
        }
    }
    #[func]
    pub(crate) fn get_mode_layout(&mut self, mode: i32) -> VarDictionary {
        if !self.layouts.contains_key(mode) {
            self.reset_mode_default(mode);
        }
        self.layouts.at(mode).to()
    }
    #[func]
    pub(crate) fn set_widget_transform(&mut self, mode: i32, id: GString, x: f64, y: f64, s: f64, a: f64) {
        Self::edit(
            self.get_mode_layout(mode),
            id,
            x,
            y,
            s,
            a,
            self.grid_snap_enabled,
        );
    }
    #[func]
    pub(crate) fn apply_to_controls(&mut self, mode: i32, widgets: VarDictionary, view: Vector2) {
        Self::place(self.get_mode_layout(mode), widgets, view);
    }
    #[func]
    pub(crate) fn save_layout(&mut self, mode: i32, custom: GString) -> bool {
        crate::storage::RideFiles::write_map(layout_path(mode, custom), self.get_mode_layout(mode))
    }
    #[func]
    pub(crate) fn load_layout(&mut self, mode: i32, custom: GString) -> bool {
        let result = crate::storage::RideFiles::read_map(layout_path(mode, custom));
        let Ok(parsed) = result.try_to::<VarDictionary>() else {
            return false;
        };
        let restored = Self::restore(self.get_mode_layout(mode), parsed);
        self.layouts.set(mode, &restored);
        true
    }
}
fn layout_path(mode: i32, custom: GString) -> GString {
    if custom.is_empty() {
        GString::from(format!("user://hud_layout_v2_{mode}.json").as_str())
    } else {
        custom
    }
}
