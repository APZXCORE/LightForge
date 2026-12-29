#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]
//! LIGHTFORGE HOST: starts and watches the bundled server and relays requests to its loopback API.
//! The admin key stays in this process and never reaches the web view.
use lightforge_server::{config::{self, Config}, log::now_ms, room::secret, store};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::{fs, os::windows::process::CommandExt, path::{Path, PathBuf}, process::{Child, Command, Stdio}, sync::Mutex, time::{Duration, Instant}};
use tauri::{menu::{Menu, MenuItem}, tray::TrayIconBuilder, AppHandle, Manager, State, WindowEvent};
use tauri_plugin_autostart::ManagerExt;

const NO_WINDOW: u32 = 0x0800_0000;
const RULE: &str = "LIGHTFORGE server";
type Res<T = ()> = Result<T, String>;
fn say(e: impl std::fmt::Display) -> String { e.to_string() }

#[derive(Default)]
struct Run { child: Option<Child>, port: u16, key: String, run: u32, message: Option<String>, crashes: Vec<Instant> }
struct Host { run: Mutex<Run>, data: PathBuf, docs: PathBuf, http: ureq::Agent }

#[derive(Serialize, Deserialize, Clone)]
#[serde(default)]
struct Prefs { auto_start: bool, launch_at_login: bool, close_to_tray: bool, theme: String }
impl Default for Prefs { fn default() -> Self { Self { auto_start: false, launch_at_login: false, close_to_tray: false, theme: "aurora".into() } } }

/// Writes beside the target first, so a crash never leaves half a file.
fn write(path: &Path, s: &str) -> Res { let t = path.with_extension("tmp"); fs::write(&t, s).map_err(say)?; fs::rename(&t, path).map_err(say) }
impl Host {
    fn cfg(&self) -> PathBuf { self.data.join("config.json") }
    fn prefs(&self) -> Prefs { fs::read_to_string(self.data.join("host.json")).ok().and_then(|s| serde_json::from_str(&s).ok()).unwrap_or_default() }
    fn profile(&self, name: &str) -> Res<PathBuf> {
        let ok = !name.is_empty() && name.len() <= 64 && name.chars().all(|c| c.is_alphanumeric() || " -_".contains(c)) && name.trim() == name;
        if ok { Ok(self.data.join("profiles").join(format!("{name}.json"))) } else { Err("Use letters, numbers, spaces and dashes for the name.".into()) }
    }
    fn call(&self, method: &str, path: &str, body: Value) -> Res<Value> {
        let (port, key) = { let r = self.run.lock().unwrap(); if r.child.is_none() { return Err("The server is not running.".into()); } (r.port, r.key.clone()) };
        let req = ureq::http::Request::builder().method(method).uri(format!("http://127.0.0.1:{port}{path}")).header("Authorization", format!("Bearer {key}")).header("Content-Type", "application/json").body(body.to_string()).map_err(say)?;
        let mut r = self.http.run(req).map_err(|_| "The server is not responding.".to_string())?;
        let ok = r.status().is_success();
        let v: Value = r.body_mut().read_json().unwrap_or(Value::Null);
        if ok { Ok(v) } else { Err(v["error"].as_str().unwrap_or("The server refused that.").into()) }
    }
    fn launch(&self, r: &mut Run) -> Res {
        let cfg = config::load(&self.cfg()).map_err(say)?;
        let exe = std::env::current_exe().map_err(say)?.with_file_name("lightforge-server.exe");
        r.key = secret(24);
        r.port = cfg.port;
        let child = Command::new(&exe).arg("--data").arg(&self.data).arg("--with-parent").env("LIGHTFORGE_ADMIN_KEY", &r.key)
            .stdin(Stdio::piped()).stdout(Stdio::null()).stderr(Stdio::null()).creation_flags(NO_WINDOW).spawn().map_err(|e| format!("The server program could not be started: {e}"))?;
        r.child = Some(child);
        r.run += 1;
        Ok(())
    }
    fn start(&self) -> Res {
        { let mut r = self.run.lock().unwrap(); if r.child.is_some() { return Ok(()); } r.message = None; r.crashes.clear(); self.launch(&mut r)?; }
        for _ in 0..50 {
            std::thread::sleep(Duration::from_millis(100));
            if self.call("GET", "/admin/status", Value::Null).is_ok() { return Ok(()); }
            let mut r = self.run.lock().unwrap();
            match r.child.as_mut().map(|c| c.try_wait()) {
                Some(Ok(Some(s))) => { r.child = None; return Err(if s.code() == Some(3) { "That port is already in use. Pick another in Configuration.".into() } else { "The server closed as soon as it started. Check Configuration.".into() }); }
                None => return Err("The server closed as soon as it started.".into()),
                _ => {}
            }
        }
        self.stop();
        Err("The server did not become ready.".into())
    }
    fn stop(&self) {
        let _ = self.call("POST", "/admin/shutdown", json!({}));
        let Some(mut c) = self.run.lock().unwrap().child.take() else { return };
        drop(c.stdin.take());
        for _ in 0..60 { if matches!(c.try_wait(), Ok(Some(_))) { return; } std::thread::sleep(Duration::from_millis(100)); }
        let _ = c.kill();
        let _ = c.wait();
    }
    /// Restarts after a crash, but gives up after three in five minutes.
    fn watch(&self) {
        let mut r = self.run.lock().unwrap();
        if !matches!(r.child.as_mut().map(|c| c.try_wait()), Some(Ok(Some(_)))) { return; }
        r.child = None;
        r.crashes.retain(|t| t.elapsed() < Duration::from_secs(300));
        if r.crashes.len() >= 3 { r.message = Some("It crashed repeatedly, so automatic restart is off. Start it again when you are ready.".into()); return; }
        r.crashes.push(Instant::now());
        r.message = Some("The server closed unexpectedly and was restarted. Players need to join again.".into());
        if let Err(e) = self.launch(&mut r) { r.message = Some(e); }
    }
}

