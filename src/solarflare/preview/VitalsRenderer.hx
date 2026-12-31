package solarflare.preview;

import imgui.ImGui;
import solarflare.ui.HudFade;
import imgui.Structs.ImVec4;
import solarflare.resourcetracker.BarLook;
import solarflare.ui.PipShapes;
import solarflare.ui.VitalsConfig;

/**
 * Frozen vitals snapshot consumed by the shared renderer. Built from live caches
 * by the HUD shims or from PreviewState by the preview; the renderer never reads
 * HealthCache / PrayerCache itself (Segment 1.3 contract).
 */
class VitalSnap {
	public static inline var HP:Int = 0;
	public static inline var RAGE:Int = 1;
	public static inline var MANA:Int = 2;

	public var kind:Int = HP;
	public var valid:Bool = false;
	public var deadKnown:Bool = false;
	public var dead:Bool = false;
	public var tapped:Bool = false;
	public var current:Float = 0;
	public var max:Float = 1;
	public var ratio:Float = 0;
	public var shield:Float = 0;
	public var sparkValid:Bool = false;

	public function new() {}
}

/**
 * Shared vitals presentation helpers (Segment 1.3).
 *
 * The live `SolarFlarePanel.drawVital` family renders through here, and the
 * ResourceTracker Builder preview will too, so both draw identical pixels from
 * the same primitives (current/max/valid/shield/ratio/style/rect).
 *
 * Contract (docs/SOLARFLARE_MODDER_GUIDE.md §6.3):
 * - Never reads or writes HealthCache / PrayerCache / any live cache.
 * - Never touches persisted positions, visibility, or window geometry.
 * - No texture loading and no JSON processing; fixed `##`-free calls are fine
 *   because the helpers draw content cells, not interactive widgets.
 * - Balanced ImGui style stack: every push inside drawBar() is popped.
 */
class VitalsRenderer {
	public static var lastHealthDiagnostic:String = "";
	static function shieldRatio(snap:VitalSnap):Float return ShieldPolicy.ratio(snap.kind == VitalSnap.HP && snap.valid, snap.shield, snap.max);
	static function healthTint(snap:VitalSnap, intentional:ImVec4):ImVec4 {
		var confirmedDead = snap.deadKnown && snap.dead;
		var col = solarflare.ui.HealthColorPolicy.resolve(confirmedDead, snap.tapped,
			snap.valid ? ImGui.colorConvertFloat4ToU32(intentional) : null);
		lastHealthDiagnostic = solarflare.ui.HealthColorPolicy.source(confirmedDead, snap.tapped, snap.valid)
			+ (snap.valid ? " | health valid" : " | health unavailable: empty fill");
		return ImGui.colorConvertU32ToFloat4(col);
	}
	/** Look for the draw in flight; set by draw() so the style helpers need no extra parameter. */
	static var look:BarLook = null;

	public static function draw(snap:VitalSnap, style:Int, w:Single, h:Single, vertical:Bool, thesdRight:Bool = false,
			barLook:BarLook = null):Void {
		look = barLook;
		drawStyle(snap, style, w, h, vertical, thesdRight);
		look = null;
	}

	static function drawStyle(snap:VitalSnap, style:Int, w:Single, h:Single, vertical:Bool, thesdRight:Bool):Void {
		var useSegs = style == VitalsConfig.STYLE_BAR_2X50 || style == VitalsConfig.STYLE_BAR_2X10;
		if (useSegs) {
			drawValueSegments(snap, w, h, style, vertical);
		} else if (VitalsConfig.isPipStyle(style)) {
			drawPips(snap, w, h, style, vertical);
		} else if (VitalsConfig.isThesd(style)) {
			drawThesd(snap, w, h, thesdRight || style == VitalsConfig.STYLE_THESD_RIGHT);
		} else if (snap.kind == VitalSnap.HP) {
			if (style == VitalsConfig.STYLE_VERTICAL || (vertical && style == VitalsConfig.STYLE_BAR))
				drawVertical(snap, w, h);
			else if (style == VitalsConfig.STYLE_CRESCENT)
				drawCrescent(snap, w, h);
			else if (style == VitalsConfig.STYLE_HALF_DOME)
				drawHalfDome(snap, w, h);
			else if (style == VitalsConfig.STYLE_RING)
				drawRing(snap, w, h);
			else
				drawBar(snap, w, h);
		} else if (style == VitalsConfig.STYLE_VERTICAL || (vertical && style == VitalsConfig.STYLE_BAR)) {
			drawVertical(snap, w, h);
		} else if (style == VitalsConfig.STYLE_HALF_DOME && snap.kind == VitalSnap.RAGE) {
			drawHalfDome(snap, w, h);
		} else if (style == VitalsConfig.STYLE_CRESCENT || style == VitalsConfig.STYLE_HALF_DOME) {
			drawCrescent(snap, w, h);
		} else if (style == VitalsConfig.STYLE_RING) {
			drawRing(snap, w, h);
		} else {
			drawBar(snap, w, h);
		}
	}

