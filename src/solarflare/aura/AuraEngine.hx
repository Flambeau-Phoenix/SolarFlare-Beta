package solarflare.aura;

import solarflare.EngineSkillId;
import solarflare.HealthCache;
import solarflare.cdb.CdbAuraTable;
import solarflare.chaincast.Chaincast;
import solarflare.combo.Combo;
import solarflare.combatlog.CombatLogCache;
import solarflare.combatlog.CombatLogLine;
import solarflare.conduit.Conduit;
import solarflare.geaux.GeauxCache;
import sys.FileSystem;
import sys.io.File;
import solarflare.aura.signal.AuraRuleCodec;
import solarflare.aura.signal.AuraRuleEvaluator;
import solarflare.aura.signal.AuraConditionValidator;
import solarflare.aura.signal.AuraSignalFrame;
import solarflare.aura.signal.AuraSignalFrameBuilder;
import imgui.ref.BoolRef;
import imgui.ref.FloatRef;

class AuraEngine {
	public static inline var MAX:Int = AuraLimits.MAX_AURAS;
	static inline var STATUS_HOLD:Float = 0.18;
	static var frame:AuraSignalFrame;
	static var timerHero:Dynamic;
	static var timerOwnerGeneration:Int = -1;
	static var targetStatusGeneration:Int=-1;
	static var myTypeGeneration:Int=-1;
	static var enemyTypeGeneration:Int=-1;

	/** Explicit runtime initialization; called by AuraConfig construction. */
	public static function initialize():Void {
		if (frame == null)
			frame = new AuraSignalFrame();
	}

	/** Last frozen signal frame for read-only builder pickers/value display. */
	public static function signalFrame():AuraSignalFrame return frame;

	public static function resetWeaponEquipment():Void {
		WeaponEquipmentCache.reset();
		if (frame == null) return;
		for (i in 0...frame.weaponCount) frame.weapons[i].reset();
		frame.weaponCount = 0;
	}

	public static function tick(cfg:AuraConfig):Void {
		if (cfg == null || cfg.auras == null)
			return;
		if (!cfg.enabled.get() && !solarflare.ObserveDemand.auraBuilderOpen) {
			resetWeaponEquipment();
			solarflare.aura.signal.CombatStateTracker.reset();
			clearAllPresentation(cfg);
			return;
		}
		var now = stamp();
		if (timerHero != HealthCache.localHero || timerOwnerGeneration != HealthCache.statusOwnerGen) {
			timerHero = HealthCache.localHero;
			timerOwnerGeneration = HealthCache.statusOwnerGen;
			clearAllPresentation(cfg);
		}
		initialize();
		if (solarflare.ObserveDemand.aurasNeedEnemyCast)
			EnemyCastCache.tick(now);
		AuraSignalFrameBuilder.build(frame, now);
		// Prepare tokens for synthetic previews even when the selected aura is disabled.
		if (solarflare.ObserveDemand.auraBuilderOpen)
			for (a in cfg.auras) if (a != null && (!cfg.enabled.get() || !a.enabled.get())) prepareVariables(a);
		if(myTypeGeneration!=frame.myStatusTypeGeneration || enemyTypeGeneration!=frame.enemyStatusTypeGeneration) {
			for(a in cfg.auras) if(a!=null && ((myTypeGeneration!=frame.myStatusTypeGeneration && usesTypeSignal(a,"statusType.present"))
				|| (enemyTypeGeneration!=frame.enemyStatusTypeGeneration && usesTypeSignal(a,"target.statusType.present")))) clearTargetPresentation(a);
			myTypeGeneration=frame.myStatusTypeGeneration; enemyTypeGeneration=frame.enemyStatusTypeGeneration;
		}
		if (targetStatusGeneration!=frame.targetStatusGeneration) {
		 targetStatusGeneration=frame.targetStatusGeneration;
		 for(a in cfg.auras) if(a!=null && usesTargetStatus(a)) clearTargetPresentation(a);
		}
		if (!cfg.enabled.get()) {
			clearAllPresentation(cfg);
			return;
		}
		var n = cfg.auras.length;
		if (n > MAX)
			n = MAX;
		var i = 0;
		while (i < n) {
			var current = cfg.auras[i];
			// A disarmed Aura Set silences its auras without touching their own enabled flag.
			if (current != null && current.fight != null && current.fight.length > 0 && !cfg.setActive(current.fight)) {
				resetVariables(current);
				AuraEffects.clearPresentation(current);
				i++;
				continue;
			}
			try
				eval(cfg.auras[i], now)
			catch (_:Dynamic) {
				var a = cfg.auras[i];
				if (a != null) {
					resetVariables(a);
					AuraEffects.clearPresentation(a);
				}
			}
			i++;
		}
		try observeStates(cfg, n) catch (_:Dynamic) {}
		try observeLayers(cfg, n, now) catch (_:Dynamic) {}
	}

