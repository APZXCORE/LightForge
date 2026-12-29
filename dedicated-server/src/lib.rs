//! The LIGHTFORGE server as a library, so the standalone program, tests and offline practice share it.
pub mod config;
pub mod log;
pub mod room;
pub mod store;

use axum::{
    extract::{ws::{Message, WebSocket}, ConnectInfo, Path, Query, Request, State, WebSocketUpgrade},
    http::{header, StatusCode}, middleware::{self, Next}, response::{IntoResponse, Response},
    routing::{any, delete, get, post}, Json, Router,
};
use config::{Config, RoomSettings};
use futures_util::{SinkExt, StreamExt};
use lightforge_protocol::*;
use room::{same, Out, Room};
use serde_json::{json, Value};
use std::{
    collections::HashMap, io, net::{IpAddr, Ipv4Addr, SocketAddr}, path::PathBuf,
    sync::{atomic::{AtomicU64, Ordering}, Arc, Mutex}, time::{Duration, Instant},
};
use tokio::{net::{TcpListener, UdpSocket}, sync::{mpsc, watch}, task::JoinHandle};

const MAX_ROOMS: usize = 8;
const MAX_CONNECTIONS: u64 = 128;
type Shared = Arc<Mutex<Room>>;

pub struct App {
    pub cfg: Config, pub log: log::Log, pub store: store::Store, rooms: Mutex<Vec<Shared>>, admin: String, started: Instant, port: u16,
    fails: Mutex<HashMap<IpAddr, (u32, Instant)>>, conns: AtomicU64, open: AtomicU64, stop: watch::Sender<bool>, usage: Mutex<(f32, u64)>, discovery: std::sync::atomic::AtomicBool,
}
pub struct Server { pub app: Arc<App>, pub addr: SocketAddr, tasks: Vec<JoinHandle<()>> }

fn private(ip: IpAddr) -> bool {
    match ip.to_canonical() {
        IpAddr::V4(a) => a.is_private() || a.is_loopback() || a.is_link_local(),
        IpAddr::V6(a) => a.is_loopback() || a.is_unique_local() || a.is_unicast_link_local(),
    }
}
pub fn addresses() -> Vec<String> {
    let mut v: Vec<Ipv4Addr> = if_addrs::get_if_addrs().unwrap_or_default().into_iter().filter_map(|i| match i.ip() { IpAddr::V4(a) if a.is_private() => Some(a), _ => None }).collect();
    // The adapter that leads to the router is the one phones share. Connecting a UDP socket only asks Windows for the route; nothing is sent.
    let main = std::net::UdpSocket::bind((Ipv4Addr::UNSPECIFIED, 0)).and_then(|s| { s.connect((Ipv4Addr::new(192, 0, 2, 1), 9))?; s.local_addr() }).ok().map(|a| a.ip());
    // Otherwise prefer 192.168.x.x, which home routers nearly always hand out. Virtual adapters give themselves the .1 address.
    v.sort_by_key(|a| (Some(IpAddr::V4(*a)) != main, a.octets()[0] != 192, a.octets()[3] == 1, *a));
    v.iter().map(|a| a.to_string()).collect()
}

