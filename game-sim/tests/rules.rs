use lightforge_protocol::*;
use lightforge_sim::{geom::*, world::*, *};

fn duel(mode: Mode) -> World {
    let mut w = World::new(Config { mode, ..Default::default() });
    for id in 1..=2 { w.add(id, &format!("P{id}"), Loadout::default(), id as u8, None); }
    for d in &mut w.drones { d.protect = 0.0; }
    w.drones[0].pos = v(-3.0, 0.0);
    w.drones[1].pos = v(3.0, 0.0);
    w
}
fn run(w: &mut World, secs: f32) { for _ in 0..(secs / TICK) as u32 { w.step(); } }

#[test]
fn shots_hurt_and_report_their_origin() {
    let mut w = duel(Mode::FreeForAll);
    w.set_input(1, Input { seq: 1, aim: 0.0, buttons: button::PRIMARY, ..Default::default() });
    run(&mut w, 0.5);
    assert!(w.drones[1].hp < 100.0 && w.drones[1].armor < 50.0);
    assert!(w.events.iter().any(|e| matches!(e, Event::Hit { attacker: 1, victim: 2, fx, .. } if *fx < 0.0)));
}
#[test]
fn walls_block_shots() {
    let mut w = duel(Mode::FreeForAll);
    w.map.walls = vec![Wall { x: 0.0, y: 0.0, hx: 0.5, hy: 3.0, h: 1.0, kind: Prop::Barrier }];
    w.set_input(1, Input { seq: 1, buttons: button::PRIMARY, ..Default::default() });
    run(&mut w, 1.0);
    assert_eq!(w.drones[1].hp, 100.0);
}
#[test]
fn hostile_input_cannot_speed_up_or_break_a_drone() {
    let mut w = duel(Mode::FreeForAll);
    assert!(!w.set_input(1, Input { seq: 1, mx: f32::NAN, ..Default::default() }));
    assert!(!w.set_input(1, Input { seq: 1, aim: f32::INFINITY, ..Default::default() }));
    assert!(!w.set_input(1, Input { seq: 1, mx: f32::MAX, my: f32::MAX, ..Default::default() }));
    assert!(w.set_input(1, Input { seq: 5, my: 900.0, ..Default::default() }));
    assert!(!w.set_input(1, Input { seq: 4, ..Default::default() }), "stale packet accepted");
    let from = w.drones[0].pos;
    run(&mut w, 1.0);
    let moved = (w.drones[0].pos - from).len();
    assert!(moved > 4.0 && moved < 8.1, "moved {moved}");
}
#[test]
fn fire_rate_and_magazine_are_enforced() {
    let mut w = duel(Mode::FreeForAll);
    w.drones[1].pos = v(3.0, 15.0);
    w.set_input(1, Input { seq: 1, buttons: button::PRIMARY, ..Default::default() });
    run(&mut w, 1.0);
    let shots = w.events.iter().filter(|e| matches!(e, Event::Fire { id: 1, .. })).count();
    assert!((8..=9).contains(&shots), "{shots}");
}
#[test]
fn shield_absorbs_and_team_mates_are_safe() {
    let mut w = duel(Mode::FreeForAll);
    w.set_input(2, Input { seq: 1, buttons: button::SHIELD, ..Default::default() });
    w.set_input(1, Input { seq: 1, buttons: button::PRIMARY, ..Default::default() });
    run(&mut w, 0.6);
    assert!(w.drones[1].hp > 95.0);
    let mut w = duel(Mode::TeamDeathmatch);
    w.drones[1].team = 1;
    w.set_input(1, Input { seq: 1, buttons: button::PRIMARY, ..Default::default() });
    run(&mut w, 1.0);
    assert_eq!(w.drones[1].hp, 100.0);
}
#[test]
fn every_weapon_can_eliminate_and_respawn_follows() {
    for &primary in Weapon::ALL {
        let mut w = duel(Mode::FreeForAll);
        w.drones[0].load.primary = primary;
        w.drones[0].ammo[0] = data::spec(primary).mag;
        w.set_input(1, Input { seq: 1, buttons: button::PRIMARY, ..Default::default() });
        for _ in 0..900 { if w.drones[1].alive { w.drones[1].pos = v(3.0, 0.0); } w.step(); }
        assert!(w.drones[0].kills > 0, "{primary:?} never eliminated");
        assert!(w.events.iter().any(|e| matches!(e, Event::Spawn { id: 2, .. })));
    }
}
#[test]
fn abilities_have_counterplay() {
    let mut w = duel(Mode::FreeForAll);
    w.set_input(1, Input { seq: 1, buttons: button::ABILITY, ..Default::default() });
    w.step();
    assert!(w.drones[1].stun > 0.0);
    let mut w = duel(Mode::FreeForAll);
    w.set_input(2, Input { seq: 1, buttons: button::SHIELD, ..Default::default() });
    w.step();
    w.set_input(1, Input { seq: 1, buttons: button::ABILITY, ..Default::default() });
    w.step();
    assert_eq!(w.drones[1].stun, 0.0, "a raised shield should block EMP");
}
/// Full bot matches: every mode on every map must reach a real result with drones inside the arena.
fn finish(mode: Mode) {
    for (k, &map) in Map::ALL.iter().enumerate() {
        let mut w = World::new(Config { mode, map, time_limit: 120.0, score_limit: 12, seed: 7 + k as u64, difficulty: Difficulty::Normal });
        for id in 1..=4 { w.add(id, &format!("Bot{id}"), Loadout { primary: Weapon::ALL[id as usize], secondary: Weapon::M1911, ability: Ability::ALL[id as usize], perk: Perk::Medic }, 0, Some(Difficulty::Hard)); }
        let mut hits = 0;
        for _ in 0..30 * 900 {
            w.step();
            hits += w.snapshot().events.iter().filter(|e| matches!(e, Event::Hit { .. } | Event::Infected { .. })).count();
            for d in &w.drones { assert!(d.pos.x.abs() <= w.map.half && d.pos.y.abs() <= w.map.half && d.hp.is_finite()); }
            if w.over.is_some() { break; }
        }
        assert!(w.over.is_some(), "{mode:?} on {map:?} never ended (wave {})", w.wave);
        assert!(hits > 0, "{mode:?} on {map:?} had no combat");
        println!("{mode:?} {map:?}: {} wins at {:.0}s, wave {}, {hits} hits", w.over.as_ref().unwrap(), w.time, w.wave);
    }
}
#[test] fn bots_finish_free_for_all() { finish(Mode::FreeForAll) }
#[test] fn bots_finish_team_deathmatch() { finish(Mode::TeamDeathmatch) }
#[test] fn bots_finish_core_rush() { finish(Mode::CoreRush) }
#[test] fn bots_finish_king() { finish(Mode::KingOfTheArena) }
#[test] fn bots_finish_survival() { finish(Mode::Survival) }
#[test] fn bots_finish_infection() { finish(Mode::Infection) }
#[test] fn bots_finish_reactor() { finish(Mode::ReactorDefense) }

