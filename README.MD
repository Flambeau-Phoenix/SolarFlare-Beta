<h1 align="center">SolarFlare</h1>

<p align="center">
  <a href="https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/Flambeau-Phoenix/SolarFlare-Beta?label=release"></a>
  <a href="https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases"><img alt="Downloads" src="https://img.shields.io/github/downloads/Flambeau-Phoenix/SolarFlare-Beta/total?label=downloads"></a>
  <img alt="Requires HLX" src="https://img.shields.io/badge/requires-HLX%20framework-blue.svg">
</p>

<p align="center">
  <strong>A customizable HUD for Farever</strong><br>
  Put cooldowns beside your character, track the buffs you’re missing, and let the HUD fade while you explore.
</p>

<p align="center">
  <a href="https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/latest"><strong>Download SolarFlare (latest release)</strong></a> ·
  <a href="https://www.nexusmods.com/farever/mods/12?tab=files">Nexus Mods</a> ·
  <a href="https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/latest">Release notes</a> ·
  <a href="https://github.com/Flambeau-Phoenix/SolarFlare-Beta/issues">Report a bug</a>
</p>

<p align="center">
  <a href="#install-or-update">Install or update</a> ·
  <a href="#quick-controls">Controls</a> ·
  <a href="#canvas-editor">Build a buff tracker</a> ·
  <a href="#hud-modules">HUD modules</a> ·
  <a href="#gallery">Gallery</a> ·
  <a href="#for-developers">Developers</a>
</p>

<p align="center">
  <img src="BetterGif.gif" width="640" alt="Farever gameplay with a single SolarFlare canvas showing missing Whetstone, demon buff and food reminders."><br>
  <em>One aura, three reminders. Each clears as you regain its buff.</em>
</p>

## Recent additions

- **Aura variables** let each layer track its own buff, skill, resource or timer. Show a stack count on one layer and reveal an image when the count reaches a threshold.
- **Shared group effects** keep an icon, label and decorations together. Change their visibility, opacity, fades or pulses from the Inspector.
- **Asset preloading** starts loading the current profile’s icons, images and custom sound cues at startup, including assets for hidden layers. This helps prevent gray squares the first time an aura appears.
- **Clearer condition names** replace unresolved labels such as `::ref_name::` in the status picker.

[All releases](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases) · [Changelog](CHANGELOG.md)

## Install or update

> [!IMPORTANT]
> **Updating?** Close Farever and back up `hlx/mods/solarflare/` and any custom assets stored elsewhere. Keep your profiles, layouts and images. Use the full release ZIP so the mod and its native plugins stay in sync.

