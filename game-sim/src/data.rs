//! Balance numbers and map layouts. Edit here to add weapons, abilities or arenas.
use lightforge_protocol::*;

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Kind { Bolt, Pierce, Phase, Hitscan, Chain, Bomb, Seeker, Mine }
#[derive(Clone, Copy, Debug)]
pub struct Spec { pub kind: Kind, pub damage: f32, pub interval: f32, pub mag: u16, pub reload: f32, pub speed: f32, pub range: f32, pub splash: f32, pub spread: f32, pub size: f32, pub pierce: f32, pub pellets: u8, pub burn: f32 }

pub fn spec(w: Weapon) -> Spec {
    let s = |kind, damage, interval, mag, reload, speed, range, splash, spread, size, pierce| Spec { kind, damage, interval, mag, reload, speed, range, splash, spread, size, pierce, pellets: 1, burn: 0.0 };
    match w {
        Weapon::M1911 => s(Kind::Bolt, 18.0, 0.26, 8, 1.1, 42.0, 24.0, 0.0, 0.02, 0.1, 0.2),
        Weapon::M416 => s(Kind::Bolt, 11.5, 0.12, 30, 2.0, 55.0, 34.0, 0.0, 0.028, 0.1, 0.35),
        Weapon::Akm => s(Kind::Bolt, 15.5, 0.15, 30, 2.4, 52.0, 34.0, 0.0, 0.05, 0.1, 0.5),
        Weapon::Ump45 => s(Kind::Bolt, 12.5, 0.11, 25, 1.7, 40.0, 22.0, 0.0, 0.045, 0.1, 0.15),
        Weapon::Mp5 => s(Kind::Bolt, 10.4, 0.08, 30, 1.6, 40.0, 19.0, 0.0, 0.06, 0.1, 0.1),
        Weapon::Aug => s(Kind::Bolt, 12.0, 0.125, 30, 2.3, 58.0, 38.0, 0.0, 0.018, 0.1, 0.4),
        Weapon::Kar98k => s(Kind::Hitscan, 58.0, 1.75, 5, 2.9, 0.0, 60.0, 0.0, 0.0, 0.0, 0.7),
        // Goes through 50 armour and a full health bar, but one miss costs you three seconds.
        Weapon::Awm => s(Kind::Hitscan, 110.0, 3.0, 5, 3.6, 0.0, 75.0, 0.0, 0.0, 0.0, 0.9),
        Weapon::M1014 => Spec { pellets: 8, ..s(Kind::Bolt, 9.0, 0.8, 7, 2.6, 40.0, 11.0, 0.0, 0.17, 0.1, 0.05) },
        Weapon::Rpg7 => s(Kind::Bolt, 85.0, 1.0, 1, 3.4, 24.0, 45.0, 4.5, 0.0, 0.3, 0.6),
        Weapon::Flamethrower => Spec { burn: 2.5, ..s(Kind::Bolt, 10.0, 0.075, 45, 2.0, 17.0, 10.0, 0.0, 0.16, 0.35, 0.35) },
        Weapon::Claymore => s(Kind::Mine, 80.0, 1.6, 2, 4.0, 0.0, 4.0, 3.2, 0.0, 0.3, 0.45),
    }
}
pub fn weapon_table() -> Vec<WeaponInfo> {
    Weapon::ALL.iter().map(|&weapon| { let s = spec(weapon); WeaponInfo { weapon, damage: s.damage, interval: s.interval, magazine: s.mag, reload: s.reload, range: s.range, splash: s.splash, pierce: s.pierce } }).collect()
}
pub fn ability_cooldown(a: Ability) -> f32 {
    match a { Ability::EmpBlast => 16.0, Ability::TimeDistortion => 18.0, Ability::GravityField => 15.0, Ability::Overcharge => 20.0, Ability::HolographicDecoy => 14.0, Ability::HealingBeat => 22.0 }
}

