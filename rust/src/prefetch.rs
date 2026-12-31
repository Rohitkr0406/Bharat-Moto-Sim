const PATHS: &[&str] = &[
    "res://scenes/worlds/daldali_slice.scn",
    crate::patna::BRANCH,
    "res://assets/textures/modular/patna_glass_sign.png",
    "res://assets/textures/modular/patna_glass_sign_emit.png",
    "res://assets/textures/modular/patna_shutter_atlas.png",
    "res://assets/textures/modular/patna_trim_albedo.png",
    "res://assets/textures/modular/patna_trim_normal.png",
    "res://assets/textures/modular/patna_trim_orm.png",
    "res://assets/textures/pbr/asphalt_normal.png",
    "res://assets/textures/pbr/concrete_clean.png",
    "res://assets/textures/pbr/concrete_normal.png",
    "res://assets/textures/pbr/contact_shadow.png",
    "res://assets/textures/pbr/facade_apartment.png",
    "res://assets/textures/pbr/facade_apartment_normal.png",
    "res://assets/textures/pbr/foliage_leaf.png",
    "res://assets/textures/pbr/foliage_normal.png",
    "res://assets/textures/pbr/grass_mottled.png",
    "res://assets/textures/pbr/grass_normal.png",
    "res://assets/textures/pbr/median_by_stripe.png",
    "res://assets/textures/pbr/sand_diara.png",
    "res://assets/textures/pbr/sand_normal.png",
    "res://assets/textures/pbr/water_normal.png",
    "res://assets/textures/hdri/kloofendal_48d_puresky_1k.hdr",
    "res://assets/audio/ambient_gali.wav",
    "res://assets/audio/ambient_highway.wav",
    "res://assets/audio/bike_horn.wav",
    "res://assets/audio/city_ambience.wav",
    "res://assets/audio/clutch_bite_rumble.wav",
    "res://assets/audio/engine_high.wav",
    "res://assets/audio/engine_idle.wav",
    "res://assets/audio/engine_mid.wav",
    "res://assets/audio/engine_stall.wav",
    "res://assets/audio/ganga_breeze.wav",
    "res://assets/audio/gear_clunk.wav",
    "res://assets/audio/gravel_crunch.wav",
    "res://assets/audio/indicator_click.wav",
    "res://assets/audio/kick_crank_fail.wav",
    "res://assets/audio/kick_crank_start.wav",
    "res://assets/audio/starter_crank.wav",
    "res://assets/audio/tire_skid.wav",
    "res://assets/models/props/bougainvillea_bush.glb",
    "res://assets/models/props/bunting_festoon.glb",
    "res://assets/models/props/chai_stall.glb",
    "res://assets/models/props/flex_board_coaching.glb",
    "res://assets/models/props/neem_tree.glb",
    "res://assets/models/props/palm_tree.glb",
    "res://assets/models/props/ped_kurta.glb",
    "res://assets/models/props/ped_saree.glb",
    "res://assets/models/props/ped_shirt.glb",
    "res://assets/models/props/ped_student.glb",
    "res://assets/models/props/pedestrian.glb",
    "res://assets/models/props/peepal_tree.glb",
    "res://assets/models/props/pigeon_bird.glb",
    "res://assets/models/props/plastic_chairs_table.glb",
    "res://assets/models/props/pothole_patch.glb",
    "res://assets/models/props/rto_arch.glb",
    "res://assets/models/props/rto_cone.glb",
    "res://assets/models/props/rto_sensor_pole.glb",
    "res://assets/models/props/shopfront_gali.glb",
    "res://assets/models/props/sitting_cow.glb",
    "res://assets/models/props/speed_breaker.glb",
    "res://assets/models/props/stray_cow.glb",
    "res://assets/models/props/stray_dog.glb",
    "res://assets/models/props/street_light_modern.glb",
    "res://assets/models/props/traffic_signal.glb",
    "res://assets/models/props/vegetable_thela.glb",
    "res://assets/models/props/wooden_ganga_boat.glb",
    "res://assets/models/vehicles/auto_rickshaw.glb",
    "res://assets/models/vehicles/e_rickshaw.glb",
    "res://assets/models/vehicles/fleet/auto_rickshaw_0.glb",
    "res://assets/models/vehicles/fleet/city_scooter_0.glb",
    "res://assets/models/vehicles/fleet/classic_scooter_0.glb",
    "res://assets/models/vehicles/fleet/commuter_0.glb",
    "res://assets/models/vehicles/fleet/cruiser_0.glb",
    "res://assets/models/vehicles/fleet/cycle_rickshaw_0.glb",
    "res://assets/models/vehicles/fleet/e_rickshaw_0.glb",
    "res://assets/models/vehicles/fleet/hatch_0.glb",
    "res://assets/models/vehicles/fleet/indian_bus_0.glb",
    "res://assets/models/vehicles/fleet/indian_truck_0.glb",
    "res://assets/models/vehicles/fleet/palette.png",
    "res://assets/models/vehicles/fleet/sedan_0.glb",
    "res://assets/models/vehicles/fleet/sport_0.glb",
    "res://assets/models/vehicles/fleet/suv_0.glb",
    "res://assets/models/vehicles/fleet/vintage_0.glb",
    "res://assets/models/vehicles/indian_bus.glb",
    "res://assets/models/vehicles/indian_car.glb",
    "res://assets/models/vehicles/indian_truck.glb",
    "res://assets/models/vehicles/moving_scooter_with_rider.glb",
    "res://assets/models/vehicles/parked_scooter.glb",
    "res://assets/textures/asphalt_road.png",
    "res://assets/textures/decals/oil_patch.png",
    "res://assets/textures/decals/paan_stain.png",
    "res://assets/textures/decals/puddle_grime.png",
    "res://assets/textures/gali_cobble_dust.png",
    "res://assets/textures/rto_figure8_sign.png",
];
use crate::weather::resource;
use godot::classes::{
    ClassDb, Node3D, PackedScene, RenderingServer, ResourceLoader, Time, node::ProcessMode,
};
use godot::prelude::*;

