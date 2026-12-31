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
        actors: VarArray,
    ) -> VarDictionary {
        crate::patna::assemble(
            parent, origin, model, bike, traffic, free, hint, density, dusk, actors,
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
        actors: VarArray,
    ) -> VarDictionary {
        crate::city::build(
            parent, origin, model, bike, traffic, lessons, solo, density, dusk, actors, false,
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
        actors: VarArray,
    ) -> VarDictionary {
        crate::city::build(
            parent, origin, model, bike, traffic, None, solo, 1., false, actors, true,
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
        actors: VarArray,
    ) -> VarDictionary {
        crate::river::assemble(
            parent, origin, model, bike, traffic, free, density, dusk, actors,
        )
    }

    #[func]
    fn assemble(
        mut builder: Gd<Node>,
        name: GString,
        requested: GString,
        origins: PackedVector3Array,
        hint: Vector3,
        parts: Array<Callable>,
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
        builder.call("_add_environment", &[root.to_variant(), name.to_variant()]);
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
            let origin = if free { origins[index] } else { Vector3::ZERO };
            let mut args = VarArray::new();
            for v in [root.to_variant(), origin.to_variant(), model.to_variant()] {
                args.push(&v);
            }
            if index < 2 {
                args.push(&lessons);
            } else {
                args.push(&bike);
                args.push(&traffic);
                if index == 2 {
                    args.push(&lessons);
                    args.push(&(!free).to_variant());
                } else {
                    args.push(&free.to_variant());
                    if index == 3 {
                        args.push(&hint.to_variant());
                    }
                }
            }
            let result = parts.at(index).callv(&args).to::<VarDictionary>();
            if index == 1 {
                builder.call(
                    "_add_rto_signboard",
                    &[
                        root.to_variant(),
                        (origin + Vector3::new(-5.2, 0., -7.5)).to_variant(),
                    ],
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
            builder.call("_connect_free_roam_zones", &[root.to_variant()]);
        }
        for (i, p) in checkpoints.iter_shared().enumerate() {
            builder.call(
                "_add_checkpoint_marker",
                &[
                    root.to_variant(),
                    p.to_variant(),
                    ((i + 1) as i64).to_variant(),
                ],
            );
        }
        builder.call("_apply_world_textures", &[root.to_variant()]);
        builder.call(
            "_apply_mobile_optimizations",
            &[root.to_variant(), name.to_variant()],
        );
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
