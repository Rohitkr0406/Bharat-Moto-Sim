use godot::builtin::EulerOrder;
use godot::classes::Node3D;
use godot::prelude::*;
use std::f64::consts::TAU;

#[derive(Default)]
struct RideView {
    idle: f64,
    anchor: Option<Vector3>,
    heading: f64,
    frame: i32,
}
fn alpha(rate: f64, dt: f64) -> f64 {
    1. - (-rate * dt).exp()
}
fn lerp(a: f32, b: f64, t: f64) -> f32 {
    (a as f64 + (b - a as f64) * t) as f32
}
fn num(n: &Gd<Node3D>, key: &str) -> f64 {
    n.get(key).to()
}
fn part(rig: &VarDictionary, key: &str) -> Option<Gd<Node3D>> {
    rig.get(key)?.try_to().ok()
}

impl RideView {
    fn drag(&mut self, mut look: Vector2, offset: Vector2, gain: f64, width: f64) -> Vector2 {
        self.idle = 0.;
        look -= offset * (gain as f32) * (TAU as f32) / (width.max(1.) as f32);
        look.y = look.y.clamp((-35_f32).to_radians(), 45_f32.to_radians());
        look
    }

    fn orbit(
        &mut self,
        mut look: Vector2,
        first: bool,
        held: bool,
        center: bool,
        speed: f64,
        dt: f64,
    ) -> Vector2 {
        let limit = if first { 125_f32 } else { 160_f32 }.to_radians();
        look.x = look.x.clamp(-limit, limit);
        self.idle = if held { 0. } else { self.idle + dt };
        if center && self.idle > 2. && speed > 0.8 {
            look *= (-5. * dt).exp() as f32;
        }
        look
    }

    fn cockpit(
        mut camera: Gd<Node3D>,
        bike: Gd<Node3D>,
        look: Vector2,
        shoulder: i32,
        home: Vector3,
        pitch: f64,
        dt: f64,
    ) {
        let lean = num(&bike, "lean_angle_deg").to_radians();
        let steer = num(&bike, "steer_angle_deg").to_radians();
        let fork = num(&bike, "fork_compression");
        let rear = num(&bike, "rear_compression");
        let yaw = if shoulder == 0 {
            (-lean * 0.30 - steer * 0.20).clamp(-0.28, 0.28)
        } else {
            -(shoulder as f64) * 1.18
        };
        let roll = if shoulder == 0 {
            (lean * 0.35).clamp(-0.22, 0.22)
        } else {
            0.
        };
        let rot = camera.get_rotation();
        camera.set_rotation(Vector3::new(
            lerp(
                rot.x,
                pitch - fork * 0.05 + rear * 0.02 + look.y as f64,
                alpha(9., dt),
            ),
            lerp(rot.y, yaw + look.x as f64, alpha(10., dt)),
            lerp(rot.z, roll, alpha(8.5, dt)),
        ));
        let target = home
            + Vector3::new(
                (lean * 0.12).clamp(-0.06, 0.06) as f32,
                (-fork * 0.03) as f32,
                0.,
            );
        let p = camera.get_position().lerp(target, alpha(9., dt) as f32);
        camera.set_position(p);
    }

    fn chase(
        &mut self,
        focus: Vector3,
        axis: Vector3,
        pitch: f64,
        look: Vector2,
        dt: f64,
    ) -> Transform3D {
        let yaw = (axis.x as f64).atan2(axis.z as f64);
        let mut anchor = self.anchor.unwrap_or(focus);
        if self.anchor.is_none() || anchor.distance_to(focus) > 5. {
            anchor = focus;
            self.heading = yaw;
        }
        anchor = anchor.lerp(focus, alpha(22., dt) as f32);
        self.anchor = Some(anchor);
        let diff = (yaw - self.heading) % TAU;
        self.heading += ((2. * diff) % TAU - diff) * alpha(10., dt);
        let basis = Basis::from_euler(
            EulerOrder::YXZ,
            Vector3::new(
                (pitch + look.y as f64) as f32,
                (self.heading + look.x as f64) as f32,
                0.,
            ),
        );
        Transform3D::new(basis, anchor + basis.col_c() * 3.17)
    }