#[derive(GodotClass)]
#[class(base=Node,init)]
struct RidePrefetch {
    base: Base<Node>,
    paths: Vec<GString>,
    pending: Vec<GString>,
    retained: Vec<Gd<Resource>>,
    cursor: usize,
    start: u64,
    warm: bool,
    prepare: Option<Callable>,
    variant: Option<Callable>,
    materials: Option<Callable>,
    spawn: Vector3,
    preview: Option<Gd<Node>>,
}
fn make(name: &str) -> Gd<Node> {
    ClassDb::singleton().instantiate(name).to()
}
#[godot_api]
impl RidePrefetch {
    #[func]
    fn configure(
        &mut self,
        keys: Array<GString>,
        dir: GString,
        prepare: Callable,
        variant: Callable,
        materials: Callable,
        spawn: Vector3,
    ) {
        self.start = Time::singleton().get_ticks_msec();
        self.paths = PATHS.iter().map(|p| GString::from(*p)).collect();
        for k in keys.iter_shared() {
            self.paths
                .insert(7, GString::from(format!("{dir}{k}.glb").as_str()));
        }
        self.prepare = Some(prepare);
        self.variant = Some(variant);
        self.materials = Some(materials);
        self.spawn = spawn;
    }
    #[func]
    fn drawn(&mut self) {
        if let Some(mut vp) = self.preview.take() {
            if vp.is_instance_valid() {
                vp.queue_free();
            }
        }
        godot_print!(
            "PERF garage drawn_ms={}",
            Time::singleton().get_ticks_msec() - self.start
        );
    }
}
#[godot_api]
impl INode for RidePrefetch {
    fn ready(&mut self) {
        self.base_mut().set_name("RidePrefetch");
    }
    fn process(&mut self, _delta: f64) {
        let mut loader = ResourceLoader::singleton();
        for i in (0..self.pending.len()).rev() {
            let path = self.pending[i].to_variant();
            if loader
                .call("load_threaded_get_status", std::slice::from_ref(&path))
                .to::<i32>()
                == 1
            {
                continue;
            }
            if let Ok(r) = loader
                .call("load_threaded_get", &[path])
                .try_to::<Gd<Resource>>()
            {
                self.retained.push(r);
            }
            self.pending.remove(i);
        }
        let in_ride = self
            .base()
            .get_parent()
            .is_some_and(|n| n.get("_session_active").to::<bool>());
        if self.cursor >= 48 && !self.warm && !in_ride {
            self.warm = true;
            self.prime();
        }
        while self.pending.len() < 8 && self.cursor < self.paths.len() {
            let path = &self.paths[self.cursor];
            self.cursor += 1;
            if !loader.has_cached(path)
                && loader.exists(path)
                && loader
                    .call("load_threaded_request", &[path.to_variant()])
                    .to::<i32>()
                    == 0
            {
                self.pending.push(path.clone());
            }
        }
        if self.pending.is_empty() && self.cursor == self.paths.len() {
            godot_print!(
                "PERF garage prefetch_ms={}",
                Time::singleton().get_ticks_msec() - self.start
            );
            self.base_mut().set_process(false);
        }
    }
}
impl RidePrefetch {
    fn prime(&mut self) {
        let mut vp = make("SubViewport");
        vp.set("own_world_3d", &true.to_variant());
        vp.set("size", &Vector2i::new(64, 64).to_variant());
        vp.set("render_target_update_mode", &1.to_variant());
        self.base_mut().add_child(&vp);
        let mut camera = make("Camera3D");
        let origin = Vector3::new(0., 1.5, 8.);
        camera.set("position", &origin.to_variant());
        vp.add_child(&camera);
        let mut light = make("DirectionalLight3D");
        light.set("shadow_enabled", &true.to_variant());
        vp.add_child(&light);
        let empty = VarArray::new();
        if let Some(prepare) = self.prepare.as_ref() {
            prepare.callv(&empty);
        }
        if let Some(variant) = self.variant.as_ref() {
            for key in ["patna_shopfront_a", "patna_upper_window_a_lod1"] {
                let mut args = VarArray::new();
                args.push(&key.to_variant());
                args.push(&(-1).to_variant());
                args.push(&(-1).to_variant());
                let mut mm = resource(
                    "MultiMesh",
                    &[
                        ("transform_format", 1.to_variant()),
                        ("use_colors", true.to_variant()),
                        ("use_custom_data", true.to_variant()),
                        ("mesh", variant.callv(&args)),
                        ("instance_count", 1.to_variant()),
                    ],
                );
                mm.call(
                    "set_instance_transform",
                    &[0.to_variant(), Transform3D::IDENTITY.to_variant()],
                );
                let mut item = make("MultiMeshInstance3D");
                item.set("multimesh", &mm.to_variant());
                vp.add_child(&item);
            }
        }
        if let Some(materials) = self.materials.as_ref() {
            for (_, mat) in materials.callv(&empty).to::<VarDictionary>().iter_shared() {
                if mat
                    .try_to::<Gd<Resource>>()
                    .is_ok_and(|m| m.is_class("Material"))
                {
                    let mut sample = make("MeshInstance3D");
                    sample.set("mesh", &resource("BoxMesh", &[]).to_variant());
                    sample.set("material_override", &mat);
                    vp.add_child(&sample);
                }
            }
        }
        if let Some(mut street) = ResourceLoader::singleton()
            .load(&self.paths[0])
            .and_then(|r| r.cast::<PackedScene>().instantiate())
            .map(|n| n.cast::<Node3D>())
        {
            street.set_process_mode(ProcessMode::DISABLED);
            vp.add_child(&street);
            street.set_position(origin - self.spawn - Vector3::UP);
        }
        self.preview = Some(vp);
        godot_print!(
            "PERF garage prime_ms={}",
            Time::singleton().get_ticks_msec() - self.start
        );
        RenderingServer::singleton().call(
            "connect",
            &[
                StringName::from("frame_post_draw").to_variant(),
                self.base().callable("drawn").to_variant(),
                4.to_variant(),
            ],
        );
    }
}
