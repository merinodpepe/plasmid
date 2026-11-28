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
    /// Temperatura de CPU en °C (0 si no hay sensor), carga 0..1, RAM usada 0..1.
    pub cpu_temp: f64,
    pub cpu_load: f64,
    pub ram: f64,
    /// Calor 0..1 derivado de cpu_temp (45 °C = 0, 85 °C = 1): tiñe el fuego del dragón.
    pub heat: f64,
    /// true => el fondo animado debe congelarse.
    pub freeze: bool,
    /// Pulsaciones por minuto (media móvil 60 s, redondeadas a 5) y inactividad de entrada.
    pub ppm: u32,
    pub idle: bool,
    /// Fuente de métricas: on | off | sin-permiso | sin-dispositivos (ver input.rs).
    pub input: String,
}

pub const LOW_BATTERY: u8 = 20;
pub const COVER_THRESHOLD: f64 = 0.90;

impl State {
    pub fn recompute(&mut self) {
        self.ev = "state".into();
        self.covered = self.fullscreen || self.coverage >= COVER_THRESHOLD;
        self.battery.low = self.battery.present && !self.battery.charging && self.battery.percent <= LOW_BATTERY;
        self.heat = heat_from_temp(self.cpu_temp);
        self.freeze = self.covered || self.battery.low || self.reduce_motion;
    }
    pub fn to_line(&self) -> String {
        let mut s = serde_json::to_string(self).unwrap_or_else(|_| "{}".into());
        s.push('\n');
        s
    }
}

/// Temperatura (°C) -> calor 0..1 (45 °C frío, 85 °C máximo), redondeado a 0.05 para no saturar de eventos.
pub fn heat_from_temp(t: f64) -> f64 {
    if t <= 0.0 { return 0.0; }
    (((t - 45.0) / 40.0).clamp(0.0, 1.0) * 20.0).round() / 20.0
}

/// Mayor temperatura (m°C -> °C) de una lista de lecturas de sysfs.
pub fn max_temp_milli(vals: &[&str]) -> f64 {
    vals.iter().filter_map(|v| v.trim().parse::<f64>().ok()).filter(|v| *v > 0.0 && *v < 150_000.0)
        .fold(0.0, f64::max) / 1000.0
}

/// Carga de CPU 0..1 entre dos lecturas de la línea `cpu ...` de /proc/stat.
pub fn parse_cpu_times(line: &str) -> Option<(u64, u64)> {
    let v: Vec<u64> = line.split_whitespace().skip(1).filter_map(|x| x.parse().ok()).collect();
    if v.len() < 5 { return None; }
    let idle = v[3] + v[4];
    Some((v.iter().sum(), idle))
}
pub fn cpu_load(prev: (u64, u64), cur: (u64, u64)) -> f64 {
    let dt = cur.0.saturating_sub(prev.0) as f64;
    if dt <= 0.0 { return 0.0; }
    let di = cur.1.saturating_sub(prev.1) as f64;
    (((1.0 - di / dt).clamp(0.0, 1.0)) * 20.0).round() / 20.0
}

/// RAM usada 0..1 a partir de /proc/meminfo.
pub fn parse_ram(meminfo: &str) -> f64 {
    let get = |k: &str| meminfo.lines().find(|l| l.starts_with(k))
        .and_then(|l| l.split_whitespace().nth(1)).and_then(|x| x.parse::<f64>().ok());
    match (get("MemTotal:"), get("MemAvailable:")) {
        (Some(t), Some(a)) if t > 0.0 => (((1.0 - a / t).clamp(0.0, 1.0)) * 20.0).round() / 20.0,
        _ => 0.0,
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

    #[test]
    fn heat_mapping() {
        assert_eq!(heat_from_temp(0.0), 0.0);
        assert_eq!(heat_from_temp(40.0), 0.0);
        assert_eq!(heat_from_temp(65.0), 0.5);
        assert_eq!(heat_from_temp(95.0), 1.0);
    }
    #[test]
    fn temps_load_ram() {
        assert_eq!(max_temp_milli(&["45000\n", "62000", "x", "0"]), 62.0);
        assert_eq!(max_temp_milli(&[]), 0.0);
        let a = parse_cpu_times("cpu  100 0 100 700 100 0 0 0").unwrap();
        let b = parse_cpu_times("cpu  200 0 200 800 100 0 0 0").unwrap();
        assert_eq!(cpu_load(a, b), 0.65);
        let m = "MemTotal: 1000 kB\nMemAvailable: 250 kB\n";
        assert_eq!(parse_ram(m), 0.75);
    }
    #[test]
    fn heat_in_state() {
        let mut s = State { cpu_temp: 85.0, ..Default::default() };
        s.recompute();
        assert_eq!(s.heat, 1.0);
    }
}
