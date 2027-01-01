# Mods

A mod is a folder inside `mods/` with a `mod.json` file. To install one, put its folder here or drop it (or a `.zip`) onto the Mods screen in the main menu. Mods are turned on and off there too. In the build this folder sits next to `game/` and `engine/`.

```
mods/
  my_mod/
    mod.json
    chars/      sprites/   movelist/     ← fighters
    stages/                              ← stages
    music/      ui_music/                ← music
    lang/                                ← translation: en.json, ru.json, de.json…
    mod.gd                               ← your own code, if you need it
```

Inside are the same folders as in `game/`, and one simple rule applies:

- a file with **the same path** replaces the game's file: `sprites/common/se/SE012.wav` is a different hit sound;
- a **new** file is added: `chars/ivan.json` is a new fighter;
- `name.patch.json` **edits fields** of `name.json` without replacing the whole file, so several mods can change one fighter.

In a build the original sprites, voices and stages sit in `game/packs/*.pck`. This does not change anything for mods: use the usual path with `.png` or `.wav`, and your file wins over the packed one. To get the originals as ordinary files, run `Unpack sprites.bat` next to `Play.bat`: type a fighter folder (`arc`), `stages`, or press Enter for everything, and they appear in `unpacked/` under the same paths.

Folders whose names start with `_` or `.` are skipped, which is handy for drafts.

## mod.json

```json
{"id": "night_roof", "name": "Night Rooftop", "version": "1.0", "author": "Someone", "desc": "What it is."}
```

| field | meaning |
|---|---|
| `id` | latin letters, digits, `_`, `-`. An online opponent's game recognises the mod by it. If missing, the folder name is used |
| `version` | any string up to 12 characters; change it with every release |
| `name_ru`, `desc_ru`, `name_de`… | name and description in other game languages, see Translation. If missing, `name` and `desc` are shown |
| `category` | section in the Mods menu: `fighters`, `stages`, `music` (music and sound) or `other`. Missing: the game decides by contents |
| `priority` | a number, 0 by default. Higher is applied later and wins over the others |
| `needs` | list of mod `id`s this one cannot work without |
| `script` | name of the code file, usually `mod.gd` |
| `rules` | for a mod with code: `false` means the code only draws, so the opponent does not need it |
| `private` | `true`: a personal mod, left out of builds made for others |

## Translation

Write the mod in any language and add the others in one of two ways.

**A field with a language code** next to the usual one: `name_ru`, `desc_ru` in `mod.json`; `title_ru` for a stage and its music; `desc_ru` in `chars/<id>.json`. A fighter's menu name is `en`; for other languages it is a field with their code (`"ru": "…"`, `"de": "…"`).

**A `lang/<code>.json` file**: "text as written in the mod → translation". It suits mods with a lot of text, and it also translates move names from `movelist/` and strings in the mod's code (`Loc.t("text")`):

```json
{"Night Field": "Campo nocturno", "Flash Kick (Low)": "Patada relámpago"}
```

So a mod written in English gets its Spanish from `lang/es.json`. Files from different mods are combined; if two translate the same string, the one with the higher `priority` wins. A translation whose `%s` and `%d` do not match the original is skipped.

The game already ships `en`, `ru`, `es`, `pt_br` and `ja`: a mod file with one of these codes corrects or extends it.

**A new language for the whole game** is the same kind of file with a new code (`de`, `pl`, `fr`) and the language's name in `_name`. It appears in Settings → Game → Language by itself:

```json
{"_name": "Deutsch", "SETTINGS": "EINSTELLUNGEN", "Language": "Sprache"}
```

The keys are the game's English strings (a `|note` at the end of a key only tells apart strings that look the same in English). Any file from `game/lang/`, for example `es.json`, has the full list: copy it and translate the right-hand side. Anything missing is shown in English. Your opponent does not need your translation files.

## Edits: *.patch.json

A dictionary extends a dictionary, `null` removes a field. In a list the field is the item's number and `"+"` appends to the end.

```json
{"hp": 12000, "commands": {"3": {"meter": 5000}, "+": [{"...": 0}]}, "unwanted": null}
```

## Sharp portraits

Mod portraits (`sprites/<fighter>/cutin/*.png`) work at their normal size. A sharp version is the same picture enlarged up to 3 times with the same proportions, saved as `sprites/hires/<md5 of the original file>.webp`. The game picks it up when Screen > Sharp portraits is on.

