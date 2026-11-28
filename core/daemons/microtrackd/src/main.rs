//! microtrackd: publica el estado del escritorio por socket Unix (JSON por líneas).
//! Socket: $XDG_RUNTIME_DIR/plasmid/microtrackd.sock
//! Cliente: recibe una línea `{"ev":"state",...}` al conectar y otra en cada cambio.
//! Comandos aceptados (una línea JSON): {"cmd":"get"} | {"cmd":"ping"} |
//!   {"cmd":"usage","day":"YYYY-MM-DD"} | {"cmd":"usage_range","from":"..","to":".."}
//!   {"cmd":"input_stats","range":"today|week"} | {"cmd":"heatmap","kind":"mouse|keys","range":"today|week"} | {"cmd":"purge"}
//! Métricas de teclado/ratón (solo contadores, ~/.local/share/plasmid/input.db): ver input.rs. `METRICS=off` las desactiva.
//! Tiempo de pantalla: ~/.local/share/plasmid/usage.db (SQLite), 1 s de precisión, sin contar con reducir_idle ni con inactividad de teclado/ratón (ver DECISIONS).
mod input;
mod state;
mod usage;

use state::*;
use std::io::{BufRead, BufReader, Write};
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::PathBuf;
use std::process::Command;
use std::sync::mpsc::{channel, RecvTimeoutError, Sender};
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::Duration;
use serde_json::json;

struct Shared {
    usage: Option<usage::Usage>,
    metrics: Option<input::Metrics>,
    metrics_on: bool,
    idle_secs: i64,
    state: State,
    clients: Vec<UnixStream>,
}

fn runtime_dir() -> PathBuf {
    std::env::var_os("XDG_RUNTIME_DIR").map(PathBuf::from).unwrap_or_else(|| PathBuf::from("/tmp"))
}

fn data_dir() -> PathBuf {
    let base = std::env::var_os("XDG_DATA_HOME").map(PathBuf::from)
        .or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".local/share")))
        .unwrap_or_else(|| PathBuf::from("."));
    base.join("plasmid")
}

fn config_env_path() -> PathBuf {
    let base = std::env::var_os("XDG_CONFIG_HOME").map(PathBuf::from)
        .or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".config")))
        .unwrap_or_else(|| PathBuf::from("."));
    base.join("plasmid/config.env")
}

fn hyprctl_json(args: &[&str]) -> Option<serde_json::Value> {
    let out = Command::new("hyprctl").arg("-j").args(args).output().ok()?;
    serde_json::from_slice(&out.stdout).ok()
}

/// Rellena en `s` lo que depende de Hyprland.
fn refresh_hypr(s: &mut State) {
    if let Some(w) = hyprctl_json(&["activewindow"]) {
        s.class = w["class"].as_str().unwrap_or("").to_string();
        s.title = w["title"].as_str().unwrap_or("").to_string();
    }
    if let Some(ws) = hyprctl_json(&["activeworkspace"]) {
        s.workspace = ws["id"].as_i64().unwrap_or(0);
        s.fullscreen = ws["hasfullscreen"].as_bool().unwrap_or(false);
    }
    let clients = hyprctl_json(&["clients"]).unwrap_or(serde_json::json!([]));
    let monitors = hyprctl_json(&["monitors"]).unwrap_or(serde_json::json!([]));
    s.coverage = coverage(&clients, &monitors);
}

fn read_battery() -> Battery {
    if let Ok(rd) = std::fs::read_dir("/sys/class/power_supply") {
        let mut names: Vec<_> = rd.flatten().map(|e| e.path()).filter(|p| {
            p.file_name().and_then(|n| n.to_str()).map(|n| n.starts_with("BAT")).unwrap_or(false)
        }).collect();
        names.sort();
        if let Some(p) = names.first() {
            let cap = std::fs::read_to_string(p.join("capacity")).unwrap_or_default();
            let st = std::fs::read_to_string(p.join("status")).unwrap_or_default();
            if let Some(b) = parse_battery(&cap, &st) { return b; }
        }
    }
    Battery::default()
}

fn read_cpu_temp() -> f64 {
    let mut vals: Vec<String> = Vec::new();
    for dir in ["/sys/class/hwmon", "/sys/class/thermal"] {
        if let Ok(rd) = std::fs::read_dir(dir) {
            for e in rd.flatten() {
                let p = e.path();
                if dir.ends_with("thermal") {
                    if let Ok(t) = std::fs::read_to_string(p.join("temp")) { vals.push(t); }
                } else if let Ok(rd2) = std::fs::read_dir(&p) {
                    for f in rd2.flatten() {
                        let n = f.file_name().to_string_lossy().to_string();
                        if n.starts_with("temp") && n.ends_with("_input") {
                            if let Ok(t) = std::fs::read_to_string(f.path()) { vals.push(t); }
                        }
                    }
                }
            }
        }
    }
    let refs: Vec<&str> = vals.iter().map(|s| s.as_str()).collect();
    max_temp_milli(&refs)
}

