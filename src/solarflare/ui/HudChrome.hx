package solarflare.ui;

import imgui.ImGui;
import imgui.Enums.ImGuiButtonFlags;
import imgui.Enums.ImGuiCol;
import imgui.Enums.ImGuiCond;
import imgui.Enums.ImGuiMouseButton;
import imgui.Enums.ImGuiStyleVar;
import imgui.Enums.ImGuiWindowFlags;
import imgui.ref.BoolRef;
import imgui.ref.FloatRef;
import imgui.Structs.ImVec2;

/**
 * Overlay / panel chrome: thin custom title strip, no native title bar.
 * Sun grip (click collapses, hold-drag moves), X closes. Lock disables
 * movement without changing strip geometry. Transparent HUDs show a minimal
 * grip while unlocked and the cursor is free. The strip also covers the
 * top resize border to prevent grabbing blit assets in short HUD windows.
 */
class HudChrome {
	static var sunRetryDone = false;
	public static inline var SUN_ID:String = "chrome-sun";
	public static inline var SUN:Single = 18;
	public static inline var CLOSE:Single = 14;
	public static inline var STRIP:Single = 18;
	public static inline var RESIZE_GRIP:Single = 18;

	static var activeResizeId:String = null;
	static var resizeGrabX:Single = 0;
	static var resizeGrabY:Single = 0;
	static var activeSurfaceDragId:String = null;
	static var surfaceGrabX:Single = 0;
	static var surfaceGrabY:Single = 0;

	static var pool = new Map<String, HudChrome>();
	static var nextUid:Int = 1;

	public var locked = new BoolRef(false);
	/** Runtime widgets persist content-anchor migration independently of legacy tool chrome. */
	public var hudLayoutVersion:Int = 0;
	public var transparent = new BoolRef(false);
	/** Frame opacity in percent (20-100). Scales the window backdrop; HUD bodies may also scale their own art via opacityFactor(). */
	public var opacity = new FloatRef(100);
	public var collapsed = new BoolRef(false);
	/** Kept for solarflare.json; no longer shown in UI. */
	public var showGrip = new BoolRef(true);
	public var x = new FloatRef(40);
	public var y = new FloatRef(40);
	public var posDirty = false;
 public var referenceWidth:Float=0;
 public var referenceHeight:Float=0;
 /** Missing legacy extents clear the old owner's reference instead of inheriting it. */
 public function restoreReference(data:Dynamic):Void {
  var rawW:Dynamic=data==null ? null : Reflect.field(data,"referenceWidth");
  var rawH:Dynamic=data==null ? null : Reflect.field(data,"referenceHeight");
  var w:Float=HudLayoutModel.finite(rawW) ? rawW : 0;
  var h:Float=HudLayoutModel.finite(rawH) ? rawH : 0;
  referenceWidth=w>=320 && w<=32768 ? w : 0;
  referenceHeight=h>=240 && h<=32768 ? h : 0;
  posDirty=true;
 }
 public var screenX(default,null):Single=40;
 public var screenY(default,null):Single=40;
 public static var viewportWidth(default,null):Float=1920;
 public static var viewportHeight(default,null):Float=1080;
 static var viewportEpoch:Int=0;
 public static var originX(default,null):Single=0;
 public static var originY(default,null):Single=0;
 var positionEpoch:Int=-1;
 public static function observeViewport(w:Float,h:Float):Void {
  if(!Math.isFinite(w) || !Math.isFinite(h) || w<320 || h<240) return;
  if(w!=viewportWidth || h!=viewportHeight) { viewportWidth=w; viewportHeight=h; viewportEpoch++; }
 }
 /** Explicit edits commit a new reference; automatic projection never does. */
 public function setDisplayPosition(px:Float,py:Float):Void {
  x.set(px-originX); y.set(py-originY);
  referenceWidth=viewportWidth; referenceHeight=viewportHeight; posDirty=true;
 }
 public function resetReference():Void { referenceWidth=0; referenceHeight=0; posDirty=true; }

	public var expandSizeDirty = false;
	/** When false, collapse still resizes; x/y are not forced each frame (config panels). */
	public var bindPos:Bool = true;
	/** Cell menus take precedence over this window's background menu. */
	public var itemContextMenus:Bool = false;
	public var winW:Single = 0;
	public var winH:Single = 0;
	/** Last on-screen window origin, written by the window wrapper; siblings (the target cast strip) anchor to it. */
	public var winX:Single = 0;
	public var winY:Single = 0;
	/** Invisible chrome (footer, padding) that may hang past the far screen edge; set by the window wrapper. */
	public var overhangX:Single = 0;
	public var overhangY:Single = 0;
	/** Runtime widget wrapper measures the visible allocation; tool windows retain the legacy clamp. */
	public var contentLeadX:Single=0;
	public var contentLeadY:Single=0;
	public var contentWidth:Single=0;
	public var contentHeight:Single=0;
	/** Draw-only expansion around an Aura face; persisted x/y keep their legacy anchor. */
	public var visualOffsetX:Single = 0;
	public var visualOffsetY:Single = 0;
	public function setVisualOffset(left:Single, top:Single):Void {
		if (Math.abs(left - visualOffsetX) > 0.01 || Math.abs(top - visualOffsetY) > 0.01) posDirty = true;
		visualOffsetX = left;
		visualOffsetY = top;
	}

