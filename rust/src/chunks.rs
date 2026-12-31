use crate::gameplay::RideMath;
use godot::{
    classes::{
        ClassDb, Engine, FileAccess, Time,
        file_access::{CompressionMode, ModeFlags},
    },
    prelude::*,
};
use std::collections::HashMap;

const SIDE: f32 = PatnaStream::SIDE_METRES as f32;
const RADIUS: f32 = 245.;
const EVICT: f32 = 280.;
const UPLOAD_US: u64 = 1000;
const MAX_BOXES: usize = 12;
fn center(k: Vector2i) -> Vector2 {
    Vector2::new(k.x as f32 + 0.5, k.y as f32 + 0.5) * SIDE
}
fn origin(k: Vector2i) -> Vector3 {
    let p = center(k);
    Vector3::new(p.x, 0., p.y)
}
fn make(kind: &str) -> Gd<Node3D> {
    ClassDb::singleton().instantiate(kind).to()
}
fn pool() -> Gd<Object> {
    Engine::singleton()
        .get_singleton("WorkerThreadPool")
        .unwrap()
}
fn cell(key: Vector2i) -> Gd<Node3D> {
    let mut branch = Node3D::new_alloc();
    branch.set_name(&format!("Patna_{}_{}", key.x, key.y));
    branch
}
fn body(branch: &mut Gd<Node3D>) -> Gd<Node3D> {
    let mut b = make("StaticBody3D");
    b.set_name("PatnaModBuildingColliders");
    b.add_to_group("world_obstacle");
    branch.add_child(&b);
    b
}
fn boxes(branch: &mut Gd<Node3D>, b: &mut Gd<Node3D>, data: &VarArray, first: usize, end: usize) {
    for i in first..end {
        let row = data.at(i).to::<VarArray>();
        let size = row.at(1).to::<Vector3>();
        let mut col = make("CollisionShape3D");
        let mut shape = ClassDb::singleton()
            .instantiate("BoxShape3D")
            .to::<Gd<Resource>>();
        shape.set("size", &size.to_variant());
        col.set("shape", &shape.to_variant());
        col.set_position(row.at(0).to());
        col.set_rotation(Vector3::new(0., row.at(2).to(), 0.));
        b.add_child(&col);
        if size.y > 5. && size.z > 2. {
            let mut occ = make("OccluderInstance3D");
            let mut volume = ClassDb::singleton()
                .instantiate("BoxOccluder3D")
                .to::<Gd<Resource>>();
            volume.set(
                "size",
                &Vector3::new(size.x * 0.96, size.y - 0.55, 1.4).to_variant(),
            );
            occ.set("occluder", &volume.to_variant());
            let mut t = col.get_transform();
            t.origin.y -= 0.225;
            t.origin -= t.basis.col_c() * (2.85 - size.z * 0.5);
            occ.set_transform(t);
            branch.add_child(&occ);
        }
    }
}
fn prepare(record: &VarDictionary, key: Vector2i) -> VarDictionary {
    RideMath::build_cell(
        record.at("modules").to(),
        record.at("props").to(),
        origin(key),
    )
}
// The worker only owns CPU data. Never hold a borrow of the streaming node on
// this thread, especially while the main thread waits during teardown.
#[derive(GodotClass)]
#[class(base=RefCounted,init)]
struct CellJob {
    base: Base<RefCounted>,
    key: Vector2i,
    record: VarDictionary,
    result: VarDictionary,
}
#[godot_api]
impl CellJob {
    #[func]
    fn run(&mut self) {
        self.result = prepare(&self.record, self.key);
    }
}

#[derive(GodotClass)]
#[class(base=Node3D,init)]
struct PatnaStream {
    base: Base<Node3D>,
    #[var]
    records: VarDictionary,
    #[var]
    active: VarDictionary,
    #[var]
    #[init(val=-1)]
    task: i64,
    #[var]
    queue: Array<Vector2i>,
    #[var]
    attaching: Option<Gd<Node3D>>,
    #[var]
    prepared: VarDictionary,
    #[var]
    peak_attach_us: i64,
    #[var]
    peak_groups: i32,
    bike: Option<Gd<Node3D>>,
    last: Vector2,
    pending: Vector2i,
    job: Option<Gd<CellJob>>,
    groups: VarArray,
    cursor: usize,
    pending_body: Option<Gd<Node3D>>,
    variants: HashMap<String, Vec<(usize, Variant)>>,
}