	/**
	 * Canvas layers with animation: note when each one appears or goes away (restarting fades when the whole
	 * aura reappears) and fire its sound cue. The renderer turns these timestamps into fades.
	 */
	static function observeLayers(cfg:AuraConfig, n:Int, now:Float):Void {
		for (i in 0...n) {
			var a = cfg.auras[i];
			if (a == null || a.canvasElements == null) continue;
			var showing = a.enabled.get() && a.show;
			if (showing != a.layersShowing) {
				a.layersShowing = showing;
				for (el in a.canvasElements) if (el != null) el.resetAnimation();
			}
			if (!showing) continue;
			var sid = a.activeState;
			for (el in a.canvasElements) {
				if (el == null || !el.hasAnimation()) continue;
				var event = el.trackVisibility(el.visible(false, sid), now);
				if (event == 1 && el.soundShow.length > 0) AuraSoundPlayer.play(el.soundShow, el.soundVolume);
				else if (event == -1 && el.soundHide.length > 0) AuraSoundPlayer.play(el.soundHide, el.soundVolume);
			}
		}
	}

	/**
	 * Second pass, after every aura has settled this tick: publish which auras are showing, then let each
	 * stateful canvas aura pick its look. States never change `show`, so auras that depend on each other
	 * cannot feed back into one another.
	 */
	static function observeStates(cfg:AuraConfig, n:Int):Void {
		var any = false;
		for (i in 0...n) { var a = cfg.auras[i]; if (a != null && a.states != null && a.states.length > 0) { any = true; break; } }
		if (!any) {
			for (i in 0...n) { var a = cfg.auras[i]; if (a != null && a.activeState != "") a.activeState = ""; }
			return;
		}
		frame.auraShowing.clear();
		frame.auraRules.clear();
		for (i in 0...n) {
			var a = cfg.auras[i];
			if (a == null || a.id == null) continue;
			frame.auraShowing.set(a.id, a.enabled.get() && a.show);
			if (a.rule != null && a.ruleResult != null) frame.auraRules.set(a.id, a.ruleResult);
		}
		for (i in 0...n) {
			var a = cfg.auras[i];
			if (a == null) continue;
			a.activeState = a.states != null && a.states.length > 0 && a.enabled.get() ? AuraStateSelect.pick(a.states, frame) : "";
		}
	}

	static function clearAllPresentation(cfg:AuraConfig):Void {
		if (cfg == null || cfg.auras == null)
			return;
		var i = 0;
		var n = cfg.auras.length;
		if (n > MAX)
			n = MAX;
		while (i < n) {
			if (cfg.auras[i] != null) resetVariables(cfg.auras[i]);
			AuraEffects.clearPresentation(cfg.auras[i]);
			i++;
		}
	}

	static function resetVariables(a:AuraDef):Void {
		if (a.variables.length == 0) return;
		for (v in a.variables) v.reset();
		if (a.canvasElements != null) for (el in a.canvasElements) if (el != null) {
			el.imageMatch = null;
			if (el.variableText != null) el.variableText.refresh(el.wholeTime);
		}
	}

	static function prepareVariables(a:AuraDef):Void {
		if (a.canvasElements == null) return;
		for (el in a.canvasElements) if (el != null && el.kind == "text") {
			if (a.variables.length == 0 && el.variableId == "") { el.variableText = null; continue; }
			if (el.variableText == null) el.variableText = new AuraVariableText();
			el.variableText.prepare(el.content,a.variables,el.variableId);
		}
	}

