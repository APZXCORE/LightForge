use crate::{ai::{self, Brain, Nav}, data::*, geom::*};
use lightforge_protocol::*;

pub const TICK: f32 = 1.0 / 30.0;
pub const RADIUS: f32 = 0.6;
const SPEED: f32 = 7.5;
const ICE_MAX: u8 = 2;
const ICE_HP: f32 = 260.0;
const ICE_TIME: f32 = 14.0;
/// Cover this low can be shot over.
const LOW: f32 = 1.8;
const GRAVITY: f32 = 18.0;
const JUMP: f32 = 6.2;
/// Enough to clear a car or crate, used when low cover is right in front of you.
const VAULT: f32 = 7.9;

#[derive(Clone, Debug)]
pub struct Config { pub mode: Mode, pub map: Map, pub time_limit: f32, pub score_limit: i32, pub seed: u64, pub difficulty: Difficulty }
impl Default for Config {
    fn default() -> Self { Self { mode: Mode::FreeForAll, map: Map::NeonCity, time_limit: 300.0, score_limit: 20, seed: 1, difficulty: Difficulty::Normal } }
}

#[derive(Clone)]
pub struct Drone {
    pub id: u16, pub name: String, pub avatar: u8, pub bot: bool, pub enemy_ai: bool, pub difficulty: Difficulty, pub team: u8, pub load: Loadout,
    pub pos: V2, pub vel: V2, pub aim: f32, pub hp: f32, pub armor: f32, pub energy: f32, pub shield: bool,
    pub alive: bool, pub respawn: f32, pub protect: f32, pub input: Input, pub held: u16, pub ammo: [u16; 2], pub reload: [f32; 2], pub gap: [f32; 2],
    pub dash: f32, pub dash_cd: f32, pub ability_cd: f32, pub stun: f32, pub over: f32, pub burn: f32, pub burn_by: u16, pub burn_tick: f32, pub swap: f32, pub z: f32, pub vz: f32, pub crouch: bool, pub drop: DropState, pub exposed: f32, pub ice: u8, pub ice_cd: f32,
    pub kills: u16, pub deaths: u16, pub assists: u16, pub score: f32, pub dealt: f32, pub hurt_by: Vec<(u16, f32)>, pub last_hit: f32, pub brain: Brain,
}
#[derive(Clone)]
pub struct Shot { pub id: u32, pub weapon: Weapon, pub owner: u16, pub team: u8, pub from: V2, pub pos: V2, pub vel: V2, pub left: f32, pub mult: f32, pub hit: Vec<u16>, pub z: f32 }
/// Thrown cover. Its box also sits in `World::map.walls`, after the fixed ones.
pub struct Ice { pub id: u32, pub wall: Wall, pub hp: f32, pub left: f32 }
pub struct Field { pub kind: FieldKind, pub owner: u16, pub team: u8, pub pos: V2, pub r: f32, pub left: f32, pub mult: f32 }
pub struct Decoy { pub owner: u16, pub team: u8, pub pos: V2, pub vel: V2, pub hp: f32, pub left: f32 }
pub struct Pickup { pub kind: PickupKind, pub pos: V2, pub wait: f32, pub weapon: Option<Weapon> }

pub struct World {
    pub cfg: Config, pub map: MapData, pub nav: Nav, pub rng: Rng, pub tick: u32, pub time: f32,
    pub drones: Vec<Drone>, pub shots: Vec<Shot>, pub fields: Vec<Field>, pub decoys: Vec<Decoy>, pub ice: Vec<Ice>, fixed: usize, pub pickups: Vec<Pickup>,
    pub events: Vec<Event>, pub team_score: [f32; 2], pub wave: u16, pub wave_wait: f32,
    pub reactor: f32, pub core: V2, pub core_holder: Option<u16>, pub zone_holder: Option<u16>, pub contested: bool,
    pub plane_dir: V2, pub zone_r: f32, zone_tick: f32, pub over: Option<String>, next_id: u16, next_shot: u32,
}
const REACTOR_HP: f32 = 2700.0;
/// Battle royale zone: (seconds at which this radius is reached, radius).
pub const ZONES: [(f32, f32); 9] = [(0.0, 145.0), (55.0, 145.0), (100.0, 78.0), (125.0, 78.0), (160.0, 42.0), (180.0, 42.0), (210.0, 17.0), (225.0, 17.0), (260.0, 0.0)];
/// The drop plane: height, and seconds to cross the map.
pub const PLANE_Z: f32 = 75.0;
pub const PLANE_TIME: f32 = 16.0;
const CHUTE_Z: f32 = 26.0;
const REACTOR_R: f32 = 1.8;
/// AI wave enemies use ids from here up, so they never collide with player ids.
const AI_ID: u16 = 10_000;

impl World {
    pub fn new(cfg: Config) -> Self {
        let royale = cfg.mode == Mode::BattleRoyale;
        let map = if royale { big_map(cfg.map) } else { map(cfg.map) };
        let mut rng = Rng(cfg.seed);
        let place = |x: f32, y: f32| push_out(v(x, y), 0.6, map.half, &map.walls);
        let mut pickups: Vec<Pickup> = if royale { vec![] } else { PICKUPS.iter().map(|&(kind, x, y)| Pickup { kind, pos: place(x, y), wait: 0.0, weapon: None }).collect() };
        if royale {
            for k in 0..190 {
                let pos = place(rng.range(4.0 - BIG, BIG - 4.0), rng.range(4.0 - BIG, BIG - 4.0));
                let kind = match k { 0..=112 => PickupKind::Weapon, 113..=150 => PickupKind::Health, _ => PickupKind::Armor };
                let weapon = (kind == PickupKind::Weapon).then(|| Weapon::ALL[1 + rng.pick(Weapon::ALL.len() - 1)]);
                pickups.push(Pickup { kind, pos, wait: 0.0, weapon });
            }
        }
        let plane_dir = V2::from_angle(rng.range(0.0, std::f32::consts::TAU));
        Self {
            nav: Nav::new(&map), rng, tick: 0, time: 0.0, drones: vec![], shots: vec![], fields: vec![], decoys: vec![], ice: vec![], fixed: map.walls.len(),
            pickups,
            events: vec![], team_score: [0.0; 2], wave: 0, wave_wait: 3.0,
            reactor: if cfg.mode == Mode::ReactorDefense { REACTOR_HP } else { 0.0 },
            core: v(0.0, 0.0), core_holder: None, zone_holder: None, contested: false, plane_dir, zone_r: ZONES[0].1, zone_tick: 1.0, over: None, next_id: AI_ID, next_shot: 1, map, cfg,
        }
    }
    pub fn waves(&self) -> bool { matches!(self.cfg.mode, Mode::Survival | Mode::ReactorDefense) }

