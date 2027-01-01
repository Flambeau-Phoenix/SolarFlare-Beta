package solarflare.ui;

import imgui.ImGui;

/**
 * High-performance vector glows, blooming outlines, and ripple effects
 * rendered directly onto Dear ImGui's ImDrawList.
 */
class VectorGlow {
	/** Scratch for perimeter sparks — draw-path only, no per-spark alloc. */
	static var _px:Single = 0;
	static var _py:Single = 0;
	static var _nx:Single = 0;
	static var _ny:Single = 0;

	/**
	 * Draw a smooth radial bloom glow around a point or icon center.
	 */
	public static function radial(dl:Dynamic, cx:Single, cy:Single, radius:Single, color:Int, intensity:Single = 0.6, samples:Int = 8):Void {
		var a = (color >> 24) & 0xFF;
		var rgb = color & 0x00FFFFFF;
		if (a == 0) a = 0xFF;

		for (i in 0...samples) {
			var t = (i + 1) / samples;
			var r = radius * (0.3 + t * 0.7);
			var alpha = Std.int(a * (1.0 - t * t) * intensity);
			if (alpha <= 0) continue;
			var col = rgb | (alpha << 24);
			ImGui.ImDrawList_AddCircleFilled(dl, ImGui.vec2(cx, cy), r, col, 16);
		}
	}

	/**
	 * Draw a soft rounded rect glow outline.
	 * Thin/subtle only — wide blooms use `skillAlertBloom` (exp decay layers).
	 */
	public static function rect(dl:Dynamic, x:Single, y:Single, w:Single, h:Single, color:Int, rounding:Single = 4.0, thickness:Single = 2.0):Void {
		var a = (color >> 24) & 0xFF;
		var rgb = color & 0x00FFFFFF;
		if (a == 0) a = 0xFF;

		// Outer soft pass
		var outerCol = rgb | (Std.int(a * 0.35) << 24);
		ImGui.ImDrawList_AddRect(dl, ImGui.vec2(x - 2, y - 2), ImGui.vec2(x + w + 2, y + h + 2), outerCol, rounding + 2.0, thickness + 2.0, 0);

		// Core crisp pass
		var coreCol = rgb | (a << 24);
		ImGui.ImDrawList_AddRect(dl, ImGui.vec2(x, y), ImGui.vec2(x + w, y + h), coreCol, rounding, thickness, 0);
	}

	/**
	 * Wide neon skill-ready bloom: multi-layer rects expand outward with exponential
	 * alpha falloff. Pulsates via ImGui.getTime(). Prefer over `rect` when glow must
	 * travel ~20–50px without blocky FringeScale rings.
	 *
	 * @param glowColor ABGR/ImU32 packed color (alpha = base intensity)
	 * @param maxGlowDistance outward travel in px at pulse peak
	 * @param layers 8–16; drop toward 8 if many skills light up at once
	 * @param power  exponential decay (2.5 = neon; ~1.8 with fewer layers)
	 */
	public static function skillAlertBloom(dl:Dynamic, x:Single, y:Single, w:Single, h:Single, glowColor:Int,
			maxGlowDistance:Single = 40.0, rounding:Single = 4.0, layers:Int = 14, power:Single = 2.2, phase:Float = -1):Void {
		if (dl == null || w < 1 || h < 1 || maxGlowDistance <= 0)
			return;
		if (layers < 4)
			layers = 4;
		if (layers > 16)
			layers = 16;

		var col = ImGui.colorConvertU32ToFloat4(glowColor);
		var time:Single = ImGui.getTime();
		var pulse:Single = phase < 0 ? 0.55 + 0.45 * Math.abs(Math.sin(time * 4.0)) : phase;
		var currentMax:Single = maxGlowDistance * pulse;
		var stroke:Single = 2.8;

		// Outside → inward so denser layers overpaint near the core.
		var i = layers;
		while (i > 0) {
			var t:Single = i / layers;
			var alphaFalloff:Single = Math.pow(1.0 - t, power);
			var alpha:Single = col.w * alphaFalloff * 0.85;
			if (alpha > 0.01) {
				var pad:Single = currentMax * t;
				var layerCol = ImGui.colorConvertFloat4ToU32(ImGui.vec4(col.x, col.y, col.z, alpha));
				var p0 = ImGui.vec2(x - pad, y - pad);
				var p1 = ImGui.vec2(x + w + pad, y + h + pad);
				var round = rounding + pad * 0.2;
				// Soft body haze on outer layers so bloom reads on bright scenes.
				if (t > 0.35) {
					var fillA:Single = alpha * 0.22;
					if (fillA > 0.01) {
						ImGui.ImDrawList_AddRectFilled(dl, p0, p1,
							ImGui.colorConvertFloat4ToU32(ImGui.vec4(col.x, col.y, col.z, fillA)), round);
					}
				}
				ImGui.ImDrawList_AddRect(dl, p0, p1, layerCol, round, stroke, 0);
			}
			i--;
		}

		// Sharp core on the skill slot border (does not grow thickness inward over the icon).
		var coreCol = ImGui.colorConvertFloat4ToU32(ImGui.vec4(col.x, col.y, col.z, Math.min(1, col.w * pulse * 1.15)));
		ImGui.ImDrawList_AddRect(dl, ImGui.vec2(x, y), ImGui.vec2(x + w, y + h), coreCol, rounding, 2.6, 0);
	}

