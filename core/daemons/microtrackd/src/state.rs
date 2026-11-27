//! Estado publicado por microtrackd y lógica pura (testeable sin Hyprland).
use serde::{Deserialize, Serialize};
use serde_json::Value;

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, Default)]
pub struct Battery {
    pub present: bool,
    pub percent: u8,
    pub charging: bool,
    pub low: bool,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, Default)]
pub struct State {
    pub ev: String,
    pub class: String,
    pub title: String,
    pub workspace: i64,
    pub fullscreen: bool,
    /// Fracción 0..1 del monitor activo cubierta por ventanas.
    pub coverage: f64,
    pub covered: bool,
    pub battery: Battery,
    pub reduce_motion: bool,
    /// true => el fondo animado debe congelarse.
    pub freeze: bool,
}

pub const LOW_BATTERY: u8 = 20;
pub const COVER_THRESHOLD: f64 = 0.90;

impl State {
    pub fn recompute(&mut self) {
        self.ev = "state".into();
        self.covered = self.fullscreen || self.coverage >= COVER_THRESHOLD;
        self.battery.low = self.battery.present && !self.battery.charging && self.battery.percent <= LOW_BATTERY;
        self.freeze = self.covered || self.battery.low || self.reduce_motion;
    }
    pub fn to_line(&self) -> String {
        let mut s = serde_json::to_string(self).unwrap_or_else(|_| "{}".into());
        s.push('\n');
        s
    }
}

/// Evento de Hyprland socket2: "nombre>>datos".
pub fn parse_event(line: &str) -> Option<(&str, &str)> {
    line.trim_end().split_once(">>")
}

/// Ventanas visibles del workspace activo en el monitor activo -> fracción cubierta (suma de áreas, tope 1.0).
pub fn coverage(clients: &Value, monitors: &Value) -> f64 {
    let mons = match monitors.as_array() { Some(m) => m, None => return 0.0 };
    let mon = mons.iter().find(|m| m["focused"].as_bool().unwrap_or(false)).or_else(|| mons.first());
    let mon = match mon { Some(m) => m, None => return 0.0 };
    let ws = mon["activeWorkspace"]["id"].as_i64().unwrap_or(-1);
    let scale = mon["scale"].as_f64().unwrap_or(1.0).max(0.1);
    let mw = mon["width"].as_f64().unwrap_or(0.0) / scale;
    let mh = mon["height"].as_f64().unwrap_or(0.0) / scale;
    if mw <= 0.0 || mh <= 0.0 { return 0.0; }
    let total = mw * mh;
    let mut area = 0.0;
    if let Some(cs) = clients.as_array() {
        for c in cs {
            let on_ws = c["workspace"]["id"].as_i64() == Some(ws);
            let mapped = c["mapped"].as_bool().unwrap_or(true) && !c["hidden"].as_bool().unwrap_or(false);
            if on_ws && mapped {
                let w = c["size"][0].as_f64().unwrap_or(0.0);
                let h = c["size"][1].as_f64().unwrap_or(0.0);
                area += w * h;
            }
        }
    }
    (area / total).min(1.0)
}

/// Lee una batería de sysfs: (porcentaje, "Charging"/"Discharging"/...).
pub fn parse_battery(capacity: &str, status: &str) -> Option<Battery> {
    let percent: u8 = capacity.trim().parse().ok()?;
    let st = status.trim();
    Some(Battery { present: true, percent: percent.min(100), charging: st == "Charging" || st == "Full", low: false })
}

pub fn parse_reduce_motion(config_env: &str) -> bool {
    config_env.lines().any(|l| matches!(l.trim(), "REDUCE_MOTION=1" | "REDUCE_MOTION=true"))
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn event_parsing() {
        assert_eq!(parse_event("fullscreen>>1\n"), Some(("fullscreen", "1")));
        assert_eq!(parse_event("sin separador"), None);
    }
    #[test]
    fn freeze_rules() {
        let mut s = State::default();
        s.recompute();
        assert!(!s.freeze);
        s.fullscreen = true; s.recompute(); assert!(s.freeze && s.covered);
        s.fullscreen = false; s.coverage = 0.5; s.recompute(); assert!(!s.freeze);
        s.coverage = 0.95; s.recompute(); assert!(s.freeze);
        s.coverage = 0.0; s.battery = Battery { present: true, percent: 15, charging: false, low: false };
        s.recompute(); assert!(s.battery.low && s.freeze);
        s.battery.charging = true; s.recompute(); assert!(!s.freeze);
        s.reduce_motion = true; s.recompute(); assert!(s.freeze);
    }
    #[test]
    fn coverage_calc() {
        let mons = json!([{"focused":true,"width":2000,"height":1000,"scale":1.0,"activeWorkspace":{"id":2}}]);
        let cl = json!([
            {"workspace":{"id":2},"size":[1000,1000],"mapped":true,"hidden":false},
            {"workspace":{"id":3},"size":[2000,1000],"mapped":true,"hidden":false},
            {"workspace":{"id":2},"size":[500,1000],"mapped":false,"hidden":false}
        ]);
        assert!((coverage(&cl, &mons) - 0.5).abs() < 1e-9);
        assert_eq!(coverage(&json!([]), &mons), 0.0);
        assert_eq!(coverage(&cl, &json!([])), 0.0);
    }
    #[test]
    fn battery_and_motion() {
        let b = parse_battery("42\n", "Discharging\n").unwrap();
        assert!(b.present && !b.charging && b.percent == 42);
        assert!(parse_battery("x", "Full").is_none());
        assert!(parse_reduce_motion("A=1\nREDUCE_MOTION=1\n"));
        assert!(!parse_reduce_motion("REDUCE_MOTION=0\n"));
    }
    #[test]
    fn json_line() {
        let mut s = State::default(); s.recompute();
        let l = s.to_line();
        assert!(l.ends_with('\n') && l.contains("\"ev\":\"state\"") && l.contains("\"freeze\":false"));
    }
}