	public function captureSize(w:FloatRef, h:FloatRef):Void {
		if (w != null && h != null && winW > 0 && winH > 0) {
			if (Math.abs(winW - w.get()) > 1 || Math.abs(winH - h.get()) > 1)
				SettingsStore.markPresentationDirty();
			w.set(winW);
			h.set(winH);
		}
	}

	static inline var BODY_CHILD_ID:String = "##hm_body";
	static inline var GRIP_ID:String = "##hm_grip";
	static inline var CLOSE_ID:String = "##hm_x";

	var dragSun:Bool = false;
	var didDrag:Bool = false;
	var dragOffX:Single = 0;
	var dragOffY:Single = 0;
	var expandW:Single = 280;
	var expandH:Single = 200;
	var bodyChild:Bool = false;
	/** Child flags for the body scope (HUD widgets pad so the strip cannot clip their art). */
	var bodyChildFlags:Int = 0;
	/** True only when the matching ImGui.begin() for this panel succeeded. */
	var windowBegan:Bool = false;
	/** Set by beginPanel: editors use the native F6 bar, so beginBody skips the strip. */
	var nativeTitle:Bool = false;
	var stylePushed:Bool = false;
	/** Config panels may scroll; overlays keep NoScrollbar on the body child. */
	var bodyScroll:Bool = false;
	static var endStack:Array<HudChrome> = [];

	public var defaultX(default,null):Single;
	public var defaultY(default,null):Single;
	public var lastCaptionText:String="";
	public function new(x0:Single = 40, y0:Single = 40) {
		defaultX=x0; defaultY=y0;
		x.set(x0);
		y.set(y0);
	}

	public static function of(id:String):HudChrome {
		if (id == null || id.length == 0)
			id = "panel";
		if (!pool.exists(id)) {
			var c = new HudChrome();
			c.bindPos = false;
			pool.set(id, c);
		}
		return pool.get(id);
	}

	/** HUD overlays: never dock, never write imgui.ini geometry. */
	public static inline var HUD_BASE:Int = ImGuiWindowFlags.NoDocking | ImGuiWindowFlags.NoSavedSettings;

	public static function panelFlags(extra:Int = 0):Int {
		return CursorCaptureFix.windowFlags(ImGuiWindowFlags.NoTitleBar | ImGuiWindowFlags.NoCollapse | HUD_BASE | extra);
	}

	/** Child that must not scroll (screen-space draw lists clip when the parent scrolls). */
	public static inline var CHILD_NO_SCROLL:Int = ImGuiWindowFlags.NoScrollWithMouse;

	/** Always pairs beginChild/endChild; swallows draw throws so the stack stays balanced. */
	public static function safeChild(id:String, size:ImVec2, flags:Int, draw:Void->Void, childFlags:Int = 0):Void {
		UiScope.child(id, size, draw, childFlags, flags);
	}

	public static function beginPanel(name:String, ?open:BoolRef, caption:String = "", extraFlags:Int = 0, ?chrome:HudChrome,
			keepClicks:Bool = false, scrollBody:Bool = true):Bool {
		var c = chrome != null ? chrome : of(name);
		c.windowBegan = false;
		c.closeBodyChild();
		var base = ImGuiWindowFlags.NoCollapse | extraFlags;
		var flags = keepClicks ? c.windowFlagsKeepClicks(base) : c.windowFlags(base);
		c.applyPos();
		c.nativeTitle = true;
		ImGui.pushStyleVar(ImGuiStyleVar.WindowTitleAlign, ImGui.vec2(0.5, 0.5));
		UiChrome.pushCelShade();
		c.stylePushed = true;
		// `###name` keeps the original ImGui ID while the bar shows the caption.
		var label = (caption != null && caption.length > 0) ? caption + "###" + name : name;
		var shown = ImGui.begin(label, open, flags);
		c.windowBegan = true;
		endStack.push(c);
		if (!shown)
			return false;
		var ws = ImGui.getWindowSize();
		c.winW = ws.x;
		c.winH = ws.y;
		if (c.bindPos)
			c.capturePos();
		var onClose:Void->Void = null;
		if (open != null)
			onClose = function() {
				open.set(false);
			};
		return c.beginBody(onClose, null, caption, scrollBody);
	}

	/** Every executed Begin needs End, even when its body is clipped. */
	public static function endOverlayWindow(began:Bool, ?chrome:HudChrome):Void {
		if (chrome != null)
			chrome.closeBodyChild();
		ImGui.end();
	}

	public static inline function panelDepth():Int {
		return endStack.length;
	}