    /// Adds a player or a bot. `team` is honoured only in team deathmatch.
    pub fn add(&mut self, id: u16, name: &str, load: Loadout, team: u8, bot: Option<Difficulty>) {
        let team = match self.cfg.mode {
            Mode::TeamDeathmatch => if team == 1 || team == 2 { team } else {
                let n = |t| self.drones.iter().filter(|d| d.team == t).count();
                if n(1) <= n(2) { 1 } else { 2 }
            },
            Mode::Survival | Mode::ReactorDefense | Mode::Infection => 1,
            _ => 0,
        };
        self.push(id, name, load, team, bot, false);
    }
    fn push(&mut self, id: u16, name: &str, mut load: Loadout, team: u8, bot: Option<Difficulty>, enemy_ai: bool) {
        // Everyone drops in equal; better guns are found, not chosen.
        if self.cfg.mode == Mode::BattleRoyale { load.primary = Weapon::M1911; load.secondary = Weapon::M1911; }
        self.drones.push(Drone {
            id, name: name.into(), avatar: (id.wrapping_mul(37) % 128) as u8, bot: bot.is_some(), enemy_ai, difficulty: bot.unwrap_or(Difficulty::Normal), team, load, pos: v(0.0, 0.0), vel: v(0.0, 0.0), aim: 0.0,
            hp: 0.0, armor: 0.0, energy: 0.0, shield: false, alive: false, respawn: 0.0, protect: 0.0, input: Input::default(), held: 0, ammo: [0; 2], reload: [0.0; 2], gap: [0.0; 2],
            dash: 0.0, dash_cd: 0.0, ability_cd: 0.0, stun: 0.0, over: 0.0, burn: 0.0, burn_by: 0, burn_tick: 0.0, swap: 0.0, z: 0.0, vz: 0.0, crouch: false, drop: DropState::Landed, exposed: 0.0, ice: ICE_MAX, ice_cd: 0.0, kills: 0, deaths: 0, assists: 0, score: 0.0, dealt: 0.0, hurt_by: vec![], last_hit: -99.0, brain: Brain::default(),
        });
        let i = self.drones.len() - 1;
        self.spawn(i);
    }
    pub fn remove(&mut self, id: u16) {
        if self.core_holder == Some(id) { self.core_holder = None; }
        self.drones.retain(|d| d.id != id);
    }
    /// Client input is only a request: junk is dropped, magnitude is clamped, and stale packets are ignored.
    pub fn set_input(&mut self, id: u16, mut i: Input) -> bool {
        if ![i.mx, i.my, i.aim].iter().all(|f| f.is_finite()) || i.aim.abs() > 1000.0 { return false; }
        let l = i.mx.hypot(i.my);
        if !l.is_finite() { return false; }
        if l > 1.0 { i.mx /= l; i.my /= l; }
        match self.drones.iter_mut().find(|d| d.id == id && !d.bot) {
            Some(d) if i.seq > d.input.seq || d.input.seq == 0 => { d.input = i; true }
            _ => false,
        }
    }
    pub fn hostile(&self, a: &Drone, b: &Drone) -> bool { a.id != b.id && (a.team == 0 || a.team != b.team) }

    fn spawn(&mut self, i: usize) {
        let me = self.drones[i].clone();
        let mut spots: Vec<V2> = self.map.spawns.iter().map(|s| v(s[0], s[1])).collect();
        if self.cfg.mode == Mode::TeamDeathmatch { spots.retain(|s| (s.y < 0.0) == (me.team == 1)); }
        if self.waves() && me.team == 1 { spots = (0..8).map(|k| push_out(V2::from_angle(k as f32 * 0.785) * 5.0, 0.8, self.map.half, &self.map.walls)).collect(); }
        // Farthest from enemies, with a little randomness so spawns cannot be camped.
        let mut best = (f32::MIN, spots[0]);
        for s in spots {
            let near = self.drones.iter().filter(|d| d.alive && d.id != me.id).map(|d| (d.pos - s).len() * if self.hostile(&me, d) { 1.0 } else { 3.0 }).fold(40.0, f32::min);
            let k = near + self.rng.range(0.0, 5.0);
            if k > best.0 { best = (k, s); }
        }
        let grunt = me.enemy_ai;
        let d = &mut self.drones[i];
        d.pos = best.1; d.vel = v(0.0, 0.0); d.aim = (v(0.0, 0.0) - d.pos).angle();
        d.hp = if grunt { 40.0 } else { 100.0 }; d.armor = if grunt || self.cfg.mode == Mode::BattleRoyale { 0.0 } else { 50.0 }; d.energy = 100.0;
        d.alive = true; d.protect = if grunt { 0.0 } else { 1.5 }; d.stun = 0.0; d.over = 0.0; d.dash = 0.0; d.burn = 0.0; d.z = 0.0; d.vz = 0.0; d.ice = ICE_MAX; d.ice_cd = 0.0; d.exposed = 0.0;
        d.ammo = [spec(d.load.primary).mag, spec(d.load.secondary).mag]; d.reload = [0.0; 2]; d.hurt_by.clear();
        let id = d.id;
        if self.cfg.mode == Mode::BattleRoyale {
            let at = self.plane();
            let late = self.time >= PLANE_TIME;
            let d = &mut self.drones[i];
            d.pos = at; d.z = PLANE_Z; d.drop = if late { DropState::Falling } else { DropState::Plane }; d.aim = 0.0;
        }
        let p = self.drones[i].pos;
        self.events.push(Event::Spawn { id, x: p.x, y: p.y });
    }
    /// Where the plane is now.
    pub fn plane(&self) -> V2 { self.plane_dir * ((self.time / PLANE_TIME).min(1.0) * 2.0 - 1.0) * (BIG * 0.92) }
    /// Riding, falling and gliding. Nobody can shoot or be shot until they land.
    fn step_drop(&mut self, i: usize, dt: f32) {
        let plane = self.plane();
        let over = self.time >= PLANE_TIME;
        let d = &mut self.drones[i];
        d.protect = 0.3;
        d.aim = d.input.aim;
        let pressed = d.input.buttons & !d.held;
        d.held = d.input.buttons;
        if d.drop == DropState::Plane {
            d.pos = plane; d.z = PLANE_Z; d.vel = self.plane_dir * (BIG * 1.84 / PLANE_TIME);
            if over || pressed & button::JUMP != 0 { d.drop = DropState::Falling; d.vz = 0.0; }
            return;
        }
        let ground = floor_at(d.pos, d.z, &self.map.walls);
        if d.drop == DropState::Falling && (d.z < CHUTE_Z + ground || pressed & button::JUMP != 0) { d.drop = DropState::Parachute; }
        let glide = d.drop == DropState::Parachute;
        let (speed, sink) = if glide { (9.5, 5.5) } else { (15.0, 17.0) };
        let wish = v(d.input.mx, d.input.my);
        d.vel = d.vel + (wish * speed - d.vel) * (1.0 - (-2.5 * dt).exp());
        d.vz = d.vz + (-sink - d.vz) * (1.0 - (-3.0 * dt).exp());
        d.pos = push_out_at(d.pos + d.vel * dt, d.z, RADIUS, self.map.half, &self.map.walls);
        d.z += d.vz * dt;
        let ground = floor_at(d.pos, d.z - d.vz * dt, &self.map.walls);
        if d.z <= ground { d.z = ground; d.vz = 0.0; d.drop = DropState::Landed; d.protect = 1.0; }
    }