	static function eval(a:AuraDef, now:Float):Void {
		if (a == null) return;
		if (!a.enabled.get()) {
			resetVariables(a);
			AuraEffects.clearPresentation(a);
			return;
		}
		prepareVariables(a);
		AuraVariables.observe(a.variables,frame);
		a.canvasEffects.refresh(a.canvasElements);
		if (a.canvasElements != null) for (el in a.canvasElements) if (el != null) {
			if (el.variableText != null) el.variableText.refresh(el.wholeTime);
			if (el.kind == "icon" && el.variableId != "") el.observeImage(AuraVariableDef.find(a.variables,el.variableId));
			el.observeVisibility(frame);
		}
		a.resolvedIcon = "";
		if (a.rule != null) {
			evalDeclarative(a, now);
			return;
		}
		var hit = false;
		var known = false;
		var scriptSerial=0;
		var prog:Float = 1;
		var stacks = 1;
		// Seconds remaining published by triggers that know one; NaN leaves the aura timerless.
		var sourceLeft = Math.NaN;
		var t = a.trigger;
		if (t == "resource") {
			var rr = resourceRatio(a.resource);
			known = rr.ok;
			if (known) {
				hit = a.op == "above" ? rr.r >= a.pct / 100.0 : rr.r <= a.pct / 100.0;
				prog = rr.r;
			}
		} else if (t == "prayer") {
			known = PrayerCache.active;
			if (known)
				hit = prayerReady(a.skillId);
			prog = hit ? 1 : 0;
		} else if (t == "cooldown") {
			var cd = cooldownState(a, now);
			known = cd.ok;
			if (known) {
				hit = cd.ready;
				prog = cd.progress;
				sourceLeft = cd.left;
				if (a.resolvedIcon.length == 0 && cd.icon.length > 0)
					a.resolvedIcon = cd.icon;
			}
		} else if (t == "status") {
			var st = AuraStatusCache.find(a.skillId);
			var hold = catalogHold(a, STATUS_HOLD);
			if (st != null) {
				known = true;
				hit = statusStackHit(a, st.stacks);
				prog = statusProgress(a, st);
				stacks = st.stacks;
				if (hit && !a.dormant.get()) {
					a.lastHitAt = now;
					a.until = now + hold;
				}
				if (st.id.length > 0)
					a.resolvedIcon = st.id;
			} else if (!a.dormant.get() && now < a.until) {
				known = true;
				hit = true;
				prog = hold > 0.05 ? clamp01((a.until - now) / hold) : a.progress;
				stacks = a.stacks;
			} else
				known = HealthCache.localHero != null;
		} else if (t == "combatlog") {
			var hold = logHold(a, now);
			known = true;
			hit = hold.hit;
			prog = hold.progress;
			sourceLeft = hold.left;
		} else if (t == "combo") {
			known = ComboPointsCache.valid;
			if (known) {
				var need = Std.int(a.pct);
				if (need < 1)
					need = ComboPointsCache.max;
				hit = ComboPointsCache.current >= need;
				prog = ComboPointsCache.max > 0 ? ComboPointsCache.current / ComboPointsCache.max : 0;
				stacks = ComboPointsCache.current;
			}
		} else if (t == "chaincast") {
			known = ChaincastCache.valid || ChaincastCache.active;
			if (ChaincastCache.valid) {
				var wantReady = a.skillId != null && a.skillId.toLowerCase().indexOf("ready") >= 0;
				if (wantReady)
					hit = ChaincastCache.ready;
				else {
					var need = Std.int(a.pct);
					if (need < 1)
						need = ChaincastCache.max;
					hit = ChaincastCache.ready || ChaincastCache.current >= need;
				}
				prog = ChaincastCache.ready ? 1 : (ChaincastCache.max > 0 ? ChaincastCache.current / ChaincastCache.max : 0);
				stacks = ChaincastCache.ready ? ChaincastCache.max : ChaincastCache.current;
			}
		} else if (t == "conduit") {
			known = ConduitCache.valid || ConduitCache.active;
			if (ConduitCache.valid) {
				var need = Std.int(a.pct);
				if (need < 1)
					need = 1;
				var stacksNow = ConduitCache.powerStacks > 0 ? ConduitCache.powerStacks : ConduitCache.filledCount;
				hit = stacksNow >= need || (need == 1 && ConduitCache.filledCount > 0);
				if (ConduitCache.powerStacks > 0)
					prog = ConduitCache.powerStacks / ConduitCache.POWER_MAX;
				else if (ConduitCache.slotCount > 0)
					prog = ConduitCache.filledCount / ConduitCache.slotCount;
				else
					prog = 0;
				stacks = stacksNow;
			}
		} else if (t == "script" || t == "custom") {
			var scriptResult=solarflare.scripting.ScriptEngine.evaluate(a.skillId,frame);
			known = scriptResult.known;
			hit = scriptResult.value;
			scriptSerial=scriptResult.eventSerial;
			prog = hit ? 1.0 : 0.0;
		}
		if (!known)
			hit = false;
		if (a.invert.get())
			hit = known && !hit;
		var buffLeft = sourceLeft;
		var buffInf = false;
		if (t == "status") {
			var stBuff = AuraStatusCache.find(a.skillId);
			if (stBuff != null && stBuff.durationKnown) {
				buffLeft = stBuff.left;
				buffInf = stBuff.infinite;
				if (!Math.isFinite(prog) || prog <= 0)
					prog = stBuff.progress;
			}
		}
		// Status-hold fallback keeps a countdown alive while the catalog hold drains.
		if (!Math.isFinite(buffLeft) && hit && !a.dormant.get() && a.until > now)
			buffLeft = a.until - now;
		var gated = AuraActivationGate.combine(known, hit, AuraActivationGate.read(a.activationGate, frame));
		if (a.activationGate != "none") { known = gated >= 0; hit = gated == 1; }
		var scriptRestart=known && hit && !a.invert.get() && scriptSerial>0 && scriptSerial!=a.timerEventSerial;
		if(scriptSerial>0) a.timerEventSerial=scriptSerial;
		AuraEffects.apply(a, hit, known, now, prog, buffLeft, buffInf, scriptRestart, t == "cooldown",
			t == "cooldown" ? frame.findSkill(a.skillId) : null);
		enforceActivationGate(a, known, hit);
		a.stacks = stacks < 1 ? 1 : stacks;
		if (a.resolvedIcon.length == 0) {
			if (a.iconId != null && a.iconId.length > 0)
				a.resolvedIcon = a.iconId;
			else if (a.plate != null && a.plate.length > 0)
				a.resolvedIcon = a.plate;
			else if (a.skillId != null && a.skillId.length > 0 && t!="script" && t!="custom")
				a.resolvedIcon = a.skillId;
		}
	}

