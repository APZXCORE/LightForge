//! Balance numbers and map layouts. Edit here to add weapons, abilities or arenas.
use lightforge_protocol::*;

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Kind { Bolt, Pierce, Phase, Hitscan, Chain, Bomb, Seeker, Mine }
#[derive(Clone, Copy, Debug)]
pub struct Spec { pub kind: Kind, pub damage: f32, pub interval: f32, pub mag: u16, pub reload: f32, pub speed: f32, pub range: f32, pub splash: f32, pub spread: f32, pub size: f32, pub pierce: f32, pub pellets: u8, pub burn: f32 }

pub fn spec(w: Weapon) -> Spec {
    let s = |kind, damage, interval, mag, reload, speed, range, splash, spread, size, pierce| Spec { kind, damage, interval, mag, reload, speed, range, splash, spread, size, pierce, pellets: 1, burn: 0.0 };
    match w {
        Weapon::PhotonBlaster => s(Kind::Bolt, 13.0, 0.22, 16, 1.1, 34.0, 26.0, 0.0, 0.015, 0.15, 0.15),
        Weapon::PlasmaRifle => s(Kind::Bolt, 20.0, 0.36, 12, 1.6, 22.0, 22.0, 1.6, 0.03, 0.25, 0.3),
        Weapon::QuantumCannon => s(Kind::Pierce, 42.0, 1.05, 4, 2.2, 28.0, 30.0, 0.0, 0.0, 0.4, 0.75),
        Weapon::VoidLauncher => s(Kind::Phase, 58.0, 1.2, 3, 2.4, 12.0, 24.0, 2.8, 0.0, 0.5, 0.5),
        Weapon::ArcLightning => s(Kind::Chain, 6.0, 0.16, 30, 1.9, 0.0, 9.0, 0.0, 0.35, 0.0, 0.1),
        Weapon::EnergySniper => s(Kind::Hitscan, 34.0, 1.5, 3, 2.5, 0.0, 45.0, 0.0, 0.0, 0.0, 0.75),
        Weapon::GravityBomb => s(Kind::Bomb, 52.0, 2.0, 2, 3.4, 15.0, 12.0, 4.0, 0.0, 0.4, 0.4),
        Weapon::PulseRepeater => s(Kind::Bolt, 7.5, 0.085, 40, 2.0, 30.0, 18.0, 0.0, 0.1, 0.12, 0.0),
        Weapon::PrismScatter => Spec { pellets: 8, ..s(Kind::Bolt, 8.0, 0.95, 5, 2.1, 32.0, 11.0, 0.0, 0.2, 0.12, 0.05) },
        Weapon::SolarFlare => Spec { burn: 2.5, ..s(Kind::Bolt, 5.5, 0.075, 45, 2.2, 15.0, 7.5, 0.0, 0.16, 0.35, 0.35) },
        Weapon::SeekerSwarm => Spec { pellets: 2, ..s(Kind::Seeker, 15.0, 0.75, 6, 2.4, 13.0, 24.0, 0.0, 0.35, 0.2, 0.3) },
        Weapon::NovaMine => s(Kind::Mine, 60.0, 1.6, 2, 4.0, 0.0, 4.0, 3.0, 0.0, 0.3, 0.45),
    }
}
pub fn weapon_table() -> Vec<WeaponInfo> {
    Weapon::ALL.iter().map(|&weapon| { let s = spec(weapon); WeaponInfo { weapon, damage: s.damage, interval: s.interval, magazine: s.mag, reload: s.reload, range: s.range, splash: s.splash, pierce: s.pierce } }).collect()
}
pub fn ability_cooldown(a: Ability) -> f32 {
    match a { Ability::EmpBlast => 16.0, Ability::TimeDistortion => 18.0, Ability::GravityField => 15.0, Ability::Overcharge => 20.0, Ability::HolographicDecoy => 14.0 }
}

/// Each layout lists one half; it is rotated 180 degrees so both sides are fair. The centre stays open.
/// Battle royale joins four copies of a layout into one arena twice as wide.
pub fn big_map(id: Map) -> MapData {
    let m = map(id);
    let tiles = [(-20.0, -20.0), (20.0, -20.0), (-20.0, 20.0), (20.0, 20.0)];
    let walls = tiles.iter().flat_map(|&(x, y)| m.walls.iter().map(move |w| Wall { x: w.x + x, y: w.y + y, ..*w })).collect();
    let spawns = (0..16).map(|k| { let (s, c) = (k as f32 * std::f32::consts::TAU / 16.0).sin_cos(); let r = 37.5 / s.abs().max(c.abs()); [c * r, s * r] }).collect();
    MapData { half: 40.0, walls, spawns, ..m }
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
    let walls = half_layout.iter().flat_map(|&[x, y, hx, hy, h]| [Wall { x, y, hx, hy, h }, Wall { x: -x, y: -y, hx, hy, h }]).collect();
    let spawns = vec![[-17.5, -17.5], [17.5, 17.5], [-17.5, 17.5], [17.5, -17.5], [-18.0, 7.5], [18.0, -7.5], [7.5, 18.0], [-7.5, -18.0]];
    MapData { id, half: 20.0, walls, spawns, zone_radius: 3.5 }
}
pub const PICKUPS: [(PickupKind, f32, f32); 6] = [
    (PickupKind::Health, -16.0, 11.5), (PickupKind::Health, 16.0, -11.5), (PickupKind::Armor, 16.0, 11.5),
    (PickupKind::Armor, -16.0, -13.8), (PickupKind::Energy, 0.0, 4.6), (PickupKind::Energy, 0.0, -4.6),
];
