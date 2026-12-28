use crate::{config::RoomSettings, log::{now_ms, Log}, store::Store};
use lightforge_protocol::*;
use lightforge_sim::{Config as SimConfig, World, TICK};
use serde_json::{json, Value};
use std::time::{Duration, Instant};
use tokio::sync::mpsc::Sender;

pub const RECONNECT: Duration = Duration::from_secs(60);
const INVITE: Duration = Duration::from_secs(600);
const BOT_NAMES: [&str; 12] = ["Vanta", "Halcyon", "Rook", "Cinder", "Mirage", "Onyx", "Quill", "Tempest", "Solace", "Hex", "Kestrel", "Nadir"];

pub enum Out { Text(String), Ping, Close(String) }
pub struct Player {
    pub id: u16, pub name: String, avatar: u8, team: u8, ready: bool, load: Loadout, pub session: String,
    pub tx: Option<Sender<Out>>, pub conn: u64, calibrated: bool, pub ping: u32, joined: u64, left: Option<Instant>,
}
pub struct Room {
    pub id: String, pub code: String, pub settings: RoomSettings, invites: Vec<(String, Instant)>, pub players: Vec<Player>,
    world: Option<World>, ready_at: Option<Instant>, clear_at: Option<Instant>, next_id: u16,
}

pub fn secret(bytes: usize) -> String {
    let mut b = vec![0u8; bytes];
    getrandom::fill(&mut b).expect("the operating system has no random source");
    b.iter().map(|x| format!("{x:02x}")).collect()
}
pub fn code() -> String {
    let mut b = [0u8; 8];
    getrandom::fill(&mut b).expect("the operating system has no random source");
    format!("{:06}", u64::from_le_bytes(b) % 1_000_000)
}
/// Compares without leaking how many characters matched.
pub fn same(a: &str, b: &str) -> bool { a.len() == b.len() && a.bytes().zip(b.bytes()).fold(0, |x, (p, q)| x | (p ^ q)) == 0 }
pub fn text(m: &ServerMsg) -> String { serde_json::to_string(m).expect("server messages always serialise") }

impl Room {
    pub fn new(settings: RoomSettings, code: String) -> Self {
        Self { id: secret(3).to_uppercase(), code, settings, invites: vec![], players: vec![], world: None, ready_at: None, clear_at: None, next_id: 1 }
    }
    pub fn invite(&mut self) -> (String, u64) {
        self.invites.retain(|i| i.1 > Instant::now());
        if self.invites.len() >= 32 { self.invites.remove(0); }
        let t = secret(16);
        self.invites.push((t.clone(), Instant::now() + INVITE));
        (t, now_ms() + INVITE.as_millis() as u64)
    }
    pub fn accepts(&self, token: Option<&str>, code: Option<&str>) -> bool {
        token.is_some_and(|t| self.invites.iter().any(|i| i.1 > Instant::now() && same(&i.0, t))) || code.is_some_and(|c| same(c, &self.code))
    }
    pub fn full(&self) -> bool { self.players.len() >= self.settings.max_players as usize }

    pub fn join(&mut self, name: &str, avatar: u8, tx: Sender<Out>, conn: u64) -> u16 {
        let clean: String = name.chars().filter(|c| !c.is_control()).take(16).collect::<String>().trim().into();
        let base = if clean.is_empty() { "Pilot".to_string() } else { clean };
        let mut name = base.clone();
        let mut n = 2;
        while self.players.iter().any(|p| p.name == name) { name = format!("{base} {n}"); n += 1; }
        let id = self.next_id;
        self.next_id += 1;
        let load = Loadout::default();
        self.players.push(Player { id, name: name.clone(), avatar: avatar % 128, team: 0, ready: false, load, session: secret(16), tx: Some(tx), conn, calibrated: false, ping: 0, joined: now_ms(), left: None });
        if let Some(w) = &mut self.world { w.add(id, &name, load, 0, None); if let Some(d) = w.drones.last_mut() { d.avatar = avatar % 128; } }
        id
    }
    /// Hands an existing seat to a new connection.
    pub fn resume(&mut self, session: &str, tx: Sender<Out>, conn: u64) -> Option<u16> {
        let p = self.players.iter_mut().find(|p| same(&p.session, session))?;
        if let Some(old) = p.tx.replace(tx) { let _ = old.try_send(Out::Close("This player connected from somewhere else.".into())); }
        p.conn = conn;
        p.left = None;
        let id = p.id;
        // The new connection counts its inputs from one again.
        if let Some(d) = self.world.as_mut().and_then(|w| w.drones.iter_mut().find(|d| d.id == id)) { d.input = Input::default(); }
        Some(id)
    }
    pub fn disconnected(&mut self, id: u16, conn: u64) -> Option<String> {
        let p = self.players.iter_mut().find(|p| p.id == id && p.conn == conn)?;
        p.tx = None; p.ready = false; p.left = Some(Instant::now());
        if let Some(d) = self.world.as_mut().and_then(|w| w.drones.iter_mut().find(|d| d.id == id)) { d.input = Input { aim: d.aim, ..Default::default() }; }
        let name = p.name.clone();
        self.lobby();
        Some(name)
    }
    pub fn remove(&mut self, id: u16, reason: Option<&str>) -> Option<String> {
        let k = self.players.iter().position(|p| p.id == id)?;
        let p = self.players.remove(k);
        if let (Some(tx), Some(r)) = (&p.tx, reason) { let _ = tx.try_send(Out::Text(text(&ServerMsg::Kicked { reason: r.into() }))); let _ = tx.try_send(Out::Close(r.into())); }
        if let Some(w) = &mut self.world { w.remove(id); }
        self.lobby();
        Some(p.name)
    }
    pub fn close(&mut self, reason: &str) { for id in self.players.iter().map(|p| p.id).collect::<Vec<_>>() { self.remove(id, Some(reason)); } }