	static function clearTargetPresentation(a:AuraDef):Void {
	 AuraEffects.clearPresentation(a); a.until=0; a.lastHitAt=0; a.stacks=0; a.timeLeft=Math.NaN;
	 if(a.effects!=null) for(e in a.effects) if(e!=null) { e.until=0; e.stickyArmed=false; }
	}
	static function usesTargetStatus(a:AuraDef):Bool {
	 if(a.rule!=null) for(c in a.rule.conditions) if(c!=null && StringTools.startsWith(c.signal,"target.status.")) return true;
	 if(a.canvasElements!=null) for(el in a.canvasElements) if(el!=null && el.visibilityRule!=null) for(c in el.visibilityRule.conditions) if(c!=null && StringTools.startsWith(c.signal,"target.status.")) return true;
	 return false;
	}
	static function usesTypeSignal(a:AuraDef,signal:String):Bool {
	 if(a.rule!=null) for(c in a.rule.conditions) if(c!=null && c.signal==signal) return true;
	 if(a.canvasElements!=null) for(el in a.canvasElements) if(el!=null && el.visibilityRule!=null) for(c in el.visibilityRule.conditions) if(c!=null && c.signal==signal) return true;
	 return false;
	}
	static function evalDeclarative(a:AuraDef, now:Float):Void {
		AuraRuleEvaluator.evaluate(a.rule, frame, a.ruleResult, AuraTimer.keepsAura(a) && a.timerSource == AuraTimer.SRC_FIXED);
		if (a.ruleResult.code == INVALID_RULE) { AuraEffects.clearPresentation(a); return; }
		var hit = a.ruleResult.hit;
		var known = a.ruleResult.known;
		if (a.activationGate != "none") {
			var gated = AuraActivationGate.combine(known, hit, AuraActivationGate.read(a.activationGate, frame));
			known = gated >= 0; hit = gated == 1;
		}
		if (!known && (usesTargetStatus(a) || usesTypeSignal(a,"statusType.present") || usesTypeSignal(a,"target.statusType.present"))) { clearTargetPresentation(a); return; }
		var prog = a.ruleResult.progress;
		if (!Math.isFinite(prog)) prog = hit ? 1 : 0;
		var stacks = a.ruleResult.stacks > 0 ? a.ruleResult.stacks : (hit ? 1 : 0);
		var buffLeft = a.ruleResult.timeLeft;
		var buffInf = Math.isFinite(buffLeft) && buffLeft < 0;
		var serial = a.ruleResult.eventSerial;
		var restart = hit && serial > 0 && serial != a.timerEventSerial;
		if (serial > 0) a.timerEventSerial = serial;
		var pi = a.rule.presentationSource;
		if (pi < 0 || pi >= a.rule.conditions.length) pi = 0;
		var presentation = a.rule.conditions.length > 0 ? a.rule.conditions[pi] : null;
		if(presentation!=null && StatusTypeDemand.isTypeSignal(presentation.signal)) stacks=0;
		if(presentation!=null && presentation.signal=="target.status.stacks" && a.ruleResult.stacks>=0) stacks=a.ruleResult.stacks;
		if(presentation!=null && presentation.signal=="dash.charges" && a.ruleResult.stacks>=0) stacks=a.ruleResult.stacks;
		var cooldownDriven = presentation != null && AuraTimingReferencePolicy.isCooldown(presentation.signal);
		AuraEffects.apply(a, hit, known, now, prog, buffLeft, buffInf, restart, cooldownDriven,
			cooldownDriven ? (StringTools.startsWith(presentation.signal,"dash.") ? AuraMovementObserver.cooldown : frame.findSkill(presentation.subject)) : null);
		enforceActivationGate(a, known, hit);
		a.stacks = stacks;
		if (a.iconId != null && a.iconId.length > 0) {
			a.resolvedIcon = a.iconId;
		} else if (a.rule.conditions != null && a.rule.conditions.length > 0) {
			var pi = a.rule.presentationSource;
			if (pi < 0 || pi >= a.rule.conditions.length) pi = 0;
			var c = a.rule.conditions[pi];
			if(c!=null && StringTools.startsWith(c.signal,"dash.")) a.resolvedIcon=frame.dashId;
			else if (c != null && c.subject != null && c.subject.length > 0) a.resolvedIcon = c.subject;
		}
		resolveIconFallback(a);
	}

