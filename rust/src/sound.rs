use godot::classes::{ClassDb, Input, Os, Resource, ResourceLoader};
use godot::prelude::*;
use std::collections::HashMap;

#[derive(GodotClass)]
#[class(base=Node,init)]
struct RideSound {
    base: Base<Node>,
    #[var]
    bike_body: Option<Gd<Node>>,
    #[var]
    #[init(val = true)]
    haptics_enabled: bool,
    #[var]
    #[init(val = true)]
    city_ambience_enabled: bool,
    #[var]
    current_ambient_zone: GString,
    streams: HashMap<&'static str, Gd<Resource>>,
    players: HashMap<&'static str, Gd<Node>>,
    mix: Mix,
}
struct Mix {
    speed: f64,
    gali: f64,
    wind: f64,
    floor: f64,
    zone_timer: f64,
    grind: f64,
    last_grind: bool,
    starter: f64,
    cranking: bool,
    skid: bool,
}
impl Default for Mix {
    fn default() -> Self {
        Self {
            speed: 0.,
            gali: 1.,
            wind: 1.,
            floor: 0.,
            zone_timer: 0.,
            grind: 0.,
            last_grind: false,
            starter: 0.,
            cranking: false,
            skid: false,
        }
    }
}
const LOOPS: [(&str, &str, f64); 11] = [
    ("idle", "engine_idle", -6.),
    ("mid", "engine_mid", -40.),
    ("high", "engine_high", -40.),
    ("bite", "clutch_bite_rumble", -40.),
    ("starter", "starter_crank", -40.),
    ("horn", "bike_horn", -4.),
    ("skid", "tire_skid", -40.),
    ("ambient_gali", "ambient_gali", -40.),
    ("ambient_highway", "ambient_highway", -40.),
    ("city_ambience", "city_ambience", -18.),
    ("ganga_breeze", "ganga_breeze", -60.),
];
const WORLDS: [&str; 7] = [
    "FreeRoamWorld",
    "DaldaliGali",
    "MarineDrive",
    "IndianHighway",
    "CityArterial",
    "RTO_TestTrack",
    "TrainingYard",
];
fn db(gain: f64) -> f64 {
    20. * gain.max(0.001).log10()
}
fn fade(a: f64, b: f64, t: f64) -> f64 {
    a + (b - a) * t.clamp(0., 1.)
}
#[godot_api]
impl INode for RideSound {
    fn ready(&mut self) {
        let mut loader = ResourceLoader::singleton();
        for key in LOOPS.iter().map(|x| x.1).chain([
            "kick_crank_fail",
            "kick_crank_start",
            "engine_stall",
            "gear_clunk",
            "indicator_click",
            "gravel_crunch",
        ]) {
            let path = GString::from(format!("res://assets/audio/{key}.wav").as_str());
            if !loader.exists(&path) {
                continue;
            }
            if let Some(mut stream) = loader.load(&path) {
                if stream.is_class("AudioStreamWAV") && LOOPS.iter().any(|x| x.1 == key) {
                    stream.set("loop_mode", &1.to_variant());
                    let rate = stream.get("mix_rate").to::<i32>();
                    if stream.get("loop_end").to::<i32>() <= 0 && rate > 0 {
                        let end = (stream.call("get_length", &[]).to::<f64>() * rate as f64).round()
                            as i64;
                        if end > 0 {
                            stream.set("loop_begin", &0.to_variant());
                            stream.set("loop_end", &end.to_variant());
                        }
                    }
                }
                self.streams.insert(key, stream);
            }
        }
        for (id, file, vol) in LOOPS
            .into_iter()
            .chain([("oneshot", "", 0.), ("indicator", "", -8.)])
        {
            let mut player = ClassDb::singleton()
                .instantiate("AudioStreamPlayer")
                .to::<Gd<Node>>();
            player.set_name(id);
            let level = if id == "city_ambience" && !self.city_ambience_enabled {
                -60.
            } else {
                vol
            };
            player.set("volume_db", &level.to_variant());
            if let Some(stream) = self.streams.get(file) {
                player.set("stream", &stream.to_variant());
            }
            self.base_mut().add_child(&player);
            self.players.insert(id, player);
        }
        if let Some(mut bike) = self.bike_body.clone() {
            for signal in ["drivetrain_event", "riding_fault"] {
                bike.connect(signal, &self.base().callable(signal));
            }
        }
    }
    fn process(&mut self, delta: f64) {
        let Some(bike) = self
            .bike_body
            .as_ref()
            .filter(|b| b.is_instance_valid())
            .cloned()
        else {
            return;
        };
        let Ok(dt) = bike.get("drivetrain").try_to::<Gd<RefCounted>>() else {
            return;
        };
        let step = delta.clamp(0., 0.1);
        self.mix.grind = (self.mix.grind - step).max(0.);
        self.mix.speed = fade(self.mix.speed, bike.get("speed_kmh").to(), 8. * step);
        let grind = dt.get("last_event").to::<GString>() == "shift_grind_no_clutch";
        if grind && !self.mix.last_grind {
            self.grind();
        }
        self.mix.last_grind = grind;
        self.mix.zone_timer -= step;
        if self.mix.zone_timer <= 0. {
            self.mix.zone_timer = 0.25;
            self.current_ambient_zone = self.world(bike.get("global_position").to()).into();
        }
        self.ambience(step);
        let running = dt.get("engine_running").to::<bool>();
        let rpm = dt.get("engine_rpm").to::<f64>();
        for (key, gain, pitch) in [
            (
                "idle",
                (1. - (rpm - 1300.) / 2600.).clamp(0., 1.) * 0.55,
                (rpm / 1300.).clamp(0.65, 2.2),
            ),
            (
                "mid",
                (1. - (rpm - 4000.).abs() / 2800.).clamp(0., 1.) * 0.65,
                (rpm / 3900.).clamp(0.55, 1.8),
            ),
            (
                "high",
                ((rpm - 4500.) / 3500.).clamp(0., 1.) * 0.72,
                (rpm / 7200.).clamp(0.60, 1.4),
            ),
        ] {
            self.channel(key, running, db(gain), pitch);
        }
        self.channel(
            "bite",
            running
                && dt.get("in_biting_zone").to::<bool>()
                && dt.get("current_gear").to::<i32>() != 0,
            -10.,
            1.,
        );
        let crank = dt.get("starter_cranking").to::<bool>() && !running;
        if crank && !self.mix.cranking {
            self.vibrate(20);
        }
        if !crank && self.mix.cranking && running {
            self.vibrate(35);
        }
        self.mix.cranking = crank;
        self.mix.starter = if crank {
            (self.mix.starter + 16. * step).min(0.58)
        } else {
            (self.mix.starter - 14. * step).max(0.)
        };
        let pitch = if !crank {
            self.players["starter"].get("pitch_scale").to()
        } else if bike.get("throttle_input").to::<f64>() > 0.5 {
            0.92
        } else {
            1.
        };
        self.channel(
            "starter",
            crank || self.mix.starter > 0.005,
            db(self.mix.starter),
            pitch,
        );
        self.channel("horn", bike.get("horn_pressed").to(), -4., 1.);
        let skid = bike.get("front_skid").to::<bool>() || bike.get("rear_skid").to::<bool>();
        let speed = self.mix.speed;
        self.channel(
            "skid",
            skid,
            fade(-13., -5., speed / 60.),
            (0.78 + speed / 75.).clamp(0.78, 1.55),
        );
        if skid && !self.mix.skid {
            self.vibrate(55);
        }
        self.mix.skid = skid;
    }
}
impl RideSound {
    fn channel(&mut self, key: &str, on: bool, volume: f64, pitch: f64) {
        let Some(p) = self.players.get_mut(key) else {
            return;
        };
        let playing = p.get("playing").to::<bool>();
        if !on {
            if playing {
                p.call("stop", &[]);
            }
            return;
        }
        if !playing && !p.get("stream").is_nil() {
            p.call("play", &[]);
        }
        p.set("volume_db", &volume.to_variant());
        p.set("pitch_scale", &pitch.to_variant());
    }
    fn world(&self, pos: Vector3) -> &'static str {
        {
            let tree = self.base().get_tree();
            if let Some(world) = tree
                .get_current_scene()
                .and_then(|n| n.get_node_or_null("ActiveWorld"))
            {
                for child in world.get_children().iter_shared() {
                    let name = child.get_name().to_string();
                    if let Some(id) = WORLDS.iter().find(|x| **x == name) {
                        return if *id == WORLDS[0] { zone(pos) } else { *id };
                    }
                }
            }
            if let Some(root) = tree.get_root() {
                for id in WORLDS {
                    if root.get_node_or_null(id).is_some() {
                        return if id == WORLDS[0] { zone(pos) } else { id };
                    }
                }
            }
        }
        zone(pos)
    }
    fn ambience(&mut self, dt: f64) {
        let name = self.current_ambient_zone.to_string();
        let highway = matches!(name.as_str(), "MarineDrive" | "IndianHighway");
        let quiet = matches!(name.as_str(), "TrainingYard" | "RTO_TestTrack");
        let (g, w, f) = match name.as_str() {
            "DaldaliGali" => (1.30, 0.45, 0.),
            "CityArterial" => (0.95, 0.85, 0.),
            _ if highway => (0.35, 1.22, 0.08),
            _ => (0.9, 0.95, 0.),
        };
        let m = &mut self.mix;
        m.gali = fade(m.gali, g, 3. * dt);
        m.wind = fade(m.wind, w, 3. * dt);
        m.floor = fade(m.floor, f, 3. * dt);
        let s = m.speed;
        let t = ((s - 15.) / 55.).clamp(0., 1.);
        let blend = t * t * (3. - 2. * t);
        let street = fade(0.14, 0.24, s / 20.) * (1. - blend) * m.gali;
        let wind = m
            .floor
            .max(blend * fade(0.18, 0.62, (s - 15.) / 85.) * m.wind);
        self.channel(
            "ambient_gali",
            street > 0.002,
            db(street),
            (0.92 + s / 120.).clamp(0.90, 1.25),
        );
        self.channel(
            "ambient_highway",
            wind > 0.002,
            db(wind),
            (0.76 + s / 95.).clamp(0.76, 1.65),
        );
        self.channel(
            "city_ambience",
            self.city_ambience_enabled && !highway && !quiet,
            db(0.34),
            1.,
        );
        self.channel(
            "ganga_breeze",
            self.city_ambience_enabled && highway,
            db(0.38),
            1.,
        );
    }
    fn vibrate(&self, ms: i32) {
        if self.haptics_enabled && Os::singleton().has_feature("mobile") {
            Input::singleton()
                .vibrate_handheld_ex()
                .duration_ms(ms)
                .done();
        }
    }
    fn shot(&mut self, file: &str, volume: f64, pitch: f64, ms: i32) {
        if let Some(stream) = self.streams.get(file) {
            let id = if file == "indicator_click" {
                "indicator"
            } else {
                "oneshot"
            };
            if let Some(p) = self.players.get_mut(id) {
                p.set("stream", &stream.to_variant());
                p.set("volume_db", &volume.to_variant());
                p.set("pitch_scale", &pitch.to_variant());
                p.call("play", &[]);
            }
        }
        if ms > 0 {
            self.vibrate(ms);
        }
    }
    fn grind(&mut self) {
        if self.mix.grind <= 0. {
            self.mix.grind = 0.14;
            self.shot("gear_clunk", -4.5, 1.35, 28);
        }
    }
}
pub(crate) fn zone(p: Vector3) -> &'static str {
    if p.z <= -680. {
        "MarineDrive"
    } else if p.x >= 115. && (-665. ..=-25.).contains(&p.z) {
        "DaldaliGali"
    } else if p.x >= 38. && (-135. ..=25.).contains(&p.z) {
        "RTO_TestTrack"
    } else if p.z <= -98. {
        "CityArterial"
    } else {
        "TrainingYard"
    }
}
#[godot_api]
impl RideSound {
    #[func]
    fn reset_audio(&mut self) {
        for id in [
            "idle",
            "mid",
            "high",
            "bite",
            "starter",
            "horn",
            "skid",
            "oneshot",
            "indicator",
        ] {
            if let Some(player) = self.players.get_mut(id) {
                player.call("stop", &[]);
            }
        }
        self.mix = Mix {
            gali: self.mix.gali,
            wind: self.mix.wind,
            floor: self.mix.floor,
            ..Default::default()
        };
    }
    #[func]
    fn play_gear_clunk(&mut self) {
        self.shot("gear_clunk", -4., 1., 18);
    }
    #[func]
    fn riding_fault(&mut self, code: GString, _details: VarDictionary) {
        if code == "shift_grind_no_clutch" {
            self.grind();
        }
    }
    #[func]
    fn drivetrain_event(&mut self, event: GString, payload: VarDictionary) {
        match event.to_string().as_str() {
            "entered_biting_zone" => {
                if self.bike_body.as_ref().is_some_and(|b| {
                    b.get("drivetrain")
                        .to::<Gd<RefCounted>>()
                        .get("current_gear")
                        .to::<i32>()
                        != 0
                }) {
                    self.vibrate(25);
                }
            }
            "shift_grind_no_clutch" => self.grind(),
            "stalled" => self.shot("engine_stall", -2., 1., 95),
            "kick_attempt" => {
                if payload.get("started").is_some_and(|v| v.to::<bool>()) {
                    self.shot("kick_crank_start", -2., 1., 45)
                } else {
                    self.shot("kick_crank_fail", -2., 1., 30)
                }
            }
            "indicator_tick" => self.shot("indicator_click", -8., 1., 0),
            "speed_breaker_hit" | "pothole_hit" => self.shot("gravel_crunch", -6., 1., 40),
            "collision" => self.shot("gravel_crunch", 0., 1., 140),
            _ => {}
        }
    }
}
