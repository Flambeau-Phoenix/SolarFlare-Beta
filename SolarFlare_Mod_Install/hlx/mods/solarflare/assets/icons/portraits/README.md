# Target-frame unit portraits

Isolated pack for the Current Target HUD. GameIcons resolves `{kind}.png` (or atlas frame with the same key) after observe-phase preload — same path as skill icons.

## Layout

| Path | Contents |
|------|----------|
| `*.png` | One file per unit kind id (`ImpDemon_Red.png`, `Summon_Imp.png`, …) |
| `_by_stem/` | Unique art by portrait sheet stem (for atlas packing / dedupe) |
| `MANIFEST.json` | Counts from the last extract |

## Atlas

Pack these into `icons/atlas.png` + `atlas.json` using the **kind** filenames as frame keys (not the stem names), so `GameIcons.get(snap.kind)` hits the atlas.

## Regen

```powershell
python tools\extract_unit_portraits.py
```

Reads `G:\SteamLibrary\steamapps\common\Farever\res.pak` + EventHorizon `data.cdb` unit sheet.
