//! Bot decisions. Bots emit the same `Input` as players, so they obey every rule players do.
use crate::{data::spec, geom::*, world::*};
use lightforge_protocol::*;

#[derive(Clone, Default)]
pub struct Brain { pub think: f32, pub goal: V2, pub path: Vec<V2>, pub strafe: f32, pub target: Option<Target>, pub seen_for: f32, pub err: f32, pub roam: V2, pub roam_for: f32 }
#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Target { Drone(u16), Decoy(usize), Reactor }

struct Skill { reaction: f32, error: f32, lead: f32, ability: f32, think: f32 }
fn skill(d: Difficulty) -> Skill {
    match d {
        Difficulty::Easy => Skill { reaction: 0.75, error: 0.24, lead: 0.0, ability: 0.05, think: 0.6 },
        Difficulty::Normal => Skill { reaction: 0.42, error: 0.12, lead: 0.5, ability: 0.2, think: 0.4 },
        Difficulty::Hard => Skill { reaction: 0.24, error: 0.06, lead: 0.85, ability: 0.5, think: 0.28 },
        Difficulty::Extreme => Skill { reaction: 0.13, error: 0.025, lead: 1.0, ability: 0.9, think: 0.2 },
    }
}

pub struct Nav { blocked: Vec<bool>, half: f32, n: usize }
impl Nav {
    pub fn new(m: &MapData) -> Self {
        let n = (m.half * 2.0) as usize;
        let mut blocked = vec![false; n * n];
        for (i, b) in blocked.iter_mut().enumerate() {
            let p = Self::pos(i, m.half, n);
            *b = m.walls.iter().any(|w| (p.x - w.x).abs() < w.hx + 0.75 && (p.y - w.y).abs() < w.hy + 0.75);
        }
        Self { blocked, half: m.half, n }
    }
    fn pos(i: usize, half: f32, n: usize) -> V2 { v((i % n) as f32 + 0.5 - half, (i / n) as f32 + 0.5 - half) }
    fn cell(&self, p: V2) -> usize {
        let n = self.n;
        let c = |a: f32| ((a + self.half) as isize).clamp(0, n as isize - 1) as usize;
        let i = c(p.y) * n + c(p.x);
        if !self.blocked[i] { return i; }
        (0..n * n).filter(|&j| !self.blocked[j]).min_by(|&a, &b| (Self::pos(a, self.half, n) - p).len().total_cmp(&(Self::pos(b, self.half, n) - p).len())).unwrap_or(i)
    }
    /// Breadth-first search over eight neighbours without cutting corners. Returns waypoints, nearest last.
    pub fn path(&self, from: V2, to: V2) -> Vec<V2> {
        let n = self.n;
        let (s, g) = (self.cell(from), self.cell(to));
        let mut prev = vec![usize::MAX; n * n];
        let mut q = std::collections::VecDeque::from([g]);
        prev[g] = g;
        while let Some(i) = q.pop_front() {
            if i == s { break; }
            let (x, y) = ((i % n) as isize, (i / n) as isize);
            for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)] {
                let (a, b) = (x + dx, y + dy);
                if a < 0 || b < 0 || a >= n as isize || b >= n as isize { continue; }
                let j = b as usize * n + a as usize;
                if self.blocked[j] || prev[j] != usize::MAX { continue; }
                if self.blocked[y as usize * n + a as usize] || self.blocked[b as usize * n + x as usize] { continue; }
                prev[j] = i;
                q.push_back(j);
            }
        }
        if prev[s] == usize::MAX { return vec![]; }
        let mut out = vec![];
        let mut i = s;
        while i != g { i = prev[i]; out.push(Self::pos(i, self.half, n)); }
        out.reverse();
        out
    }
}