fn read_cpu_times() -> Option<(u64, u64)> {
    std::fs::read_to_string("/proc/stat").ok()?.lines().next().and_then(parse_cpu_times)
}

/// Aplica `f` al estado y difunde si cambió (ignorando el campo de ruido ev).
fn update(shared: &Arc<Mutex<Shared>>, f: impl FnOnce(&mut State)) {
    let mut g = shared.lock().unwrap();
    let before = g.state.clone();
    f(&mut g.state);
    g.state.recompute();
    if g.state != before {
        let line = g.state.to_line();
        g.clients.retain_mut(|c| c.write_all(line.as_bytes()).is_ok());
    }
}

fn hypr_events(tx: Sender<()>) {
    loop {
        let sig = std::env::var("HYPRLAND_INSTANCE_SIGNATURE").unwrap_or_default();
        let path = runtime_dir().join("hypr").join(&sig).join(".socket2.sock");
        if !sig.is_empty() {
            if let Ok(stream) = UnixStream::connect(&path) {
                for line in BufReader::new(stream).lines().map_while(Result::ok) {
                    if let Some((ev, _)) = parse_event(&line) {
                        if matches!(ev, "activewindow" | "activewindowv2" | "workspacev2" | "fullscreen"
                            | "openwindow" | "closewindow" | "movewindowv2" | "changefloatingmode"
                            | "focusedmonv2" | "resizewindow" | "monitoraddedv2" | "monitorremoved") {
                            let _ = tx.send(());
                        }
                    }
                }
            }
        }
        thread::sleep(Duration::from_secs(2)); // Hyprland aún no arrancó o se reinició
    }
}

fn today() -> String { chrono::Local::now().format("%Y-%m-%d").to_string() }

fn usage_reply(shared: &Arc<Mutex<Shared>>, f: impl FnOnce(&mut usage::Usage) -> rusqlite::Result<serde_json::Value>) -> String {
    let mut g = shared.lock().unwrap();
    match g.usage.as_mut().map(f) {
        Some(Ok(v)) => format!("{}\n", v),
        Some(Err(e)) => format!("{{\"ev\":\"error\",\"msg\":\"{}\"}}\n", e.to_string().replace('"', "'")),
        None => "{\"ev\":\"error\",\"msg\":\"sin base de datos\"}\n".to_string(),
    }
}

fn day_offset(days: i64) -> String {
    (chrono::Local::now().date_naive() + chrono::Duration::days(days)).format("%Y-%m-%d").to_string()
}

/// Respuesta a los comandos de métricas de entrada.
fn input_reply(shared: &Arc<Mutex<Shared>>, v: &serde_json::Value) -> String {
    let cmd = v["cmd"].as_str().unwrap_or("");
    let week = v["range"].as_str() == Some("week");
    let (from, to) = (if week { day_offset(-6) } else { today() }, today());
    let mut g = shared.lock().unwrap();
    let (on, status) = (g.metrics_on, g.state.input.clone());
    let ppm = g.state.ppm;
    let hint = if status == "sin-permiso" { input::HINT_PERMISSION } else { "" };
    let r = match g.metrics.as_mut() {
        None => return "{\"ev\":\"error\",\"msg\":\"sin base de datos\"}\n".to_string(),
        Some(m) => match cmd {
            "input_stats" => m.stats(&from, &to).map(|mut s| {
                s["ev"] = "input_stats".into(); s["range"] = (if week { "week" } else { "today" }).into();
                s["enabled"] = on.into(); s["status"] = status.into(); s["hint"] = hint.into();
                s["ppm"] = ppm.into(); s["wpm"] = (ppm / 5).into(); s
            }),
            "heatmap" => m.heatmap(if v["kind"].as_str() == Some("keys") { "keys" } else { "mouse" }, &from, &to).map(|mut s| {
                s["ev"] = "heatmap".into(); s["range"] = (if week { "week" } else { "today" }).into(); s
            }),
            _ => m.purge().map(|_| json!({"ev":"purged"})),
        },
    };
    match r {
        Ok(v) => format!("{}\n", v),
        Err(e) => format!("{{\"ev\":\"error\",\"msg\":\"{}\"}}\n", e.to_string().replace('"', "'")),
    }
}

