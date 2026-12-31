use godot::prelude::*;

struct Bharat;

#[gdextension]
unsafe impl ExtensionLibrary for Bharat {}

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
mod powertrain;
mod rules;
mod traffic;
mod population;
mod sound;
mod session;
mod view;
mod hud;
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
mod course;
mod city;