pub fn think(w: &mut World, i: usize, dt: f32) -> Input {
    let sk = skill(w.drones[i].difficulty);
    let mut b = std::mem::take(&mut w.drones[i].brain);
    let me = w.drones[i].clone();
    if me.drop != DropState::Landed {
        // Jump at a personal moment, then steer for a random landing spot.
        if b.roam_for <= 0.0 { b.roam_for = w.rng.range(0.08, 0.92) * PLANE_TIME + 0.01; b.roam = v(w.rng.range(-0.85, 0.85), w.rng.range(-0.85, 0.85)) * w.map.half; }
        let go = (b.roam - me.pos).norm();
        let jump = me.drop == DropState::Plane && w.time > b.roam_for;
        w.drones[i].brain = b;
        return Input { seq: me.input.seq.wrapping_add(1), mx: go.x, my: go.y, aim: go.angle(), buttons: if jump { button::JUMP } else { 0 } };
    }
    b.think -= dt;
    b.roam_for -= dt;
    let locate = |w: &World, t: Target| match t {
        Target::Drone(id) => w.drones.iter().find(|d| d.id == id && d.alive).map(|d| (d.pos, d.vel)),
        Target::Decoy(k) => w.decoys.get(k).map(|d| (d.pos, d.vel)),
        Target::Reactor => (w.reactor > 0.0).then_some((v(0.0, 0.0), v(0.0, 0.0))),
    };
    if b.think <= 0.0 {
        b.think = sk.think * w.rng.range(0.8, 1.2);
        b.strafe = if w.rng.f() < 0.5 { -1.0 } else { 1.0 };
        b.err = w.rng.range(-sk.error, sk.error);
        // Prefer close, visible and weak targets.
        let mut best: Option<(f32, Target)> = None;
        let mut consider = |cost: f32, t| if best.map_or(true, |(c, _)| cost < c) { best = Some((cost, t)) };
        for d in w.drones.iter().filter(|d| d.alive && d.drop == DropState::Landed && w.hostile(&me, d)) {
            if w.cfg.mode == Mode::BattleRoyale {
                // Early on, only fight what is close or already shooting back; get bolder as the zone shrinks.
                let reach = 14.0 + w.time * 0.1;
                let provoked = me.hurt_by.iter().any(|h| h.0 == d.id && w.time - h.1 < 4.0);
                if (d.pos - me.pos).len() > reach && !provoked { continue; }
            }
            let hidden = if sees(me.pos, d.pos, &w.map.walls) { 0.0 } else { 12.0 };
            consider((d.pos - me.pos).len() + hidden + d.hp * 0.05, Target::Drone(d.id));
        }
        if me.difficulty != Difficulty::Extreme {
            for (k, d) in w.decoys.iter().enumerate().filter(|(_, d)| d.owner != me.id && (d.team == 0 || d.team != me.team)) {
                if sees(me.pos, d.pos, &w.map.walls) { consider((d.pos - me.pos).len() - 3.0, Target::Decoy(k)); }
            }
        }
        if w.cfg.mode == Mode::ReactorDefense && me.team == 2 { consider(me.pos.len() * 0.8, Target::Reactor); }
        let next = best.map(|x| x.1);
        if next != b.target { b.seen_for = 0.0; }
        b.target = next;

        let hurt = me.hp < 35.0;
        let pick = |k: PickupKind| w.pickups.iter().filter(|p| p.kind == k && p.wait <= 0.0).map(|p| p.pos).min_by(|a, b| (*a - me.pos).len().total_cmp(&(*b - me.pos).len()));
        let foe = b.target.and_then(|t| locate(w, t)).map(|x| x.0);
        let infected = w.cfg.mode == Mode::Infection && me.team == 2;
        b.goal = match w.cfg.mode {
            _ if infected => foe.unwrap_or(me.pos),
            // Survivors spread out, then run for whichever corner is farthest from the infected.
            Mode::Infection => {
                let spots = &w.map.spawns;
                match foe {
                    Some(f) if (f - me.pos).len() < 11.0 => spots.iter().map(|s| v(s[0], s[1])).max_by(|a, b| ((*a - f).len() - (*a - me.pos).len() * 0.6).total_cmp(&((*b - f).len() - (*b - me.pos).len() * 0.6))).unwrap(),
                    _ => { let s = spots[me.id as usize % spots.len()]; v(s[0], s[1]) }
                }
            }
            // Outrun the closing zone first, then arm up, then hunt.
            Mode::BattleRoyale if me.pos.len() > w.zone_r - 3.0 => me.pos * (0.6 * w.zone_r / me.pos.len().max(1.0)),
            Mode::BattleRoyale if me.load.primary == Weapon::M1911 && pick(PickupKind::Weapon).is_some_and(|p| (p - me.pos).len() < 24.0) => pick(PickupKind::Weapon).unwrap(),
            Mode::BattleRoyale if hurt && pick(PickupKind::Health).is_some_and(|p| p.len() < w.zone_r) => pick(PickupKind::Health).unwrap(),
            Mode::BattleRoyale if foe.is_none() => {
                if b.roam_for <= 0.0 || (b.roam - me.pos).len() < 1.5 || b.roam.len() > w.zone_r * 0.8 {
                    // Wander nearby rather than everyone meeting in the middle.
                    let r = (w.zone_r * 0.75).min(86.0);
                    let mut p = me.pos + V2::from_angle(w.rng.range(0.0, std::f32::consts::TAU)) * w.rng.range(8.0, 24.0);
                    if p.len() > r { p = p * (r / p.len()); }
                    b.roam = p;
                    b.roam_for = w.rng.range(4.0, 9.0);
                }
                b.roam
            }
            _ if hurt && pick(PickupKind::Health).is_some() => pick(PickupKind::Health).unwrap(),
            Mode::KingOfTheArena => v(b.strafe, -b.strafe) * 1.2,
            Mode::CoreRush if w.core_holder.is_none() => w.core,
            _ => foe.unwrap_or(v(0.0, 0.0)),
        };
        b.path = w.nav.path(me.pos, b.goal);
    }
    let mut inp = Input { aim: me.aim, seq: me.input.seq.wrapping_add(1), ..Default::default() };
    while b.path.last().is_some_and(|p| (*p - me.pos).len() < 0.8) { b.path.pop(); }
    let mut dir = b.path.last().map_or((b.goal - me.pos).norm(), |p| (*p - me.pos).norm());
    if let Some((tp, tv)) = b.target.and_then(|t| locate(w, t)) {
        let d = tp - me.pos;
        let dist = d.len();
        let visible = sees(me.pos, tp, &w.map.walls);
        b.seen_for = if visible { b.seen_for + dt } else { 0.0 };
        let melee = w.cfg.mode == Mode::Infection && me.team == 2;
        let (s1, s2) = (spec(me.load.primary), spec(me.load.secondary));
        // Pick the slot whose range suits the distance and is loaded.
        let slot = if me.ammo[0] > 0 && dist < s1.range { 0 } else if me.ammo[1] > 0 && dist < s2.range { 1 } else { 0 };
        let s = [s1, s2][slot];
        let lead = if s.speed > 0.0 { tv * (dist / s.speed * sk.lead) } else { v(0.0, 0.0) };
        inp.aim = (tp + lead - me.pos).angle() + b.err;
        let holding = matches!(w.cfg.mode, Mode::KingOfTheArena) && me.pos.len() < w.map.zone_radius;
        let fleeing = w.cfg.mode == Mode::Infection && me.team == 1 && dist < 8.0;
        if visible && !melee && !fleeing && dist < s.range * 0.75 && !holding && me.hp >= 35.0 {
            let keep = (s.range * 0.4).clamp(4.0, 9.0);
            dir = (v(-d.y, d.x).norm() * b.strafe + d.norm() * ((dist - keep) * 0.4).clamp(-1.0, 1.0)).norm();
        }
        if visible && b.seen_for > sk.reaction && !melee && dist < s.range { inp.buttons |= if slot == 0 { button::PRIMARY } else { button::SECONDARY }; }
        if w.rng.f() < sk.ability * dt * 2.0 && visible && dist < 9.0 { inp.buttons |= button::ABILITY; }
        // Read incoming fire: dash or raise a shield if a shot is about to land.
        let danger = w.shots.iter().any(|p| p.owner != me.id && (me.team == 0 || p.team != me.team) && ray_circle(p.pos, p.vel.norm(), p.vel.len() * 0.35, me.pos, 0.9).is_some());
        if danger && me.ice > 0 && me.hp < 55.0 && w.rng.f() < sk.ability * 0.12 { inp.buttons |= button::WALL; }
        if danger && w.rng.f() < sk.ability * 0.25 { inp.buttons |= if me.energy > 45.0 { button::SHIELD } else { button::DASH }; }
        else if me.shield && me.energy > 15.0 && danger { inp.buttons |= button::SHIELD; }
        if melee && dist < 7.0 { inp.buttons |= button::DASH; }
        if !visible && me.ammo[0] * 2 < s1.mag { inp.buttons |= button::RELOAD; }
    }
    if w.cfg.mode == Mode::BattleRoyale && me.load.primary == Weapon::M1911 { inp.buttons |= button::TAKE; }
    inp.mx = dir.x;
    inp.my = dir.y;
    w.drones[i].brain = b;
    inp
}
