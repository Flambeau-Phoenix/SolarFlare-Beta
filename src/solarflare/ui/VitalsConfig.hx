package solarflare.ui;

import solarflare.HealthCache;
import imgui.ImGui;
import imgui.Enums.ImGuiCond;
import imgui.Enums.ImGuiWindowFlags;
import imgui.Structs.ImVec2;
import imgui.Structs.ImVec4;
import imgui.ref.BoolRef;
import imgui.ref.FloatRef;
import imgui.ref.IntRef;

/**
 * F6 → Vitals. Showing toggles, chrome, size, HP/Rage/Mana visual styles.
 * Styles: classic/segmented bars · Crescent · Thesd · Vertical · Half dome · Ring · pip shapes.
 */
class VitalsConfig {
	public static inline var HP_MIN_W:Single = 80;
	public static inline var HP_MAX_W:Single = 1200;
	public static inline var HP_MIN_H:Single = 38;
	public static inline var HP_MAX_H:Single = 720;

	public static inline var STYLE_BAR:Int = 0;
	public static inline var STYLE_CRESCENT:Int = 1;
	public static inline var STYLE_HALF_DOME:Int = 2;
	public static inline var STYLE_VERTICAL:Int = 3;
	public static inline var STYLE_RING:Int = 4;
	public static inline var STYLE_DIAMOND:Int = 5;
	public static inline var STYLE_CIRCLE:Int = 6;
	public static inline var STYLE_HEX:Int = 7;
	public static inline var STYLE_RING_PIPS:Int = 8;
	/** Inward vertical arcs (Thesd / ElvUI-style parentheses around the hero). */
	public static inline var STYLE_THESD:Int = 9;
	public static inline var STYLE_BAR_2X50:Int = 10;
	public static inline var STYLE_BAR_2X10:Int = 11;
	public static inline var STYLE_THESD_RIGHT:Int = 12;
	public static inline var THESD_MIN_H:Single = 104;

	public static inline function isThesd(style:Int):Bool {
		return style == STYLE_THESD || style == STYLE_THESD_RIGHT;
	}

	// Style 11 is shared by saved profiles. Only Rage has a third ten-point block.
	public static inline var RAGE_MIN_H:Single = 12;
	// Eight pixels of inset plus three 4 px blocks and two 3 px gaps.
	public static inline var RAGE_SEGMENT_LENGTH:Single = 26;
	public static function rageMinWidth(style:Int, vertical:Bool):Single {
		return switch (style) {
			case STYLE_BAR_2X10, STYLE_BAR_2X50: vertical ? RAGE_MIN_H : RAGE_SEGMENT_LENGTH;
			case STYLE_VERTICAL: RAGE_MIN_H;
			case STYLE_BAR: vertical ? RAGE_MIN_H : HP_MIN_W;
			default: HP_MIN_W;
		};
	}
	public static function rageMinHeight(style:Int, vertical:Bool):Single {
		return switch (style) {
			case STYLE_BAR: vertical ? 28 : RAGE_MIN_H;
			case STYLE_VERTICAL: 28;
			case STYLE_BAR_2X10, STYLE_BAR_2X50: vertical ? RAGE_SEGMENT_LENGTH : RAGE_MIN_H;
			case STYLE_THESD, STYLE_THESD_RIGHT: THESD_MIN_H;
			default: 60;
		};
	}

	public static inline var LAYOUT_STACKED:Int = 0;
	public static inline var LAYOUT_COLUMNS:Int = 1;