	static function enforceActivationGate(a:AuraDef, known:Bool, hit:Bool):Void {
		// Timers keep running, but neither their hold nor Always On bypasses an explicit AND requirement.
		if (a.activationGate != "none" && (!known || !hit)) { a.show = false; a.alertShow = false; a.iconGlow = false; }
	}
	static function resolveIconFallback(a:AuraDef):Void {
		if (a.resolvedIcon.length > 0) return;
		if (a.iconId != null && a.iconId.length > 0) a.resolvedIcon = a.iconId;
		else if (a.plate != null && a.plate.length > 0) a.resolvedIcon = a.plate;
		else if (a.skillId != null && a.skillId.length > 0) a.resolvedIcon = a.skillId;
	}

	/**
	 * Continuous / dormant visibility is handled by AuraEffects (legacy applyVisibility kept
	 * only for reference during migration — call site uses AuraEffects.apply).
	 */
	static function applyVisibility(a:AuraDef, hit:Bool, known:Bool, now:Float, prog:Float):Void {
		AuraEffects.apply(a, hit, known, now, prog, Math.NaN, false);
	}

	static function resourceRatio(which:String):{ok:Bool, r:Float} {
		if (which == "rage")
			return {ok: HealthCache.rageValid, r: HealthCache.rageRatio()};
		if (which == "spark")
			return {ok: HealthCache.sparkValid, r: HealthCache.sparkRatio()};
		if (which == "mana")
			return {ok: HealthCache.manaValid, r: HealthCache.manaRatio()};
		if (which == "shield") {
			if (!HealthCache.valid)
				return {ok: false, r: 0};
			var cap = HealthCache.max > 0 ? HealthCache.max : 1;
			return {ok: true, r: clamp01(HealthCache.shield / cap)};
		}
		return {ok: HealthCache.valid, r: HealthCache.ratio()};
	}

	static function prayerReady(id:String):Bool {
		if (!PrayerCache.active)
			return false;
		if (id == null || StringTools.trim(id).length == 0)
			return PrayerCache.anyReady();
		var k = PrayerCache.prayerKind(id);
		if (k == "life")
			return PrayerCache.lifeReady;
		if (k == "shield")
			return PrayerCache.shieldReady;
		if (k == "smite")
			return PrayerCache.smiteReady;
		if (PrayerCache.isPrayerId(id))
			return PrayerCache.prayerReady(id);
		var s = id.toLowerCase();
		if (s == "any" || s == "prayer")
			return PrayerCache.anyReady();
		return false;
	}

