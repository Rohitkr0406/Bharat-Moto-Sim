use godot::classes::{Node3D, Os, Time};
use godot::prelude::*;

#[derive(GodotClass)]
#[class(base=RefCounted,init)]
struct RideWorld {
    base: Base<RefCounted>,
}

#[godot_api]
impl RideWorld {
    #[func]
    fn patna(
        parent: Gd<Node3D>,
        origin: Vector3,
        model: Callable,
        bike: Variant,
        traffic: Variant,
        free: bool,
        hint: Vector3,
        density: f64,
        dusk: bool,
    ) -> VarDictionary {
        crate::patna::assemble(
            parent, origin, model, bike, traffic, free, hint, density, dusk,
        )
    }
    #[func]
    fn street_materials() -> VarDictionary {
        crate::patna::materials()
    }
    #[func]
    fn west_entry() -> Vector2 {
        Vector2::new(-520., 100.)
    }
    #[func]
    fn west_half_width() -> f32 {
        6.5
    }

    #[func]
    fn city(
        parent: Gd<Node3D>,
        origin: Vector3,
        model: Callable,
        bike: Variant,
        traffic: Variant,
        lessons: Option<Gd<Node>>,
        solo: bool,
        density: f64,
        dusk: bool,
    ) -> VarDictionary {
        crate::city::build(
            parent, origin, model, bike, traffic, lessons, solo, density, dusk, false,
        )
    }
    #[func]
    fn highway(
        parent: Gd<Node3D>,
        origin: Vector3,
        model: Callable,
        bike: Variant,
        traffic: Variant,
        solo: bool,
    ) -> VarDictionary {
        crate::city::build(
            parent, origin, model, bike, traffic, None, solo, 1., false, true,
        )
    }

    #[func]
    fn yard(
        parent: Gd<Node3D>,
        origin: Vector3,
        _model: Callable,
        _lessons: Option<Gd<Node>>,
    ) -> VarDictionary {
        crate::course::attach(parent, origin, None, false)
    }
    #[func]
    fn rto(
        parent: Gd<Node3D>,
        origin: Vector3,
        _model: Callable,
        lessons: Option<Gd<Node>>,
    ) -> VarDictionary {
        crate::course::attach(parent, origin, lessons, true)
    }

    #[func]
    fn marine(
        parent: Gd<Node3D>,
        origin: Vector3,
        model: Callable,
        bike: Variant,
        traffic: Variant,
        free: bool,
        density: f64,
        dusk: bool,
    ) -> VarDictionary {
        crate::river::assemble(parent, origin, model, bike, traffic, free, density, dusk)
    }