fn client_thread(stream: UnixStream, shared: Arc<Mutex<Shared>>) {
    if let Ok(w) = stream.try_clone() {
        let mut w = w;
        let line = shared.lock().unwrap().state.to_line();
        if w.write_all(line.as_bytes()).is_err() { return; }
        shared.lock().unwrap().clients.push(w);
    }
    for line in BufReader::new(stream.try_clone().unwrap()).lines().map_while(Result::ok) {
        let v: serde_json::Value = serde_json::from_str(&line).unwrap_or_default();
        let mut w = match stream.try_clone() { Ok(w) => w, Err(_) => return };
        let reply = match v["cmd"].as_str() {
            Some("get") => shared.lock().unwrap().state.to_line(),
            Some("ping") => "{\"ev\":\"pong\"}\n".to_string(),
            Some("usage") => usage_reply(&shared, |u| {
                let day = v["day"].as_str().map(String::from).unwrap_or_else(today);
                u.day(&day)
            }),
            Some("usage_range") => usage_reply(&shared, |u| {
                let to = v["to"].as_str().map(String::from).unwrap_or_else(today);
                let from = v["from"].as_str().map(String::from).unwrap_or_else(|| to.clone());
                u.range(&from, &to)
            }),
            Some("input_stats") | Some("heatmap") | Some("purge") => input_reply(&shared, &v),
            _ => "{\"ev\":\"error\",\"msg\":\"cmd desconocido\"}\n".to_string(),
        };
        if w.write_all(reply.as_bytes()).is_err() { return; }
    }
}

