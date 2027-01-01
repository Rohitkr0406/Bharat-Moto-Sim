use crate::{gameplay::RideMath, rules::RideRules};
use godot::classes::Time;
use godot::prelude::*;

#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub(crate) struct ViolationTracker {
    base: Base<RefCounted>,
    #[var]
    faults: VarDictionary,
    #[var]
    event_log: Array<VarDictionary>,
    #[var]
    milestones: VarDictionary,
    #[var]
    rto_mode: bool,
    #[var]
    free_roam_mode: bool,
    #[var]
    rto_failed: bool,
    #[var]
    rto_fail_reason: GString,
    #[var]
    #[init(val=GString::from("figure_8"))]
    active_rto_section: GString,
    #[var]
    #[init(val=RideMath::section_rows(ViolationTracker::labels(),false))]
    rto_sections: VarDictionary,
}

#[godot_api]
impl ViolationTracker {
    #[func]
    fn labels() -> VarDictionary {
        let mut d = VarDictionary::new();
        d.set("figure_8", "Figure-8 Loop");
        d.set("balance_plank", "Balance Plank (10m)");
        d.set("slope_hold", "Slope Stop & Go");
        d.set("t_junction", "T-Junction Signal");
        d
    }
    #[func]
    fn reset(&mut self, #[opt(default = false)] rto: bool, #[opt(default = false)] free: bool) {
        self.faults.clear();
        self.event_log.clear();
        self.milestones.clear();
        self.free_roam_mode = free;
        self.rto_mode = rto && !free;
        self.rto_failed = false;
        self.rto_fail_reason = GString::new();
        self.active_rto_section = "figure_8".into();
        self.rto_sections = RideMath::section_rows(Self::labels(), self.rto_mode);
    }
    #[func]
    fn set_rto_section(&mut self, id: GString) {
        if let Some(v) = self.rto_sections.get(&id) {
            self.active_rto_section = id;
            let mut row = v.to::<VarDictionary>();
            if row.at("status").to::<GString>() == "pending" {
                row.set("status", "in_progress");
            }
        }
    }
    #[func]
    fn complete_rto_section(
        &mut self,
        id: GString,
        #[opt(default = true)] passed: bool,
        #[opt(default = 0)] penalty: i32,
        #[opt(default = "")] note: GString,
    ) {
        if let Some(v) = self.rto_sections.get(&id) {
            RideRules::finish_section(v.to(), passed, penalty, note);
        }
    }
    #[func]
    fn finalize_rto_sections(&mut self) {
        RideMath::finalize(self.rto_sections.clone(), self.rto_failed);
    }
    #[func]
    fn record_milestone(&mut self, code: GString, label: GString, details: VarDictionary) -> bool {
        RideRules::milestone(
            self.milestones.clone(),
            code,
            label,
            details,
            Time::singleton().get_ticks_msec() as i64,
        )
    }
    #[func]
    fn has_milestone(&self, code: GString) -> bool {
        self.milestones.contains_key(&code)
    }
    #[func]
    fn get_milestone_count(&self) -> i64 {
        self.milestones.len() as i64
    }
    #[func]
    fn record_fault(&mut self, code: GString) {
        self.record_fault_details(code, VarDictionary::new());
    }
    #[func]
    fn record_fault_details(&mut self, code: GString, details: VarDictionary) {
        let section = details
            .get("section")
            .map(|v| v.stringify())
            .filter(|id| !id.is_empty() && self.rto_sections.contains_key(id))
            .unwrap_or_else(|| {
                let active = if self.rto_sections.contains_key(&self.active_rto_section) {
                    self.active_rto_section.clone()
                } else {
                    "figure_8".into()
                };
                RideMath::section(code.clone(), active)
            });
        let instant = matches!(
            code.to_string().as_str(),
            "rto_line_touch"
                | "rto_foot_down"
                | "rto_slope_rollback"
                | "rto_plank_off"
                | "cone_hit"
                | "red_light_violation"
                | "collision"
                | "stall_braked_without_clutch"
                | "stall_high_gear_launch"
                | "stall_clutch_dump"
                | "stall_side_stand_in_gear"
                | "stall_insufficient_throttle_at_bite"
        );
        if RideMath::record_fault(
            self.faults.clone(),
            self.event_log.clone(),
            self.rto_sections.clone(),
            code.clone(),
            details,
            section,
            Time::singleton().get_ticks_msec() as i64,
            self.rto_mode,
            instant,
        ) && !self.rto_failed
        {
            self.rto_failed = true;
            self.rto_fail_reason = code;
        }
    }
    #[func]
    fn get_fault_count(&self, code: GString) -> i64 {
        self.faults.get(&code).map(|v| v.to()).unwrap_or(0)
    }
    #[func]
    fn get_stall_count(&self) -> i64 {
        RideMath::tally(self.faults.clone(), true)
    }
    #[func]
    fn get_rto_counts(&self) -> VarDictionary {
        RideMath::report_counts(self.faults.clone())
    }
    #[func]
    fn get_rto_subscores(&self) -> VarDictionary {
        RideMath::report_scores(self.rto_sections.clone(), self.faults.clone())
    }
    #[func]
    fn compute_rto_score(&self) -> i32 {
        RideRules::score(self.rto_sections.clone())
    }
    #[func]
    fn total_faults(&self) -> i64 {
        RideMath::tally(self.faults.clone(), false)
    }
    #[func]
    fn compute_stars(&self) -> i32 {
        RideMath::stars(self.total_faults() as i32, self.rto_mode && self.rto_failed)
    }
    #[func]
    fn build_summary(&self) -> VarDictionary {
        let mut d = VarDictionary::new();
        d.set("rto_mode", self.rto_mode);
        d.set("free_roam_mode", self.free_roam_mode);
        d.set("rto_passed", !self.rto_mode || !self.rto_failed);
        d.set("rto_fail_reason", &self.rto_fail_reason);
        d.set("stars", self.compute_stars());
        d.set("total_faults", self.total_faults());
        d.set("faults", &self.faults.duplicate_shallow());
        d.set("rto_counts", &self.get_rto_counts());
        d.set("rto_subscores", &self.get_rto_subscores());
        d.set("rto_sections", &self.rto_sections.duplicate_deep());
        d.set("rto_total_score", self.compute_rto_score());
        d.set("milestones", &self.milestones.duplicate_deep());
        d.set("milestone_count", self.get_milestone_count());
        d
    }
}