1. Install the [HLX framework](https://github.com/hlx-framework/hlx-core/releases) in your Farever folder if you haven’t already.
2. Download the ZIP from the [**latest SolarFlare release**](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/latest) or the full package from [Nexus Mods](https://www.nexusmods.com/farever/mods/12?tab=files). On GitHub, choose the named `SolarFlare_<version>.zip` asset. The automatic **Source code** archives are for developers.
3. Extract the ZIP into the **Farever game folder**. Merge the two `hlx` folders and replace the supplied files.
4. Launch Farever through **Steam** and press **F6** to open SolarFlare. Starting `Farever.exe` directly can leave server connections unavailable.

<details>
<summary><strong>Check your installation</strong> · Folder layout and rotation troubleshooting</summary>

```text
Farever/
└── hlx/
    ├── mods/solarflare/
    │   ├── solarflare.hl
    │   └── assets/
    └── plugins/
        ├── sfcanvas/sfcanvas.hdll
        ├── sfcursor/sfcursor.hdll
        └── sfimgui/
            ├── sfimgui.hdll
            └── fonts/NotoSans-Regular.ttf
```

If **Rotation** is missing, select a custom PNG in the Canvas Editor. Check that `sfcanvas.hdll` and `sfimgui.hdll` came from the same release, then restart Farever. Leave any shared `imgui64.hdll` used by other mods in place.

</details>

> [!WARNING]
> **Removing SolarFlare or switching mods? Keep shared plugins.**
>
> To remove SolarFlare, close Farever and move **only** `hlx/mods/solarflare/` to a backup outside the game. Keep the backup so you can restore your settings. On Windows, `SolarFlare` and `solarflare` normally refer to the same folder.
>
> Leave `sfimgui` **including its fonts**, `sfcursor` and `sfcanvas` in `hlx/plugins/` if another mod uses them or you’re unsure. Standalone **Craft Helper** uses `sfimgui` and `sfcursor`. **Controller Remap** uses `sfimgui` and its font.

## Quick controls

| I want to… | How |
| --- | --- |
| Open or close the hub | Press **F6**. Use **Collapse** to keep the module list handy while editing. |
| Move or resize a widget | Unlock it, drag its sun icon to move it or its bottom-right corner to resize it, then lock it again. |
| Clear the screen temporarily | Use **Hide All**. Your layout stays saved and **F6** still opens the hub. |
| Hide the HUD while exploring | Open **F6 → Native UI → Out of combat**. Choose individual widgets, **All native widgets** or **All gameplay overlays**. **Keep visible at 15%** dims them until combat resumes. |

## Arrange HUD and search

Open **F6 → Arrange HUD** to move widgets without changing their lock settings. **Ctrl+click** selects multiple widgets, **Alt** temporarily bypasses snapping, and **Native UI** shows game panel outlines. **Apply** keeps the changes; **Cancel** discards them.

Press **Ctrl+K** while F6 is open to search tools and settings. Star results to pin them and drag pins to reorder. In the expanded hub, click for settings or double-click to launch an available builder.

## Language and Quick Menu

Change the interface language under **F6 → File → Hub Settings → Language**. SolarFlare includes all ten Farever locale choices and reads official names from the installed game. Spanish and French have expanded Aura Builder coverage. The other added UI dictionaries cover core controls and fall back to English elsewhere.

Use **Edit Quick Menu** beside the F6 logo to create a tabbed panel. Add tabs and rows, drag controls from the palette, and style the menu, tabs, or individual widgets. Press **F7** to toggle the playable menu. **Edit Mode** returns to the builder. Layouts are saved with SolarFlare settings.

Right-click a supported launcher or toggle in F6 and choose **Add to Quick Menu** to add it to your layout and open the builder.

The [Quick Menu Builder plan](docs/QUICK_MENU_BUILDER_PLAN.md) tracks the dedicated F6 buttons and the expanded widget palette.

## Canvas Editor

### Build the three buff reminders shown above

**WHEN decides when the whole aura appears. Variables let each part of the canvas respond independently.** A variable names a live value, like a buff’s stack count. You can display the value as text or use a rule to show a group of layers. In this example, the sword and its label disappear when you use a Whetstone, even if the food reminder is still on screen.

1. **Create one canvas.** Go to **F6 → Auras**, enable the aura system, choose **Open builder** and select **Freeform Canvas**.
2. **Set WHEN to ANY.** Use the three rows in the table below. If either of two demon buffs counts, put both absence checks inside one **ALL** subgroup.
3. **Create the variables.** Open **Canvas Editor → Variables → + Add Variable**. Choose **Reuse a condition from WHEN** to copy a check, including its comparison. Use **+ Add another condition** to create the rest in one save.
4. **Group each reminder.** Select its icon, text and decorative lines, then press **Ctrl+G**. Repeat for the other reminders.
5. **Connect each group.** Select the group header in **Layers**. Leave **Share group effects** on. Set **Group visibility → When conditions match**, then choose **+ Add variable to group** and select the matching variable from the table. For the demon reminder, add both variables and select **ALL**.
6. **Check it in Live conditions.** Regain a buff and its whole reminder clears. Once all three buffs are covered, the canvas disappears. Use **Edit all layers** to see everything while arranging it.

| Reminder | When to show it | Example variables |
| --- | --- | --- |
| Whetstone | **Item effect active** is false for Whetstone | `missing_whetstone` |
| Food | **Item effect active** is false for your chosen food | `missing_food` |
| Demon buff from Chaotic Gifts | Both **Prismatic Fortune** and **Beastcaller** are absent. | `missing_fortune` and `missing_beastcaller` |

> [!TIP]
> If **+ Add variable to group** is missing, create a variable in **Manage Variables** first. A copied absence check already passes when the buff is missing. **Invert** would reverse it.

### Show a value or test a threshold

Set a **Buff/debuff stacks** variable named `charges` to **Active when → At least → 3**. Use **Insert variable** on a text layer, or bind the variable to an image and choose **Show when active**.

| Stacks | `{charges}` | `{charges.active}` | Image |
| ---: | ---: | ---: | --- |
| 2 | 2 | 0 | Hidden |
| 3 | 3 | 1 | Visible |
| 5 | 5 | 1 | Visible |

Use **Exactly** for a single count or **More than** to exclude the threshold itself. An unavailable reading stays unknown even with **Invert** enabled. Variable definitions and bindings travel with exported auras. Choose **Export with images** to include custom artwork.

<details>
<summary><strong>Canvas tools and built-in text tokens</strong></summary>

![SolarFlare Freeform Canvas Editor with layers, design area and Inspector](canvaseditor.png)

- Add a custom PNG from the image library. Hover over a red entry to see why the file was flagged.
- Drag the handle above an image or enter an angle in **Rotation**. Each look stores its own angle. Outlines and pulses follow the image.
- Use `{name}` for the aura label, `{time}` for its timer, `{stacks}` for the tracked effect and `{counter}` for activations. `{distance}` shows target distance when available.
- Assign separate duration or progress variables to rings and bars to track multiple effects on the same canvas.

</details>

## HUD modules

| Module | What you can do |
| --- | --- |
| **ResourceTracker** | Build health, shield and resource bars with custom thresholds and pip shapes. Open **F6 → Resources → Open builder**. |
| **Auras** | Create alerts for cooldowns, buffs, debuffs, enemy casts and encounters. Start with **Quick Build** or design a canvas from scratch. |
| **Geaux Skill Grid** | Arrange cooldowns, charges and proc indicators in **F6 → Geaux → Open builder**. Enable **Remember weapon cells** to restore each weapon's skills after assigning them once. This option defaults to off. Key badges follow native bindings. |
| **BarTer** | Build weapon-specific bars with native skill bindings, consumable shortcuts and display-only statuses. Open **F6 → BarTer → Open BarTer editor**. |
| **ExtraBars** | Assign per-cell consumable keys and choose hold or toggle activation. Drag items into place from the catalog. |
| **Spark Cube** | Check charge state, surge time and burst damage. |
| **Status Board** | Arrange a movable status strip, hide individual effects and show seconds or stacks. |
| **Lightsaber** | Review local DPS breakdowns with pet and minion damage credited to the summoning hero. Turn on **DPS meter** in its settings for a small window with only your DPS. |
| **GetRifty** | Follow the in-game rift clock and timer. |
| **World Map** | Open **F6 → Tools → World Map**. Click a zone or search for a monster, drag to pan, and scroll to zoom. Gold markers show static spawn locations. Select an item to inspect possible loot. |
| **Loot Browser** | Search by boss, item or class. Compare regular and heroic drops under **F6 → Open → Loot Browser**. |
| **Craft Helper** | Compare immediate, prepared and merchant-assisted totals, pin a goal and find material sources under **F6 → Open → Craft Helper**. |
| **Notebook** | Keep searchable notes in game with duplicate pages and automatic saving. |
| **Profiles and themes** | Save, duplicate and switch HUD layouts across characters. Pick a color scheme or create your own. |

<details>
<summary><strong>ResourceTracker displays</strong></summary>

| Tracker | What it displays |
|---|---|
| **Health** | Current and max health, temporary shields and dynamic alert thresholds. |
| **Rage** | Current rage levels with an optional maximum-resource pulse. |
| **Mana / Spark** | Automatically tracks Mana or Spark according to your active hero class. |
| **Prayers** | Readiness monitors for Smite, Life and Shield prayers. |
| **Combo Points** | Rogue combo point tracking (0 to 6) with customized pip shapes. |
| **Attack Combo** | Real-time weapon attack-chain tracking with final-hit feedback. |
| **Chaincast** | Chaincast stack accumulation, readiness triggers and remaining window timers. |
| **Conduits** | Sparkmaster conduit slot monitors and Power stacks (0 to 20). |
| **Current Target** | Target portrait, nameplate, health, distance and boss/elite difficulty badges. |

You can adjust bar orientation, borders, transparency and pip shapes. Preview empty, partial, full and alert states as you adjust the tracker.

</details>

## Gallery

### Exploring with the native HUD hidden

![Farever with native HUD elements hidden using SolarFlare](HiddenUI.png)

### Mage layout

![SolarFlare HUD layout for a mage](SolarFlareMage.png)

<details>
<summary><strong>Watch SolarFlare in action</strong> · Gameplay GIF</summary>

![SolarFlare HUD during gameplay](solar.gif)

</details>

## For developers

The main Haxe source lives in `src/solarflare/`. The root `compile.hxml` targets HashLink 1.17.0 and uses `farever-gamelib`, `hlx-runtime`, `hl-imgui`, `format`, `hscript` and `json2object`. Run these commands from the repository root.

```powershell
# Check the target without replacing the module
haxe compile.hxml --no-output

# Build solarflare.hl
haxe compile.hxml
```

The build writes bytecode to the repository root. The packaged mod, assets and native plugins live under `SolarFlare_Mod_Install/hlx/`. Follow [RELEASING.md](RELEASING.md) for the validated packaging command and the manual GitHub/Nexus release workflow.

### Runtime data paths

| Kind | Path |
|---|---|
| Settings | `hlx/mods/SolarFlare/solarflare.json` |
| ImGui state | `hlx/mods/SolarFlare/imgui.ini` |
| In-game notebook | `hlx/mods/SolarFlare/notebook.json` |
| Auras | `hlx/mods/SolarFlare/auras/` |
| Aura exports | `hlx/mods/solarflare/aura_shares/` |
| Default custom images | `hlx/mods/solarflare/custom_images/` |
| CastleDB assets | `hlx/mods/solarflare/assets/cdb/` |
| Icons and atlases | `hlx/mods/solarflare/assets/icons/` |
| Lightsaber DPS logs | `hlx/mods/SolarFlare/logs/saber/` |

## Feedback and support

SolarFlare is in active beta. Please report anything unexpected.

- [**Report a bug or request a feature**](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/issues/new/choose).
  Please include your Farever version, SolarFlare version, class and weapon, and steps to
  reproduce.
- For security concerns or a suspicious copy of the mod, see [SECURITY.md](SECURITY.md).
- To contribute, see [CONTRIBUTING.md](CONTRIBUTING.md).

## Rights and credits

SolarFlare is an **unofficial** fan-made mod and is not affiliated with or endorsed by the
developers or publisher of Farever. All game names, assets and trademarks belong to their
owners.

Copyright © 2026 Flambeau-Phoenix. All rights reserved unless stated otherwise. SolarFlare
is free to download and use through the official sources above. Please do not re-upload it
or redistribute modified copies without permission. Bundled third-party components keep
their own licenses. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

Built on the [HLX Modding Framework](https://hlx-framework.github.io/) by
[laymain](https://github.com/laymain).