	/** Primary fill tint per resource, mirrored from the live vitals palette. */
	static function fillColor(snap:VitalSnap):ImVec4 {
		var custom = look != null ? look.userFill() : null;
		if (custom != null)
			return snap.kind == VitalSnap.HP ? healthTint(snap, custom) : custom;
		if (snap.kind == VitalSnap.RAGE)
			return ImGui.vec4(0.88, 0.38, 0.12, 1);
		if (snap.kind == VitalSnap.MANA)
			return snap.sparkValid
				? ImGui.vec4(0.45, 0.72, 0.98, 1)
				: ImGui.vec4(0.28, 0.48, 0.92, 1);
		return healthTint(snap, ImGui.vec4(0.28, 0.82, 0.42, 1));
	}

	static function label(snap:VitalSnap):String {
		if (snap.kind == VitalSnap.RAGE)
			return "Rage";
		if (snap.kind == VitalSnap.MANA)
			return snap.sparkValid ? "Spark" : "Mana";
		return "HP";
	}

	/** Full overlay text while the resource has data (`642 / 642 (+50)`). */
	static function overlayValid(snap:VitalSnap):String {
		var cur = Std.string(Std.int(snap.current));
		var cap = Std.string(Std.int(snap.max));
		var base = cur + " / " + cap;
		if (snap.kind == VitalSnap.HP) {
			var s = Std.int(snap.shield);
			if (s > 0)
				base += " (+" + Std.string(s) + ")";
		}
		return base;
	}

	/** Full overlay text while the resource has no data (`HP --`). */
	static function overlayInvalid(snap:VitalSnap):String {
		if (snap.kind == VitalSnap.HP)
			return "HP --";
		if (snap.kind == VitalSnap.RAGE)
			return "Rage --";
		return label(snap) + " --";
	}

	/** Compact cell text while the resource has data (`428`, `428 +50`). */
	static function compactValid(snap:VitalSnap):String {
		if (snap.kind == VitalSnap.HP && snap.shield > 0.5)
			return Std.string(Std.int(snap.current)) + " +" + Std.string(Std.int(snap.shield));
		return Std.string(Std.int(snap.current));
	}

	/** Compact cell text while the resource has no data (`HP`, `Rage`, `Mana`). */
	static function compactInvalid(snap:VitalSnap):String {
		if (snap.kind == VitalSnap.HP)
			return "HP";
		if (snap.kind == VitalSnap.RAGE)
			return "Rage";
		return label(snap);
	}

	static function dimColor():ImVec4 {
		return ImGui.vec4(0.12, 0.14, 0.13, 0.95);
	}

	/**
	 * Classic horizontal bar. Drawn via raw ImDrawList calls (VitalsConfig.HorizontalBarGauge),
	 * same as every other vitals style here — not ImGui.progressBar's style-color-stack path,
	 * which depends on the native ImGuiCol table lining up and was rendering the HP bar as
	 * ImGui's default frame color (gray/slate) instead of the intended tint.
	 */
	static function drawBar(snap:VitalSnap, w:Single, h:Single):Void {
		var overlay = snap.valid ? overlayValid(snap) : overlayInvalid(snap);
		var fraction:Single = snap.valid ? snap.ratio : (0.0 : Single);
		var main:ImVec4;
		var custom = look != null ? look.userFill() : null;
		if (custom != null) {
			main = snap.kind == VitalSnap.HP ? healthTint(snap, custom) : custom;
		} else if (snap.kind == VitalSnap.HP) {
			main = healthTint(snap, ImGui.vec4(0.22, 0.72, 0.38, 1));
		} else if (snap.kind == VitalSnap.RAGE) {
			main = ImGui.vec4(0.88, 0.38, 0.12, 1);
		} else {
			main = ImGui.vec4(0.28, 0.48, 0.92, 1);
		}
		var origin = ImGui.getCursorScreenPos();
		var dl = ImGui.getWindowDrawList();
		if (look != null)
			look.paint(dl, origin.x, origin.y, w, h, fraction, main, false, barText(snap, overlay), shieldRatio(snap), isLow(snap));
		else
			solarflare.ui.VitalsConfig.HorizontalBarGauge.draw(dl, origin.x, origin.y, w, h, fraction, main, overlay, shieldRatio(snap));
		ImGui.dummy(ImGui.vec2(w, h));
	}

