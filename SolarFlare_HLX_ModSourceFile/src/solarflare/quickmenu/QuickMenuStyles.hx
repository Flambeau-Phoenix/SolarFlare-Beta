package solarflare.quickmenu;

import imgui.ImGui;
import imgui.Enums.ImGuiCol;
import imgui.Enums.ImGuiColorEditFlags;
import imgui.Enums.ImGuiSliderFlags;
import imgui.Enums.ImGuiStyleVar;
import imgui.ref.IntRef;
import solarflare.quickmenu.QuickMenuModel.QuickMenuStyle;
import solarflare.ui.Loc;
import solarflare.ui.SettingsStore;
import solarflare.ui.ThemePalette;
import solarflare.ui.UiChrome;

/** Keep inherited values out of the saved data. Only an edit creates an override. */
class QuickMenuStyles {
	final slider = new IntRef(0);
	final rgba = new hl.Bytes(16);

	public function new() {}

	public function edit(style:QuickMenuStyle, level:String, owner:String, ?parent:QuickMenuStyle, ?menu:QuickMenuStyle):Void {
		var prefix = "qm_" + level + "_" + owner + "_";
		var resetWidth = ImGui.calcTextSize(Loc.raw("Reset")).x + 24;
		for (key in QuickMenuStyle.metricsKeys) {
			if (!metricAllowed(key, level)) continue;
			var id = prefix + key;
			var raw = Reflect.field(style.metrics, key);
			var value = raw == null ? -1 : Math.round(raw);
			var caption = Loc.raw(metricCaption(key));
			var label = value < 0 ? Loc.raw("Inherit") : value + " px";
			var width = ImGui.getContentRegionAvail().x;
			var left = ImGui.getCursorPosX();
			var valueWidth = ImGui.calcTextSize(label).x;
			var extra = raw == null ? 0 : resetWidth + 8;
			ImGui.alignTextToFramePadding();
			var fits = width >= ImGui.calcTextSize(caption).x + valueWidth + extra + 16;
			if (fits) ImGui.textUnformatted(caption); else ImGui.textWrapped(caption);
			// Value and Reset share the caption line, so the slider keeps its width while dragging.
			if (fits) ImGui.sameLine(left + width - valueWidth - extra);
			if (raw == null) ImGui.textDisabled(label); else ImGui.textColored(ThemePalette.current().accent, label);
			var reset = false;
			if (raw != null) {
				ImGui.sameLine(0, 8);
				reset = resetButton(id, resetWidth);
			}
			slider.set(value);
			ImGui.setNextItemWidth(width);
			// Draw the value separately. A literal numeric format would expose the sentinel.
			var moved = ImGui.sliderInt("##" + id, slider, -1, Std.int(QuickMenuStyle.metricLimit(key)), "",
				ImGuiSliderFlags.NoInput | ImGuiSliderFlags.AlwaysClamp);
			if (moved || reset) {
				style.setMetric(key, reset ? -1 : slider.get());
				SettingsStore.markPresentationDirty();
			}
		}

		UiChrome.subHeader(Loc.raw("Colors"));
		for (key in QuickMenuStyle.colorKeys) {
			if (!colorAllowed(key, level)) continue;
			var id = prefix + key;
			var own:Array<Float> = Reflect.field(style.colors, key);
			var channels = style.color(key, parent, menu);
			var source = level == "widget" ? "Widget style" : level == "tab" ? "Tab style" : "Menu style";
			if (own == null) {
				source = channels == null ? "Theme" :
					menu != null && Reflect.field(parent.colors, key) != null ? "Tab style" : "Menu style";
			}
			if (channels == null) {
				var c = ImGui.colorConvertU32ToFloat4(ImGui.getColorU32_Col(colorSlot(key, level)));
				channels = [c.x, c.y, c.z, c.w];
			}
			for (i in 0...4) rgba.setF32(i * 4, channels[i]);
			var label = Loc.raw(colorCaption(key));
			var width = ImGui.getContentRegionAvail().x;
			// Swatches line up on the right edge; Reset appears beside an override.
			var controls = ImGui.getFrameHeight() + (own == null ? 0 : resetWidth + 8);
			var right = ImGui.getCursorPosX() + width - controls;
			var fits = width >= ImGui.calcTextSize(label).x + controls + 12;
			if (fits) ImGui.alignTextToFramePadding();
			ImGui.textWrapped(label);
			if (fits) ImGui.sameLine(right);
			var reset = own != null && resetButton(id, resetWidth);
			if (own != null) ImGui.sameLine(0, 8);
			ImGui.setNextItemWidth(ImGui.getFrameHeight());
			if (ImGui.colorEdit4("##" + id, rgba, ImGuiColorEditFlags.NoInputs | ImGuiColorEditFlags.NoLabel
				| ImGuiColorEditFlags.NoTooltip | ImGuiColorEditFlags.AlphaBar | ImGuiColorEditFlags.AlphaPreviewHalf)) {
				// Never edit the inherited array by reference.
				Reflect.setField(style.colors, key, [for (i in 0...4) rgba.getF32(i * 4)]);
				SettingsStore.markPresentationDirty();
			}
			if (ImGui.isItemHovered()) {
				var values = [for (c in channels) Math.round(c * 255)].join(", ");
				ImGui.setTooltip(label + " (" + Loc.raw(source) + ")\nRGBA  " + values);
			}
			if (reset) {
				Reflect.deleteField(style.colors, key);
				SettingsStore.markPresentationDirty();
			}
		}
	}