	/** Seconds one glimmer sweep takes. */
	public static inline var GLIMMER_SEC:Float = 0.75;

	/**
	 * One diagonal-free "glimmer": a soft white band sweeping across the cell plus three
	 * twinkling stars. `t` is seconds since the sweep began; nothing is drawn outside 0..GLIMMER_SEC.
	 * Draws only inside the cell rect.
	 */
	public static function glimmer(dl:Dynamic, x:Single, y:Single, w:Single, h:Single, t:Float, rgb:Int = 0xFFFFFF):Void {
		if (dl == null || w < 6 || h < 6 || t < 0 || t >= GLIMMER_SEC)
			return;
		var p:Float = t / GLIMMER_SEC;
		var rgbOnly = rgb & 0x00FFFFFF;
		var band:Float = w * 0.55;
		var cx:Float = x - band * 0.5 + (w + band) * p;
		var peak = Std.int(170 * Math.sin(p * Math.PI));
		if (peak > 0) {
			var clear = rgbOnly;
			var lit = (peak << 24) | rgbOnly;
			var xr:Float = x + w;
			var l0 = Math.max(x, Math.min(xr, cx - band * 0.5));
			var mid = Math.max(x, Math.min(xr, cx));
			var r1 = Math.max(x, Math.min(xr, cx + band * 0.5));
			if (mid > l0)
				ImGui.ImDrawList_AddRectFilledMultiColor(dl, ImGui.vec2(l0, y), ImGui.vec2(mid, y + h), clear, lit, lit, clear);
			if (r1 > mid)
				ImGui.ImDrawList_AddRectFilledMultiColor(dl, ImGui.vec2(mid, y), ImGui.vec2(r1, y + h), lit, clear, clear, lit);
		}
		// Twinkles trail the sweep; each star rises and fades once.
		var i = 0;
		while (i < 3) {
			var phase:Float = 0.12 + i * 0.2;
			var k:Float = (p - phase) / 0.45;
			if (k > 0 && k < 1) {
				var a = Std.int(255 * Math.sin(k * Math.PI));
				var sx:Float = x + w * (i == 0 ? 0.28 : (i == 1 ? 0.72 : 0.5));
				var sy:Float = y + h * (i == 0 ? 0.3 : (i == 1 ? 0.22 : 0.74));
				var len:Float = Math.max(3, w * 0.13) * Math.sin(k * Math.PI);
				var col = (a << 24) | rgbOnly;
				ImGui.ImDrawList_AddLine(dl, ImGui.vec2(sx - len, sy), ImGui.vec2(sx + len, sy), col, 1.5);
				ImGui.ImDrawList_AddLine(dl, ImGui.vec2(sx, sy - len), ImGui.vec2(sx, sy + len), col, 1.5);
			}
			i++;
		}
	}

