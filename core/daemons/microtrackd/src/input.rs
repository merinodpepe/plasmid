//! Métricas de teclado y ratón: SOLO contadores (ver PRIVACIDAD en desk/docs/desk.md).
//!
//! Garantías de diseño:
//!  - Nunca se guarda un código de tecla, un texto ni una secuencia. `Raw::Key(code)` se convierte
//!    en el acto a una de 14 zonas fijas del teclado (fila x tercio) y el código se descarta.
//!  - El ratón se guarda como posición agregada en una rejilla gruesa de 48x27 celdas por día.
//!  - Todo lo demás son totales por minuto (teclas, clics, scroll, píxeles de ratón).
//!  - `METRICS=off` en ~/.config/plasmid/config.env lo desactiva; `{"cmd":"purge"}` borra todo.
use rusqlite::{params, Connection};
use serde_json::{json, Value};
use std::collections::{HashMap, HashSet, VecDeque};
use std::path::{Path, PathBuf};
use std::sync::mpsc::Sender;
use std::sync::{Arc, Mutex};
use std::thread;

pub const GRID_W: u8 = 48;
pub const GRID_H: u8 = 27;
/// Segundos sin entrada para considerar al usuario inactivo (configurable con IDLE_SECS=).
pub const DEFAULT_IDLE_SECS: i64 = 120;
/// Zonas fijas del teclado: 4 filas (números, QWERTY, ASDF, ZXCV) x 3 tercios, más espacio y otras.
pub const ZONES: [&str; 14] = [
    "fila1-izq", "fila1-cen", "fila1-der", "fila2-izq", "fila2-cen", "fila2-der",
    "fila3-izq", "fila3-cen", "fila3-der", "fila4-izq", "fila4-cen", "fila4-der", "espacio", "otras",
];

/// Evento ya anonimizado salvo `Key`, que `Metrics::record` reduce a zona al instante.
#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Raw {
    Key(u16),
    Click,
    Scroll(u32),
    /// Desplazamiento relativo del puntero en px (|dx|+|dy|).
    Rel(u32),
    /// El puntero se movió (también touchpads absolutos): dispara el muestreo de posición.
    Moved,
}

/// Código evdev -> zona (0..13). Los códigos de las filas son los de KEY_1.. / KEY_Q.. / KEY_A.. / KEY_Z..
pub fn zone_of(code: u16) -> usize {
    let (row, idx, len) = match code {
        2..=13 => (0, code - 2, 12),
        16..=27 => (1, code - 16, 12),
        30..=41 => (2, code - 30, 12),
        44..=53 => (3, code - 44, 10),
        57 => return 12,
        _ => return 13,
    };
    row * 3 + (idx as usize * 3 / len)
}

#[derive(Debug, Clone)]
pub struct Stamp { pub ts: i64, pub day: String, pub hour: u8, pub minute: u8 }

impl Stamp {
    pub fn now() -> Self {
        use chrono::Timelike;
        let n = chrono::Local::now();
        Stamp { ts: n.timestamp(), day: n.format("%Y-%m-%d").to_string(), hour: n.hour() as u8, minute: n.minute() as u8 }
    }
}

pub struct Metrics {
    db: Connection,
    minute: HashMap<(String, u8, u8), [u32; 4]>,
    heat_m: HashMap<(String, u8, u8), u32>,
    heat_k: HashMap<(String, usize), u32>,
    /// Instantes (s) de las pulsaciones de los últimos 60 s.
    window: VecDeque<i64>,
    last_input: i64,
    /// true cuando hay al menos un dispositivo leyéndose: solo entonces tiene sentido `idle`.
    pub live: bool,
    moved: bool,
}