	static function cooldownState(a:AuraDef, now:Float):{ok:Bool, ready:Bool, progress:Float, icon:String, left:Float} {
		var snap = frame.findSkill(a.skillId);
		if (snap != null && snap.known && snap.cooldownKnown) {
			var ready = snap.ready;
			if (a.requireAfford.get() && ready && !snap.affordable)
				ready = false;
			var prog = snap.cooldownProgress;
			var icon = snap.aliasId.length > 0 ? snap.aliasId : snap.rawId;
			return {ok: true, ready: ready, progress: clamp01(prog), icon: icon, left: snap.cooldownLeft};
		}
		return {ok: false, ready: false, progress: 0, icon: "", left: Math.NaN};
	}

	static function trackedUntil(id:String):Float {
		if (id == null || id.length == 0)
			return Math.NaN;
		if (GeauxCache.cdUntil.exists(id))
			return GeauxCache.cdUntil.get(id);
		var shown = EngineSkillId.display(id);
		if (shown.length > 0 && shown != id && GeauxCache.cdUntil.exists(shown))
			return GeauxCache.cdUntil.get(shown);
		return Math.NaN;
	}

	static function logHold(a:AuraDef, now:Float):{hit:Bool, progress:Float, left:Float} {
		var want = a.skillId != null ? StringTools.trim(a.skillId) : "";
		if (want.length < 2)
			return {hit: false, progress: 0, left: Math.NaN};
		var hold = catalogHold(a, 3);
		// Per call, not per line: the aura's id lowered and display-mapped once.
		var wantLow = want.toLowerCase();
		var wantDisp = EngineSkillId.display(want).toLowerCase();
		var bestT = -1.0;
		var i = CombatLogCache.lineCount() - 1;
		while (i >= 0) {
			var line:CombatLogLine = CombatLogCache.lineAt(i);
			i--;
			if (line == null)
				continue;
			// Chronological ring: everything older is outside the hold window too.
			if (line.t + hold < now)
				break;
			// Newest match first, i.e. the latest hit the old max-t scan was looking for.
			if (logLineMatch(wantLow, wantDisp, line)) {
				bestT = line.t;
				break;
			}
		}
		if (bestT < 0)
			return {hit: false, progress: 0, left: Math.NaN};
		var left = (bestT + hold) - now;
		if (left < 0)
			left = 0;
		return {hit: true, progress: hold > 0.05 ? clamp01(left / hold) : 1, left: left};
	}

	/** `wantLow` / `wantDisp`: the aura id lowered, and its display name lowered (precomputed). */
	static function logLineMatch(wantLow:String, wantDisp:String, line:CombatLogLine):Bool {
		if (line.sourceRole != CombatLogCache.ROLE_YOU && line.targetRole != CombatLogCache.ROLE_YOU)
			return false;
		if (idEq(wantLow, wantDisp, line.skillId) || idEq(wantLow, wantDisp, line.skillLabel)
				|| idEq(wantLow, wantDisp, line.skillName))
			return true;
		if (wantLow.length < 3)
			return false;
		return contains(line.skillId, wantLow) || contains(line.skillLabel, wantLow) || contains(line.skillName, wantLow);
	}

	static function idEq(w:String, wd:String, have:String):Bool {
		if (w == null || have == null || have.length == 0)
			return false;
		var h = have.toLowerCase();
		if (w == h)
			return true;
		var hd = EngineSkillId.display(have).toLowerCase();
		if (wd.length > 0 && hd.length > 0 && wd == hd)
			return true;
		if (wd.length > 0 && h == wd)
			return true;
		if (hd.length > 0 && w == hd)
			return true;
		return false;
	}

	static function contains(have:String, wantLow:String):Bool {
		if (have == null || have.length == 0)
			return false;
		return have.toLowerCase().indexOf(wantLow) >= 0;
	}

	/** duration 0 = CastleDB length. pct > 16 on status is leftover resource default → any stacks. */
	static function catalogHold(a:AuraDef, fallback:Float):Float {
		if (a.duration > 0.05)
			return a.duration;
		var c = CdbAuraTable.duration(a.skillId);
		if (c > 0.2)
			return c;
		return fallback;
	}

	static function statusStackHit(a:AuraDef, stacks:Int):Bool {
		if (a.pct < 1 || a.pct > 16)
			return true;
		var need = Std.int(a.pct);
		if (need < 1)
			need = 1;
		if (a.op == "below")
			return stacks <= need;
		return stacks >= need;
	}