	/**
	 * Draw guards call this after a throw: closes every panel opened since `depth`
	 * so a failing module cannot leave its window open for the next one to draw into.
	 */
	public static function unwindPanels(depth:Int):Void {
		if (depth < 0)
			depth = 0;
		while (endStack.length > depth) {
			try
				endPanel()
			catch (_:Dynamic) {}
		}
	}

	public static function endPanel():Void {
		if (endStack.length == 0)
			return;
		var c = endStack.pop();
		if (c != null) {
			c.closeBodyChild();
			if (c.windowBegan)
				ImGui.end();
			c.windowBegan = false;
			c.nativeTitle = false;
			if (c.stylePushed) {
				UiChrome.popCelShade();
				ImGui.popStyleVar();
				c.stylePushed = false;
			}
		}
	}

	public function isLocked():Bool {
		return locked.get();
	}

	public function isTransparent():Bool {
		return transparent.get();
	}

	/** 0.2-1 multiplier for the opacity setting. */
	public inline function opacityFactor():Single {
		return Math.max(0.2, Math.min(1, opacity.get() / 100));
	}

	public function isCollapsed():Bool {
		return collapsed.get();
	}

	public function takeExpandDirty():Bool {
		if (!expandSizeDirty)
			return false;
		expandSizeDirty = false;
		return true;
	}

	public function windowFlags(base:Int):Int {
		var f = CursorCaptureFix.windowFlags(base | ImGuiWindowFlags.NoCollapse | HUD_BASE);
		// Runtime HUD geometry is owned by the sun drag and the explicit corner
		// grip. Native ImGui move/resize exposes invisible hit zones on every edge,
		// which is especially confusing when the window background is transparent.
		if (bindPos)
			f |= ImGuiWindowFlags.NoMove | ImGuiWindowFlags.NoResize;
		if (isLocked() && !isCollapsed())
			f |= ImGuiWindowFlags.NoMove | ImGuiWindowFlags.NoResize | ImGuiWindowFlags.NoMouseInputs;
		if (isTransparent())
			f |= ImGuiWindowFlags.NoBackground;
		return f;
	}

	/** Lock move/resize but keep hit-testing (art buttons that must stay clickable). */
	public function windowFlagsKeepClicks(base:Int):Int {
		var f = CursorCaptureFix.windowFlags(base | ImGuiWindowFlags.NoCollapse | HUD_BASE);
		if (bindPos)
			f |= ImGuiWindowFlags.NoMove | ImGuiWindowFlags.NoResize;
		if (isLocked() && !isCollapsed())
			f |= ImGuiWindowFlags.NoMove | ImGuiWindowFlags.NoResize;
		if (isTransparent())
			f |= ImGuiWindowFlags.NoBackground;
		return f;
	}

	public function applyPos():Void {
		if (!CursorCaptureFix.cursorFree) {
			dragSun = false;
			didDrag = false;
			activeResizeId = null;
			activeSurfaceDragId = null;
		}
		// A locked HUD is an anchored HUD. Reassert the saved position every frame
		// so an ImGui window instance left over from another character/profile can
		// never donate its transient coordinates to the locked layout.
		if (bindPos) {
			clampToViewport();
			ImGui.setNextWindowPos(ImGui.vec2(HUDVisualBounds.hostCoordinate(screenX, visualOffsetX),
				HUDVisualBounds.hostCoordinate(screenY, visualOffsetY)), ImGuiCond.Always);
			posDirty = false;
		}
		if (collapsed.get())
			ImGui.setNextWindowSize(ImGui.vec2(SUN + CLOSE + 18, STRIP + 6), ImGuiCond.Always);
		else if (expandSizeDirty && !bindPos) {
			ImGui.setNextWindowSize(ImGui.vec2(expandW, expandH), ImGuiCond.Always);
			expandSizeDirty = false;
		}
	}

	/** Keep overlays on-screen after resolution / multi-monitor moves. Safe before ImGui init. */
	public function clampToViewport():Void {
  if(!bindPos) return;
  // The game client extent is observed once, not inferred from the viewport's center.
  try {
   var vp=ImGui.getMainViewport();
   if(vp!=null) { var center=ImGui.ImGuiViewport_GetCenter(vp); originX=center.x-viewportWidth*0.5; originY=center.y-viewportHeight*0.5; }
  } catch(_:Dynamic) {}
  if(positionEpoch!=viewportEpoch) {
   dragSun=false; didDrag=false; activeResizeId=null; activeSurfaceDragId=null;
   positionEpoch=viewportEpoch; posDirty=true;
  }
  if(referenceWidth<320 || referenceHeight<240) { referenceWidth=viewportWidth; referenceHeight=viewportHeight; }
  screenX=originX+projectedX();
  screenY=originY+projectedY();
 }

 /** Read-only projection for drafts, including widgets that have never drawn. */
 public inline function projectedX():Float return projectX(x.get(),referenceWidth);
 public inline function projectedY():Float return projectY(y.get(),referenceHeight);