	public var open = new BoolRef(false);
	public var xpHidden = new BoolRef(true);
	public var xpWidth = new FloatRef(360);
	public var xpHeight = new FloatRef(32);
	public var xpChrome = new HudChrome(40, 405);
	public var xpLook = new solarflare.resourcetracker.BarLook(solarflare.resourcetracker.BarLook.GRADIENT, true, 1, false);
	public var partyHidden = new BoolRef(true);
	public var partyWidth = new FloatRef(248);
	public var partyHeight = new FloatRef(34);
	public var partyChrome = new HudChrome(40, 465);
	public var hpHidden = new BoolRef(false);
	public var rageHidden = new BoolRef(false);
	public var manaHidden = new BoolRef(false);
	public var prayersHidden = new BoolRef(false);
	/** True once a saved position has been loaded or a user drag has been committed.
	 *  anchorHpAboveGeaux is a one-time fresh-install default; it must not fire every frame
	 *  or overwrite a saved position on reload. */
	public var hpPositionSaved:Bool = false;
	public var hpWidth = new FloatRef(320);
	public var hpHeight = new FloatRef(38);
	public var hpSizeDirty = true;
	public var rageWidth = new FloatRef(220);
	public var rageHeight = new FloatRef(38);
	public var rageSizeDirty = true;
	public var manaWidth = new FloatRef(220);
	public var manaHeight = new FloatRef(38);
	public var manaSizeDirty = true;
	public var prayersWidth = new FloatRef(180);
	public var prayersHeight = new FloatRef(38);
	public var prayersSizeDirty = true;
	public var hpStyle = new IntRef(STYLE_BAR);
	public var rageStyle = new IntRef(STYLE_BAR);
	public var manaStyle = new IntRef(STYLE_BAR);
	public var hpVertical = new BoolRef(false);
	public var rageVertical = new BoolRef(false);
	public var manaVertical = new BoolRef(false);
	public var layout = new IntRef(LAYOUT_STACKED);
	/** Bar finish options (color, border, rounding, ticks, text). Built in the constructor: native-backed. */
	public var hpLook:solarflare.resourcetracker.BarLook;
	public var rageLook:solarflare.resourcetracker.BarLook;
	public var manaLook:solarflare.resourcetracker.BarLook;
	public var prayersLook:solarflare.resourcetracker.PrayerLook;
	public var chrome:HudChrome;
	public var rageChrome:HudChrome;
	public var manaChrome:HudChrome;
	public var prayersChrome:HudChrome;

	public static function compactRow(style:Int, vertical:Bool):Bool {
		return CompactHudLayout.horizontalRow(style, vertical);
	}

	public function new() {
		hpLook = new solarflare.resourcetracker.BarLook(solarflare.resourcetracker.BarLook.GLASS, true, 1.5, true);
		rageLook = new solarflare.resourcetracker.BarLook(solarflare.resourcetracker.BarLook.GRADIENT, false, 1, false);
		manaLook = new solarflare.resourcetracker.BarLook(solarflare.resourcetracker.BarLook.GRADIENT, false, 1, false);
		prayersLook = new solarflare.resourcetracker.PrayerLook();
		chrome = new HudChrome(80, 232);
		rageChrome = new HudChrome(40, 210);
		manaChrome = new HudChrome(40, 270);
		prayersChrome = new HudChrome(40, 330);
	}

	/**
	 * Place personal HP to fixed screen coords above the Geaux action bar.
	 * This is a ONE-TIME fresh-install default — never called per-frame, never locks.
	 * If a saved position was loaded (hpPositionSaved == true) this is a no-op.
	 */
	public function anchorHpAboveGeaux(geaux:solarflare.geaux.GeauxConfig):Void {
		// Skip if user already has a saved position — don't overwrite it.
		if (hpPositionSaved)
			return;
		if (chrome == null || geaux == null || geaux.chrome == null)
			return;
		var gx:Single = geaux.chrome.x.get();
		var gy:Single = geaux.chrome.y.get();
		var hpH:Single = hpHeight != null ? hpHeight.get() : 28;
		if (hpH < 20) hpH = 20;
		chrome.x.set(gx);
		chrome.y.set(gy - hpH - 12);
		chrome.posDirty = true;
		// Mark as placed so this default is applied at most once.
		hpPositionSaved = true;
		// NOTE: Do NOT lock here. Lock state is user-owned only.
	}

	public function anyBarVisible():Bool {
		return !hpHidden.get()
			|| !rageHidden.get()
			|| (!manaHidden.get() && HealthCache.resourceValid())
			|| (!prayersHidden.get() && PrayerCache.active);
	}