    pub fn step(&mut self) {
        if self.over.is_some() { return; }
        let dt = TICK;
        self.tick += 1;
        self.time += dt;
        for i in 0..self.drones.len() {
            if self.drones[i].bot && self.drones[i].alive { let inp = ai::think(self, i, dt); self.drones[i].input = inp; }
        }
        for i in 0..self.drones.len() { self.step_burn(i, dt); }
        for i in 0..self.drones.len() { self.step_drone(i, dt); }
        self.step_fields(dt);
        self.step_shots(dt);
        self.step_ice(dt);
        for d in &mut self.decoys { d.left -= dt; d.pos = push_out(d.pos + d.vel * dt, RADIUS, self.map.half, &self.map.walls); }
        self.decoys.retain(|d| d.left > 0.0 && d.hp > 0.0);
        self.step_pickups(dt);
        self.step_mode(dt);
    }

    /// How much hostile time fields slow something down.
    fn slow(&self, pos: V2, owner: u16, team: u8) -> f32 {
        let hit = self.fields.iter().any(|f| f.kind == FieldKind::Time && f.owner != owner && (team == 0 || f.team != team) && (f.pos - pos).len() < f.r);
        if hit { 0.45 } else { 1.0 }
    }

    fn step_burn(&mut self, i: usize, dt: f32) {
        let d = &mut self.drones[i];
        if !d.alive || d.burn <= 0.0 { return; }
        d.burn -= dt;
        d.burn_tick -= dt;
        if d.burn_tick > 0.0 { return; }
        d.burn_tick = 0.5;
        let (id, by, pos) = (d.id, d.burn_by, d.pos);
        self.hurt(Hit::Drone(id), by, 4.0, Some(Weapon::Flamethrower), pos, pos, true);
    }

    fn step_drone(&mut self, i: usize, dt: f32) {
        if !self.drones[i].alive {
            self.drones[i].respawn -= dt;
            let ready = self.drones[i].respawn <= 0.0 && !self.drones[i].enemy_ai && !matches!(self.cfg.mode, Mode::Survival | Mode::BattleRoyale);
            if ready { self.spawn(i); }
            return;
        }
        if self.drones[i].drop != DropState::Landed { return self.step_drop(i, dt); }
        let slow = self.slow(self.drones[i].pos, self.drones[i].id, self.drones[i].team);
        let infected = self.cfg.mode == Mode::Infection && self.drones[i].team == 2;
        let carrying = self.core_holder == Some(self.drones[i].id);
        let d = &mut self.drones[i];
        for t in d.gap.iter_mut().chain([&mut d.dash_cd, &mut d.ability_cd, &mut d.protect, &mut d.stun, &mut d.over, &mut d.swap, &mut d.exposed]) { *t = (*t - dt).max(0.0); }
        for s in 0..2 {
            if d.reload[s] > 0.0 {
                d.reload[s] -= dt * if d.load.perk == Perk::QuickHands { 1.35 } else { 1.0 };
                if d.reload[s] <= 0.0 { d.reload[s] = 0.0; d.ammo[s] = spec([d.load.primary, d.load.secondary][s]).mag; }
            }
        }
        // Medic mends slowly once out of trouble.
        if d.load.perk == Perk::Medic && !d.enemy_ai && self.time - d.last_hit > 5.0 { d.hp = (d.hp + 3.0 * dt).min(100.0); }
        let stunned = d.stun > 0.0;
        let b = if stunned { 0 } else { d.input.buttons };
        let pressed = b & !d.held;
        d.held = b;
        if !stunned { d.aim = d.input.aim; }
        let wish = v(d.input.mx, d.input.my);
        d.crouch = b & button::CROUCH != 0 && !infected && d.z <= 0.05;
        if d.ice < ICE_MAX { d.ice_cd -= dt; if d.ice_cd <= 0.0 { d.ice += 1; d.ice_cd = 11.0; } }
        let throw_ice = pressed & button::WALL != 0 && d.ice > 0 && !infected && !d.enemy_ai;
        if throw_ice { if d.ice == ICE_MAX { d.ice_cd = 11.0; } d.ice -= 1; }
        d.shield = b & button::SHIELD != 0 && !infected && d.energy > 0.0 && (d.shield || d.energy > 12.0);
        d.energy = if d.shield { (d.energy - 26.0 * dt).max(0.0) } else { (d.energy + 11.0 * dt).min(100.0) };
        if pressed & button::DASH != 0 && d.dash_cd <= 0.0 && d.energy >= 15.0 {
            // Dashing also puts out fire.
            d.energy -= 15.0; d.dash = if d.load.perk == Perk::Acrobat { 0.21 } else { 0.16 }; d.dash_cd = if d.load.perk == Perk::Acrobat { 1.9 } else { 2.5 }; d.burn = 0.0;
            d.vel = (if wish.len() > 0.1 { wish.norm() } else { V2::from_angle(d.aim) }) * 30.0;
            self.events.push(Event::Dash { id: d.id, x: d.pos.x, y: d.pos.y });
        }
        if d.dash > 0.0 { d.dash -= dt; }
        else {
            let k = slow * if stunned { 0.3 } else { 1.0 } * if d.shield { 0.75 } else { 1.0 } * if infected { 1.08 } else { 1.0 } * if d.crouch { 0.5 } else { 1.0 } * if carrying { 0.82 } else { 1.0 } * if d.load.perk == Perk::Sprinter && !d.enemy_ai { 1.07 } else { 1.0 };
            d.vel = d.vel + (wish * (SPEED * k) - d.vel) * (1.0 - (-11.0 * dt).exp());
        }
        let ground = floor_at(d.pos, d.z, &self.map.walls);
        if pressed & button::JUMP != 0 && d.z <= ground + 0.05 && !carrying {
            let ahead = d.pos + (if wish.len() > 0.1 { wish.norm() } else { V2::from_angle(d.aim) }) * 1.6;
            let low = self.map.walls.iter().any(|w| w.h <= 1.8 && w.h > d.z + 0.3 && (ahead.x - w.x).abs() < w.hx + RADIUS && (ahead.y - w.y).abs() < w.hy + RADIUS);
            d.vz = if low { VAULT } else { JUMP };
            d.z += 0.06;
        }
        if d.z > ground || d.vz > 0.0 { d.vz -= GRAVITY * dt; d.z = (d.z + d.vz * dt).max(ground); if d.z <= ground { d.vz = 0.0; } }
        d.pos = push_out_at(d.pos + d.vel * dt, d.z, RADIUS, self.map.half, &self.map.walls);
        if b & button::RELOAD != 0 {
            for s in 0..2 { let m = spec([d.load.primary, d.load.secondary][s]); if d.ammo[s] < m.mag && d.reload[s] <= 0.0 { d.reload[s] = m.reload; } }
        }
        if infected { return; }
        let use_ability = pressed & button::ABILITY != 0 && d.ability_cd <= 0.0;
        let shielded = d.shield;
        for (s, bit) in [(0, button::PRIMARY), (1, button::SECONDARY)] { if b & bit != 0 && !shielded { self.fire(i, s); } }
        if use_ability { self.ability(i); }
        if throw_ice { self.throw_ice(i); }
    }