fn main() {
    let dir = runtime_dir().join("plasmid");
    std::fs::create_dir_all(&dir).expect("no se pudo crear el directorio del socket");
    let sock = dir.join("microtrackd.sock");
    let _ = std::fs::remove_file(&sock);
    let listener = UnixListener::bind(&sock).expect("no se pudo abrir el socket");

    let mut init = State::default();
    init.battery = read_battery();
    init.reduce_motion = parse_reduce_motion(&std::fs::read_to_string(config_env_path()).unwrap_or_default());
    refresh_hypr(&mut init);
    init.recompute();
    let cfg0 = std::fs::read_to_string(config_env_path()).unwrap_or_default();
    let shared = Arc::new(Mutex::new(Shared {
        usage: usage::Usage::open(&data_dir().join("usage.db")).map_err(|e| eprintln!("usage.db: {e}")).ok(),
        metrics: input::Metrics::open(&data_dir().join("input.db")).map_err(|e| eprintln!("input.db: {e}")).ok(),
        metrics_on: input::parse_metrics_on(&cfg0), idle_secs: input::parse_idle_secs(&cfg0),
        state: init, clients: Vec::new() }));

    let (tx, rx) = channel::<()>();
    let tx2 = tx.clone();
    thread::spawn(move || hypr_events(tx2));

    // Sondeo lento de batería y reducir movimiento.
    {
        let sh = shared.clone();
        thread::spawn(move || {
            let mut prev = read_cpu_times().unwrap_or((0, 0));
            loop {
            let b = read_battery();
            let cfg = std::fs::read_to_string(config_env_path()).unwrap_or_default();
            let rm = parse_reduce_motion(&cfg);
            { let mut g = sh.lock().unwrap(); g.metrics_on = input::parse_metrics_on(&cfg); g.idle_secs = input::parse_idle_secs(&cfg); }
            let cur = read_cpu_times().unwrap_or(prev);
            let load = cpu_load(prev, cur);
            prev = cur;
            let temp = read_cpu_temp();
            let ram = parse_ram(&std::fs::read_to_string("/proc/meminfo").unwrap_or_default());
            update(&sh, |s| { s.battery = b; s.reduce_motion = rm; s.cpu_temp = temp.round(); s.cpu_load = load; s.ram = ram; });
            thread::sleep(Duration::from_secs(4));
            }
        });
    }
    // Métricas de entrada: hilo lector (evdev) -> canal -> contadores. Solo si METRICS no es off.
    {
        let (tx, rx) = channel::<input::Raw>();
        let sh = shared.clone();
        thread::spawn(move || {
            let mut src: Box<dyn input::InputSource> = Box::new(input::EvdevSource::default());
            loop {
                let on = sh.lock().unwrap().metrics_on;
                let st = if on { src.scan(&tx) } else { input::SourceStatus::NoDevices };
                {
                    let mut g = sh.lock().unwrap();
                    if let Some(m) = g.metrics.as_mut() { m.live = on && matches!(st, input::SourceStatus::Ok(_)); }
                }
                let code = if on { st.code() } else { "off" };
                if on && st == input::SourceStatus::NoPermission { eprintln!("microtrackd: {}", input::HINT_PERMISSION); }
                update(&sh, |s| s.input = code.to_string());
                thread::sleep(Duration::from_secs(10)); // hotplug
            }
        });
        let sh = shared.clone();
        thread::spawn(move || {
            for ev in rx {
                let mut g = sh.lock().unwrap();
                if !g.metrics_on { continue; }
                if let Some(m) = g.metrics.as_mut() { m.record(ev, &input::Stamp::now()); }
            }
        });
        // Muestreo del puntero en la rejilla gruesa (solo si se movió) con hyprctl.
        let sh = shared.clone();
        thread::spawn(move || loop {
            thread::sleep(Duration::from_millis(500));
            let moved = {
                let mut g = sh.lock().unwrap();
                let on = g.metrics_on;
                g.metrics.as_mut().map(|m| m.take_moved()).unwrap_or(false) && on
            };
            if !moved { continue; }
            let (Some(c), Some(ms)) = (hyprctl_json(&["cursorpos"]), hyprctl_json(&["monitors"])) else { continue };
            let mons: Vec<(f64, f64, f64, f64)> = ms.as_array().map(|a| a.iter().map(|m| {
                let sc = m["scale"].as_f64().unwrap_or(1.0).max(0.1);
                (m["x"].as_f64().unwrap_or(0.0), m["y"].as_f64().unwrap_or(0.0),
                 m["width"].as_f64().unwrap_or(0.0) / sc, m["height"].as_f64().unwrap_or(0.0) / sc)
            }).collect()).unwrap_or_default();
            if let Some((gx, gy)) = input::grid_cell(c["x"].as_f64().unwrap_or(-1.0), c["y"].as_f64().unwrap_or(-1.0), &mons) {
                if let Some(m) = sh.lock().unwrap().metrics.as_mut() { m.add_mouse_cell(&today(), gx, gy); }
            }
        });
    }
    // Contador de tiempo de pantalla: 1 s por tick a la clase activa (salvo inactividad de entrada); vuelca a disco cada 30 s.
    {
        let sh = shared.clone();
        thread::spawn(move || {
            let mut n = 0u32;
            loop {
                thread::sleep(Duration::from_secs(1));
                let now = chrono::Local::now();
                let (idle, ppm) = {
                    let mut g = sh.lock().unwrap();
                    let (on, lim) = (g.metrics_on, g.idle_secs);
                    match g.metrics.as_mut() {
                        Some(m) if on => (m.is_idle(now.timestamp(), lim), m.ppm(now.timestamp())),
                        _ => (false, 0),
                    }
                };
                let ppm5 = (ppm + 2) / 5 * 5;
                update(&sh, |s| { s.idle = idle; s.ppm = ppm5; });
                let mut g = sh.lock().unwrap();
                let class = g.state.class.clone();
                let day = now.format("%Y-%m-%d").to_string();
                let hour = chrono::Timelike::hour(&now) as u8;
                if let Some(u) = g.usage.as_mut() {
                    if !idle { u.tick(&day, hour, &class, 1); }
                }
                n += 1;
                if n >= 30 {
                    n = 0;
                    if let Some(u) = g.usage.as_mut() { let _ = u.flush(); }
                    if let Some(m) = g.metrics.as_mut() { let _ = m.flush(); }
                }
            }
        });
    }
    // Refresco de Hyprland con debounce de 60 ms.
    {
        let sh = shared.clone();
        thread::spawn(move || loop {
            match rx.recv_timeout(Duration::from_secs(30)) {
                Ok(()) => {
                    while rx.recv_timeout(Duration::from_millis(60)).is_ok() {}
                }
                Err(RecvTimeoutError::Timeout) => {}
                Err(RecvTimeoutError::Disconnected) => return,
            }
            let mut tmp = sh.lock().unwrap().state.clone();
            refresh_hypr(&mut tmp);
            update(&sh, |s| {
                s.class = tmp.class; s.title = tmp.title; s.workspace = tmp.workspace;
                s.fullscreen = tmp.fullscreen; s.coverage = tmp.coverage;
            });
        });
    }
    for conn in listener.incoming().flatten() {
        let sh = shared.clone();
        thread::spawn(move || client_thread(conn, sh));
    }
}
