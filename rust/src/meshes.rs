use crate::weather::resource;
use godot::classes::{ClassDb, Engine, Node3D, PackedScene, ResourceLoader};
use godot::prelude::*;
#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub(crate) struct StaticMeshBatcher {
    base: Base<RefCounted>,
}

// Godot owns the cache lifetime. No static Gd handles survive engine shutdown.
fn cache() -> VarDictionary {
    let mut engine = Engine::singleton();
    const KEY: &str = "_bharat_mesh_cache";
    if engine.has_meta(KEY) {
        return engine.get_meta(KEY).to();
    }
    let map = VarDictionary::new();
    engine.set_meta(KEY, &map.to_variant());
    map
}
fn material(mut data: VarDictionary) -> Gd<Resource> {
    if let Some(m) = data.get("_actor_material") {
        return m.to();
    }
    let mut m = resource(
        "StandardMaterial3D",
        &[
            ("vertex_color_use_as_albedo", true.to_variant()),
            ("vertex_color_is_srgb", false.to_variant()),
            ("roughness", 0.62.to_variant()),
            ("metallic", 0.08.to_variant()),
        ],
    );
    m.set("resource_name", &"Mat_BatchedActorShared".to_variant());
    data.set("_actor_material", &m);
    m
}

#[derive(Default)]
struct Batch {
    vertices: PackedVector3Array,
    normals: PackedVector3Array,
    colors: PackedColorArray,
    walker: bool,
}
impl Batch {
    fn surface(&mut self, arrays: VarArray, transform: Transform3D, base: Color) {
        let Some(points) = arrays
            .get(0)
            .and_then(|v| v.try_to::<PackedVector3Array>().ok())
        else {
            return;
        };
        if points.is_empty() {
            return;
        }
        let normals = arrays
            .get(1)
            .and_then(|v| v.try_to::<PackedVector3Array>().ok())
            .unwrap_or_default();
        let colors = arrays
            .get(3)
            .and_then(|v| v.try_to::<PackedColorArray>().ok())
            .unwrap_or_default();
        let indices = arrays
            .get(12)
            .and_then(|v| v.try_to::<PackedInt32Array>().ok())
            .unwrap_or_default();
        let n = transform.basis.inverse().transposed();
        let count = if indices.is_empty() {
            points.len()
        } else {
            indices.len()
        };
        for i in 0..count {
            let idx = if indices.is_empty() {
                i
            } else {
                indices[i] as usize
            };
            let tint = if idx < colors.len() {
                let c = colors[idx];
                Color::from_rgb(c.r * base.r, c.g * base.g, c.b * base.b)
            } else {
                base
            };
            self.colors.push(tint.srgb_to_linear());
            self.vertices.push(transform * points[idx]);
            let normal = if idx < normals.len() {
                n * normals[idx]
            } else {
                Vector3::UP
            };
            self.normals.push(if normal.length_squared() > 0. {
                normal.normalized()
            } else {
                Vector3::ZERO
            });
        }
    }
    fn collect(&mut self, mut part: Gd<Node>, root: &Gd<Node3D>) {
        if !part.get("visible").to::<bool>() {
            return;
        }
        let Ok(mut mesh) = part.get("mesh").try_to::<Gd<Resource>>() else {
            return;
        };
        let mut xf = Transform3D::IDENTITY;
        let mut current = Some(part.clone());
        while let Some(node) = current {
            if node.instance_id() == root.instance_id() {
                break;
            }
            if let Ok(spatial) = node.clone().try_cast::<Node3D>() {
                xf = spatial.get_transform() * xf;
            }
            current = node.get_parent();
        }
        for index in 0..mesh.call("get_surface_count", &[]).to::<i32>() {
            let args = [index.to_variant()];
            let mut m = part.call("get_surface_override_material", &args);
            if m.is_nil() {
                m = mesh.call("surface_get_material", &args);
            }
            // Walker materials are opaque. Pack roughness into the unused
            // vertex alpha channel so one draw retains fabric and skin shading.
            let mut tint = m
                .try_to::<Gd<Resource>>()
                .ok()
                .filter(|m| m.is_class("BaseMaterial3D"))
                .map(|m| m.get("albedo_color").to::<Color>())
                .unwrap_or(Color::from_rgb(0.75, 0.75, 0.75));
            if self.walker {
                let mat = m.to::<Gd<Resource>>();
                tint.a = mat.get("roughness").to();
            }
            self.surface(mesh.call("surface_get_arrays", &args).to(), xf, tint);
        }
    }
    fn finish(self, data: VarDictionary) -> Option<Gd<Resource>> {
        if self.vertices.is_empty() {
            return None;
        }
        let mut arrays = VarArray::new();
        arrays.resize(13, &Variant::nil());
        arrays.set(0, &self.vertices.to_variant());
        arrays.set(1, &self.normals.to_variant());
        arrays.set(3, &self.colors.to_variant());
        let mut mesh = resource("ArrayMesh", &[]);
        mesh.call(
            "add_surface_from_arrays",
            &[3.to_variant(), arrays.to_variant()],
        );
        if mesh.call("get_surface_count", &[]).to::<i32>() == 0 {
            return None;
        }
        let mat = if self.walker {
            if let Some(m) = data.get("_walker_material") {
                m.to::<Gd<Resource>>()
            } else {
                let mut data = data;
                // Let Godot infer Shader from the extension. If unavailable,
                // skip batching so the original walker parts stay visible.
                let shader = ResourceLoader::singleton()
                    .load("res://assets/shaders/walker.gdshader")
                    .filter(|s| s.is_class("Shader"))?;
                let m = resource("ShaderMaterial", &[("shader", shader.to_variant())]);
                data.set("_walker_material", &m);
                m
            }
        } else {
            material(data)
        };
        mesh.call("surface_set_material", &[0.to_variant(), mat.to_variant()]);
        Some(mesh)
    }
}
#[godot_api]
impl StaticMeshBatcher {
    #[func]
    pub(crate) fn merge_subtree_into_single_mesh(
        root: Option<Gd<Node3D>>,
        key: GString,
        shadow: bool,
        end: f64,
        layer: i32,
    ) -> Option<Gd<Node3D>> {
        let mut root = root?;
        if !root
            .find_children_ex("*")
            .type_("Skeleton3D")
            .owned(false)
            .done()
            .is_empty()
        {
            return None;
        }
        let parts = root
            .find_children_ex("*")
            .type_("MeshInstance3D")
            .owned(false)
            .done();
        let mut data = cache();
        let merged = if let Some(cached) = data.get(&key) {
            cached.to::<Gd<Resource>>()
        } else {
            let mut batch = Batch::default();
            for part in parts.iter_shared() {
                batch.collect(part, &root);
            }
            let mesh = batch.finish(data.clone())?;
            if !key.is_empty() {
                data.set(&key, &mesh);
            }
            mesh
        };
        for mut part in parts.iter_shared() {
            if let Some(mut parent) = part.get_parent() {
                parent.remove_child(&part);
            }
            part.queue_free();
        }
        let mut out = ClassDb::singleton()
            .instantiate("MeshInstance3D")
            .to::<Gd<Node3D>>();
        out.set_name("BatchedMesh");
        out.set("mesh", &merged.to_variant());
        out.set("cast_shadow", &i32::from(shadow).to_variant());
        out.set("visibility_range_end", &end.to_variant());
        out.set("layers", &layer.to_variant());
        root.add_child(&out);
        Some(out)
    }