#[test]
fn armour_soaks_light_hits_and_yields_to_piercing_ones() {
    // Health lost per point of incoming damage, by weapon.
    let share = |w: Weapon| {
        let mut m = duel(Mode::FreeForAll);
        m.drones[0].load.primary = w;
        m.set_input(1, Input { seq: 1, buttons: button::PRIMARY, ..Default::default() });
        while m.drones[1].hp == 100.0 { m.step(); }
        let d = &m.drones[1];
        (100.0 - d.hp) / (150.0 - d.hp - d.armor)
    };
    let (light, heavy) = (share(Weapon::Mp5), share(Weapon::Kar98k));
    assert!(light < 0.38 && heavy > 0.75, "light {light}, heavy {heavy}");
    let mut bare = duel(Mode::FreeForAll);
    bare.drones[1].armor = 0.0;
    bare.set_input(1, Input { seq: 1, buttons: button::PRIMARY, ..Default::default() });
    let mut clad = duel(Mode::FreeForAll);
    clad.set_input(1, Input { seq: 1, buttons: button::PRIMARY, ..Default::default() });
    run(&mut bare, 0.8); run(&mut clad, 0.8);
    assert!(clad.drones[1].hp > bare.drones[1].hp);
}
#[test]
fn fire_keeps_burning_until_a_dash_puts_it_out() {
    let lit = || {
        let mut w = duel(Mode::FreeForAll);
        w.drones[0].load.primary = Weapon::Flamethrower;
        w.set_input(1, Input { seq: 1, buttons: button::PRIMARY, ..Default::default() });
        while w.drones[1].burn <= 0.0 { w.step(); }
        w.set_input(1, Input { seq: 2, ..Default::default() });
        run(&mut w, 0.4);
        w.events.clear();
        w
    };
    let burns = |w: &World| w.events.iter().filter(|e| matches!(e, Event::Hit { burn: true, victim: 2, .. })).count();
    let mut w = lit();
    run(&mut w, 1.5);
    assert!(burns(&w) >= 2);
    let mut w = lit();
    w.set_input(2, Input { seq: 1, my: 1.0, buttons: button::DASH, ..Default::default() });
    run(&mut w, 1.5);
    assert!(burns(&w) <= 1, "still burning after a dash");
}
#[test]
fn mines_wait_for_enemies_and_emp_clears_them() {
    let laid = || {
        let mut w = duel(Mode::FreeForAll);
        w.drones[1].pos = v(3.0, 15.0);
        w.drones[0].load.primary = Weapon::Claymore;
        w.drones[0].ammo[0] = 2;
        w.set_input(1, Input { seq: 1, buttons: button::PRIMARY, ..Default::default() });
        w.step();
        w.set_input(1, Input { seq: 2, ..Default::default() });
        run(&mut w, 1.0);
        w
    };
    let mut w = laid();
    assert_eq!(w.shots.len(), 1);
    let at = w.shots[0].pos;
    w.drones[1].pos = at;
    w.step();
    assert!(w.shots.is_empty() && w.drones[1].hp < 100.0);
    let mut w = laid();
    w.drones[1].pos = w.shots[0].pos + v(0.0, 5.0);
    w.set_input(2, Input { seq: 1, buttons: button::ABILITY, ..Default::default() });
    w.step();
    assert!(w.shots.is_empty() && w.drones[1].hp == 100.0);
}
#[test] fn bots_finish_battle_royale() { finish(Mode::BattleRoyale) }
#[test]
fn battle_royale_is_one_life_with_loot_and_a_closing_zone() {
    let mut lasted = vec![];
    for seed in 0..6 {
        let mut w = World::new(Config { mode: Mode::BattleRoyale, map: Map::ALL[seed as usize % 6], seed, ..Default::default() });
        for id in 1..=24 { w.add(id, &format!("B{id}"), Loadout { primary: Weapon::Awm, ..Default::default() }, 0, Some(Difficulty::Normal)); }
        assert!(w.drones.iter().all(|d| d.load.primary == Weapon::M1911 && d.armor == 0.0), "someone started with an advantage");
        let (mut spawns, mut armed) = (0, 0);
        while w.over.is_none() && w.time < 330.0 {
            w.step();
            let s = w.snapshot();
            spawns += s.events.iter().filter(|e| matches!(e, Event::Spawn { .. })).count();
            armed = armed.max(w.drones.iter().filter(|d| d.load.primary != Weapon::M1911).count());
        }
        assert_eq!(spawns, 24, "somebody came back");
        assert!(armed >= 10, "only {armed} found a weapon");
        let table = w.standings();
        assert!(w.over.is_some() && table[0].won && table[0].score == 24 && table.iter().filter(|s| s.won).count() == 1, "{table:?}");
        lasted.push(w.time as u32);
    }
    println!("battle royale lengths {lasted:?}");
    assert!(lasted.iter().all(|t| (70..=290).contains(t)), "{lasted:?}");
}
#[test]
fn an_awm_hit_drops_a_fully_armoured_player() {
    let mut w = duel(Mode::FreeForAll);
    w.drones[0].load.primary = Weapon::Awm;
    w.set_input(1, Input { seq: 1, buttons: button::PRIMARY, ..Default::default() });
    w.step();
    assert!(!w.drones[1].alive);
    assert!(w.drones[0].gap[0] > 2.0, "the bolt should take time");
}
#[test]
fn towns_leave_room_to_walk_everywhere_that_matters() {
    for &id in Map::ALL {
        let m = data::big_map(id);
        let nav = ai::Nav::new(&m);
        for s in &m.spawns { assert!(!nav.path(v(s[0], s[1]), v(0.0, 0.0)).is_empty(), "{id:?} spawn {s:?} is cut off"); }
        assert!(m.walls.iter().filter(|w| w.kind == Prop::Building).count() >= 14, "{id:?} is not much of a town");
    }
}
#[test]
fn jumping_vaults_low_cover_but_never_a_building() {
    let cross = |h: f32, jump: bool| {
        let mut w = duel(Mode::FreeForAll);
        w.map.walls = vec![Wall { x: 0.0, y: 0.0, hx: 0.8, hy: 6.0, h, kind: Prop::Crate }];
        w.drones[1].pos = v(3.0, 15.0);
        w.drones[0].pos = v(-3.0, 0.0);
        let mut top = 0.0f32;
        for k in 0..60 {
            let near = w.drones[0].pos.x > -2.2;
            w.set_input(1, Input { seq: k + 1, mx: 1.0, buttons: if jump && near && k % 2 == 0 { button::JUMP } else { 0 }, ..Default::default() });
            w.step();
            top = top.max(w.drones[0].z);
        }
        (w.drones[0].pos.x, top)
    };
    assert!(cross(1.6, false).0 < 0.0, "walked through a crate");
    assert!(cross(1.6, true).0 > 2.0, "could not vault a crate");
    let (x, top) = cross(9.0, true);
    assert!(x < 0.0 && top < 2.0, "climbed a building: {x} {top}");
}
#[test]
fn holding_jump_does_not_fly_and_landing_is_solid() {
    let mut w = duel(Mode::FreeForAll);
    w.map.walls = vec![Wall { x: -3.0, y: 0.0, hx: 1.0, hy: 1.0, h: 1.5, kind: Prop::Car }];
    w.drones[0].pos = v(-3.0, 0.0);
    w.drones[0].z = 1.5;
    run(&mut w, 0.5);
    assert_eq!(w.drones[0].z, 1.5, "fell through a car");
    let mut top = 0.0f32;
    for k in 0..90 { w.set_input(1, Input { seq: k + 1, buttons: button::JUMP, ..Default::default() }); w.step(); top = top.max(w.drones[0].z); }
    assert!(top < 3.0 && w.drones[0].z == 1.5, "{top} {}", w.drones[0].z);
}
#[test]
fn the_healing_beat_mends_you_but_not_your_enemy() {
    let mut w = duel(Mode::FreeForAll);
    for d in &mut w.drones { d.hp = 50.0; d.load.ability = Ability::HealingBeat; }
    w.drones[1].pos = v(-1.0, 0.0);
    w.set_input(1, Input { seq: 1, buttons: button::ABILITY, ..Default::default() });
    run(&mut w, 3.0);
    assert!(w.drones[0].hp > 65.0 && w.drones[1].hp == 50.0);
}
#[test]
fn passive_skills_change_the_things_they_claim_to() {
    let armour = |perk| { let mut w = duel(Mode::FreeForAll); w.drones[1].load.perk = perk; w.set_input(1, Input { seq: 1, buttons: button::PRIMARY, ..Default::default() }); while w.drones[1].hp == 100.0 { w.step(); } w.drones[1].hp };
    assert!(armour(Perk::Bulwark) > armour(Perk::Sprinter));
    let speed = |perk| { let mut w = duel(Mode::FreeForAll); w.drones[0].load.perk = perk; w.set_input(1, Input { seq: 1, my: 1.0, ..Default::default() }); run(&mut w, 0.8); w.drones[0].pos.y };
    assert!(speed(Perk::Sprinter) > speed(Perk::Medic));
    let mut w = duel(Mode::FreeForAll);
    w.drones[0].load.perk = Perk::Bloodlust;
    w.drones[0].hp = 40.0;
    w.drones[1].hp = 1.0;
    w.set_input(1, Input { seq: 1, buttons: button::PRIMARY, ..Default::default() });
    run(&mut w, 0.6);
    assert_eq!(w.drones[0].hp, 65.0);
}
#[test]
fn ice_walls_stop_shots_until_they_break_and_then_run_out() {
    let mut w = duel(Mode::FreeForAll);
    w.map.walls.clear();
    let mut w2 = World::new(Config::default());
    std::mem::swap(&mut w2.drones, &mut w.drones);
    let mut w = w2;
    w.drones[1].aim = std::f32::consts::PI;
    w.drones[1].input.aim = std::f32::consts::PI;
    let fixed = w.map.walls.len();
    w.set_input(2, Input { seq: 1, aim: std::f32::consts::PI, buttons: button::WALL, ..Default::default() });
    w.step();
    assert_eq!((w.map.walls.len(), w.drones[1].ice), (fixed + 1, 1));
    w.set_input(1, Input { seq: 1, buttons: button::PRIMARY, ..Default::default() });
    run(&mut w, 1.0);
    assert_eq!(w.drones[1].hp, 100.0, "shot through ice");
    run(&mut w, 8.0);
    assert!(w.drones[1].hp < 100.0 || w.drones[1].deaths > 0, "ice never broke");
    assert_eq!(w.map.walls.len(), fixed, "broken ice still blocks");
    for k in 0..4 { w.set_input(2, Input { seq: 2 + k, buttons: if k % 2 == 0 { 0 } else { button::WALL }, ..Default::default() }); w.step(); }
    assert!(w.ice.len() <= 2);
}
#[test]
fn low_cover_protects_you_until_you_stand_and_fire() {
    let hurt = |buttons: u16| {
        let mut w = duel(Mode::FreeForAll);
        w.map.walls = vec![Wall { x: 1.6, y: 0.0, hx: 0.6, hy: 3.0, h: 1.5, kind: Prop::Car }];
        w.drones[1].aim = std::f32::consts::PI;
        w.set_input(1, Input { seq: 1, buttons: button::PRIMARY, ..Default::default() });
        for k in 0..45 { w.set_input(2, Input { seq: k + 1, aim: std::f32::consts::PI, buttons, ..Default::default() }); w.drones[0].exposed = 0.0; w.step(); }
        w.drones[1].hp
    };
    assert_eq!(hurt(button::CROUCH), 100.0, "crouching behind a car was not safe");
    assert!(hurt(button::PRIMARY) < 100.0, "firing over cover should expose you");
}
#[test]
fn you_ride_jump_glide_and_land_where_you_steer() {
    let mut w = World::new(Config { mode: Mode::BattleRoyale, ..Default::default() });
    w.add(1, "A", Loadout::default(), 0, None);
    w.add(2, "B", Loadout::default(), 0, None);
    run(&mut w, 5.0);
    assert_eq!((w.drones[0].drop, w.drones[1].drop), (DropState::Plane, DropState::Plane));
    let at = w.drones[0].pos;
    w.set_input(1, Input { seq: 1, mx: 1.0, buttons: button::JUMP, ..Default::default() });
    let (mut chute, mut secs) = (false, 0.0);
    while w.drones[0].drop != DropState::Landed && secs < 40.0 { w.step(); secs += TICK; chute |= w.drones[0].drop == DropState::Parachute; }
    let d = &w.drones[0];
    assert!(chute && (5.0..20.0).contains(&secs), "took {secs}s");
    assert!(d.pos.x - at.x > 25.0 || d.pos.x > 95.0, "steering did nothing");
    assert!(d.hp == 100.0 && d.z == floor_at(d.pos, d.z, &w.map.walls));
    run(&mut w, 25.0);
    assert_eq!(w.drones[1].drop, DropState::Landed, "the plane never let B out");
}
#[test]
fn nobody_is_left_hanging_in_the_air() {
    for seed in 0..6 {
        let mut w = World::new(Config { mode: Mode::BattleRoyale, map: Map::ALL[seed as usize % 6], seed, ..Default::default() });
        for id in 1..=24 { w.add(id, "B", Loadout::default(), 0, Some(Difficulty::Normal)); }
        run(&mut w, 34.0);
        let up: Vec<_> = w.drones.iter().filter(|d| d.alive && d.drop != DropState::Landed).map(|d| (d.id, d.z, d.pos)).collect();
        assert!(up.is_empty(), "{up:?}");
    }
}
