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
            let tint = m
                .try_to::<Gd<Resource>>()
                .ok()
                .filter(|m| m.is_class("BaseMaterial3D"))
                .map(|m| m.get("albedo_color").to::<Color>())
                .unwrap_or(Color::from_rgb(0.75, 0.75, 0.75));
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
        mesh.call(
            "surface_set_material",
            &[0.to_variant(), material(data).to_variant()],
        );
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
