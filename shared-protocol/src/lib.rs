//! Wire types shared by the server, the host app and tests. JSON over WebSocket.
use serde::{Deserialize, Serialize};

pub mod calibration;

pub const PROTOCOL_VERSION: u32 = 1;
pub const DEFAULT_PORT: u16 = 47800;
pub const DISCOVERY_PORT: u16 = 47801;
pub const DISCOVERY_PROBE: &[u8] = b"LIGHTFORGE?1";

macro_rules! wire_enum {
    ($name:ident { $($v:ident),+ $(,)? }) => {
        #[derive(Serialize, Deserialize, Clone, Copy, PartialEq, Eq, Hash, Debug)]
        #[serde(rename_all = "snake_case")]
        pub enum $name { $($v),+ }
        impl $name { pub const ALL: &'static [$name] = &[$($name::$v),+]; }
    };
}
wire_enum!(Mode { FreeForAll, TeamDeathmatch, CoreRush, KingOfTheArena, Survival, Infection, ReactorDefense, BattleRoyale });
wire_enum!(Map { NeonCity, QuantumReactor, VoidStation, CyberUnderground, AlienFrontier, EnergyLaboratory });
wire_enum!(Weapon { M1911, M416, Akm, Ump45, Mp5, Aug, Kar98k, Awm, M1014, Rpg7, Flamethrower, Claymore });
// What a piece of cover looks like. Its box is what stops shots.
wire_enum!(Prop { Building, Crate, Car, Tree, Barrier });
wire_enum!(Ability { EmpBlast, TimeDistortion, GravityField, Overcharge, HolographicDecoy, HealingBeat });
wire_enum!(Perk { Sprinter, QuickHands, Medic, Bulwark, Acrobat, Bloodlust });
wire_enum!(Difficulty { Easy, Normal, Hard, Extreme });
wire_enum!(PickupKind { Health, Armor, Energy, Weapon });
wire_enum!(DropState { Landed, Plane, Falling, Parachute });
wire_enum!(FieldKind { Time, Gravity, Bomb, Heal });

/// Button bits in [`Input::buttons`].
pub mod button {
    pub const PRIMARY: u16 = 1;
    pub const SECONDARY: u16 = 2;
    pub const DASH: u16 = 4;
    pub const SHIELD: u16 = 8;
    pub const ABILITY: u16 = 16;
    pub const RELOAD: u16 = 32;
    /// Swap the main weapon for one lying nearby.
    pub const TAKE: u16 = 64;
    pub const JUMP: u16 = 128;
    /// Throw down an ice wall.
    pub const WALL: u16 = 256;
    pub const CROUCH: u16 = 512;
}

#[derive(Serialize, Deserialize, Clone, Copy, Debug, Default, PartialEq)]
pub struct Input {
    pub seq: u32,
    pub mx: f32,
    pub my: f32,
    pub aim: f32,
    #[serde(default)]
    pub buttons: u16,
}

#[derive(Serialize, Deserialize, Clone, Copy, Debug, PartialEq)]
pub struct Loadout { pub primary: Weapon, pub secondary: Weapon, pub ability: Ability, #[serde(default = "sprinter")] pub perk: Perk }
fn sprinter() -> Perk { Perk::Sprinter }
impl Default for Loadout {
    fn default() -> Self {
        Self { primary: Weapon::M416, secondary: Weapon::M1911, ability: Ability::EmpBlast, perk: Perk::Sprinter }
    }
}

#[derive(Serialize, Deserialize, Clone, Debug)]
#[serde(tag = "t", rename_all = "snake_case")]
pub enum ClientMsg {
    /// Must be first. Supply `session` to resume, otherwise `token` (from the QR) or `code`.
    Hello {
        protocol: u32, name: String,
        #[serde(default)] avatar: u8,
        #[serde(default)] token: Option<String>,
        #[serde(default)] code: Option<String>,
        #[serde(default)] session: Option<String>,
    },
    Input(Input),
    Loadout(Loadout),
    Team { team: u8 },
    Ready { ready: bool },
    /// Character in the low 4 bits, outfit in the next 3.
    Avatar { avatar: u8 },
    /// Only the room leader (the longest-connected player) may send this, and only between matches.
    Setup { mode: Mode, map: Map, bots: u8, difficulty: Difficulty },
    /// The four board corners in the phone's own AR space, in printed order.
    Calibration { points: [[f32; 3]; 4] },
    Ping { ts: f64 },
    Leave,
}

#[derive(Serialize, Deserialize, Clone, Debug)]
#[serde(tag = "t", rename_all = "snake_case")]
pub enum ServerMsg {
    Welcome { protocol: u32, player_id: u16, session: String, server_name: String, weapons: Vec<WeaponInfo> },
    Reject { reason: String },
    Lobby(LobbyState),
    MatchStart { mode: Mode, map: MapData },
    Snapshot(Box<Snapshot>),
    MatchEnd { winner: String, standings: Vec<Standing> },
    CalibrationResult { ok: bool, error_m: f32, yaw: f32, offset: [f32; 3], message: String },
    Pong { ts: f64 },
    Kicked { reason: String },
}

#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct WeaponInfo {
    pub weapon: Weapon, pub damage: f32, pub interval: f32, pub magazine: u16, pub reload: f32, pub range: f32, pub splash: f32,
    /// Share of damage that ignores armour, 0 to 1.
    pub pierce: f32,
}

#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct LobbyState {
    pub room: String, pub mode: Mode, pub map: Map, pub bots: u8, pub difficulty: Difficulty,
    pub max_players: u8, pub in_match: bool, pub leader: Option<u16>, pub players: Vec<LobbyPlayer>,
}
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct LobbyPlayer {
    pub id: u16, pub name: String, pub avatar: u8, pub team: u8, pub ready: bool,
    pub connected: bool, pub calibrated: bool, pub ping_ms: u32,
}