Any upscaler will do. In the project folder one command does it: `python tools/upscale_art.py mods/my_mod` (needs Python with Pillow and NumPy, and Real-ESRGAN ncnn-vulkan; point to it with `--app=folder`). If the original changes, run it again, because its md5 changes too. Players of your mod do not need to install anything.

## Stage

`stages/<name>/stage.json` with the pictures next to it (`.png`, `.webp`, `.jpg`):

```json
{
  "title": "Night Rooftop", "title_es": "Azotea nocturna",
  "music": {"file": "theme.ogg", "title": "Track title", "loop_pos": 12.5},
  "layers": [
    {"file": "sky.webp", "at": [-400, -600], "scale": 0.333, "parallax": 0.05},
    {"file": "floor.webp", "at": [-620, -140], "scale": 0.333, "parallax": [0.3, 1.4]},
    {"file": "fog.webp", "at": [-512, -20], "scale": 2, "parallax": 1.25, "scroll": [0.25, 0], "fg": true}
  ]
}
```

Layers are drawn in order, the first is the farthest. The origin is the middle of the arena on the floor line, `y` points down; the screen is 640×480, the floor is 60 px above the bottom, the arena spans −528 to 528.

| layer field | meaning |
|---|---|
| `at` | top left corner |
| `scale` | stage px per picture pixel. Draw three times larger and set `0.333`: it stays sharp even in 4K |
| `parallax` | 1 moves with the fighters, 0 stands still. `[top, bottom]` gives each edge its own, so a floor in perspective moves like a real one |
| `parallax_y` | a different parallax for jumps, if needed |
| `fg` | `true` puts the layer in front of the fighters |
| `blend`, `alpha` | `"add"` / `"sub"`; opacity 0…1 |
| `scroll` | px per tick (60 per second), the picture repeats: haze, clouds |
| `pulse` | `[opacity, ticks]`, a smooth flicker |
| `smooth` | `false` turns smoothing off, for pixel art |

Parallax from depth: `distance to the fighters ÷ distance to the object`. For a floor, the edge at the horizon is 0, the fighters' line is 1, and everything between and below follows a straight line.

`music` can also be a game track number or just a file name. If missing, the first track plays. Objects in the game's own format (`objects`, `images`) work too.

## Fighter

- `chars/<id>.json`: names, moons, portrait placement; the fields are described in `game/chars/README.md`. No numeric `id` is needed;
- `sprites/<id>/`, `sprites/<id>_h/`, `sprites/<id>_f/`: moons C, H, F with `char.json` (moves and attacks), `skin.json` and sprites, `cutin/`, `se/`, laid out like any fighter in the game;
- `sprites/<id>/icon.png`: the face on the select grid; if missing, the first letter of the name;
- `movelist/<id>_<moon>.txt`: moves for the side panel (the first six are visible).

Extra fields that `char.json` understands:

- attack: `"spark": "red"` gives a crimson spark instead of a blue one;
- `"superflash": {…, "bare": true}`: the freeze and sound without the game's flash; without `cutin` there is no portrait either;
- `"break_now": {…, "bare": true}`: Circuit Break without the flash;
- `"added": [kind, ticks]`: a tint on both fighters (1 fire, 2 ice, 3 electricity, 100 black silhouettes).

## Code

`mod.gd` starts with `extends ModScript`; everything you can override is described in `game/scripts/data/mod_script.gd`.

```gdscript
extends ModScript
var n := 0

func tick(main: Main) -> void:   # after every tick of the fight
	n += 1
	if n % 600 == 0:
		main.p1.meter += 1000

func save_state(): return n      # for online rollback
func load_state(s): n = s
```

Code can do anything a program on your computer can, so such a mod never turns itself on: only by hand and with a second confirmation. Turn on mods from people you trust.

## Online

Before character select the two games compare mods by file fingerprints. The mods themselves are not sent over the network.

| what the mod contains | if the opponent does not have it |
|---|---|
| stages | you can play, the stage is removed from the list |
| new fighters, changes to combat data | you can play, those fighters are locked; the card says which mod is missing or whose version differs |
| code with rules, changes to `sprites/effect/char.json` | the room will not open: the game names the mod and the version |
| pictures, sounds, music, menus, translation, code with `"rules": false` | nothing: only you see and hear it |
