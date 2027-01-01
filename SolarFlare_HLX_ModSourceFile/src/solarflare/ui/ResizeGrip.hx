package solarflare.ui;

import imgui.ImGui;
import imgui.Structs.ImVec2;

/**
 * Custom styled 3-dot resize grip for unlocked HUD chrome windows.
 */
class ResizeGrip {
	public static function arrow(dl:Dynamic, x:Single, y:Single, size:Single, hot:Bool):Void {
		var theme=ThemePalette.current();
		var tint=ImGui.colorConvertFloat4ToU32(hot ? theme.accent : theme.text);
		var a=ImGui.vec2(x+3,y+3);
		var b=ImGui.vec2(x+size-3,y+size-3);
		for(i in 0...2) {
			var col=i==0 ? 0xB0000000 : UiCol.withAlpha(tint,hot ? 255 : 190);
			var stroke:Single=i==0 ? 3.5 : 1.6;
			ImGui.ImDrawList_AddLine(dl,a,b,col,stroke);
			ImGui.ImDrawList_AddLine(dl,a,ImGui.vec2(a.x+5,a.y),col,stroke);
			ImGui.ImDrawList_AddLine(dl,a,ImGui.vec2(a.x,a.y+5),col,stroke);
			ImGui.ImDrawList_AddLine(dl,b,ImGui.vec2(b.x-5,b.y),col,stroke);
			ImGui.ImDrawList_AddLine(dl,b,ImGui.vec2(b.x,b.y-5),col,stroke);
		}
	}

	public static function draw(dl:Dynamic, posX:Float, posY:Float, size:Float = 14.0, color:Int = 0x66FFFFFF):Void {
		var dotSize:Single = 2.0;
		var spacing:Single = 4.0;
		var startX = posX + size - spacing * 2 - dotSize;
		var startY = posY + size - spacing * 2 - dotSize;

		for (row in 0...3) {
			for (col in 0...3) {
				if (row + col >= 2) {
					var x = startX + col * spacing;
					var y = startY + row * spacing;
					ImGui.ImDrawList_AddCircleFilled(dl, ImGui.vec2(x, y), dotSize, color, 6);
				}
			}
		}
	}
}