    #[func]
    fn assemble(
        mut builder: Gd<Node>,
        name: GString,
        requested: GString,
        bike: Variant,
        traffic: Variant,
        lessons: Variant,
    ) -> VarDictionary {
        let mut root = Node3D::new_alloc();
        root.set_name(&StringName::from(&name));
        let attached = builder.is_inside_tree();
        if attached {
            builder.add_child(&root);
        }
        let mood = RideBuilder::mood();
        let dusk = mood == "dusk";
        let density = RideBuilder::get_density_scale();
        environment(&mut root, &name, &mood);
        let hint = if name == "FreeRoamWorld" {
            RideBuilder::get_free_roam_spawn_for_zone(requested.clone()).origin
        } else {
            Vector3::splat(f32::INFINITY)
        };
        let model = builder.callable("_load_model");
        let free = name == "FreeRoamWorld";
        let which = |id: &str| match id {
            "TrainingYard" => 0,
            "RTO_TestTrack" => 1,
            "CityArterial" => 2,
            "DaldaliGali" => 3,
            "MarineDrive" | "IndianHighway" => 4,
            _ => 5,
        };
        let selected = if free {
            match which(&requested.to_string()) {
                5 => 2,
                n => n,
            }
        } else {
            which(&name.to_string())
        };
        let mut spawn = Transform3D::new(Basis::IDENTITY, Vector3::new(0., 0.35, 0.));
        let mut checkpoints = Array::<Vector3>::new();
        let mut turns = Array::<VarDictionary>::new();
        let time = Time::singleton();
        let mut last = time.get_ticks_usec();
        for (index, label) in [
            "zone_training_yard",
            "zone_rto",
            "zone_city",
            "zone_daldali",
            "zone_marine_drive",
        ]
        .iter()
        .enumerate()
        {
            if !free && index != selected {
                continue;
            }
            let origin = if free { ORIGINS[index] } else { Vector3::ZERO };
            let parent = root.clone();
            let result = match index {
                0 => Self::yard(parent, origin, model.clone(), lessons.try_to().ok()),
                1 => Self::rto(parent, origin, model.clone(), lessons.try_to().ok()),
                2 => Self::city(
                    parent,
                    origin,
                    model.clone(),
                    bike.clone(),
                    traffic.clone(),
                    lessons.try_to().ok(),
                    !free,
                    density,
                    dusk,
                ),
                3 => Self::patna(
                    parent,
                    origin,
                    model.clone(),
                    bike.clone(),
                    traffic.clone(),
                    free,
                    hint,
                    density,
                    dusk,
                ),
                _ => Self::marine(
                    parent,
                    origin,
                    model.clone(),
                    bike.clone(),
                    traffic.clone(),
                    free,
                    density,
                    dusk,
                ),
            };
            if index == 1 {
                attach(
                    &mut root,
                    "Sign",
                    origin + Vector3::new(-5.2, 0., -7.5),
                    None,
                );
            }
            if index == selected {
                spawn = result.at("spawn").to();
                if !free {
                    checkpoints = result.at("checkpoints").to();
                    turns = result
                        .get("turn_zones")
                        .and_then(|v| v.try_to().ok())
                        .unwrap_or_default();
                }
            }
            if free {
                let now = time.get_ticks_usec();
                if Os::singleton().is_debug_build() || Os::singleton().has_feature("android") {
                    godot_print!("PERF {} {:.1} ms", label, (now - last) as f64 / 1000.);
                }
                last = now;
            }
        }
        if free {
            if let Some(n) = root.get_node_or_null("RTOGround") {
                let mut ground = n.cast::<Node3D>();
                let mut pos = ground.get_position();
                pos.y = -0.254;
                ground.set_position(pos);
            }
            if let Some(mut shop) = root.get_node_or_null("DaldaliGaliBranch/GaliShop_0") {
                if let Some(mut branch) = shop.get_parent() {
                    branch.remove_child(&shop);
                }
                shop.queue_free();
            }
            attach(&mut root, "Links", Vector3::ZERO, None);
        }
        for (i, p) in checkpoints.iter_shared().enumerate() {
            attach(
                &mut root,
                "Marker",
                p,
                Some(format!("Checkpoint_{}", i + 1)),
            );
        }
        let mut surfaces = Surfaces::new(&name);
        surfaces.visit(root.clone().upcast(), "");
        if attached && root.get_parent().as_ref() == Some(&builder) {
            builder.remove_child(&root);
        }
        let mut result = VarDictionary::new();
        result.set("root", &root);
        result.set("spawn", spawn);
        result.set("checkpoints", &checkpoints);
        result.set("turn_zones", &turns);
        result
    }
}
use godot::classes::{ClassDb, Engine, PackedScene, ResourceLoader};
const ORIGINS: [Vector3; 5] = [
    Vector3::ZERO,
    Vector3::new(65., 0., -25.),
    Vector3::new(0., 0., -110.),
    Vector3::new(640., 0., -340.),
    Vector3::new(-196., 0., -1950.),
];
fn setting(key: &str, default: &str) -> GString {
    let engine = Engine::singleton();
    if engine.has_meta(key) {
        engine.get_meta(key).to()
    } else {
        default.into()
    }
}
#[derive(GodotClass)]
#[class(base=Node,init)]
pub(crate) struct RideBuilder {
    base: Base<Node>,
    models: VarDictionary,
}
#[godot_api]
impl RideBuilder {
    #[func]
    pub(crate) fn quality() -> GString {
        setting("_bharat_quality", "medium")
    }
    #[func]
    pub(crate) fn mood() -> GString {
        setting("_bharat_mood", "golden_hour")
    }
    #[func]
    fn density_preset() -> GString {
        setting("_bharat_density", "high")
    }
    #[func]
    fn set_quality(value: GString) {
        Engine::singleton().set_meta("_bharat_quality", &value.to_variant());
    }
    #[func]
    pub(crate) fn set_mood(value: GString) {
        Engine::singleton().set_meta("_bharat_mood", &value.to_variant());
    }
    #[func]
    pub(crate) fn set_density(value: GString) {
        Engine::singleton().set_meta("_bharat_density", &value.to_variant());
    }
    #[func]
    fn get_density_scale() -> f64 {
        match Self::density_preset().to_string().as_str() {
            "low" => 0.45,
            "medium" => 0.72,
            _ => 1.,
        }
    }
    #[func]
    pub(crate) fn get_mirror_update_stride(#[opt(default="")] preset: GString) -> i32 {
        let quality = if preset.is_empty() {
            Self::quality()
        } else {
            preset
        };
        match quality.to_string().as_str() {
            "high" => 2,
            "low" => 10,
            _ => 6,
        }
    }
    #[func]
    pub(crate) fn apply_quality_preset(
        root: Option<Gd<Node>>,
        #[opt(default="")] preset: GString,
    ) {
        if !preset.is_empty() {
            Self::set_quality(preset);
        }
        if let Some(root) = root {
            for node in root.find_children_ex("*").owned(false).done().iter_shared() {
                adjust(node, &Self::quality());
            }
        }
    }
    #[func]
    pub(crate) fn perf_mark(label: GString, since: i64) -> i64 {
        let now = Time::singleton().get_ticks_usec() as i64;
        if Os::singleton().is_debug_build() || Os::singleton().has_feature("android") {
            godot_print!("PERF {} {:.1} ms", label, (now - since) as f64 / 1000.);
        }
        now
    }
    #[func]
    pub(crate) fn get_zone_for_position(p: Vector3) -> GString {
        crate::session::RideSession::zone_at(p)
    }
    #[func]
    pub(crate) fn patna_origin() -> Vector3 {
        ORIGINS[3]
    }
    #[func]
    pub(crate) fn marine_origin() -> Vector3 {
        ORIGINS[4]
    }
    #[func]
    fn get_zone_spawn(zone: GString) -> Transform3D {
        Self::get_free_roam_spawn_for_zone(zone)
    }
    #[func]
    pub(crate) fn get_free_roam_spawn_for_zone(zone: GString) -> Transform3D {
        use crate::map::StreetMap;
        let p = match zone.to_string().as_str() {
            "TrainingYard" => Vector3::UP * 0.35,
            "RTO_TestTrack" => ORIGINS[1] + Vector3::new(0., 0.35, -3.5),
            "DaldaliGali" => return StreetMap::patna().bind().default_spawn(ORIGINS[3]),
            "MarineDrive" | "IndianHighway" => {
                return StreetMap::marine().bind().default_spawn(ORIGINS[4]);
            }
            _ => ORIGINS[2] + Vector3::new(2.4, 0.35, -2.),
        };
        Transform3D::new(Basis::IDENTITY, p)
    }
    #[func]
    fn _load_model(&mut self, path: GString) -> Variant {
        if let Some(scene) = self.models.get(&path) {
            return scene;
        }
        let file = format!("res://assets/models/{path}");
        let mut loader = ResourceLoader::singleton();
        if !loader.exists(&file) {
            return Variant::nil();
        }
        let scene = loader.load(&file).to_variant();
        self.models.set(&path, &scene);
        scene
    }
    #[func(gd_self)]
    fn build_world(
        this: Gd<Self>,
        name: GString,
        bike: Variant,
        traffic: Variant,
        lessons: Variant,
        #[opt(default="CityArterial")] requested: GString,
    ) -> VarDictionary {
        RideWorld::assemble(this.upcast(), name, requested, bike, traffic, lessons)
    }
}

