use godot::classes::{INode3D, Node3D, PackedScene, ResourceLoader};
use godot::prelude::*;
use std::f64::consts::PI;
type Part = Gd<Node3D>;

#[derive(GodotClass)]
#[class(base=Node3D,init)]
struct RiderModel {
    base: Base<Node3D>,
    #[var]
    gaze: Vector2,
    grips: [Option<Part>; 2],
    shoulder: i32,
    lean: f64,
    crouch: f64,
    head: f64,
    pose: Option<Rig>,
}
struct Rig {
    pelvis: Part,
    torso: Part,
    head: Part,
    sides: [Side; 2],
}
struct Side {
    arm: Segment,
    forearm: Segment,
    glove: Part,
    thigh: Segment,
    shin: Segment,
    boot: Part,
    down: f64,
}
struct Segment {
    pivot: Part,
    mesh: Part,
}
fn part(root: &Part, name: &str) -> Part {
    root.get_node_as::<Node3D>(name)
}
impl Segment {
    fn new(pivot: Part) -> Self {
        Self {
            mesh: part(&pivot, "Mesh"),
            pivot,
        }
    }
    fn place(&mut self, a: Vector3, b: Vector3) {
        let d = b - a;
        let len = d.length();
        if len < 0.005 {
            return;
        }
        let y = d / len;
        let reference = if y.dot(Vector3::FORWARD).abs() < 0.92 {
            Vector3::FORWARD
        } else {
            Vector3::RIGHT
        };
        let x = reference.cross(y).normalized();
        let z = x.cross(y).normalized();
        self.pivot
            .set_transform(Transform3D::new(Basis::from_cols(x, y, z), a));
        self.mesh.set_scale(Vector3::new(1., len, 1.));
        self.mesh.set_position(Vector3::UP * (len * 0.5));
    }
}
impl Side {
    fn new(root: &Part, id: &str, down: f64) -> Self {
        let get = |bone: &str| part(root, &format!("{id}_{bone}"));
        Self {
            arm: Segment::new(get("upper_arm")),
            forearm: Segment::new(get("forearm")),
            glove: get("glove"),
            thigh: Segment::new(get("thigh")),
            shin: Segment::new(get("shin")),
            boot: get("boot"),
            down,
        }
    }
}
fn joint(a: Vector3, b: Vector3, l1: f64, l2: f64, pole: Vector3) -> Vector3 {
    let delta = b - a;
    let d = (delta.length() as f64).clamp((l1 - l2).abs() + 0.02, l1 + l2 - 0.008);
    let fwd = if delta.length_squared() > 1e-6 {
        delta.normalized()
    } else {
        Vector3::DOWN
    };
    let along = ((l1 * l1 + d * d - l2 * l2) / (2. * l1 * d)).clamp(-1., 1.) * l1;
    let perp = (l1 * l1 - along * along).max(0.).sqrt();
    let mut bend = pole - fwd * pole.dot(fwd);
    if bend.length_squared() < 1e-6 {
        bend = Vector3::RIGHT.cross(fwd);
    }
    a + fwd * (along as f32) + bend.try_normalized().unwrap_or(Vector3::ZERO) * (perp as f32)
}
#[godot_api]
impl INode3D for RiderModel {
    fn ready(&mut self) {
        let Some(root) = ResourceLoader::singleton()
            .load("res://scenes/RiderRig.tscn")
            .and_then(|r| r.cast::<PackedScene>().instantiate())
            .map(|n| n.cast::<Node3D>())
        else {
            godot_error!("Missing RiderRig.tscn");
            return;
        };
        self.base_mut().add_child(&root);
        self.pose = Some(Rig {
            pelvis: part(&root, "Pelvis"),
            torso: part(&root, "Pelvis/TorsoPivot"),
            head: part(&root, "Pelvis/TorsoPivot/HeadPivot"),
            sides: [Side::new(&root, "l", 1.), Side::new(&root, "r", 0.)],
        });
    }
}
#[godot_api]
impl RiderModel {
    #[func]
    fn bind_bike_model(&mut self, model: Part) {
        self.grips = ["GripLeft", "ThrottleGrip"].map(|name| {
            model
                .find_child_ex(name)
                .owned(false)
                .done()
                .and_then(|n| n.try_cast::<Node3D>().ok())
        });
    }
    #[func]
    fn set_shoulder_check_dir(&mut self, value: i32) {
        self.shoulder = value.clamp(-1, 1);
    }
    #[func]
    fn update_pose(&mut self, delta: f64, bike: Part) {
        let Some(rig) = &mut self.pose else { return };
        let dt = delta.max(0.001);
        let blend = 1. - (-10. * dt).exp();
        let num = |id: &str| bike.get(id).to::<f64>();
        let lean = num("lean_angle_deg").to_radians();
        let steer = num("steer_angle_deg").to_radians();
        let walking = bike.get("walking_backward").to::<bool>();
        let speed = num("speed_kmh");
        let kick = num("kick_sweep_progress");
        let phase = num("walk_step_phase");
        let target = if walking {
            0.
        } else {
            (lean * 0.22).clamp(-0.18, 0.18)
        };
        self.lean += (target - self.lean) * blend;
        let tuck = if walking {
            -0.10
        } else {
            ((speed - 25.) / 70.).clamp(0., 1.) * 0.14
        };
        self.crouch += (tuck - self.crouch) * blend;
        let bob = if walking {
            0.018 * phase.sin().abs()
        } else {
            0.
        };
        let hip = Vector3::new(
            (self.lean * 0.18) as f32,
            (0.85 + bob - self.crouch * 0.12) as f32,
            if walking { 0.27 } else { 0.24 },
        );
        rig.pelvis.set_position(hip);
        let turn = (self.head + self.gaze.x as f64).clamp(-1.396, 1.396);
        let twist = if self.gaze.x.abs() > 1.396 {
            (self.gaze.x as f64 - turn).clamp(-0.32, 0.32)
        } else {
            0.
        };
        rig.torso.set_rotation(Vector3::new(
            (-0.34 - self.crouch) as f32,
            twist as f32,
            -self.lean as f32,
        ));
        let yaw = if self.shoulder == 0 {
            (-lean * 0.32 - steer * 0.22).clamp(-0.34, 0.34)
        } else {
            -(self.shoulder as f64) * 1.10
        };
        self.head += (yaw - self.head) * blend;
        rig.head.set_rotation(Vector3::new(
            (0.28 + self.crouch * 0.85) as f32 + self.gaze.y,
            turn as f32,
            (self.lean * 0.55) as f32,
        ));
        let torso = rig.pelvis.get_transform() * rig.torso.get_transform();
        let stopped = speed < 2.2 || bike.get("foot_down_active").to::<bool>();
        for (i, side) in rig.sides.iter_mut().enumerate() {
            let sign = if i == 0 { -1. } else { 1. };
            let shoulder = torso * Vector3::new(sign * 0.195, 0.43, -0.01);
            let grip = self.grips[i]
                .as_ref()
                .filter(|g| g.is_instance_valid() && g.is_inside_tree())
                .map(|g| bike.to_local(g.get_global_position()))
                .unwrap_or_else(|| {
                    Vector3::new(0., 0., -0.44)
                        + Basis::from_axis_angle(Vector3::UP, -steer as f32)
                            * Vector3::new(sign * 0.31, 0.96, 0.09)
                })
                + Vector3::new(0., 0.025, 0.02);
            let elbow = joint(
                shoulder,
                grip,
                0.29,
                0.28,
                Vector3::new(sign * 0.75, -0.55, 0.35),
            );
            side.arm.place(shoulder, elbow);
            side.forearm.place(elbow, grip);
            side.glove.set_position(grip);
            let pelvis = hip + Vector3::new(sign * 0.125, -0.01, 0.);
            let down = walking || (stopped && (i == 0 || num("tip_over_risk") > 0.25));
            side.down += ((if down { 1. } else { 0. }) - side.down) * (1. - (-8. * dt).exp());
            let mut foot = Vector3::new(sign * 0.22, 0.31, 0.06)
                .lerp(Vector3::new(sign * 0.30, 0.01, 0.14), side.down as f32);
            let mut pitch = 0.;
            if walking {
                let step = (phase + i as f64 * PI).sin() as f32;
                foot += Vector3::new(sign * 0.02, step.max(0.) * 0.085, step * 0.18);
                pitch = -step * 0.25;
            } else if i == 1 && kick > 0.02 {
                foot = Vector3::new(
                    0.28,
                    (0.56 - 0.4 * kick) as f32,
                    (0.18 + 0.04 * kick) as f32,
                );
                pitch = (-0.35 * kick) as f32;
            }
            let knee = joint(
                pelvis,
                foot + Vector3::UP * 0.07,
                0.42,
                0.41,
                Vector3::new(sign * 0.32, 0.15, -0.95),
            );
            side.thigh.place(pelvis, knee);
            side.shin.place(knee, foot + Vector3::UP * 0.06);
            side.boot.set_position(foot);
            side.boot.set_rotation(Vector3::new(
                pitch,
                if side.down > 0.3 { -sign * 0.08 } else { 0. },
                0.,
            ));
        }
    }
}
