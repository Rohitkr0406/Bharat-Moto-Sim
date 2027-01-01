use crate::{
    chunks::PatnaStream,
    kit::BuildingKit,
    map::StreetMap,
    river::{asset, attach_labels},
};
use godot::{
    classes::{PackedScene, ResourceLoader},
    prelude::*,
};

pub(crate) const BRANCH: &str = "res://scenes/worlds/DaldaliGaliBranch.scn";
const SOLO: &str = "res://scenes/worlds/PatnaDaldaliWorld.scn";
const SLICE: &str = "res://scenes/worlds/daldali_slice.scn";

// Read just the material table for prewarming, without creating the street nodes.
pub(crate) fn materials() -> VarDictionary {
    let mut scene = godot::tools::load::<PackedScene>(BRANCH);
    let mut state = scene.call("get_state", &[]).to::<Gd<Object>>();
    for i in 0..state
        .call("get_node_property_count", &[0.to_variant()])
        .to::<i32>()
    {
        let args = [0.to_variant(), i.to_variant()];
        if state
            .call("get_node_property_name", &args)
            .to::<StringName>()
            .to_string()
            == "metadata/materials"
        {
            return state.call("get_node_property_value", &args).to();
        }
    }
    VarDictionary::new()
}

#[derive(GodotClass)]
#[class(base=RefCounted,init)]
struct RoadBoundary {
    base: Base<RefCounted>,
    #[var]
    road_bounds: Rect2,
    outer: Array<PackedVector2Array>,
    holes: Array<PackedVector2Array>,
    segments: PackedVector2Array,
}

fn contains(rings: &Array<PackedVector2Array>, p: Vector2) -> bool {
    rings.iter_shared().any(|ring| {
        let points = ring.as_slice();
        let Some(&last) = points.last() else {
            return false;
        };
        let mut a = last;
        let mut inside = false;
        for &b in points {
            if (a.y > p.y) != (b.y > p.y) && p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x {
                inside = !inside;
            }
            a = b;
        }
        inside
    })
}
#[godot_api]
impl RoadBoundary {
    #[func]
    fn distance_to_drivable(&self, p: Vector2) -> f32 {
        if self.road_bounds.contains_point(p)
            && contains(&self.outer, p)
            && !contains(&self.holes, p)
        {
            return 0.;
        }
        let mut best = f32::INFINITY;
        for edge in self.segments.as_slice().chunks_exact(2) {
            let a = edge[0];
            let ab = edge[1] - a;
            let t = ((p - a).dot(ab) / ab.length_squared().max(1e-6)).clamp(0., 1.);
            best = best.min(p.distance_squared_to(a + ab * t));
        }
        best.sqrt()
    }
}
fn slice(root: &mut Gd<Node3D>, dusk: bool) {
    if !ResourceLoader::singleton().exists(SLICE) {
        return;
    }
    let mut block = godot::tools::load::<PackedScene>(SLICE)
        .instantiate()
        .unwrap();
    block.set_name("DaldaliVerticalSlice");
    root.add_child(&block);
    if let Some(mut lights) = block.get_node_or_null("SliceDuskShopLights") {
        lights.set("visible", &dusk.to_variant());
    }
    for mut node in block
        .find_children_ex("*")
        .owned(false)
        .done()
        .iter_shared()
    {
        if node.is_class("MeshInstance3D") {
            if node.get_name().to_string().starts_with("RoadMesh_") {
                node.set("visible", &false.to_variant());
                continue;
            }
            if let Ok(mut mat) = node.get("material_override").try_to::<Gd<Resource>>() {
                if mat.is_class("ShaderMaterial") {
                    mat.call(
                        "set_shader_parameter",
                        &[
                            "dusk_lift".to_variant(),
                            (if dusk { 1. } else { 0. }).to_variant(),
                        ],
                    );
                }
            }
        } else if node.is_class("MultiMeshInstance3D") {
            let Ok(mm) = node.get("multimesh").try_to::<Gd<Resource>>() else {
                continue;
            };
            let Ok(mut mesh) = mm.get("mesh").try_to::<Gd<Resource>>() else {
                continue;
            };
            for i in 0..mesh.call("get_surface_count", &[]).to::<i32>() {
                if let Ok(mut mat) = mesh
                    .call("surface_get_material", &[i.to_variant()])
                    .try_to::<Gd<Resource>>()
                {
                    if mat.is_class("StandardMaterial3D")
                        && mat.get("resource_name").to::<GString>().to_string()
                            == "Mat_PatnaGlassSign"
                    {
                        mat.set(
                            "emission_energy_multiplier",
                            &(if dusk { 1.35 } else { 0.08 }).to_variant(),
                        );
                    }
                }
            }
        }
    }
}

pub(crate) fn assemble(
    mut parent: Gd<Node3D>,
    origin: Vector3,
    model: Callable,
    bike: Variant,
    traffic: Variant,
    free: bool,
    hint: Vector3,
    density: f64,
    dusk: bool,
) -> VarDictionary {
    let mut root = godot::tools::load::<PackedScene>(if free { BRANCH } else { SOLO })
        .instantiate()
        .unwrap()
        .cast::<Node3D>();
    root.set_position(origin);
    parent.add_child(&root);
    attach_labels(&root, "street_labels");
    let data = root.get_meta("boundary").to::<VarDictionary>();
    let mut boundary = RoadBoundary::new_gd();
    {
        let mut b = boundary.bind_mut();
        b.road_bounds = data.at("bounds").to();
        b.outer = crate::course::scene_array(data.at("outer"));
        b.holes = crate::course::scene_array(data.at("holes"));
        b.segments = data.at("segments").to();
    }
    root.set_meta("patna_drivable", &boundary.to_variant());
    let graph = StreetMap::patna();
    let map = graph.bind();
    let spawn = hint - origin;
    let focus = if spawn.is_finite() {
        Vector2::new(spawn.x, spawn.z)
    } else {
        map.point("daldali_park".into())
    };
    BuildingKit::ensure_loaded();
    BuildingKit::set_dusk_mode(dusk);
    let mut chunks = PatnaStream::new_alloc();
    chunks.set_name("PatnaChunks");
    root.add_child(&chunks);
    chunks
        .bind_mut()
        .open_cells(free, bike.try_to().ok(), false, focus);
    let mut director = traffic.try_to::<Gd<Node>>().ok();
    for spec in crate::course::scene_array::<VarDictionary>(root.get_meta("hazards"))
        .iter_shared()
    {
        let mut h = crate::hazard::GaliHazardAI::new_alloc();
        let p = map.point(spec.at("node").to()) + spec.at("off").to::<Vector2>();
        h.set("position", &Vector3::new(p.x, 0., p.y).to_variant());
        root.add_child(&h);
        h.call(
            "setup_hazard",
            &[
                asset(&model, spec.at("model").to()),
                spec.at("kind"),
                spec.at("dir"),
                bike.clone(),
            ],
        );
        if let Some(td) = director.as_mut() {
            td.call("register_hazard", &[h.to_variant()]);
        }
    }
    let mut life = crate::life::CityLifeDirector::new_alloc();
    life.set_name("PatnaCityLifeDirector");
    root.add_child(&life);
    life.call(
        "setup",
        &[
            root.to_variant(),
            "patna".to_variant(),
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
    slice(&mut root, dusk);
    let mut result = crate::course::plan_at(&root, origin);
    let mut registry = VarDictionary::new();
    registry.set("agents", &life.get("_all_vehicles"));
    result.set("graph_traffic", &registry);
    result
}