    fn animate(rig: &VarDictionary, bike: Gd<Node3D>, dt: f64) {
        for (id, key, amount, y) in [
            ("_front_fork", "steer_angle_deg", -1_f64.to_radians(), true),
            ("_clutch_lever", "clutch_lever_input", -0.38, true),
            ("_front_brake_lever", "front_brake_input", 0.38, true),
            ("_rear_brake_pedal", "rear_brake_input", -0.24, false),
            ("_throttle_grip", "throttle_input", -0.55, false),
            ("_front_wheel", "front_wheel_spin_rad", -1., false),
            ("_rear_wheel", "rear_wheel_spin_rad", -1., false),
        ] {
            if let Some(mut part) = part(rig, id) {
                let mut rot = part.get_rotation();
                let v = (amount * num(&bike, key)) as f32;
                if y {
                    rot.y = v;
                } else {
                    rot.x = v;
                }
                part.set_rotation(rot);
            }
        }
        let Ok(drive) = bike.get("drivetrain").try_to::<Gd<RefCounted>>() else {
            return;
        };
        if let Some(mut stand) = part(rig, "_side_stand") {
            let mut r = stand.get_rotation();
            r.x = lerp(
                r.x,
                if drive.get("side_stand_down").to::<bool>() {
                    0.45
                } else {
                    -1.25
                },
                alpha(12., dt),
            );
            stand.set_rotation(r);
        }
        if let (Some(mut pivot), Some(mut arm)) = (part(rig, "_kick_pivot"), part(rig, "_kick_arm"))
        {
            let mut p = pivot.get_rotation();
            p.y = lerp(
                p.y,
                if drive.get("kick_lever_unfolded").to::<bool>() {
                    0.65
                } else {
                    0.
                },
                alpha(12., dt),
            );
            pivot.set_rotation(p);
            let mut a = arm.get_rotation();
            a.x = (num(&bike, "kick_sweep_progress") * 1.45) as f32;
            arm.set_rotation(a);
        }
    }