#[derive(Default)]
struct Progress {
    done: bool,
    peak_speed: f64,
    flags: i32,
    stalls: i32,
    relaunched: bool,
    hits: i32,
    misses: i32,
    plank: bool,
    held: bool,
    timer: f64,
}
#[derive(GodotClass)]
#[class(base=Node,init)]
pub(crate) struct RideCoach {
    base: Base<Node>,
    #[var]
    tracker: Option<Gd<ViolationTracker>>,
    #[var]
    active_lesson: VarDictionary,
    #[var]
    free_roam_mode: bool,
    #[var]
    #[init(val=GString::from("CityArterial"))]
    active_free_roam_zone: GString,
    #[var]
    bike_ref: Option<Gd<Node3D>>,
    #[var]
    checkpoints: Array<Vector3>,
    #[var]
    current_cp_idx: i32,
    turns: Array<VarDictionary>,
    zones: Array<VarDictionary>,
    progress: Progress,
}
fn enabled(d: &VarDictionary, key: &str) -> bool {
    d.get(key).is_some_and(|v| v.to::<bool>())
}
#[godot_api]
impl INode for RideCoach {
    fn ready(&mut self) {
        self.tracker.get_or_insert_with(ViolationTracker::new_gd);
    }
    fn process(&mut self, delta: f64) {
        self.advance(delta);
    }
}
fn curriculum_data() -> VarDictionary {
    let mut e = godot::classes::Engine::singleton();
    let key = "_bharat_curriculum";
    if !e.has_meta(key) {
        let data = godot::classes::ClassDb::singleton()
            .class_call_static(
                "JSON",
                "parse_string",
                &[include_str!("curriculum.json").to_variant()],
            )
            .to::<VarDictionary>();
        let mut output = VarDictionary::new();
        for id in ["lessons", "zones"] {
            let rows = data
                .at(id)
                .to::<VarArray>()
                .iter_shared()
                .map(|v| v.to::<VarDictionary>().into_read_only())
                .collect::<Array<VarDictionary>>()
                .into_read_only();
            if id == "lessons" {
                let list = rows
                    .iter_shared()
                    .map(|row| row.to_variant())
                    .collect::<VarArray>()
                    .into_read_only();
                output.set(id, &list);
            } else {
                output.set(id, &rows);
            }
        }
        e.set_meta(key, &output.to_variant());
    }
    e.get_meta(key).to()
}
#[godot_api]
impl RideCoach {
    #[func]
    pub(crate) fn curriculum() -> VarArray {
        curriculum_data().at("lessons").to()
    }
    #[func]
    pub(crate) fn districts() -> Array<VarDictionary> {
        curriculum_data().at("zones").to()
    }
    #[func]
    fn end_ride(&mut self) {
        self.bike_ref = None;
        self.active_lesson = VarDictionary::new();
        self.free_roam_mode = false;
    }

