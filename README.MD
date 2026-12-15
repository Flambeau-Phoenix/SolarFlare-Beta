<h1 align="center">SolarFlare</h1>

<p align="center">
  <strong>Custom UI, Auras and Action Bars for Farever.</strong><br>
  The complete customizable HUD, aura alert and combat tracking suite.
</p>

<p align="center">
  <a href="https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/Flambeau-Phoenix/SolarFlare-Beta?label=release"></a>
  <a href="https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases"><img alt="Downloads" src="https://img.shields.io/github/downloads/Flambeau-Phoenix/SolarFlare-Beta/total?label=downloads"></a>
  <img alt="Game: Farever" src="https://img.shields.io/badge/game-Farever-orange.svg">
  <img alt="Requires HLX" src="https://img.shields.io/badge/requires-HLX%20framework-blue.svg">
  <img alt="Status: beta" src="https://img.shields.io/badge/status-beta-yellow.svg">
</p>

<p align="center">
  <a href="https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/latest"><b>Download</b></a> ·
  <a href="https://www.nexusmods.com/farever/mods/12?tab=files">Nexus Mods</a> ·
  <a href="CHANGELOG.md">Changelog</a> ·
  <a href="https://github.com/Flambeau-Phoenix/SolarFlare-Beta/issues">Report a bug</a>
</p>

**SolarFlare** lets you build a HUD for **Farever** around the information you want in a fight. Put cooldowns beside your character, make an image pulse when a buff is ready, or let the HUD fade while you explore.