 function projectX(value:Float,reference:Float):Float return contentWidth>0 && !collapsed.get()
  ? HudCoordinates.projectContent(value,reference,viewportWidth,contentWidth,visualOffsetX,contentLeadX)
  : HudCoordinates.project(value,reference,viewportWidth,winW,visualOffsetX,overhangX);
 function projectY(value:Float,reference:Float):Float return contentHeight>0 && !collapsed.get()
  ? HudCoordinates.projectContent(value,reference,viewportHeight,contentHeight,visualOffsetY,contentLeadY)
  : HudCoordinates.project(value,reference,viewportHeight,winH,visualOffsetY,overhangY);

 /**
  * Window position kept inside the exact bounds the locked projection uses, so a spot reached by dragging can
  * never be moved by locking. Unbound chromes (editors) pass through unchanged.
  */
 function clampDrag(nx:Float,ny:Float):ImVec2 {
  if(!bindPos) return ImGui.vec2(nx,ny);
  if(AlignmentGrid.snap.get()) {
   var snapped=HudEditing.drag(this,nx,ny);
   nx=snapped.x; ny=snapped.y;
  }
  var ax=HUDVisualBounds.anchorCoordinate(nx,visualOffsetX)-originX;
  var ay=HUDVisualBounds.anchorCoordinate(ny,visualOffsetY)-originY;
  var cx=projectX(ax,0);
  var cy=projectY(ay,0);
  return ImGui.vec2(HUDVisualBounds.hostCoordinate(cx+originX,visualOffsetX),HUDVisualBounds.hostCoordinate(cy+originY,visualOffsetY));
 }

 /** Native/ImGui automatic movement is not a user layout edit. Custom drags commit explicitly. */
 public function capturePos():Void {}

	public function drawToggles(id:String):Bool {
		var changed = false;
		var chip = ImGui.vec2(0, 28);
		if (UiChrome.toggleChip("Lock##" + id, locked, chip))
			changed = true;
		ImGui.sameLine(0, 6);
		if (UiChrome.toggleChip("Transparent##" + id, transparent, chip))
			changed = true;
		if (changed)
			SettingsStore.markPresentationDirty();
		return changed;
	}

	/**
	 * One "Position" row for a propertyGrid: exact X / Y entry in pixels. Type a value or use the step
	 * arrows (Ctrl = 10 px). Writes the same x/y the drag grip writes, so locked and unlocked overlays
	 * both move. Chromes that do not bind position (config panels) draw nothing.
	 * `id` must be unique per call site; it scopes the two ImGui item ids.
	 */
	public function drawPositionRow(id:String):Bool {
		if (!bindPos)
			return false;
		var changed = false;
		UiLayout.propertyRow(Localization.text("Position"), function() {
			UiLayout.inlinePair(
				"##" + id + "_pos",
				function(_:Single) {
					if (positionField("##" + id + "_posx", "X  %.1f", x, true))
						changed = true;
				},
				function(_:Single) {
					if (positionField("##" + id + "_posy", "Y  %.1f", y, false))
						changed = true;
				}
			);
		}, "Exact screen position in pixels. Type a value or use the arrows; hold Ctrl for 10 px steps.");
		UiLayout.propertyRow(Localization.text("Recover"),function() {
			var labels=["Locate","Center","Reset","Expand"];
			var count=isCollapsed()?4:3;
			var available=ImGui.getContentRegionAvail().x;
			for(i in 0...count) {
				var label=Localization.text(labels[i]);
				if(i>0 && ImGui.getContentRegionAvail().x>0 && ImGui.getItemRectMax().x-ImGui.getCursorScreenPos().x+ImGui.calcTextSize(label).x+28<available)
					ImGui.sameLine(0,4);
				if(UiChrome.ghostButton(label+"##recover_"+id+"_"+i)) {
					HudEditing.recover(this,i);
					if(i!=0) changed=true;
				}
			}
		});
		return changed;
	}

	function positionField(label:String, format:String, ref:FloatRef, horizontal:Bool):Bool {
		var before=ref.get();
		if (!ImGui.inputFloat(label, ref, 1, 10, format))
			return false;
		// Keep a typed value on screen; applyPos would otherwise snap an out-of-range one to a default.
		var extent = viewportExtent();
		var limit = horizontal ? extent.x - Math.max(40, winW - overhangX) : extent.y - Math.max(40, winH - overhangY);
		var value = ref.get();
		ref.set(before);
		HudEditing.record(this,horizontal ? "Position X" : "Position Y",true);
		if (!Math.isFinite(value))
			value = 0;
		value=Math.max(0,Math.min(limit,value));
  var otherX=x.get()*(referenceWidth>=320 ? viewportWidth/referenceWidth : 1);
  var otherY=y.get()*(referenceHeight>=240 ? viewportHeight/referenceHeight : 1);
  x.set(horizontal ? value : otherX); y.set(horizontal ? otherY : value);
  referenceWidth=viewportWidth; referenceHeight=viewportHeight;
		posDirty = true;
		SettingsStore.markPresentationDirty();
		return true;
	}

