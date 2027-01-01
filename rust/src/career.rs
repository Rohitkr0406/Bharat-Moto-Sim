use godot::prelude::*;
#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub(crate) struct CareerRecord {
    base: Base<RefCounted>,
}
fn int(d: &VarDictionary, k: &str, default: i64) -> i64 {
    d.get(k)
        .and_then(|v| {
            v.try_to::<i64>()
                .ok()
                .or_else(|| v.try_to::<f64>().ok().map(|n| n as i64))
        })
        .unwrap_or(default)
}
fn flag(d: &VarDictionary, k: &str, default: bool) -> bool {
    d.get(k)
        .and_then(|v| v.try_to::<bool>().ok())
        .unwrap_or(default)
}
fn entries(d: &VarDictionary) -> VarDictionary {
    d.get("lessons")
        .and_then(|v| v.try_to().ok())
        .unwrap_or_default()
}
fn clean(raw: VarDictionary) -> VarDictionary {
    let mut row = VarDictionary::new();
    row.set("best_stars", int(&raw, "best_stars", 0).clamp(0, 3));
    row.set("completed", flag(&raw, "completed", false));
    row.set("rto_passed", flag(&raw, "rto_passed", false));
    row.set("best_faults", int(&raw, "best_faults", -1));
    row.set("attempts", int(&raw, "attempts", 0).max(0));
    row
}
#[godot_api]
impl CareerRecord {
    #[func]
    pub(crate) fn restore(parsed: VarDictionary) -> VarDictionary {
        let mut progress = VarDictionary::new();
        let mut lessons = VarDictionary::new();
        let mut earned = flag(&parsed, "rto_license_earned", false);
        for (key, v) in entries(&parsed).iter_shared() {
            if let Ok(raw) = v.try_to::<VarDictionary>() {
                let row = clean(raw);
                earned |= flag(&row, "rto_passed", false);
                lessons.set(&key, &row);
            }
        }
        progress.set("version", 1);
        progress.set("lessons", &lessons);
        progress.set("rto_license_earned", earned);
        progress
    }
    #[func]
    pub(crate) fn lesson(progress: VarDictionary, id: GString) -> VarDictionary {
        clean(
            entries(&progress)
                .get(&id)
                .and_then(|v| v.try_to().ok())
                .unwrap_or_default(),
        )
    }
    #[func]
    pub(crate) fn record(mut progress: VarDictionary, summary: VarDictionary) -> VarDictionary {
        let id = summary
            .get("lesson_id")
            .and_then(|v| v.try_to::<GString>().ok())
            .unwrap_or_default();
        let mut out = VarDictionary::new();
        if id.is_empty() || id == "FREE_ROAM" || flag(&summary, "free_roam_mode", false) {
            return out;
        }
        let mut map = entries(&progress);
        let mut row = Self::lesson(progress.clone(), id.clone());
        let rto = flag(&summary, "rto_mode", false);
        let passed = !rto || flag(&summary, "rto_passed", true);
        let stars = if passed {
            int(&summary, "stars", 0).clamp(0, 3)
        } else {
            0
        };
        let previous = int(&row, "best_stars", 0);
        out.set("is_new_best_stars", stars > previous);
        out.set(
            "is_new_rto_pass",
            rto && passed && !flag(&row, "rto_passed", false),
        );
        row.set("best_stars", stars.max(previous));
        let attempts = int(&row, "attempts", 0).saturating_add(1);
        row.set("attempts", attempts);
        if passed {
            row.set("completed", true);
            let faults = int(&summary, "total_faults", 0).max(0);
            let best = int(&row, "best_faults", -1);
            if best < 0 || faults < best {
                row.set("best_faults", faults);
            }
            if rto {
                row.set("rto_passed", true);
                progress.set("rto_license_earned", true);
            }
        }
        map.set(&id, &row);
        progress.set("lessons", &map);
        out
    }
}
