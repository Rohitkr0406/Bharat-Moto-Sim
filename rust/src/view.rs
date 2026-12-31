use godot::builtin::EulerOrder;
use godot::classes::Node3D;
use godot::prelude::*;
use std::f64::consts::TAU;

#[derive(GodotClass)]
#[class(base=RefCounted,init)]
struct RideView {
    base: Base<RefCounted>,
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
fn part(rig: &Gd<Node>, key: &str) -> Option<Gd<Node3D>> {
    rig.get(key).try_to().ok()
}

#[godot_api]
impl RideView {
    #[func]
    fn drag(&mut self, mut look: Vector2, offset: Vector2, gain: f64, width: f64) -> Vector2 {
        self.idle = 0.;
        look -= offset * (gain as f32) * (TAU as f32) / (width.max(1.) as f32);
        look.y = look.y.clamp((-35_f32).to_radians(), 45_f32.to_radians());
        look
    }

    #[func]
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

    #[func]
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

    #[func]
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

    #[func]
    fn animate(rig: Gd<Node>, bike: Gd<Node3D>, dt: f64) {
        for (id, key, amount, y) in [
            ("_front_fork", "steer_angle_deg", -1_f64.to_radians(), true),
            ("_clutch_lever", "clutch_lever_input", -0.38, true),
            ("_front_brake_lever", "front_brake_input", 0.38, true),
            ("_rear_brake_pedal", "rear_brake_input", -0.24, false),
            ("_throttle_grip", "throttle_input", -0.55, false),
            ("_front_wheel", "front_wheel_spin_rad", -1., false),
            ("_rear_wheel", "rear_wheel_spin_rad", -1., false),
        ] {
            if let Some(mut part) = part(&rig, id) {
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
        if let Some(mut stand) = part(&rig, "_side_stand") {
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
        if let (Some(mut pivot), Some(mut arm)) =
            (part(&rig, "_kick_pivot"), part(&rig, "_kick_arm"))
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

    #[func]
    fn mirrors(&mut self, rig: Gd<Node>, bike: Transform3D, enabled: bool, stride: i32) {
        let stride = stride.max(2);
        let stride = stride + (stride % 2);
        self.frame = (self.frame + 1) % stride;
        for (viewport, cam, slot) in [
            ("_left_mirror_vp", "_left_mirror_cam", 0),
            ("_right_mirror_vp", "_right_mirror_cam", stride / 2),
        ] {
            if let (Ok(mut vp), Some(mut camera)) =
                (rig.get(viewport).try_to::<Gd<Node>>(), part(&rig, cam))
            {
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
