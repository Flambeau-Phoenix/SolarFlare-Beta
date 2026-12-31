package solarflare.lightsaber;

import imgui.ImGui;
import imgui.Structs.ImVec2;
import solarflare.combatlog.CombatLogCache;
import solarflare.lightsaber.Lightsaber.LightsaberCache;
import solarflare.lightsaber.Lightsaber.LightsaberConfig;
import solarflare.lightsaber.Lightsaber.LightsaberOverlay;
import solarflare.ui.HUDWidgetWindow;
import solarflare.ui.Localization;
import solarflare.ui.SettingsStore;
import solarflare.ui.UiChrome;
import solarflare.ui.UiLayout;

/** "DPS 1.2k" in a small movable box. Shows the main Lightsaber meter's value. */
class CompactDpsMeter {
	public static inline var MIN_W:Single = 60;
	public static inline var MAX_W:Single = 400;
	public static inline var MIN_H:Single = 20;
	public static inline var MAX_H:Single = 120;

	static var cfg:LightsaberConfig;
	static var bodyFn:ImVec2->Void = body;
	static var hideFn:Void->Void = hide;
	static var resizeFn:Single->Single->Void = resize;

	/** Without hit capture there is no value to show, which is different from zero DPS. */
	public static function label():String {
		return "DPS " + (CombatLogCache.damageEnabled() ? LightsaberOverlay.formatNum(LightsaberCache.dps()) : "--");
	}

	static function clamp(v:Single, lo:Single, hi:Single):Single return Math.max(lo, Math.min(hi, v));

	public static function draw(config:LightsaberConfig):Void {
		if (config.dpsHidden.get()) return;
		cfg = config;
		HUDWidgetWindow.draw("SolarFlare DPS", "DPS", config.dpsChrome,
			clamp(config.dpsWidth.get(), MIN_W, MAX_W), clamp(config.dpsHeight.get(), MIN_H, MAX_H),
			bodyFn, null, hideFn, false, null, resizeFn, null, MIN_H, MIN_W);
	}

	static function body(size:ImVec2):Void {
		var p = ImGui.getCursorScreenPos();
		var dl = ImGui.getWindowDrawList();
		// Inset by one pixel so the border stays inside the clip rectangle.
		var a = ImGui.vec2(p.x + 1, p.y + 1);
		var b = ImGui.vec2(p.x + size.x - 1, p.y + size.y - 1);
		if (cfg.dpsBackground.get())
			ImGui.ImDrawList_AddRectFilled(dl, a, b, ImGui.getColorU32_Vec4(ImGui.vec4(0.07, 0.08, 0.10, 0.88 * cfg.dpsChrome.opacityFactor())), 4);
		if (cfg.dpsBorder.get())
			ImGui.ImDrawList_AddRect(dl, a, b, ImGui.getColorU32_Vec4(ImGui.vec4(0.42, 0.62, 0.92, 0.72)), 4);

		var text = label();
		var font:Single = Math.max(10, size.y * 0.6);
		ImGui.pushFont(ImGui.getFont(), font);
		var t = ImGui.calcTextSize(text);
		var room:Single = size.x - 8;
		if (t.x > room) {
			ImGui.popFont();
			ImGui.pushFont(ImGui.getFont(), Math.max(8, font * room / t.x));
			t = ImGui.calcTextSize(text);
		}
		var x:Single = p.x + (size.x - t.x) * 0.5;
		var y:Single = p.y + (size.y - t.y) * 0.5;
		ImGui.ImDrawList_AddText_Vec2(dl, ImGui.vec2(x + 1, y + 1), ImGui.getColorU32_Vec4(ImGui.vec4(0, 0, 0, 0.8)), text);
		ImGui.ImDrawList_AddText_Vec2(dl, ImGui.vec2(x, y), ImGui.getColorU32_Vec4(ImGui.vec4(0.95, 0.97, 1, 1)), text);
		ImGui.popFont();
	}

	static function hide():Void {
		cfg.dpsHidden.set(true);
		SettingsStore.markDirty();
	}

	static function resize(w:Single, h:Single):Void {
		cfg.dpsWidth.set(clamp(w, MIN_W, MAX_W));
		cfg.dpsHeight.set(clamp(h, MIN_H, MAX_H));
		SettingsStore.markDirty();
	}

	public static function drawSettings(c:LightsaberConfig):Void {
		ImGui.separatorText("DPS meter");
		UiLayout.propertyGrid("##saber_dps_props", function() {
			UiLayout.propertyRow(Localization.text("Showing"), function() {
				if (UiChrome.showingTile("##saber_dps_show", Localization.text("Showing"), c.dpsHidden, 108, 28)) {
					c.dpsToggled();
					SettingsStore.markDirty();
				}
			}, "A small window with only your current DPS. Showing it turns on Capture your hits.");
			UiLayout.propertyRow("Style", function() {
				UiLayout.inlinePair("##saber_dps_style",
					function(_:Single) if (ImGui.checkbox("Background##saber_dps", c.dpsBackground)) SettingsStore.markDirty(),
					function(_:Single) if (ImGui.checkbox("Border##saber_dps", c.dpsBorder)) SettingsStore.markDirty());
			});
			UiLayout.propertyRow(Localization.text("Size"), function() {
				UiLayout.inlinePair("##saber_dps_size",
					function(_:Single) if (ImGui.sliderFloat(Localization.label("Width##saber_dps_w"), c.dpsWidth, MIN_W, MAX_W, "%.0f px")) SettingsStore.markDirty(),
					function(_:Single) if (ImGui.sliderFloat(Localization.label("Height##saber_dps_h"), c.dpsHeight, MIN_H, MAX_H, "%.0f px")) SettingsStore.markDirty());
			});
			UiLayout.propertyRow(Localization.text("Window"), function() {
				if (UiChrome.toggleTileRef("##saber_dps_lock", Localization.text("Lock"), c.dpsChrome.locked, 108, 28))
					SettingsStore.markPresentationDirty();
			});
			if (c.dpsChrome.drawPositionRow("saber_dps")) SettingsStore.markPresentationDirty();
		});
		if (!c.dpsHidden.get() && !CombatLogCache.damageEnabled())
			ImGui.textWrapped("Turn on Capture your hits to see DPS.");
	}
}
