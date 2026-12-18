package solarflare.ui;

import imgui.ImGui;

/**
 * Native UI hub page: show or hide the game's own HUD pieces, including the 2x2 consumable module.
 * Drawing only. Rows write BoolRefs on NativeHideConfig; NativeHideCache / NativeElementCache apply them
 * during observation and hand the native visibility back when a piece is shown again.
 */
class NativeUiPanel {
	public static function draw(cfg:NativeHideConfig):Void {
		if (cfg == null)
			return;
		// Observation only looks pieces up while this page is on screen (or a widget is hidden or set to fade).
		cfg.probe = true;
		UiChrome.sectionHeader(Localization.text("Native UI"));
		ImGui.textWrapped(Localization.text("Show or hide the game's own HUD pieces. Changes apply at once and are remembered. Showing lets the game control visibility. Enable fading separately for each widget."));
		UiChrome.subHeader(Localization.text(NativeHideConfig.GROUP_ACTION));
		UiLayout.propertyGrid("##nui_action", function() {
			UiLayout.propertyRow(Localization.text("Bottom bar"), function() {
				if (UiChrome.showingTile("##nui_show_bottomBar", Localization.text("Showing"), cfg.hideBottomBar, 140, 28))
					SettingsStore.markDirty();
				hint("Skill bar, status icons and hero bars. Hiding it also hides the consumables.");
			});
		});
		drawElements(cfg,"page");
		UiChrome.gap(UiChrome.SP_S);
		UiLayout.propertyGrid("##nui_recovery", function() {
			UiLayout.propertyRow(Localization.text("Recovery"), function() {
				if (UiChrome.ghostButton(Localization.label("Show native UI##nui_show_all"), ImGui.vec2(160, 28))) {
					cfg.showAll();
					SettingsStore.markDirty();
				}
			});
		});
		ImGui.textDisabled(cfg.status);
	}

	public static function drawElements(cfg:NativeHideConfig,id:String):Void {
		cfg.probe=true;
		UiChrome.subHeader(Localization.text("Out of combat"));
		UiLayout.propertyGrid("##sf_fade_"+id, function() {
			UiLayout.propertyRow(Localization.text("Native HUD"), function() {
				if (ImGui.checkbox(Localization.label("All native widgets##nui_all_"+id), cfg.fadeAllNative))
					SettingsStore.markDirty();
				hint("Apply to all supported game widgets. Turn off to return to individual choices below.");
			});
			UiLayout.propertyRow("SolarFlare HUD", function() {
				if (ImGui.checkbox(Localization.label("All gameplay overlays##sf_fade_"+id), cfg.fadeSolarFlare))
					SettingsStore.markDirty();
				hint("Fade SolarFlare overlays together, including BarTer, Geaux and auras. Opening settings or an editor restores full brightness.");
			});
			UiLayout.propertyRow(Localization.text("Fade target"), function() {
				if (ImGui.checkbox(Localization.label("Keep visible at 15%##nui_dim_"+id), cfg.dimInstead))
					SettingsStore.markDirty();
				hint("Applies to both HUD groups and individual widgets.");
			});
		});
		ImGui.textWrapped(Localization.text(cfg.dimInstead.get()
			? "Selected widgets dim to 15% outside combat."
			: "Selected widgets disappear outside combat and return when combat starts."));
		UiChrome.subHeader(Localization.text(NativeHideConfig.GROUP_ACTION));
		UiLayout.propertyGrid("##nui_sections_"+id,function() drawRows(cfg,NativeHideConfig.GROUP_ACTION,id));
		if(cfg.hideBottomBar.get()) ImGui.textWrapped(Localization.text("The whole bottom bar is hidden. Individual choices are retained for when it is shown."));
		UiChrome.subHeader(NativeHideConfig.GROUP_HUD);
		UiLayout.propertyGrid("##nui_hud_"+id, function() {
			drawRows(cfg, NativeHideConfig.GROUP_HUD,id);
		});
		if (cfg.elementsStatus.length > 0)
			ImGui.textWrapped(cfg.elementsStatus);
	}

	static function drawRows(cfg:NativeHideConfig, group:String,id:String):Void {
		for (e in cfg.elements) {
			if (e.group != group)
				continue;
			UiLayout.propertyRow(Localization.text(e.label), function() {
				var external = e.state == NativeHideElement.STATE_EXTERNAL;
				if (external)
					ImGui.beginDisabled();
				if (UiChrome.showingTile("##nui_show_" + id + e.id, Localization.text("Showing"), e.hidden, 110, 26))
					SettingsStore.markDirty();
				if (external)
					ImGui.endDisabled();
				hint(e.hint);
				ImGui.sameLine(0, 8);
				if (external || e.hidden.get() || cfg.fadeAllNative.get()) ImGui.beginDisabled();
				if (ImGui.checkbox(Localization.label("Fade out of combat##nui_fade_" + id + e.id), e.fade))
					SettingsStore.markDirty();
				if (external || e.hidden.get() || cfg.fadeAllNative.get()) ImGui.endDisabled();
				hint("Fade to the chosen target after 1 second out of combat. Combat restores normal visibility.");
				var note = stateNote(e);
				if (note.length > 0) {
					ImGui.sameLine(0, 8);
					ImGui.textDisabled(note);
				}
			});
		}
	}

	/** Tooltip for the control just drawn. */
	static function hint(text:String):Void {
		if (ImGui.isItemHovered())
			ImGui.setTooltip(text);
	}

	static function stateNote(e:NativeHideElement):String {
		return switch (e.state) {
			case NativeHideElement.STATE_EXTERNAL: "managed by another mod";
			case NativeHideElement.STATE_ABSENT: "unavailable in current HUD";
			case NativeHideElement.STATE_HIDDEN: "hidden";
			case NativeHideElement.STATE_COVERED: "hidden with bottom bar";
			case NativeHideElement.STATE_ERROR: "error applying visibility";
			case NativeHideElement.STATE_FOUND: "shown by game";
			case NativeHideElement.STATE_NATIVE_HIDDEN: "hidden by game";
			default: "waiting for HUD";
		}
	}
}
