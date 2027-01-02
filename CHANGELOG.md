# Changelog

Every SolarFlare release, newest first, with its download on the
[Releases page](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases). Full patch
notes for each version are in its release description; the most recent are repeated below.

## [v8.2b2](release-notes/v8.2b2.md)

- Status Board now respects Farever's Hidden flag, removing extra tiles such as Abyssal Fury's rank-3 shield.

## [v8.2b](release-notes/v8.2b.md)

- Move, align and snap multiple widgets in **F6 → Arrange HUD**, with optional native UI outlines.
- Drag and resize unlocked transparent windows using visible handles.
- Search F6 with **Ctrl+K**, pin favorites and reopen recent tools.
- See ready and activation effects on action bars and icon auras. Fixed incorrect proc glow colors.
- Open listed loot sources for missing Craft Helper materials.

## [v8.1b](release-notes/v8.1b.md)

- Show your DPS in a small window from **F6 → Lightsaber → DPS meter**.
- Try the new party frames (not yet tested with a live group) and XP bar.
- Shrink Classic and segmented Rage bars to a thin line, use the 3 x 10 Rage bar, and place Thesd on the left or right.
- Transparent windows lose their white outline, and Solar Flare hides while the player interaction menu is open.
- Various optimizations.

## [v8.0b](release-notes/v8.0b.md)

- Explore the static World Map with zone filters, monster portraits, spawn locations and links to possible loot.
- Enable **Remember weapon cells** in Geaux to restore skills as you swap weapons. Key badges follow native bindings.
- Open the Quick Menu builder beside the F6 logo and toggle the playable menu with **F7**.

## [v7.9b](release-notes/v7.9b.md)

- Add more than 300 widgets from all 18 F6 sections to the Quick Menu, including resource, Geaux and BarTer controls.
- Use a redesigned builder with a searchable palette, row cards, clearer drag and drop and per-style resets.
- Return to the builder from Play Mode with an always-visible **Edit Mode** button.

## [v7.8b](release-notes/v7.8b.md)

- Compare immediate, prepared and merchant-assisted crafting totals.
- Use a default Warrior Rage cap of 30 and retain native controls in dungeon turrets.

## v7.7b

- Switch between Farever's ten locales and load official game names from the installed game. French and Spanish have expanded Aura Builder coverage.
- Build a tabbed Quick Menu with rows, drag-and-drop controls, and a style inspector.
- Right-click supported F6 controls to add them directly to the Quick Menu.

## v7.6b

- Chaincast reads live cooldowns with Geaux disabled and uses the current Obral weapon skills.
- The Resource Tracker preview shows the selected Chaincast graphic.
- New installations start with features off. Saved profiles and layouts retain their choices.

## v7.1b: PTR refresh and damage logging (2026-11-22)

SolarFlare v7.1b updates the mod for the new PTR assets and restores damage tracking in Combat Log and Lightsaber.

- Refreshed game metadata, CastleDB catalogs and skill, unit, consumable and loot atlases for the PTR build.
- Restored damage capture through the live client damage receive event. Combat Log remains the shared source for Lightsaber totals.
- Preserved exact source/target IDs and known damage values; unavailable result fields remain unknown instead of becoming fabricated zeros.
- Includes profile and layout renaming, previously delivered as a silent update.

Use the latest HLX loader compatible with the current PTR. Install this ZIP over the Farever directory; existing personal settings are not included in the archive.

Known limits: the observed damage packet does not carry the skill name, so hit rows can have a blank Skill cell. The old attack-combo setter hook is absent in this PTR build; this release does not repair that separate tracker issue. No threat meter is introduced.

Validation: release and telemetry builds, eight-hook architecture guard, damage JSON boundary regression and profile UI source checks passed. Damage appeared in live Combat Log/Lightsaber testing. Engine Atlas availability analysis passed its 96-test suite.

## v6.3b: Misc QoL (2026-10-20)

#### Custom images
- Large or unusual PNGs (over 4 MB or 1024 px, interlaced, 16-bit) are now optimized automatically in the background.
- Your original files are never touched, and designs that already use those images start showing.
- The image library shows "Optimizing this image..." or the real failure reason instead of "Loading..." forever.
- Sharing auras that use large images now works.