    fn all(&self, m: &ServerMsg) { let t = text(m); for tx in self.players.iter().filter_map(|p| p.tx.as_ref()) { let _ = tx.try_send(Out::Text(t.clone())); } }
    fn to(&self, id: u16, m: &ServerMsg) { if let Some(tx) = self.players.iter().find(|p| p.id == id).and_then(|p| p.tx.as_ref()) { let _ = tx.try_send(Out::Text(text(m))); } }
    fn state(&self) -> LobbyState {
        let s = &self.settings;
        LobbyState { room: self.id.clone(), mode: s.mode, map: s.map, bots: s.bots, difficulty: s.difficulty, max_players: s.max_players, in_match: self.world.is_some(), leader: self.leader(),
            players: self.players.iter().map(|p| LobbyPlayer { id: p.id, name: p.name.clone(), avatar: p.avatar, team: p.team, ready: p.ready, connected: p.tx.is_some(), calibrated: p.calibrated, ping_ms: p.ping }).collect() }
    }
    fn leader(&self) -> Option<u16> { self.players.iter().filter(|p| p.tx.is_some()).map(|p| p.id).min() }
    pub fn lobby(&self) { self.all(&ServerMsg::Lobby(self.state())); }
    pub fn greet(&self, id: u16) {
        if let Some(w) = &self.world { self.to(id, &ServerMsg::MatchStart { mode: w.cfg.mode, map: w.map.clone() }); }
        self.lobby();
    }

    pub fn handle(&mut self, id: u16, m: ClientMsg, log: &Log) {
        let Some(k) = self.players.iter().position(|p| p.id == id) else { return };
        match m {
            ClientMsg::Input(i) => { if let Some(w) = &mut self.world { w.set_input(id, i); } }
            ClientMsg::Ping { ts } => self.to(id, &ServerMsg::Pong { ts }),
            ClientMsg::Loadout(l) => {
                self.players[k].load = l;
                // Mid-match changes apply on the next respawn, so nobody swaps for a free reload.
                if let Some(d) = self.world.as_mut().and_then(|w| w.drones.iter_mut().find(|d| d.id == id)) { if !d.alive { d.load = l; } }
            }
            ClientMsg::Team { team } if team <= 2 && self.world.is_none() => { self.players[k].team = team; self.lobby(); }
            ClientMsg::Ready { ready } if self.world.is_none() => { self.players[k].ready = ready; self.lobby(); }
            ClientMsg::Avatar { avatar } if avatar < 128 => { self.players[k].avatar = avatar; self.lobby(); }
            ClientMsg::Setup { mode, map, bots, difficulty } if self.world.is_none() && self.leader() == Some(id) => {
                let next = RoomSettings { mode, map, bots, difficulty, ..self.settings.clone() };
                if next.check().is_ok() && next != self.settings {
                    log.info("room", format!("Room {}: {} chose {mode:?} on {map:?}", self.id, self.players[k].name));
                    self.settings = next;
                    for p in &mut self.players { p.ready = false; }
                    self.lobby();
                }
            }
            ClientMsg::Calibration { points } => {
                let r = match calibration::solve(&points) {
                    Ok(f) => {
                        let ok = f.error_m <= calibration::MAX_ERROR_M;
                        ServerMsg::CalibrationResult { ok, error_m: f.error_m, yaw: f.yaw, offset: f.offset, message: if ok { "Aligned with the shared arena.".into() } else { format!("Off by {:.0} mm. Mark the four corners again.", f.error_m * 1000.0) } }
                    }
                    Err(e) => ServerMsg::CalibrationResult { ok: false, error_m: 0.0, yaw: 0.0, offset: [0.0; 3], message: e.into() },
                };
                let ok = matches!(r, ServerMsg::CalibrationResult { ok: true, .. });
                self.players[k].calibrated = ok;
                log.info("calibration", format!("{} {}", self.players[k].name, if ok { "aligned with the board" } else { "needs to calibrate again" }));
                self.to(id, &r);
                self.lobby();
            }
            _ => {}
        }
    }

