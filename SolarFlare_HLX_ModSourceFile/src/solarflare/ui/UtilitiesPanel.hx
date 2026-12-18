package solarflare.ui;

import imgui.ImGui;

/**
 * Controls for the Utilities hub page: Hide All and auto-hide on game windows.
 * The Hide All rows are shared with the Resources builder so there is one implementation.
 */
class UtilitiesPanel {
	public static function drawLiveApiExport():Void {
		UiHints.noteWrapped("Gather runtime skill descriptions and cast-time observations for the Farever API tools. Files are saved inside the mod's exports/api-live folder.");
		ImGui.beginDisabled(solarflare.runtime.LiveApiExport.busy);
		if(UiChrome.ghostButton("Gather live API files##util_api_gather",ImGui.vec2(170,28)))solarflare.runtime.LiveApiExport.request();
		ImGui.endDisabled();
		ImGui.textWrapped(solarflare.runtime.LiveApiExport.status);
		if(solarflare.runtime.LiveApiExport.output!=""){
			ImGui.textWrapped(solarflare.runtime.LiveApiExport.output);
			if(UiChrome.ghostButton(Localization.label("Copy folder path##util_api_path"),ImGui.vec2(140,26)))ImGui.setClipboardText(solarflare.runtime.LiveApiExport.output);
		}
	}
	/** Hide All: toggle, hotkey dropdown, middle mouse, and the current state line. */
	public static function drawHideAll():Void {
		UiLayout.propertyGrid("##util_hide_all", function() {
			UiLayout.propertyRow(Localization.text("Hidden"), function() {
				if (ImGui.checkbox("##util_ha_state", HudSuppress.hideAll))
					SettingsStore.markDirty();
			}, "Hides SolarFlare HUD overlays. Settings and builders remain accessible.");
			UiLayout.propertyRow(Localization.text("Hotkey"), function() {
				var labels = HideAllBind.LABELS;
				var current = HideAllBind.choice.get();
				if (current < 0 || current >= labels.length)
					current = HideAllBind.DEFAULT_CHOICE;
				// One entry per selectable. A single NUL-separated string cannot be passed to
				// ImGui.combo: HashLink's String.toUtf8 stops at the first NUL.
				if (ImGui.beginCombo("##util_ha_key", labels[current])) {
					for (i in 0...labels.length) {
						if (ImGui.selectable(HideAllBind.LABEL_IDS[i], i == current)) {
							HideAllBind.choice.set(i);
							SettingsStore.markDirty();
						}
					}
					ImGui.endCombo();
				}
			});
			UiLayout.propertyRow(Localization.text("Middle mouse"), function() {
				if (ImGui.checkbox("##util_ha_mmb", HideAllBind.middleMouse))
					SettingsStore.markDirty();
			}, "Also toggle on middle click, but only while the cursor is free.");
		});
		if (HudSuppress.hideAll.get())
			ImGui.textColored(ImGui.vec4(0.95, 0.72, 0.25, 1), "Hidden now - press the hotkey to bring the HUD back.");
		else
			ImGui.textDisabled(Localization.text("Never saved as hidden; every launch starts visible."));
	}

	/** Hide the game's own bottom action bar. */
	public static function drawNativeBottomBar(cfg:NativeHideConfig):Void {
		if (cfg == null)
			return;
		UiLayout.propertyGrid("##util_native_bar", function() {
			UiLayout.propertyRow(Localization.text("Bottom bar"), function() {
				if (ImGui.checkbox(Localization.label("Hide native bottom bar##util_nb_hide"), cfg.hideBottomBar))
					SettingsStore.markDirty();
			}, "Hides the game's own skill bar, for example when BarTer replaces it.");
			UiLayout.propertyRow(Localization.text("Recovery"), function() {
				if (ImGui.button(Localization.label("Restore native UI##util_nb_restore"))) {
					cfg.showAll();
					SettingsStore.markDirty();
				}
			});
		});
		ImGui.textWrapped(cfg.status);
	}