    #[func]
    fn fleet_models(
        mut agent: Gd<Node3D>,
        model: GString,
        base: Gd<PackedScene>,
        dir: GString,
        paint: Gd<Resource>,
    ) {
        for (level, (begin, end)) in [(0., 25.), (25., 68.), (68., 0.)].into_iter().enumerate() {
            let scene = if level == 0 {
                base.clone()
            } else {
                let path = GString::from(format!("{dir}{model}_{level}.glb").as_str());
                let Some(scene) = ResourceLoader::singleton().load(&path) else {
                    continue;
                };
                scene.cast::<PackedScene>()
            };
            let Some(instance) = scene.instantiate() else {
                continue;
            };
            agent.add_child(&instance);
            for mut mesh in instance
                .find_children_ex("*")
                .type_("MeshInstance3D")
                .owned(false)
                .done()
                .iter_shared()
            {
                mesh.set("material_override", &paint.to_variant());
                mesh.set("visibility_range_begin", &begin.to_variant());
                mesh.set("visibility_range_end", &end.to_variant());
                if level > 0 {
                    mesh.set("cast_shadow", &0.to_variant());
                }
            }
        }
    }
}

#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub(crate) struct RideFleet {
    base: Base<RefCounted>,
}
const FLEET: &str = "res://assets/models/vehicles/fleet/";
#[godot_api]
impl RideFleet {
    #[func]
    pub(crate) fn directory() -> GString {
        FLEET.into()
    }
    #[func]
    pub(crate) fn catalog() -> VarDictionary {
        let mut d = cache();
        if let Some(data) = d.get("_fleet_catalog") {
            return data.to();
        }
        let data =
            crate::storage::RideFiles::read_map(GString::from(&format!("{FLEET}catalog.json")));
        if let Ok(c) = data.try_to::<VarDictionary>() {
            d.set("_fleet_catalog", &c);
            return c;
        }
        godot_error!("Vehicle catalog unavailable");
        VarDictionary::new()
    }
    #[func]
    pub(crate) fn add_models(agent: Gd<Node3D>, id: GString, base: Gd<PackedScene>) {
        let model = Self::catalog()
            .at(&id)
            .to::<VarDictionary>()
            .at("model")
            .to::<GString>();
        let index = agent.instance_id().to_i64().rem_euclid(5) as usize;
        let mut data = cache();
        if !data.contains_key("_paints") {
            let shader = resource(
                "Shader",
                &[(
                    "code",
                    r#"
shader_type spatial;
uniform sampler2D palette : source_color, filter_nearest;
uniform float paint_id;
void fragment() {
	float slot = floor(UV.x * 16.0);
	if (slot == 5.0) { slot = paint_id; }
	ALBEDO = texture(palette, vec2((slot+0.5)/16.0,0.5)).rgb;
	ROUGHNESS = 0.55;
}
"#
                    .to_variant(),
                )],
            );
            let palette = ResourceLoader::singleton()
                .load(&format!("{FLEET}palette.png"))
                .to_variant();
            let mut paints = VarArray::new();
            for slot in [5., 7., 8., 14., 11.] {
                let mut mat = resource("ShaderMaterial", &[("shader", shader.to_variant())]);
                mat.call(
                    "set_shader_parameter",
                    &["palette".to_variant(), palette.clone()],
                );
                mat.call(
                    "set_shader_parameter",
                    &["paint_id".to_variant(), slot.to_variant()],
                );
                paints.push(&mat.to_variant());
            }
            data.set("_paints", &paints);
        }
        StaticMeshBatcher::fleet_models(
            agent,
            model,
            base,
            Self::directory(),
            data.at("_paints").to::<VarArray>().at(index).to(),
        );
    }
}