#[godot_api]
impl PatnaStream {
    #[constant]
    const SIDE_METRES: i32 = 64;
    #[constant]
    const MAX_GROUPS: i32 = 8;
    #[constant]
    const EVICT: i32 = 280;
    #[func]
    fn center(&self, key: Vector2i) -> Vector2 {
        center(key)
    }
    #[func]
    fn _build(&mut self, key: Vector2i) {
        self.prepared = prepare(&self.records.at(key).to(), key);
    }
    #[func]
    fn open_cells(
        &mut self,
        free: bool,
        target: Option<Gd<Node3D>>,
        street_only: bool,
        focus: Vector2,
        variant: Callable,
    ) {
        self.bike = target;
        let path = format!("res://assets/patna_{}.bin", free as i32);
        let Some(mut file) = FileAccess::open_compressed_ex(&path, ModeFlags::READ)
            .compression_mode(CompressionMode::ZSTD)
            .done()
        else {
            godot_error!("Cannot open {path}");
            return;
        };
        let data = file.get_var().to::<VarDictionary>();
        self.records = data.at("chunks").to();
        if let Some(mut parent) = self.base().get_parent() {
            for (k, v) in data.at("stats").to::<VarDictionary>().iter_shared() {
                parent.set_meta(&k.stringify().to_string(), &v);
            }
        }
        for k in self.records.keys_array().iter_shared() {
            let p = center(k.to());
            if street_only && (p.x.abs() > 64. || p.y.abs() > 128.) {
                self.records.remove(&k);
                continue;
            }
            let rec = self.records.at(&k).to::<VarDictionary>();
            for kind in ["modules", "props"] {
                for (id, _) in rec.at(kind).to::<VarDictionary>().iter_shared() {
                    let name = id.stringify().to_string();
                    if self.variants.contains_key(&name) {
                        continue;
                    }
                    let mut parts = name.split('|');
                    let stem = parts.next().unwrap();
                    let sign = parts
                        .nth(1)
                        .and_then(|s| s.parse::<i32>().ok())
                        .unwrap_or(0);
                    let first = if stem.starts_with("patna_shopfront")
                        || stem.starts_with("patna_narrow_shop")
                    {
                        0
                    } else {
                        1
                    };
                    let mut levels = Vec::new();
                    for level in first..=2 {
                        let key = if level == 0 {
                            stem.to_owned()
                        } else {
                            format!("{stem}_lod{level}")
                        };
                        let mut args = VarArray::new();
                        args.push(&key.to_variant());
                        args.push(&(-1).to_variant());
                        args.push(&sign.to_variant());
                        levels.push((level, variant.callv(&args)));
                    }
                    self.variants.insert(name, levels);
                }
            }
        }
        self.refresh(focus);
        while self
            .queue
            .front()
            .is_some_and(|k| center(k).distance_to(focus) < 105.)
        {
            let key = self.queue.pop_front().unwrap();
            self._build(key);
            let mut branch = cell(key);
            for id in self.prepared.keys_array().iter_shared() {
                self.emit_group(&mut branch, key, &id);
            }
            self.prepared = VarDictionary::new();
            let mut b = body(&mut branch);
            let data = self.box_data(key);
            boxes(&mut branch, &mut b, &data, 0, data.len());
            self.publish(key, branch);
        }
    }
    fn box_data(&self, key: Vector2i) -> VarArray {
        self.records.at(key).to::<VarDictionary>().at("boxes").to()
    }
    fn emit_group(&self, branch: &mut Gd<Node3D>, key: Vector2i, id: &Variant) {
        let name = id.stringify().to_string();
        let levels = &self.variants[&name];
        let entry = self.prepared.at(id).to::<VarDictionary>();
        let count = entry.at("xfs").to::<Array<Transform3D>>().len();
        if count == 0 {
            return;
        }
        let suffix = name.replacen('|', "_t", 1).replace('|', "_s");
        let mut begin = 0.;
        for (level, mesh) in levels {
            let end = [28., 78., 190.][*level];
            if !mesh.is_nil() {
                let mut mm = ClassDb::singleton()
                    .instantiate("MultiMesh")
                    .to::<Gd<Resource>>();
                mm.set("transform_format", &1.to_variant());
                mm.set("use_colors", &true.to_variant());
                mm.set("use_custom_data", &true.to_variant());
                mm.set("mesh", mesh);
                mm.set("instance_count", &(count as i64).to_variant());
                mm.set("buffer", &entry.at("buffer"));
                let mut m = make("MultiMeshInstance3D");
                m.set_name(&format!("PatnaMod_{suffix}_C{}_{}_L{level}", key.x, key.y));
                m.set_position(origin(key));
                m.set("multimesh", &mm.to_variant());
                m.set("visibility_range_begin", &begin.to_variant());
                m.set("visibility_range_end", &end.to_variant());
                m.set("layers", &1.to_variant());
                m.set("cast_shadow", &0.to_variant());
                branch.add_child(&m);
            }
            begin = end;
        }
    }
    fn publish(&mut self, key: Vector2i, branch: Gd<Node3D>) {
        self.active.set(key, &branch);
        self.base_mut().add_child(&branch);
    }
    fn refresh(&mut self, focus: Vector2) {
        self.last = focus;
        let remove = Array::new();
        self.queue = RideMath::schedule_cells(
            self.records.clone(),
            self.active.clone(),
            focus,
            SIDE,
            RADIUS,
            EVICT,
            self.task != -1 || self.attaching.is_some(),
            self.pending,
            remove.clone(),
        );
        for key in remove.iter_shared() {
            self.active.at(key).to::<Gd<Node>>().queue_free();
            self.active.remove(key);
        }
    }
    fn join(&mut self) {
        pool().call("wait_for_task_completion", &[self.task.to_variant()]);
        self.task = -1;
        self.prepared = self.job.take().unwrap().bind().result.clone();
    }
    fn stage(&mut self, mut branch: Gd<Node3D>, start: u64) -> &'static str {
        let key = self.pending;
        if !self.groups.is_empty() {
            let mut count = 0;
            while count < Self::MAX_GROUPS {
                let Some(id) = self.groups.pop() else {
                    break;
                };
                self.emit_group(&mut branch, key, &id);
                count += 1;
                if Time::singleton().get_ticks_usec() - start >= UPLOAD_US {
                    break;
                }
            }
            self.peak_groups = self.peak_groups.max(count);
            return "meshes";
        }
        let data = self.box_data(key);
        if self.pending_body.is_none() || self.cursor < data.len() {
            let b = self.pending_body.get_or_insert_with(|| body(&mut branch));
            let end = (self.cursor + MAX_BOXES).min(data.len());
            boxes(&mut branch, b, &data, self.cursor, end);
            self.cursor = end;
            return "boxes";
        }
        self.publish(key, branch);
        "publish"
    }
}
#[godot_api]
impl INode3D for PatnaStream {
    fn process(&mut self, _dt: f64) {
        let mut focus = self.last;
        if let Some(b) = self
            .bike
            .as_ref()
            .filter(|b| b.is_instance_valid() && b.is_inside_tree())
        {
            let p = self.base().to_local(b.get_global_position());
            focus = Vector2::new(p.x, p.z);
        }
        if self.last.distance_to(focus) > 12. {
            self.refresh(focus);
        }
        if self.task != -1 {
            if !pool()
                .call("is_task_completed", &[self.task.to_variant()])
                .to::<bool>()
            {
                return;
            }
            self.join();
            self.attaching = Some(cell(self.pending));
            self.groups = self.prepared.keys_array();
            self.cursor = 0;
            self.pending_body = None;
        }
        if let Some(branch) = self.attaching.clone() {
            if center(self.pending).distance_to(focus) > EVICT {
                branch.free();
                self.groups.clear();
            } else {
                let start = Time::singleton().get_ticks_usec();
                let stage = self.stage(branch, start);
                let elapsed = (Time::singleton().get_ticks_usec() - start) as i64;
                self.peak_attach_us = self.peak_attach_us.max(elapsed);
                if elapsed >= 4000 {
                    godot_print!(
                        "PERF chunk cell={} stage={stage} attach_us={elapsed}",
                        self.pending
                    );
                }
                if stage != "publish" {
                    return;
                }
            }
            self.pending_body = None;
            self.attaching = None;
            self.prepared = VarDictionary::new();
        }
        if let Some(key) = self.queue.pop_front() {
            self.pending = key;
            let mut job = CellJob::new_gd();
            {
                let mut j = job.bind_mut();
                j.key = key;
                j.record = self.records.at(key).to();
            }
            self.task = pool()
                .call("add_task", &[job.callable("run").to_variant()])
                .to();
            self.job = Some(job);
        }
    }
    fn exit_tree(&mut self) {
        if let Some(b) = self.attaching.take() {
            b.free();
        }
        if self.task != -1 {
            self.join();
        }
    }
}
