# Quick Menu Builder expansion

The current Quick Menu is a blank panel with user-created tabs, rows, and a small widget palette. Supported F6 commands and selected toggles also offer **Add to Quick Menu** on right-click. That appends a widget to the selected row or starts a layout, then opens the builder. The next update will expand that workflow across SolarFlare and add the two dedicated F6 buttons.

## F6 entry points

Add two separate buttons to the main **F6 → Tools** panel and the collapsed navigation rail.

- **Quick Menu** opens the player's layout in Play Mode. If the layout is empty, show one action that opens the builder.
- **Quick Menu Builder** opens the editor with the layout last selected in that session. Provide a Preview command that opens the corresponding tab in Play Mode.

Keep the current **Open** menu shortcuts. Route all entry points through shared open methods in `QuickMenuWindow`. Integrate with F6's interaction registry, Escape, and camera capture rules. Keep the existing Quick Menu window ID so window placement survives the update.

## Builder layout

- **Palette on the left.** Start with **Standard**, a curated list of F6 launchers, profile and layout selectors, common toggles, and layout widgets. **All Controls** opens the searchable panel hierarchy. Use a category dropdown for F6 navigation, tool controls, profiles and layouts, live readouts, layout widgets, and favorites. Under a tool, group deeper controls by their source section. Search translated labels, English labels, action IDs, and tool names.
- **Menu canvas in the center.** Use the same tabs and rows as Play Mode. Add, rename, reorder, duplicate, and remove tabs and rows. Drop onto a tab to append to its last row, onto a row edge to append in that row, and between widgets to insert at that position. Highlight the destination before dropping. Offer click-to-add and move buttons so the same edits can be made with a keyboard or controller.
- **Inspector on the right.** Show the selected menu, tab, row, or widget. Offer caption and size overrides, keybind selection, style settings, and reset to inherited values. Show the action's original menu path and current availability. Duplicate or move the selected widget. Reuse the present color and spacing model.
- **Edit history.** Undo and redo layout edits, including removal and multi-step drag moves. Treat one drag, rename confirmation, or slider adjustment as one history entry. Preview uses real controls and exits back to the same editing selection.

Use one palette and one action registry. The F6 navigation tab and the player's Quick Menu tabs remain distinct concepts. At narrow widths, collapse the palette and inspector into selectable panes so the layout canvas can keep usable width.

## Add a control where it already lives

- **Add from the source panel.** Use **Add to Quick Menu** in an existing context menu as the standard action for individual controls. Give registered controls a small trailing `+` in an explicit **Add Controls** mode so the same action is discoverable and works without a right-click. Reserve the marker space in that mode so rows stay steady. Give the marker a tooltip and a focusable label. Route the context action and marker through one destination picker with **Builder inbox** or a tab and row. The inbox appears at the top of the palette so users can place bookmarked controls later. A direct addition selects the widget in the builder.
- **Add a set of controls.** Give eligible section headers an **Add controls from this section** action. Open a checklist of the section's registered controls, preselect the recommended set, and let the player choose a destination or a new tab. Insert the chosen controls in source order as one undoable edit. Each widget keeps its own live action binding, caption, and style. Useful first bundles include Aura shortcuts, health bar setup, and profiles with layouts.
- **Capture the next control.** Add **Capture Next Control** to the builder. While armed, show a small cancelable indicator in the F6 tools. After the user interacts with a supported control in its usual panel, add that control to the inbox and disarm. Capture the control as the default behavior and offer an explicit **Also run the action** choice for people who want to capture and use it together. Escape, closing the indicator, and a profile or character transition cancel capture.
- **Keep the right kind of control.** A toggle or slider becomes a live toggle or slider for the same setting. A profile or layout selector becomes a selector by default, with an option to pin one profile or layout as a button. A tool link opens the same destination or subpage. When a control acts on a selected aura, bar, or named layout, ask whether the widget should follow the current selection or use a specific saved ID.
- **Register controls at their source.** Audit every F6 button, nested option, and non-action label. Add an opt-in registration helper at the owning call sites. The palette, context menu, marker, section bundles, and capture mode all pass the same stable action ID and typed parameters. Each eligible interactive control gets an entry, including controls that must open the original confirmation, dialog, or editor. Record unavailable or deferred controls in the inventory with the reason and owner. For sliders or text fields, handle capture before the bound control receives the gesture so capture keeps the original value intact.
- **Manage the inbox.** Deduplicate the same action and target in the inbox, keep it searchable by the original panel path, and let players add the same control to multiple tabs. Persist inbox entries as action IDs and optional target parameters in the Quick Menu settings. Keep the armed state and its indicator session-only.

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
2. **Child actions and layout editing.** Inventory each F6 panel, add typed actions alongside their source controls, and implement tab/row moves, cross-tab drops, undo/redo, keyboard alternatives, and expanded styling. Pilot **Add to Quick Menu** and **Capture Next Control** on an F6 button, an overlay toggle, a slider, and the profile selector before exposing the affordances throughout the tools.
3. **Readouts and reusable layouts.** Add demand-gated indicators and an optional layout library. Add import/export once schema validation, unknown-action handling, and preview-before-replace are in place. Include a small optional example layout while retaining the blank starter.

## Acceptance checks

- From the expanded hub and collapsed rail, open the same layout with the two distinct F6 buttons. Verify Play Mode stays clean and the builder restores its current tab.
- Find each F6 entry and child action from its owning palette category. Search in English and a translated locale. Verify an action launched from the Quick Menu behaves like the source control, including settings persistence and any dependent cache or layout refresh.
- Add the same control from its context menu, the add-mode marker, the palette, and Capture Next Control. Verify every path resolves the same action. Add a section bundle, edit the checklist, and undo the entire insertion in one step. Check that capture alone leaves the current value intact, a pinned profile survives renaming, and capture cancels on character switch.
- Create tabs and rows, insert and move widgets across tabs, then remove, undo, and redo. Verify style inheritance, reset, and layout bounds at narrow and wide window sizes. Test mouse drag, keyboard selection, camera transitions, modal focus, and shortcut conflicts.
- Switch profiles from the Quick Menu and the F6 strip. Test A → B → A, rename a profile, load another character, and reload settings. Check that the displayed profile, layout, control values, and saved ID agree.
- Load a version 1 fixture and a layout containing a missing action, then round-trip labels, style, keybinds, and widget IDs. Verify a future-version layout is preserved. Run the Quick Menu, profile-isolation, localization, and architecture checks before compiling. Use Farever through Steam for the UI and game-state smoke test.