	/** Main viewport size, or 1920x1080 before ImGui has presented. Called on edits only. */
	static function viewportExtent():ImVec2 return ImGui.vec2(viewportWidth,viewportHeight);

	/** Standard editor prefix for every independently movable HUD window. */
	public function drawWindowSettings(hidden:BoolRef, id:String):Bool {
		var changed = false;
		UiLayout.propertyGrid("##" + id + "_window_settings", function() {
			UiLayout.propertyRow(Localization.text("Window"),function() {
				if(HudControls.window(id,hidden,this)) changed=true;
			});
			UiLayout.propertyRow(Localization.text("Opacity"), function() {
				if (NumberField.draw("##" + id + "_opacity", opacity, 20, 100, "%.0f%%"))
					changed = true;
			}, "Fades the window backdrop. Text stays readable.");
			if (drawPositionRow(id + "_win"))
				changed = true;
		});
		if (changed)
			SettingsStore.markPresentationDirty();
		return changed;
	}

	/**
	 * Thin title: grip (collapse / drag) + optional leading + caption + X.
	 * Transparent mode reuses the same grip and reserved title space.
	 * Returns false when collapsed or just closed.
	 */
	public function drawTitleTools(?onClose:Void->Void, ?drawLeading:Void->Void, ?caption:String):Bool {
		var showBody = !collapsed.get();

		var saved = ImGui.getCursorPos();
		var wp = ImGui.getWindowPos();
		var ws = ImGui.getWindowSize();
		if(bindPos) { winW=ws.x; winH=ws.y; HudEditing.note(this,caption); }
		var dl = ImGui.getWindowDrawList();
		var theme = ThemePalette.current();

		if (!isTransparent()) {
			WindowEffects.dropShadow(dl, wp.x, wp.y, wp.x + ws.x, wp.y + ws.y, 6.0, 0.22);

			var a = ThemePalette.panelAlpha();
			var topCol = ImGui.colorConvertFloat4ToU32(ImGui.vec4(
				Math.min(1, theme.titleBg.x * 1.25 + 0.04),
				Math.min(1, theme.titleBg.y * 1.25 + 0.04),
				Math.min(1, theme.titleBg.z * 1.2 + 0.04), a));
			var bottomCol = ImGui.colorConvertFloat4ToU32(ImGui.vec4(theme.titleBg.x, theme.titleBg.y, theme.titleBg.z, a));
			WindowEffects.gradientHeader(dl, wp.x, wp.y, ws.x, STRIP + 2, topCol, bottomCol);

			var accentCol = ImGui.colorConvertFloat4ToU32(theme.accent);
			ImGui.ImDrawList_AddLine(dl, ImGui.vec2(wp.x + 4, wp.y + STRIP + 1),
				ImGui.vec2(wp.x + ws.x - 4, wp.y + STRIP + 1), accentCol, 1);
		}

		var sunX:Single = wp.x + 3;
		var sunY:Single = wp.y + ((STRIP + 2) - SUN) * 0.5;
		if (!isLocked()) {
			// The whole title strip is the conventional move target. A click only
			// collapses when it lands on the sun-sized leading region.
			var dragW:Single = Math.max(SUN, ws.x - (onClose != null && !isTransparent() ? CLOSE + 8 : 4));
			pollSunGrip(wp.x + 2, wp.y + 1, dragW, STRIP + 1, SUN + 1);
		}
		var minimalStrip = isTransparent() && !isLocked() && CursorCaptureFix.cursorFree;
		if (minimalStrip) {
			// Read the existing grip before any other item can replace it.
			var active = ImGui.isItemActive();
			var alpha:Single = active ? 0.75 : ImGui.isItemHovered() ? 0.55 : 0.30;
			var bg = theme.titleBg;
			ImGui.ImDrawList_AddRectFilled(dl, ImGui.vec2(wp.x + 2, wp.y + 1),
				ImGui.vec2(wp.x + ws.x - 2, wp.y + STRIP + 1),
				ImGui.colorConvertFloat4ToU32(ImGui.vec4(bg.x, bg.y, bg.z, alpha)), 3);
			ImGui.ImDrawList_AddLine(dl, ImGui.vec2(wp.x + 4, wp.y + STRIP),
				ImGui.vec2(wp.x + ws.x - 4, wp.y + STRIP), ImGui.colorConvertFloat4ToU32(theme.accent), active ? 2 : 1);
		}
		if (!isTransparent() || minimalStrip) {
			var gripCol = ImGui.colorConvertFloat4ToU32(theme.text);
			for (i in 0...3)
				ImGui.ImDrawList_AddCircleFilled(dl, ImGui.vec2(sunX + 3 + i * 4, sunY + SUN * 0.5), 1, gripCol, 8);
		}

		// Keep the close button and its hit target exclusive to opaque windows.
		var closeHit = false;
		if (onClose != null && !isTransparent()) {
			var closeX:Single = wp.x + ws.x - CLOSE - 4;
			var closeY:Single = wp.y + ((STRIP + 2) - CLOSE) * 0.5;
			if (!isLocked())
				closeHit = pollCloseButton(closeX, closeY);
			drawCloseGlyph(closeX, closeY);
		}

		ImGui.setCursorPos(saved);
		if (closeHit) {
			onClose();
			return false;
		}

		if (!showBody) {
			ImGui.dummy(ImGui.vec2(SUN + CLOSE + 12, STRIP));
			return false;
		}

		var start = ImGui.getCursorPos();
		if (!isTransparent() && drawLeading != null) {
			ImGui.setCursorScreenPos(ImGui.vec2(wp.x + SUN + 8, wp.y + 2));
			drawLeading();
		}
		if ((!isTransparent() || minimalStrip) && caption != null && caption.length > 0) {
			var ts = ImGui.calcTextSize(caption);
			var titleX:Single = wp.x + (ws.x - ts.x) * 0.5;
			var titleY:Single = wp.y + ((STRIP + 2) - ts.y) * 0.5;
			var textCol = ImGui.colorConvertFloat4ToU32(theme.text);
			if (ts.x + 2 * (SUN + 4) <= ws.x && (!minimalStrip || ts.y <= STRIP))
				ImGui.ImDrawList_AddText_Vec2(dl, ImGui.vec2(titleX, titleY), textCol, caption);
		}
		ImGui.setCursorPos(start);
		ImGui.dummy(ImGui.vec2(0, STRIP));
		ImGui.setCursorPos(ImGui.vec2(start.x, start.y + STRIP + 2));
		return true;
	}