    fn throw_ice(&mut self, i: usize) {
        let d = &self.drones[i];
        let (id, dir) = (d.id, V2::from_angle(d.aim));
        // Boxes stay square to the map, so the wall faces the nearest compass direction.
        let along_y = dir.x.abs() > dir.y.abs();
        let face = if along_y { v(dir.x.signum(), 0.0) } else { v(0.0, dir.y.signum()) };
        let at = d.pos + face * 1.7;
        let (hx, hy) = if along_y { (0.3, 1.9) } else { (1.9, 0.3) };
        let wall = Wall { x: at.x, y: at.y, hx, hy, h: 2.4, kind: Prop::Barrier };
        self.map.walls.push(wall);
        self.ice.push(Ice { id: self.next_shot, wall, hp: ICE_HP, left: ICE_TIME });
        self.next_shot = self.next_shot.wrapping_add(1);
        for d in self.drones.iter_mut().filter(|d| d.alive) { d.pos = push_out_at(d.pos, d.z, RADIUS, self.map.half, &self.map.walls); }
        self.events.push(Event::IceUp { id, x: at.x, y: at.y });
    }
    fn step_ice(&mut self, dt: f32) {
        if self.ice.is_empty() { return; }
        for w in &mut self.ice { w.left -= dt; }
        for w in self.ice.iter().filter(|w| w.hp <= 0.0 || w.left <= 0.0) { self.events.push(Event::IceBroken { x: w.wall.x, y: w.wall.y }); }
        self.ice.retain(|w| w.hp > 0.0 && w.left > 0.0);
        self.map.walls.truncate(self.fixed);
        self.map.walls.extend(self.ice.iter().map(|w| w.wall));
    }
    /// Wears down whichever ice wall a shot just ran into.
    fn chip(&mut self, at: V2, amount: f32) {
        if let Some(w) = self.ice.iter_mut().find(|w| (at.x - w.wall.x).abs() < w.wall.hx + 0.1 && (at.y - w.wall.y).abs() < w.wall.hy + 0.1) { w.hp -= amount; }
    }
    /// What stops a shot fired at this height. Low cover hides you until you stand and fire over it; then it is open both ways.
    fn solid(&self, z: f32) -> Vec<Wall> {
        let peeking: Vec<V2> = self.drones.iter().filter(|d| d.alive && d.exposed > 0.0).map(|d| d.pos).collect();
        self.map.walls.iter().filter(|w| (z <= 0.0 || w.h > z + 1.0) && !(w.h <= LOW && peeking.iter().any(|p| (p.x - w.x).abs() < w.hx + 1.5 && (p.y - w.y).abs() < w.hy + 1.5))).copied().collect()
    }

    fn fire(&mut self, i: usize, slot: usize) {
        let d = &mut self.drones[i];
        let w = [d.load.primary, d.load.secondary][slot];
        let s = spec(w);
        if d.gap[slot] > 0.0 || d.reload[slot] > 0.0 || d.ammo[slot] == 0 { return; }
        d.ammo[slot] -= 1;
        d.gap[slot] = s.interval * if d.over > 0.0 { 0.7 } else { 1.0 };
        if d.ammo[slot] == 0 { d.reload[slot] = s.reload; }
        d.protect = 0.0;
        if !d.crouch { d.exposed = 0.7; }
        let mult = if d.over > 0.0 { 1.3 } else { 1.0 } * if d.enemy_ai { 0.54 } else { 1.0 };
        let (id, team, from, z, aim) = (d.id, d.team, d.pos, d.z, d.aim);
        let tall = self.solid(z);
        let a = aim + if s.kind == Kind::Chain { 0.0 } else { self.rng.range(-s.spread, s.spread) };
        let dir = V2::from_angle(a);
        let mut end = from + dir * s.range;
        match s.kind {
            Kind::Hitscan => {
                let mut reach = ray_walls(from, dir, s.range, &tall);
                let mut victim = None;
                for t in self.targets(id, team) { if let Some(t0) = ray_circle(from, dir, reach, t.1, t.2) { reach = t0; victim = Some(t.0); } }
                end = from + dir * reach;
                if victim.is_none() { self.chip(end, s.damage * mult); }
                if let Some(t) = victim { self.damage(t, id, s.damage * mult, Some(w), from, end); }
            }
            Kind::Chain => {
                let mut at = from;
                let mut done: Vec<Hit> = vec![];
                for hop in 0..3 {
                    let range = if hop == 0 { s.range } else { 5.0 };
                    let next = self.targets(id, team).into_iter()
                        .filter(|t| !done.contains(&t.0) && (t.1 - at).len() - t.2 < range && sees(at, t.1, &self.map.walls))
                        .filter(|t| hop > 0 || angle_diff((t.1 - from).angle(), a).abs() < s.spread)
                        .min_by(|x, y| (x.1 - at).len().total_cmp(&(y.1 - at).len()));
                    let Some(t) = next else { break };
                    if hop > 0 { self.events.push(Event::Fire { id, weapon: w, x: at.x, y: at.y, tx: t.1.x, ty: t.1.y }); } else { end = t.1; }
                    self.damage(t.0, id, s.damage * mult * [1.0, 0.6, 0.4][hop], Some(w), at, t.1);
                    done.push(t.0);
                    at = t.1;
                }
                if done.is_empty() { end = from + dir * ray_walls(from, dir, s.range, &self.map.walls); }
            }
            _ => {
                if s.kind == Kind::Mine {
                    // Three at a time each; placing a fourth removes the oldest.
                    let mine = |x: &Shot| x.owner == id && x.weapon == w;
                    if self.shots.iter().filter(|x| mine(x)).count() >= 3 { let k = self.shots.iter().position(mine).unwrap(); self.shots.remove(k); }
                    let at = from + dir * (ray_walls(from, dir, s.range, &self.map.walls) - 0.3).max(0.0);
                    end = at;
                    self.shot(Shot { id: 0, weapon: w, owner: id, team, from: at, pos: at, vel: v(0.0, 0.0), left: 20.0, mult, hit: vec![], z });
                } else {
                    for k in 0..s.pellets {
                        // The first pellet follows the aim; the rest fan out.
                        let vel = if k == 0 { dir } else { V2::from_angle(a + self.rng.range(-s.spread, s.spread)) } * s.speed;
                        self.shot(Shot { id: 0, weapon: w, owner: id, team, from, pos: from, vel, left: s.range, mult, hit: vec![], z });
                    }
                }
            }
        }
        self.events.push(Event::Fire { id, weapon: w, x: from.x, y: from.y, tx: end.x, ty: end.y });
    }

