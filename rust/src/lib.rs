use godot::prelude::*;

struct Bharat;

#[gdextension]
unsafe impl ExtensionLibrary for Bharat {
    fn on_stage_deinit(stage: InitStage) {
        if stage == InitStage::Scene {
            // Release GPU resources while RenderingServer still exists.
            let mut engine = godot::classes::Engine::singleton();
            for key in ["_bharat_mesh_cache", "_bharat_building_kit", "_bharat_curriculum", "_bharat_patna", "_bharat_marine"] {
                if engine.has_meta(key) { engine.remove_meta(key); }
            }
        }
    }
}

#[derive(GodotClass)]
#[class(base=Node, init)]
struct MotoNative {
    base: Base<Node>,
}

#[godot_api]
impl INode for MotoNative {
    fn ready(&mut self) {
        godot_print!("Bharat Rust ready on {}", std::env::consts::ARCH);
    }
}
mod gameplay;
mod lanes;

mod dynamics;

mod chassis;
mod bike;
mod powertrain;
mod rules;
mod traffic;
mod population;
mod hazard;
mod life;
mod registry;
mod vehicle;
mod metrics;
mod sound;
mod session;
mod view;
mod hud;
mod cockpit;
mod career;
mod world;
mod weather;
mod storage;
mod garage;
mod prefetch;
mod meshes;
mod map;
mod rider;
mod tracker;
mod input;
mod chunks;
mod kit;
mod river;
mod patna;
mod course;
mod city;

mod main_game;
