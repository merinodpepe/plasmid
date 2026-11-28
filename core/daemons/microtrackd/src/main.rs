//! microtrackd: publica el estado del escritorio por socket Unix (JSON por líneas).
//! Socket: $XDG_RUNTIME_DIR/plasmid/microtrackd.sock
//! Cliente: recibe una línea `{"ev":"state",...}` al conectar y otra en cada cambio.
//! Comandos aceptados (una línea JSON): {"cmd":"get"} | {"cmd":"ping"} |
//!   {"cmd":"usage","day":"YYYY-MM-DD"} | {"cmd":"usage_range","from":"..","to":".."}
//! Tiempo de pantalla: ~/.local/share/plasmid/usage.db (SQLite), 1 s de precisión, sin contar con reducir_idle (ver DECISIONS).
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

struct Shared {
    usage: Option<usage::Usage>,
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
    let shared = Arc::new(Mutex::new(Shared {
        usage: usage::Usage::open(&data_dir().join("usage.db")).map_err(|e| eprintln!("usage.db: {e}")).ok(),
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
            let rm = parse_reduce_motion(&std::fs::read_to_string(config_env_path()).unwrap_or_default());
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
    // Contador de tiempo de pantalla: 1 s por tick a la clase activa; vuelca a disco cada 30 s.
    {
        let sh = shared.clone();
        thread::spawn(move || {
            let mut n = 0u32;
            loop {
                thread::sleep(Duration::from_secs(1));
                let now = chrono::Local::now();
                let mut g = sh.lock().unwrap();
                let class = g.state.class.clone();
                let day = now.format("%Y-%m-%d").to_string();
                let hour = chrono::Timelike::hour(&now) as u8;
                if let Some(u) = g.usage.as_mut() {
                    u.tick(&day, hour, &class, 1);
                    n += 1;
                    if n >= 30 { n = 0; let _ = u.flush(); }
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