fn template(key: &str) -> Gd<Node> {
    let path = format!("res://scenes/worlds/{key}.scn");
    godot::tools::load::<PackedScene>(&path)
        .instantiate()
        .unwrap()
}
fn attach(root: &mut Gd<Node3D>, key: &str, offset: Vector3, name: Option<String>) {
    let mut scene = template(key);
    for mut child in scene.get_children().iter_shared() {
        child.set_owner(Option::<&Gd<Node>>::None);
        scene.remove_child(&child);
        let mut n = child.cast::<Node3D>();
        let pos = n.get_position() + offset;
        n.set_position(pos);
        if let Some(id) = &name {
            n.set_name(id);
        }
        root.add_child(&n);
    }
    scene.free();
}
fn adjust(mut n: Gd<Node>, quality: &GString) {
    let high = quality.to_string() == "high";
    if n.is_class("WorldEnvironment") {
        if let Ok(mut env) = n.get("environment").try_to::<Gd<Resource>>() {
            env.set("glow_enabled", &high.to_variant());
        }
    } else if n.is_class("DirectionalLight3D") {
        let shadow = quality.to_string() != "low";
        n.set("shadow_enabled", &shadow.to_variant());
        if shadow {
            n.set(
                "directional_shadow_mode",
                &(if high { 1 } else { 0 }).to_variant(),
            );
            n.set(
                "directional_shadow_max_distance",
                &(if high { 92. } else { 38. }).to_variant(),
            );
        }
    }
}
fn environment(root: &mut Gd<Node3D>, name: &GString, mood: &GString) {
    let district = match name.to_string().as_str() {
        "IndianHighway" | "MarineDrive" => "MarineDrive",
        _ => "CityArterial",
    };
    let key = match mood.to_string().as_str() {
        "morning" | "daylight" => "morning",
        "dusk" => "dusk",
        _ => "golden_hour",
    };
    let mut scene = template(&format!("{district}_{key}"));
    let quality = RideBuilder::quality();
    for mut n in scene.get_children().iter_shared() {
        n.set_owner(Option::<&Gd<Node>>::None);
        scene.remove_child(&n);
        adjust(n.clone(), &quality);
        root.add_child(&n);
    }
    scene.free();
}