    fn shot(&mut self, mut s: Shot) { s.id = self.next_shot; self.next_shot = self.next_shot.wrapping_add(1); self.shots.push(s); }

    /// Everything `owner` may hurt: drones, decoys and the reactor, with position and radius.
    fn targets(&self, owner: u16, team: u8) -> Vec<(Hit, V2, f32)> {
        let foe = |o: u16, t: u8| o != owner && (team == 0 || t != team);
        let mut out: Vec<_> = self.drones.iter().filter(|d| d.alive && d.drop == DropState::Landed && foe(d.id, d.team)).map(|d| (Hit::Drone(d.id), d.pos, RADIUS)).collect();
        out.extend(self.decoys.iter().enumerate().filter(|(_, d)| foe(d.owner, d.team)).map(|(k, d)| (Hit::Decoy(k), d.pos, RADIUS)));
        if self.reactor > 0.0 && team == 2 { out.push((Hit::Reactor, v(0.0, 0.0), REACTOR_R)); }
        out
    }

    fn ability(&mut self, i: usize) {
        let d = &mut self.drones[i];
        let (id, team, pos, ability) = (d.id, d.team, d.pos, d.load.ability);
        d.ability_cd = ability_cooldown(ability);
        let ahead = pos + V2::from_angle(d.aim) * 5.0;
        match ability {
            Ability::Overcharge => d.over = 5.0,
            Ability::HealingBeat => self.fields.push(Field { kind: FieldKind::Heal, owner: id, team, pos, r: 5.0, left: 6.0, mult: 1.0 }),
            Ability::HolographicDecoy => { let vel = V2::from_angle(d.aim) * SPEED * 0.9; self.decoys.push(Decoy { owner: id, team, pos, vel, hp: 40.0, left: 6.0 }); }
            Ability::EmpBlast => {
                // Raising a shield beforehand blocks the stun, which is the counterplay.
                for d in self.drones.iter_mut().filter(|d| d.alive && d.id != id && (team == 0 || d.team != team) && (d.pos - pos).len() < 6.5) {
                    if d.shield { d.energy *= 0.4; } else if d.protect <= 0.0 { d.stun = 1.6; d.energy = (d.energy - 50.0).max(0.0); }
                }
                self.shots.retain(|s| s.owner == id || (team != 0 && s.team == team) || (s.pos - pos).len() > 6.5);
            }
            Ability::TimeDistortion => self.fields.push(Field { kind: FieldKind::Time, owner: id, team, pos: ahead, r: 5.0, left: 4.5, mult: 1.0 }),
            Ability::GravityField => self.fields.push(Field { kind: FieldKind::Gravity, owner: id, team, pos: ahead, r: 6.0, left: 3.0, mult: 1.0 }),
        }
        self.events.push(Event::AbilityUsed { id, ability, x: pos.x, y: pos.y });
    }

    fn step_fields(&mut self, dt: f32) {
        let mut fields = std::mem::take(&mut self.fields);
        for f in &mut fields {
            f.left -= dt;
            if f.kind == FieldKind::Heal {
                // The music follows its DJ and mends team-mates close by.
                if let Some(d) = self.drones.iter().find(|d| d.id == f.owner) { if d.alive { f.pos = d.pos; } else { f.left = 0.0; } }
                for d in self.drones.iter_mut().filter(|d| d.alive && (d.id == f.owner || (f.team != 0 && d.team == f.team)) && (d.pos - f.pos).len() < f.r) { d.hp = (d.hp + 7.0 * dt).min(100.0); }
                continue;
            }
            if f.kind == FieldKind::Time { continue; }
            for d in self.drones.iter_mut().filter(|d| d.alive && d.dash <= 0.0 && d.id != f.owner && (f.team == 0 || d.team != f.team)) {
                let to = f.pos - d.pos;
                let l = to.len();
                if l < f.r && l > 0.3 { d.pos = push_out_at(d.pos + to.norm() * (4.5 * dt), d.z, RADIUS, self.map.half, &self.map.walls); }
            }
            if f.kind == FieldKind::Bomb && f.left <= 0.0 { self.explode(Weapon::Kar98k, f.owner, f.team, f.pos, f.mult, None); }
        }
        fields.retain(|f| f.left > 0.0);
        self.fields = fields;
    }

    fn step_shots(&mut self, dt: f32) {
        let mut shots = std::mem::take(&mut self.shots);
        // Most shots leave from the ground, so work that list out once.
        let ground = if shots.is_empty() { vec![] } else { self.solid(0.0) };
        shots.retain_mut(|s| {
            let sp = spec(s.weapon);
            if sp.kind == Kind::Mine {
                s.left -= dt;
                let armed = s.left < 19.2;
                if armed && self.targets(s.owner, s.team).iter().any(|t| (t.1 - s.pos).len() - t.2 < 1.7) { self.explode(s.weapon, s.owner, s.team, s.pos, s.mult, None); return false; }
                return s.left > 0.0;
            }
            if sp.kind == Kind::Seeker {
                let near = self.targets(s.owner, s.team).into_iter().filter(|t| (t.1 - s.pos).len() < 12.0 && angle_diff((t.1 - s.pos).angle(), s.vel.angle()).abs() < 1.2)
                    .min_by(|a, b| (a.1 - s.pos).len().total_cmp(&(b.1 - s.pos).len()));
                if let Some(t) = near { let now = s.vel.angle(); s.vel = V2::from_angle(now + angle_diff((t.1 - s.pos).angle(), now).clamp(-3.2 * dt, 3.2 * dt)) * sp.speed; }
            }
            let step = (sp.speed * self.slow(s.pos, s.owner, s.team) * dt).min(s.left);
            let dir = s.vel.norm();
            let raised;
            let wall = if sp.kind == Kind::Phase { step } else { ray_walls(s.pos, dir, step, if s.z <= 0.0 { &ground } else { raised = self.solid(s.z); &raised }) };
            let mut hits: Vec<_> = self.targets(s.owner, s.team).into_iter()
                .filter(|t| !matches!(t.0, Hit::Drone(id) if s.hit.contains(&id)))
                .filter_map(|t| ray_circle(s.pos, dir, wall, t.1, t.2 + sp.size).map(|k| (k, t.0))).collect();
            hits.sort_by(|a, b| a.0.total_cmp(&b.0));
            if sp.kind != Kind::Pierce { hits.truncate(1); }
            for &(k, t) in &hits {
                if let Hit::Drone(id) = t { s.hit.push(id); }
                if sp.kind != Kind::Bomb { let at = s.pos + dir * k; self.damage(t, s.owner, sp.damage * s.mult, Some(s.weapon), s.from, at); }
            }
            let stop = !hits.is_empty() && sp.kind != Kind::Pierce;
            let travel = if stop { hits[0].0 } else { wall };
            s.pos = s.pos + dir * travel;
            s.left -= step;
            let out = s.pos.x.abs() > self.map.half || s.pos.y.abs() > self.map.half;
            if !stop && wall < step - 1e-4 { self.chip(s.pos, sp.damage * s.mult); }
            if !(stop || wall < step - 1e-4 || s.left <= 1e-3 || out) { return true; }
            if sp.kind == Kind::Bomb {
                self.fields.push(Field { kind: FieldKind::Bomb, owner: s.owner, team: s.team, pos: s.pos, r: sp.splash, left: 0.9, mult: s.mult });
            } else if sp.splash > 0.0 {
                let direct = hits.first().map(|h| h.1);
                self.explode(s.weapon, s.owner, s.team, s.pos, s.mult * 0.6, direct);
            }
            false
        });
        self.shots = shots;
    }

