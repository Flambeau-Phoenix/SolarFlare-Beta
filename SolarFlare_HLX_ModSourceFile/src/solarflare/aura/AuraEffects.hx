package solarflare.aura;

/**
 * Evaluates AuraEffect list after the trigger computes hit/known/progress.
 */
class AuraEffects {
	public static inline var MAX:Int = 8;

	public static function ensure(a:AuraDef):Void {
		if (a == null)
			return;
		if (a.effects == null)
			a.effects = [];
		if (a.effects.length == 0) {
			if (a.dormant.get())
				a.effects.push(AuraEffect.dormantWindow(a.duration > 0.05 ? a.duration : 3));
			else if (a.visual.get())
				a.effects.push(AuraEffect.defaultWindow());
		}
		if (a.effects.length > MAX) {
			while (a.effects.length > MAX)
				a.effects.pop();
		}
	}

	public static function apply(a:AuraDef, hit:Bool, known:Bool, now:Float, prog:Float, buffLeft:Float, buffInfinite:Bool, timerRestart:Bool = false,
			cooldownDriven:Bool = false, cooldown:solarflare.aura.signal.SkillSignalSnap = null):Void {
		if (a == null)
			return;
		ensure(a);
		if (prog < 0)
			prog = 0;
		if (prog > 1)
			prog = 1;

		var showWin = false;
		var showAlert = false;
		var alertText = "";
		var iconGlow = false;
		var fxAlpha:Float = 1;
		var anyWin = false;
		var holdUntil:Float = 0;
		var holdLen:Float = 0;

		var i = 0;
		while (i < a.effects.length) {
			var e = a.effects[i];
			i++;
			if (e == null || !e.enabled.get())
				continue;
			var active = evalWhen(e, hit, known, now, a,timerRestart);
			if (!active)
				continue;
			var kind = e.kind;
			if (kind == AuraEffect.KIND_WINDOW) {
				anyWin = true;
				showWin = true;
				fxAlpha = blendAlpha(e, now, fxAlpha);
			} else if (kind == AuraEffect.KIND_ALERT) {
				showAlert = true;
				if (e.text != null && e.text.length > 0)
					alertText = e.text;
				else if (a.announce != null && a.announce.length > 0)
					alertText = a.announce;
				else
					alertText = a.displayLabel();
			} else if (kind == AuraEffect.KIND_ICON) {
				anyWin = true;
				showWin = true;
				if (e.glow.get())
					iconGlow = true;
				fxAlpha = blendAlpha(e, now, fxAlpha);
			} else if (kind == AuraEffect.KIND_AUDIO) {
				// Stored for DRM export; HudMod does not play cues.
			}
			if (e.until > now) {
				var h = e.hold > 0.05 ? e.hold : catalogHold(a, 1.5);
				if (e.until > holdUntil) {
					holdUntil = e.until;
					holdLen = h;
				}
			}
		}

		// Legacy visual gate: if there is a window/icon effect, still honor visual=false.
		if (anyWin && !a.visual.get())
			showWin = false;

		a.show = a.visual.get() && (showWin || a.alwaysOn.get());
		a.alertShow = showAlert;
		a.alertText = alertText;
		var wasGlowing=a.iconGlow;
		a.iconGlow = iconGlow;
		a.fxAlpha = fxAlpha;

		var follow = a.followBuffDuration == null || a.followBuffDuration.get();
		var drawProg = prog;
		var drawLeft = Math.NaN;
		var drawInf = false;
		if (follow && buffInfinite) {
			drawProg = 1;
			drawLeft = solarflare.SkillRemain.INFINITE_LEFT;
			drawInf = true;
		} else if (follow && Math.isFinite(buffLeft) && buffLeft > 0.02) {
			drawLeft = buffLeft;
			if (Math.isFinite(prog) && prog > 0.001 && prog < 0.999)
				drawProg = prog;
			else if (holdLen > 0.05)
				drawProg = clamp01(buffLeft / holdLen);
			else
				drawProg = clamp01(prog);
		} else if (holdUntil > now && holdLen > 0.05) {
			var rem = holdUntil - now;
			drawLeft = rem;
			drawProg = clamp01(rem / holdLen);
		}

		a.progress = drawProg;
		a.timeLeft = drawLeft;
		a.timerInfinite = drawInf;
		var rise = AuraEffectEdges.rise(known,hit,a.condWas,timerRestart);
		// Must run while condWas still holds the previous frame's edge.
		var timerEdge = AuraTimerClock.trigger(known, hit, a.condWas, a.timerStartEdge);
		if (cooldownDriven) AuraTimer.tickCooldown(a, cooldown, now);
		else AuraTimer.tick(a, hit, timerEdge || (a.timerStartEdge == 0 && timerRestart), now);
		if (AuraTimer.keepsAura(a)) {
			var running = AuraTimerClock.running(a);
			a.show = AuraTimerClock.visible(a.show, a.visual.get(), a);
			if (running) a.iconGlow = hasIconGlow(a);
		}
		// An armed condition timer owns the face countdown. The follow path above only
		// knows buff spans, which procs and untimed statuses never publish, so without
		// this a configured timer would only ever appear on the Timers board.
		if (a.timerActive && a.timerMode != AuraTimer.MODE_OFF) {
			a.timeLeft = cooldownDriven && !AuraTimerClock.running(a) ? Math.NaN : a.timerValue;
			a.timerInfinite = false;
			if (a.timerTotal > 0.001 && Math.isFinite(a.timerTotal)) {
				var frac = AuraTimer.fraction(a);
				a.progress = frac;
			}
		}
		if (cooldownDriven) {
			var cdKnown = cooldown != null && cooldown.known && cooldown.cooldownKnown;
			var cdLeft = cdKnown ? cooldown.cooldownLeft : Math.NaN;
			var cdActive = cdKnown && (cooldown.inCooldown || Math.isFinite(cdLeft) && cdLeft > 0);
			var gaugeLeft = cdLeft;
			var gaugeTotal = cdKnown ? cooldown.cooldownTotal : Math.NaN;
			// The clock's existing one-shot estimate is usable only during confirmed activity.
			if (cdKnown && cdActive && !(Math.isFinite(cdLeft) && cdLeft > 0) && AuraTimerClock.running(a)) {
				gaugeLeft = Math.max(0, a.timerEndsAt - now);
				gaugeTotal = a.timerTotal;
			}
			a.progress = AuraGaugePolicy.observe(a.gauge, a.gaugeFillMode, a.timerMode, cdKnown, cdActive,
				gaugeLeft, gaugeTotal, cdKnown ? cooldown.cooldownProgress : Math.NaN,
				a.timerTotal > 0 ? a.timerTotal : a.timerSource == AuraTimer.SRC_FIXED ? a.timerSeconds.get() : 0);
		}
		if(!a.iconGlow || !a.show || !known) a.glowStarted=0;
		else if(!wasGlowing || rise) a.glowStarted=now;
		if (rise && a.isCounter != null && a.isCounter.get()) {
			if (a.counterValue < 2147483647) {
				a.counterValue++;
				solarflare.ui.SettingsStore.markDirtyLazy();
			}
		}

		if (hit)
			a.lastHitAt = now;
		a.condWas = hit;
	}