	/** Auto-hide while a selected native game window is open. */
	public static function drawAutoHide():Void {
		UiLayout.propertyGrid("##util_auto_hide", function() {
			UiLayout.propertyRow(Localization.text("On game windows"), function() {
				if (ImGui.checkbox(Localization.label("Hide overlays automatically##util_ah_on"), WindowAutoHide.enabled))
					SettingsStore.markDirty();
			}, "Hides SolarFlare HUD overlays while selected game windows are open. Settings stay accessible. Off by default.");
			ImGui.beginDisabled(!WindowAutoHide.enabled.get());
			UiLayout.propertyRow(Localization.text("Inventory"), function() {
				if (ImGui.checkbox("##util_ah_inventory",WindowAutoHide.inventory)) SettingsStore.markDirty();
			});
			UiLayout.propertyRow(Localization.text("Bank / vendor"), function() {
				if (ImGui.checkbox("##util_ah_bank",WindowAutoHide.bankVendor)) SettingsStore.markDirty();
			});
			UiLayout.propertyRow(Localization.text("Crafting / upgrades"), function() {
				if (ImGui.checkbox("##util_ah_craft",WindowAutoHide.craftUpgrade)) SettingsStore.markDirty();
			}, "Includes the Infusion Table.");
			UiLayout.propertyRow(Localization.text("Collection pages"), function() {
				if (ImGui.checkbox("##util_ah_mount",WindowAutoHide.mountGlider)) SettingsStore.markDirty();
			}, "Mount, Glider, Emotes, Companion and Appearance pages. Riding and gliding keep your overlays visible.");
			UiLayout.propertyRow(Localization.text("Travel / portals"), function() {
				if (ImGui.checkbox("##util_ah_travel",WindowAutoHide.travel)) SettingsStore.markDirty();
			});
			UiLayout.propertyRow(Localization.text("Obelisks"), function() {
				if (ImGui.checkbox("##util_ah_obelisk",WindowAutoHide.obelisk)) SettingsStore.markDirty();
			}, "The obelisk dialog (Fly to another obelisk, Set point, View cutscene).");
			UiLayout.propertyRow(Localization.text("Dialogue"), function() {
				if (ImGui.checkbox("##util_ah_dialogue", WindowAutoHide.dialogue)) SettingsStore.markDirty();
			}, "NPC and interaction dialogues, including obelisks.");
			UiLayout.propertyRow(Localization.text("Map"), function() {
				if (ImGui.checkbox("##util_ah_map", WindowAutoHide.map)) SettingsStore.markDirty();
			}, "All map modes, including ordinary map browsing.");
			UiLayout.propertyRow(Localization.text("ESC Menu"), function() {
				if (ImGui.checkbox("##util_ah_escape", WindowAutoHide.escapeMenu)) SettingsStore.markDirty();
			});
			UiLayout.propertyRow(Localization.text("Codex"), function() {
				if (ImGui.checkbox("##util_ah_codex", WindowAutoHide.codex)) SettingsStore.markDirty();
			});
			UiLayout.propertyRow(Localization.text("Social"), function() {
				if (ImGui.checkbox("##util_ah_social", WindowAutoHide.social)) SettingsStore.markDirty();
			}, "Party, Friends and social settings pages.");
			ImGui.endDisabled();
		});
		ImGui.textWrapped(WindowAutoHide.reason);
		ImGui.textWrapped(Localization.text("HUD returns when selected windows close, unless manually hidden."));
	}

	/** Record fights for the Combat Log Aura Builder, plus a shortcut straight into it. */
	public static function drawCombatRecording(openBuilder:Void->Void):Void {
		UiLayout.propertyGrid("##util_combat_rec", function() {
			UiLayout.propertyRow(Localization.text("Record combat"), function() {
				var recording = solarflare.combatlog.CombatLogRecorder.enabled.get();
				if (ImGui.checkbox(Localization.label("Record combat for Aura building data##util_cr_on"), solarflare.combatlog.CombatLogRecorder.enabled)) {
					var wanted = solarflare.combatlog.CombatLogRecorder.enabled.get();
					solarflare.combatlog.CombatLogRecorder.enabled.set(recording);
					solarflare.combatlog.CombatLogRecorder.setCapture(wanted);
					SettingsStore.markDirty();
				}
			}, "Saves your fights, including nearby enemy casts, so you can turn them into alerts. Off by default. Files stay in hlx/mods/solarflare/logs/combatlog.");
			UiLayout.propertyRow(Localization.text("Status"), function() {
				ImGui.pushTextWrapPos(0);
				ImGui.textDisabled(solarflare.combatlog.CombatLogRecorder.lastStatus);
				ImGui.popTextWrapPos();
			});
			UiLayout.propertyRow(Localization.text("Aura builder"), function() {
				if (UiChrome.ghostButton("Open Combat Log Aura Builder##util_open_clog", ImGui.vec2(240, 28)) && openBuilder != null)
					openBuilder();
			}, "Opens the Aura Builder on your recorded fights.");
		});
	}

	public static function drawClickThrough(enabled:imgui.ref.BoolRef):Void {
		UiLayout.propertyGrid("##util_clickthrough_properties",function() {
			UiLayout.propertyRow(Localization.text("Block click-through"),function() {
				if(ImGui.checkbox(Localization.label("Clicks on SolarFlare windows do not reach the game##sf_block_click"),enabled)) SettingsStore.markDirty();
			},"While a SolarFlare tool is open, clicks and scrolling over its windows stay in the window instead of also pressing game buttons underneath.");
		});
		if(enabled.get() && MouseGuard.status<0)
			ImGui.textWrapped("Click guard unavailable: update sfcursor.hdll and restart Farever (code "+MouseGuard.status+").");
	}

	public static function drawFullscreenShortcut(enabled:imgui.ref.BoolRef):Void {
		UiLayout.propertyGrid("##util_fullscreen_properties",function() {
			UiLayout.propertyRow(Localization.text("Ctrl+F protection"),function() {
				if(ImGui.checkbox(Localization.label("Prevent accidental fullscreen toggle##sf_ctrl_f"),enabled)) SettingsStore.markDirty();
			},"Consumes exactly Ctrl+F during gameplay. Other fullscreen controls remain available.");
		});
		if(enabled.get() && FullscreenShortcutGuard.status<0)
			ImGui.textWrapped("Ctrl+F guard unavailable: update sfcursor.hdll and restart Farever.");
	}
}
