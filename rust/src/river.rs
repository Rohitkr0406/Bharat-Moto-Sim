use crate::map::StreetMap;
use godot::{
    classes::{ClassDb, PackedScene, ResourceLoader},
    prelude::*,
};

fn point(p: Vector3) -> Vector2 {
    Vector2::new(p.x, p.z)
}
fn offset(p: Vector3, d: Vector2) -> Vector3 {
    p + Vector3::new(d.x, 0., d.y)
}
fn direction(v: Vector2, fallback: Vector2) -> Vector2 {
    if v.length_squared() > 0.01 {
        v.normalized()
    } else {
        fallback
    }
}
fn route(
    map: &StreetMap,
    spec: &VarDictionary,
    origin: Vector3,
    wrong: bool,
) -> (f32, Array<Vector3>) {
    let lateral = spec.at("off").to::<f32>();
    let width = if wrong {
        lateral.abs()
    } else {
        lateral.abs().max(1.8)
    };
    let nodes: Vec<_> = spec
        .at("nodes")
        .to::<VarArray>()
        .iter_shared()
        .map(|v| map.position_3d(v.to()))
        .collect();
    let n = nodes.len();
    let mut waypoints = Array::new();
    for (i, &p) in nodes.iter().enumerate() {
        let incoming = direction(point(p - nodes[(i + n - 1) % n]), Vector2::RIGHT);
        let outgoing = direction(point(nodes[(i + 1) % n] - p), incoming);
        let a = Vector2::new(-incoming.y, incoming.x);
        let b = Vector2::new(-outgoing.y, outgoing.x);
        if !wrong && incoming.dot(outgoing) < -0.5 {
            for right in [a, b] {
                waypoints.push(origin + offset(p, -right * width));
            }
            continue;
        }
        let right = if (a + b).length_squared() < 0.01 {
            b
        } else {
            (a + b).normalized()
        };
        let miter = (1. / right.dot(b).max(0.55)).clamp(1., 1.45);
        let delta = if wrong { lateral } else { -width * miter };
        waypoints.push(origin + offset(p, right * delta));
    }
    (width, waypoints)
}
fn water(root: &Gd<Node3D>) {
    let mut plane = root.get_node_as::<Node>("MarineDriveGangaNear");
    let mut mesh = plane.get("mesh").to::<Gd<Resource>>();
    let mat = mesh.get("material");
    if !mat
        .try_to::<Gd<Resource>>()
        .is_ok_and(|r| r.is_class("ShaderMaterial"))
    {
        return;
    }
    let mut copy = mat
        .to::<Gd<Resource>>()
        .call("duplicate", &[])
        .to::<Gd<Resource>>();
    for (key, r, g, b) in [
        ("sky_tint", 0.92, 0.48, 0.28),
        ("shallow_color", 0.06, 0.16, 0.24),
        ("deep_color", 0.14, 0.12, 0.14),
    ] {
        copy.call(
            "set_shader_parameter",
            &[key.to_variant(), Color::from_rgba(r, g, b, 1.).to_variant()],
        );
    }
    mesh = mesh.call("duplicate", &[]).to();
    mesh.set("material", &copy.to_variant());
    plane.set("mesh", &mesh.to_variant());
}
pub(crate) fn assemble(
    mut parent: Gd<Node3D>,
    origin: Vector3,
    model: Callable,
    bike: Variant,
    traffic: Variant,
    free: bool,
    density: f64,
    dusk: bool,
    actors: VarArray,
) -> VarDictionary {
    let mut root = godot::tools::load::<PackedScene>("res://scenes/worlds/MarineScenery.scn")
        .instantiate()
        .unwrap()
        .cast::<Node3D>();
    if free {
        root.set_name("MarineDriveBranch");
    }
    root.set_position(origin);
    if dusk {
        water(&root);
    }
    parent.add_child(&root);
    attach_labels(&root, "river_labels");
    let mut director = traffic.try_to::<Gd<Node>>().ok();
    let graph = StreetMap::marine();
    let map = graph.bind();
    let loops = ClassDb::singleton()
        .class_call_static(
            "JSON",
            "parse_string",
            &[include_str!("river_routes.json").to_variant()],
        )
        .to::<VarArray>();
    for item in loops.iter_shared() {
        let spec = item.to::<VarDictionary>();
        let wrong = spec.get("wrong_side").is_some_and(|v| v.to::<bool>());
        let (width, wps) = route(&map, &spec, origin, wrong);
        let mut a = actor(&actors, 0);
        a.set("lane_offset_from_center", &width.to_variant());
        root.add_child(&a);
        a.call(
            "setup_vehicle",
            &[
                asset(&model, spec.at("model").to()),
                spec.at("type"),
                wps.to_variant(),
                spec.at("speed"),
                bike.clone(),
                wrong.to_variant(),
            ],
        );
        if let Some(td) = director.as_mut() {
            td.call("register_agent", &[a.to_variant()]);
        }
    }
    for id in ["kurji_park", "lct_ghat"] {
        let mut h = crate::hazard::GaliHazardAI::new_alloc();
        h.set(
            "position",
            &(map.position_3d(id.into()) + Vector3::new(0., 0., 11.2)).to_variant(),
        );
        root.add_child(&h);
        h.call(
            "setup_hazard",
            &[
                asset(&model, "props/ped_kurta.glb".into()),
                0.to_variant(),
                Vector3::FORWARD.to_variant(),
                bike.clone(),
            ],
        );
        if let Some(td) = director.as_mut() {
            td.call("register_hazard", &[h.to_variant()]);
        }
    }
    let mut life = crate::life::CityLifeDirector::new_alloc();
    life.set_name("MarineDriveCityLifeDirector");
    root.add_child(&life);
    life.call(
        "setup",
        &[
            root.to_variant(),
            "marine_drive".to_variant(),
            origin.to_variant(),
            bike,
            traffic,
            model.to_variant(),
            density.to_variant(),
        ],
    );
    if dusk {
        life.call("set_dusk_mode", &[true.to_variant()]);
    }
    let mut checkpoints = Array::<Vector3>::new();
    let mut turns = Array::<VarDictionary>::new();
    if !free {
        for id in [
            "kurji_park",
            "lct_ghat",
            "collectorate_gm_link",
            "pmch_junction",
            "nit_ghat_loop",
        ] {
            checkpoints.push(origin + map.position_3d(id.into()) + Vector3::UP * 0.4);
        }
        let mut turn = VarDictionary::new();
        turn.set("pos", checkpoints.at(3));
        turn.set("dir", "right");
        turn.set("checked", false);
        turns.push(&turn);
    }
    let mut result = VarDictionary::new();
    result.set("spawn", map.default_spawn(origin));
    result.set("checkpoints", &checkpoints);
    result.set("turn_zones", &turns);
    result
}
pub(crate) fn actor(actors: &VarArray, i: usize) -> Gd<Node> {
    actors
        .at(i)
        .to::<Gd<Resource>>()
        .call("new", &[])
        .to::<Gd<Node>>()
}
pub(crate) fn asset(model: &Callable, name: GString) -> Variant {
    if model.is_valid() {
        let mut args = VarArray::new();
        args.push(&name.to_variant());
        let scene = model.callv(&args);
        if !scene.is_nil() {
            return scene;
        }
    }
    let path = format!("res://assets/models/{name}");
    let mut loader = ResourceLoader::singleton();
    if loader.exists(&path) {
        loader.load(&path).to_variant()
    } else {
        Variant::nil()
    }
}

pub(crate) fn attach_labels(root: &Gd<Node3D>, key: &str) {
    for row in root
        .get_meta(key)
        .to::<Array<VarDictionary>>()
        .iter_shared()
    {
        let mut holder = root.get_node_as::<Node3D>(&row.at("parent").to::<NodePath>());
        let mut label = ClassDb::singleton()
            .instantiate("Label3D")
            .to::<Gd<Node3D>>();
        holder.add_child(&label);
        for field in [
            "text",
            "font_size",
            "pixel_size",
            "modulate",
            "transform",
            "billboard",
        ] {
            label.set(field, &row.at(field));
        }
    }
}