	/** Label for a look-styled bar: the look's text mode over the style's automatic text. */
	static function barText(snap:VitalSnap, auto:String):String {
		if (look == null)
			return auto;
		return switch (look.textMode.get()) {
			case BarLook.TEXT_NONE: "";
			case BarLook.TEXT_VALUE: snap.valid ? compactValid(snap) : auto;
			case BarLook.TEXT_PERCENT: snap.valid ? percentText(snap) : auto;
			case BarLook.TEXT_BOTH: snap.valid ? compactValid(snap) + "  " + percentText(snap) : auto;
			default: auto;
		};
	}

	static function percentText(snap:VitalSnap):String return Std.string(Std.int(snap.ratio * 100 + 0.5)) + "%";

	/** Low-health pulse: living Health bars only, never on unknown or dead/tapped data. */
	static function isLow(snap:VitalSnap):Bool {
		return look != null && snap.kind == VitalSnap.HP && look.lowPulse.get() && snap.valid
			&& !(snap.deadKnown && snap.dead) && !snap.tapped && snap.ratio < look.lowPercent.get() / 100;
	}

	/** Rage uses three ten-point blocks or two percentage halves. */
	static function drawValueSegments(snap:VitalSnap, w:Single, h:Single, style:Int, vertical:Bool):Void {
		var rage = snap.kind == VitalSnap.RAGE;
		var segs = rage && style == VitalsConfig.STYLE_BAR_2X10 ? 3 : 2;
		var perSeg:Float = style == VitalsConfig.STYLE_BAR_2X50 ? 50 : 10;
		var value:Single = snap.valid ? (rage && style == VitalsConfig.STYLE_BAR_2X50 ? snap.ratio * 100 : snap.current) : 0;
		var text = snap.valid ? overlayValid(snap) : compactInvalid(snap);
		if (rage) {
			var span = segs * 4 + (segs - 1) * PipShapes.GAP;
			if (!segmentLabelFits(text, vertical, w, h, span)) {
				text = snap.valid ? compactValid(snap) : "--";
				if (!segmentLabelFits(text, vertical, w, h, span)) text = "";
			}
		}
		PipShapes.drawValueSegments(w, h, segs, value, perSeg, vertical, text, fillColor(snap), dimColor(), shieldRatio(snap));
	}

	static function segmentLabelFits(text:String, vertical:Bool, w:Single, h:Single, span:Float):Bool {
		var size = ImGui.calcTextSize(text);
		return vertical
			? size.x <= w && Math.max(PipShapes.LABEL_H, size.y + 2) + span <= h
			: size.y <= h && Math.max(PipShapes.LABEL_W, size.x + 6) + span <= w;
	}

	/** Pip blocks (Diamond / Circle / Hex / Ring pips). */
	static function drawPips(snap:VitalSnap, w:Single, h:Single, style:Int, vertical:Bool):Void {
		var ratio:Single = snap.valid ? snap.ratio : 0;
		var text = snap.valid ? compactValid(snap) : compactInvalid(snap);
		PipShapes.drawRatio(w, h, PipShapes.SLOTS, ratio, vertical, VitalsConfig.pipShapeOf(style), text,
			fillColor(snap), dimColor(), shieldRatio(snap));
	}

	static function drawVertical(snap:VitalSnap, w:Single, h:Single):Void {
		var origin = ImGui.getCursorScreenPos();
		var dl = ImGui.getWindowDrawList();
		var ratio:Single = snap.valid ? snap.ratio : 0;
		var text = snap.valid ? compactValid(snap) : compactInvalid(snap);
		var col = snap.kind == VitalSnap.HP ? healthTint(snap, ImGui.vec4(0.22, 0.72, 0.38, 1)) : fillColor(snap);
		var custom = look != null ? look.userFill() : null;
		if (custom != null)
			col = fillColor(snap);
		if (look != null)
			look.paint(dl, origin.x, origin.y, w, h, ratio, col, true, barText(snap, text), shieldRatio(snap), isLow(snap));
		else
			VerticalBarGauge.draw(dl, origin.x, origin.y, w, h, ratio, col, text, shieldRatio(snap));
		ImGui.dummy(ImGui.vec2(w, h));
	}

