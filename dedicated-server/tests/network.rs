//! Real sockets, real clients: nothing here reaches into server state to make a check pass.
use futures_util::{SinkExt, StreamExt};
use lightforge_protocol::*;
use lightforge_server::{config::Config, start, Server};
use serde_json::{json, Value};
use std::time::Duration;
use tokio::{io::{AsyncReadExt, AsyncWriteExt}, net::{TcpStream, UdpSocket}, time::timeout};
use tokio_tungstenite::{connect_async, tungstenite::Message, MaybeTlsStream, WebSocketStream};

const KEY: &str = "test-admin-key-0123456789";
type Ws = WebSocketStream<MaybeTlsStream<TcpStream>>;

async fn server(edit: impl FnOnce(&mut Config)) -> Server {
    let mut c = Config { port: 0, discovery_port: 0, lan: false, ..Default::default() };
    c.room.bots = 0;
    edit(&mut c);
    start(c, None, KEY.into()).await.unwrap()
}
async fn http(s: &Server, key: &str, method: &str, path: &str, body: Value) -> (u16, Value) {
    let mut t = TcpStream::connect(("127.0.0.1", s.addr.port())).await.unwrap();
    let b = body.to_string();
    t.write_all(format!("{method} {path} HTTP/1.1\r\nHost: x\r\nConnection: close\r\nAuthorization: Bearer {key}\r\nContent-Type: application/json\r\nContent-Length: {}\r\n\r\n{b}", b.len()).as_bytes()).await.unwrap();
    let mut r = String::new();
    t.read_to_string(&mut r).await.unwrap();
    let (head, body) = r.split_once("\r\n\r\n").unwrap();
    (head[9..12].parse().unwrap(), serde_json::from_str(body).unwrap_or(Value::Null))
}
async fn admin(s: &Server, m: &str, p: &str, b: Value) -> Value { let (c, v) = http(s, KEY, m, p, b).await; assert_eq!(c, 200, "{p}: {v}"); v }
async fn send(w: &mut Ws, v: Value) { w.send(Message::text(v.to_string())).await.unwrap(); }
async fn until(w: &mut Ws, mut f: impl FnMut(&Value) -> bool) -> Value {
    timeout(Duration::from_secs(12), async { loop { if let Message::Text(t) = w.next().await.expect("closed").unwrap() { let v: Value = serde_json::from_str(&t).unwrap(); if f(&v) { return v; } } } }).await.expect("message never came")
}
async fn open(s: &Server) -> Ws { connect_async(format!("ws://127.0.0.1:{}/play", s.addr.port())).await.unwrap().0 }
async fn hello(s: &Server, name: &str, extra: Value) -> (Ws, Value) {
    let mut w = open(s).await;
    let mut h = json!({"t": "hello", "protocol": PROTOCOL_VERSION, "name": name});
    h.as_object_mut().unwrap().extend(extra.as_object().unwrap().clone());
    send(&mut w, h).await;
    let v = until(&mut w, |v| v["t"] == "welcome" || v["t"] == "reject").await;
    (w, v)
}
async fn room(s: &Server) -> (String, String) { let v = admin(s, "GET", "/admin/status", json!({})).await; (v["rooms"][0]["id"].as_str().unwrap().into(), v["rooms"][0]["code"].as_str().unwrap().into()) }