/// Each layout lists one half; it is rotated 180 degrees so both sides are fair. The centre stays open.
/// Half the width of the battle royale map, in metres.
pub const BIG: f32 = 100.0;
/// Battle royale island: 9 by 9 street blocks, grouped into downtown, suburbs, a freight yard and woods.
pub fn big_map(id: Map) -> MapData {
    let mut r = crate::geom::Rng(0x70AD ^ id as u64);
    let mut walls = vec![];
    let mut put = |x: f32, y: f32, hx: f32, hy: f32, h: f32, kind| walls.push(Wall { x, y, hx, hy, h, kind });
    // Each map turns the districts a different way.
    let turn = id as u32 % 4;
    for gy in -4..=4i32 {
        for gx in -4..=4i32 {
            let (cx, cy) = (gx as f32 * 20.0, gy as f32 * 20.0);
            let (dx, dy) = match turn { 0 => (gx, gy), 1 => (-gy, gx), 2 => (-gx, -gy), _ => (gy, -gx) };
            let downtown = dx.abs() <= 1 && dy.abs() <= 1;
            let woods = dx <= -2 && dy <= 0;
            let yard = dx >= 2 && dy >= 1;
            if (gx, gy) == (0, 0) || woods || r.f() < 0.1 {
                for _ in 0..if woods { 9 } else { 5 } {
                    let (x, y) = (r.range(-7.5, 7.5), r.range(-7.5, 7.5));
                    if x.hypot(y) > 2.8 { put(cx + x, cy + y, 0.45, 0.45, 5.0 + r.f() * 3.5, Prop::Tree); }
                }
                for (x, y) in [(-2.2, 1.8), (2.6, -1.6)] { put(cx + x, cy + y, 0.8, 0.8, 1.6, Prop::Crate); }
                if woods && r.f() < 0.35 { put(cx + 4.5, cy + 4.5, 2.6, 3.0, 5.5, Prop::Building); }
            } else if yard {
                // Container rows with gaps to run through.
                for k in 0..3 { if r.f() < 0.85 { put(cx + r.range(-1.5, 1.5), cy - 5.0 + k as f32 * 5.0, 4.2, 1.25, if r.f() < 0.4 { 5.0 } else { 2.5 }, Prop::Barrier); } }
                put(cx + 6.6, cy + r.range(-5.0, 5.0), 0.8, 0.8, 1.6, Prop::Crate);
            } else if downtown {
                put(cx, cy, 4.9, 4.9, 12.0 + r.f() * 6.0, Prop::Building);
                put(cx + if r.f() < 0.5 { 6.2 } else { -6.2 }, cy + r.range(-3.0, 3.0), 0.8, 0.8, 1.6, Prop::Crate);
            } else {
                let (hx, hy) = if r.f() < 0.5 { (2.7, 5.4) } else { (5.4, 2.7) };
                let (ox, oy) = if hx < hy { (4.1, 0.0) } else { (0.0, 4.1) };
                put(cx - ox, cy - oy, hx, hy, 6.5 + r.f() * 3.0, Prop::Building);
                if r.f() < 0.75 { put(cx + ox, cy + oy, hx, hy, 6.5 + r.f() * 3.0, Prop::Building); } else { put(cx + ox, cy + oy, 0.45, 0.45, 6.5, Prop::Tree); }
            }
        }
    }
    for k in 0..90usize {
        let street = -90.0 + (k % 10) as f32 * 20.0;
        let along = r.range(-BIG + 4.0, BIG - 4.0);
        // Keep junctions clear.
        if ((along.abs() + 10.0) % 20.0 - 10.0).abs() > 6.5 { continue; }
        let side = if r.f() < 0.5 { 2.6 } else { -2.6 };
        if (k / 10) % 2 == 0 { put(street + side, along, 1.0, 2.1, 1.5, Prop::Car); } else { put(along, street + side, 2.1, 1.0, 1.5, Prop::Car); }
    }
    let spawns = (0..16).map(|k| { let (s, c) = (k as f32 * std::f32::consts::TAU / 16.0 + 0.1).sin_cos(); let d = (BIG - 1.5) / s.abs().max(c.abs()); [c * d, s * d] }).collect();
    MapData { id, half: BIG, walls, spawns, zone_radius: 3.5 }
}
pub fn map(id: Map) -> MapData {
    let half_layout: &[[f32; 5]] = match id {
        Map::NeonCity => &[[-10.0, -10.0, 2.5, 2.5, 4.0], [-10.0, 3.0, 2.0, 3.0, 3.0], [-3.0, -9.0, 2.5, 1.2, 2.2], [5.0, -11.0, 1.5, 2.5, 5.0], [-6.0, -3.5, 1.0, 1.0, 1.4]],
        Map::QuantumReactor => &[[-6.0, -6.0, 2.0, 0.6, 1.6], [-7.4, -4.4, 0.6, 1.6, 1.6], [6.0, -6.0, 2.0, 0.6, 1.6], [7.4, -4.4, 0.6, 1.6, 1.6], [0.0, -12.0, 4.0, 0.8, 2.4], [-14.0, 0.0, 0.8, 3.0, 2.4]],
        Map::VoidStation => &[[-12.0, -7.0, 4.0, 0.7, 2.0], [0.0, -8.0, 0.7, 4.0, 2.0], [9.0, -13.0, 0.7, 3.0, 2.0], [-7.0, 0.0, 0.8, 0.8, 3.5]],
        Map::CyberUnderground => &[[-13.0, -5.0, 3.0, 0.6, 1.8], [-5.0, -5.5, 2.0, 0.6, 1.8], [4.0, -8.0, 0.6, 3.5, 1.8], [-9.0, -12.0, 0.6, 3.0, 1.8], [12.0, -5.0, 3.0, 0.6, 1.8], [-7.0, 1.0, 0.6, 2.0, 1.8]],
        Map::AlienFrontier => &[[-11.0, -11.0, 1.6, 1.6, 3.0], [-4.0, -12.5, 1.1, 1.1, 2.0], [-13.0, -2.0, 1.3, 1.3, 2.6], [6.5, -7.5, 1.5, 1.5, 3.4], [-6.5, -5.0, 0.9, 0.9, 1.6], [12.5, -11.0, 1.0, 1.0, 2.0]],
        Map::EnergyLaboratory => &[[-9.0, -9.0, 3.0, 0.7, 1.8], [-11.3, -6.0, 0.7, 2.3, 1.8], [9.0, -9.0, 3.0, 0.7, 1.8], [11.3, -6.0, 0.7, 2.3, 1.8], [0.0, -7.0, 1.4, 1.4, 1.2]],
    };
    let walls = half_layout.iter().flat_map(|&[x, y, hx, hy, h]| {
        let kind = if hx.max(hy) < 1.45 { Prop::Crate } else if hx.min(hy) < 1.0 { Prop::Barrier } else { Prop::Building };
        [Wall { x, y, hx, hy, h, kind }, Wall { x: -x, y: -y, hx, hy, h, kind }]
    }).collect();
    let spawns = vec![[-17.5, -17.5], [17.5, 17.5], [-17.5, 17.5], [17.5, -17.5], [-18.0, 7.5], [18.0, -7.5], [7.5, 18.0], [-7.5, -18.0]];
    MapData { id, half: 20.0, walls, spawns, zone_radius: 3.5 }
}
pub const PICKUPS: [(PickupKind, f32, f32); 6] = [
    (PickupKind::Health, -16.0, 11.5), (PickupKind::Health, 16.0, -11.5), (PickupKind::Armor, 16.0, 11.5),
    (PickupKind::Armor, -16.0, -13.8), (PickupKind::Energy, 0.0, 4.6), (PickupKind::Energy, 0.0, -4.6),
];
