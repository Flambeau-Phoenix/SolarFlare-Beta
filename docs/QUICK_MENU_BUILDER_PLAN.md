# Quick Menu Builder expansion

The current Quick Menu is a blank panel with user-created tabs, rows, and a small widget palette. The next update will make it possible to assemble a daily-use panel from the controls already available throughout SolarFlare. The two F6 buttons and the changes below are planned for that update.

## F6 entry points

Add two separate buttons to the main **F6 → Tools** panel and the collapsed navigation rail.

- **Quick Menu** opens the player's layout in Play Mode. If the layout is empty, show one action that opens the builder.
- **Quick Menu Builder** opens the editor with the layout last selected in that session. Provide a Preview command that opens the corresponding tab in Play Mode.

Keep the current **Open** menu shortcuts. Route all entry points through shared open methods in `QuickMenuWindow`. Integrate with F6's interaction registry, Escape, and camera capture rules. Keep the existing Quick Menu window ID so window placement survives the update.

## Builder layout

- **Palette on the left.** Use a searchable list with a category dropdown and a collapsible hierarchy. Start with **All**, **F6 panel**, **Tool controls**, **Profiles & layouts**, **Live readouts**, **Layout widgets**, and **Favorites**. Under Tool controls, group entries by the panel that owns them. Search translated labels, English labels, action IDs, and tool names.
- **Menu canvas in the center.** Use the same tabs and rows as Play Mode. Add, rename, reorder, duplicate, and remove tabs and rows. Drop onto a tab to append to its last row, onto a row edge to append in that row, and between widgets to insert at that position. Highlight the destination before dropping. Offer click-to-add and move buttons so the same edits can be made with a keyboard or controller.
- **Inspector on the right.** Show the selected menu, tab, row, or widget. Offer caption and size overrides, keybind selection, style settings, and reset to inherited values. Show the action's original menu path and current availability. Duplicate or move the selected widget. Reuse the present color and spacing model.
- **Edit history.** Undo and redo layout edits, including removal and multi-step drag moves. Treat one drag, rename confirmation, or slider adjustment as one history entry. Preview uses real controls and exits back to the same editing selection.

Use one palette and one action registry. The F6 navigation tab and the player's Quick Menu tabs remain distinct concepts. At narrow widths, collapse the palette and inspector into selectable panes so the layout canvas can keep usable width.

## Palette coverage

| Group | Initial entries | Follow-on controls |
| --- | --- | --- |
| F6 Display | Resources, Geaux, BarTer, ExtraBars, Attack Combo, Status Board, Stacks, Native UI | Per-overlay visibility and lock, selected size and opacity controls, layout grid |
| F6 Automation | Auras, Combat Log | Aura system toggle, aura-set selector, open Canvas and Quick Build, recording toggle and status |
| F6 Tools | Loot Browser, Craft Helper, LFG, Lightsaber, Theme, GetRifty, Utilities, Hub Settings, both Quick Menu entries | Open a specific panel subsection, toggle supported utility options, choose a theme, select language |
| Resources | Open resource tracker and open the matching HP, mana/rage, prayer, dash, cast-bar, or target controls | Width, scale, opacity, visibility, and later readouts drawn from the existing caches |
| Bar editors | Open the Geaux, BarTer, or ExtraBars editor and select a known subpage | Choose an existing bar, switch an existing weapon layout, show or lock an overlay |
| Auras and Stacks | Open creation home, aura library, combat log browser, canvas, or stack editor | Select an existing aura set or open an existing aura by ID, enable a chosen aura, display stack or timer state |
| Profiles & layouts | Current character profile selector, save active profile, open profile manager, current HUD layout selector | Open new/duplicate profile dialogs, open layout manager, choose an existing named layout |
| Live readouts | Active profile, active layout, recording state, visible overlay state | Cached HP, target health, cooldown and stack readouts using existing demand gates |
| Layout widgets | Label, separator, spacer, header, action button, toggle, slider, keybind | Dropdown, compact icon button, read-only value, labeled group, and expandable section |

