package solarflare.extrabars;

import imgui.ImGui;
import solarflare.ui.GameIcons;
import solarflare.ui.HudChrome;
import solarflare.ui.HUDWidgetWindow;
import solarflare.ui.ThemePalette;

/** Configurable grid shell; only its first cell owns the runtime-gated test item. */
class ExtraBarsPrototypeBar {
	/** Cached callbacks; current UI configuration and frozen snaps are refreshed per draw. */
	var hudSlot:ExtraBarsPrototypeSlot;
	var hudRows:Int;
	var hudColumns:Int;
	var hudPixels:Int;
	var hudOnResize:Int->Void;
	var hudBodyFn:imgui.Structs.ImVec2->Void;
	var hudResizeFn:Single->Single->Void;

 static inline var ACTIVE_OUTLINE:Int = 0xFF75D855;
 public function new() {
		hudBodyFn = hudBody;
		hudResizeFn = hudResize;
	}
 public function draw(slot:ExtraBarsPrototypeSlot, chrome:HudChrome, edit:Void->Void,
   rows:Int = 2, columns:Int = 4, pixels:Int = 48, onResize:Int->Void = null):Void {
  if (!slot.enabled || !ExtraBarsGrid.valid(rows, columns)) return;
  pixels = ExtraBarsGrid.size(pixels);
  var contentW:Single = ExtraBarsGrid.width(columns, pixels);
  var contentH:Single = ExtraBarsGrid.height(rows, pixels);
  hudSlot = slot;
  hudRows = rows;
  hudColumns = columns;
  hudPixels = pixels;
  hudOnResize = onResize;
  HUDWidgetWindow.draw("SolarFlare.ExtraBarsPrototypeSlot", "ExtraBars", chrome, contentW, contentH, hudBodyFn, edit, null, false, null, hudResizeFn);
  hudSlot = null; hudOnResize = null;
 }
 public static function drawItem(dl:Dynamic, slot:ExtraBarsPrototypeSlot, x:Single, y:Single, pixels:Int,bar:solarflare.extrabars.ExtraBarsConfig.ExtraBarsBarConfig=null):Void {
  var theme = ThemePalette.current();
  var edge = slot.ready ? theme.accent : theme.border;
  ImGui.ImDrawList_AddRectFilled(dl, ImGui.vec2(x, y), ImGui.vec2(x + pixels, y + pixels),
    ImGui.colorConvertFloat4ToU32(theme.cellBg), 4);
  if (!GameIcons.drawKey(dl, slot.icon, x + 3, y + 3, pixels - 6, pixels - 6)) {
   drawLabel(dl,slot.name,x+3,y+(pixels-ImGui.getFontSize())*0.5,pixels-6,ImGui.colorConvertFloat4ToU32(theme.text));
  }
  if (!slot.ready) ImGui.ImDrawList_AddRectFilled(dl, ImGui.vec2(x, y), ImGui.vec2(x + pixels, y + pixels),
    ImGui.colorConvertFloat4ToU32(theme.dimOverlay), 4);
  ImGui.ImDrawList_AddRect(dl, ImGui.vec2(x, y), ImGui.vec2(x + pixels, y + pixels),
    slot.inputActive ? ACTIVE_OUTLINE : ImGui.colorConvertFloat4ToU32(edge), 4, slot.inputActive ? 1 : 1.5);
  if (slot.triggerStrength > 0) {
   var flash = (Std.int(Math.min(1, slot.triggerStrength) * 255) << 24) | 0x00B8FFAA;
   ImGui.ImDrawList_AddRect(dl, ImGui.vec2(x + 1.5, y + 1.5), ImGui.vec2(x + pixels - 1.5, y + pixels - 1.5),
     flash, 3, 2);
  }
  if (slot.progress > 0 && slot.progress < 1) {
   var center = ImGui.vec2(x + pixels * 0.5, y + pixels * 0.5);
   var radius:Single = pixels * 0.375;
   ImGui.ImDrawList_AddCircle(dl, center, radius, 0xDD000000, 32, 5);
   ImGui.ImDrawList_PathArcTo(dl, center, radius, -Math.PI * 0.5,
     -Math.PI * 0.5 + Math.PI * 2 * slot.progress, 32);
   ImGui.ImDrawList_PathStroke(dl, ImGui.colorConvertFloat4ToU32(theme.accent), 3);
  }
  if(slot.ready && slot.recovery.started>0 && bar!=null)
   solarflare.ui.VectorGlow.cellFlare(dl,x,y,pixels,pixels,0x76F3BC,slot.recovery.started,haxe.Timer.stamp(),bar.opacity);
  var keyFont=solarflare.ui.SlotBadgeMetrics.font(Math.min(12,ImGui.getFontSize()),bar!=null ? bar.bindingScale : 1,pixels);
  var countFont=solarflare.ui.SlotBadgeMetrics.font(ImGui.getFontSize(),bar!=null ? bar.chargeScale : 1,pixels);
  var text=ImGui.colorConvertFloat4ToU32(theme.text);
  if(bar==null || bar.showBindings) {
   solarflare.ui.SlotBadgeRenderer.draw(dl,slot.keyHint,x+1,y+1,pixels-2,pixels*0.45,keyFont,text);
   solarflare.ui.SlotBadgeRenderer.draw(dl,slot.secondaryKeyHint,x+1,y+pixels*0.55,pixels*0.60-2,pixels*0.45-1,keyFont,text,false,true);
  }
  if(bar==null || bar.showCounts) {
   var count=slot.known ? Std.string(slot.count) : "?";
   var split=(bar==null || bar.showBindings) && slot.secondaryKeyHint.length>0;
   solarflare.ui.SlotBadgeRenderer.draw(dl,count,x+(split ? pixels*0.60 : 1),y+pixels*0.55,split ? pixels*0.40-1 : pixels-2,pixels*0.45-1,countFont,text,true,true);
  }
 }
	/** Geaux-style contrast plate, top-left so counts remain clear at bottom-right. */
	public static function drawKeyBadge(dl:Dynamic, label:String, x:Single, y:Single, border:Int, width:Single, centered:Bool = false):Void {
		if (label.length == 0) return;
		var font = ImGui.getFont();
		var originalSize = ImGui.getFontSize();
		var naturalWidth = ImGui.calcTextSize(label).x;
		var badgeSize:Single = Math.min(originalSize, 12);
		if (naturalWidth > 0) badgeSize = Math.min(badgeSize, originalSize * Math.max(1, width - 3) / naturalWidth);
		if (font != null) ImGui.pushFont(font, Math.max(1, badgeSize));
		try {
			var textSize = ImGui.calcTextSize(label);
			if (centered) x += Math.max(0, (width - textSize.x) * 0.5);
			ImGui.ImDrawList_AddRectFilled(dl, ImGui.vec2(x - 1, y - 1),
				ImGui.vec2(x + textSize.x + 2, y + textSize.y + 1), 0xE6000000, 3);
			ImGui.ImDrawList_AddRect(dl, ImGui.vec2(x - 1, y - 1),
				ImGui.vec2(x + textSize.x + 2, y + textSize.y + 1), border, 3, 1);
			ImGui.ImDrawList_AddText_Vec2(dl, ImGui.vec2(x, y), 0xFFF0F5FF, label);
		} catch (e:Dynamic) {
			if (font != null) ImGui.popFont();
			throw e;
		}
		if (font != null) ImGui.popFont();
	}
	public static function drawLabel(dl:Dynamic, label:String, x:Single, y:Single, width:Single, color:Int):Void {
		var visible = label;
		while (visible.length > 1 && ImGui.calcTextSize(visible).x > width) visible = visible.substr(0, visible.length - 1);
		if (visible.length < label.length && visible.length > 3) visible = visible.substr(0, visible.length - 3) + "...";
		var w = ImGui.calcTextSize(visible).x;
		ImGui.ImDrawList_AddText_Vec2(dl, ImGui.vec2(x + Math.max(0, (width - w) * 0.5), y), color, visible);
	}

