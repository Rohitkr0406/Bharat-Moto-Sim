use godot::classes::{PackedScene, ResourceLoader};
use godot::prelude::*;

#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub(crate) struct RideSession {
    base: Base<RefCounted>,
    spawn: Transform3D,
    checkpoints: Array<Vector3>,
    turns: Array<VarDictionary>,
    free: bool,
    zone: GString,
}

fn node(main: &Gd<Node>, name: &str) -> Option<Gd<Node>> {
    main.get(name)
        .try_to::<Gd<Node>>()
        .ok()
        .filter(|n| n.is_instance_valid())
}
fn visible(main: &Gd<Node>, name: &str, show: bool) {
    if let Some(mut layer) = node(main, name) {
        layer.set("visible", &show.to_variant());
    }
}

#[godot_api]
impl RideSession {
    #[func]
    pub(crate) fn zone_at(position: Vector3) -> GString {
        crate::sound::zone(position).into()
    }

    #[func]
    pub(crate) fn plan(
        mut main: Gd<Node>,
        idx: i32,
        lessons: VarArray,
        requested: GString,
    ) -> VarDictionary {
        let index = idx.clamp(0, lessons.len() as i32 - 1);
        main.set("_active_lesson_idx", &index.to_variant());
        let lesson = lessons.at(index as usize).to::<VarDictionary>();
        let free = lesson
            .get("id")
            .is_some_and(|v| v.to::<GString>() == "FREE_ROAM");
        let zone = if requested.is_empty() {
            main.get("_selected_free_roam_zone").to::<GString>()
        } else {
            requested
        };
        if free {
            main.set("_selected_free_roam_zone", &zone.to_variant());
        }
        let mut plan = VarDictionary::new();
        plan.set("lesson", &lesson);
        plan.set("free", free);
        plan.set("zone", &zone);
        plan
    }

    #[func]
    pub(crate) fn controls(main: Gd<Node>, paused: bool) {
        if paused {
            if let Some(mut hud) = node(&main, "_hud") {
                hud.call("_reset_all_touch_inputs", &[]);
            }
        }
        visible(&main, "_hud", !paused);
        visible(
            &main,
            "_ride_bar_layer",
            main.get("_session_active").to::<bool>() && !paused,
        );
        visible(&main, "_debug_stats", !paused);
    }

    #[func]
    pub(crate) fn enter(mut main: Gd<Node>, restart: bool) {
        main.set("_session_active", &true.to_variant());
        if !restart {
            if let Some(mut showroom) = node(&main, "_showroom") {
                showroom.call("set_showroom_active", &[false.to_variant()]);
            }
        }
        for layer in [
            "_menu_layer",
            "_debrief_layer",
            "_settings_layer",
            "_handbook_layer",
            "_quit_confirm_layer",
        ] {
            visible(&main, layer, false);
        }
        main.call("_set_paused", &[false.to_variant()]);
        visible(&main, "_ride_bar_layer", true);
    }

    // The caller supplies script-backed instances. Set every dependency before
    // attaching a child, since add_child synchronously triggers Godot's ready hook.
    #[func]
    pub(crate) fn mount(
        mut main: Gd<Node>,
        mut bike: Gd<Node>,
        mut config: Gd<Resource>,
        mut cockpit: Gd<Node>,
        mut audio: Gd<Node>,
        mut input: Gd<Node>,
        mut hud: Gd<Node>,
        kick: bool,
        stride: i32,
    ) {
        main.set("_bike", &bike.to_variant());
        bike.set("use_native", &main.get("_native_bike"));
        config.set("kick_only_mode", &kick.to_variant());
        bike.set("config", &config.to_variant());
        bike.set_meta("beginner_coach_enabled", &main.get("_coach_enabled"));
        main.add_child(&bike);
        if let Some(scene) =
            ResourceLoader::singleton().load("res://assets/models/commuter_bike.glb")
        {
            if let Some(model) = scene.cast::<PackedScene>().instantiate() {
                bike.add_child(&model);
                cockpit.set("bike_model_root", &model.to_variant());
            }
        }
        main.set("_cockpit", &cockpit.to_variant());
        cockpit.set("bike_body", &bike.to_variant());
        cockpit.set("mirrors_enabled", &main.get("_mirrors_enabled"));
        cockpit.set("mirror_update_stride", &stride.to_variant());
        bike.add_child(&cockpit);
        main.set("_audio", &audio.to_variant());
        audio.set("bike_body", &bike.to_variant());
        audio.set("city_ambience_enabled", &main.get("_city_ambience_enabled"));
        bike.add_child(&audio);
        main.set("_input", &input.to_variant());
        input.set("bike_body", &bike.to_variant());
        input.set("control_mode", &main.get("_selected_mode"));
        input.set(
            "tilt_override",
            &i32::from(main.get("_tilt_enabled").to::<bool>()).to_variant(),
        );
        main.add_child(&input);
        main.set("_hud", &hud.to_variant());
        if let Some(stats) = node(&main, "_debug_stats") {
            hud.set("bench_control", &stats.get("_bench_btn"));
        }
        hud.set("bike_body", &bike.to_variant());
        hud.set("view_rig", &cockpit.to_variant());
        hud.set("input_ctrl", &input.to_variant());
        main.call("_connect_ride_hud", &[]);
        main.add_child(&hud);
        hud.call("set_coach_visible", &[main.get("_coach_enabled")]);
        hud.call(
            "set_fps_overlay_visible",
            &[main.get("_fps_overlay_enabled")],
        );
    }

