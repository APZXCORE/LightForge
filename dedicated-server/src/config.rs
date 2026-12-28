use lightforge_protocol::*;
use serde::{Deserialize, Serialize};
use std::{fs, io, path::Path};

#[derive(Serialize, Deserialize, Clone, Debug)]
#[serde(default)]
pub struct Config {
    pub name: String,
    pub port: u16,
    /// UDP port answering "who is hosting?" probes. 0 turns discovery off.
    pub discovery_port: u16,
    /// false listens on this computer only.
    pub lan: bool,
    /// false refuses players whose address is not on a private network. Leave off unless you set up port forwarding.
    pub allow_public: bool,
    /// true lets phones on this network join without a code. Everyone else always needs one.
    pub open_lan: bool,
    pub room: RoomSettings,
}
impl Default for Config {
    fn default() -> Self { Self { name: "LIGHTFORGE Host".into(), port: DEFAULT_PORT, discovery_port: DISCOVERY_PORT, lan: true, allow_public: false, open_lan: true, room: RoomSettings::default() } }
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(default)]
pub struct RoomSettings { pub mode: Mode, pub map: Map, pub bots: u8, pub difficulty: Difficulty, pub max_players: u8, pub time_limit: u16, pub score_limit: u16 }
impl Default for RoomSettings {
    fn default() -> Self { Self { mode: Mode::FreeForAll, map: Map::NeonCity, bots: 3, difficulty: Difficulty::Normal, max_players: 8, time_limit: 300, score_limit: 20 } }
}
impl RoomSettings {
    pub fn check(&self) -> Result<(), String> {
        if !(1..=16).contains(&self.max_players) { return Err("Player limit must be 1 to 16.".into()); }
        if self.bots > 12 { return Err("Bots must be 0 to 12.".into()); }
        if !(30..=3600).contains(&self.time_limit) { return Err("Match length must be 30 to 3600 seconds.".into()); }
        if !(1..=999).contains(&self.score_limit) { return Err("Score limit must be 1 to 999.".into()); }
        Ok(())
    }
}

/// Loads the file, or creates it with defaults. A damaged file is an error, never silently replaced.
pub fn load(path: &Path) -> io::Result<Config> {
    match fs::read_to_string(path) {
        Ok(s) => {
            let c: Config = serde_json::from_str(&s).map_err(|e| io::Error::new(io::ErrorKind::InvalidData, format!("{}: {e}", path.display())))?;
            c.room.check().map_err(|e| io::Error::new(io::ErrorKind::InvalidData, e))?;
            Ok(c)
        }
        Err(e) if e.kind() == io::ErrorKind::NotFound => { let c = Config::default(); fs::write(path, serde_json::to_string_pretty(&c)?)?; Ok(c) }
        Err(e) => Err(e),
    }
}