	function hudBody(size:imgui.Structs.ImVec2):Void {
		var slot = hudSlot; var rows = hudRows; var columns = hudColumns; var pixels = hudPixels;
		var contentW:Single = ExtraBarsGrid.width(columns, pixels);
		var contentH:Single = ExtraBarsGrid.height(rows, pixels);
		var theme = ThemePalette.current();
		var origin = ImGui.getCursorScreenPos();
		var dl = ImGui.getWindowDrawList();
		for (index in 0...rows * columns) {
		 var x:Single = origin.x + (index % columns) * (pixels + ExtraBarsGrid.GAP);
		 var y:Single = origin.y + Std.int(index / columns) * (pixels + ExtraBarsGrid.GAP);
		 ImGui.setCursorScreenPos(ImGui.vec2(x, y));
		 ImGui.dummy(ImGui.vec2(pixels, pixels));
		 var hovered = ImGui.isItemHovered();
		 if (index == 0) {
		  drawItem(dl, slot, x, y, pixels);
		  if (hovered) ImGui.setTooltip(slot.inputLabel + " / " + slot.inputDetail + "\n" + slot.name + "\n" + slot.binding + "\n"
		    + (slot.reason.length > 0 ? slot.reason : "Press the bar key to test native use."));
		 } else {
		  ImGui.ImDrawList_AddRectFilled(dl, ImGui.vec2(x, y), ImGui.vec2(x + pixels, y + pixels),
		    ImGui.colorConvertFloat4ToU32(theme.cellBg), 4);
		  ImGui.ImDrawList_AddRect(dl, ImGui.vec2(x, y), ImGui.vec2(x + pixels, y + pixels),
		    slot.inputActive ? ACTIVE_OUTLINE : ImGui.colorConvertFloat4ToU32(theme.border), 4, 1);
		  var label = "" + (index + 1);
		  var measured = ImGui.calcTextSize(label);
		  ImGui.ImDrawList_AddText_Vec2(dl, ImGui.vec2(x + (pixels - measured.x) * 0.5, y + (pixels - measured.y) * 0.5),
		    ImGui.colorConvertFloat4ToU32(theme.textDisabled), label);
		  if (hovered) ImGui.setTooltip("Empty cell " + (index + 1) + ". Additional assignments follow input acceptance.");
		 }
		}
		var captionsY:Single = origin.y + contentH - ExtraBarsGrid.CAPTION + 3;
		var stateLabel = contentW >= 88 ? slot.inputLabel : (slot.inputActive ? "ON" : "OFF");
		drawKeyBadge(dl, stateLabel, origin.x + 2, captionsY,
		  ImGui.colorConvertFloat4ToU32(slot.inputActive ? theme.accent : theme.border), contentW - 4, true);
		drawLabel(dl, slot.name, origin.x, captionsY + 16, contentW, ImGui.colorConvertFloat4ToU32(theme.textDisabled));
		ImGui.setCursorScreenPos(origin);
		ImGui.dummy(ImGui.vec2(contentW, contentH));
	}

	function hudResize(width:Single, height:Single):Void {
		var rows = hudRows; var columns = hudColumns; var onResize = hudOnResize;
		if (onResize != null) onResize(ExtraBarsGrid.resized(rows, columns, width, height));
	}
}