	/**
	 * Blizzard-style Spell Activation Overlay: soft gold bloom, bright core border, perimeter sparks.
	 * @param coreRgb 0xRRGGBB (alpha ignored / computed from pulse)
	 * @param bloomRgb 0xRRGGBB outer amber bloom
	 */
	public static function procOverlay(dl:Dynamic, x:Single, y:Single, w:Single, h:Single, time:Float,
			coreRgb:Int = 0xFFF6A0, bloomRgb:Int = 0xFFB000, intensity:Float = 1):Void {
		if (dl == null || w < 1 || h < 1)
			return;
		var pad:Single = 4.0;
		var x0:Single = x - pad;
		var y0:Single = y - pad;
		var x1:Single = x + w + pad;
		var y1:Single = y + h + pad;
		var rounding:Single = 4.0;
		if (intensity <= 0) return;
		var pulse = (0.875 + 0.125 * Math.sin(time * 6.0)) * Math.min(2, intensity);

		// 1. Soft outer bloom (layered alpha falloff)
		var bloomAlpha = Std.int(Math.min(255, 0x44 * pulse));
		if (bloomAlpha < 1)
			bloomAlpha = 1;
		var bloomColor = UiCol.rgb(bloomRgb, bloomAlpha);
		var i = 0;
		while (i < 3) {
			var expand:Single = (i + 1) * 2.0;
			ImGui.ImDrawList_AddRect(dl,
				ImGui.vec2(x0 - expand, y0 - expand),
				ImGui.vec2(x1 + expand, y1 + expand),
				bloomColor, rounding + expand, 2.0, 0);
			i++;
		}

		// 2. High-intensity core border
		var coreAlpha = Std.int(Math.min(255, 0xEE * pulse));
		if (coreAlpha < 1)
			coreAlpha = 1;
		var coreColor = UiCol.rgb(coreRgb, coreAlpha);
		ImGui.ImDrawList_AddRect(dl, ImGui.vec2(x0, y0), ImGui.vec2(x1, y1), coreColor, rounding, 2.5, 0);

		// 3. Animated perimeter spark teeth
		var pw:Single = x1 - x0;
		var ph:Single = y1 - y0;
		var perimeter = 2.0 * (pw + ph);
		if (perimeter < 1)
			return;
		var sparkCount = 10;
		var speed = 40.0;
		var step = perimeter / sparkCount;
		var baseOffset = (time * speed) % step;
		var flareA = Std.int(Math.min(255, 0xE6 * pulse));
		if (flareA < 1)
			flareA = 1;
		var flareColor = UiCol.lighten(UiCol.rgb(coreRgb, flareA), 0.65);
		var s = 0;
		while (s < sparkCount) {
			var dist = (baseOffset + s * step) % perimeter;
			writePerimeterPoint(dist, x0, y0, x1, y1);
			var p1 = ImGui.vec2(_px, _py);
			var p2 = ImGui.vec2(_px + _nx * 5.0, _py + _ny * 5.0);
			ImGui.ImDrawList_AddLine(dl, p1, p2, flareColor, 2.5);
			s++;
		}
	}

	/**
	 * procOverlay tinted from a packed 0xAARRGGBB colour. Alpha is ignored: procOverlay owns
	 * its own pulse alphas. Shared by the aura Glow tile and the Geaux ready-glow mode so the
	 * two effects cannot drift apart.
	 */
	public static function procTinted(dl:Dynamic, x:Single, y:Single, w:Single, h:Single, time:Float, packed:Int, intensity:Float = 1):Void {
		// Keep the chosen hue for both layers. Only the sparks are lifted toward white.
		var rgb = packed & 0x00FFFFFF;
		procOverlay(dl, x, y, w, h, time, rgb, rgb, intensity);
	}