	var lastOnClose:Void->Void = null;
	var lastCaption:String = null;
	/** Owner-supplied context-menu entries (Open Builder, Hide, per-widget actions). */
	public var extraMenu:Void->Void = null;

	/** Title strip then a body child so a window scrollbar cannot cover the X. */
	public function beginBody(?onClose:Void->Void, ?drawLeading:Void->Void, ?caption:String, scrollBody:Bool = false, bodyFlags:Int = 0,
			bodyChildFlags:Int = 0, bottomReserve:Single = 0):Bool {
		closeBodyChild();
		bodyScroll = scrollBody;
		this.bodyChildFlags = bodyChildFlags;
		lastOnClose = onClose;
		lastCaption = caption;
		drawContextMenu(onClose, caption);
		if (nativeTitle) {
			// Editors already have the native bar; only the body child is ours.
			if (collapsed.get())
				return false;
			if (drawLeading != null)
				drawLeading();
			openBodyChild(bodyFlags, bottomReserve);
			return true;
		}
		if (!drawTitleTools(onClose, drawLeading, caption))
			return false;
		openBodyChild(bodyFlags, bottomReserve);
		return true;
	}

	public function drawContextMenu(?onClose:Void->Void, ?caption:String):Void {
		if (!CursorCaptureFix.cursorFree) return;
		var popupFlags=1 | (itemContextMenus ? imgui.Enums.ImGuiPopupFlags.NoOpenOverItems : 0);
		if (ImGui.beginPopupContextWindow(null, popupFlags)) {
			var title = caption != null ? caption : "Window Controls";
			ImGui.separatorText('$title');

			if (ImGui.checkbox(Localization.label("Lock Window##ctx_lock"), locked)) {
				SettingsStore.markPresentationDirty();
				ToastManager.info(locked.get() ? '$title locked' : '$title unlocked');
			}
			if (ImGui.checkbox(Localization.label("Transparent Window##ctx_trans"), transparent)) {
				SettingsStore.markPresentationDirty();
			}
			if (ImGui.checkbox(Localization.label("Collapse Window##ctx_col"), collapsed)) {
				SettingsStore.markPresentationDirty();
			}

			ImGui.separator();
			if (ImGui.menuItem(Localization.label("Reset Position##ctx_rst"))) {
				HudEditing.recover(this,2);
				ToastManager.info('$title position reset');
			}

			if (extraMenu != null) {
				ImGui.separator();
				extraMenu();
			}

			if (onClose != null) {
				ImGui.separator();
				if (ImGui.menuItem(Localization.label("Close Window##ctx_cls"), "Esc")) {
					onClose();
					ToastManager.info('$title closed');
				}
			}

			ImGui.endPopup();
		}
	}

	public function openBodyChild(extraFlags:Int = 0, bottomReserve:Single = 0):Void {
		if (bodyChild)
			return;
		var flags = ImGuiWindowFlags.NoBackground | ImGuiWindowFlags.NoScrollbar;
		if (bodyScroll)
			flags = ImGuiWindowFlags.NoBackground;
		flags = CursorCaptureFix.windowFlags(flags | extraFlags);
		ImGui.pushStyleColor(ImGuiCol.ChildBg, ImGui.vec4(0, 0, 0, 0));
		// A reserved footer keeps child hit-testing away from parent resize controls.
		var childH:Single = bottomReserve > 0 ? -bottomReserve : 0;
		ImGui.beginChild(BODY_CHILD_ID, ImGui.vec2(0, childH), bodyChildFlags, flags);
		ImGui.popStyleColor();
		bodyChild = true;
		drawContextMenu(lastOnClose, lastCaption);
	}