    fn explode(&mut self, w: Weapon, owner: u16, team: u8, at: V2, mult: f32, skip: Option<Hit>) {
        let s = spec(w);
        self.events.push(Event::Explosion { weapon: w, x: at.x, y: at.y, r: s.splash });
        for (t, pos, r) in self.targets(owner, team) {
            let gap = ((pos - at).len() - r).max(0.0);
            // Cover protects against blasts.
            if Some(t) == skip || gap >= s.splash || !sees(at + (pos - at).norm() * 0.05, pos, &self.map.walls) { continue; }
            self.damage(t, owner, s.damage * mult * (1.0 - 0.6 * gap / s.splash), Some(w), at, pos);
        }
    }

    fn damage(&mut self, t: Hit, attacker: u16, amount: f32, weapon: Option<Weapon>, from: V2, at: V2) { self.hurt(t, attacker, amount, weapon, from, at, false) }
    fn hurt(&mut self, t: Hit, attacker: u16, amount: f32, weapon: Option<Weapon>, from: V2, at: V2, burn: bool) {
        let sp = weapon.map(spec);
        match t {
            Hit::Decoy(k) => if let Some(d) = self.decoys.get_mut(k) { d.hp -= amount; },
            Hit::Reactor => {
                let real = amount.min(self.reactor);
                self.reactor -= real;
                self.events.push(Event::Hit { attacker, victim: 0, amount: real, absorbed: 0.0, burn, x: at.x, y: at.y, fx: from.x, fy: from.y });
            }
            Hit::Drone(id) => {
                let time = self.time;
                let Some(i) = self.drones.iter().position(|d| d.id == id && d.alive) else { return };
                let d = &mut self.drones[i];
                if d.protect > 0.0 { return; }
                let mut left = amount;
                if d.shield { let a = (left * 0.85).min(d.energy); d.energy -= a; left -= a; }
                // Armour soaks most of a light hit but little of a piercing one.
                let a = (left * if d.load.perk == Perk::Bulwark { 0.85 } else { 0.7 } * (1.0 - sp.map_or(0.0, |s| s.pierce))).min(d.armor);
                d.armor -= a;
                left = (left - a).min(d.hp);
                d.hp -= left;
                d.last_hit = time;
                if let Some(s) = sp.filter(|s| s.burn > 0.0 && !burn && !d.shield) { if d.burn <= 0.0 { d.burn_tick = 0.5; } d.burn = s.burn; d.burn_by = attacker; }
                d.hurt_by.retain(|h| h.0 != attacker);
                d.hurt_by.push((attacker, time));
                self.events.push(Event::Hit { attacker, victim: id, amount: left, absorbed: amount - left, burn, x: at.x, y: at.y, fx: from.x, fy: from.y });
                let dead = d.hp <= 0.01;
                if let Some(k) = self.drones.iter_mut().find(|d| d.id == attacker) { k.dealt += left; }
                if dead { self.kill(i, attacker, weapon); }
            }
        }
    }

    fn kill(&mut self, i: usize, killer: u16, weapon: Option<Weapon>) {
        let time = self.time;
        let survival = self.cfg.mode == Mode::Survival;
        let d = &mut self.drones[i];
        d.alive = false; d.hp = 0.0; d.shield = false; d.deaths += 1;
        d.respawn = if self.cfg.mode == Mode::ReactorDefense { 5.0 } else if survival || self.cfg.mode == Mode::BattleRoyale { 0.0 } else { 3.0 };
        let (victim, pos) = (d.id, d.pos);
        let assist = d.hurt_by.iter().filter(|h| h.0 != killer && time - h.1 < 6.0).map(|h| h.0).last();
        if self.core_holder == Some(victim) { self.core_holder = None; self.core = pos; }
        let points = matches!(self.cfg.mode, Mode::FreeForAll | Mode::TeamDeathmatch | Mode::Survival | Mode::ReactorDefense);
        // Placement: outlasting more rivals always beats eliminations.
        if self.cfg.mode == Mode::BattleRoyale { let out = self.drones.iter().filter(|d| !d.alive).count(); self.drones[i].score = out as f32; }
        let mut team = 0;
        if let Some(k) = self.drones.iter_mut().find(|d| d.id == killer) { k.kills += 1; team = k.team; if k.alive && k.load.perk == Perk::Bloodlust { k.hp = (k.hp + 25.0).min(100.0); } if points { k.score += 1.0; } }
        if let Some(a) = assist.and_then(|a| self.drones.iter_mut().find(|d| d.id == a)) { a.assists += 1; }
        if self.cfg.mode == Mode::TeamDeathmatch && team > 0 { self.team_score[team as usize - 1] += 1.0; }
        self.events.push(Event::Kill { killer, victim, weapon, assist, x: pos.x, y: pos.y });
    }