#[tokio::test]
async fn two_players_fight_and_agree_on_the_result() {
    let s = server(|_| {}).await;
    let (id, code) = room(&s).await;
    let link = admin(&s, "POST", &format!("/admin/rooms/{id}/invite"), json!({})).await["link"].as_str().unwrap().to_string();
    let token = link.split("k=").nth(1).unwrap().split('&').next().unwrap().to_string();
    let (mut a, wa) = hello(&s, "Ada", json!({"token": token})).await;
    let (mut b, wb) = hello(&s, "Bo", json!({"code": code})).await;
    assert_eq!((wa["t"].as_str(), wb["t"].as_str()), (Some("welcome"), Some("welcome")));
    let (ia, ib) = (wa["player_id"].as_u64().unwrap(), wb["player_id"].as_u64().unwrap());
    send(&mut a, json!({"t": "ready", "ready": true})).await;
    send(&mut b, json!({"t": "ready", "ready": true})).await;
    until(&mut b, |v| v["t"] == "match_start").await;
    // Both walk to the middle; Ada aims at Bo and fires. Bo must see the same damage Ada does.
    let (mut hit_a, mut hit_b, mut seq, mut last) = (None, None, 0, Value::Null);
    let nav = lightforge_sim::ai::Nav::new(&lightforge_sim::data::map(Map::NeonCity));
    let done = timeout(Duration::from_secs(25), async {
        while hit_a.is_none() || hit_b.is_none() || hit_a != hit_b {
            let sa = until(&mut a, |v| v["t"] == "snapshot").await;
            let sb = until(&mut b, |v| v["t"] == "snapshot").await;
            let find = |v: &Value| v["events"].as_array().unwrap().iter().find(|e| e["e"] == "hit" && e["attacker"] == ia && e["victim"] == ib).cloned();
            if hit_a.is_none() { hit_a = find(&sa); }
            if hit_b.is_none() { hit_b = find(&sb); }
            let at = |id: u64| { let d = sa["drones"].as_array().unwrap().iter().find(|d| d["id"] == id).unwrap(); (d["x"].as_f64().unwrap(), d["y"].as_f64().unwrap()) };
            let (pa, pb) = (at(ia), at(ib));
            seq += 1;
            last = json!({"ada": pa, "bo": pb, "hit_a": hit_a, "hit_b": hit_b});
            // Walk around cover the way a player would.
            let mid = |p: (f64, f64)| {
                let me = lightforge_sim::geom::v(p.0 as f32, p.1 as f32);
                let path = nav.path(me, lightforge_sim::geom::v(0.0, 0.0));
                let d = path.iter().rev().find(|q| (**q - me).len() > 0.8).map_or(me * 0.0, |q| (*q - me).norm());
                (d.x, d.y)
            };
            let (ma, mb) = (mid(pa), mid(pb));
            send(&mut a, json!({"t": "input", "seq": seq, "mx": ma.0, "my": ma.1, "aim": (pb.1 - pa.1).atan2(pb.0 - pa.0), "buttons": button::PRIMARY})).await;
            send(&mut b, json!({"t": "input", "seq": seq, "mx": mb.0, "my": mb.1, "aim": 0.0})).await;
        }
    }).await;
    assert!(done.is_ok(), "no shared hit: {last}");
    // Host ends it; both get the same standings and it is stored.
    admin(&s, "POST", &format!("/admin/rooms/{id}/stop"), json!({})).await;
    let (ea, eb) = (until(&mut a, |v| v["t"] == "match_end").await, until(&mut b, |v| v["t"] == "match_end").await);
    assert_eq!(ea, eb);
    let h = admin(&s, "GET", "/admin/history", json!({})).await;
    assert_eq!((h["matches"].as_array().unwrap().len(), h["players"].as_array().unwrap().len()), (1, 2));
}
#[tokio::test]
async fn dropped_player_gets_the_same_seat_back() {
    let s = server(|_| {}).await;
    let (id, code) = room(&s).await;
    let (a, w) = hello(&s, "Ada", json!({"code": code})).await;
    admin(&s, "POST", &format!("/admin/rooms/{id}/start"), json!({})).await;
    drop(a);
    tokio::time::sleep(Duration::from_millis(300)).await;
    let v = admin(&s, "GET", "/admin/status", json!({})).await;
    assert_eq!(v["rooms"][0]["players"][0]["connected"], false);
    let (mut a, again) = hello(&s, "Ada", json!({"session": w["session"]})).await;
    assert_eq!(again["player_id"], w["player_id"]);
    until(&mut a, |v| v["t"] == "match_start").await;
    until(&mut a, |v| v["t"] == "snapshot").await;
}
#[tokio::test]
async fn strangers_old_versions_and_guessers_are_refused() {
    let s = server(|_| {}).await;
    let (_, code) = room(&s).await;
    assert_eq!(hello(&s, "X", json!({"code": code, "protocol": 99})).await.1["t"], "reject");
    let wrong = if code == "000000" { "000001" } else { "000000" };
    for _ in 0..10 { assert_eq!(hello(&s, "X", json!({"code": wrong})).await.1["t"], "reject"); }
    assert!(hello(&s, "X", json!({"code": code})).await.1["reason"].as_str().unwrap().contains("Too many"));
    assert_eq!(http(&s, "wrong", "GET", "/admin/status", json!({})).await.0, 401);
    let log = admin(&s, "GET", "/admin/logs", json!({})).await.to_string();
    assert!(!log.contains(&code) && !log.contains(KEY), "a secret reached the log");
}
#[tokio::test]
async fn full_rooms_floods_and_junk_are_handled() {
    let s = server(|c| c.room.max_players = 1).await;
    let (_, code) = room(&s).await;
    let (mut a, _) = hello(&s, "Ada", json!({"code": code})).await;
    assert!(hello(&s, "Bo", json!({"code": code})).await.1["reason"].as_str().unwrap().contains("full"));
    for _ in 0..200 { if a.send(Message::text(r#"{"t":"ping","ts":1}"#)).await.is_err() { break; } }
    let closed = timeout(Duration::from_secs(5), async { while let Some(Ok(m)) = a.next().await { if m.is_close() { break; } } }).await;
    assert!(closed.is_ok(), "a flooding client stayed connected");
}
#[tokio::test]
async fn kicking_calibration_and_shutdown_reach_the_phone() {
    let s = server(|_| {}).await;
    let (id, code) = room(&s).await;
    let (mut a, w) = hello(&s, "Ada", json!({"code": code})).await;
    let board = calibration::BOARD.map(|b| [b[0] + 2.0, -0.7, b[1] - 1.0]);
    send(&mut a, json!({"t": "calibration", "points": board})).await;
    let r = until(&mut a, |v| v["t"] == "calibration_result").await;
    assert!(r["ok"] == true && (r["offset"][0].as_f64().unwrap() + 2.0).abs() < 1e-3, "{r}");
    admin(&s, "DELETE", &format!("/admin/rooms/{id}/players/{}", w["player_id"]), json!({})).await;
    until(&mut a, |v| v["t"] == "kicked").await;
    let (mut b, _) = hello(&s, "Bo", json!({"code": code})).await;
    admin(&s, "POST", "/admin/shutdown", json!({})).await;
    until(&mut b, |v| v["t"] == "kicked").await;
    let port = s.addr.port();
    timeout(Duration::from_secs(12), s.wait()).await.expect("server did not stop");
    assert!(TcpStream::connect(("127.0.0.1", port)).await.is_err());
}
#[tokio::test]
async fn port_conflicts_are_reported_and_discovery_answers() {
    let probe = UdpSocket::bind("127.0.0.1:0").await.unwrap();
    let free = { let u = UdpSocket::bind("0.0.0.0:0").await.unwrap(); u.local_addr().unwrap().port() };
    let s = server(|c| { c.lan = true; c.discovery_port = free; }).await;
    let taken = Config { port: s.addr.port(), discovery_port: 0, ..Default::default() };
    assert_eq!(start(taken, None, KEY.into()).await.err().unwrap().kind(), std::io::ErrorKind::AddrInUse);
    let mut buf = [0; 512];
    let mut got = None;
    for _ in 0..10 {
        probe.send_to(DISCOVERY_PROBE, ("127.0.0.1", free)).await.unwrap();
        if let Ok(Ok((n, _))) = timeout(Duration::from_millis(500), probe.recv_from(&mut buf)).await { got = Some(serde_json::from_slice::<Value>(&buf[..n]).unwrap()); break; }
    }
    assert_eq!(got.expect("no discovery reply")["port"], s.addr.port());
}
#[tokio::test]
async fn home_network_joins_need_no_code_unless_the_host_says_so() {
    let s = server(|_| {}).await;
    assert_eq!(hello(&s, "Ada", json!({})).await.1["t"], "welcome");
    assert_eq!(hello(&s, "Bo", json!({"code": ""})).await.1["t"], "welcome");
    let s = server(|c| c.open_lan = false).await;
    assert_eq!(hello(&s, "Ada", json!({})).await.1["t"], "reject");
}
#[tokio::test]
async fn the_leader_sets_up_a_full_4v4_and_others_cannot() {
    let s = server(|c| c.room.bots = 3).await;
    let ((mut a, wa), (mut b, _)) = (hello(&s, "Ada", json!({})).await, hello(&s, "Bo", json!({})).await);
    let setup = |mode: &str| json!({"t": "setup", "mode": mode, "map": "void_station", "bots": 3, "difficulty": "hard"});
    send(&mut b, setup("infection")).await;
    send(&mut b, json!({"t": "team", "team": 2})).await;
    let l = until(&mut a, |v| v["t"] == "lobby" && v["players"][1]["team"] == 2).await;
    assert_eq!((&l["mode"], &l["leader"]), (&json!("free_for_all"), &wa["player_id"]), "a guest changed the room");
    send(&mut a, setup("team_deathmatch")).await;
    send(&mut a, json!({"t": "team", "team": 1})).await;
    send(&mut a, json!({"t": "avatar", "avatar": 3})).await;
    until(&mut b, |v| v["t"] == "lobby" && v["mode"] == "team_deathmatch" && v["map"] == "void_station" && v["players"][0]["team"] == 1).await;
    for w in [&mut a, &mut b] { send(w, json!({"t": "ready", "ready": true})).await; }
    let v = until(&mut a, |v| v["t"] == "snapshot").await;
    let d = v["drones"].as_array().unwrap();
    let side = |t| d.iter().filter(|x| x["team"] == t).count();
    assert_eq!((d.len(), side(1), side(2)), (8, 4, 4));
    assert_eq!((&d[0]["team"], &d[1]["team"], &d[0]["avatar"]), (&json!(1), &json!(2), &json!(3)));
}

async fn page(s: &Server, path: &str, host: &str) -> String {
    let mut t = TcpStream::connect(("127.0.0.1", s.addr.port())).await.unwrap();
    t.write_all(format!("GET {path} HTTP/1.1\r\nHost: {host}\r\nConnection: close\r\n\r\n").as_bytes()).await.unwrap();
    let mut r = String::new(); t.read_to_string(&mut r).await.unwrap(); r
}
#[tokio::test]
async fn the_invite_is_a_web_link_whose_page_opens_the_game() {
    let s = server(|c| c.name = "Sam's <b>PC".into()).await;
    let (id, _) = room(&s).await;
    let link = admin(&s, "POST", &format!("/admin/rooms/{id}/invite"), json!({})).await["link"].as_str().unwrap().to_string();
    let (host, path) = link.strip_prefix("http://").unwrap().split_once('/').unwrap();
    let key = path.strip_prefix("join?k=").unwrap();
    let p = page(&s, &format!("/{path}"), host).await;
    assert!(p.starts_with("HTTP/1.1 200") && p.contains(&format!("intent://join?h={host}&amp;k={key}&amp;v=1#Intent;scheme=lightforge;package=io.github.apzxcore.lightforge;")), "{p}");
    assert!(p.contains("Sam's &lt;b&gt;PC") && !p.contains("@OPEN@") && !p.contains("@HOST@"));
    // The page must not hand out a way in, or echo markup, when the link or address is made up.
    let bad = page(&s, "/join?k=%22%3E%3Cscript%3E", "\"><script>").await;
    assert!(bad.starts_with("HTTP/1.1 4") || !bad.contains("<script"), "{bad}");
    assert_eq!(hello(&s, "Zed", json!({"token": key})).await.1["t"], "welcome");
}