	public function closeBodyChild():Void {
		if (!bodyChild)
			return;
		ImGui.endChild();
		bodyChild = false;
	}

	/**
	 * The sole resize affordance for runtime HUD windows. Call only after the
	 * body child has closed, with footer space reserved outside its hit-test area.
	 * Ending a child scope alone does not remove its hover rectangle.
	 *
	 * Width/height are outer-window units. Owners that persist content units
	 * (HUDWidgetWindow) translate them in the callback.
	 */
	public function drawResizeCorner(id:String, enabled:Bool, minW:Single, minH:Single,
			maxW:Single, maxH:Single, ?onResize:Single->Single->Void, gripInset:Single = 0):Void {
		if (!CursorCaptureFix.cursorFree) {
			if (activeResizeId == id)
				activeResizeId = null;
			return;
		}
		if (!enabled || isCollapsed()) {
			if (activeResizeId == id) activeResizeId = null;
			return;
		}
		if (id == null || id.length == 0)
			id = "hud";

		var wp = ImGui.getWindowPos();
		var ws = ImGui.getWindowSize();
		if (wp == null || ws == null)
			return;
		var hit:Single = RESIZE_GRIP;
		// Padded parents can inset the grip so its entire hit box remains unclipped.
		var px:Single = wp.x + ws.x - hit - gripInset;
		var py:Single = wp.y + ws.y - hit - gripInset;
		ImGui.setCursorScreenPos(ImGui.vec2(px, py));
		ImGui.invisibleButton("##hm_resize_" + id, ImGui.vec2(hit, hit), ImGuiButtonFlags.AllowOverlap);
		var hovered = ImGui.isItemHovered();
		var active = ImGui.isItemActive();
		var drawW = ws.x;
		var drawH = ws.y;
		if (active) {
			var mouse = ImGui.getMousePos();
			if (activeResizeId != id) {
				activeResizeId = id;
				resizeGrabX = ws.x - (mouse.x - wp.x);
				resizeGrabY = ws.y - (mouse.y - wp.y);
			}
			var nextW:Single = mouse.x - wp.x + resizeGrabX;
			var nextH:Single = mouse.y - wp.y + resizeGrabY;
			if (nextW < minW) nextW = minW;
			if (nextH < minH) nextH = minH;
			if (maxW > 0 && nextW > maxW) nextW = maxW;
			if (maxH > 0 && nextH > maxH) nextH = maxH;
			if (Math.abs(nextW - ws.x) > 0.5 || Math.abs(nextH - ws.y) > 0.5) {
				HudEditing.record(this,"Resize",true,true);
				ImGui.setWindowSize(ImGui.vec2(nextW, nextH));
				winW = nextW;
				winH = nextH;
				drawW = nextW;
				drawH = nextH;
				if (onResize != null)
					onResize(nextW, nextH);
			}
		}
		if (activeResizeId == id && ImGui.isMouseReleased(ImGuiMouseButton.Left)) {
			activeResizeId = null;
		}

		var dl = ImGui.getWindowDrawList();
		if (isTransparent()) {
			// A visible direction cue inside the existing hit target, including at rest.
			ResizeGrip.arrow(dl, px, py, hit, hovered || active);
			return;
		}
		var gripCol:Int = hovered || active ? 0xDDE8D7A0 : 0x88FFFFFF;
		ResizeGrip.draw(dl, wp.x + drawW - hit - gripInset, wp.y + drawH - hit - gripInset, hit, gripCol);
	}

	/**
	 * Transparent HUDs also allow dragging non-interactive artwork/background.
	 * Active controls and the resize corner retain priority.
	 */
	public function pollTransparentSurfaceDrag(id:String, enabled:Bool):Void {
		if (!CursorCaptureFix.cursorFree) {
			if (activeSurfaceDragId == id)
				activeSurfaceDragId = null;
			return;
		}
		if (!enabled || !isTransparent() || isCollapsed()) {
			if (activeSurfaceDragId == id) activeSurfaceDragId = null;
			return;
		}
		if (id == null || id.length == 0)
			id = "hud";
		var wp = ImGui.getWindowPos();
		var mouse = ImGui.getMousePos();
		if (activeSurfaceDragId == id) {
			if (ImGui.isMouseReleased(ImGuiMouseButton.Left) || !ImGui.isMouseDown(ImGuiMouseButton.Left)) {
				activeSurfaceDragId = null;
				return;
			}
			if(!ImGui.isMouseDragging(ImGuiMouseButton.Left,1)) return;
			var placed = clampDrag(mouse.x - surfaceGrabX, mouse.y - surfaceGrabY);
			HudEditing.record(this,"Move",true);
			setDisplayPosition(HUDVisualBounds.anchorCoordinate(placed.x,visualOffsetX),HUDVisualBounds.anchorCoordinate(placed.y,visualOffsetY));
			ImGui.setWindowPos(placed);
			SettingsStore.markPresentationDirty();
			return;
		}
		if (ImGui.isWindowHovered() && ImGui.isMouseClicked(ImGuiMouseButton.Left)
				&& !ImGui.isAnyItemActive()) {
			activeSurfaceDragId = id;
			surfaceGrabX = mouse.x - wp.x;
			surfaceGrabY = mouse.y - wp.y;
		}
	}