    #[func]
    fn start_ride(
        &mut self,
        idx: i32,
        bike: Option<Gd<Node3D>>,
        points: Array<Vector3>,
        turns: Array<VarDictionary>,
        zone: GString,
    ) {
        self.begin(
            Self::curriculum(),
            Self::districts(),
            idx,
            bike,
            points,
            turns,
            zone,
        );
    }

    #[signal]
    fn lesson_updated(title: GString, objective: GString);
    #[signal]
    fn lesson_completed(summary: VarDictionary);
    #[signal]
    fn milestone_achieved(code: GString, label: GString, details: VarDictionary);
    #[signal]
    fn rto_section_changed(section_id: GString, section_label: GString);

    #[func]
    pub(crate) fn free_index(lessons: VarArray) -> i32 {
        lessons
            .iter_shared()
            .position(|v| v.to::<VarDictionary>().at("id").to::<GString>() == "FREE_ROAM")
            .map(|i| i as i32)
            .unwrap_or(lessons.len() as i32 - 1)
    }
    #[func]
    pub(crate) fn zone_info(zones: Array<VarDictionary>, id: GString) -> VarDictionary {
        zones
            .iter_shared()
            .find(|z| z.at("id").to::<GString>() == id)
            .or_else(|| zones.get(1))
            .unwrap_or_default()
    }
    #[func]
    fn is_free_roam(&self) -> bool {
        self.free_roam_mode
    }
    #[func]
    fn set_free_roam_zone(&mut self, id: GString) {
        self.active_free_roam_zone = id.clone();
        if self.free_roam_mode && !self.active_lesson.is_empty() {
            let z = Self::zone_info(self.zones.clone(), id.clone());
            let title = format!(
                "Free Roam — {}",
                z.get("title").unwrap_or(id.to_variant()).stringify()
            );
            let desc = z
                .get("description")
                .unwrap_or_else(|| self.active_lesson.at("objective"));
            self.base_mut()
                .emit_signal("lesson_updated", &[title.to_variant(), desc]);
        }
    }
    fn rto(&self) -> bool {
        enabled(&self.active_lesson, "rto")
    }
    #[func]
    fn begin(
        &mut self,
        lessons: VarArray,
        zones: Array<VarDictionary>,
        idx: i32,
        bike: Option<Gd<Node3D>>,
        points: Array<Vector3>,
        turns: Array<VarDictionary>,
        zone: GString,
    ) {
        self.active_lesson = lessons
            .at(idx.clamp(0, lessons.len() as i32 - 1) as usize)
            .to();
        self.zones = zones;
        self.free_roam_mode = self.active_lesson.at("id").to::<GString>() == "FREE_ROAM"
            || enabled(&self.active_lesson, "free_roam");
        self.checkpoints = if self.free_roam_mode {
            Array::new()
        } else {
            points
        };
        self.turns = if self.free_roam_mode {
            Array::new()
        } else {
            turns
        };
        self.current_cp_idx = 0;
        self.progress = Progress::default();
        let rto = self.rto() && !self.free_roam_mode;
        self.tracker
            .get_or_insert_with(ViolationTracker::new_gd)
            .bind_mut()
            .reset(rto, self.free_roam_mode);
        self.bike_ref = bike.clone();
        if let Some(mut b) = bike {
            if let Ok(mut cfg) = b.get("config").try_to::<Gd<Object>>() {
                cfg.set(
                    "kick_only_mode",
                    &enabled(&self.active_lesson, "kick_only").to_variant(),
                );
            }
            for (signal, method) in [
                ("riding_fault", "_on_riding_fault"),
                ("coach_feedback", "_on_coach_feedback"),
            ] {
                let cb = self.to_gd().callable(method);
                if !b.is_connected(signal, &cb) {
                    b.connect(signal, &cb);
                }
            }
        }
        if rto {
            self.notify_rto_section_entered("figure_8".into());
        }
        if self.free_roam_mode {
            self.set_free_roam_zone(if zone.is_empty() {
                self.active_free_roam_zone.clone()
            } else {
                zone
            });
        } else {
            let args = [
                self.active_lesson.at("title"),
                self.active_lesson.at("objective"),
            ];
            self.base_mut().emit_signal("lesson_updated", &args);
        }
    }
    #[func]
    fn notify_rto_section_entered(&mut self, id: GString) {
        if self.progress.done || !self.rto() {
            return;
        }
        if let Some(label) = ViolationTracker::labels().get(&id) {
            self.tracker
                .get_or_insert_with(ViolationTracker::new_gd)
                .bind_mut()
                .set_rto_section(id.clone());
            self.base_mut()
                .emit_signal("rto_section_changed", &[id.to_variant(), label]);
        }
    }
    fn feedback(&mut self, code: &str, message: &str) {
        if let Some(mut b) = self.bike_ref.as_ref().filter(|b| b.is_instance_valid()).cloned() {
            // The bike signal synchronously calls back into this coach.
            let _guard = self.base_mut();
            b.emit_signal("coach_feedback", &[code.to_variant(), message.to_variant()]);
        }
    }
    fn violation(&mut self, code: &str, details: VarDictionary, feedback: &str, msg: &str) {
        if self.progress.done {
            return;
        }
        self.tracker
            .get_or_insert_with(ViolationTracker::new_gd)
            .bind_mut()
            .record_fault_details(code.into(), details);
        self.feedback(feedback, msg);
        if self
            .tracker
            .get_or_insert_with(ViolationTracker::new_gd)
            .bind()
            .rto_failed
            && !self.progress.done
        {
            self.finish();
        }
    }
    fn section_fault(&mut self, code: &str, id: GString, feedback: &str, msg: &str) {
        let mut d = VarDictionary::new();
        d.set("section", &id);
        self.violation(code, d, feedback, msg);
    }
    #[func]
    fn notify_rto_line_touch(&mut self) {
        let id = self
            .tracker
            .get_or_insert_with(ViolationTracker::new_gd)
            .bind()
            .active_rto_section
            .clone();
        self.section_fault(
            "rto_line_touch",
            id,
            "rto_line",
            "RTO ADTT Sensor Triggered: Tire touched boundary line!",
        );
    }
    #[func]
    fn notify_rto_slope_rollback(&mut self) {
        self.section_fault(
            "rto_slope_rollback",
            "slope_hold".into(),
            "rto_rollback",
            "RTO Fail: Rolled back > 30cm on slope! Hold Rear Brake until clutch bites.",
        );
    }
    #[func]
    fn notify_rto_plank_off(&mut self) {
        self.section_fault(
            "rto_plank_off",
            "balance_plank".into(),
            "rto_plank",
            "RTO Fail: Tire slipped off the 10m Balance Plank! Look ahead & feather rear brake.",
        );
    }
    #[func]
    fn red_light(&mut self, details: VarDictionary) {
        let mut d = details.duplicate_shallow();
        if self.rto() && !d.contains_key("section") {
            d.set("section", "t_junction");
        }
        self.violation(
            "red_light_violation",
            d,
            "red_light_violation",
            "Red Light Violation! Stop behind the line when the signal is RED.",
        );
    }
    #[func]
    fn cone_hit(&mut self, d: VarDictionary) {
        self.violation(
            "cone_hit",
            d,
            "cone_hit",
            "Cone knocked down! Maintain smooth line & half-clutch control.",
        );
    }
    #[func]
    fn clutch_fault(&mut self, d: VarDictionary) {
        self.violation(
            "shift_without_clutch",
            d,
            "shift_without_clutch",
            "Pull Clutch before shifting gears while the engine is running!",
        );
    }
    #[func]
    fn _on_riding_fault(&mut self, code: GString, d: VarDictionary) {
        if self.progress.done {
            return;
        }
        let mapped = RideRules::riding_fault(
            code.clone(),
            self.rto(),
            d.get("target").map(|v| v.stringify()).unwrap_or_default(),
        );
        self.tracker
            .get_or_insert_with(ViolationTracker::new_gd)
            .bind_mut()
            .record_fault_details(mapped, d);
        if code == "blind_spot_no_horn" {
            self.progress.misses += 1;
        }
        if self
            .tracker
            .get_or_insert_with(ViolationTracker::new_gd)
            .bind()
            .rto_failed
            && self.rto()
        {
            self.finish();
        }
    }
    #[func]
    fn _on_coach_feedback(&mut self, code: GString, _message: GString) {
        if code == "blind_spot_horn_ok" {
            let mut d = VarDictionary::new();
            d.set("source", "traffic_director");
            self.horn_ok(d);
        }
    }
    #[func]
    fn horn_ok(&mut self, d: VarDictionary) {
        if self.progress.done {
            return;
        }
        self.progress.hits += 1;
        let mut report = VarDictionary::new();
        report.set("hits", self.progress.hits);
        self.milestone(
            "blind_spot_horn_etiquette",
            "Blind-Spot Horn Etiquette",
            d,
            report,
        );
    }
    fn milestone(
        &mut self,
        code: &str,
        label: &str,
        d: VarDictionary,
        mut report: VarDictionary,
    ) -> bool {
        let first = self
            .tracker
            .get_or_insert_with(ViolationTracker::new_gd)
            .bind_mut()
            .record_milestone(code.into(), label.into(), d);
        report.set("first", first);
        self.base_mut().emit_signal(
            "milestone_achieved",
            &[code.to_variant(), label.to_variant(), report.to_variant()],
        );
        first
    }
    fn finish(&mut self) {
        if self.free_roam_mode || self.progress.done {
            return;
        }
        self.progress.done = true;
        if self.rto() {
            self.tracker
                .get_or_insert_with(ViolationTracker::new_gd)
                .bind_mut()
                .finalize_rto_sections();
        }
        let mut d = self
            .tracker
            .get_or_insert_with(ViolationTracker::new_gd)
            .bind()
            .build_summary();
        d.set("lesson_id", &self.active_lesson.at("id"));
        d.set("lesson_title", &self.active_lesson.at("title"));
        d.set("free_roam_zone", &self.active_free_roam_zone);
        d.set("relaunch_verified", self.progress.relaunched);
        d.set("slope_hold_verified", self.progress.held);
        d.set("blind_spot_horn_hits", self.progress.hits);
        d.set("blind_spot_horn_misses", self.progress.misses);
        self.base_mut()
            .emit_signal("lesson_completed", &[d.to_variant()]);
    }