type H<'a> = State<'a, Host>;
#[tauri::command(async)] fn server_start(h: H) -> Res { h.start() }
#[tauri::command(async)] fn server_stop(h: H) { h.stop() }
#[tauri::command(async)] fn server_state(h: H) -> Value { let r = h.run.lock().unwrap(); json!({"running": r.child.is_some(), "run": r.run, "message": r.message}) }
#[tauri::command(async)] fn server_api(h: H, method: String, path: String, body: Value) -> Res<Value> { if path.starts_with("/admin/") { h.call(&method, &path, body) } else { Err("Unknown request.".into()) } }
#[tauri::command(async)] fn invite(h: H, room: String) -> Res<Value> {
    let mut v = h.call("POST", &format!("/admin/rooms/{room}/invite"), json!({}))?;
    let q = qrcode::QrCode::new(v["link"].as_str().unwrap_or("")).map_err(say)?;
    v["svg"] = q.render::<qrcode::render::svg::Color>().min_dimensions(240, 240).dark_color(qrcode::render::svg::Color("#070405")).build().into();
    Ok(v)
}
#[tauri::command(async)] fn map_layouts() -> Value { lightforge_protocol::Map::ALL.iter().map(|&m| (json!(m).as_str().unwrap().to_string(), json!(lightforge_sim::data::map(m).walls))).collect::<serde_json::Map<_, _>>().into() }
#[tauri::command(async)] fn config_get(h: H) -> Res<Config> { config::load(&h.cfg()).map_err(say) }
#[tauri::command(async)] fn config_set(h: H, config: Config) -> Res {
    config.room.check()?;
    if config.port < 1024 { return Err("Choose a game port from 1024 to 65535.".into()); }
    if config.name.trim().is_empty() { return Err("Give the server a name.".into()); }
    write(&h.cfg(), &serde_json::to_string_pretty(&config).map_err(say)?)
}
#[tauri::command(async)] fn prefs_get(h: H) -> Prefs { h.prefs() }
#[tauri::command(async)] fn prefs_set(app: AppHandle, h: H, prefs: Prefs) -> Res {
    if prefs.launch_at_login != h.prefs().launch_at_login { let a = app.autolaunch(); if prefs.launch_at_login { a.enable() } else { a.disable() }.map_err(say)?; }
    write(&h.data.join("host.json"), &serde_json::to_string_pretty(&prefs).map_err(say)?)
}
#[tauri::command(async)] fn profiles(h: H) -> Vec<String> {
    let mut v: Vec<String> = fs::read_dir(h.data.join("profiles")).into_iter().flatten().flatten().filter(|e| e.path().extension().is_some_and(|x| x == "json")).filter_map(|e| e.path().file_stem().map(|s| s.to_string_lossy().into())).collect();
    v.sort();
    v
}
#[tauri::command(async)] fn profile_save(h: H, name: String, config: Config) -> Res { config.room.check()?; let p = h.profile(&name)?; fs::create_dir_all(p.parent().unwrap()).map_err(say)?; write(&p, &serde_json::to_string_pretty(&config).map_err(say)?) }
#[tauri::command(async)] fn profile_load(h: H, name: String) -> Res { let p = h.profile(&name)?; if !p.exists() { return Err("That profile is gone.".into()); } let c = config::load(&p).map_err(say)?; write(&h.cfg(), &serde_json::to_string_pretty(&c).map_err(say)?) }
#[tauri::command(async)] fn profile_delete(h: H, name: String) -> Res { fs::remove_file(h.profile(&name)?).map_err(say) }
#[tauri::command(async)] fn export_log(h: H, text: String) -> Res { fs::create_dir_all(&h.docs).map_err(say)?; fs::write(h.docs.join(format!("log-{}.txt", now_ms())), text).map_err(say) }

