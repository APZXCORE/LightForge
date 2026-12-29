# LIGHTFORGE

**Your world. Your arena. Your rules.**

A free, open-source multiplayer shooter you host yourself. One Windows laptop runs the server, and everyone on the same Wi-Fi joins. No accounts, no cloud, no paid services.

![Lobby](documentation/images/lobby.png)

## Download

| | |
| --- | --- |
| **[Android APK](https://github.com/APZXCORE/LightForge/raw/downloads/LIGHTFORGE-Android.apk)** (94 MB) | The game. Android 10 or newer, 64-bit |
| **[Windows Host installer](https://github.com/APZXCORE/LightForge/raw/downloads/LIGHTFORGE-Host-Setup.exe)** (5 MB) | The server app |
| [Windows Host, portable](https://github.com/APZXCORE/LightForge/raw/downloads/LIGHTFORGE-Host-Portable.zip) | Same app, no install |

**To play:** install Host on a Windows laptop and press **Start server**. On **Network**, press **Allow through firewall**. Install the APK on each phone, join the same Wi-Fi, open the game and tap your server. If it is not listed, scan the QR code that Host shows with the phone camera, or open the link in the phone browser. You can also type the address and port.

![LIGHTFORGE Host](documentation/images/host.png)

> **Test version, 0.2.1.** 0.1.0 and 0.2.0 closed by themselves on a real phone. 0.2.1 removes a graphics setting that leaks memory on many Android phones and is the likely cause, but **0.2.1 has not been confirmed on a phone yet**. If it closes again, the next start shows the reason by itself: please put a screenshot of it in an issue. Windows may warn that the installer is from an unknown publisher, because it is not signed with a paid certificate.

## What is in it

- **Battle Royale:** jump from the plane, steer your parachute, and land anywhere on a 200 m island with downtown, suburbs, a freight yard and woods. Loot weapons and beat the closing zone, with up to 24 bots.
- **4v4 Teams, Free for All, King of the Arena, Core Rush, Infection, Survival and Reactor Defense** on six smaller arenas.
- **Third person, first person or top down.** Switch between first and third person during a match.
- **AR game (not yet tried on a phone):** the fight fills your real room, or sits on a table.
- **12 weapons**, from the M1911 to the AWM with an 8x scope, each with its own recoil, reload and armour piercing.
- **Movement:** jump, vault over cars and crates, crouch, dash, take cover and throw ice walls.
- **12 characters, 8 outfits, 7 powers and 6 passive skills.**
- **Editable controls:** move, resize and fade every button, with 2, 3 and 4 finger layouts.
- **Fits the phone:** picks graphics for your phone on the first start and lowers them if a match runs slowly. Choose 30, 60, 90 or 120 FPS, or no limit, and the resolution.
- **Damage you can read:** arrows point to who hit you. Blue means shield, amber means armour and red means health.

## Status

| Part | State |
| --- | --- |
| Game rules and bots | Working, with automated tests |
| Server: rooms, 4v4 teams, reconnecting, LAN discovery, match history | Working, tested with real network clients |
| 3D game client | Full matches played on a Windows PC against the real server |
| AR mode | Runs with a simulated camera on a computer. **Not yet run on a phone** |
| Android APK | 0.1.0 and 0.2.0 closed by themselves on a phone. 0.2.1 is built and signed with a test key, **not yet confirmed on a phone**. 64-bit phones only |
| LIGHTFORGE HOST Windows app | Working. The server parts are tested; the redesigned window was opened and checked on Windows |
| Joining by QR code or link | The join page is tested. Opening the game from it is **not yet tried on a phone** |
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
| `host-desktop` | LIGHTFORGE HOST, the Windows app |
| `offline-practice` | Runs the same rules inside the game, for solo play without a server |

Build the APK with `scripts/build-android.sh` and the Windows app with `scripts/build-host.sh`.

To add a weapon or map, start in `game-sim/src/data.rs`.

## Privacy and safety

- Phones on your home network can join without a code. Turn off `open_lan` in `config.json` on shared Wi-Fi.
- Addresses outside your private network are refused unless you turn on `allow_public`. Traffic is not encrypted, so leave that off for home play.
- In AR the camera picture stays on the phone. Look around first, keep the floor clear and do not run.

## Licence

Inspired by games like Free Fire and PUBG. LIGHTFORGE is not affiliated with or endorsed by their owners and uses none of their files.

Code is [MIT](LICENSE). Models, fonts and libraries are listed in [THIRD_PARTY.md](THIRD_PARTY.md).
