use godot::classes::{ClassDb, FileAccess, file_access::ModeFlags};
use godot::prelude::*;

#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub(crate) struct RideFiles {
    base: Base<RefCounted>,
}
#[godot_api]
impl RideFiles {
    #[func]
    pub(crate) fn read_map(path: GString) -> Variant {
        let Some(f) = FileAccess::open(&path, ModeFlags::READ) else {
            return Variant::nil();
        };
        let result = ClassDb::singleton().class_call_static(
            "JSON",
            "parse_string",
            &[f.get_as_text().to_variant()],
        );
        if result.try_to::<VarDictionary>().is_ok() {
            result
        } else {
            Variant::nil()
        }
    }
    #[func]
    pub(crate) fn write_map(path: GString, values: VarDictionary) -> bool {
        let json = ClassDb::singleton().class_call_static(
            "JSON",
            "stringify",
            &[values.to_variant(), "\t".to_variant()],
        );
        let Ok(text) = json.try_to::<GString>() else {
            return false;
        };
        if text.is_empty() {
            return false;
        }
        let Some(mut f) = FileAccess::open(&path, ModeFlags::WRITE) else {
            return false;
        };
        let saved = f.store_string(&text);
        f.close();
        saved
    }
}