	function blitSun(px:Single, py:Single):Void {
		var dl = ImGui.getWindowDrawList();
		var tex = GameIcons.get(SUN_ID);
		if (tex == 0 && !sunRetryDone) {
			sunRetryDone = true;
			tex = GameIcons.retry(SUN_ID);
		}
		if (!GameIcons.draw(dl, tex, px, py, SUN)) {
			var cx:Single = px + SUN * 0.5;
			var cy:Single = py + SUN * 0.5;
			var col = ImGui.colorConvertFloat4ToU32(ImGui.vec4(0.98, 0.76, 0.12, 0.98));
			ImGui.ImDrawList_AddCircleFilled(dl, ImGui.vec2(cx, cy), 4.2, col, 16);
			for (i in 0...8) {
				var a = i * Math.PI / 4;
				ImGui.ImDrawList_AddLine(dl,
					ImGui.vec2(cx + Math.cos(a) * 5.4, cy + Math.sin(a) * 5.4),
					ImGui.vec2(cx + Math.cos(a) * 8.2, cy + Math.sin(a) * 8.2), col, 1.7);
			}
		}
	}

	function drawCloseGlyph(px:Single, py:Single):Void {
		var dl = ImGui.getWindowDrawList();
		var pad:Single = 3;
		var col = ImGui.colorConvertFloat4ToU32(ImGui.vec4(0.92, 0.78, 0.78, 0.95));
		ImGui.ImDrawList_AddLine(dl, ImGui.vec2(px + pad, py + pad),
			ImGui.vec2(px + CLOSE - pad, py + CLOSE - pad), col, 1.6);
		ImGui.ImDrawList_AddLine(dl, ImGui.vec2(px + CLOSE - pad, py + pad),
			ImGui.vec2(px + pad, py + CLOSE - pad), col, 1.6);
	}

	function pollCloseButton(px:Single, py:Single):Bool {
		if (!CursorCaptureFix.cursorFree)
			return false;
		ImGui.setCursorScreenPos(ImGui.vec2(px, py));
		return ImGui.invisibleButton(CLOSE_ID, ImGui.vec2(CLOSE, CLOSE));
	}

	/** Standalone launcher grip; shares HUD drag/collapse authority with the title icon. */
	public function drawLauncherGrip(px:Single, py:Single, hitSize:Single):Void {
		if (!isLocked())
			pollSunGrip(px, py, hitSize, hitSize, hitSize);
		var inset:Single = (hitSize - SUN) * 0.5;
		blitSun(px + inset, py + inset);
	}

	function pollSunGrip(px:Single, py:Single, hitW:Single = SUN,
			hitH:Single = SUN, collapseHitW:Single = SUN):Void {
		if (!CursorCaptureFix.cursorFree) {
			dragSun = false;
			didDrag = false;
			return;
		}
		ImGui.setCursorScreenPos(ImGui.vec2(px, py));
		ImGui.invisibleButton(GRIP_ID, ImGui.vec2(hitW, hitH), ImGuiButtonFlags.AllowOverlap);
		if (ImGui.isItemActive()) {
			var m = ImGui.getMousePos();
			if (!dragSun) {
				dragSun = true;
				didDrag = false;
				dragOffX = m.x - ImGui.getWindowPos().x;
				dragOffY = m.y - ImGui.getWindowPos().y;
			}
			if (ImGui.isMouseDragging(ImGuiMouseButton.Left, 4) && !isLocked()) {
				didDrag = true;
				var placed = clampDrag(m.x - dragOffX, m.y - dragOffY);
				HudEditing.record(this,"Move",true);
				setDisplayPosition(HUDVisualBounds.anchorCoordinate(placed.x,visualOffsetX),HUDVisualBounds.anchorCoordinate(placed.y,visualOffsetY));
				ImGui.setWindowPos(placed);
				SettingsStore.markPresentationDirty();
			}
		}
		if (ImGui.isItemDeactivated()) {
			var m = ImGui.getMousePos();
			var click = dragSun && !didDrag && m.x >= px && m.x <= px + collapseHitW
				&& m.y >= py && m.y <= py + hitH;
			dragSun = false;
			didDrag = false;
			if (click)
				toggleCollapsed();
		}
	}

	function toggleCollapsed():Void {
		if (!collapsed.get()) {
			try {
				var s = ImGui.getWindowSize();
				if (s != null && s.x > 40 && s.y > 20) {
					expandW = s.x;
					expandH = s.y;
				}
			} catch (_:Dynamic) {}
			collapsed.set(true);
		} else {
			collapsed.set(false);
			expandSizeDirty = true;
		}
		SettingsStore.markPresentationDirty();
	}
}