	static function statusProgress(a:AuraDef, st:AuraStatusSnap):Float {
		if (st == null)
			return 1;
		var max = CdbAuraTable.duration(a.skillId);
		if (st.left > 0.05 && max > 0.05)
			return clamp01(st.left / max);
		return st.progress;
	}

	static function clamp01(v:Float):Float {
		if (v < 0)
			return 0;
		if (v > 1)
			return 1;
		return v;
	}

	public static function aurasDir():String {
		try {
			return haxe.io.Path.join([solarflare.ui.ModPaths.modDir(), "auras"]);
		} catch (_:Dynamic) {
			return haxe.io.Path.join([Sys.getCwd(), "hlx", "mods", "SolarFlare", "auras"]);
		}
	}

	public static function toObj(a:AuraDef):Dynamic {
		if (a == null)
			return {};
		try {
			return toObjUnsafe(a);
		} catch (_:Dynamic) {
			return minimalObj(a);
		}
	}

	/** File shares must surface serialization failures instead of exporting a fallback Aura. */
	public static function toObjStrict(a:AuraDef):Dynamic {
		if(a==null) throw "Cannot share a missing Aura.";
		return toObjUnsafe(a);
	}
	static function toObjUnsafe(a:AuraDef):Dynamic {
		AuraEffects.ensure(a);
		var fx:Array<Dynamic> = [];
		var i = 0;
		while (i < a.effects.length) {
			var e = a.effects[i];
			if (e != null)
				fx.push(e.toObj());
			i++;
		}
		var obj:Dynamic = {
			id: safeString(a.id),
			name: safeString(a.name),
			enabled: boolRef(a.enabled, true),
			trigger: safeString(a.trigger, "resource"),
			skillId: safeString(a.skillId),
			resource: safeString(a.resource, "hp"),
			op: safeString(a.op, "below"),
			pct: a.pct,
			duration: a.duration,
			region: safeString(a.region, "bar"),
			iconId: safeString(a.iconId),
			invert: boolRef(a.invert, false),
			requireAfford: boolRef(a.requireAfford, true),
			dormant: boolRef(a.dormant, false),
			alwaysOn: boolRef(a.alwaysOn, false),
			activationGate: safeString(a.activationGate, "none"),
			visual: boolRef(a.visual, true),
			audio: boolRef(a.audio, false),
			cue: safeString(a.cue),
			// Keep the DRM alias compatible while iconId remains authoritative.
			plate: safeString(a.iconId != null && a.iconId.length > 0 ? a.iconId : a.plate),
			announce: safeString(a.announce),
			fight: safeString(a.fight),
			volume: floatRef(a.volume, 1),
			opacity: floatRef(a.opacity, 1),
			scale: floatRef(a.scale, 1),
			showIcon: boolRef(a.showIcon, true),
			progressRing: boolRef(a.progressRing, true),
			showCountdown: boolRef(a.showCountdown, false),
			useGlobalCountdown: boolRef(a.useGlobalCountdown, false),
			countdownScale: floatRef(a.countdownScale, 1),
			countdownPlace: a.countdownPlace,
			timerMode: a.timerMode,
			timerSource: a.timerSource,
			timerSeconds: floatRef(a.timerSeconds, 60),
			timerStartEdge: a.timerStartEdge,
			timerBoard: boolRef(a.timerBoard, true),
			timerKeepExpired: floatRef(a.timerKeepExpired, 3),
			showFuse: boolRef(a.showFuse, false),
			fuseBottom: boolRef(a.fuseBottom, false),
			followBuffDuration: boolRef(a.followBuffDuration, true),
			glowColor: a.glowColor,
			glowStyle: AuraGlowStyle.normalize(a.glowStyle),
			glowStrength: floatRef(a.glowStrength, 1),
			glowOuter: floatRef(a.glowOuter, 12),
			glowInner: floatRef(a.glowInner, 0),
			textSize: floatRef(a.textSize, 24),
			stackCounter: boolRef(a.stackCounter, false),
			stackScale: floatRef(a.stackScale, 1),
			stackPlace: a.stackPlace,
			counterPlace: a.counterPlace,
			counterScale: floatRef(a.counterScale, 1),
			showLabel: boolRef(a.showLabel, true),
			isCounter: boolRef(a.isCounter, false),
			bannerText: safeString(a.bannerText),
			bannerScale: floatRef(a.bannerScale, 1.15),
			showBanner: boolRef(a.showBanner, false),
			keyText: safeString(a.keyText),
			showKey: boolRef(a.showKey, true),
			effects: fx,
			w: floatRef(a.w, 96),
			h: floatRef(a.h, 96)
		};
		if (a.group != null && a.group.length > 0)
			Reflect.setField(obj, "group", a.group);
		if (a.variables.length > 0) Reflect.setField(obj, "variables", [for (v in a.variables) v.toObj()]);
		if (a.canvasElements != null && a.canvasElements.length > 0) {
			var canvas:Array<Dynamic> = [];
			var ci = 0;
			while (ci < a.canvasElements.length) {
				var el = a.canvasElements[ci];
				if (el != null)
					canvas.push(el.toObj());
				ci++;
			}
			Reflect.setField(obj, "canvasElements", canvas);
		}
		if (a.states != null && a.states.length > 0)
			Reflect.setField(obj, "states", [for (st in a.states) if (st != null) st.toObj()]);
		if (a.chrome != null) {
			Reflect.setField(obj, "referenceWidth", a.chrome.referenceWidth);
			Reflect.setField(obj, "referenceHeight", a.chrome.referenceHeight);
			Reflect.setField(obj, "x", floatRef(a.chrome.x, 0));
			Reflect.setField(obj, "y", floatRef(a.chrome.y, 0));
			Reflect.setField(obj, "lock", boolRef(a.chrome.locked, false));
			Reflect.setField(obj, "transparent", boolRef(a.chrome.transparent, false));
		}
		if (a.gaugeFillMode != AuraGaugePolicy.FOLLOW) Reflect.setField(obj, "gaugeFillMode", a.gaugeFillMode);
		if (a.rule != null)
			Reflect.setField(obj, "rule", AuraRuleCodec.toObj(a.rule));
		return obj;
	}