const SAVED: [&str; 3] = ["config.json", "host.json", "profiles"];
fn copy(from: &Path, to: &Path) -> std::io::Result<()> {
    if from.is_dir() { fs::create_dir_all(to)?; for e in fs::read_dir(from)? { let e = e?; copy(&e.path(), &to.join(e.file_name()))?; } } else if from.exists() { fs::copy(from, to)?; }
    Ok(())
}
#[tauri::command(async)] fn backup(h: H) -> Res {
    let to = h.docs.join(format!("backup-{}", now_ms()));
    fs::create_dir_all(&to).map_err(say)?;
    for f in SAVED { copy(&h.data.join(f), &to.join(f)).map_err(say)?; }
    let db = h.data.join("lightforge.db");
    if db.exists() { store::snapshot(&db, &to.join("lightforge.db")).map_err(say)?; }
    Ok(())
}
#[tauri::command(async)] fn restore(h: H) -> Res {
    if h.run.lock().unwrap().child.is_some() { return Err("Stop the server first.".into()); }
    let mut all: Vec<PathBuf> = fs::read_dir(&h.docs).into_iter().flatten().flatten().map(|e| e.path()).filter(|p| p.is_dir() && p.file_name().is_some_and(|n| n.to_string_lossy().starts_with("backup-"))).collect();
    all.sort();
    let from = all.pop().ok_or("There is no backup in Documents\\LIGHTFORGE yet.")?;
    config::load(&from.join("config.json")).map_err(|e| format!("That backup is damaged: {e}"))?;
    let safe = h.data.join(format!("before-restore-{}", now_ms()));
    fs::create_dir_all(&safe).map_err(say)?;
    for f in SAVED.into_iter().chain(["lightforge.db", "lightforge.db-wal", "lightforge.db-shm"]) { let p = h.data.join(f); if p.exists() { fs::rename(&p, safe.join(f)).map_err(say)?; } }
    for f in SAVED.into_iter().chain(["lightforge.db"]) { copy(&from.join(f), &h.data.join(f)).map_err(say)?; }
    Ok(())
}

