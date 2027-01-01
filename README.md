# Melty Blood Encore

A fan reimplementation of the **MELTY BLOOD Actress Again Current Code** (MBAACC) fighting engine in [Godot 4.6](https://godotengine.org), written from scratch in GDScript.

The project started as something for the author and friends. It was put online later so that other people can use it too.

> [!WARNING]
> **This project is 100% AI-generated.** All of the code, tools, build scripts and documentation were written by an AI model (Claude, working through Claude Code) under the author's direction. No human wrote or reviewed the code line by line. It was checked with automated tests and by playing, and the known gaps are listed in [Differences from the original](#differences-from-the-original). Expect bugs, wrong assumptions and rough edges, and read the code before you trust it with anything.

| | |
|---|---|
| ![Shiki Ryougi against Wallachia](docs/fight_ryougi.gif) | ![Shiki Tohno against Arcueid](docs/fight_shiki.gif) |
| ![Ciel against Akiha](docs/fight_ciel.gif) | ![White Len against Sion Tatari](docs/fight_wlen.gif) |
| ![Main menu](docs/menu.jpg) | ![Character select](docs/select.jpg) |

*Gameplay recorded in this engine, CPU against CPU.*

The engine reads move data, sprites, sounds, stages and music from **your own copy** of the game and plays them by the rules worked out from the original executable, its data files and frame-by-frame recordings.

> The repository holds the code only. To build from it you need your own copy of MBAACC. A second game, *MELTY BLOOD Act Cadenza*, is an optional dependency for menu music and the announcer, see [Act Cadenza](#act-cadenza-optional-dependency).

## Features

- **Roster:** 28 fighters and 3 teams (Hisui & Kohaku, Neco & Mech, Kohaku & Mech), each in Crescent, Full and Half Moon.
- **Training:** damage and frame data, hitboxes, dummy behaviour (block, tech, shield, attacks on its own).
- **Versus:** two players on one computer or against the CPU with several difficulty levels.
- **Online:** direct connection with rollback, rooms for 2 to 8 players, a queue, spectators and pause. No central server.
- **Replays** of online matches, saved automatically, and a player profile with statistics.
- **Mods:** fighters, stages, music, translations and code, switched on and off in the menu. See [mods/README.md](mods/README.md).
- **Languages:** English, Russian, Spanish, Brazilian Portuguese and Japanese. Mods can add more.
- **Controls:** remappable keyboard and gamepad, vibration, DualSense haptics over USB.
- **Picture:** 16:9 with side panels, optional sharp portraits.

## Requirements

- Windows 10/11, 64-bit. The setup and packing scripts are only used and tested on Windows. The engine code itself is plain GDScript, but Linux and macOS have not been tried.
- [Godot 4.6.2](https://godotengine.org/download/archive/4.6.2-stable/). Development uses the .NET edition; the project has no C# code, so the standard edition should work too.
- [Python 3](https://www.python.org) with Pillow and NumPy.
- A copy of MBAACC for PC with the archives `0000.p`, `0001x.p`, `0002.p`, `0003x.p`, `0005x.p` and, if you have it, the patch `0008x.p`. Tested with one non-Steam PC version; archives of the Steam version have not been checked.
- About 5 GB of free disk space during setup.

## Build and run

Run the commands from the repository folder. Replace the paths with your own.

1. Install the Python packages:

   ```powershell
   pip install pillow numpy
   ```

2. Extract the game data into `game/`. This takes several minutes and does not change anything in the MBAACC folder:

   ```powershell
   python -X utf8 tools/setup_assets.py "D:/Games/MBAACC"
   ```

   To try it quickly with a few fighters, add `--only=shiki,arc,sion`. The others will be locked on character select.

3. Import the project once:

   ```powershell
   & "C:/Godot/Godot_v4.6.2-stable_win64.exe" --headless --path game --import
   ```

4. Play:

   ```powershell
   & "C:/Godot/Godot_v4.6.2-stable_win64.exe" --path game
   ```

Optional steps:

- **Standalone build.** Creates `build/release/Melty Blood Encore` with `Play.bat`; nothing needs to be installed to run it.

  ```powershell
  python -X utf8 tools/make_build.py --godot="C:/Godot/Godot_v4.6.2-stable_win64.exe"
  ```

  Sprites, voices and stages are packed into `game/packs/*.pck`, one file per fighter: identical files are stored once and PNG becomes lossless WebP, which halves the size. The first run takes about 10 minutes, later ones reuse the cache. Add `--loose` to keep ordinary files. `Unpack sprites.bat` in the build gets the originals back for making mods.

- **DualSense haptics.** Builds a small helper with the C# compiler that ships with Windows. Without it the pad uses ordinary vibration.

  ```powershell
  python -X utf8 tools/build_haptics.py
  ```

- **Sharp portraits.** Enlarges portraits three times with [Real-ESRGAN ncnn-vulkan](https://github.com/xinntao/Real-ESRGAN), which you download separately:

  ```powershell
  python -X utf8 tools/upscale_art.py --app="C:/Tools/realesrgan"
  ```

## Act Cadenza (optional dependency)

Some of the presentation is not MBAACC material. It comes from *MELTY BLOOD Act Cadenza* and has to be imported from **your own copy** of that game:

- music of the main menu, online menu, character select and VS screen;
- "Bad Presentiment" for the victory screen;
- the "match found" sound;
- the announcer's voice;
- most of the profile icons (faces from the dialogue scenes).

To import: open **Mods** in the main menu and choose the Act Cadenza import, or drop the game folder onto the window. The archives `01.p`, `04.p` and `10.p` are required. The import creates a personal mod, `mods/cadenza`, which can be turned off or deleted like any other mod.

**Without Act Cadenza** the game is fully playable: the menus and the VS screen have no music, the victory screen plays "Cinch!" from MBAACC, the announcer is the standard one from MBAACC, and there are two profile icons.

## Default controls

| | Player 1 | Player 2 | Gamepad (Xbox / PlayStation) |
|---|---|---|---|
| Move | WASD or arrows | Numpad 8 4 5 6 | D-pad or left stick |
| A, B, C | J, K, L | Numpad 1, 2, 3 | X, A, B / Square, Cross, Circle |
| D (shield) | I | Numpad 0 | LB / L1 |
| A+D | U | Numpad . | RB / R1 |

Tab or Start opens the menu during a fight. Everything can be changed in Settings.

## Online play

One player creates a room and sends its code to the others. The code contains the host's IP address and port, so share it only with people you trust. Outside a local network or a VPN such as Tailscale or Radmin, one of the UDP ports 17420 to 17427 must be open on the host's side; the room menu can ask the router for that through UPnP.

On early builds the author played online with real people, and the connection felt better than in CCCaster and the official *MELTY BLOOD: TYPE LUMINA*. This is a personal impression, not a measurement.

Both sides need the same version of the engine and of the fighter data. A ready-made build from Releases and a build made from this repository can play with each other if they come from the same revision and the same version of the MBAACC data. If the two simulations ever disagree, the match stops instead of continuing with different results.

## Differences from the original

Different on purpose:

- The interface is new: menus, character select, VS screen, HUD, victory screen and side panels have their own design.
- Only training, versus and online exist. There is no arcade or story mode.
- Netplay is a rollback system of its own. It is not compatible with CCCaster or with the original netplay.
- The CPU opponent was written from scratch and does not copy the original AI.
- Added: mods, replays, spectators, player profile, several languages, haptics, sharp portraits.

Known gaps and approximations:

- Hit sparks and slashes follow the formulas of the original executable. The shield flash and the EX flash are approximations fitted to a recording.
- Only Shiki Tohno, White Len and Shiki Ryougi were compared with recordings of the original game: 369 of 410 recorded sequences match completely. Some of the rest depend on things a replayed recording cannot reproduce.
- The other fighters follow the game's data and the logic of the executable but were not compared frame by frame.
- Some rarely seen rules, such as red health, Guard Break details, Initiative Heat and a few cancels after a shield, follow the executable and were not confirmed by a recording.
- Early builds were played online between real players. The current netcode was also tested on one computer with simulated latency and packet loss, but there are no measurements against other games.

**This list is not complete.** Timings, damage, sounds or visuals may differ from the original in ways nobody has noticed yet. Do not treat this project as a reference for MBAACC. If you find a difference, please open an issue with the fighter, the moon, the input and, ideally, a recording from the original.

## Project layout

| Path | Contents |
|---|---|
| `game/scripts/fight/` | Fight rules: `fighter/` (movement, attacks, guard, damage, circuit), CPU opponent, camera, versus |
| `game/scripts/net/` | Rollback, rooms, spectators, replays |
| `game/scripts/data/` | Settings, roster, languages, mods, Act Cadenza import |
| `game/scripts/menu/`, `hud/`, `view/`, `audio/` | Screens, HUD, drawing, sound |
| `game/chars/` | Names, descriptions and portrait placement, see [game/chars/README.md](game/chars/README.md) |
| `game/lang/` | Translations. Keys are the English strings |
| `tools/` | Archive reader, exporters, setup and packing scripts |
| `mods/` | Your mods |

The simulation runs at a fixed 60 ticks per second in integer coordinates (128 units per pixel), so it is deterministic, which rollback and replays depend on.

## Tools and credits

The code, tools, tests and documentation were written by **Claude** (Anthropic) through [Claude Code](https://claude.com/claude-code), under the author's direction.

Used to build and run the project:

- [Godot 4.6.2](https://godotengine.org): engine, GDScript
- [Python](https://www.python.org), [Pillow](https://python-pillow.org), [NumPy](https://numpy.org): asset conversion
- [Real-ESRGAN ncnn-vulkan](https://github.com/xinntao/Real-ESRGAN): optional portrait upscaling

Used for research:

- [Ghidra](https://ghidra-sre.org): studying the game's logic
- [apitrace](https://github.com/apitrace/apitrace): studying how the game draws its effects
- A memory probe written for this project, for frame-by-frame recordings of the original

Thanks to the people whose work on the game's formats and mechanics made this possible:

- [Hantei-chan](https://github.com/Eiton/Hantei-chan) and its [fork by Armonte](https://github.com/Armonte/Hantei-chan): the HA6, CG and PAT parsers in `tools/` follow its logic
- [framedisplay](https://github.com/jmgao/framedisplay), [mbaacc-action-gifs](https://github.com/Huan-meng/mbaacc-action-gifs), [mbaacc-research](https://github.com/Vmarcelo49/mbaacc-research), [ExtractData](https://github.com/lioncash/ExtractData)
- CCCaster and MBAACC Extended Training Mode: memory layout of the game
- [Mizuumi Wiki](https://wiki.gbl.gg/w/Melty_Blood): mechanics and frame data

## License

The code in this repository is licensed under the [GNU General Public License v3.0](LICENSE).

MELTY BLOOD, its characters, art, music and voices belong to TYPE-MOON, FRENCH-BREAD and their other rights holders and are not covered by this license. This is an unofficial fan project.