[Install or update](#install-or-update) · [Canvas Editor](#canvas-editor) · [HUD modules](#hud-modules) · [For developers](#for-developers)

![Freeform Canvas Editor](canvaseditor.png)

## What's new in v7.4b

- **Disappearing HUD** — Open **F6 → Native UI → Out of combat**. Select individual Farever widgets or **All native widgets**. Control SolarFlare separately with **All gameplay overlays**. Select **Keep visible at 15%** to dim the selected elements instead of hiding them. Combat brings them back.
- **Loot Browser** — Open **F6 → Open → Loot Browser**. Search by boss, item or class, filter by gear slot and compare regular and heroic drops. Select an item to see its expected stats and where it drops.
- **CraftHelper** — Open **F6 → Open → Craft Helper**. Pin a recipe to see how many you can make, what to craft first and where to gather missing materials. Check Guild Merchant costs and track recipes you still need to learn.
- **Freeform Canvas** — Rotate custom PNGs with **sfcanvas**, copy text variables and check why the image library flagged a file.

[Full v7.4b release notes](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v7.4b)

## Install or update

> [!IMPORTANT]
> **Updating to v7.4b?** Close Farever and back up your entire `hlx/mods/solarflare/` folder and any custom assets stored elsewhere. Install the **full ZIP**. Replacing only `solarflare.hl` leaves out the new rotation plugin. Keep your profiles, images and layouts in place.

1. Install [HLX](https://github.com/hlx-framework/hlx-core/releases) in the Farever game folder if needed. HLX is a separate download.
2. Get **SolarFlare_v7.4b.zip** from [GitHub Releases](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v7.4b) or the full package from [Nexus Mods](https://www.nexusmods.com/farever/mods/12?tab=files). Use official downloads because the plugins run native code.
3. Extract into the **Farever game folder**. Merge the archive's `hlx` folder with the existing one and replace the supplied mod files.
4. Start Farever and press **F6**.

Check these paths if the mod fails to load.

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
            └── fonts/
```

**Missing rotation controls?** Select a custom PNG. Check that `sfcanvas.hdll` and `sfimgui.hdll` came from the same release, then restart Farever. Leave any shared `imgui64.hdll` used by other mods in place.

**Removing SolarFlare** — Close Farever and move only `hlx/mods/solarflare/` to a backup outside the game. On Windows, `SolarFlare` and `solarflare` normally refer to the same folder. Keep the backup to preserve your settings. Leave `sfimgui` (including its fonts), `sfcursor`, and `sfcanvas` in `hlx/plugins/` if another installed mod uses them or you're unsure. Standalone Craft Helper uses `sfimgui` and `sfcursor`; Controller Remap uses `sfimgui` and its font.

## Quick controls

- Press **F6** to toggle the hub. **Collapse** keeps the module list handy while you edit.
- Unlock a widget. Drag its sun icon to move it and the bottom-right corner to resize it. Lock it again when you're done.
- Use **Hide All** to toggle SolarFlare overlays without losing your layout. **F6** still opens the hub.

![Custom layout with native HUD elements hidden](HiddenUI.png)

## Canvas Editor

Open **F6 → Auras**, enable the aura system and choose **Open builder**. Pick a trigger, then open the Freeform Canvas Editor to design the alert.

1. Add a custom PNG from the image library. Hover over a red entry to see why the file is incompatible.
2. Select the image and drag the handle above it or enter an angle in **Rotation**. Each look stores its own angle. Outlines and pulse effects follow the image.
3. Add a text layer. Under **File → Canvas Variables**, click a variable to copy it. Try `{name} · {distance}` for a target or `{time}` and `{stacks}` for a timed buff. Use `{counter}` for a tracked count.

## HUD modules

### 1. ResourceTracker
Build your ideal layout with independently movable, stylable resource and combat displays:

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

* **Customization:** bar orientations (horizontal/vertical), borders, transparency and pip
  shapes. Test empty, partial, full and alert states in real time with the built-in
  previewers.
* **Getting started:** press **F6** → **Resources** → **Open builder**.

### 2. Auras
Choose when an alert appears and what it shows.

* **Trigger sources:** health/shield/resource thresholds, skill cooldown readiness,
  resource affordability, status effects (buffs/debuffs on you or targets), prayers, combo
  stacks, rift states and enemy casts.
* **Counters:** persistent boss, enemy and skill use counters that survive logout.
* **Visual FX:** procedural glow rings, custom icon styling, active timers
  (countdowns/countups) and sound/visual pulses.
* **Quick Start catalog:** a searchable CastleDB database covering skills, statuses and
  bosses with pre-configured ability triggers. Creation Home groups starting points into
  Utilities, Skills, Consumables and Blank cards.
* **Getting started:** press **F6** → **Auras** → Enable aura system → **Open builder**.

### 3. Geaux Skill Grid
A personal skill-monitoring grid that keeps critical abilities in your field of view:

* **Layouts:** configurable rows, columns, padding and slot spacing presets.
* **Visual states:** radial cooldown sweeps, text countdowns, charge count digits,
  ready-flashes, proc glimmer and dimmed unavailable states.
* **Ready glow:** border sparks and core pulses that highlight when priority abilities come
  off cooldown.
* **Getting started:** press **F6** → **Geaux** → Show → **Open builder**. Assign abilities
  via the searchable skill catalog. *(Geaux displays skills. Use your usual bindings to cast them.)*

### 4. BarTer
Your own bars of native skills, consumables and statuses:

* **Native skills** show the key you bound in Options → Hotkeys; activation stays on the
  native binding.
* **Weapon-aware:** layouts are remembered per weapon loadout, and cells for skills the
  worn weapon lacks stay empty.
* **Consumables** use the in-game consumable binding. Filter the catalog to items in your
  inventory.
* **Statuses** can be placed as display-only cells.
* **Getting started:** press **F6** → **BarTer** → **Open BarTer editor**.

### 5. ExtraBars, Spark Cube and Status Board
* **ExtraBars:** consumable bars with per-cell keybinds, hold/toggle activation and a
  drag-and-drop item catalog.
* **Spark Cube:** charged/empty state, surge countdown and burst damage readout.
* **Status Board:** a movable status strip with hide-this-status, icon size, columns and
  optional seconds/stacks.

### 6. Combat tracking and utilities
* **Lightsaber DPS meter:** a local combat log parser with real-time damage-per-second
  tracking, breakdown tables and minion damage attribution.
* **Pet and minion attribution:** damage from summons (for example *Eternal Flower Heart*
  bees, *Pocket Hive* and *Silhouette of Almar* imps) is credited to the parent hero.
* **GetRifty:** an integrated in-game rift clock and timer, configured from its hub page.
* **Notebook:** an in-game scratchpad with full search, page duplication and automatic
  persistence.
* **Profiles and themes:** save, duplicate and switch whole-HUD profiles across characters. Then
  choose curated color schemes or define your own.

![SolarFlareMage](SolarFlareMage.png)

![SolarFlare in action](solar.gif)

## For developers

The main Haxe source lives in `src/solarflare/`. The root `compile.hxml` targets HashLink 1.17.0 and uses `farever-gamelib`, `hlx-runtime`, `hl-imgui`, `format`, `hscript` and `json2object`. Run these commands from the repository root.

```powershell
# Check the target without replacing the module
haxe compile.hxml --no-output

# Build solarflare.hl
haxe compile.hxml
```

The build writes bytecode to the repository root. The packaged mod, assets and native plugins live under `SolarFlare_Mod_Install/hlx/`.

### Runtime data paths

| Kind | Path |
|---|---|
| Settings | `hlx/mods/SolarFlare/solarflare.json` |
| ImGui state | `hlx/mods/SolarFlare/imgui.ini` |
| In-game notebook | `hlx/mods/SolarFlare/notebook.json` |
| Auras | `hlx/mods/SolarFlare/auras/` |
| CastleDB assets | `hlx/mods/solarflare/assets/cdb/` |
| Icons and atlases | `hlx/mods/solarflare/assets/icons/` |
| Lightsaber DPS logs | `hlx/mods/SolarFlare/logs/saber/` |

## Feedback and support

SolarFlare is in active beta. While the core HUD, Auras and Geaux systems are thoroughly
tested, please report anything unexpected.

- **Bugs and requests:** [open an issue](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/issues/new/choose).
  Please include your Farever version, SolarFlare version, class and weapon, and steps to
  reproduce.
- **Security concerns or a suspicious copy of the mod:** see [SECURITY.md](SECURITY.md).
- **Contributing:** see [CONTRIBUTING.md](CONTRIBUTING.md).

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