	public function draw():Void {
		if (!open.get())
			return;
		var initialSize:ImVec2 = ImGui.vec2(540, 0);
		ImGui.setNextWindowSize(initialSize, ImGuiCond.FirstUseEver);
		if (HudChrome.beginPanel("Vitals", open, "Vitals")) {
			ImGui.textWrapped("HP / Rage / Spark·Mana / Prayers overlay. Thesd uses inward arcs so Health and Rage/Spark can flank the hero.");

			UiLayout.propertyGrid("##vitals_properties", function() {
				UiLayout.propertyRow(Localization.text("Arrangement"), function() {
					drawLayoutCombo();
				});

				UiLayout.propertyRow(Localization.text("Health"), function() {
					drawVisibilityPair("hp", hpHidden, hpVertical);
				});
				UiLayout.propertyRow(Localization.text("Health style"), function() {
					drawStyleCombo("##vitals_hp_style", hpStyle, true, true);
				});

				UiLayout.propertyRow(Localization.text("Rage"), function() {
					drawVisibilityPair("rage", rageHidden, rageVertical);
				});
				UiLayout.propertyRow(Localization.text("Rage style"), function() {
					drawStyleCombo("##vitals_rage_style", rageStyle, true, false, true);
				});

				var resourceName = HealthCache.sparkValid ? "Spark" : "Mana";
				UiLayout.propertyRow(resourceName, function() {
					drawVisibilityPair("mana", manaHidden, manaVertical);
				});
				UiLayout.propertyRow(resourceName + " style", function() {
					drawStyleCombo("##vitals_mana_style", manaStyle, true, !HealthCache.sparkValid);
				});

				UiLayout.propertyRow(Localization.text("Prayers"), function() {
					if (UiChrome.showingCheckbox("Showing##prayers", prayersHidden))
						SettingsStore.markDirty();
				});

				UiLayout.propertyRow(Localization.text("Health window"), function() {
					UiLayout.inlinePair(
						"##vitals_window_toggles",
						function(_:Single) {
							if (ImGui.checkbox(Localization.label("Lock##vitals"), chrome.locked))
								SettingsStore.markDirty();
						},
						function(_:Single) {
							if (ImGui.checkbox(Localization.label("Transparent##vitals"), chrome.transparent))
								SettingsStore.markDirty();
						}
					);
				});
				chrome.drawPositionRow("vitals_hp_pos");

				UiLayout.propertyRow(Localization.text("Health size"), function() {
					UiLayout.inlinePair(
						"##vitals_health_size",
						function(_:Single) {
							if (ImGui.sliderFloat("##vitals_width", hpWidth, HP_MIN_W, HP_MAX_W, "Width %.0f px")) {
								hpSizeDirty = true;
								SettingsStore.markDirty();
							}
						},
						function(_:Single) {
							if (ImGui.sliderFloat("##vitals_height", hpHeight, HP_MIN_H, HP_MAX_H, "Height %.0f px")) {
								hpSizeDirty = true;
								SettingsStore.markDirty();
							}
						}
					);
				});
			});
		}
		HudChrome.endPanel();
	}

	static function drawVisibilityPair(id:String, hidden:BoolRef, vertical:BoolRef):Void {
		UiLayout.inlinePair(
			"##vitals_" + id + "_visibility",
			function(_:Single) {
				if (UiChrome.showingCheckbox("Showing##" + id, hidden))
					SettingsStore.markDirty();
			},
			function(_:Single) {
				if (ImGui.checkbox(Localization.label("Vertical stack##" + id + "_vert"), vertical))
					SettingsStore.markDirty();
			}
		);
	}

	/** Clamp unknown styles to Bar. Pip shapes are Combo-only unless allowPips. */
	public static function normalizeStyle(style:Int, allowVertical:Bool, allowPips:Bool = true):Int {
		if (!allowPips && isPipStyle(style))
			return STYLE_BAR;
		if (style == STYLE_HALF_DOME || style == STYLE_CRESCENT || style == STYLE_BAR || style == STYLE_RING
			|| isThesd(style) || style == STYLE_BAR_2X50 || style == STYLE_BAR_2X10)
			return style;
		if (allowPips && (style == STYLE_DIAMOND || style == STYLE_CIRCLE || style == STYLE_HEX
			|| style == STYLE_RING_PIPS))
			return style;
		if (style == STYLE_VERTICAL)
			return allowVertical ? STYLE_VERTICAL : STYLE_BAR;
		return STYLE_BAR;
	}

	public static function isPipStyle(style:Int):Bool {
		return style == STYLE_DIAMOND || style == STYLE_CIRCLE || style == STYLE_HEX || style == STYLE_RING_PIPS;
	}

	public static function pipShapeOf(style:Int):Int {
		return switch (style) {
			case STYLE_CIRCLE: PipShapes.CIRCLE;
			case STYLE_HEX: PipShapes.HEX;
			case STYLE_RING_PIPS: PipShapes.RING;
			default: PipShapes.DIAMOND;
		};
	}