    fn mirrors(&mut self, rig: &VarDictionary, bike: Transform3D, enabled: bool, stride: i32) {
        let stride = stride.max(2);
        let stride = stride + (stride % 2);
        self.frame = (self.frame + 1) % stride;
        for (viewport, cam, slot) in [
            ("_left_mirror_vp", "_left_mirror_cam", 0),
            ("_right_mirror_vp", "_right_mirror_cam", stride / 2),
        ] {
            if let (Some(mut vp), Some(mut camera)) = (
                rig.get(viewport).and_then(|v| v.try_to::<Gd<Node>>().ok()),
                part(rig, cam),
            ) {
                let update = enabled && self.frame == slot;
                if update {
                    let pos = camera.get_meta("local_pos").to::<Vector3>();
                    let rot = camera.get_meta("local_rot").to::<Vector3>();
                    camera.set_global_transform(
                        bike * Transform3D::new(Basis::from_euler(EulerOrder::YXZ, rot), pos),
                    );
                }
                // SubViewport UPDATE_DISABLED = 0, UPDATE_ONCE = 1.
                vp.set("render_target_update_mode", &i32::from(update).to_variant());
            }
        }
    }
}
use crate::weather::resource;
use godot::classes::{ClassDb, Resource};
use std::cell::Cell;
use std::collections::HashMap;
thread_local! {
 static LOOK_GAIN:Cell<f64>=const{Cell::new(1.)};
 static RECENTER:Cell<bool>=const{Cell::new(true)};
}
const HOME: Vector3 = Vector3::new(0., 1.23, -0.02);
#[derive(GodotClass)]
#[class(base=Node,init)]
struct CockpitAnimator {
    base: Base<Node>,
    #[var]
    bike_body: Option<Gd<Node3D>>,
    #[var]
    bike_model_root: Option<Gd<Node3D>>,
    #[var]
    first_person_cam: Option<Gd<Node3D>>,
    #[var]
    chase_cam: Option<Gd<Node3D>>,
    #[var]
    #[init(val = true)]
    use_first_person: bool,
    #[var]
    shoulder_check_dir: i32,
    #[var]
    #[init(val = true)]
    mirrors_enabled: bool,
    #[var]
    #[init(val = 6)]
    mirror_update_stride: i32,
    #[var]
    look: Vector2,
    #[var]
    looking: bool,
    rider: Option<Gd<Node3D>>,
    parts: VarDictionary,
    leds: HashMap<&'static str, Gd<Resource>>,
    view: RideView,
}
fn camera(fov: f64, near: f64, far: f64) -> Gd<Node3D> {
    let mut c = ClassDb::singleton()
        .instantiate("Camera3D")
        .to::<Gd<Node3D>>();
    for (k, v) in [("fov", fov), ("near", near), ("far", far)] {
        c.set(k, &v.to_variant());
    }
    c
}
fn mesh(root: &Gd<Node3D>, name: &str) -> Option<Gd<Node>> {
    let found = root.find_child_ex(name).owned(false).done()?;
    if found.is_class("MeshInstance3D") {
        return Some(found);
    }
    found
        .get_children()
        .iter_shared()
        .find(|c| c.is_class("MeshInstance3D"))
}
fn rgb(r: f32, g: f32, b: f32) -> Color {
    Color::from_rgb(r, g, b)
}
impl CockpitAnimator {
    fn bind(&mut self, root: &Gd<Node3D>) {
        for (key, name) in [
            ("_front_fork", "FrontFork"),
            ("_clutch_lever", "ClutchLever"),
            ("_front_brake_lever", "FrontBrakeLever"),
            ("_throttle_grip", "ThrottleGrip"),
            ("_front_wheel", "FrontWheel"),
            ("_rear_wheel", "RearWheel"),
            ("_side_stand", "SideStand"),
            ("_kick_pivot", "KickStarterPivot"),
            ("_kick_arm", "KickStarterArm"),
            ("_rear_brake_pedal", "RearBrakePedal"),
        ] {
            if let Some(n) = root.find_child_ex(name).owned(false).done() {
                self.parts.set(key, &n);
            }
        }
        for id in [
            "NeutralLED",
            "LeftTurnLED",
            "RightTurnLED",
            "HighBeamLED",
            "SideStandLED",
            "HeadlightGlow",
            "LeftBlinkerGlow",
            "RightBlinkerGlow",
            "TailBrakeGlow",
        ] {
            let Some(mut n) = mesh(root, id) else {
                continue;
            };
            let mut mat = match n
                .call("get_active_material", &[0.to_variant()])
                .try_to::<Gd<Resource>>()
            {
                Ok(mut src) if src.is_class("StandardMaterial3D") => {
                    src.call("duplicate", &[]).to::<Gd<Resource>>()
                }
                _ => resource("StandardMaterial3D", &[("roughness", 0.2.to_variant())]),
            };
            mat.set("emission_energy_multiplier", &0.0.to_variant());
            n.set("material_override", &mat.to_variant());
            let sibling = match id {
                "LeftBlinkerGlow" => "RearBlinker_L",
                "RightBlinkerGlow" => "RearBlinker_R",
                _ => "",
            };
            if !sibling.is_empty() {
                if let Some(mut rear) = mesh(root, sibling) {
                    rear.set("material_override", &mat.to_variant());
                }
            }
            self.leds.insert(id, mat);
        }
    }
    fn mirrors(&mut self, root: &Gd<Node3D>) {
        let (Some(left), Some(right)) = (
            mesh(root, "LeftMirrorGlass"),
            mesh(root, "RightMirrorGlass"),
        ) else {
            return;
        };
        for (mut glass, name, key, cam_key, side) in [
            (
                left,
                "LeftMirrorVP",
                "_left_mirror_vp",
                "_left_mirror_cam",
                -1.,
            ),
            (
                right,
                "RightMirrorVP",
                "_right_mirror_vp",
                "_right_mirror_cam",
                1.,
            ),
        ] {
            let mut vp = ClassDb::singleton()
                .instantiate("SubViewport")
                .to::<Gd<Node>>();
            vp.set_name(name);
            vp.set("size", &Vector2i::new(128, 96).to_variant());
            for key in [
                "render_target_update_mode",
                "msaa_3d",
                "positional_shadow_atlas_size",
            ] {
                vp.set(key, &0.to_variant());
            }
            let mut cam = camera(62., 0.25, 36.);
            cam.set("cull_mask", &1.to_variant());
            cam.set("current", &true.to_variant());
            cam.set_meta(
                "local_pos",
                &Vector3::new(side * 0.33, 1.07, -0.36).to_variant(),
            );
            cam.set_meta(
                "local_rot",
                &Vector3::new(0., std::f32::consts::PI + side * 0.1, 0.).to_variant(),
            );
            vp.add_child(&cam);
            self.base_mut().add_child(&vp);
            let mat = resource(
                "StandardMaterial3D",
                &[
                    ("shading_mode", 0.to_variant()),
                    ("disable_fog", true.to_variant()),
                    ("albedo_texture", vp.call("get_texture", &[])),
                    ("uv1_scale", Vector3::new(-1., 1., 1.).to_variant()),
                    ("uv1_offset", Vector3::RIGHT.to_variant()),
                ],
            );
            glass.set("material_override", &mat.to_variant());
            self.parts.set(key, &vp);
            self.parts.set(cam_key, &cam);
        }
    }
    fn lights(&mut self, bike: &Gd<Node3D>) {
        let Ok(drive) = bike.get("drivetrain").try_to::<Gd<RefCounted>>() else {
            return;
        };
        let on = drive.get("ignition_on").to::<bool>();
        let high = on && bike.get("headlight_high_beam").to::<bool>();
        let braking = num(bike, "front_brake_input") > 0.05 || num(bike, "rear_brake_input") > 0.05;
        let blink = bike.get("indicator_blink_state").to::<bool>();
        let mut led = |key: &str, lit: bool, color: Color, off: Color, energy: f64| {
            if let Some(m) = self.leds.get_mut(key) {
                m.set(
                    "albedo_color",
                    &(if lit { color } else { off }).to_variant(),
                );
                m.set("emission_enabled", &lit.to_variant());
                m.set("emission", &color.to_variant());
                m.set(
                    "emission_energy_multiplier",
                    &(if lit { energy } else { 0. }).to_variant(),
                );
            }
        };
        led(
            "NeutralLED",
            on && drive.get("current_gear").to::<i32>() == 0,
            rgb(0.10, 1., 0.25),
            rgb(0.04, 0.14, 0.06),
            2.8,
        );
        for (key, dash, lamp) in [
            ("left_indicator_on", "LeftTurnLED", "LeftBlinkerGlow"),
            ("right_indicator_on", "RightTurnLED", "RightBlinkerGlow"),
        ] {
            let lit = blink && bike.get(key).to::<bool>();
            led(dash, lit, rgb(1., 0.60, 0.05), rgb(0.22, 0.12, 0.02), 2.8);
            led(lamp, lit, rgb(1., 0.55, 0.05), rgb(0.25, 0.13, 0.02), 3.2);
        }
        led(
            "HighBeamLED",
            high,
            rgb(0.15, 0.52, 1.),
            rgb(0.04, 0.10, 0.22),
            2.8,
        );
        led(
            "HeadlightGlow",
            on,
            if high {
                rgb(1., 0.97, 0.88)
            } else {
                rgb(1., 0.95, 0.82)
            },
            rgb(0.32, 0.32, 0.30),
            if high { 4.2 } else { 2. },
        );
        led(
            "SideStandLED",
            on && drive.get("side_stand_down").to::<bool>(),
            rgb(1., 0.16, 0.08),
            rgb(0.20, 0.04, 0.03),
            2.8,
        );
        led(
            "TailBrakeGlow",
            braking || on,
            if braking {
                rgb(1., 0.1, 0.06)
            } else {
                rgb(0.80, 0.05, 0.05)
            },
            rgb(0.28, 0.03, 0.03),
            if braking { 4.8 } else { 1.1 },
        );
    }
}
#[godot_api]
impl INode for CockpitAnimator {
    fn ready(&mut self) {
        let Some(mut bike) = self.bike_body.clone() else {
            return;
        };
        if let Some(model) = self.bike_model_root.clone() {
            self.bind(&model);
        }
        let mut rider = bike
            .get_node_or_null("RiderModel")
            .unwrap_or_else(|| {
                let mut rider = ClassDb::singleton()
                    .instantiate("RiderModel")
                    .to::<Gd<Node>>();
                rider.set_name("RiderModel");
                bike.call_deferred("add_child", &[rider.to_variant()]);
                rider
            })
            .cast::<Node3D>();
        if let Some(model) = self.bike_model_root.as_ref() {
            rider.call("bind_bike_model", &[model.to_variant()]);
        }
        rider.set_visible(!self.use_first_person);
        self.rider = Some(rider);
        if self.first_person_cam.is_none() {
            let mut c = camera(78., 0.15, 420.);
            c.set_name("FirstPersonCam");
            c.set_position(HOME);
            c.set_rotation(Vector3::new(-0.26, 0., 0.));
            bike.call_deferred("add_child", &[c.to_variant()]);
            self.first_person_cam = Some(c);
        }
        if self.chase_cam.is_none() {
            if let Some(mut parent) = bike.get_parent() {
                let mut c = camera(66., 0.22, 480.);
                c.set_name("ChaseCam");
                c.set_position(Vector3::new(0., 1.85, 3.10));
                c.set_rotation(Vector3::new(-0.22, 0., 0.));
                parent.call_deferred("add_child", &[c.to_variant()]);
                self.chase_cam = Some(c);
            }
        }
        self.base_mut().call_deferred("apply_camera_mode", &[]);
        if let Some(model) = self.bike_model_root.clone() {
            self.mirrors(&model);
        }
    }
    fn exit_tree(&mut self) {
        if let Some(cam) = self.chase_cam.as_mut() {
            if cam.is_instance_valid() {
                cam.queue_free();
            }
        }
    }
    fn process(&mut self, dt: f64) {
        self.tick(dt);
    }
}
#[godot_api]
impl CockpitAnimator {
    #[func]
    fn auto_center_enabled() -> bool {
        RECENTER.get()
    }
    #[func]
    fn change_auto_center(on: bool) {
        RECENTER.set(on);
    }
    #[func]
    fn sensitivity() -> f64 {
        LOOK_GAIN.get()
    }
    #[func]
    fn change_sensitivity(value: f64) {
        LOOK_GAIN.set(value);
    }
    #[func]
    fn toggle_camera(&mut self) {
        self.use_first_person = !self.use_first_person;
        self.apply_camera_mode();
    }
    #[func]
    fn apply_camera_mode(&mut self) {
        if let Some(c) = self.first_person_cam.as_mut() {
            c.set("current", &self.use_first_person.to_variant());
        }
        if let Some(c) = self.chase_cam.as_mut() {
            c.set("current", &(!self.use_first_person).to_variant());
        }
        if let Some(r) = self.rider.as_mut() {
            r.set_visible(!self.use_first_person);
        }
    }
    #[func]
    fn drag_view(&mut self, offset: Vector2) {
        let Some(viewport) = self.base().get_viewport() else {
            return;
        };
        let width = viewport.get_visible_rect().size.x;
        self.look = self
            .view
            .drag(self.look, offset, LOOK_GAIN.get(), width as f64);
    }
    #[func]
    fn _update_cameras(&mut self, dt: f64) {
        let Some(mut bike) = self.bike_body.clone() else {
            return;
        };
        self.look = self.view.orbit(
            self.look,
            self.use_first_person,
            self.looking,
            RECENTER.get(),
            bike.get("linear_velocity").to::<Vector3>().length() as f64,
            dt,
        );
        if let Some(r) = self.rider.as_mut() {
            r.set("gaze", &self.look.to_variant());
        }
        if let Some(fp) = self.first_person_cam.clone() {
            RideView::cockpit(
                fp,
                bike.clone(),
                self.look,
                self.shoulder_check_dir,
                HOME,
                -0.26,
                dt,
            );
        }
        if let Some(cam) = self.chase_cam.as_mut().filter(|c| c.is_inside_tree()) {
            let focus = bike.get_global_position() + Vector3::UP * 1.22;
            let mut pose = self.view.chase(
                focus,
                bike.get_global_transform().basis.col_c(),
                -0.22,
                self.look,
                dt,
            );
            let mut ray = ClassDb::singleton()
                .instantiate("PhysicsRayQueryParameters3D")
                .to::<Gd<RefCounted>>();
            ray.set("from", &focus.to_variant());
            ray.set("to", &pose.origin.to_variant());
            ray.set("collision_mask", &5.to_variant());
            let mut exclude = Array::<Rid>::new();
            exclude.push(bike.call("get_rid", &[]).to::<Rid>());
            ray.set("exclude", &exclude.to_variant());
            ray.set("hit_from_inside", &true.to_variant());
            let world = bike.call("get_world_3d", &[]).to::<Gd<Resource>>();
            let mut space = world.get("direct_space_state").to::<Gd<Object>>();
            let hit = space
                .call("intersect_ray", &[ray.to_variant()])
                .to::<VarDictionary>();
            if let Some(point) = hit.get("position") {
                pose.origin =
                    focus.move_toward(pose.origin, (focus.distance_to(point.to()) - 0.45).max(0.));
            }
            cam.set_global_transform(pose);
        }
    }
    #[func]
    fn tick(&mut self, dt: f64) {
        if dt <= 0. {
            return;
        }
        let Some(bike) = self.bike_body.as_ref().filter(|b| b.is_instance_valid()).cloned() else {
            return;
        };
        RideView::animate(&self.parts, bike.clone(), dt);
        self.lights(&bike);
        if let Some(r) = self.rider.as_mut() {
            r.set_visible(!self.use_first_person);
            r.call(
                "set_shoulder_check_dir",
                &[self.shoulder_check_dir.to_variant()],
            );
            r.call("update_pose", &[dt.to_variant(), bike.to_variant()]);
        }
        self._update_cameras(dt);
        self.view.mirrors(
            &self.parts,
            bike.get_global_transform(),
            self.mirrors_enabled && self.use_first_person,
            self.mirror_update_stride,
        );
    }
}