	static inline function clamp01(v:Float):Float {
		return v < 0 ? 0 : (v > 1 ? 1 : v);
	}

	/** Drop live alert presentation + hold timers (disable / Large typed off). */
	public static function clearAlertRuntime(a:AuraDef):Void {
		if (a == null)
			return;
		a.alertShow = false;
		a.alertText = "";
		if (a.effects == null)
			return;
		for (e in a.effects) {
			if (e == null)
				continue;
			if (e.kind == AuraEffect.KIND_ALERT) {
				e.until = 0;
				e.stickyArmed = false;
			}
		}
	}

	/** Suspend window + alert presentation for a disabled aura/system. */
	public static function clearPresentation(a:AuraDef):Void {
		if (a == null)
			return;
		a.show = false;
		a.gauge.reset();
		a.glowStarted=0;
		if (a.canvasElements != null) for (el in a.canvasElements) if (el != null) el.clearVisibility();
		AuraTimer.reset(a);
		a.condWas = false;
		a.timerEventSerial = 0;
		clearAlertRuntime(a);
	}

	/** Disable Large typed / boss_alert channel and clear live text. */
	public static function disableLargeTypedAlert(a:AuraDef):Void {
		if (a == null)
			return;
		if (a.showBanner != null)
			a.showBanner.set(false);
		if (a.effects != null) {
			for (e in a.effects) {
				if (e == null || e.kind != AuraEffect.KIND_ALERT)
					continue;
				if (e.id == "boss_alert" || e.id == null || e.id.length == 0)
					e.enabled.set(false);
			}
		}
		clearAlertRuntime(a);
	}

	static function evalWhen(e:AuraEffect, hit:Bool, known:Bool, now:Float, a:AuraDef,eventRestart:Bool=false):Bool {
		if (!known && e.when != AuraEffect.WHEN_ON_RISE_HOLD && e.when != AuraEffect.WHEN_ON_FALL_HOLD
			&& e.when != AuraEffect.WHEN_STICKY) {
			if (e.when == AuraEffect.WHEN_WHILE_TRUE || e.when == AuraEffect.WHEN_WHILE_FALSE)
				return false;
		}
		var rise = AuraEffectEdges.rise(known,hit,a.condWas,eventRestart);
		var fall = AuraEffectEdges.fall(known,hit,a.condWas);
		var hold = e.hold > 0.05 ? e.hold : catalogHold(a, 1.5);

		switch (e.when) {
			case AuraEffect.WHEN_WHILE_TRUE:
				return known && hit;
			case AuraEffect.WHEN_WHILE_FALSE:
				return known && !hit;
			case AuraEffect.WHEN_ON_RISE:
				if (rise) {
					e.until = now + hold;
					return true;
				}
				return e.until > now;
			case AuraEffect.WHEN_ON_FALL:
				if (fall) {
					e.until = now + hold;
					return true;
				}
				return e.until > now;
			case AuraEffect.WHEN_ON_RISE_HOLD:
				if (rise) {
					e.until = now + hold;
					return true;
				}
				if (e.until > now)
					return true;
				return false;
			case AuraEffect.WHEN_ON_FALL_HOLD:
				if (fall) {
					e.until = now + hold;
					return true;
				}
				if (e.until > now)
					return true;
				return false;
			case AuraEffect.WHEN_STICKY:
				if (rise)
					e.stickyArmed = true;
				if (!hit)
					e.stickyArmed = false;
				return e.stickyArmed;
			default:
				return known && hit;
		}
	}

