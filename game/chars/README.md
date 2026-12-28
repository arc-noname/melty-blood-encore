# Fighter files

One file per fighter: `<fighter>.json`. The menus, character select, VS screen, HUD and side panels take names, the description, moons and
portrait placement from here. [roster.gd](../scripts/data/roster.gd) reads them; there are no fighter lists in the scripts. Combat data and
pictures live separately in `sprites/<fighter>/` (moons: `<fighter>_h`, `<fighter>_f`), move lists in `movelist/<fighter>_<0|1|2>.txt`.

| Field | Meaning |
| --- | --- |
| `id` | Number in MBAACC: order in the select grid and the icon. Without it the fighter goes to the end of the grid |
| `jp`, `en` | Japanese name and full English name |
| `ru`, `es`, `de`… | Menu name in another game language. Without it `lang/<code>.json` is used, then `en` |
| `hud`, `banner` | Name in the fight and on the side panel if it differs from `en` |
| `short`, `result` | Short name on the VS screen (default: first word of `en`) and in the match results (default: `short`) |
| `desc`, `stars` | Description and difficulty, 0 to 5 |
| `moons` | Available moons: `"C"`, `"H"`, `"F"` |
| `pair` | Teams only: `parts` are the folders of the leader and the partner, `swap` tells whether 22D switches them |

`art` is portrait placement. Points are the middle between the eyes.

| Field | Meaning |
| --- | --- |
| `hud` | Portrait in the fight from `cutin/00.png`: `face` (fractions of the picture), `size` is the width on screen, `flip` turns it to the opponent, `right` crops on the right (fraction) |
| `select` | Figure on character select: `image` is a file from `cutin/` (usually `00`), `flip`, `shift` moves it towards the centre |
| `banner` | Side panel: `frame` `[x, y, width]` on `sprites/side/csel/<fighter>.png`; without it `face` on `cutin/00.png` is used |
| `vs` | VS screen, in pixels: `cut` on `vs_cut.png`, `flash` on `vs_fl.png`, `cutin` on `00.png`, `duo` both faces of a team on `vs_cut.png`, `eyes` for a team: the leader's eyes on `vs_fl.png` |

An error in a file is written to the log with its line number, and that fighter is skipped.