	static function minimalObj(a:AuraDef):Dynamic {
		return {
			id: safeString(a.id, "aura"),
			name: safeString(a.name, "Aura"),
			enabled: true,
			trigger: "resource",
			resource: "hp",
			op: "below",
			pct: 35,
			duration: 3,
			region: "bar"
		};
	}

	static function boolRef(r:Null<BoolRef>, fallback:Bool):Bool {
		if (r == null)
			return fallback;
		try {
			return r.get();
		} catch (_:Dynamic) {
			return fallback;
		}
	}

	static function floatRef(r:Null<FloatRef>, fallback:Float):Float {
		if (r == null)
			return fallback;
		try {
			return r.get();
		} catch (_:Dynamic) {
			return fallback;
		}
	}

	static function safeString(s:Null<String>, ?fallback:String = ""):String {
		if (s == null)
			return fallback;
		try {
			var out = StringTools.trim(s);
			return out.length > 0 ? out : fallback;
		} catch (_:Dynamic) {
			return fallback;
		}
	}

	public static function saveAll(cfg:AuraConfig):Void {
		if (cfg == null)
			return;
		try {
			var dir = aurasDir();
			if (!FileSystem.exists(dir))
				FileSystem.createDirectory(dir);
			var i = 0;
			while (i < cfg.auras.length) {
				var a = cfg.auras[i];
				File.saveContent(haxe.io.Path.join([dir, a.id + ".json"]), haxe.Json.stringify(toObj(a), null, "  "));
				i++;
			}
		} catch (_:Dynamic) {}
	}

	public static function loadAll(cfg:AuraConfig):Void {
		if (cfg == null)
			return;
		try {
			var dir = aurasDir();
			if (!FileSystem.exists(dir) || !FileSystem.isDirectory(dir))
				return;
			for (name in FileSystem.readDirectory(dir)) {
				if (!StringTools.endsWith(name.toLowerCase(), ".json"))
					continue;
				var raw = File.getContent(haxe.io.Path.join([dir, name]));
				var d:Dynamic = haxe.Json.parse(raw);
				if (d == null || d.id == null)
					continue;
				if (cfg.find(Std.string(d.id)) != null)
					continue;
				var a = AuraConfig.fromDyn(d);
				if (cfg.auras.length < MAX)
					cfg.auras.push(a);
			}
		} catch (_:Dynamic) {}
	}

	static function stamp():Float {
		try
			return haxe.Timer.stamp()
		catch (_:Dynamic)
			return Date.now().getTime() / 1000.0;
	}
}