	static function drawThesd(snap:VitalSnap, w:Single, h:Single, flip:Bool):Void {
		var origin = ImGui.getCursorScreenPos();
		var dl = ImGui.getWindowDrawList();
		var ratio:Single = snap.valid ? snap.ratio : 0;
		var text = snap.valid ? overlayValid(snap) : overlayInvalid(snap);
		var col = ImGui.vec4(0.28, 0.82, 0.42, 1);
		if (snap.kind == VitalSnap.HP) {
			col = healthTint(snap, ImGui.vec4(0.82, 0.22, 0.20, 1));

		} else if (snap.kind == VitalSnap.RAGE) {
			col = ImGui.vec4(0.92, 0.72, 0.18, 1);
		} else {
			col = snap.sparkValid
				? ImGui.vec4(0.45, 0.72, 0.98, 1)
				: ImGui.vec4(0.22, 0.42, 0.92, 1);
		}
		if (look != null && look.userFill() != null)
			col = fillColor(snap);
		// Keep the arc caps and the separate value line inside the widget.
		var ts = ImGui.calcTextSize(text);
		if (ts.x > w) {
			text = snap.valid ? compactValid(snap) : "--";
			ts = ImGui.calcTextSize(text);
		}
		var show = h >= ts.y + 64;
		var arcH:Single = show ? h - ts.y - 2 : h;
		var inset:Single = Math.min(16, Math.max(4, arcH * 0.09));
		var line:Single = look != null && !look.arcAuto.get() ? look.arcThickness.get() : 0;
		var pulse:Single = 0;
		if (look != null && snap.valid && !(snap.deadKnown && snap.dead) && !snap.tapped && look.arcAlert(ratio))
			pulse = 0.5 + 0.5 * Math.sin(ImGui.getTime() * 4);
		// Multiply the existing HUD fade for just this arc, its shield and its label.
		var previous = HudFade.alpha;
		if (look != null) HudFade.alpha *= look.arcOpacity.get() / 100;
		try {
			ThesdGauge.draw(dl, origin.x + inset, origin.y + inset, w - inset * 2, arcH - inset * 2, ratio, col, "", flip, -1, null, shieldRatio(snap), line, pulse);
			if (show && ts.x <= w)
				ImGui.ImDrawList_AddText_Vec2(dl, ImGui.vec2(origin.x + (w - ts.x) * 0.5, origin.y + h - ts.y),
					ImGui.colorConvertFloat4ToU32(ImGui.vec4(1, 1, 1, 0.92)), text);
		} catch (error:Dynamic) {
			HudFade.alpha = previous;
			throw error;
		}
		HudFade.alpha = previous;
		ImGui.dummy(ImGui.vec2(w, h));
	}

	static function drawCrescent(snap:VitalSnap, w:Single, h:Single):Void {
		var origin = ImGui.getCursorScreenPos();
		var dl = ImGui.getWindowDrawList();
		var radius:Single = Math.min(w * 0.45, h * 0.45);
		if (radius < 14)
			radius = 14;
		var thickness:Single = Math.max(4, radius * 0.16);
		var cx:Single = origin.x + w * 0.5;
		var cy:Single = origin.y + h * 0.5;
		var ratio:Single = snap.valid ? snap.ratio : 0;
		var text = snap.valid ? compactValid(snap) : compactInvalid(snap);
		CrescentGauge.draw(dl, ImGui.vec2(cx, cy), radius, ratio, fillColor(snap), text, thickness, shieldRatio(snap));
		ImGui.dummy(ImGui.vec2(w, h));
	}

	static function drawHalfDome(snap:VitalSnap, w:Single, h:Single):Void {
		var origin = ImGui.getCursorScreenPos();
		var dl = ImGui.getWindowDrawList();
		var radius:Single = Math.min(w * 0.45, h * 0.55);
		if (radius < 14)
			radius = 14;
		var cx:Single = origin.x + w * 0.5;
		var cy:Single = origin.y + h * 0.62;
		var ratio:Single = snap.valid ? snap.ratio : 0;
		var text = snap.valid ? compactValid(snap) : compactInvalid(snap);
		HalfDomeGauge.draw(dl, ImGui.vec2(cx, cy), radius, ratio, fillColor(snap), text, 5, shieldRatio(snap));
		ImGui.dummy(ImGui.vec2(w, h));
	}

	static function drawRing(snap:VitalSnap, w:Single, h:Single):Void {
		var origin = ImGui.getCursorScreenPos();
		var dl = ImGui.getWindowDrawList();
		var radius:Single = Math.min(w, h) * 0.42;
		if (radius < 14)
			radius = 14;
		var ratio:Single = snap.valid ? snap.ratio : 0;
		var text = snap.valid ? compactValid(snap) : compactInvalid(snap);
		RingGauge.draw(dl, ImGui.vec2(origin.x + w * 0.5, origin.y + h * 0.5), radius, ratio, fillColor(snap), text, 1, shieldRatio(snap));
		ImGui.dummy(ImGui.vec2(w, h));
	}
}