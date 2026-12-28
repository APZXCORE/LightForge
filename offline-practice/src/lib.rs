//! Runs the ordinary LIGHTFORGE rules inside the game for offline practice. Other devices cannot connect.
//! The game then talks to it over loopback exactly as it would to a laptop, so there is one set of rules.
use godot::prelude::*;
use lightforge_server::{config::Config, room::secret, start, Server};
use std::{path::PathBuf, time::Duration};
use tokio::runtime::Runtime;

struct LightforgeExtension;
#[gdextension]
unsafe impl ExtensionLibrary for LightforgeExtension {}

#[derive(GodotClass)]
#[class(base=RefCounted, init)]
pub struct PracticeServer { running: Option<(Runtime, Server)>, key: String }

#[godot_api]
impl PracticeServer {
    /// Starts a server from a JSON config; pass an empty `data_dir` to save nothing.
    /// Returns "" on success, otherwise a message for the player.
    #[func]
    fn start(&mut self, config_json: GString, data_dir: GString) -> GString {
        self.stop();
        let mut cfg: Config = match serde_json::from_str(&config_json.to_string()) { Ok(c) => c, Err(e) => return (&format!("Bad settings: {e}")).into() };
        // Practice only: loopback, any free port, no discovery.
        cfg.lan = false;
        cfg.allow_public = false;
        cfg.port = 0;
        cfg.discovery_port = 0;
        let rt = match tokio::runtime::Builder::new_multi_thread().worker_threads(2).enable_all().build() { Ok(r) => r, Err(e) => return (&e.to_string()).into() };
        let dir = data_dir.to_string();
        self.key = secret(24);
        match rt.block_on(start(cfg, (!dir.is_empty()).then(|| PathBuf::from(dir)), self.key.clone())) {
            Ok(s) => { self.running = Some((rt, s)); GString::new() }
            Err(e) => (&format!("Could not start practice: {e}")).into(),
        }
    }
    #[func]
    fn stop(&mut self) {
        if let Some((rt, s)) = self.running.take() {
            s.app.shutdown();
            rt.block_on(async { let _ = tokio::time::timeout(Duration::from_secs(2), s.wait()).await; });
            rt.shutdown_timeout(Duration::from_millis(500));
        }
    }
    #[func]
    fn is_running(&self) -> bool { self.running.is_some() }
    #[func]
    fn port(&self) -> i64 { self.running.as_ref().map_or(0, |r| r.1.addr.port() as i64) }
    /// Unlocks the loopback-only /admin API. It never leaves this process.
    #[func]
    fn admin_key(&self) -> GString { (&self.key).into() }
}
impl Drop for PracticeServer { fn drop(&mut self) { self.stop(); } }
