const STEMS: &[&str] = &[
    "patna_shopfront_a",
    "patna_shopfront_open_a",
    "patna_shopfront_open_b",
    "patna_shopfront_closed_b",
    "patna_upper_balcony_a",
    "patna_upper_window_a",
    "patna_upper_arch_a",
    "patna_rooftop_tank_a",
    "patna_rooftop_flat_b",
    "patna_rooftop_terrace_c",
    "patna_narrow_house_a",
    "patna_narrow_shop_a",
    "patna_filler_wall_gate",
    "patna_filler_side_gate",
    "patna_filler_stairs_meter",
    "patna_filler_planter_pump",
];
use crate::weather::resource;
use godot::{
    classes::{Engine, PackedScene, ResourceLoader},
    prelude::*,
};

#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub(crate) struct BuildingKit {
    base: Base<RefCounted>,
}
const DIR: &str = "res://assets/models/modular/";
fn store() -> VarDictionary {
    let mut e = Engine::singleton();
    let key = "_bharat_building_kit";
    if !e.has_meta(key) {
        let mut d = VarDictionary::new();
        d.set("variants", &VarDictionary::new());
        e.set_meta(key, &d.to_variant());
    }
    e.get_meta(key).to()
}
fn tex(name: &str) -> Variant {
    ResourceLoader::singleton()
        .load(&format!("res://assets/textures/modular/patna_{name}.png"))
        .to_variant()
}
fn find(node: Gd<Node>) -> Option<Gd<Resource>> {
    if node.is_class("MeshInstance3D") {
        if let Ok(m) = node.get("mesh").try_to::<Gd<Resource>>() {
            return Some(m);
        }
    }
    node.get_children().iter_shared().find_map(find)
}
#[godot_api]
impl BuildingKit {
    #[func]
    fn directory() -> GString {
        DIR.into()
    }
    #[func]
    fn variants() -> VarDictionary {
        store().at("variants").to()
    }
    #[func]
    fn mesh_keys() -> Array<GString> {
        let mut keys = Array::new();
        for &name in STEMS {
            if name.starts_with("patna_shopfront") || name.starts_with("patna_narrow_shop") {
                keys.push(&GString::from(name));
            }
            for level in [1, 2] {
                keys.push(&GString::from(&format!("{name}_lod{level}")));
            }
        }
        keys
    }
    #[func]
    pub(crate) fn ensure_loaded() {
        let mut d = store();
        if d.contains_key("trim") {
            return;
        }
        let mut loader = ResourceLoader::singleton();
        let mut trim = resource(
            "ShaderMaterial",
            &[
                ("resource_name", "Mat_PatnaTrim".to_variant()),
                (
                    "shader",
                    loader
                        .load("res://assets/shaders/patna_trim_shutter.gdshader")
                        .to_variant(),
                ),
            ],
        );
        for k in ["trim_albedo", "trim_normal", "trim_orm", "shutter_atlas"] {
            trim.call("set_shader_parameter", &[k.to_variant(), tex(k)]);
        }
        for (k, v) in [("normal_scale", 0.55), ("ao_light_affect", 0.60)] {
            trim.call("set_shader_parameter", &[k.to_variant(), v.to_variant()]);
        }
        let glass = resource(
            "StandardMaterial3D",
            &[
                ("resource_name", "Mat_PatnaGlassSign".to_variant()),
                ("albedo_texture", tex("glass_sign")),
                ("roughness", 0.44.to_variant()),
                ("metallic", 0.06.to_variant()),
                ("emission_enabled", true.to_variant()),
                ("emission_texture", tex("glass_sign_emit")),
                ("emission_energy_multiplier", 0.08.to_variant()),
            ],
        );
        d.set("trim", &trim);
        d.set("glass", &glass);
        for key in Self::mesh_keys().iter_shared() {
            let path = format!("{DIR}{key}.glb");
            if !loader.exists(&path) {
                continue;
            }
            let Some(root) = loader
                .load(&path)
                .and_then(|s| s.cast::<PackedScene>().instantiate())
            else {
                continue;
            };
            if let Some(mut mesh) = find(root.clone()) {
                let mut copy = mesh.call("duplicate", &[]).to::<Gd<Resource>>();
                for i in 0..copy.call("get_surface_count", &[]).to::<i32>() {
                    let original = copy.call("surface_get_material", &[i.to_variant()]);
                    let name = original
                        .try_to::<Gd<Resource>>()
                        .map(|m| m.get("resource_name").stringify().to_string())
                        .unwrap_or_default();
                    let mat = if name.contains("Glass") || name.contains("Sign") {
                        &glass
                    } else {
                        &trim
                    };
                    copy.call("surface_set_material", &[i.to_variant(), mat.to_variant()]);
                }
                d.set(&key, &copy);
            }
            root.free();
        }
    }
    #[func]
    pub(crate) fn set_dusk_mode(dusk: bool) {
        Self::ensure_loaded();
        store().at("glass").to::<Gd<Resource>>().set(
            "emission_energy_multiplier",
            &(if dusk { 1.35 } else { 0.08 }).to_variant(),
        );
    }
    #[func]
    pub(crate) fn get_variant_mesh(key: GString, tint: i32, sign: i32) -> Option<Gd<Resource>> {
        Self::ensure_loaded();
        let d = store();
        let mut cache = d.at("variants").to::<VarDictionary>();
        let id = GString::from(&format!("{key}_t{tint}_s{sign}"));
        if let Some(v) = cache.get(&id) {
            return Some(v.to());
        }
        let mut base = d.get(&key)?.to::<Gd<Resource>>();
        let name = key.to_string();
        let closed =
            name.starts_with("patna_shopfront_a") || name.starts_with("patna_shopfront_closed_b");
        if tint < 0 && !closed && sign < 0 {
            return Some(base);
        }
        let mut out = resource("ArrayMesh", &[]);
        for i in 0..base.call("get_surface_count", &[]).to::<i32>() {
            let mat = base.call("surface_get_material", &[i.to_variant()]);
            let mut arrays = base
                .call("surface_get_arrays", &[i.to_variant()])
                .to::<VarArray>();
            let mut uv = arrays.at(4).to::<PackedVector2Array>();
            if mat == d.at("trim") && (tint >= 0 || closed) {
                let vertices = arrays.at(0).to::<PackedVector3Array>();
                let mut colors = arrays
                    .at(3)
                    .try_to::<PackedColorArray>()
                    .unwrap_or_default();
                adjust_trim(&vertices, &mut uv, &mut colors, closed, tint);
                arrays.set(3, &colors.to_variant());
            } else if mat == d.at("glass") && sign >= 0 {
                for p in uv.as_mut_slice() {
                    if p.x > 0.5 {
                        p.y = (sign % 4) as f32 * 0.25 + p.y % 0.25;
                    }
                }
            }
            arrays.set(4, &uv.to_variant());
            out.call(
                "add_surface_from_arrays",
                &[3.to_variant(), arrays.to_variant()],
            );
            out.call("surface_set_material", &[i.to_variant(), mat]);
        }
        cache.set(&id, &out);
        Some(out)
    }
}
fn adjust_trim(
    vertices: &PackedVector3Array,
    uv: &mut PackedVector2Array,
    colors: &mut PackedColorArray,
    closed: bool,
    tint: i32,
) {
    let shutter = |y: f32| y > 0.680 && y < 0.820;
    let (mut lo, mut hi) = (Vector2::splat(1e9), Vector2::splat(-1e9));
    if closed {
        for (p, v) in uv.as_slice().iter().zip(vertices.as_slice()) {
            if shutter(p.y) {
                lo.x = lo.x.min(v.x);
                lo.y = lo.y.min(v.y);
                hi.x = hi.x.max(v.x);
                hi.y = hi.y.max(v.y);
            }
        }
    }
    let span = hi - lo;
    let tint_color = if tint < 0 {
        [1., 1., 1.]
    } else {
        [[0.97, 0.94, 0.86], [0.93, 0.78, 0.50], [0.86, 0.65, 0.56]][tint as usize % 3]
    };
    if colors.len() != uv.len() {
        *colors =
            PackedColorArray::from(vec![Color::from_rgba(1., 1., 1., 1.); uv.len()].as_slice());
    }
    for (i, p) in uv.as_mut_slice().iter_mut().enumerate() {
        let c = &mut colors[i];
        c.a = 1.;
        if p.y < 0.498 {
            c.r *= tint_color[0];
            c.g *= tint_color[1];
            c.b *= tint_color[2];
        }
        if shutter(p.y) && span.x > 0.2 && span.y > 0.2 {
            let v = vertices[i];
            p.x = ((v.x - lo.x) / span.x).clamp(0., 1.);
            p.y = 0.685 + 0.13 * ((hi.y - v.y) / span.y).clamp(0., 1.);
        } else if tint >= 0 && p.y > 0.50 && !shutter(p.y) {
            p.x = (p.x + (tint % 3) as f32 * 0.3333).rem_euclid(1.);
        }
    }
}