struct Surfaces {
    props: f32,
    strips: f32,
    materials: VarDictionary,
}
impl Surfaces {
    fn new(world: &GString) -> Self {
        let highway = world.to_string() == "IndianHighway";
        Self {
            props: if highway || world.to_string() == "FreeRoamWorld" {
                175.
            } else {
                135.
            },
            strips: if highway { 185. } else { 130. },
            materials: VarDictionary::new(),
        }
    }
    fn texture(&mut self, node: &Gd<Node>, key: &str) {
        let (x, z, r, g, b, rough) = match key {
            "YardFloor" => (18., 22., 0.84, 0.85, 0.87, 0.78),
            "HillRampUp" | "HillRampDown" => (1.5, 4., 0.88, 0.89, 0.91, 0.76),
            "HillPlateau" => (1.5, 2., 0.88, 0.89, 0.91, 0.76),
            "RTOGround" => (9., 14., 0.92, 0.93, 0.95, 0.76),
            "RTOSlopeUp" | "RTOSlopeDown" => (1.2, 2.4, 0.86, 0.87, 0.89, 0.76),
            "RTOSlopeTop" => (1.2, 1.2, 0.86, 0.87, 0.89, 0.76),
            "GravelTestStrip" => (1.5, 7., 0.95, 0.90, 0.82, 0.94),
            _ => return,
        };
        let mat = if let Some(m) = self.materials.get(key) {
            m
        } else {
            let (image, normal) = if key == "GravelTestStrip" {
                ("gali_cobble_dust.png", "sand_normal.png")
            } else {
                ("asphalt_road.png", "asphalt_normal.png")
            };
            let mut loader = ResourceLoader::singleton();
            let file = format!("res://assets/textures/{image}");
            if !loader.exists(&file) {
                return;
            }
            let mut m = ClassDb::singleton()
                .instantiate("StandardMaterial3D")
                .to::<Gd<Resource>>();
            m.set("albedo_texture", &loader.load(&file).to_variant());
            m.set("uv1_scale", &Vector3::new(x, z, 1.).to_variant());
            m.set("albedo_color", &Color::from_rgba(r, g, b, 1.).to_variant());
            m.set("roughness", &rough.to_variant());
            let file = format!("res://assets/textures/pbr/{normal}");
            if loader.exists(&file) {
                m.set("normal_enabled", &true.to_variant());
                m.set("normal_texture", &loader.load(&file).to_variant());
                m.set("normal_scale", &0.18.to_variant());
            }
            self.materials.set(key, &m);
            m.to_variant()
        };
        for child in node.get_children().iter_shared() {
            if child.is_class("MeshInstance3D")
                && let Ok(mut mesh) = child.get("mesh").try_to::<Gd<Resource>>()
                && mesh.is_class("BoxMesh")
            {
                mesh.set("material", &mat);
            }
        }
    }
    fn visit(&mut self, mut n: Gd<Node>, parent: &str) {
        if n.is_class("TrafficAgent") || n.is_class("GaliHazardAI") {
            return;
        }
        let name = n.get_name().to_string();
        if n.is_class("StaticBody3D") {
            self.texture(&n, &name);
        }
        if name == "PoliceBoothBase"
            && !n
                .get_children()
                .iter_shared()
                .any(|c| c.is_class("OccluderInstance3D"))
        {
            let db = ClassDb::singleton();
            let mut occ = db.instantiate("OccluderInstance3D").to::<Gd<Node>>();
            let mut shape = db.instantiate("BoxOccluder3D").to::<Gd<Resource>>();
            shape.set("size", &Vector3::new(1.7, 2.3, 2.3).to_variant());
            occ.set("occluder", &shape.to_variant());
            n.add_child(&occ);
        }
        if n.is_class("GeometryInstance3D") {
            self.ranges(&mut n, &name, parent);
        }
        for child in n.get_children().iter_shared() {
            self.visit(child, &name);
        }
    }
    fn ranges(&self, n: &mut Gd<Node>, name: &str, parent: &str) {
        let starts = |items: &[&str]| {
            items
                .iter()
                .any(|s| name.starts_with(s) || parent.starts_with(s))
        };
        let marking = [
            "Dash",
            "dash",
            "Crosswalk",
            "Stripe",
            "stripe",
            "Line",
            "line",
            "Arrow",
            "arrow",
            "Paint",
            "paint",
            "Reflector",
            "Marking",
        ]
        .iter()
        .any(|s| name.contains(s));
        let old = n.get("visibility_range_end").to::<f32>();
        let (dist, disable) = if starts(&[
            "YardFloor",
            "RTOGround",
            "CityRoad",
            "GaliRoad",
            "HighwayDeck",
            "CrossRoad",
            "Sidewalk",
            "Shoulder",
            "GaliDust",
            "GravelTestStrip",
            "MedianDivider",
            "Guardrail",
            "HillRamp",
            "HillPlateau",
            "RTOSlope",
            "RTOBalancePlank",
            "EdgeDustDrift",
            "RumbleStrip",
            "FreeRoamCityToDaldaliBridge",
            "FreeRoamCityToHighwayBridge",
            "FreeRoamDaldaliTurnaround",
            "PatnaRoad",
            "PatnaJunction",
            "PatnaDust",
            "PatnaTerrain",
            "PatnaWhite",
            "PatnaYellow",
        ]) {
            (0., true)
        } else if starts(&["Patna", "MarineDrive"]) {
            if !marking && (old > 0. || name.contains("_C")) {
                return;
            }
            (0., false)
        } else if starts(&[
            "YardCurb",
            "RTOCurb",
            "CityBarrier",
            "CrossBarrier",
            "HighwayBarrier",
            "EndOfGaliBarrier",
            "StartOfGaliBarrier",
            "FreeRoamBridgeCurb",
            "FreeRoamDaldaliEndCurb",
        ]) {
            (0., false)
        } else if name.starts_with("Checkpoint_") {
            (0., true)
        } else if n.is_class("MultiMeshInstance3D") {
            (if marking { 0. } else { self.strips }, true)
        } else if n.is_class("MeshInstance3D") {
            if let Ok(mesh) = n.get("mesh").try_to::<Gd<Resource>>()
                && mesh.is_class("BoxMesh")
            {
                let s = mesh.get("size").to::<Vector3>();
                if s.y > 0.06 || s.x >= 12. || s.z >= 60. {
                    return;
                }
                (0., true)
            } else if parent.starts_with("GaliPothole_")
                || name.contains("pothole")
                || name.contains("speed_breaker")
            {
                (95., true)
            } else if old <= 0. {
                let small = [
                    "cone", "Cone", "sensor", "Sensor", "Pothole", "pothole", "Breaker", "breaker",
                ]
                .iter()
                .any(|s| name.contains(s) || parent.contains(s));
                (if small { 95. } else { self.props }, false)
            } else {
                return;
            }
        } else {
            return;
        };
        if disable {
            n.set("cast_shadow", &0.to_variant());
        }
        if dist != old {
            n.set("visibility_range_end", &dist.to_variant());
        }
    }
}