// Keep animation pivots independent. Only the four stock untextured GLBs
// use this path, and an unsupported surface leaves the original group intact.
pub(crate) fn batch_walker(root: &Gd<Node>, path: &str) {
    let mut groups = std::collections::BTreeMap::<String, (Gd<Node3D>, Vec<Gd<Node>>)>::new();
    for part in root
        .find_children_ex("*")
        .type_("MeshInstance3D")
        .owned(false)
        .done()
        .iter_shared()
    {
        let mut pivot = part.get_parent().unwrap();
        let key = loop {
            let name = pivot.get_name().to_string();
            if matches!(name.as_str(), "Leg_L" | "Leg_R" | "Arm_L" | "Arm_R") {
                break name;
            }
            if pivot == *root {
                break "body".to_string();
            }
            pivot = pivot.get_parent().unwrap();
        };
        groups
            .entry(key)
            .or_insert_with(|| (pivot.cast(), Vec::new()))
            .1
            .push(part);
    }
    let mut data = cache();
    'group: for (key, (mut pivot, parts)) in groups {
        if parts.len() < 2 {
            continue;
        }
        let id = format!("walker|{path}|{key}");
        let mesh = if let Some(m) = data.get(id.as_str()) {
            m
        } else {
            let mut batch = Batch {
                walker: true,
                ..Default::default()
            };
            for part in &parts {
                let Ok(mut mesh) = part.get("mesh").try_to::<Gd<Resource>>() else {
                    continue 'group;
                };
                if !part.get("visible").to::<bool>()
                    || !part.get("material_override").is_nil()
                    || mesh.call("get_surface_count", &[]).to::<i32>() != 1
                {
                    continue 'group;
                }
                let Ok(mat) = mesh
                    .call("surface_get_material", &[0.to_variant()])
                    .try_to::<Gd<Resource>>()
                else {
                    continue 'group;
                };
                if !mat.is_class("BaseMaterial3D")
                    || !mat.get("albedo_texture").is_nil()
                    || mat.get("metallic").to::<f32>() != 0.
                    || mat.get("transparency").to::<i32>() != 0
                {
                    continue 'group;
                }
                let before = batch.vertices.len();
                batch.collect(part.clone(), &pivot);
                if batch.vertices.len() == before {
                    continue 'group;
                }
            }
            let Some(mesh) = batch.finish(data.clone()) else {
                continue;
            };
            data.set(id.as_str(), &mesh);
            mesh.to_variant()
        };
        let mut out = ClassDb::singleton()
            .instantiate("MeshInstance3D")
            .to::<Gd<Node3D>>();
        out.set("mesh", &mesh);
        pivot.add_child(&out);
        for mut part in parts {
            part.set("visible", &false.to_variant());
        }
    }
}