	static function styleName(style:Int, rage:Bool = false):String {
		return switch (style) {
			case STYLE_CRESCENT: "Crescent";
			case STYLE_THESD: "Thesd (left)";
			case STYLE_THESD_RIGHT: "Thesd (right)";
			case STYLE_VERTICAL: "Vertical";
			case STYLE_HALF_DOME: "Half dome";
			case STYLE_RING: "Ring";
			case STYLE_DIAMOND: "Diamond";
			case STYLE_CIRCLE: "Circle";
			case STYLE_HEX: "Hexagon";
			case STYLE_RING_PIPS: "Ring pips";
			case STYLE_BAR_2X50: rage ? "Bar (2 x 50%)" : "Bar (2 x 50)";
			case STYLE_BAR_2X10: rage ? "Bar (3 x 10)" : "Bar (2 x 10)";
			default: "Bar (classic)";
		};
	}

	static function pickStyle(label:String, style:IntRef, id:Int):Void {
		if (ImGui.selectable(label + "##vit_style_" + Std.string(id), style.get() == id)) {
			style.set(id);
			SettingsStore.markDirty();
		}
	}

	public function drawLayoutCombo():Void {
		var cur = layout.get();
		if (cur != LAYOUT_STACKED && cur != LAYOUT_COLUMNS) {
			layout.set(LAYOUT_STACKED);
			cur = LAYOUT_STACKED;
		}
		var preview = cur == LAYOUT_COLUMNS ? "Side by side" : "Stacked";
		if (ImGui.beginCombo("##vitals_arrangement", preview)) {
			if (ImGui.selectable("Stacked", cur == LAYOUT_STACKED)) {
				layout.set(LAYOUT_STACKED);
				SettingsStore.markDirty();
			}
			if (ImGui.selectable("Side by side", cur == LAYOUT_COLUMNS)) {
				layout.set(LAYOUT_COLUMNS);
				SettingsStore.markDirty();
			}
			ImGui.endCombo();
		}
	}

	public static function drawStyleCombo(label:String, style:IntRef, allowVertical:Bool, allowPips:Bool = true, rage:Bool = false):Void {
		var cur = normalizeStyle(style.get(), allowVertical, allowPips);
		if (cur != style.get())
			style.set(cur);
		ImGui.setNextItemWidth(-1);
		if (ImGui.beginCombo(label, styleName(cur, rage))) {
			pickStyle("Bar (classic)", style, STYLE_BAR);
			pickStyle(styleName(STYLE_BAR_2X50, rage), style, STYLE_BAR_2X50);
			pickStyle(styleName(STYLE_BAR_2X10, rage), style, STYLE_BAR_2X10);
			if (allowVertical)
				pickStyle("Vertical", style, STYLE_VERTICAL);
			pickStyle("Crescent", style, STYLE_CRESCENT);
			pickStyle(styleName(STYLE_THESD), style, STYLE_THESD);
			pickStyle(styleName(STYLE_THESD_RIGHT), style, STYLE_THESD_RIGHT);
			pickStyle("Half dome", style, STYLE_HALF_DOME);
			pickStyle("Ring", style, STYLE_RING);
			if (allowPips) {
				pickStyle("Diamond", style, STYLE_DIAMOND);
				pickStyle("Circle", style, STYLE_CIRCLE);
				pickStyle("Hexagon", style, STYLE_HEX);
				pickStyle("Ring pips", style, STYLE_RING_PIPS);
			}
			ImGui.endCombo();
		}
	}
}

/**
 * Thick vertical inward arc (Thesd): left bars bulge left, right bars bulge right.
 * Fill runs bottom → top along the arc. Optional inner ribbon (shield / nested resource).
 */
class ThesdGauge {
	static inline var SWEEP:Single = 2.18;
	static inline var SEGS:Int = 36;