For each F6 panel, record the visible label, the existing function or setting owner, the correct action type, availability rules, and the real side effects before exposing its child controls. For actions whose target depends on a selected aura, bar, or layout, offer a configured target or clearly display the current selection. A missing target stays visible with its action disabled so players can repair imported layouts. Controls that already open a confirmation or editor should reuse that flow.

## Profile selector

Expose the same compatible profiles as the F6 profile strip. Use the stored profile ID for selection and read display names from the profile bank. Call the existing queued profile-switch path so readiness, owner-generation checks, save handling, and player transitions are respected. The selector follows switches from other panels and disables itself while identity or a profile transition is pending. Keep Quick Menu layout storage account-wide initially. Profile-specific Quick Menu layouts can later be opt-in, with the shared layout as fallback.

## Data and implementation

- Extend `QuickMenuActions.hx` with definitions for categories, translated captions, widget kind, availability, observable value, and a typed command or setter. Extract or wrap shared commands from `ConfigPanel.hx` and individual builders. Reuse dirty-state flags and module invalidation callbacks. A widget that opens a tool uses its navigation method, while a widget that edits a state uses the state owner's setter.
- Extend `QuickMenuModel.hx` only when the persisted shape changes. Preserve the existing menu style and ordered tabs, rows, columns, and widgets. New optional widget data can store action parameters, layout width, label presentation, and references to saved elements by ID. Defaults migrate existing version 1 layouts without replacing IDs or rewriting user layouts just to open them. Preserve unknown action IDs and any future-version payload until a compatible editor can read it.
- Keep layout mutation, drag resolution, and edit history separate from drawing. Extend `QuickMenuWindow.hx` with palette, canvas, and inspector views as those responsibilities grow. Use registered ImGui payload types and resolve drag IDs against the current model at delivery. Scope widget styling with matched pushes and pops. Retain the order of style inheritance from theme to menu to tab to widget.
- Store user layouts through the existing verified settings write path. Keep editor pane widths, palette search, and drag state out of the shared layout. Keep asset reads, import parsing, and game discovery in the service phase. Evaluate live readouts only while a visible widget needs them.
- Save stable action IDs, profile IDs, tab IDs, and widget IDs. Translate built-in captions through `Loc`, including the new F6 buttons. Keep user-authored labels as entered. Resolve font coverage and current game names through the existing localization paths.

## Delivery order

1. **F6 integration and palette.** Add the two buttons, shared commands for every top-level F6 destination, grouped palette browsing and search, and the profile and HUD layout selectors. Verify all existing version 1 layouts open and play.
2. **Child actions and layout editing.** Inventory each F6 panel, add typed actions alongside their source controls, and implement tab/row moves, cross-tab drops, undo/redo, keyboard alternatives, and expanded styling.
3. **Readouts and reusable layouts.** Add demand-gated indicators and an optional layout library. Add import/export once schema validation, unknown-action handling, and preview-before-replace are in place. Include a small optional example layout while retaining the blank starter.

## Acceptance checks

- From the expanded hub and collapsed rail, open the same layout with the two distinct F6 buttons. Verify Play Mode stays clean and the builder restores its current tab.
- Find each F6 entry and child action from its owning palette category. Search in English and a translated locale. Verify an action launched from the Quick Menu behaves like the source control, including settings persistence and any dependent cache or layout refresh.
- Create tabs and rows, insert and move widgets across tabs, then remove, undo, and redo. Verify style inheritance, reset, and layout bounds at narrow and wide window sizes. Test mouse drag, keyboard selection, camera transitions, modal focus, and shortcut conflicts.
- Switch profiles from the Quick Menu and the F6 strip. Test A → B → A, rename a profile, load another character, and reload settings. Check that the displayed profile, layout, control values, and saved ID agree.
- Load a version 1 fixture and a layout containing a missing action, then round-trip labels, style, keybinds, and widget IDs. Verify a future-version layout is preserved. Run the Quick Menu, profile-isolation, localization, and architecture checks before compiling. Use Farever through Steam for the UI and game-state smoke test.
