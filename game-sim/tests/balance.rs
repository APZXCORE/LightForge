//! Guards against matches that technically finish but are not fun. Averages over seeds, so it is slower than rules.rs.
use lightforge_protocol::*;
use lightforge_sim::*;

fn play(mode: Mode, map: Map, seed: u64, loads: &[Loadout], skill: Difficulty) -> World {
    let mut w = World::new(Config { mode, map, seed, time_limit: 180.0, score_limit: 999, difficulty: Difficulty::Normal });
    for (k, l) in loads.iter().enumerate() { w.add(k as u16 + 1, "Bot", *l, 0, Some(skill)); }
    while w.over.is_none() && w.time < 900.0 { w.step(); w.events.clear(); }
    w
}
fn mixed(shift: usize) -> Vec<Loadout> { (0..4).map(|k| Loadout { primary: Weapon::ALL[(k + shift) % Weapon::ALL.len()], secondary: Weapon::M1911, ability: Ability::ALL[(k + shift) % Ability::ALL.len()], perk: Perk::Medic }).collect() }

#[test]
fn no_weapon_dominates_or_is_useless() {
    // Mines need planning rather than aim, so they have their own test in rules.rs.
    let guns: Vec<Weapon> = Weapon::ALL.iter().copied().filter(|&w| w != Weapon::Claymore).collect();
    let mut dealt = vec![0.0f32; guns.len()];
    for seed in 0..12u64 {
        // Same weapon in both slots, so its damage is its own.
        let loads: Vec<_> = guns.iter().map(|&w| Loadout { primary: w, secondary: w, ability: Ability::Overcharge, perk: Perk::Medic }).collect();
        for (k, d) in play(Mode::FreeForAll, Map::ALL[seed as usize % 6], seed, &loads, Difficulty::Hard).drones.iter().enumerate() { dealt[k] += d.dealt; }
    }
    let fair = dealt.iter().sum::<f32>() / guns.len() as f32;
    for (w, d) in guns.iter().zip(&dealt) { println!("{w:?}: {:.2}x fair share", d / fair); }
    for (w, d) in guns.iter().zip(&dealt) { assert!((0.5..1.7).contains(&(d / fair)), "{w:?} is at {:.2}x", d / fair); }
}
#[test]
fn infection_lasts_long_enough_to_be_a_chase() {
    let t: Vec<f32> = (0..18).map(|s| play(Mode::Infection, Map::ALL[s % 6], s as u64, &mixed(s), Difficulty::Normal).time).collect();
    let mean = t.iter().sum::<f32>() / t.len() as f32;
    println!("infection mean {mean:.0}s, {t:.0?}");
    assert!(mean > 30.0);
}
#[test]
fn defence_modes_are_hard_but_winnable() {
    let mut all = vec![];
    for mode in [Mode::ReactorDefense, Mode::Survival] {
        let r: Vec<_> = (0..12).map(|s| { let w = play(mode, Map::ALL[s % 6], s as u64, &mixed(s), Difficulty::Hard); (w.wave, w.over.as_deref() == Some("Defenders")) }).collect();
        let wins = r.iter().filter(|x| x.1).count();
        println!("{mode:?}: {wins}/12 won, waves {:?}", r.iter().map(|x| x.0).collect::<Vec<_>>());
        all.push((mode, wins));
    }
    for (mode, wins) in all { assert!((1..=11).contains(&wins), "{mode:?} won {wins}/12"); }
}