impl App {
    fn rooms(&self) -> Vec<Shared> { self.rooms.lock().unwrap().clone() }
    fn find(&self, id: &str) -> Result<Shared, Fail> { self.rooms().into_iter().find(|r| r.lock().unwrap().id == id).ok_or(Fail(StatusCode::NOT_FOUND, "That room no longer exists.".into())) }
    pub fn add_room(self: &Arc<Self>, s: RoomSettings) -> Result<Shared, String> {
        s.check()?;
        let mut rooms = self.rooms.lock().unwrap();
        if rooms.len() >= MAX_ROOMS { return Err(format!("This server can hold {MAX_ROOMS} rooms.")); }
        let code = loop { let c = room::code(); if !rooms.iter().any(|r| r.lock().unwrap().code == c) { break c; } };
        let r = Arc::new(Mutex::new(Room::new(s, code)));
        rooms.push(r.clone());
        self.log.info("room", format!("Room {} created", r.lock().unwrap().id));
        let (app, weak) = (self.clone(), Arc::downgrade(&r));
        tokio::spawn(async move {
            let mut t = tokio::time::interval(Duration::from_secs_f32(lightforge_sim::TICK));
            t.set_missed_tick_behavior(tokio::time::MissedTickBehavior::Skip);
            let mut stop = app.stop.subscribe();
            loop {
                tokio::select! { _ = t.tick() => {}, _ = stop.changed() => break }
                let Some(r) = weak.upgrade() else { break };
                r.lock().unwrap().tick(&app.log, &app.store);
            }
        });
        Ok(r)
    }
    /// True once an address has guessed wrong too often in the last minute.
    fn blocked(&self, ip: IpAddr) -> bool {
        let mut f = self.fails.lock().unwrap();
        f.retain(|_, v| v.1.elapsed() < Duration::from_secs(60));
        f.get(&ip).is_some_and(|v| v.0 >= 10)
    }
    pub fn shutdown(&self) { for r in self.rooms() { r.lock().unwrap().close("The host closed the server."); } let _ = self.stop.send(true); }
}

pub async fn start(cfg: Config, data: Option<PathBuf>, admin: String) -> io::Result<Server> {
    cfg.room.check().map_err(|e| io::Error::new(io::ErrorKind::InvalidInput, e))?;
    let ip = if cfg.lan { Ipv4Addr::UNSPECIFIED } else { Ipv4Addr::LOCALHOST };
    let listener = TcpListener::bind((ip, cfg.port)).await?;
    let addr = listener.local_addr()?;
    let store = store::Store::open(data.as_ref().map(|d| d.join("lightforge.db")).as_deref()).map_err(io::Error::other)?;
    let (stop, mut stopped) = watch::channel(false);
    let app = Arc::new(App { cfg, log: Default::default(), store, rooms: Default::default(), admin, started: Instant::now(), port: addr.port(), fails: Default::default(), conns: AtomicU64::new(1), open: AtomicU64::new(0), stop, usage: Default::default(), discovery: Default::default() });
    app.log.info("server", format!("{} {} listening on port {}{}", app.cfg.name, env!("CARGO_PKG_VERSION"), addr.port(), if app.cfg.lan { "" } else { " (this computer only)" }));
    if app.cfg.allow_public { app.log.warn("network", "Connections from the public internet are allowed. Only keep this on if you need it."); }
    app.add_room(app.cfg.room.clone()).map_err(io::Error::other)?;

    let admin_api = Router::new()
        .route("/status", get(status)).route("/logs", get(logs)).route("/history", get(history)).route("/shutdown", post(shutdown))
        .route("/rooms", post(create_room)).route("/rooms/{id}", delete(delete_room).patch(edit_room))
        .route("/rooms/{id}/start", post(start_match)).route("/rooms/{id}/stop", post(stop_match)).route("/rooms/{id}/invite", post(invite))
        .route("/rooms/{id}/players/{player}", delete(kick))
        .layer(middleware::from_fn_with_state(app.clone(), guard));
    let router = Router::new().route("/health", get(|| async { Json(json!({"game": "LIGHTFORGE", "protocol": PROTOCOL_VERSION})) }))
        .route("/join", get(join_page)).route("/play", any(play)).nest("/admin", admin_api).with_state(app.clone());
    let mut tasks = vec![tokio::spawn(async move {
        let _ = axum::serve(listener, router.into_make_service_with_connect_info::<SocketAddr>()).with_graceful_shutdown(async move { let _ = stopped.wait_for(|s| *s).await; }).await;
    })];
    if app.cfg.lan && app.cfg.discovery_port != 0 { tasks.push(tokio::spawn(discovery(app.clone()))); }
    tasks.push(tokio::spawn(measure(app.clone())));
    Ok(Server { app, addr, tasks })
}
impl Server {
    pub async fn wait(self) { for t in self.tasks { let _ = tokio::time::timeout(Duration::from_secs(5), async { t.await }).await; } }
    pub async fn stopped(&self) { let _ = self.app.stop.subscribe().wait_for(|s| *s).await; }
}