	/** One short inset flare, on the icon draw list below badges. No extra clip or hit area.
	 * rgb is 0xRRGGBB. Opposed highlights travel half the perimeter and fade into the rim. */
	public static function cellFlare(dl:Dynamic,x:Single,y:Single,w:Single,h:Single,rgb:Int,
			started:Float,now:Float,strength:Float=1,proc:Bool=false):Void {
		var age=now-started;
		var duration=proc ? 0.46 : 0.68;
		if(started<=0 || age<0 || age>=duration || strength<=0 || w<12 || h<12) return;
		var t=age/duration;
		var alpha=Math.min(1,strength)*(1-t*t*(3-2*t));
		if(alpha<0.01) return;
		var side=Math.min(w,h);
		var inset:Single=Math.max(1.5,Math.min(4,side*0.055));
		var reach:Single=Math.min(10,side*0.19);
		var tint=UiCol.rgb(rgb);
		var core=UiCol.lighten(tint,0.72);
		// Several translucent inward strokes leave the middle of the raster readable.
		for(i in 0...4) {
			var pad:Single=inset+reach*i/4;
			var weight=(4-i)*0.055;
			ImGui.ImDrawList_AddRect(dl,ImGui.vec2(x+pad,y+pad),ImGui.vec2(x+w-pad,y+h-pad),
				UiCol.withAlpha(tint,Std.int(255*alpha*weight)),inset,reach*0.38);
		}
		var l:Single=x+inset, top:Single=y+inset, r:Single=x+w-inset, bottom:Single=y+h-inset;
		ImGui.ImDrawList_AddRect(dl,ImGui.vec2(l,top),ImGui.vec2(r,bottom),
			UiCol.withAlpha(core,Std.int(225*alpha)),inset,Math.min(2,inset));
		var perimeter=2*(r-l+bottom-top);
		var progress=1-(1-t)*(1-t);
		for(k in 0...2) {
			var distance=perimeter*(1+(k+progress)*0.5);
			for(i in 0...6) {
				var f=1-i/6;
				writePerimeterPoint((distance-i*inset*0.85)%perimeter,l,top,r,bottom);
				var p=ImGui.vec2(_px,_py);
				if(i==0) ImGui.ImDrawList_AddCircleFilled(dl,p,inset*1.65,UiCol.withAlpha(tint,Std.int(90*alpha)),12);
				ImGui.ImDrawList_AddCircleFilled(dl,p,inset*(0.35+0.55*f),
					UiCol.withAlpha(i==0?0xFFFFFF:core,Std.int(255*alpha*f*f)),8);
			}
		}
	}

	/** Distance along rect perimeter → point + outward normal into static scratch. */
	static function writePerimeterPoint(dist:Float, x0:Single, y0:Single, x1:Single, y1:Single):Void {
		var w:Single = x1 - x0;
		var h:Single = y1 - y0;
		var d:Single = dist;
		if (d < 0)
			d = 0;
		// Top edge → right
		if (d < w) {
			_px = x0 + d;
			_py = y0;
			_nx = 0;
			_ny = -1;
			return;
		}
		d -= w;
		// Right edge → down
		if (d < h) {
			_px = x1;
			_py = y0 + d;
			_nx = 1;
			_ny = 0;
			return;
		}
		d -= h;
		// Bottom edge → left
		if (d < w) {
			_px = x1 - d;
			_py = y1;
			_nx = 0;
			_ny = 1;
			return;
		}
		d -= w;
		// Left edge → up
		_px = x0;
		_py = y1 - d;
		_nx = -1;
		_ny = 0;
	}

	/**
	 * Draw text with a multi-directional shadow/glow for high legibility on 3D backgrounds.
	 */
	public static function textWithGlow(dl:Dynamic, x:Single, y:Single, text:String, color:Int, glowColor:Int = 0xCC000000):Void {
		var p = ImGui.vec2(x, y);
		// 4-point shadow pass
		ImGui.ImDrawList_AddText_Vec2(dl, ImGui.vec2(x - 1, y), glowColor, text);
		ImGui.ImDrawList_AddText_Vec2(dl, ImGui.vec2(x + 1, y), glowColor, text);
		ImGui.ImDrawList_AddText_Vec2(dl, ImGui.vec2(x, y - 1), glowColor, text);
		ImGui.ImDrawList_AddText_Vec2(dl, ImGui.vec2(x, y + 1), glowColor, text);
		// Main text pass
		ImGui.ImDrawList_AddText_Vec2(dl, p, color, text);
	}
}
