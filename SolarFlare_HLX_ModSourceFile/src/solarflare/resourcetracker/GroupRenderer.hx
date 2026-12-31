package solarflare.resourcetracker;

import imgui.ImGui;
import solarflare.preview.VitalsRenderer;
import solarflare.ui.VitalsConfig;

class GroupRenderer {
	public static function xp(v:VitalsConfig, w:Single, h:Single, level:Int, ratio:Float):Void {
		var pos = ImGui.getCursorScreenPos();
		var color = v.xpLook.userFill();
		var percent = Std.int(ratio * 1000) / 10 + "%";
		var label = switch (v.xpLook.textMode.get()) {
			case BarLook.TEXT_NONE: "";
			case BarLook.TEXT_PERCENT: percent;
			case BarLook.TEXT_VALUE: "Lv " + level;
			default: w < 140 ? percent : "Lv " + level + "   XP  " + percent;
		};
		v.xpLook.paint(ImGui.getWindowDrawList(), pos.x, pos.y, w, h, ratio,
			color == null ? ImGui.vec4(0.57, 0.39, 0.96, 1) : color, false, label, 0, false);
		ImGui.dummy(ImGui.vec2(w, h));
	}

	public static function header():Single return ImGui.getTextLineHeight() + 6;

	public static function member(v:VitalsConfig, w:Single, h:Single, name:String, snap:VitalSnap):Void {
		var pos = ImGui.getCursorScreenPos();
		ImGui.textUnformatted(name);
		ImGui.setCursorScreenPos(ImGui.vec2(pos.x, pos.y + header()));
		VitalsRenderer.draw(snap, VitalsConfig.normalizeStyle(v.hpStyle.get(), true, true),
			w, h, v.hpVertical.get(), false, v.hpLook);
	}
}
