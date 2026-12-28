# LIGHTFORGE

**Your world. Your arena. Your rules.**

A free, open-source multiplayer shooter you host yourself. One Windows laptop runs the server, and everyone on the same Wi-Fi joins. No accounts, no cloud, no paid services.

![Lobby](documentation/images/lobby.png)

> **Early development.** There is no download yet. The table below says what works today and what does not.

## What is in it

- **Battle Royale:** jump from the plane, steer your parachute, and land anywhere on a 200 m island with downtown, suburbs, a freight yard and woods. Loot weapons and beat the closing zone, with up to 24 bots.
- **4v4 Teams, Free for All, King of the Arena, Core Rush, Infection, Survival and Reactor Defense** on six smaller arenas.
- **Third person, first person or top down.** Switch between first and third person during a match.
- **AR game (not yet tried on a phone):** the fight fills your real room, or sits on a table.
- **12 weapons**, from the M1911 to the AWM with an 8x scope, each with its own recoil, reload and armour piercing.
- **Movement:** jump, vault over cars and crates, crouch, dash, take cover and throw ice walls.
- **12 characters, 8 outfits, 7 powers and 6 passive skills.**
- **Editable controls:** move, resize and fade every button, with 2, 3 and 4 finger layouts.
- **Damage you can read:** arrows point to who hit you. Blue means shield, amber means armour and red means health.

## Status

| Part | State |
| --- | --- |
| Game rules and bots | Working, with automated tests |
| Server: rooms, 4v4 teams, reconnecting, LAN discovery, match history | Working, tested with real network clients |
| 3D game client | Playable from the Godot editor on Windows. Lowers its own graphics on slow machines |
| AR mode | Runs with a simulated camera on a computer. **Not yet run on a phone** |
| Android APK | Build script written, APK not built yet |
| LIGHTFORGE HOST Windows app | Interface builds. The app itself is not finished |
| Ranked play | Not started |

## Run it from source

You need [Rust](https://rustup.rs) 1.95 or newer (on Windows, also the Visual Studio C++ Build Tools) and [Godot 4.7.2](https://godotengine.org/download/archive/4.7.2-stable/).

1. Start the server:

   ```
   cargo run --release -p lightforge-server
   ```

2. Open `android-game/project.godot` in Godot and press **F5**.
3. Pick your server from the list. If it does not appear, type the laptop's IP address and port `47800`.
4. Press **START** when everyone is in. The first player chooses the mode and map.

If other devices cannot connect, allow the server through Windows Firewall on **private** networks.

### Desktop controls

| Key | Action | Key | Action |
| --- | --- | --- | --- |
| W A S D | Move | Shift | Dash |
| Mouse | Look | Q | Shield |
| Left click | Fire | E | Power |
| Right click | Scope | R | Reload |
| F | Second weapon | G | Pick up weapon |
| Space | Jump, vault, leave the plane | Ctrl | Crouch |
| X | Ice wall | V | First or third person |
| Esc | Free the mouse | | |

## Tests

```
cargo test --workspace
```

They play complete bot matches in every mode on every map, check weapon balance, and connect real clients to a real server.

## How it fits together

| Folder | What it does |
| --- | --- |
| `game-sim` | All rules, weapons, maps and bots. No networking |
| `shared-protocol` | Messages between phone and server, and the AR alignment maths |
| `dedicated-server` | Rooms, joining, discovery, history. Decides every hit and score |
| `android-game` | The Godot game |
| `host-desktop` | LIGHTFORGE HOST, the Windows app (in progress) |
| `offline-practice` | Runs the same rules inside the game, without a server (in progress) |

To add a weapon or map, start in `game-sim/src/data.rs`.

## Privacy and safety

- Phones on your home network can join without a code. Turn off `open_lan` in `config.json` on shared Wi-Fi.
- Addresses outside your private network are refused unless you turn on `allow_public`. Traffic is not encrypted, so leave that off for home play.
- In AR the camera picture stays on the phone. Look around first, keep the floor clear and do not run.

## Licence

Code is [MIT](LICENSE). Models, fonts and libraries are listed in [THIRD_PARTY.md](THIRD_PARTY.md).
