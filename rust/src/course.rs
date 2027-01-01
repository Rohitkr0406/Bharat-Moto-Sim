use godot::classes::PackedScene;
use godot::prelude::*;

#[derive(GodotClass)]
#[class(base=Node,init)]
struct CourseSensors {
    base: Base<Node>,
    coach: Option<Gd<Node>>,
    bike: Option<Gd<Node3D>>,
    peak: f32,
    triggered: bool,
}
fn uphill() -> Vector3 {
    let (s, c) = 11.5_f32.to_radians().sin_cos();
    Vector3::new(0., s, -c).normalized()
}
fn rider(node: &Gd<Node3D>) -> bool {
    node.has_signal("riding_fault") && node.has_method("reset_bike")
}
#[godot_api]
impl CourseSensors {
    fn notify_coach(&mut self, method: &str) {
        if let Some(mut coach) = self.coach.as_ref().filter(|c| c.is_instance_valid()).cloned() {
            let _guard = self.base_mut();
            coach.call(method, &[]);
        }
    }
    #[func]
    fn line(&mut self, body: Gd<Node3D>) {
        if rider(&body) {
            self.notify_coach("notify_rto_line_touch");
        }
    }
    #[func]
    fn plank(&mut self, body: Gd<Node3D>) {
        if rider(&body) {
            self.notify_coach("notify_rto_plank_off");
        }
    }
    #[func]
    fn enter(&mut self, body: Gd<Node3D>) {
        if rider(&body) {
            self.peak = body.get_global_position().dot(uphill());
            self.bike = Some(body);
            self.triggered = false;
        }
    }
    #[func]
    fn leave(&mut self, body: Gd<Node3D>) {
        if self.bike.as_ref() == Some(&body) {
            self.bike = None;
            self.triggered = false;
        }
    }
}
#[godot_api]
impl INode for CourseSensors {
    fn physics_process(&mut self, _delta: f64) {
        if self.triggered {
            return;
        }
        let Some(b) = self.bike.as_ref().filter(|b| b.is_instance_valid()) else {
            return;
        };
        let projection = b.get_global_position().dot(uphill());
        self.peak = self.peak.max(projection);
        if self.peak - projection > 0.32 && b.get("forward_speed_mps").to::<f64>() < -0.25 {
            self.triggered = true;
            self.notify_coach("notify_rto_slope_rollback");
        }
    }
}
pub(crate) fn attach(
    mut parent: Gd<Node3D>,
    origin: Vector3,
    coach: Option<Gd<Node>>,
    rto: bool,
) -> VarDictionary {
    let path = if rto {
        "res://scenes/worlds/RTOCourse.scn"
    } else {
        "res://scenes/worlds/TrainingCourse.scn"
    };
    let mut scene = godot::tools::load::<PackedScene>(path)
        .instantiate()
        .unwrap()
        .cast::<Node3D>();
    let plan = plan_at(&scene, origin);
    if rto && coach.is_some() {
        let mut sensors = CourseSensors::new_alloc();
        sensors.bind_mut().coach = coach;
        parent.add_child(&sensors);
        for mut area in scene
            .get_children()
            .iter_shared()
            .filter(|n| n.is_class("Area3D"))
        {
            let name = area.get_name().to_string();
            let method = if name == "SlopeRollbackTrigger" {
                area.connect("body_exited", &sensors.callable("leave"));
                "enter"
            } else if name.starts_with("RTOLineSensor_") {
                "line"
            } else if name.starts_with("RTOPlankOffSensor_") {
                "plank"
            } else {
                continue;
            };
            area.connect("body_entered", &sensors.callable(method));
        }
    }
    // Keep the original direct children and world-space offsets for terrain queries.
    for mut child in scene.get_children().iter_shared() {
        child.set_owner(Option::<&Gd<Node>>::None);
        scene.remove_child(&child);
        let mut spatial = child.cast::<Node3D>();
        let p = spatial.get_position() + origin;
        spatial.set_position(p);
        parent.add_child(&spatial);
    }
    scene.free();
    plan
}

pub(crate) fn plan_at(scene: &Gd<Node3D>, origin: Vector3) -> VarDictionary {
    let mut plan = scene
        .get_meta("course_plan")
        .to::<VarDictionary>()
        .duplicate_deep();
    let mut spawn = plan.at("spawn").to::<Transform3D>();
    spawn.origin += origin;
    plan.set("spawn", spawn);
    let mut points = scene_array::<Vector3>(plan.at("checkpoints"));
    for i in 0..points.len() {
        let p = points.at(i) + origin;
        points.set(i, p);
    }
    let turns = scene_array::<VarDictionary>(plan.at("turn_zones"));
    for mut row in turns.iter_shared() {
        let pos = row.at("pos").to::<Vector3>() + origin;
        row.set("pos", pos);
    }
    plan.set("checkpoints", &points);
    plan.set("turn_zones", &turns);
    plan
}

// PackedScene metadata can lose its array element tag on export. Keep the
// same strict element checks and ordering, including for empty route lists.
pub(crate) fn scene_array<T>(value: Variant) -> Array<T>
where
    T: godot::meta::Element + FromGodot + ToGodot,
{
    value.to::<godot::builtin::AnyArray>()
        .iter_shared()
        .map(|item| item.to::<T>())
        .collect()
}