    #[func]
    pub(crate) fn build(
        main: Gd<Node>,
        world: GString,
        free: bool,
        zone: GString,
    ) -> VarDictionary {
        let mut traffic = main.get("_traffic").to::<Gd<Node>>();
        let bike = main.get("_bike");
        traffic.set("bike_body", &bike);
        let mut builder = main.get("_builder").to::<Gd<Node>>();
        let mut args = vec![
            world.to_variant(),
            bike,
            traffic.to_variant(),
            main.get("_lessons"),
        ];
        if free {
            args[0] = "FreeRoamWorld".to_variant();
            args.push(zone.to_variant());
        }
        match builder.try_call("build_world", &args) {
            Ok(value) => value.try_to::<VarDictionary>().unwrap_or_default(),
            Err(error) => {
                godot_error!("World construction failed: {error:?}");
                VarDictionary::new()
            }
        }
    }

    #[func]
    pub(crate) fn attach(
        &mut self,
        main: Gd<Node>,
        built: VarDictionary,
        free: bool,
        zone: GString,
        weather: Option<Gd<Node>>,
        cycle: bool,
        high: bool,
    ) {
        let mut root = built.at("root").to::<Gd<Node>>();
        main.get("_world_container")
            .to::<Gd<Node>>()
            .add_child(&root);
        if let Some(mut weather) = weather {
            root.add_child(&weather);
            weather.call(
                "setup",
                &[
                    main.get("_bike"),
                    main.get("_rain"),
                    cycle.to_variant(),
                    high.to_variant(),
                ],
            );
        }
        self.free = free;
        self.zone = zone;
        self.spawn = built.at("spawn").to();
        self.checkpoints = built
            .at("checkpoints")
            .to::<Array<Vector3>>()
            .duplicate_shallow();
        self.turns = built
            .at("turn_zones")
            .to::<Array<VarDictionary>>()
            .duplicate_shallow();
    }
    #[func]
    pub(crate) fn reset_bike(&self, main: Gd<Node>, kick: bool) {
        let mut bike = main.get("_bike").to::<Gd<Node>>();
        bike.get("config")
            .to::<Gd<Resource>>()
            .set("kick_only_mode", &kick.to_variant());
        bike.set_meta("beginner_coach_enabled", &main.get("_coach_enabled"));
        bike.call("reset_bike", &[self.spawn.to_variant()]);
        let mode = |flag: Variant| {
            if flag.to::<bool>() {
                "rust"
            } else {
                "gdscript"
            }
        };
        let drivetrain = bike.get("drivetrain").to::<Gd<RefCounted>>();
        godot_print!(
            "PERF mode bike={} drivetrain={}",
            mode(bike.get("use_native")),
            mode(drivetrain.get("use_native"))
        );
    }
    #[func]
    pub(crate) fn reset_traffic(main: Gd<Node>, restart: bool) {
        if restart {
            if let Some(mut cockpit) = node(&main, "_cockpit") {
                cockpit.set("shoulder_check_dir", &0.to_variant());
            }
        }
        if let Some(mut traffic) = node(&main, "_traffic") {
            if restart {
                traffic.set("bike_body", &main.get("_bike"));
                traffic.call("reset_all", &[]);
            }
            traffic.call("update_sleep_states", &[true.to_variant()]);
        }
    }
    #[func]
    pub(crate) fn launch(&self, main: Gd<Node>, restart: bool) {
        let mut hud = node(&main, "_hud");
        if restart {
            if let Some(mut audio) = node(&main, "_audio") {
                audio.call("reset_audio", &[]);
            }
            if let Some(h) = hud.as_mut() {
                h.call("reset_for_restart", &[]);
                h.call("set_coach_visible", &[main.get("_coach_enabled")]);
                h.call(
                    "set_fps_overlay_visible",
                    &[main.get("_fps_overlay_enabled")],
                );
            }
        }
        let zone = if self.free {
            self.zone.to_variant()
        } else {
            "".to_variant()
        };
        let mode = [self.free.to_variant(), zone.clone()];
        if let Some(h) = hud.as_mut() {
            h.call("set_free_roam_mode", &mode);
        }
        main.get("_lessons").to::<Gd<Node>>().call(
            "start_ride",
            &[
                main.get("_active_lesson_idx"),
                main.get("_bike"),
                self.checkpoints.to_variant(),
                self.turns.to_variant(),
                zone,
            ],
        );
        if self.free {
            if let Some(h) = hud.as_mut() {
                h.call("set_free_roam_mode", &mode);
            }
        }
    }
    #[func]
    pub(crate) fn leave(mut main: Gd<Node>) {
        if let Some(mut stats) = node(&main, "_debug_stats") {
            stats.call("set_session_active", &[false.to_variant()]);
        }
        main.call("_exit_menu_hud_preview", &[false.to_variant()]);
        main.set("_session_active", &false.to_variant());
        main.call("_set_paused", &[false.to_variant()]);
        for key in [
            "_quit_confirm_layer",
            "_ride_bar_layer",
            "_settings_layer",
            "_handbook_layer",
            "_debrief_layer",
        ] {
            visible(&main, key, false);
        }
        if let Some(mut traffic) = node(&main, "_traffic") {
            traffic.set("bike_body", &Variant::nil());
            traffic.call("clear_all", &[]);
        }
        if let Some(mut lessons) = node(&main, "_lessons") {
            lessons.call("end_ride", &[]);
        }
        if let Some(world) = node(&main, "_world_container") {
            for mut child in world.get_children().iter_shared() {
                child.queue_free();
            }
        }
        for key in ["_hud", "_input", "_bike", "_cockpit", "_audio"] {
            if matches!(key, "_hud" | "_input" | "_bike") {
                if let Some(mut n) = node(&main, key) {
                    n.queue_free();
                }
            }
            main.set(key, &Variant::nil());
        }
    }
}