async fn discovery(app: Arc<App>) {
    let sock = match UdpSocket::bind((Ipv4Addr::UNSPECIFIED, app.cfg.discovery_port)).await {
        Ok(s) => s,
        Err(e) => return app.log.warn("network", format!("Automatic discovery is off ({e}). QR and manual joining still work.")),
    };
    app.discovery.store(true, Ordering::Relaxed);
    let mut stop = app.stop.subscribe();
    let mut buf = [0u8; 64];
    let mut window = (Instant::now(), 0);
    loop {
        let r = tokio::select! { r = sock.recv_from(&mut buf) => r, _ = stop.changed() => break };
        // Windows reports an unreachable earlier recipient here; it does not affect the socket.
        let Ok((n, from)) = r else { continue };
        if &buf[..n] != DISCOVERY_PROBE || !private(from.ip()) { continue; }
        if window.0.elapsed() > Duration::from_secs(1) { window = (Instant::now(), 0); }
        window.1 += 1;
        if window.1 > 40 { continue; }
        let players: usize = app.rooms().iter().map(|r| r.lock().unwrap().players.len()).sum();
        let reply = json!({"game": "LIGHTFORGE", "protocol": PROTOCOL_VERSION, "name": app.cfg.name, "port": app.port, "players": players, "needs_code": !app.cfg.open_lan});
        let _ = sock.send_to(reply.to_string().as_bytes(), from).await;
    }
}

async fn measure(app: Arc<App>) {
    let Ok(pid) = sysinfo::get_current_pid() else { return };
    let Ok(mut sys) = sysinfo::System::new() else { return };
    let cores = std::thread::available_parallelism().map_or(1, |n| n.get()) as f32;
    let mut stop = app.stop.subscribe();
    loop {
        sys.refresh_processes(sysinfo::ProcessesToUpdate::Some(&[pid]), true);
        if let Some(p) = sys.process(pid) { *app.usage.lock().unwrap() = (p.cpu_usage() / cores, p.memory()); }
        tokio::select! { _ = tokio::time::sleep(Duration::from_secs(2)) => {}, _ = stop.changed() => break }
    }
}

// ---- Join page: what a phone's own camera app opens from the QR code ----