    fn clutch(&mut self, b: &Gd<Node3D>, dt: &Gd<Object>, speed: f64, bite: bool) {
        self.progress.peak_speed = self.progress.peak_speed.max(speed);
        let stalls = self
            .tracker
            .get_or_insert_with(ViolationTracker::new_gd)
            .bind()
            .get_stall_count() as i32;
        let state = RideMath::milestones(
            self.progress.flags,
            dt.get("engine_running").to(),
            dt.get("current_gear").to(),
            speed,
            b.get("clutch_lever_input").to(),
            b.get("steer_angle_deg").to(),
            bite,
            stalls,
            self.progress.stalls,
        );
        self.progress.flags = state & 15;
        if state & 64 != 0 {
            self.progress.stalls = stalls;
        }
        if state & 16 != 0 {
            let mut d = VarDictionary::new();
            d.set("peak_speed_kmh", self.progress.peak_speed);
            if self.milestone(
                "clean_clutch_stop",
                "Clean Clutch-In Stop",
                d,
                VarDictionary::new(),
            ) {
                self.feedback(
                    "milestone_clean_clutch_stop",
                    "Great stop! Pulled clutch cleanly before halting without stalling.",
                );
            }
        }
        if state & 32 != 0 {
            self.progress.relaunched = true;
            let mut d = VarDictionary::new();
            d.set("biting_zone_used", state & 8 != 0);
            if self.milestone(
                "clean_first_gear_relaunch",
                "Clean 1st-Gear Relaunch",
                d.duplicate_shallow(),
                d,
            ) {
                self.feedback(
                    "milestone_clean_relaunch",
                    "Smooth 1st-gear relaunch! Clean biting-point modulation with zero stall.",
                );
            }
        }
    }
    fn monitor(
        &mut self,
        b: &Gd<Node3D>,
        delta: f64,
        speed: f64,
        bite: bool,
        distance: f64,
    ) -> bool {
        let id = self
            .tracker
            .get_or_insert_with(ViolationTracker::new_gd)
            .bind()
            .active_rto_section
            .clone();
        if self.current_cp_idx > 0 && b.get("foot_down_active").to::<bool>() {
            let mut d = VarDictionary::new();
            d.set("cp", self.current_cp_idx);
            d.set("section", &id);
            self.tracker
                .get_or_insert_with(ViolationTracker::new_gd)
                .bind_mut()
                .record_fault_details("rto_foot_down".into(), d);
            if self
                .tracker
                .get_or_insert_with(ViolationTracker::new_gd)
                .bind()
                .rto_failed
            {
                self.finish();
                return false;
            }
        }
        if id == "balance_plank" {
            if let (Ok(front), Ok(rear)) = (
                b.get("front_ray").try_to::<Gd<Node>>(),
                b.get("rear_ray").try_to::<Gd<Node>>(),
            ) {
                let on = [front, rear].into_iter().any(|mut ray| {
                    ray.call("get_collider", &[])
                        .try_to::<Gd<Node>>()
                        .is_ok_and(|n| n.get_name() == "RTOBalancePlank")
                });
                let grounded =
                    b.get("front_grounded").to::<bool>() && b.get("rear_grounded").to::<bool>();
                let result = RideMath::plank(on, self.progress.plank, grounded, distance);
                if result > 0 {
                    self.progress.plank = true;
                } else if result < 0 {
                    self.notify_rto_plank_off();
                    return false;
                }
            }
        } else if id == "slope_hold" {
            self.progress.timer = RideMath::slope_time(
                self.progress.timer,
                delta,
                b.get("road_grade_rad").to(),
                speed,
                b.get("rear_brake_input").to(),
                bite,
            );
            self.progress.held |= self.progress.timer >= 0.4;
        }
        true
    }
    #[func]
    fn advance(&mut self, delta: f64) {
        if self.progress.done || self.active_lesson.is_empty() {
            return;
        }
        let Some(b) = self.bike_ref.as_ref().filter(|b| b.is_instance_valid()).cloned() else {
            return;
        };
        let Ok(dt) = b.get("drivetrain").try_to::<Gd<Object>>() else {
            return;
        };
        let speed = b.get("speed_kmh").to::<f64>();
        let bite = dt.get("in_biting_zone").to::<bool>();
        self.clutch(&b, &dt, speed, bite);
        if self.free_roam_mode {
            return;
        }
        let pos = b.get_global_position();
        let distance = self
            .checkpoints
            .get(self.current_cp_idx as usize)
            .map(|p| pos.distance_to(p) as f64)
            .unwrap_or_default();
        if self.rto() && !self.monitor(&b, delta, speed, bite, distance) {
            return;
        }
        for mut zone in self.turns.clone().iter_shared() {
            if enabled(&zone, "checked") {
                continue;
            }
            let side = zone.at("dir").to::<GString>();
            let result = RideMath::turn(
                pos.distance_to(zone.at("pos").to()) as f64,
                side.clone(),
                b.get("left_indicator_on").to(),
                b.get("right_indicator_on").to(),
            );
            if result == 0 {
                continue;
            }
            zone.set("checked", true);
            let name = side.to_string().to_uppercase();
            if result < 0 {
                let mut d = VarDictionary::new();
                d.set("expected", &side);
                if self.rto() {
                    d.set("section", "t_junction");
                }
                self.tracker
                    .get_or_insert_with(ViolationTracker::new_gd)
                    .bind_mut()
                    .record_fault_details("missed_indicator".into(), d);
                self.feedback(
                    "missed_ind",
                    &format!("Missed {name} indicator before turning!"),
                );
            } else {
                self.feedback(
                    "clean_indicator",
                    &format!("Good {name} indicator signal before turning!"),
                );
            }
        }
        let total = self.checkpoints.len() as i32;
        let next = RideMath::checkpoint(self.current_cp_idx, total, false, distance);
        if next == self.current_cp_idx {
            return;
        }
        self.current_cp_idx = next;
        if self.rto() {
            let transitions = RideRules::sections(next, total);
            for (i, (key, _)) in ViolationTracker::labels().iter_shared().enumerate() {
                let id = key.to::<GString>();
                if transitions & (1 << i) != 0 {
                    let note = if id == "slope_hold" && self.progress.held {
                        "slope_stop_verified"
                    } else {
                        ""
                    };
                    self.tracker
                        .get_or_insert_with(ViolationTracker::new_gd)
                        .bind_mut()
                        .complete_rto_section(id.clone(), true, 0, note.into());
                }
                if transitions & (16 << i) != 0 {
                    self.notify_rto_section_entered(id);
                }
            }
        }
        if next >= total {
            self.finish();
        } else {
            let msg = format!(
                "Checkpoint {next}/{total} cleared — {}",
                self.active_lesson.at("objective").stringify()
            );
            let title = self.active_lesson.at("title");
            self.base_mut()
                .emit_signal("lesson_updated", &[title, msg.to_variant()]);
        }
    }
}