	public static function draw(dl:Dynamic, x:Single, y:Single, w:Single, h:Single, ratio:Single, color:ImVec4,
			label:String = "", flip:Bool = false, innerRatio:Single = -1, ?innerColor:ImVec4, shield:Float = 0, line:Single = 0, pulse:Single = 0):Void {
		if (ratio < 0)
			ratio = 0;
		if (ratio > 1)
			ratio = 1;
		var pad:Single = 4;
		var innerGap:Single = 5;
		var thick:Single = Math.min(w * 0.38, h * 0.14);
		if (thick < 10)
			thick = Math.min(10, h * 0.22);
		if (line > 0)
			thick = Math.min(line, Math.min(w * 0.5, h * 0.35));
		thick = Math.min(thick, 28);
		var halfSweep:Single = SWEEP * 0.5;
		var sinHalf:Single = Math.sin(halfSweep);
		if (sinHalf < 0.2)
			sinHalf = 0.2;
		var rVert:Single = ((h - pad * 2) * 0.5) / sinHalf;
		var rHorz:Single = w - pad - thick * 0.55;
		var r:Single = rVert < rHorz ? rVert : rHorz;
		if (r < 2) return;
		var cx:Single = flip ? (x + pad + thick * 0.55) : (x + w - pad - thick * 0.55);
		var cy:Single = y + h * 0.48;
		var mid:Single = flip ? 0 : Math.PI;
		var a0:Single = mid - halfSweep;
		var a1:Single = mid + halfSweep;

		// A full-track halo remains visible even when the resource is empty.
		if (pulse > 0.001) {
			strokeArc(dl, cx, cy, r, a0, a1, thick + 9, ImGui.vec4(color.x, color.y, color.z, pulse * 0.32));
			strokeArc(dl, cx, cy, r, a0, a1, thick + 5, ImGui.vec4(1, 0.86, 0.65, pulse * 0.65));
		}
		if (thick > 2)
			strokeArc(dl, cx, cy, r, a0, a1, thick + Math.min(3.5, thick * 0.25), ImGui.vec4(0, 0, 0, 0.72));
		strokeArc(dl, cx, cy, r, a0, a1, thick, ImGui.vec4(0.08, 0.09, 0.10, 0.92));

		if (ratio > 0.001) {
			var fillA0:Single;
			var fillA1:Single;
			if (flip) {
				fillA0 = a1 - SWEEP * ratio;
				fillA1 = a1;
			} else {
				fillA0 = a0;
				fillA1 = a0 + SWEEP * ratio;
			}
			strokeArc(dl, cx, cy, r, fillA0, fillA1, thick, color);
			cap(dl, cx, cy, r, fillA0, thick * 0.5, color);
			cap(dl, cx, cy, r, fillA1, thick * 0.5, color);
		}
		cap(dl, cx, cy, r, a0, thick * 0.42, ImGui.vec4(0.05, 0.05, 0.06, 0.9));
		cap(dl, cx, cy, r, a1, thick * 0.42, ImGui.vec4(0.05, 0.05, 0.06, 0.9));

		if (innerRatio >= 0 && innerColor != null && r > thick + innerGap + 12) {
			var ir:Single = r - thick * 0.5 - innerGap - thick * 0.38;
			var ithick:Single = thick * 0.72;
			if (ithick < 7)
				ithick = 7;
			strokeArc(dl, cx, cy, ir, a0, a1, ithick + 2.5, ImGui.vec4(0, 0, 0, 0.65));
			strokeArc(dl, cx, cy, ir, a0, a1, ithick, ImGui.vec4(0.08, 0.09, 0.10, 0.9));
			if (innerRatio > 0.001) {
				if (innerRatio > 1)
					innerRatio = 1;
				var ia0:Single;
				var ia1:Single;
				if (flip) {
					ia0 = a1 - SWEEP * innerRatio;
					ia1 = a1;
				} else {
					ia0 = a0;
					ia1 = a0 + SWEEP * innerRatio;
				}
				strokeArc(dl, cx, cy, ir, ia0, ia1, ithick, innerColor);
				cap(dl, cx, cy, ir, ia0, ithick * 0.5, innerColor);
				cap(dl, cx, cy, ir, ia1, ithick * 0.5, innerColor);
			}
		}

		if (shield > 0) ShieldFill.arc(dl, ImGui.vec2(cx,cy), r, flip ? a1-SWEEP*shield : a0, flip ? a1 : a0+SWEEP*shield, thick, true);

		if (label != null && label.length > 0) {
			var ts = ImGui.calcTextSize(label);
			var tx:Single = x + (w - ts.x) * 0.5;
			var ty:Single = y + h - ts.y - 2;
			if (ty < y + h * 0.72)
				ty = y + h * 0.72;
			ImGui.ImDrawList_AddText_Vec2(dl, ImGui.vec2(tx, ty),
				ImGui.colorConvertFloat4ToU32(ImGui.vec4(1, 1, 1, 0.92)), label);
		}
	}

	static function strokeArc(dl:Dynamic, cx:Single, cy:Single, r:Single, a0:Single, a1:Single, thickness:Single,
			color:ImVec4):Void {
		if (a1 <= a0 + 0.01)
			return;
		ImGui.ImDrawList_PathClear(dl);
		ImGui.ImDrawList_PathArcTo(dl, ImGui.vec2(cx, cy), r, a0, a1, SEGS);
		ImGui.ImDrawList_PathStroke(dl, ImGui.colorConvertFloat4ToU32(color), thickness, 0);
	}