    fn step_pickups(&mut self, dt: f32) {
        for p in &mut self.pickups {
            p.wait = (p.wait - dt).max(0.0);
            if p.wait > 0.0 { continue; }
            if p.kind == PickupKind::Weapon {
                let Some(d) = self.drones.iter_mut().find(|d| d.alive && d.input.buttons & button::TAKE != 0 && d.swap <= 0.0 && d.z < 1.0 && (d.pos - p.pos).len() < 1.8) else { continue };
                // The old weapon is left behind, so a swap can be undone.
                let found = p.weapon.replace(d.load.primary).unwrap_or(Weapon::M1911);
                d.load.primary = found; d.ammo[0] = spec(found).mag; d.reload[0] = 0.0; d.swap = 0.8;
                self.events.push(Event::Pickup { id: d.id, kind: p.kind });
                continue;
            }
            for d in self.drones.iter_mut().filter(|d| d.alive && !d.enemy_ai && (d.pos - p.pos).len() < 1.2) {
                let (val, max, add) = match p.kind { PickupKind::Health => (&mut d.hp, 100.0, 40.0), PickupKind::Armor => (&mut d.armor, 50.0, 35.0), _ => (&mut d.energy, 100.0, 60.0) };
                if *val >= max - 1.0 { continue; }
                *val = (*val + add).min(max);
                p.wait = if self.cfg.mode == Mode::BattleRoyale { f32::MAX } else { 15.0 };
                self.events.push(Event::Pickup { id: d.id, kind: p.kind });
                break;
            }
        }
    }

    fn step_mode(&mut self, dt: f32) {
        match self.cfg.mode {
            Mode::KingOfTheArena => {
                let inside: Vec<u16> = self.drones.iter().filter(|d| d.alive && d.pos.len() < self.map.zone_radius).map(|d| d.id).collect();
                self.contested = inside.len() > 1;
                self.zone_holder = (inside.len() == 1).then(|| inside[0]);
                if let Some(d) = self.zone_holder.and_then(|h| self.drones.iter_mut().find(|d| d.id == h)) { d.score += dt; }
            }
            Mode::CoreRush => {
                if self.core_holder.is_none() { self.core_holder = self.drones.iter().filter(|d| d.alive && (d.pos - self.core).len() < 1.3).map(|d| d.id).next(); }
                if let Some(d) = self.core_holder.and_then(|h| self.drones.iter_mut().find(|d| d.id == h)) { d.score += dt; self.core = d.pos; }
            }
            Mode::BattleRoyale => {
                let k = ZONES.iter().rposition(|z| z.0 <= self.time).unwrap_or(0);
                self.zone_r = match ZONES.get(k + 1) { Some(n) => { let z = ZONES[k]; z.1 + (n.1 - z.1) * (self.time - z.0) / (n.0 - z.0) } None => 0.0 };
                self.zone_tick -= dt;
                if self.zone_tick <= 0.0 {
                    self.zone_tick = 1.0;
                    // Shields and armour do not help out there, and it bites harder as the match goes on.
                    let bite = 2.0 + self.time / 20.0;
                    let out: Vec<(usize, V2)> = self.drones.iter().enumerate().filter(|(_, d)| d.alive && d.drop == DropState::Landed && d.pos.len() > self.zone_r).map(|(i, d)| (i, d.pos)).collect();
                    for (i, pos) in out {
                        if self.drones.iter().filter(|d| d.alive).count() <= 1 { break; }
                        let d = &mut self.drones[i];
                        d.hp -= bite;
                        let (id, dead) = (d.id, d.hp <= 0.0);
                        self.events.push(Event::Hit { attacker: 0, victim: id, amount: bite, absorbed: 0.0, burn: true, x: pos.x, y: pos.y, fx: pos.x, fy: pos.y });
                        if dead { self.kill(i, 0, None); }
                    }
                }
            }
            Mode::Infection => {
                if self.time > 5.0 && !self.drones.iter().any(|d| d.team == 2) && self.drones.len() > 1 {
                    let k = self.rng.pick(self.drones.len());
                    self.drones[k].team = 2;
                    let id = self.drones[k].id;
                    self.events.push(Event::Infected { id, by: 0 });
                }
                let carriers: Vec<(u16, V2)> = self.drones.iter().filter(|d| d.alive && d.team == 2 && d.stun <= 0.0).map(|d| (d.id, d.pos)).collect();
                let mut caught = vec![];
                for d in self.drones.iter_mut().filter(|d| d.alive && d.team == 1) {
                    d.score += dt;
                    if d.protect > 0.0 || d.dash > 0.0 { continue; }
                    if let Some(&(by, _)) = carriers.iter().find(|c| (c.1 - d.pos).len() < 1.3) {
                        d.team = 2; d.shield = false; d.stun = 0.8;
                        self.events.push(Event::Infected { id: d.id, by });
                        caught.push(by);
                    }
                }
                for by in caught { if let Some(d) = self.drones.iter_mut().find(|d| d.id == by) { d.score += 15.0; } }
            }
            Mode::Survival | Mode::ReactorDefense => {
                self.drones.retain(|d| !(d.enemy_ai && !d.alive));
                if !self.drones.iter().any(|d| d.enemy_ai) { self.wave_wait -= dt; if self.wave_wait <= 0.0 { self.next_wave(); } }
            }
            _ => {}
        }
        self.check_end();
    }

    pub fn last_wave(&self) -> u16 { if self.cfg.mode == Mode::Survival { 10 } else { 8 } }
    fn next_wave(&mut self) {
        if self.wave >= self.last_wave() { self.over = Some("Defenders".into()); return; }
        self.wave += 1;
        self.wave_wait = 5.0;
        self.events.push(Event::Wave { number: self.wave });
        // Clearing a wave buys the reactor some repairs.
        if self.wave > 1 && self.reactor > 0.0 { self.reactor = (self.reactor + REACTOR_HP * 0.1).min(REACTOR_HP); }
        for i in 0..self.drones.len() {
            if !self.drones[i].alive { self.spawn(i); }
            let d = &mut self.drones[i];
            d.hp = (d.hp + 50.0).min(100.0);
            d.armor = 50.0;
        }
        let players = self.drones.len().max(1) as u16;
        let base = Difficulty::ALL.iter().position(|&d| d == self.cfg.difficulty).unwrap_or(1);
        for k in 0..(1 + self.wave * 2 / 3 + players / 2).min(12) {
            let skill = Difficulty::ALL[(base + (self.wave as usize + k as usize % 3) / 6).min(3)];
            let primary = Weapon::ALL[self.rng.pick((2 + self.wave as usize / 2).min(Weapon::ALL.len()))];
            let ability = Ability::ALL[self.rng.pick(Ability::ALL.len())];
            let id = self.next_id;
            self.next_id = if id == u16::MAX { AI_ID } else { id + 1 };
            self.push(id, "Rogue", Loadout { primary, secondary: Weapon::M1911, ability, perk: Perk::Sprinter }, 2, Some(skill), true);
        }
    }