const APK: &str = "https://github.com/APZXCORE/LightForge/raw/downloads/LIGHTFORGE-Android.apk";
#[derive(serde::Deserialize)]
struct Invite { #[serde(default)] k: String }
async fn join_page(ConnectInfo(peer): ConnectInfo<SocketAddr>, Query(q): Query<Invite>, State(app): State<Arc<App>>, headers: axum::http::HeaderMap) -> Response {
    if !app.cfg.allow_public && !private(peer.ip()) { return (StatusCode::FORBIDDEN, "This server only accepts players on its own network.").into_response(); }
    // Everything placed in the page is checked first, so a crafted link cannot add markup.
    let key: String = if q.k.len() <= 64 && q.k.bytes().all(|b| b.is_ascii_alphanumeric()) { q.k } else { String::new() };
    let host = headers.get(header::HOST).and_then(|h| h.to_str().ok()).and_then(|h| h.parse::<SocketAddr>().ok()).map_or_else(|| format!("{}:{}", addresses().first().map_or("127.0.0.1", |a| a), app.port), |a| a.to_string());
    let open = format!("intent://join?h={host}&amp;k={key}&amp;v={PROTOCOL_VERSION}#Intent;scheme=lightforge;package=io.github.apzxcore.lightforge;S.browser_fallback_url={};end", APK.replace(':', "%3A").replace('/', "%2F"));
    let name = app.cfg.name.replace('&', "&amp;").replace('<', "&lt;").replace('>', "&gt;");
    let page = include_str!("join.html").replace("@OPEN@", &open).replace("@APK@", APK).replace("@HOST@", &host).replace("@NAME@", &name);
    ([(header::CONTENT_TYPE, "text/html; charset=utf-8"), (header::CACHE_CONTROL, "no-store"), (header::CONTENT_SECURITY_POLICY, "default-src 'none'; style-src 'unsafe-inline'"), (header::REFERRER_POLICY, "no-referrer")], page).into_response()
}

// ---- Players ----

struct Open(Arc<App>);
impl Drop for Open { fn drop(&mut self) { self.0.open.fetch_sub(1, Ordering::Relaxed); } }

async fn play(ws: WebSocketUpgrade, ConnectInfo(peer): ConnectInfo<SocketAddr>, State(app): State<Arc<App>>) -> Response {
    if !app.cfg.allow_public && !private(peer.ip()) { return (StatusCode::FORBIDDEN, "This server only accepts players on its own network.").into_response(); }
    if app.open.fetch_add(1, Ordering::Relaxed) >= MAX_CONNECTIONS { app.open.fetch_sub(1, Ordering::Relaxed); return StatusCode::SERVICE_UNAVAILABLE.into_response(); }
    let open = Open(app.clone());
    ws.max_message_size(4096).max_frame_size(4096).on_upgrade(move |s| async move { client(s, peer.ip(), open.0.clone()).await; drop(open); })
}

fn admit(app: &Arc<App>, m: ClientMsg, ip: IpAddr, tx: mpsc::Sender<Out>, conn: u64) -> Result<(Shared, u16), String> {
    let ClientMsg::Hello { protocol, name, avatar, token, code, session } = m else { return Err("Expected a greeting first.".into()) };
    if protocol != PROTOCOL_VERSION { return Err(format!("This server uses version {PROTOCOL_VERSION} of the game protocol and your app uses {protocol}. Update both to the same release.")); }
    if app.blocked(ip) { return Err("Too many wrong codes. Wait a minute and try again.".into()); }
    // No code offered: on an open home network that means the first room with space.
    let walk_in = app.cfg.open_lan && private(ip) && token.is_none() && code.as_deref().is_none_or(|c| c.trim().is_empty());
    let rooms = app.rooms();
    for r in rooms {
        let mut g = r.lock().unwrap();
        if let Some(id) = session.as_deref().and_then(|s| g.resume(s, tx.clone(), conn)) {
            let n = g.players.iter().find(|p| p.id == id).map(|p| p.name.clone()).unwrap_or_default();
            app.log.info("player", format!("{n} reconnected"));
            drop(g);
            return Ok((r, id));
        }
        if walk_in && g.full() { continue; }
        if walk_in || g.accepts(token.as_deref(), code.as_deref()) {
            if g.full() { return Err("That room is full.".into()); }
            let id = g.join(&name, avatar, tx, conn);
            app.log.info("player", format!("{} joined room {}", g.players.last().map_or("", |p| &p.name), g.id));
            drop(g);
            return Ok((r, id));
        }
    }
    if walk_in { return Err("Every room is full.".into()); }
    app.fails.lock().unwrap().entry(ip).or_insert((0, Instant::now())).0 += 1;
    app.log.warn("network", format!("Refused a join attempt from {ip}"));
    Err("That invite or code is not valid. Ask the host for a new one.".into())
}

async fn client(ws: WebSocket, ip: IpAddr, app: Arc<App>) {
    let (mut out, mut inp) = ws.split();
    let (tx, mut rx) = mpsc::channel(64);
    let conn = app.conns.fetch_add(1, Ordering::Relaxed);
    let first = tokio::time::timeout(Duration::from_secs(5), inp.next()).await;
    let hello = match first { Ok(Some(Ok(Message::Text(t)))) => serde_json::from_str(&t).map_err(|_| "Unreadable greeting.".to_string()), _ => return };
    let (room, id) = match hello.and_then(|m| admit(&app, m, ip, tx.clone(), conn)) {
        Ok(x) => x,
        Err(reason) => { let _ = out.send(Message::Text(room::text(&ServerMsg::Reject { reason }).into())).await; let _ = out.close().await; return; }
    };
    {
        let r = room.lock().unwrap();
        let session = r.players.iter().find(|p| p.id == id).map(|p| p.session.clone()).unwrap_or_default();
        let _ = tx.try_send(Out::Text(room::text(&ServerMsg::Welcome { protocol: PROTOCOL_VERSION, player_id: id, session, server_name: app.cfg.name.clone(), weapons: lightforge_sim::data::weapon_table() })));
        r.greet(id);
    }
    drop(tx);
    let writer = tokio::spawn(async move {
        while let Some(m) = rx.recv().await {
            let r = match m {
                Out::Text(t) => out.send(Message::Text(t.into())).await,
                Out::Ping => out.send(Message::Ping(log::now_ms().to_le_bytes().to_vec().into())).await,
                Out::Close(_) => { let _ = out.send(Message::Close(None)).await; break; }
            };
            if r.is_err() { break; }
        }
    });
    let mut beat = tokio::time::interval(Duration::from_secs(2));
    let (mut heard, mut window, mut count) = (Instant::now(), Instant::now(), 0u32);
    let mut left = false;
    let why = loop {
        let m = tokio::select! {
            m = inp.next() => m,
            _ = beat.tick() => {
                if heard.elapsed() > Duration::from_secs(8) { break "timed out"; }
                let r = room.lock().unwrap();
                match r.players.iter().find(|p| p.id == id && p.conn == conn).and_then(|p| p.tx.as_ref()) { Some(tx) => { let _ = tx.try_send(Out::Ping); } None => break "was replaced" }
                continue;
            }
        };
        heard = Instant::now();
        if window.elapsed() >= Duration::from_secs(1) { window = Instant::now(); count = 0; }
        count += 1;
        if count > 120 { break "sent too many messages"; }
        match m {
            Some(Ok(Message::Text(t))) => match serde_json::from_str(&t) {
                Ok(ClientMsg::Leave) => { left = true; break "left"; }
                Ok(m) => { let mut r = room.lock().unwrap(); if !r.players.iter().any(|p| p.id == id && p.conn == conn) { break "was replaced"; } r.handle(id, m, &app.log); }
                Err(_) => break "sent an unreadable message",
            },
            Some(Ok(Message::Pong(b))) => if let Ok(b) = <[u8; 8]>::try_from(&b[..]) {
                if let Some(p) = room.lock().unwrap().players.iter_mut().find(|p| p.id == id) { p.ping = log::now_ms().saturating_sub(u64::from_le_bytes(b)).min(9999) as u32; }
            },
            Some(Ok(Message::Close(_))) | None => break "disconnected",
            Some(Err(_)) => break "lost connection",
            _ => {}
        }
    };
    let name = { let mut r = room.lock().unwrap(); if left { r.remove(id, None) } else { r.disconnected(id, conn) } };
    if let Some(n) = name { app.log.info("player", format!("{n} {why}")); }
    // Dropping the seat's sender ends the writer once queued messages are out.
    if tokio::time::timeout(Duration::from_secs(1), writer).await.is_err() { app.log.warn("network", "A slow connection was closed"); }
}

// ---- Host controls: this computer only, and only with the admin key ----

struct Fail(StatusCode, String);
impl IntoResponse for Fail { fn into_response(self) -> Response { (self.0, Json(json!({"error": self.1}))).into_response() } }
impl From<String> for Fail { fn from(s: String) -> Self { Fail(StatusCode::BAD_REQUEST, s) } }
type Reply = Result<Json<Value>, Fail>;
type S = State<Arc<App>>;

async fn guard(State(app): S, ConnectInfo(peer): ConnectInfo<SocketAddr>, req: Request, next: Next) -> Response {
    let key = req.headers().get(header::AUTHORIZATION).and_then(|h| h.to_str().ok()).and_then(|h| h.strip_prefix("Bearer "));
    if !peer.ip().is_loopback() || !key.is_some_and(|k| same(k, &app.admin)) { return Fail(StatusCode::UNAUTHORIZED, "Not allowed.".into()).into_response(); }
    next.run(req).await
}
async fn status(State(app): S) -> Json<Value> {
    let (cpu, ram) = *app.usage.lock().unwrap();
    Json(json!({"version": env!("CARGO_PKG_VERSION"), "protocol": PROTOCOL_VERSION, "name": app.cfg.name, "port": app.port, "lan": app.cfg.lan, "allow_public": app.cfg.allow_public, "open_lan": app.cfg.open_lan, "discovery": app.discovery.load(Ordering::Relaxed),
        "addresses": if app.cfg.lan { addresses() } else { vec!["127.0.0.1".into()] }, "uptime": app.started.elapsed().as_secs(), "cpu": cpu, "ram": ram, "rooms": app.rooms().iter().map(|r| r.lock().unwrap().view()).collect::<Vec<_>>()}))
}
async fn logs(State(app): S, Query(q): Query<HashMap<String, u64>>) -> Json<Value> { Json(json!(app.log.after(q.get("after").copied().unwrap_or(0)))) }
async fn history(State(app): S) -> Reply { app.store.history().map(Json).map_err(|e| Fail(StatusCode::INTERNAL_SERVER_ERROR, e.to_string())) }
async fn shutdown(State(app): S) -> Json<Value> { app.log.info("server", "Shutting down"); app.shutdown(); Json(json!({})) }
async fn create_room(State(app): S, Json(s): Json<RoomSettings>) -> Reply { let r = app.add_room(s)?; let v = r.lock().unwrap().view(); Ok(Json(v)) }
async fn edit_room(State(app): S, Path(id): Path<String>, Json(s): Json<RoomSettings>) -> Reply {
    s.check()?;
    let r = app.find(&id)?;
    let mut g = r.lock().unwrap();
    g.settings = s;
    g.lobby();
    Ok(Json(g.view()))
}
async fn delete_room(State(app): S, Path(id): Path<String>) -> Reply {
    let r = app.find(&id)?;
    r.lock().unwrap().close("The host closed this room.");
    app.rooms.lock().unwrap().retain(|x| !Arc::ptr_eq(x, &r));
    app.log.info("room", format!("Room {id} closed"));
    Ok(Json(json!({})))
}
async fn start_match(State(app): S, Path(id): Path<String>) -> Reply { app.find(&id)?.lock().unwrap().start(&app.log)?; Ok(Json(json!({}))) }
async fn stop_match(State(app): S, Path(id): Path<String>) -> Reply { app.find(&id)?.lock().unwrap().stop_match(&app.log)?; Ok(Json(json!({}))) }
async fn invite(State(app): S, Path(id): Path<String>) -> Reply {
    let r = app.find(&id)?;
    let (token, expires) = r.lock().unwrap().invite();
    let host = if app.cfg.lan { addresses().into_iter().next() } else { None }.unwrap_or("127.0.0.1".into());
    Ok(Json(json!({"link": format!("http://{host}:{}/join?k={token}", app.port), "expires": expires})))
}
async fn kick(State(app): S, Path((id, player)): Path<(String, u16)>) -> Reply {
    let r = app.find(&id)?;
    let name = r.lock().unwrap().remove(player, Some("The host removed you from the room.")).ok_or(Fail(StatusCode::NOT_FOUND, "That player already left.".into()))?;
    app.log.info("player", format!("{name} was removed by the host"));
    Ok(Json(json!({})))
}