	static function cap(dl:Dynamic, cx:Single, cy:Single, r:Single, a:Single, cr:Single, color:ImVec4):Void {
		ImGui.ImDrawList_AddCircleFilled(dl, ImGui.vec2(cx + Math.cos(a) * r, cy + Math.sin(a) * r), cr,
			ImGui.colorConvertFloat4ToU32(color), 14);
	}
}

/**
 * Transparent arc-style ("crescent") radial gauge via ImDrawList path primitives.
 */
class CrescentGauge {
	static inline var GAP:Single = 0.6;

	static function startAngle():Single {
		return -Math.PI / 2 - (Math.PI - GAP / 2);
	}

	public static function draw(dl:Dynamic, center:ImVec2, radius:Single, ratio:Single, color:ImVec4, label:String = "",
			thickness:Single = 6, shield:Float = 0):Void {
		if (ratio < 0)
			ratio = 0;
		if (ratio > 1)
			ratio = 1;

		var start:Single = startAngle();
		var sweepTotal:Single = (Math.PI * 2) - GAP;
		var end:Single = start + sweepTotal;
		var fillEnd:Single = start + sweepTotal * ratio;

		var trackCol = ImGui.colorConvertFloat4ToU32(ImGui.vec4(color.x * 0.22, color.y * 0.22, color.z * 0.22, 0.55));
		var fillCol = ImGui.colorConvertFloat4ToU32(color);

		ImGui.ImDrawList_PathClear(dl);
		ImGui.ImDrawList_PathArcTo(dl, center, radius, start, end, 48);
		ImGui.ImDrawList_PathStroke(dl, trackCol, thickness, 0);

		if (ratio > 0.001) {
			ImGui.ImDrawList_PathClear(dl);
			ImGui.ImDrawList_PathArcTo(dl, center, radius, start, fillEnd, 48);
			ImGui.ImDrawList_PathStroke(dl, fillCol, thickness, 0);

			var capR:Single = thickness * 0.5;
			var startPt = ImGui.vec2(center.x + Math.cos(start) * radius, center.y + Math.sin(start) * radius);
			var endPt = ImGui.vec2(center.x + Math.cos(fillEnd) * radius, center.y + Math.sin(fillEnd) * radius);
			ImGui.ImDrawList_AddCircleFilled(dl, startPt, capR, fillCol, 12);
			ImGui.ImDrawList_AddCircleFilled(dl, endPt, capR, fillCol, 12);
		}

		if (shield > 0) ShieldFill.arc(dl,center,radius,start,start+sweepTotal*shield,thickness,true);

		if (label != null && label.length > 0) {
			var ts = ImGui.calcTextSize(label);
			var tx:Single = center.x - ts.x * 0.5;
			var ty:Single = center.y - ts.y * 0.5;
			var textCol = ImGui.colorConvertFloat4ToU32(ImGui.vec4(1, 1, 1, 0.92));
			ImGui.ImDrawList_AddText_Vec2(dl, ImGui.vec2(tx, ty), textCol, label);
		}
	}
}

/**
 * Upper semicircle ("half dome") fill gauge — bowl fills left→right with ratio.
 */
