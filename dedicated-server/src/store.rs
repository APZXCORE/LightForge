use crate::log::now_ms;
use lightforge_protocol::*;
use rusqlite::{params, Connection};
use serde_json::{json, Value};
use std::{path::Path, sync::Mutex};

/// Copies a database consistently, even while a server is writing to it.
pub fn snapshot(from: &Path, to: &Path) -> rusqlite::Result<()> {
    Connection::open(from)?.execute("VACUUM INTO ?", [to.to_string_lossy()]).map(|_| ())
}

pub struct Store(Mutex<Connection>);
impl Store {
    /// `None` keeps everything in memory.
    pub fn open(path: Option<&Path>) -> rusqlite::Result<Self> {
        let c = match path { Some(p) => Connection::open(p)?, None => Connection::open_in_memory()? };
        c.execute_batch("PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL;
            CREATE TABLE IF NOT EXISTS matches(id INTEGER PRIMARY KEY, ended INTEGER, room TEXT, mode TEXT, map TEXT, winner TEXT, seconds INTEGER, standings TEXT);
            CREATE TABLE IF NOT EXISTS players(name TEXT PRIMARY KEY, matches INTEGER, wins INTEGER, kills INTEGER, deaths INTEGER, assists INTEGER, last_seen INTEGER);")?;
        Ok(Self(Mutex::new(c)))
    }
    pub fn save(&self, room: &str, mode: Mode, map: Map, winner: &str, seconds: u32, s: &[Standing]) -> rusqlite::Result<()> {
        let mut c = self.0.lock().unwrap();
        let tx = c.transaction()?;
        let name = |v: Value| v.as_str().unwrap_or("").to_string();
        tx.execute("INSERT INTO matches(ended,room,mode,map,winner,seconds,standings) VALUES(?,?,?,?,?,?,?)",
            params![now_ms() as i64, room, name(json!(mode)), name(json!(map)), winner, seconds, json!(s).to_string()])?;
        for p in s.iter().filter(|p| !p.bot) {
            tx.execute("INSERT INTO players VALUES(?1,1,?2,?3,?4,?5,?6) ON CONFLICT(name) DO UPDATE SET matches=matches+1, wins=wins+?2, kills=kills+?3, deaths=deaths+?4, assists=assists+?5, last_seen=?6",
                params![p.name, p.won, p.kills, p.deaths, p.assists, now_ms() as i64])?;
        }
        tx.commit()
    }
    pub fn history(&self) -> rusqlite::Result<Value> {
        let c = self.0.lock().unwrap();
        let mut q = c.prepare("SELECT ended,room,mode,map,winner,seconds,standings FROM matches ORDER BY id DESC LIMIT 100")?;
        let matches = q.query_map([], |r| Ok(json!({"ended": r.get::<_, i64>(0)?, "room": r.get::<_, String>(1)?, "mode": r.get::<_, String>(2)?, "map": r.get::<_, String>(3)?, "winner": r.get::<_, String>(4)?, "seconds": r.get::<_, i64>(5)?,
            "standings": serde_json::from_str::<Value>(&r.get::<_, String>(6)?).unwrap_or_default()})))?.collect::<Result<Vec<_>, _>>()?;
        let mut q = c.prepare("SELECT name,matches,wins,kills,deaths,assists,last_seen FROM players ORDER BY last_seen DESC LIMIT 200")?;
        let players = q.query_map([], |r| Ok(json!({"name": r.get::<_, String>(0)?, "matches": r.get::<_, i64>(1)?, "wins": r.get::<_, i64>(2)?, "kills": r.get::<_, i64>(3)?, "deaths": r.get::<_, i64>(4)?, "assists": r.get::<_, i64>(5)?, "last_seen": r.get::<_, i64>(6)?})))?.collect::<Result<Vec<_>, _>>()?;
        Ok(json!({"matches": matches, "players": players}))
    }
}