    fn check_end(&mut self) {
        if self.over.is_some() || self.drones.is_empty() { return; }
        let timeout = self.time >= self.cfg.time_limit;
        let limit = self.cfg.score_limit as f32;
        let team = |a: &str, b: &str, s: [f32; 2]| if s[0] == s[1] { "Draw".to_string() } else if s[0] > s[1] { a.into() } else { b.into() };
        let end = match self.cfg.mode {
            Mode::BattleRoyale => {
                let mut up = self.drones.iter().filter(|d| d.alive);
                match (up.next(), up.next()) {
                    (Some(last), None) if self.drones.len() > 1 => Some(last.name.clone()),
                    (None, _) => Some(self.drones.iter().max_by(|a, b| a.score.total_cmp(&b.score)).map_or("Draw".into(), |d| d.name.clone())),
                    _ => None,
                }
            }
            Mode::TeamDeathmatch => (timeout || self.team_score.iter().any(|&s| s >= limit)).then(|| team("Azure", "Ember", self.team_score)),
            Mode::Infection => if self.time > 5.5 && !self.drones.iter().any(|d| d.team == 1) { Some("Infected".into()) } else { timeout.then(|| "Survivors".into()) },
            Mode::Survival => (self.wave > 0 && !self.drones.iter().any(|d| !d.enemy_ai && d.alive)).then(|| "Rogues".into()),
            Mode::ReactorDefense => (self.reactor <= 0.0).then(|| "Rogues".into()),
            _ => {
                let best = self.drones.iter().map(|d| d.score).fold(0.0, f32::max);
                (timeout || best >= limit).then(|| {
                    let top: Vec<_> = self.drones.iter().filter(|d| d.score == best).collect();
                    if top.len() == 1 { top[0].name.clone() } else { "Draw".into() }
                })
            }
        };
        if self.cfg.mode == Mode::BattleRoyale && end.is_some() { let n = self.drones.len() as f32; for d in self.drones.iter_mut().filter(|d| d.alive) { d.score = n; } }
        self.over = end;
    }

    pub fn standings(&self) -> Vec<Standing> {
        let win = self.over.as_deref().unwrap_or("");
        let mut out: Vec<_> = self.drones.iter().filter(|d| !d.enemy_ai).map(|d| Standing {
            id: d.id, name: d.name.clone(), bot: d.bot, team: d.team, score: d.score as i32, kills: d.kills, deaths: d.deaths, assists: d.assists, damage: d.dealt as u32,
            won: match self.cfg.mode {
                Mode::TeamDeathmatch => (win == "Azure" && d.team == 1) || (win == "Ember" && d.team == 2),
                Mode::Infection => (win == "Survivors" && d.team == 1) || (win == "Infected" && d.team == 2),
                Mode::Survival | Mode::ReactorDefense => win == "Defenders",
                _ => win != "Draw" && d.score == self.drones.iter().map(|x| x.score).fold(0.0, f32::max),
            },
        }).collect();
        out.sort_by(|a, b| b.score.cmp(&a.score).then(b.kills.cmp(&a.kills)));
        out
    }

    /// Current state plus every event since the previous call.
    pub fn snapshot(&mut self) -> Snapshot {
        Snapshot {
            tick: self.tick, time_left: if self.waves() || self.cfg.mode == Mode::BattleRoyale { 0.0 } else { (self.cfg.time_limit - self.time).max(0.0) },
            drones: self.drones.iter().map(|d| DroneView {
                id: d.id, name: d.name.clone(), avatar: d.avatar, bot: d.bot, team: d.team, x: r(d.pos.x), y: r(d.pos.y), z: r(d.z), vx: r(d.vel.x), vy: r(d.vel.y), aim: r(d.aim), hp: r(d.hp), armor: r(d.armor), energy: r(d.energy),
                shield: d.shield, alive: d.alive, respawn: r(d.respawn.max(0.0)), primary: d.load.primary, secondary: d.load.secondary, ability: d.load.ability, ammo: d.ammo, reload: [r(d.reload[0]), r(d.reload[1])],
                dash_cd: r(d.dash_cd), ability_cd: r(d.ability_cd), stunned: d.stun > 0.0, burning: d.burn > 0.0, overcharged: d.over > 0.0, protected: d.protect > 0.0, drop: d.drop, crouched: d.crouch, exposed: d.exposed > 0.0, walls: d.ice, wall_cd: r(if d.ice < ICE_MAX { d.ice_cd } else { 0.0 }),
                kills: d.kills, deaths: d.deaths, assists: d.assists, score: d.score as i32, ack: d.input.seq,
            }).collect(),
            shots: self.shots.iter().map(|s| ShotView { id: s.id, weapon: s.weapon, owner: s.owner, x: r(s.pos.x), y: r(s.pos.y), vx: r(s.vel.x), vy: r(s.vel.y) }).collect(),
            fields: self.fields.iter().map(|f| FieldView { kind: f.kind, owner: f.owner, x: r(f.pos.x), y: r(f.pos.y), r: f.r, left: r(f.left) }).collect(),
            decoys: self.decoys.iter().map(|d| DecoyView { owner: d.owner, team: d.team, x: r(d.pos.x), y: r(d.pos.y), aim: r(d.vel.angle()) }).collect(),
            ice: self.ice.iter().map(|w| IceView { id: w.id, x: r(w.wall.x), y: r(w.wall.y), hx: w.wall.hx, hy: w.wall.hy, h: w.wall.h, hp: r(w.hp / ICE_HP) }).collect(),
            pickups: self.pickups.iter().map(|p| PickupView { kind: p.kind, x: r(p.pos.x), y: r(p.pos.y), ready: p.wait <= 0.0, weapon: p.weapon }).collect(),
            objective: Objective {
                team_score: self.team_score, wave: self.wave, enemies_left: self.drones.iter().filter(|d| d.enemy_ai && d.alive).count() as u16,
                reactor_hp: self.reactor, reactor_max: if self.cfg.mode == Mode::ReactorDefense { REACTOR_HP } else { 0.0 },
                plane: (self.cfg.mode == Mode::BattleRoyale && self.time < PLANE_TIME).then(|| { let p = self.plane(); [r(p.x), r(p.y), PLANE_Z, r(self.plane_dir.angle())] }),
                safe: (self.cfg.mode == Mode::BattleRoyale).then(|| { let next = ZONES.iter().find(|z| z.0 > self.time).map_or(0.0, |z| z.1); [0.0, 0.0, r(self.zone_r), next] }), alive: self.drones.iter().filter(|d| d.alive).count() as u16,
                core: (self.cfg.mode == Mode::CoreRush).then(|| [r(self.core.x), r(self.core.y)]), core_holder: self.core_holder, zone_holder: self.zone_holder, contested: self.contested,
            },
            events: std::mem::take(&mut self.events),
        }
    }
}
#[derive(Clone, Copy, PartialEq, Debug)]
enum Hit { Drone(u16), Decoy(usize), Reactor }
fn r(x: f32) -> f32 { (x * 100.0).round() / 100.0 }
fn angle_diff(a: f32, b: f32) -> f32 { let d = a - b; d.sin().atan2(d.cos()) }