class HalfDomeGauge {
	public static function draw(dl:Dynamic, center:ImVec2, radius:Single, ratio:Single, color:ImVec4, label:String = "",
			thickness:Single = 5, shield:Float = 0):Void {
		if (ratio < 0)
			ratio = 0;
		if (ratio > 1)
			ratio = 1;

		// Upper semicircle: PI → 2PI in ImGui/math (clockwise from left through top to right = -PI..0)
		var start:Single = Math.PI; // left
		var end:Single = 2 * Math.PI; // right via bottom in standard math...
		// Use -PI .. 0 for upper dome (left → top → right)
		start = -Math.PI;
		end = 0;

		var trackCol = ImGui.colorConvertFloat4ToU32(ImGui.vec4(color.x * 0.22, color.y * 0.22, color.z * 0.22, 0.55));
		var fillCol = ImGui.colorConvertFloat4ToU32(color);
		var dimFill = ImGui.colorConvertFloat4ToU32(ImGui.vec4(color.x * 0.35, color.y * 0.35, color.z * 0.35, 0.35));

		// Soft dome fill under the arc
		ImGui.ImDrawList_PathClear(dl);
		ImGui.ImDrawList_PathArcTo(dl, center, radius, start, end, 40);
		ImGui.ImDrawList_PathLineTo(dl, center);
		ImGui.ImDrawList_PathFillConvex(dl, dimFill);

		ImGui.ImDrawList_PathClear(dl);
		ImGui.ImDrawList_PathArcTo(dl, center, radius, start, end, 40);
		ImGui.ImDrawList_PathStroke(dl, trackCol, thickness, 0);

		if (ratio > 0.001) {
			var fillEnd:Single = start + (end - start) * ratio;
			ImGui.ImDrawList_PathClear(dl);
			ImGui.ImDrawList_PathArcTo(dl, center, radius, start, fillEnd, 40);
			ImGui.ImDrawList_PathLineTo(dl, center);
			ImGui.ImDrawList_PathFillConvex(dl, fillCol);

			ImGui.ImDrawList_PathClear(dl);
			ImGui.ImDrawList_PathArcTo(dl, center, radius, start, fillEnd, 40);
			ImGui.ImDrawList_PathStroke(dl, fillCol, thickness, 0);
		}

		ShieldFill.dome(dl,center,radius,shield,thickness);

		if (label != null && label.length > 0) {
			var ts = ImGui.calcTextSize(label);
			var tx:Single = center.x - ts.x * 0.5;
			var ty:Single = center.y - radius * 0.35 - ts.y * 0.5;
			ImGui.ImDrawList_AddText_Vec2(dl, ImGui.vec2(tx, ty),
				ImGui.colorConvertFloat4ToU32(ImGui.vec4(1, 1, 1, 0.92)), label);
		}
	}
}

/**
 * Vertical fill bar (bottom → top) with optional overlay label.
 */
class VerticalBarGauge {
	public static function draw(dl:Dynamic, x:Single, y:Single, w:Single, h:Single, ratio:Single, color:ImVec4,
			label:String = "", shield:Float = 0):Void {
		if (ratio < 0)
			ratio = 0;
		if (ratio > 1)
			ratio = 1;
		var track = ImGui.colorConvertFloat4ToU32(ImGui.vec4(0.10, 0.11, 0.12, 0.95 * color.w));
		var fill = ImGui.colorConvertFloat4ToU32(color);
		var border = ImGui.colorConvertFloat4ToU32(ImGui.vec4(color.x * 0.5, color.y * 0.5, color.z * 0.5, 0.55 * color.w));
		ImGui.ImDrawList_AddRectFilled(dl, ImGui.vec2(x, y), ImGui.vec2(x + w, y + h), track, 4);
		if (ratio > 0.001) {
			var fillH:Single = h * ratio;
			ImGui.ImDrawList_AddRectFilled(dl, ImGui.vec2(x, y + h - fillH), ImGui.vec2(x + w, y + h), fill, 4);
		}
		ImGui.ImDrawList_AddRect(dl, ImGui.vec2(x, y), ImGui.vec2(x + w, y + h), border, 4, 1);
		ShieldFill.bar(dl,x,y,w,h,shield,true);

		if (label != null && label.length > 0) {
			var ts = ImGui.calcTextSize(label);
		ImGui.ImDrawList_AddText_Vec2(dl, ImGui.vec2(x + (w - ts.x) * 0.5, y + (h - ts.y) * 0.5),
			ImGui.colorConvertFloat4ToU32(ImGui.vec4(1, 1, 1, 0.92 * color.w)), label);
		}
	}
}

/**
 * Horizontal fill bar (left → right) with optional overlay label. Drawn straight to the
 * ImDrawList — like every other vitals gauge here — instead of ImGui.progressBar's
 * pushStyleColor(ImGuiCol.PlotHistogram/FrameBg) path, whose native color-table slot can
 * drift out of sync with a swapped ImGui build (see sfimgui.hdll notes) and silently fall
 * back to ImGui's built-in default frame color instead of the intended tint.
 */