#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct MapData { pub id: Map, pub half: f32, pub walls: Vec<Wall>, pub spawns: Vec<[f32; 2]>, pub zone_radius: f32 }
#[derive(Serialize, Deserialize, Clone, Copy, Debug)]
pub struct Wall { pub x: f32, pub y: f32, pub hx: f32, pub hy: f32, pub h: f32, pub kind: Prop }

#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct Snapshot {
    pub tick: u32, pub time_left: f32, pub drones: Vec<DroneView>, pub shots: Vec<ShotView>,
    pub fields: Vec<FieldView>, pub decoys: Vec<DecoyView>, pub ice: Vec<IceView>, pub pickups: Vec<PickupView>,
    pub objective: Objective, pub events: Vec<Event>,
}
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct DroneView {
    pub id: u16, pub name: String, pub avatar: u8, pub bot: bool, pub team: u8, pub x: f32, pub y: f32, pub z: f32, pub vx: f32, pub vy: f32, pub aim: f32,
    pub hp: f32, pub armor: f32, pub energy: f32, pub shield: bool, pub alive: bool, pub respawn: f32,
    pub primary: Weapon, pub secondary: Weapon, pub ability: Ability,
    pub ammo: [u16; 2], pub reload: [f32; 2], pub dash_cd: f32, pub ability_cd: f32,
    pub stunned: bool, pub burning: bool, pub overcharged: bool, pub protected: bool, pub drop: DropState, pub crouched: bool, pub exposed: bool, pub walls: u8, pub wall_cd: f32,
    pub kills: u16, pub deaths: u16, pub assists: u16, pub score: i32, pub ack: u32,
}
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct ShotView { pub id: u32, pub weapon: Weapon, pub owner: u16, pub x: f32, pub y: f32, pub vx: f32, pub vy: f32 }
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct FieldView { pub kind: FieldKind, pub owner: u16, pub x: f32, pub y: f32, pub r: f32, pub left: f32 }
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct DecoyView { pub owner: u16, pub team: u8, pub x: f32, pub y: f32, pub aim: f32 }
/// A thrown wall. `hp` runs from 1 down to 0.
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct IceView { pub id: u32, pub x: f32, pub y: f32, pub hx: f32, pub hy: f32, pub h: f32, pub hp: f32 }
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct PickupView { pub kind: PickupKind, pub x: f32, pub y: f32, pub ready: bool, pub weapon: Option<Weapon> }
#[derive(Serialize, Deserialize, Clone, Debug, Default)]
pub struct Objective {
    pub team_score: [f32; 2], pub wave: u16, pub enemies_left: u16,
    pub reactor_hp: f32, pub reactor_max: f32,
    /// The drop plane while it is crossing: x, y, height, heading.
    pub plane: Option<[f32; 4]>,
    /// Safe zone in battle royale: x, y, radius now, radius it is closing to.
    pub safe: Option<[f32; 4]>, pub alive: u16,
    pub core: Option<[f32; 2]>, pub core_holder: Option<u16>, pub zone_holder: Option<u16>, pub contested: bool,
}

/// One-shot things clients turn into effects, sound and damage indicators.
#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(tag = "e", rename_all = "snake_case")]
pub enum Event {
    Fire { id: u16, weapon: Weapon, x: f32, y: f32, tx: f32, ty: f32 },
    /// `fx`,`fy` is where the damage came from, for directional indicators. Victim 0 is the reactor.
    /// `absorbed` was stopped by shield and armour; `burn` marks fire damage over time.
    Hit { attacker: u16, victim: u16, amount: f32, absorbed: f32, burn: bool, x: f32, y: f32, fx: f32, fy: f32 },
    Kill { killer: u16, victim: u16, weapon: Option<Weapon>, assist: Option<u16>, x: f32, y: f32 },
    Explosion { weapon: Weapon, x: f32, y: f32, r: f32 },
    Dash { id: u16, x: f32, y: f32 },
    AbilityUsed { id: u16, ability: Ability, x: f32, y: f32 },
    Pickup { id: u16, kind: PickupKind },
    Spawn { id: u16, x: f32, y: f32 },
    Infected { id: u16, by: u16 },
    Wave { number: u16 },
    IceUp { id: u16, x: f32, y: f32 },
    IceBroken { x: f32, y: f32 },
}

#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct Standing { pub id: u16, pub name: String, pub bot: bool, pub team: u8, pub score: i32, pub kills: u16, pub deaths: u16, pub assists: u16, pub damage: u32, pub won: bool }
