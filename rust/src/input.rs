use crate::rules::RideRules;
use godot::{
    classes::{Engine, Input, InputEvent, Os},
    global::Key,
    prelude::*,
};
use std::f64::consts::{PI, TAU};

#[derive(GodotClass)]
#[class(base=Node,init)]
struct RideInput {
    base: Base<Node>,
    #[var]
    bike_body: Option<Gd<Node3D>>,
    #[var(get,set=assign_mode)]
    control_mode: i32,
    #[var]
    #[init(val=-1)]
    tilt_override: i32,
    #[var]
    #[init(val = 1.65)]
    tilt_sensitivity: f64,
    #[var]
    #[init(val = 0.045)]
    tilt_deadzone: f64,
    #[var]
    #[init(val = 4.0)]
    gyro_smooth_min_hz: f64,
    #[var]
    #[init(val = 28.0)]
    gyro_smooth_max_hz: f64,
    #[var]
    #[init(val = 3.5)]
    gyro_derivative_hz: f64,
    #[var]
    #[init(val = 2.4)]
    gyro_countersteer_boost: f64,
    #[var]
    #[init(val = 16.0)]
    speed_steer_low_kmh: f64,
    #[var]
    #[init(val = 85.0)]
    speed_steer_high_kmh: f64,
    #[var]
    #[init(val = 0.52)]
    speed_steer_min_scale: f64,
    #[var]
    #[init(val = 0.32)]
    steer_nonlinearity: f64,
    #[var]
    #[init(val = 8.5)]
    touch_steer_rise_rate: f64,
    #[var]
    #[init(val = 15.0)]
    touch_steer_return_rate: f64,
    #[var]
    gyro_zero_roll: f64,
    #[var]
    touch_steer_left: bool,
    #[var]
    touch_steer_right: bool,
    #[var]
    touch_steer_drag: f64,
    #[var]
    #[init(val = 1.0)]
    hud_clutch_pulled: f64,
    #[var]
    hud_throttle: f64,
    #[var]
    hud_front_brake: f64,
    #[var]
    hud_rear_brake: f64,
    #[var]
    hud_horn: bool,
    #[var]
    hud_self_start: bool,
    #[var]
    hud_reverse_walk: bool,
    _filtered_roll: f64,
    _prev_raw_roll: f64,
    _filtered_roll_rate: f64,
    _touch_steer_smoothed: f64,
    #[init(val=-1)]
    _last_screen_orientation: i32,
    _kb_clutch: f64,
    _kb_throttle: f64,
    _kb_front_brake: f64,
}
fn gravity() -> Vector3 {
    let input = Input::singleton();
    let g = input.get_gravity();
    if g.length_squared() > 0.1 {
        return g;
    }
    if Os::singleton().has_feature("mobile") {
        let a = input.get_accelerometer();
        if a.length_squared() > 0.1 {
            return a;
        }
    }
    Vector3::ZERO
}
fn roll(g: Vector3) -> f64 {
    (g.x as f64).atan2(-g.y as f64)
}
fn wrap(v: f64) -> f64 {
    (v + PI).rem_euclid(TAU) - PI
}
#[godot_api]
impl RideInput {
    #[constant]
    const TILT_GYRO: i32 = 0;
    #[constant]
    const DUAL_THUMB: i32 = 1;
    #[constant]
    const CLAW_4F: i32 = 2;
    #[signal]
    fn control_mode_changed(new_mode: i32, mode_name: GString);
    #[signal]
    fn tilt_recentered(zero_roll_rad: f64);
    #[func]
    fn get_control_mode(&self) -> i32 {
        self.control_mode
    }
    #[func]
    fn assign_mode(&mut self, mode: i32) {
        self.control_mode = mode;
    }
    #[func]
    fn uses_tilt(&self) -> bool {
        if self.tilt_override < 0 {
            self.control_mode == 0
        } else {
            self.tilt_override == 1
        }
    }
    #[func]
    fn set_tilt_enabled(&mut self, enabled: bool) {
        self.tilt_override = enabled as i32;
        self.set_control_mode(self.control_mode);
    }
    #[func]
    fn mode_to_name(mode: i32) -> GString {
        match mode {
            0 => "Tilt / Gyro",
            1 => "Dual-Thumb Touch",
            2 => "4-Finger Claw",
            _ => "Unknown",
        }
        .into()
    }
    #[func]
    fn get_active_mode_name(&self) -> GString {
        Self::mode_to_name(self.control_mode)
    }
    #[func]
    fn get_filtered_gyro_roll(&self) -> f64 {
        self._filtered_roll
    }
    fn center(&mut self, zero: f64) {
        self.gyro_zero_roll = zero;
        self._filtered_roll = 0.;
        self._prev_raw_roll = 0.;
        self._filtered_roll_rate = 0.;
        self.base_mut()
            .emit_signal("tilt_recentered", &[zero.to_variant()]);
    }
    #[func]
    fn recenter_tilt(&mut self) {
        let g = gravity();
        self.center(if g == Vector3::ZERO { 0. } else { roll(g) });
    }
    #[func]
    fn handle_orientation_change(&mut self, prev: i32, cur: i32) {
        // DisplayServer SCREEN_LANDSCAPE and SCREEN_REVERSE_LANDSCAPE.
        if matches!((prev, cur), (0, 2) | (2, 0)) {
            self.center(wrap(self.gyro_zero_roll + PI));
        } else {
            self.recenter_tilt();
        }
    }
    #[func]
    fn set_control_mode(&mut self, mode: i32) {
        let next = mode.clamp(0, 2);
        let changed = self.control_mode != next;
        self.control_mode = next;
        self.touch_steer_left = false;
        self.touch_steer_right = false;
        self.touch_steer_drag = 0.;
        self._touch_steer_smoothed = 0.;
        self.hud_throttle = 0.;
        self.hud_front_brake = 0.;
        self.hud_rear_brake = 0.;
        self.hud_horn = false;
        self.hud_self_start = false;
        self.hud_reverse_walk = false;
        if self.uses_tilt() {
            self.recenter_tilt();
        }
        if changed {
            self.base_mut().emit_signal(
                "control_mode_changed",
                &[next.to_variant(), Self::mode_to_name(next).to_variant()],
            );
        }
    }
    #[func]
    fn cycle_control_mode(&mut self) -> i32 {
        self.set_control_mode((self.control_mode + 1) % 3);
        self.control_mode
    }
    #[func]
    fn gyro_sample(&mut self, raw: f64, delta: f64, rate: f64) -> f64 {
        let state = RideRules::gyro(
            PackedFloat64Array::from(
                &[
                    raw,
                    self._prev_raw_roll,
                    self._filtered_roll,
                    self._filtered_roll_rate,
                    rate,
                    delta,
                ][..],
            ),
            PackedFloat64Array::from(
                &[
                    self.gyro_derivative_hz,
                    self.gyro_smooth_min_hz,
                    self.gyro_smooth_max_hz,
                    self.tilt_deadzone,
                    self.gyro_countersteer_boost,
                ][..],
            ),
        );
        self._prev_raw_roll = raw;
        self._filtered_roll = state[0];
        self._filtered_roll_rate = state[1];
        state[0]
    }
    #[func]
    fn compute_speed_steer_scale(&self, speed: f64) -> f64 {
        let t = ((speed - self.speed_steer_low_kmh)
            / (self.speed_steer_high_kmh - self.speed_steer_low_kmh).max(1.))
        .clamp(0., 1.);
        1. + (self.speed_steer_min_scale - 1.) * t * t * (3. - 2. * t)
    }
    #[func]
    fn steer_response(&self, raw: f64, speed: f64) -> f64 {
        RideRules::response(
            raw,
            speed,
            self.speed_steer_low_kmh,
            self.speed_steer_high_kmh,
            self.speed_steer_min_scale,
            self.steer_nonlinearity,
        )
    }
    fn steer(&mut self, speed: f64, delta: f64) -> f64 {
        if self.uses_tilt() && Os::singleton().has_feature("mobile") {
            let cur = Engine::singleton()
                .get_singleton("DisplayServer")
                .unwrap()
                .call("screen_get_orientation", &[])
                .to::<i32>();
            if self._last_screen_orientation != -1 && cur != self._last_screen_orientation {
                self.handle_orientation_change(self._last_screen_orientation, cur);
            }
            self._last_screen_orientation = cur;
            let g = gravity();
            if g == Vector3::ZERO {
                return 0.;
            }
            let smooth = self.gyro_sample(
                wrap(roll(g) - self.gyro_zero_roll),
                delta,
                Input::singleton().get_gyroscope().z as f64,
            );
            if smooth.abs() > self.tilt_deadzone {
                return self.steer_response(
                    (smooth - smooth.signum() * self.tilt_deadzone) * self.tilt_sensitivity,
                    speed,
                );
            }
        } else {
            self._touch_steer_smoothed = RideRules::touch(
                self.touch_steer_left,
                self.touch_steer_right,
                self._touch_steer_smoothed,
                delta,
                self.touch_steer_rise_rate,
                self.touch_steer_return_rate,
            );
            if self.touch_steer_drag.abs() > 0.01 {
                return self.steer_response(self.touch_steer_drag, speed);
            }
            if self._touch_steer_smoothed.abs() > 0.001 {
                return self.steer_response(self._touch_steer_smoothed, speed);
            }
        }
        0.
    }
}
#[godot_api]
impl INode for RideInput {
    fn process(&mut self, delta: f64) {
        let Some(mut b) = self.bike_body.as_ref().filter(|b| b.is_instance_valid()).cloned() else {
            return;
        };
        if delta <= 0. {
            return;
        }
        let speed = b.get("speed_kmh").to::<f64>();
        let mut steer = self.steer(speed, delta);
        let input = Input::singleton();
        let key = |k| input.is_key_pressed(k);
        let axis = if Engine::singleton()
            .get_singleton("InputMap")
            .unwrap()
            .call("has_action", &["steer_left".to_variant()])
            .to::<bool>()
        {
            input.get_axis("steer_left", "steer_right") as f64
        } else {
            ((key(Key::D) || key(Key::RIGHT)) as i32 - (key(Key::A) || key(Key::LEFT)) as i32)
                as f64
        };
        if axis.abs() > 0.01 {
            steer = axis * self.compute_speed_steer_scale(speed);
        }
        b.set("steer_input", &steer.clamp(-1., 1.).to_variant());
        let a = RideRules::controls(
            delta,
            self._kb_throttle,
            self._kb_front_brake,
            self._kb_clutch,
            key(Key::W) || key(Key::UP),
            key(Key::S) || key(Key::DOWN),
            key(Key::SPACE),
            key(Key::SHIFT),
            self.hud_throttle,
            self.hud_front_brake,
            self.hud_rear_brake,
            self.hud_clutch_pulled,
        );
        self._kb_throttle = a[0];
        self._kb_front_brake = a[1];
        self._kb_clutch = a[2];
        for (i, name) in [
            "throttle_input",
            "front_brake_input",
            "rear_brake_input",
            "clutch_lever_input",
        ]
        .iter()
        .enumerate()
        {
            b.set(*name, &a[i + 3].to_variant());
        }
        b.set("horn_pressed", &(self.hud_horn || key(Key::H)).to_variant());
        b.set(
            "reverse_walk_input",
            &(self.hud_reverse_walk || key(Key::B)).to_variant(),
        );
        if let Ok(mut dt) = b.get("drivetrain").try_to::<Gd<Object>>() {
            let start = self.hud_self_start || key(Key::R);
            let _guard = self.base_mut();
            dt.call(
                "update_electric_starter",
                &[delta.to_variant(), start.to_variant(), a[3].to_variant()],
            );
        }
    }
    fn unhandled_key_input(&mut self, event: Gd<InputEvent>) {
        let Some(mut b) = self.bike_body.as_ref().filter(|b| b.is_instance_valid()).cloned() else {
            return;
        };
        let Ok(mut dt) = b.get("drivetrain").try_to::<Gd<Object>>() else {
            return;
        };
        if !event.is_class("InputEventKey") || !event.is_pressed() || event.is_echo() {
            return;
        }
        let k = event.get("keycode").to::<i32>();
        if k == Key::T.ord() {
            self.recenter_tilt();
            return;
        }
        if k == Key::M.ord() {
            self.cycle_control_mode();
            return;
        }
        let _guard = self.base_mut();
        match Key::try_from_ord(k) {
            Some(Key::E) => {
                dt.call("shift_up", &[]);
            }
            Some(Key::Q) => {
                dt.call("shift_down", &[]);
            }
            Some(Key::K) => {
                dt.call("unfold_kick_lever", &[true.to_variant()]);
                b.call("trigger_kick_start", &[0.85.to_variant()]);
            }
            Some(Key::I | Key::X) => {
                let (method, flag) = if k == Key::I.ord() {
                    ("set_ignition", "ignition_on")
                } else {
                    ("set_side_stand", "side_stand_down")
                };
                let v = !dt.get(flag).to::<bool>();
                dt.call(method, &[v.to_variant()]);
            }
            Some(Key::Z | Key::C) => {
                let (mut a, mut other) = ("left_indicator_on", "right_indicator_on");
                if k == Key::C.ord() {
                    std::mem::swap(&mut a, &mut other);
                }
                let on = !b.get(a).to::<bool>();
                b.set(a, &on.to_variant());
                if on {
                    b.set(other, &false.to_variant());
                }
            }
            Some(Key::P) => {
                let on = !b.get("headlight_high_beam").to::<bool>();
                b.set("headlight_high_beam", &on.to_variant());
            }
            _ => {}
        }
    }
}