class HorizontalBarGauge {
	public static function draw(dl:Dynamic, x:Single, y:Single, w:Single, h:Single, ratio:Single, color:ImVec4,
			label:String = "", shield:Float = 0):Void {
		if (ratio < 0)
			ratio = 0;
		if (ratio > 1)
			ratio = 1;
		var track = ImGui.colorConvertFloat4ToU32(ImGui.vec4(0.10, 0.11, 0.12, 0.95 * color.w));
		var fill = ImGui.colorConvertFloat4ToU32(color);
		var border = ImGui.colorConvertFloat4ToU32(ImGui.vec4(color.x * 0.5, color.y * 0.5, color.z * 0.5, 0.55 * color.w));
		ImGui.ImDrawList_AddRectFilled(dl, ImGui.vec2(x, y), ImGui.vec2(x + w, y + h), track, 4);
		if (ratio > 0.001) {
			var fillW:Single = w * ratio;
			ImGui.ImDrawList_AddRectFilled(dl, ImGui.vec2(x, y), ImGui.vec2(x + fillW, y + h), fill, 4);
		}
		ImGui.ImDrawList_AddRect(dl, ImGui.vec2(x, y), ImGui.vec2(x + w, y + h), border, 4, 1);
		ShieldFill.bar(dl,x,y,w,h,shield,false);

		if (label != null && label.length > 0) {
			var ts = ImGui.calcTextSize(label);
			ImGui.ImDrawList_AddText_Vec2(dl, ImGui.vec2(x + (w - ts.x) * 0.5, y + (h - ts.y) * 0.5),
				ImGui.colorConvertFloat4ToU32(ImGui.vec4(1, 1, 1, 0.92 * color.w)), label);
		}
	}
}

class RingGauge {
	public static function draw(dl:Dynamic, center:imgui.Structs.ImVec2, radius:Single, ratio:Float,
			color:imgui.Structs.ImVec4, label:String = "", vectorScale:Float = 1, shield:Float = 0):Void {
		if (ratio < 0)
			ratio = 0;
		if (ratio > 1)
			ratio = 1;
		var start:Single = -Math.PI / 2;
		var end:Single = start + Math.PI * 2;
		var fillEnd:Single = start + Math.PI * 2 * ratio;
		if (vectorScale <= 0) vectorScale = 1;
		var thickness:Single = HUDVisualBounds.ringThickness(radius, vectorScale);
		var trackCol = ImGui.colorConvertFloat4ToU32(ImGui.vec4(color.x * 0.18, color.y * 0.18, color.z * 0.18, 0.72 * color.w));
		var fillCol = ImGui.colorConvertFloat4ToU32(color);
		var glowCol = ImGui.colorConvertFloat4ToU32(ImGui.vec4(color.x, color.y, color.z, 0.22 * color.w));
		var rimCol = ImGui.colorConvertFloat4ToU32(ImGui.vec4(
			Math.min(1, color.x * 1.15 + 0.08),
			Math.min(1, color.y * 1.1 + 0.06),
			Math.min(1, color.z * 1.05 + 0.04), 0.55 * color.w));

		// Soft outer halo for depth (not a thin 1px arc).
		ImGui.ImDrawList_AddCircle(dl, center, radius + thickness * 0.35, glowCol, 48, thickness * 0.55);
		ImGui.ImDrawList_PathClear(dl);
		ImGui.ImDrawList_PathArcTo(dl, center, radius, start, end, 56);
		ImGui.ImDrawList_PathStroke(dl, trackCol, thickness, 0);
		ImGui.ImDrawList_AddCircle(dl, center, radius - thickness * 0.55, rimCol, 48, 1.4 * vectorScale);
		if (ratio > 0.001) {
			ImGui.ImDrawList_PathClear(dl);
			ImGui.ImDrawList_PathArcTo(dl, center, radius, start, fillEnd, 56);
			ImGui.ImDrawList_PathStroke(dl, fillCol, thickness, 0);
			if (ratio < 0.995) {
				var tipX:Single = center.x + Math.cos(fillEnd) * radius;
				var tipY:Single = center.y + Math.sin(fillEnd) * radius;
				ImGui.ImDrawList_AddCircleFilled(dl, ImGui.vec2(tipX, tipY),
					Math.max(2.5 * vectorScale, thickness * 0.42), fillCol, 16);
			}
		}
		if (shield > 0) ShieldFill.arc(dl,center,radius,start,start+Math.PI*2*shield,thickness);

		if (label != null && label.length > 0) {
			var ts = ImGui.calcTextSize(label);
			ImGui.ImDrawList_AddText_Vec2(dl, ImGui.vec2(center.x - ts.x * 0.5, center.y - ts.y * 0.5),
				ImGui.colorConvertFloat4ToU32(ImGui.vec4(1, 1, 1, 0.92 * color.w)), label);
		}
	}
}