	static function catalogHold(a:AuraDef, fallback:Float):Float {
		if (a.duration > 0.05)
			return a.duration;
		var c = solarflare.cdb.CdbAuraTable.duration(a.skillId);
		if (c > 0.2)
			return c;
		return fallback;
	}

	static function blendAlpha(e:AuraEffect, now:Float, cur:Float):Float {
		var a = e.alpha != null ? e.alpha.get() : 1;
		if (a < 0.05)
			a = 0.05;
		if (a > 1)
			a = 1;
		if (e.until > now && e.hold > 0.05 && e.fadeOut > 0.01) {
			var left = e.until - now;
			if (left < e.fadeOut)
				a *= left / e.fadeOut;
		}
		return a < cur ? a : cur;
	}

	public static function syncDormantFlag(a:AuraDef):Void {
		if (a == null || a.effects == null)
			return;
		var dormant = false;
		for (e in a.effects) {
			if (e != null && e.enabled.get() && e.kind == AuraEffect.KIND_WINDOW
				&& e.when == AuraEffect.WHEN_ON_RISE_HOLD) {
				dormant = true;
				break;
			}
		}
		a.dormant.set(dormant);
	}

	public static function applyPresetCdReady(a:AuraDef, alertText:String):Void {
		if (a == null)
			return;
		a.effects = AuraEffect.presetCdReady(alertText);
		a.dormant.set(false);
		a.visual.set(true);
	}

	public static function applyPresetDormant(a:AuraDef):Void {
		if (a == null)
			return;
		var glow = takeIconGlow(a);
		a.effects = [AuraEffect.dormantWindow(a.duration > 0.05 ? a.duration : 3)];
		if (glow != null)
			a.effects.push(glow);
		a.dormant.set(true);
		a.visual.set(true);
	}

	public static function applyPresetOnCd(a:AuraDef):Void {
		if (a == null)
			return;
		var glow = takeIconGlow(a);
		var e = new AuraEffect("win", AuraEffect.KIND_WINDOW, AuraEffect.WHEN_WHILE_FALSE);
		a.effects = [e];
		if (glow != null)
			a.effects.push(glow);
		a.dormant.set(false);
		a.visual.set(true);
	}

	public static function applyPresetContinuous(a:AuraDef):Void {
		if (a == null)
			return;
		var glow = takeIconGlow(a);
		a.effects = [AuraEffect.defaultWindow()];
		if (glow != null)
			a.effects.push(glow);
		a.dormant.set(false);
		a.visual.set(true);
	}

	/** True when the Glow tile / a KIND_ICON effect asks for glow, even if live hit is false. */
	public static function hasIconGlow(a:AuraDef):Bool {
		if (a == null || a.effects == null)
			return false;
		for (e in a.effects) {
			if (e != null && e.enabled.get() && e.kind == AuraEffect.KIND_ICON && e.glow.get())
				return true;
		}
		return false;
	}

	/** Persist Glow through a KIND_ICON effect so AuraEffects.apply cannot wipe the tile. */
	public static function setIconGlow(a:AuraDef, on:Bool):Void {
		if (a == null)
			return;
		AuraEffects.ensure(a);
		var found:AuraEffect = null;
		for (e in a.effects) {
			if (e != null && e.kind == AuraEffect.KIND_ICON) {
				found = e;
				break;
			}
		}
		if (!on) {
			if (found != null)
				found.glow.set(false);
			a.iconGlow = false;
			return;
		}
		if (found == null) {
			found = new AuraEffect("glow", AuraEffect.KIND_ICON, windowWhen(a));
			a.effects.push(found);
		}
		found.enabled.set(true);
		found.glow.set(true);
	}

	static function windowWhen(a:AuraDef):String {
		if (a.effects != null) {
			for (e in a.effects) {
				if (e != null && e.kind == AuraEffect.KIND_WINDOW)
					return e.when;
			}
		}
		return AuraEffect.WHEN_WHILE_TRUE;
	}

	static function takeIconGlow(a:AuraDef):AuraEffect {
		if (a == null || a.effects == null)
			return null;
		for (e in a.effects) {
			if (e != null && e.kind == AuraEffect.KIND_ICON && e.glow.get())
				return e;
		}
		return null;
	}
}