impl Metrics {
    pub fn open(path: &Path) -> rusqlite::Result<Self> {
        if let Some(p) = path.parent() { let _ = std::fs::create_dir_all(p); }
        Self::from_conn(Connection::open(path)?, chrono::Local::now().timestamp())
    }
    pub fn from_conn(db: Connection, now: i64) -> rusqlite::Result<Self> {
        db.execute_batch(
            "CREATE TABLE IF NOT EXISTS input_minute(day TEXT NOT NULL, hour INTEGER NOT NULL, minute INTEGER NOT NULL,
               keys INTEGER NOT NULL, clicks INTEGER NOT NULL, scroll INTEGER NOT NULL, mouse_px INTEGER NOT NULL,
               PRIMARY KEY(day,hour,minute));
             CREATE TABLE IF NOT EXISTS heat_mouse(day TEXT NOT NULL, gx INTEGER NOT NULL, gy INTEGER NOT NULL,
               n INTEGER NOT NULL, PRIMARY KEY(day,gx,gy));
             CREATE TABLE IF NOT EXISTS heat_keys(day TEXT NOT NULL, zone TEXT NOT NULL, n INTEGER NOT NULL,
               PRIMARY KEY(day,zone));",
        )?;
        Ok(Self { db, minute: HashMap::new(), heat_m: HashMap::new(), heat_k: HashMap::new(),
                  window: VecDeque::new(), last_input: now, live: false, moved: false })
    }

    pub fn record(&mut self, ev: Raw, st: &Stamp) {
        let key = (st.day.clone(), st.hour, st.minute);
        let m = self.minute.entry(key).or_insert([0; 4]);
        match ev {
            Raw::Key(code) => {
                m[0] += 1;
                *self.heat_k.entry((st.day.clone(), zone_of(code))).or_insert(0) += 1;
                self.window.push_back(st.ts);
            }
            Raw::Click => m[1] += 1,
            Raw::Scroll(n) => m[2] = m[2].saturating_add(n),
            Raw::Rel(px) => { m[3] = m[3].saturating_add(px); self.moved = true; }
            Raw::Moved => self.moved = true,
        }
        self.last_input = st.ts;
    }
    /// Suma una muestra de posición del puntero (celda de la rejilla gruesa).
    pub fn add_mouse_cell(&mut self, day: &str, gx: u8, gy: u8) {
        if gx < GRID_W && gy < GRID_H { *self.heat_m.entry((day.to_string(), gx, gy)).or_insert(0) += 1; }
    }
    /// true si el puntero se movió desde la última llamada.
    pub fn take_moved(&mut self) -> bool { std::mem::take(&mut self.moved) }

    /// Pulsaciones por minuto: media móvil de los últimos 60 s.
    pub fn ppm(&mut self, now: i64) -> u32 {
        while self.window.front().is_some_and(|&t| now - t >= 60) { self.window.pop_front(); }
        self.window.len() as u32
    }
    pub fn is_idle(&self, now: i64, limit: i64) -> bool { self.live && now - self.last_input >= limit }

    pub fn flush(&mut self) -> rusqlite::Result<()> {
        if self.minute.is_empty() && self.heat_m.is_empty() && self.heat_k.is_empty() { return Ok(()); }
        let tx = self.db.transaction()?;
        for ((d, h, mi), v) in self.minute.drain() {
            if v == [0; 4] { continue; }
            tx.execute(
                "INSERT INTO input_minute(day,hour,minute,keys,clicks,scroll,mouse_px) VALUES(?1,?2,?3,?4,?5,?6,?7)
                 ON CONFLICT(day,hour,minute) DO UPDATE SET keys=keys+excluded.keys, clicks=clicks+excluded.clicks,
                   scroll=scroll+excluded.scroll, mouse_px=mouse_px+excluded.mouse_px",
                params![d, h, mi, v[0], v[1], v[2], v[3]])?;
        }
        for ((d, x, y), n) in self.heat_m.drain() {
            tx.execute("INSERT INTO heat_mouse(day,gx,gy,n) VALUES(?1,?2,?3,?4)
                        ON CONFLICT(day,gx,gy) DO UPDATE SET n=n+excluded.n", params![d, x, y, n])?;
        }
        for ((d, z), n) in self.heat_k.drain() {
            tx.execute("INSERT INTO heat_keys(day,zone,n) VALUES(?1,?2,?3)
                        ON CONFLICT(day,zone) DO UPDATE SET n=n+excluded.n", params![d, ZONES[z], n])?;
        }
        tx.commit()
    }

    /// Borra TODOS los datos (también los pendientes en memoria) y compacta el fichero.
    pub fn purge(&mut self) -> rusqlite::Result<()> {
        self.minute.clear(); self.heat_m.clear(); self.heat_k.clear(); self.window.clear();
        self.db.execute_batch("DELETE FROM input_minute; DELETE FROM heat_mouse; DELETE FROM heat_keys; VACUUM;")
    }

    /// Estadísticas entre dos días ISO (inclusive). `hours` es el desglose por hora de `to`.
    pub fn stats(&mut self, from: &str, to: &str) -> rusqlite::Result<Value> {
        self.flush()?;
        let (keys, clicks, scroll, px, peak): (i64, i64, i64, i64, i64) = self.db.query_row(
            "SELECT COALESCE(SUM(keys),0),COALESCE(SUM(clicks),0),COALESCE(SUM(scroll),0),COALESCE(SUM(mouse_px),0),COALESCE(MAX(keys),0)
             FROM input_minute WHERE day>=?1 AND day<=?2", [from, to], |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?, r.get(3)?, r.get(4)?)))?;
        let mut hours = vec![json!({"keys":0,"clicks":0,"scroll":0}); 24];
        let mut st = self.db.prepare("SELECT hour,SUM(keys),SUM(clicks),SUM(scroll) FROM input_minute WHERE day=?1 GROUP BY hour")?;
        for (h, k, c, s) in st.query_map([to], |r| Ok((r.get::<_, usize>(0)?, r.get::<_, i64>(1)?, r.get::<_, i64>(2)?, r.get::<_, i64>(3)?)))?.flatten() {
            if h < 24 { hours[h] = json!({"keys":k,"clicks":c,"scroll":s}); }
        }
        let mut st = self.db.prepare("SELECT day,SUM(keys),SUM(clicks),SUM(scroll),SUM(mouse_px) FROM input_minute WHERE day>=?1 AND day<=?2 GROUP BY day ORDER BY day")?;
        let days: Vec<Value> = st.query_map([from, to], |r| Ok(json!({"day":r.get::<_, String>(0)?,"keys":r.get::<_, i64>(1)?,
            "clicks":r.get::<_, i64>(2)?,"scroll":r.get::<_, i64>(3)?,"mouse_px":r.get::<_, i64>(4)?})))?.flatten().collect();
        Ok(json!({"from":from,"to":to,"keys":keys,"clicks":clicks,"scroll":scroll,"mouse_px":px,
                  "wpm_peak":peak / 5,"ppm_peak":peak,"hours":hours,"days":days}))
    }

    pub fn heatmap(&mut self, kind: &str, from: &str, to: &str) -> rusqlite::Result<Value> {
        self.flush()?;
        if kind == "keys" {
            let mut st = self.db.prepare("SELECT zone,SUM(n) FROM heat_keys WHERE day>=?1 AND day<=?2 GROUP BY zone")?;
            let got: HashMap<String, i64> = st.query_map([from, to], |r| Ok((r.get::<_, String>(0)?, r.get::<_, i64>(1)?)))?.flatten().collect();
            let zones: Vec<Value> = ZONES.iter().map(|z| json!({"zone":z,"n":got.get(*z).copied().unwrap_or(0)})).collect();
            let max = zones.iter().filter_map(|z| z["n"].as_i64()).max().unwrap_or(0);
            return Ok(json!({"kind":"keys","from":from,"to":to,"max":max,"zones":zones}));
        }
        let mut st = self.db.prepare("SELECT gx,gy,SUM(n) FROM heat_mouse WHERE day>=?1 AND day<=?2 GROUP BY gx,gy")?;
        let cells: Vec<Value> = st.query_map([from, to], |r| Ok(json!([r.get::<_, i64>(0)?, r.get::<_, i64>(1)?, r.get::<_, i64>(2)?])))?.flatten().collect();
        let max = cells.iter().filter_map(|c| c[2].as_i64()).max().unwrap_or(0);
        Ok(json!({"kind":"mouse","from":from,"to":to,"gx":GRID_W,"gy":GRID_H,"max":max,"cells":cells}))
    }
}

/// Celda de la rejilla para una posición global, dados los monitores (x, y, ancho, alto lógicos).
pub fn grid_cell(px: f64, py: f64, mons: &[(f64, f64, f64, f64)]) -> Option<(u8, u8)> {
    let (mx, my, w, h) = *mons.iter().find(|(x, y, w, h)| px >= *x && px < x + w && py >= *y && py < y + h)?;
    let gx = (((px - mx) / w) * GRID_W as f64) as u8;
    let gy = (((py - my) / h) * GRID_H as f64) as u8;
    Some((gx.min(GRID_W - 1), gy.min(GRID_H - 1)))
}

/// `METRICS=off` (o 0/false) en config.env.
pub fn parse_metrics_on(config_env: &str) -> bool {
    !config_env.lines().any(|l| matches!(l.trim(), "METRICS=off" | "METRICS=0" | "METRICS=false" | "METRICS=\"off\""))
}
pub fn parse_idle_secs(config_env: &str) -> i64 {
    config_env.lines().filter_map(|l| l.trim().strip_prefix("IDLE_SECS=")).filter_map(|v| v.trim().parse::<i64>().ok())
        .next_back().filter(|n| (10..=3600).contains(n)).unwrap_or(DEFAULT_IDLE_SECS)
}

// ── fuentes de eventos ──────────────────────────────────────────────────────

#[derive(Debug, Clone, PartialEq)]
pub enum SourceStatus {
    /// n dispositivos leyéndose.
    Ok(usize),
    NoPermission,
    NoDevices,
}
impl SourceStatus {
    pub fn code(&self) -> &'static str {
        match self { SourceStatus::Ok(_) => "on", SourceStatus::NoPermission => "sin-permiso", SourceStatus::NoDevices => "sin-dispositivos" }
    }
}
pub const HINT_PERMISSION: &str = "sin permiso para /dev/input: añade tu usuario al grupo input (sudo usermod -aG input $USER) y reinicia la sesión; alternativa: libinput debug-events";

/// Fuente de eventos. `scan` se llama periódicamente (hotplug) y envía `Raw` por `tx` desde sus propios hilos.
pub trait InputSource: Send {
    fn scan(&mut self, tx: &Sender<Raw>) -> SourceStatus;
}

/// Fuente sintética (tests): emite los eventos una sola vez.
pub struct VecSource(pub Vec<Raw>);
impl InputSource for VecSource {
    fn scan(&mut self, tx: &Sender<Raw>) -> SourceStatus {
        for e in self.0.drain(..) { let _ = tx.send(e); }
        SourceStatus::Ok(1)
    }
}

/// Lee /dev/input/event* con evdev. No usa EVIOCGRAB: nunca intercepta ni altera la entrada.
#[derive(Default)]
pub struct EvdevSource { open: Arc<Mutex<HashSet<PathBuf>>> }

impl InputSource for EvdevSource {
    fn scan(&mut self, tx: &Sender<Raw>) -> SourceStatus {
        use evdev::{AbsoluteAxisCode, Device, KeyCode, RelativeAxisCode};
        let mut denied = false;
        if let Ok(rd) = std::fs::read_dir("/dev/input") {
            for e in rd.flatten() {
                let path = e.path();
                let ok_name = path.file_name().and_then(|n| n.to_str()).is_some_and(|n| n.starts_with("event"));
                if !ok_name || self.open.lock().unwrap().contains(&path) { continue; }
                let dev = match Device::open(&path) {
                    Ok(d) => d,
                    Err(err) => { if err.kind() == std::io::ErrorKind::PermissionDenied { denied = true; } continue; }
                };
                let useful = dev.supported_keys().is_some_and(|k| k.contains(KeyCode::KEY_A) || k.contains(KeyCode::BTN_LEFT))
                    || dev.supported_relative_axes().is_some_and(|r| r.contains(RelativeAxisCode::REL_X))
                    || dev.supported_absolute_axes().is_some_and(|a| a.contains(AbsoluteAxisCode::ABS_X));
                if !useful { continue; }
                self.open.lock().unwrap().insert(path.clone());
                let (tx, open) = (tx.clone(), self.open.clone());
                thread::spawn(move || { read_device(dev, &tx); open.lock().unwrap().remove(&path); });
            }
        }
        let n = self.open.lock().unwrap().len();
        if n > 0 { SourceStatus::Ok(n) } else if denied { SourceStatus::NoPermission } else { SourceStatus::NoDevices }
    }
}

fn read_device(mut dev: evdev::Device, tx: &Sender<Raw>) {
    use evdev::EventType;
    loop {
        let evs = match dev.fetch_events() { Ok(e) => e, Err(_) => return }; // dispositivo desconectado
        for ev in evs {
            if let Some(raw) = map_event(ev.event_type() == EventType::KEY, ev.event_type() == EventType::RELATIVE,
                                        ev.event_type() == EventType::ABSOLUTE, ev.code(), ev.value()) {
                if tx.send(raw).is_err() { return; }
            }
        }
    }
}

/// Traduce un evento evdev crudo (tipo, código, valor). Pura, para tests.
pub fn map_event(is_key: bool, is_rel: bool, is_abs: bool, code: u16, value: i32) -> Option<Raw> {
    if is_key && value == 1 { // solo pulsaciones: sin autorepetición ni soltar
        return match code { 272..=274 => Some(Raw::Click), 1..=255 => Some(Raw::Key(code)), _ => None };
    }
    if is_rel {
        return match code {
            0 | 1 => Some(Raw::Rel(value.unsigned_abs())), // REL_X / REL_Y
            6 | 8 => Some(Raw::Scroll(value.unsigned_abs())), // REL_HWHEEL / REL_WHEEL
            _ => None,
        };
    }
    if is_abs && (code == 0 || code == 1) { return Some(Raw::Moved); }
    None
}

#[cfg(test)]
mod tests {
    use super::*;
    fn mem() -> Metrics { Metrics::from_conn(Connection::open_in_memory().unwrap(), 1000).unwrap() }
    fn st(ts: i64, minute: u8) -> Stamp { Stamp { ts, day: "2026-11-28".into(), hour: 10, minute } }

    fn drain(src: &mut dyn InputSource) -> Vec<Raw> {
        let (tx, rx) = std::sync::mpsc::channel();
        src.scan(&tx);
        drop(tx);
        rx.iter().collect()
    }

    #[test]
    fn synthetic_source_to_counters() {
        let mut src = VecSource(vec![Raw::Key(30), Raw::Key(31), Raw::Key(57), Raw::Click, Raw::Scroll(3), Raw::Rel(40), Raw::Rel(10)]);
        let mut m = mem();
        for e in drain(&mut src) { m.record(e, &st(1000, 5)); }
        let s = m.stats("2026-11-28", "2026-11-28").unwrap();
        assert_eq!((s["keys"].as_i64(), s["clicks"].as_i64(), s["scroll"].as_i64(), s["mouse_px"].as_i64()),
                   (Some(3), Some(1), Some(3), Some(50)));
        assert_eq!(s["hours"][10]["keys"], 3);
        assert_eq!(s["wpm_peak"], 0); // 3 teclas/min / 5
    }
    #[test]
    fn ppm_moving_average_and_peak() {
        let mut m = mem();
        for i in 0..100 { m.record(Raw::Key(30), &st(1000 + i / 4, 0)); } // 100 teclas en 25 s
        assert_eq!(m.ppm(1025), 100);
        assert_eq!(m.ppm(1050), 100 - 0); // 1050-1024 < 60: todo dentro de la ventana
        assert_eq!(m.ppm(1100), 0);        // 75 s después: fuera de ventana
        let s = m.stats("2026-11-28", "2026-11-28").unwrap();
        assert_eq!(s["ppm_peak"], 100);
        assert_eq!(s["wpm_peak"], 20); // 100/5
    }
    #[test]
    fn idle_only_when_live() {
        let mut m = mem();
        assert!(!m.is_idle(5000, 120)); // sin fuente: nunca inactivo
        m.live = true;
        assert!(m.is_idle(5000, 120));
        m.record(Raw::Click, &st(4950, 0));
        assert!(!m.is_idle(5000, 120));
        assert!(m.is_idle(5100, 120));
    }
    #[test]
    fn zones_are_coarse_and_complete() {
        assert_eq!(zone_of(2), 0); assert_eq!(zone_of(13), 2);
        assert_eq!(zone_of(16), 3); assert_eq!(zone_of(30), 6); assert_eq!(zone_of(53), 11);
        assert_eq!(zone_of(57), 12); assert_eq!(zone_of(1), 13); assert_eq!(zone_of(200), 13);
        for c in 0..800u16 { assert!(zone_of(c) < ZONES.len()); }
        // muchas teclas distintas comparten zona: no hay forma de recuperar la tecla
        let z: HashSet<usize> = (30..=41).map(zone_of).collect();
        assert_eq!(z.len(), 3);
    }
    #[test]
    fn heatmaps_aggregate() {
        let mut m = mem();
        for c in [16u16, 17, 18, 57] { m.record(Raw::Key(c), &st(1000, 0)); }
        m.add_mouse_cell("2026-11-28", 3, 4); m.add_mouse_cell("2026-11-28", 3, 4); m.add_mouse_cell("2026-11-28", 99, 0);
        let k = m.heatmap("keys", "2026-11-28", "2026-11-28").unwrap();
        assert_eq!(k["zones"][3]["n"], 3);
        assert_eq!(k["zones"][12]["n"], 1);
        assert_eq!(k["max"], 3);
        let h = m.heatmap("mouse", "2026-11-28", "2026-11-28").unwrap();
        assert_eq!(h["cells"].as_array().unwrap().len(), 1);
        assert_eq!(h["cells"][0], json!([3, 4, 2]));
    }
    #[test]
    fn purge_deletes_everything() {
        let mut m = mem();
        m.record(Raw::Key(30), &st(1000, 0)); m.add_mouse_cell("2026-11-28", 1, 1);
        m.flush().unwrap();
        m.record(Raw::Key(31), &st(1001, 0)); // pendiente en memoria
        m.purge().unwrap();
        let s = m.stats("2026-11-28", "2026-11-28").unwrap();
        assert_eq!(s["keys"], 0);
        assert_eq!(m.heatmap("mouse", "2026-11-28", "2026-11-28").unwrap()["cells"].as_array().unwrap().len(), 0);
        assert_eq!(m.ppm(1002), 0);
    }
    #[test]
    fn schema_has_no_keycodes_or_text() {
        let mut m = mem();
        for c in 0..800u16 { m.record(Raw::Key(c), &st(1000, 0)); }
        m.record(Raw::Click, &st(1000, 0));
        m.flush().unwrap();
        let tables: Vec<String> = m.db.prepare("SELECT name FROM sqlite_master WHERE type='table' ORDER BY name").unwrap()
            .query_map([], |r| r.get(0)).unwrap().flatten().collect();
        assert_eq!(tables, ["heat_keys", "heat_mouse", "input_minute"]);
        let allowed = ["day", "hour", "minute", "keys", "clicks", "scroll", "mouse_px", "gx", "gy", "n", "zone"];
        for t in &tables {
            let mut st = m.db.prepare(&format!("SELECT name,type FROM pragma_table_info('{t}')")).unwrap();
            for (name, ty) in st.query_map([], |r| Ok((r.get::<_, String>(0)?, r.get::<_, String>(1)?))).unwrap().flatten() {
                assert!(allowed.contains(&name.as_str()), "columna no permitida {t}.{name}");
                assert!(["day", "zone"].contains(&name.as_str()) == (ty == "TEXT"), "tipo inesperado {t}.{name}");
            }
        }
        // los únicos textos en heat_keys son nombres de zona fijos; ningún valor identifica una tecla
        let zs: Vec<String> = m.db.prepare("SELECT zone FROM heat_keys").unwrap().query_map([], |r| r.get(0)).unwrap().flatten().collect();
        assert!(!zs.is_empty() && zs.iter().all(|z| ZONES.contains(&z.as_str())));
        let rows: i64 = m.db.query_row("SELECT COUNT(*) FROM heat_keys", [], |r| r.get(0)).unwrap();
        assert!(rows <= ZONES.len() as i64);
    }
    #[test]
    fn evdev_mapping() {
        assert_eq!(map_event(true, false, false, 30, 1), Some(Raw::Key(30)));
        assert_eq!(map_event(true, false, false, 30, 2), None); // autorepetición
        assert_eq!(map_event(true, false, false, 30, 0), None); // soltar
        assert_eq!(map_event(true, false, false, 272, 1), Some(Raw::Click));
        assert_eq!(map_event(true, false, false, 330, 1), None); // BTN_TOUCH
        assert_eq!(map_event(false, true, false, 0, -7), Some(Raw::Rel(7)));
        assert_eq!(map_event(false, true, false, 8, -1), Some(Raw::Scroll(1)));
        assert_eq!(map_event(false, false, true, 0, 500), Some(Raw::Moved));
    }
    #[test]
    fn grid_and_config() {
        let mons = [(0.0, 0.0, 1920.0, 1080.0), (1920.0, 0.0, 1280.0, 720.0)];
        assert_eq!(grid_cell(0.0, 0.0, &mons), Some((0, 0)));
        assert_eq!(grid_cell(1919.0, 1079.0, &mons), Some((47, 26)));
        assert_eq!(grid_cell(1920.0 + 640.0, 360.0, &mons), Some((24, 13)));
        assert_eq!(grid_cell(5000.0, 0.0, &mons), None);
        assert!(parse_metrics_on("A=1\n"));
        assert!(!parse_metrics_on("A=1\nMETRICS=off\n"));
        assert!(!parse_metrics_on(" METRICS=0 "));
        assert_eq!(parse_idle_secs("IDLE_SECS=30\n"), 30);
        assert_eq!(parse_idle_secs("IDLE_SECS=1\n"), DEFAULT_IDLE_SECS);
        assert_eq!(parse_idle_secs(""), DEFAULT_IDLE_SECS);
    }
}