    pub fn start(&mut self, log: &Log) -> Result<(), String> {
        if self.world.as_ref().is_some_and(|w| w.over.is_none()) { return Err("A match is already running.".into()); }
        if !self.players.iter().any(|p| p.tx.is_some()) { return Err("Nobody has joined yet.".into()); }
        let s = &self.settings;
        let seed = now_ms();
        let mut w = World::new(SimConfig { mode: s.mode, map: s.map, time_limit: s.time_limit as f32, score_limit: s.score_limit as i32, seed, difficulty: s.difficulty });
        for p in &mut self.players { w.add(p.id, &p.name, p.load, p.team, None); if let Some(d) = w.drones.last_mut() { d.avatar = p.avatar; } p.ready = false; }
        // Team matches top up to a full 4v4 when bots are on.
        let bots = if s.mode == Mode::TeamDeathmatch && s.bots > 0 { 8usize.saturating_sub(self.players.len()) } else { s.bots as usize };
        for k in 0..bots {
            let load = Loadout { primary: Weapon::ALL[w.rng.pick(Weapon::ALL.len())], secondary: Weapon::M1911, ability: Ability::ALL[w.rng.pick(Ability::ALL.len())], perk: Perk::ALL[w.rng.pick(Perk::ALL.len())] };
            let name = BOT_NAMES[k % BOT_NAMES.len()];
            let name = if k < BOT_NAMES.len() { name.to_string() } else { format!("{name} II") };
            w.add(5000 + k as u16, &name, load, 0, Some(s.difficulty));
        }
        log.info("match", format!("Room {}: match started with {} players and {} bots", self.id, self.players.len(), bots));
        self.all(&ServerMsg::MatchStart { mode: s.mode, map: w.map.clone() });
        self.world = Some(w);
        self.clear_at = None;
        self.ready_at = None;
        self.lobby();
        Ok(())
    }
    pub fn stop_match(&mut self, log: &Log) -> Result<(), String> {
        let w = self.world.as_mut().filter(|w| w.over.is_none()).ok_or("No match is running.")?;
        w.over = Some("Match ended by host".into());
        log.info("match", format!("Room {}: match ended by the host", self.id));
        Ok(())
    }

    /// Runs at the simulation rate.
    pub fn tick(&mut self, log: &Log, store: &Store) {
        let now = Instant::now();
        let gone: Vec<u16> = self.players.iter().filter(|p| p.left.is_some_and(|t| now - t > RECONNECT)).map(|p| p.id).collect();
        for id in gone { if let Some(n) = self.remove(id, None) { log.info("player", format!("{n} did not come back and was removed")); } }

        let Some(w) = &mut self.world else {
            let here: Vec<_> = self.players.iter().filter(|p| p.tx.is_some()).collect();
            if here.is_empty() || !here.iter().all(|p| p.ready) { self.ready_at = None; }
            else if now >= *self.ready_at.get_or_insert(now + Duration::from_secs(3)) { let _ = self.start(log); }
            return;
        };
        let running = w.over.is_none();
        w.step();
        if w.tick % 2 == 0 || w.over.is_some() && running { let s = w.snapshot(); self.all(&ServerMsg::Snapshot(Box::new(s))); }
        let Some(w) = &self.world else { return };
        if let (Some(winner), None) = (&w.over, self.clear_at) {
            let standings = w.standings();
            log.info("match", format!("Room {}: {winner}", self.id));
            if let Err(e) = store.save(&self.id, w.cfg.mode, w.cfg.map, winner, w.time as u32, &standings) { log.error("storage", format!("Match result was not saved: {e}")); }
            self.all(&ServerMsg::MatchEnd { winner: winner.clone(), standings });
            self.clear_at = Some(now + Duration::from_secs(8));
        }
        if self.clear_at.is_some_and(|t| now >= t) || self.players.is_empty() { self.world = None; self.clear_at = None; self.lobby(); }
    }

    pub fn view(&self) -> Value {
        let w = self.world.as_ref();
        json!({ "id": self.id, "code": self.code, "settings": self.settings, "in_match": w.is_some(), "match_seconds": w.map(|w| w.tick as f32 * TICK),
            "players": self.players.iter().map(|p| { let d = w.and_then(|w| w.drones.iter().find(|d| d.id == p.id)); json!({
                "id": p.id, "name": p.name, "avatar": p.avatar, "team": d.map_or(p.team, |d| d.team), "ready": p.ready, "connected": p.tx.is_some(), "calibrated": p.calibrated, "ping_ms": p.ping, "joined": p.joined,
                "kills": d.map(|d| d.kills), "deaths": d.map(|d| d.deaths), "assists": d.map(|d| d.assists), "score": d.map(|d| d.score as i32) }) }).collect::<Vec<_>>() })
    }
}