	static function resetButton(id:String, width:Single):Bool {
		var label = Loc.id("Reset", "reset_" + id);
		var clicked = ImGui.button(label, ImGui.vec2(width, 0));
		if (ImGui.isItemHovered()) ImGui.setTooltip(Loc.raw("Reset to inherit"));
		return clicked;
	}

	static function colorCaption(key:String):String {
		return switch (key) {
			case "ButtonHovered": "Button hovered";
			case "ButtonActive": "Button active";
			case "FrameBg": "Frame background";
			case "WindowBg": "Window background";
			case "ChildBg": "Child background";
			default: key;
		};
	}

	public static function apply(style:QuickMenuStyle, level:String, draw:Void->Void, shell:Bool = false):Void {
		var vars = 0;
		var colors = 0;
		try {
			for (key in QuickMenuStyle.metricsKeys) {
				if (!metricAllowed(key, level) || (shell && !StringTools.startsWith(key, "Window"))) continue;
				var raw:Dynamic = Reflect.field(style.metrics, key);
				if (raw == null) continue;
				var value:Float = raw;
				switch (key) {
					case "WindowPadding": ImGui.pushStyleVar(ImGuiStyleVar.WindowPadding, ImGui.vec2(value, value));
					case "FramePadding": ImGui.pushStyleVar(ImGuiStyleVar.FramePadding, ImGui.vec2(value, value));
					case "ItemSpacing": ImGui.pushStyleVar(ImGuiStyleVar.ItemSpacing, ImGui.vec2(value, value));
					case "WindowRounding": ImGui.pushStyleVar(level == "tab" ? ImGuiStyleVar.ChildRounding : ImGuiStyleVar.WindowRounding, value);
					case "FrameRounding": ImGui.pushStyleVar(ImGuiStyleVar.FrameRounding, value);
					case "WindowBorderSize": ImGui.pushStyleVar(level == "tab" ? ImGuiStyleVar.ChildBorderSize : ImGuiStyleVar.WindowBorderSize, value);
					case "FrameBorderSize": ImGui.pushStyleVar(ImGuiStyleVar.FrameBorderSize, value);
					default: continue;
				}
				vars++;
			}
			for (key in QuickMenuStyle.colorKeys) {
				if (!colorAllowed(key, level) || (shell && key != "WindowBg" && key != "Border")) continue;
				var c:Array<Float> = Reflect.field(style.colors, key);
				if (c == null) continue;
				ImGui.pushStyleColor(colorSlot(key, level), ImGui.vec4(c[0], c[1], c[2], c[3]));
				colors++;
			}
			draw();
		} catch (error:Dynamic) {
			if (colors > 0) ImGui.popStyleColor(colors);
			if (vars > 0) ImGui.popStyleVar(vars);
			throw error;
		}
		if (colors > 0) ImGui.popStyleColor(colors);
		if (vars > 0) ImGui.popStyleVar(vars);
	}

	static function metricAllowed(key:String, level:String):Bool {
		return level != "widget" || (key != "ItemSpacing" && !StringTools.startsWith(key, "Window"));
	}

	static function colorAllowed(key:String, level:String):Bool {
		return level == "window" || (key != "ChildBg" && (level == "tab" || key != "WindowBg"));
	}

	static function colorSlot(key:String, level:String):Int {
		return switch (key) {
			case "Button": ImGuiCol.Button;
			case "ButtonHovered": ImGuiCol.ButtonHovered;
			case "ButtonActive": ImGuiCol.ButtonActive;
			case "WindowBg": level == "tab" ? ImGuiCol.ChildBg : ImGuiCol.WindowBg;
			case "ChildBg": ImGuiCol.ChildBg;
			case "FrameBg": ImGuiCol.FrameBg;
			case "Border": ImGuiCol.Border;
			default: ImGuiCol.Text;
		};
	}

	static function metricCaption(key:String):String {
		return switch (key) {
			case "WindowPadding": "Window padding";
			case "FramePadding": "Frame padding";
			case "ItemSpacing": "Item spacing";
			case "WindowRounding": "Window rounding";
			case "FrameRounding": "Frame rounding";
			case "WindowBorderSize": "Window border size";
			default: "Frame border size";
		};
	}
}