fn server_exe() -> Res<PathBuf> { Ok(std::env::current_exe().map_err(say)?.with_file_name("lightforge-server.exe")) }
/// True only when a rule names this very program: another copy's rule does not help this one.
#[tauri::command(async)] fn firewall_status() -> bool {
    let Ok(exe) = server_exe() else { return false };
    let out = Command::new("netsh").args(["advfirewall", "firewall", "show", "rule", &format!("name={RULE}"), "verbose"]).creation_flags(NO_WINDOW).output();
    out.is_ok_and(|o| { let t = String::from_utf8_lossy(&o.stdout).to_lowercase(); t.split("\r\n\r\n").any(|r| r.contains(&exe.display().to_string().to_lowercase()) && r.contains("public")) })
}
/// Windows files home Wi-Fi under "Public" by default and, if its own prompt is dismissed, blocks the program there.
/// This clears old rules for this one program, then lets in devices on the local network only.
#[tauri::command(async)] fn firewall_allow() -> Res {
    let exe = server_exe()?.display().to_string();
    if exe.contains('"') || exe.contains('%') { return Err("Move LIGHTFORGE to a folder without special characters first.".into()); }
    let run = format!("/d /s /c \"netsh advfirewall firewall delete rule name=all dir=in program=\"{exe}\" & netsh advfirewall firewall add rule name=\"{RULE}\" dir=in action=allow profile=private,public remoteip=localsubnet program=\"{exe}\"\"").replace('\'', "''");
    let ok = Command::new("powershell").args(["-NoProfile", "-Command", &format!("$p = Start-Process cmd -Verb RunAs -WindowStyle Hidden -Wait -PassThru -ArgumentList '{run}'; exit $p.ExitCode")]).creation_flags(NO_WINDOW).status().map_err(say)?.success();
    if ok { Ok(()) } else { Err("The rule was not added. Windows needs administrator approval for this.".into()) }
}
#[tauri::command(async)] fn check_updates(h: H) -> Res<Value> {
    let mut r = h.http.get("https://api.github.com/repos/APZXCORE/LightForge/releases/latest").header("User-Agent", "LIGHTFORGE-Host").call().map_err(|_| "GitHub could not be reached.".to_string())?;
    let v: Value = if r.status().is_success() { r.body_mut().read_json().map_err(say)? } else if r.status() == 404 { Value::Null } else { return Err("GitHub did not answer. Try again later.".into()) };
    Ok(json!({"current": env!("CARGO_PKG_VERSION"), "latest": v["tag_name"].as_str().map(|t| t.trim_start_matches('v')), "url": "https://github.com/APZXCORE/LightForge/releases"}))
}
#[tauri::command(async)] fn diagnostics(h: H) -> String {
    let c = config::load(&h.cfg()).ok();
    json!({"host": env!("CARGO_PKG_VERSION"), "protocol": lightforge_protocol::PROTOCOL_VERSION, "os": std::env::consts::OS, "arch": std::env::consts::ARCH, "running": h.run.lock().unwrap().child.is_some(), "restarts": h.run.lock().unwrap().crashes.len(),
        "port": c.as_ref().map(|c| c.port), "lan": c.as_ref().map(|c| c.lan), "allow_public": c.as_ref().map(|c| c.allow_public), "room": c.map(|c| c.room)}).to_string()
}

fn show(app: &AppHandle) { if let Some(w) = app.get_webview_window("main") { let _ = w.show(); let _ = w.unminimize(); let _ = w.set_focus(); } }
fn main() {
    tauri::Builder::default()
        .plugin(tauri_plugin_single_instance::init(|app, _, _| show(app)))
        .plugin(tauri_plugin_autostart::init(tauri_plugin_autostart::MacosLauncher::LaunchAgent, None))
        .setup(|app| {
            // A file called portable.txt beside the program keeps everything in that folder.
            let here = std::env::current_exe()?.parent().unwrap().to_path_buf();
            let portable = here.join("portable.txt").exists();
            let data = if portable { here.join("data") } else { app.path().app_data_dir()? };
            fs::create_dir_all(&data)?;
            let http = ureq::Agent::config_builder().timeout_global(Some(Duration::from_secs(6))).http_status_as_error(false).build().into();
            app.manage(Host { run: Default::default(), docs: if portable { data.join("exports") } else { app.path().document_dir()?.join("LIGHTFORGE") }, data, http });
            let menu = Menu::with_items(app, &[&MenuItem::with_id(app, "show", "Open LIGHTFORGE HOST", true, None::<&str>)?, &MenuItem::with_id(app, "quit", "Stop server and quit", true, None::<&str>)?])?;
            TrayIconBuilder::new().icon(app.default_window_icon().unwrap().clone()).tooltip("LIGHTFORGE HOST").menu(&menu).on_menu_event(|app, e| if e.id() == "quit" { app.exit(0) } else { show(app) }).build(app)?;
            let handle = app.handle().clone();
            std::thread::spawn(move || {
                let h = handle.state::<Host>();
                if h.prefs().auto_start { if let Err(e) = h.start() { h.run.lock().unwrap().message = Some(e); } }
                loop { std::thread::sleep(Duration::from_secs(1)); h.watch(); }
            });
            Ok(())
        })
        .on_window_event(|w, e| if let WindowEvent::CloseRequested { api, .. } = e { if w.state::<Host>().prefs().close_to_tray { api.prevent_close(); let _ = w.hide(); } })
        .invoke_handler(tauri::generate_handler![server_start, server_stop, server_state, server_api, invite, map_layouts, config_get, config_set, prefs_get, prefs_set, profiles, profile_save, profile_load, profile_delete, export_log, backup, restore, firewall_status, firewall_allow, check_updates, diagnostics])
        .build(tauri::generate_context!()).expect("LIGHTFORGE HOST could not open")
        .run(|app, e| if let tauri::RunEvent::Exit = e { app.state::<Host>().stop(); });
}