#### Freeform canvas
- New canvases start at 256×256, and the size limit is raised to 1024×1024 with 384 and 512 presets.
- The stage fills more of the editor window: a larger default window, narrower side panels, and the view fits to the canvas when you open it.
- Added images keep their real proportions and are centered at a sensible size.

#### Auras
- New "Skill equipped (on my action bars)" condition. It covers your active weapon's skills, class skills, and the signature slot (arsenal weapons).
- It holds its last state during weapon swaps so it doesn't flicker.
- It's also available from the Aura Builder's quick-start list and wizard.

#### Status Board
- New "Show" option: All statuses, Buffs only, or Debuffs only.
- New "Separate window" option puts debuffs in their own window with its own position, columns and lock.
- The debuff window has its own icon size, right under the checkbox.
- The main window is titled "Buffs" when split, to match "Debuffs".

#### Cast bars
- Cast bars now show the game's actual spell name instead of a shortened version of the skill id.

## All releases

| Version | Date | Highlights |
| --- | --- | --- |
| [v6.3b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v6.3b) | 2026-10-20 | Misc QoL |
| [v6.2b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v6.2b) | 2026-10-20 | ResourceTracker: More custom image options and preset styles |
| [v6.1b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v6.1b) | 2026-10-20 | Stutter Fix |
| [v6.0b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v6.0b) | 2026-10-20 | Custom ResourceTrackers |
| [v5.5b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v5.5b) | 2026-10-19 | SFCursor.hdll update + Free Canvas Polish |
| [v5.4b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v5.4b) | 2026-10-19 | Freeform Canvas Editor |
| [v5.3b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v5.3b) | 2026-10-19 | Aura Exporting |
| [v5.2b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v5.2b) | 2026-10-18 | Custom Freeform Canvas |
| [v5.1b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v5.1b) | 2026-10-17 | Aura Builder Improvements |
| [v5.0b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v5.0b) | 2026-10-17 | Auto Hide, Loot Browser |
| [v4.3b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v4.3b) | 2026-10-16 | UI Layouts |
| [v4.2b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v4.2b) | 2026-10-14 | BarTer Glow |
| [v4.1b3](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v4.1b3) | 2026-10-13 | Hotfix Release |
| [v4.1b2](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v4.1b2) | 2026-10-13 | Hotfix |
| [v4.1b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v4.1b) | 2026-10-12 | Quick Cast |
| [v4.0b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v4.0b) | 2026-10-10 | Hidden Native UI |
| [v3.3b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v3.3b) | 2026-10-06 | Cooldown Resolution Correction |
| [v3.2b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v3.2b) | 2026-10-05 | New ExtraBars Builder |
| [v3.1b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v3.1b) | 2026-10-04 | Combat Log Browser |
| [v3.0b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v3.0b) | 2026-10-03 | ExtraBars |
| [v2.5b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v2.5b) | 2026-10-01 | Aura Improvements |
| [v2.4b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v2.4b) | 2026-10-01 | SFcursor.hdll |
| [v2.3b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v2.3b) | 2026-09-26 | UI Improvements |
| [v2.2b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v2.2b) | 2026-09-25 | Code Cleanup |
| [v2.1b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v2.1b) | 2026-09-21 | QoL & Polish |
| [v2b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v2b) | 2026-09-20 | Call to Glory |
| [v1.4b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v1.4b) | 2026-09-17 | Call to Glory |
| [v1.3b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v1.3b) | 2026-09-12 | PTR (Call to Glory) |
| [v1.21b-PTR](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v1.21b-PTR) | 2026-09-11 | PTR - Better Hooks [PTR] |
| [v1.21b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v1.21b) | 2026-09-11 | Better Hooks [Live] |
| [v1.2b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v1.2b) | 2026-09-10 | Solar Flare v1.2b |
| [v1.1b](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/v1.1b) | 2026-09-08 | Solar Flare v1.1b |
| [solar_flare_mod](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/solar_flare_mod) | 2026-09-08 | Beta v1 |
