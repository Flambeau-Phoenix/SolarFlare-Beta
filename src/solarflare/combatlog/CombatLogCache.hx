package solarflare.combatlog;

import solarflare.HealthCache;
import solarflare.FieldWalk;
import solarflare.cdb.CdbUnitNames;

import solarflare.geaux.GeauxCache;
import solarflare.getrifty.GetRifty;
import solarflare.target.TargetSnap;
import solarflare.target.RecentTargetCache;
import solarflare.ui.GameIcons;

/**
 * Ring of combat events. Hooks write snapshots; draw never walks engine objects.
 * Also freezes the local hero's current target into TargetSnap each tick.
 */
class CombatLogCache {
	public static inline var HOOK_EVENT_LINE:Int = 1;
	public static inline var KIND_CAST:Int = 0;
	public static inline var KIND_HIT:Int = 1;
	/** Rift enter/leave / boss-fight edge — recorder-only convict, not overlay spam. */
	public static inline var KIND_ENCOUNTER:Int = 2;

	public static inline var ROLE_UNKNOWN:Int = 0;
	public static inline var ROLE_YOU:Int = 1;
	public static inline var ROLE_PLAYER:Int = 2;
	public static inline var ROLE_ENEMY:Int = 3;

	static inline var CAP:Int = 200;
	static inline var DEDUPE_S:Float = 0.08;

	static var lines:Array<CombatLogLine> = [];
	static var writeAt:Int = 0;
	static var count:Int = 0;
	public static var latestSequence(default, null):Float = 0;
	static var currentTarget:Dynamic = null;
	
	static var lastTargetRef:Dynamic = null;
	static var targetSnap:TargetSnap = new TargetSnap();
	static var targetSnapOut:TargetSnap = new TargetSnap();
	static var drawLinesBuf:Array<CombatLogLine> = [];
	/** One-shot kill victim kind for aura frame (cleared on consume). */
	static var pendingKillKind:String = "";

	/** Frozen target for HUD/aura consumers. Draw-safe copy. */
	public static function currentTargetSnap():TargetSnap {
		targetSnapOut.copyFrom(targetSnap);
		return targetSnapOut;
	}

	/** Consume pending kill kind pulse (empty if none since last consume). */
	public static function consumeKillKind():String {
		var k = pendingKillKind;
		pendingKillKind = "";
		return k != null ? k : "";
	}

	/**
	 * Max hit amount on the local hero within the last `windowSec` seconds.
	 * Used by combat.damageTakenRecent aura signal.
	 */
	static var incoming:Array<{t:Float,amount:Float,gen:Int}> = [];
	public static function maxDamageTakenRecent(windowSec:Float):Float {
		if (windowSec < 0.05)
			windowSec = 0.05;
		var now = haxe.Timer.stamp();
		var best:Float = 0;
		// Newest first; the ring is chronological, so stop at the first line outside the window.
		var i = incoming.length;
		while (i > 0) {
			var hit = incoming[--i];
			if (now - hit.t > windowSec) break;
			if (hit.gen == HealthCache.identityGen && hit.amount > best) best = hit.amount;
		}
		return best;
	}

	/**
	 * Resolve current target pointer. Identity/classification only on pointer change;
	 * HP at ObserveDemand target cadence while the Target HUD is shown.
	 */
	public static function tick(localHero:Dynamic):Void {
		currentTarget = resolveCurrentTarget(localHero);
		// Invalidate before any other observer can throw or read a previous pointer.
		if (currentTarget == null || currentTarget != lastTargetRef || solarflare.ObserveDemand.targetPtrDirty) targetSnap.clear();
		solarflare.aura.StatusTypeService.setTarget(currentTarget);
		solarflare.aura.TargetStatusCache.observe(localHero,currentTarget,haxe.Timer.stamp());
		if (localHero == null) {
			// Cast observe must never abort identity cleanup.
			try
				solarflare.castbar.CastCache.observe(null, null)
			catch (_:Dynamic) {}
			lastTargetRef = null;
			targetSnap.clear();
			return;
		}
		#if solarflare_telemetry
		if (solarflare.debug.ResolutionLedger.armed()) {
			var tName = currentTarget != null ? unitName(currentTarget) : "none";
			solarflare.debug.ResolutionLedger.touch("target.live", currentTarget != null ? "found" : "none", "CombatLogCache.tick", tName, "string", currentTarget != null ? "hasTarget" : "noTarget");
		}
		#end

		// Combat-log-only / cast-bar-only: keep `currentTarget` for involvement + CastCache,
		// but do NOT consume `lastTargetRef` or skip ahead of HUD identity. Cast observe
		// runs after identity so a native throw cannot block TargetSnap fill.
		var needHudSnap = solarflare.ObserveDemand.targetHud || solarflare.ObserveDemand.aurasNeedTarget
			|| solarflare.ObserveDemand.auraBuilderOpen;
		if (!needHudSnap) {
			lastTargetRef = null;
			targetSnap.clear();
			try
				solarflare.castbar.CastCache.observe(localHero, currentTarget)
			catch (_:Dynamic) {}
			return;
		}

		var ptrChanged = currentTarget != lastTargetRef || solarflare.ObserveDemand.targetPtrDirty;
		solarflare.ObserveDemand.targetPtrDirty = false;
		
		lastTargetRef = currentTarget;
		if (currentTarget == null) {
			lastTargetRef = null;
			targetSnap.clear();
			try
				solarflare.castbar.CastCache.observe(localHero, null)
			catch (_:Dynamic) {}
			return;
		}
		// Refresh identity while Target HUD / aura demand is live. Always attempt a
		// fill, but fillTargetIdentity refuses to wipe good name/kind with empties
		// on the same pointer (ledger showed hasTarget + blank identity thrash).
		fillTargetIdentity(currentTarget, ptrChanged || !targetSnap.valid);
		var now = haxe.Timer.stamp();
		if (!solarflare.ObserveDemand.targetDistance) targetSnap.setDistance(Math.NaN);
		if (ptrChanged || solarflare.ObserveDemand.dueTargetHp(now) || !targetSnap.healthValid) {
			targetSnap.setDistance(Math.NaN);
			fillTargetHp(currentTarget);
			if (solarflare.ObserveDemand.targetDistance) {
				try {
					var hero:ent.Entity = cast localHero;
					var target:ent.Entity = cast currentTarget;
					targetSnap.setDistance(hero.distanceBetween(target));
				} catch (_:Dynamic) {}
			}
		}

		#if solarflare_telemetry
		if (solarflare.debug.ResolutionLedger.armed()) {
			solarflare.debug.ResolutionLedger.touch("target.snap", targetSnap.valid ? "valid" : "empty",
				"CombatLogCache.tick", targetSnap.name, "string", targetSnap.kind);
		}
		#end

		try
			solarflare.castbar.CastCache.observe(localHero, currentTarget)
		catch (_:Dynamic) {}
	}

	/**
	 * One authority for the selected live target. Local hero is a Hero: use
	 * ent.Hero.getTarget (f7689) — lockedTarget, else Unit.getTarget, else autoTarget.
	 * Unit.getTarget alone (f4785) only resolves this.target and misses locked/auto.
	 * Do not layer raw target fields / FieldWalk proxies over this.
	 * Hard lock (GameCamera.isLocked) is optional chrome only — never gate bar validity.
	 */
	static function resolveCurrentTarget(localHero:Dynamic):Dynamic {
		if (localHero == null)
			return null;
		try {
			var hero:ent.Hero = cast localHero;
			if (hero != null)
				return hero.getTarget();
		} catch (_:Dynamic) {}
		try {
			var unit:ent.Unit = cast localHero;
			return unit != null ? unit.getTarget() : null;
		} catch (_:Dynamic) {
			return null;
		}
	}

	/**
	 * @param forceReplace when true (pointer change / snap invalid), accept empty
	 *        clears. When false, keep prior non-empty name/kind across transient fails.
	 */
	static function fillTargetIdentity(unit:Dynamic, forceReplace:Bool):Void {
		if (unit == null)
			return;
		var kind = unitKindId(unit);
		var name = unitName(unit);
		if (name.length == 0 && kind.length > 0)
			name = CdbUnitNames.lookup(kind);
		var priorName = targetSnap.name;
		var priorKind = targetSnap.kind;
		if (!forceReplace) {
			if (kind.length == 0 && priorKind.length > 0)
				kind = priorKind;
			if (name.length == 0 && priorName.length > 0)
				name = priorName;
		}
		var populated = name.length > 0 || kind.length > 0;
		if (!populated) {
			if (forceReplace)
				targetSnap.clear();
			// Same pointer, still blank: keep prior snap (may already be valid).
			return;
		}
		targetSnap.valid = true;
		targetSnap.name = name;
		targetSnap.kind = kind;
		targetSnap.role = classify(unit);
		targetSnap.observedAt = haxe.Timer.stamp();
		targetSnap.isBoss = false;
		targetSnap.isMiniboss = false;
		targetSnap.isElite = false;
		try {
			var u:ent.Unit = cast unit;
			if (u != null) {
				try
					targetSnap.isBoss = u.isBoss()
				catch (_:Dynamic) {}
				try
					targetSnap.isMiniboss = u.isMiniboss()
				catch (_:Dynamic) {}
				try
					targetSnap.isElite = u.isElite()
				catch (_:Dynamic) {}
			}
		} catch (_:Dynamic) {}
		if (targetSnap.kind.length > 0) {
			try {
				GameIcons.preload(targetSnap.kind);
				RecentTargetCache.note(targetSnap.kind, targetSnap.name);
			} catch (_:Dynamic) {}
		}
	}

	static function fillTargetHp(unit:Dynamic):Void {
		if (unit == null)
			return;
		targetSnap.targetLevelValid = false;
		targetSnap.playerLevelValid = false;
		targetSnap.deadKnown = false;
		targetSnap.dead = false;
		try {
			var u:ent.Unit = cast unit;
			targetSnap.targetLevel = u.get_level();
			targetSnap.targetLevelValid = targetSnap.targetLevel > 0;
		} catch (_:Dynamic) {}
		try {
			var go:ent.GameObject = cast unit;
			targetSnap.dead = go.isDead();
			targetSnap.deadKnown = true;
		} catch (_:Dynamic) {}
		try {
			var player:ent.Unit = cast solarflare.HealthCache.localHero;
			if (player != null) {
				targetSnap.playerLevel = player.get_level();
				targetSnap.playerLevelValid = targetSnap.playerLevel > 0;
			}
		} catch (_:Dynamic) {}
		var hp = unitHealth(unit);
		targetSnap.healthValid = Math.isFinite(hp.cur) && Math.isFinite(hp.max) && hp.max > 0 && hp.cur >= 0;
		if (!targetSnap.healthValid) {
			if (!targetSnap.valid)
				return;
			targetSnap.health = 0;
			targetSnap.maxHealth = 0;
			targetSnap.ratio = 0;
			return;
		}
		targetSnap.valid = true;
		targetSnap.health = hp.cur;
		targetSnap.maxHealth = hp.max;
		targetSnap.ratio = hp.max > 0 ? hp.cur / hp.max : 0;
		if (targetSnap.ratio < 0)
			targetSnap.ratio = 0;
		else if (targetSnap.ratio > 1)
			targetSnap.ratio = 1;
		targetSnap.observedAt = haxe.Timer.stamp();
		#if solarflare_telemetry
		if (solarflare.debug.ResolutionLedger.armed()) {
			solarflare.debug.ResolutionLedger.note("combat.target.hp")
				.withMethod("typed")
				.withSrc("CombatLogCache.fillTargetHp")
				.withName("get_health")
				.withPayload("ent.Unit", "currentTarget")
				.num(hp.cur)
				.emit();
		}
		#end
	}

	/** Unit kind basename for GameIcons `{kind}.png` / atlas frame. */
	static function unitKindId(unit:Dynamic):String {
		if (unit == null)
			return "";
		try {
			var u:ent.Unit = cast unit;
			if (u != null) {
				var k = GeauxCache.sanitizeSkillId(u.kind);
				if (k.length > 0)
					return k;
				try {
					if (u.inf != null) {
						k = GeauxCache.sanitizeSkillId(u.inf.id);
						if (k.length > 0)
							return k;
					}
				} catch (_:Dynamic) {}
			}
		} catch (_:Dynamic) {}
		var fromField = GeauxCache.sanitizeSkillId(cleanString(extractObject(unit, "kind")));
		if (fromField.length > 0)
			return fromField;
		var inf = extractObject(unit, "inf");
		return GeauxCache.sanitizeSkillId(cleanString(extractObject(inf, "id")));
	}

	public static function noteCast(skill:Dynamic):Void {
		if (skill == null)
			return;
		#if solarflare_telemetry
		try
			solarflare.debug.PayloadProbe.capture("cast", skill)
		catch (_:Dynamic) {}
		#end
		solarflare.runtime.RuntimeMetrics.castSeen++;
		// Runs inside the engine call for every unit in the world; skip attribution nobody reads.
		if (!solarflare.ObserveDemand.combatLines)
			return;
		var statusStart = solarflare.runtime.NativeTypes.is(skill, "st.skill.Status");
		try {
			var bs:st.skill.BaseSkill = skill;
			if (!statusStart && bs.isPassive())
				return;
		} catch (_:Dynamic) {}
		solarflare.runtime.RuntimeMetrics.castLive++;
		var rawOwner = ownerOfSkill(skill);
		var owner = statusStart ? rawOwner : CombatOwnership.resolve(rawOwner, extractObject, ownerOfSkill);
		var aim = aimOfSkill(skill);
		if (!shouldCapture(owner, aim)) {
			if (!statusStart) noteWantedEnemyCast(skill, owner);
			return;
		}
		solarflare.runtime.RuntimeMetrics.castCaptured++;
		var sid = skillIdOf(skill);
		pushCast(sid, owner, aim, statusStart);
		if (statusStart) return;
		if (classify(owner) == ROLE_ENEMY) {
			solarflare.runtime.RuntimeMetrics.castEnemy++;
			solarflare.aura.EnemyCastCache.noteStart(skill, sid);
		}
		#if solarflare_telemetry
		if (solarflare.debug.ResolutionLedger.armed())
			solarflare.debug.ResolutionLedger.note("combat.cast.skillId")
				.withMethod("engine")
				.withSrc("CombatLogCache.noteCast")
				.withName("skill")
				.withHook("st.skill.BaseSkill.doStart")
				.withPayload("st.skill.BaseSkill", "hook.skill")
				.str(sid)
				.emit();
		#end
	}

	/**
	 * A cast that is not about you (not yours, not your target, not in combat with you) is normally not logged. An aura
	 * that asked for this skill id (`event.cast.active`) still needs it: otherwise a boss self-cast while you target
	 * something else is invisible. Only the enemy-cast cache is told; the combat log stays free of uninvolved casts.
	 * Before the Hero-type guard in HealthCache this happened by accident (isMyHero read on monsters).
	 */
	static function noteWantedEnemyCast(skill:Dynamic, owner:Dynamic):Void {
		if (!solarflare.ObserveDemand.aurasNeedEnemyCast || solarflare.ObserveDemand.castSkillIds.length == 0)
			return;
		if (classify(owner) != ROLE_ENEMY)
			return;
		var sid = skillIdOf(skill);
		if (sid.length == 0 || solarflare.ObserveDemand.castSkillIds.indexOf(sid) < 0)
			return;
		solarflare.runtime.RuntimeMetrics.castWanted++;
		solarflare.aura.EnemyCastCache.noteStart(skill, sid);
	}

	/** Client RPC payload, frozen into the normal event ring without retaining game objects. */
	public static function noteNetworkDamage(victim:Dynamic, packet:st.skill.DamageInfo):Void {
		if (victim == null || packet == null || !solarflare.ObserveDemand.combatLines) return;
		var needIncoming = solarflare.ObserveDemand.auras || solarflare.ObserveDemand.auraBuilderOpen;
		if (!damageEnabled() && !needIncoming) return;
		var amount = packet.amount;
		if (!Math.isFinite(amount) || amount < 0) return;
		var hero = HealthCache.localHero;
		if (hero == null) return;
		var local:st.BaseState = cast hero;
		var receiver:st.BaseState = cast victim;
		var uid = haxe.Int64.toStr(local.__uid);
		var sourceUid = haxe.Int64.toStr(packet.source);
		var targetUid = haxe.Int64.toStr(packet.target);
		var identified = CombatFacts.sameUid(targetUid, haxe.Int64.toStr(receiver.__uid));
		// Keep incoming amounts private to local aura triggers. Never resolve a remote source.
		if (needIncoming && identified && CombatFacts.sameUid(uid, targetUid) && amount > 0) {
			var now = haxe.Timer.stamp();
			solarflare.aura.signal.AuraCombatEvents.bind(HealthCache.identityGen,HealthCache.statusOwnerGen);
			solarflare.aura.signal.AuraCombatEvents.note(now,true,false,false);
			if (incoming.length >= CAP) incoming.shift();
			incoming.push({t:now, amount:amount, gen:HealthCache.identityGen});
		}
		if (!CombatFacts.acceptDamage(damageEnabled(), uid, sourceUid, amount)) return;
		var line = beginLine(KIND_HIT, "", hero, identified ? victim : null, amount);
		line.networkDamageInfo = true;
		line.sourceUid = sourceUid;
		line.targetUid = identified ? targetUid : "";
		line.crit = packet.critical;
		line.auto = packet.attack;
		line.blockerId = solarflare.ui.ByteUtil.materialize(packet.blocker);
		try line.affinity = solarflare.ui.ByteUtil.materialize(packet.get_affinity()) catch (_:Dynamic) {}
		// This packet has no kill, block amount, hit count or absorbed-shield amount.
		// Do not use DamageResult getters or infer kills from a later health sample.
		// One RPC is one observation; identical simultaneous packets are not duplicates.
		commit(line);
	}

	// Legacy DamageResult hooks are deliberately inert. The RPC is the only hit source.
	public static function noteHit(victim:Dynamic, dmg:Dynamic, hook:String = ""):Void {}
	public static function noteInflict(attacker:Dynamic, dmg:Dynamic):Void {}
	public static inline function damageEnabled():Bool {
		return CombatLogConfig.live != null && CombatLogConfig.live.showDamage.get();
	}

	public static function linesForDraw(cfg:CombatLogConfig):Array<CombatLogLine> {
		drawLinesBuf.resize(0);
		if (cfg == null || cfg.hidden.get())
			return drawLinesBuf;
		var n = count < CAP ? count : CAP;
		var start = count < CAP ? 0 : writeAt;
		var i = 0;
		while (i < n) {
			var idx = (start + i) % CAP;
			var line = lines[idx];
			if (line != null && line.identityGen == HealthCache.identityGen && cfg.passes(line))
				drawLinesBuf.push(line);
			i++;
		}
		return drawLinesBuf;
	}

	/*
	 * Zero-copy reads of the ring, index 0 = oldest. Lines are committed FIFO from the hook
	 * mailbox, so `sequence` and `t` never decrease with the index: readers can walk back from
	 * the newest line and stop early. (Replaces recentAll(), which copied up to CAP lines for
	 * every caller on every pass: Lightsaber, Spark Cube, and each log-triggered aura per tick.)
	 */
	public static inline function lineCount():Int {
		return count < CAP ? count : CAP;
	}

	public static inline function lineAt(i:Int):CombatLogLine {
		return lines[count < CAP ? i : (writeAt + i) % CAP];
	}

	/** Index of the first line with `sequence > after` (lineCount() when none is newer). */
	public static function firstIndexAfter(after:Float):Int {
		var i = lineCount();
		while (i > 0) {
			var line = lineAt(i - 1);
			if (line != null && line.sequence <= after)
				break;
			i--;
		}
		return i;
	}

	static function pushCast(skillId:String, source:Dynamic, target:Dynamic, statusStart:Bool):Void {
		var line = beginLine(KIND_CAST, skillId, source, target, 0);
		line.statusStart = statusStart;
		if (isDupe(line))
			return;
		commit(line);
	}

	static function beginLine(kind:Int, skillId:String, source:Dynamic, target:Dynamic, amount:Float):CombatLogLine {
		var now = haxe.Timer.stamp();
		var srcName = unitName(source);
		var tgtName = unitName(target);
		var sid = skillId != null ? skillId : "";
		var shown = solarflare.EngineSkillId.display(sid);
		var line = new CombatLogLine();
		line.kind = kind;
		line.identityGen = HealthCache.identityGen;
		line.skillId = sid;
		line.skillName = shown.length > 0 ? shown : sid;
		line.skillLabel = line.skillName;
		line.sourceName = srcName;
		line.sourcePlayer = UniqueHeroName.of(source);
		var sourcePlayer = UniqueHeroName.playerOf(source);
		if (sourcePlayer != null) try line.sourcePlayerUid = solarflare.ui.ByteUtil.materialize(sourcePlayer.uid) catch (_:Dynamic) {}
		line.targetName = tgtName;
		line.targetPlayer = UniqueHeroName.of(target);
		line.sourceRole = classify(source);
		if (line.sourceRole == ROLE_YOU && line.sourcePlayer.length == 0)
			line.sourcePlayer = UniqueHeroName.rejectClass(HealthCache.heroName);
		line.sourceInGroup = inLocalGroup(source);
		line.targetRole = classify(target);
		line.amount = amount;
		line.involvesCurrentTarget = sameUnit(source, currentTarget) || sameUnit(target, currentTarget);
		line.heroInvolved = line.sourceRole == ROLE_YOU || line.sourceRole == ROLE_PLAYER
			|| line.targetRole == ROLE_YOU || line.targetRole == ROLE_PLAYER;
		line.inProximity = line.sourceRole == ROLE_YOU || line.targetRole == ROLE_YOU
			|| nearLocal(source) || nearLocal(target);
		line.t = now;
		try
			line.wallMs = Date.now().getTime()
		catch (_:Dynamic)
			line.wallMs = now * 1000;
		var hp = unitHealth(target);
		line.targetHp = hp.cur;
		line.targetMaxHp = hp.max;
		return line;
	}

	static function commit(line:CombatLogLine):Void {
		if (line == null)
			return;
		solarflare.runtime.HookIngress.frozenEvent(HOOK_EVENT_LINE, line);
	}

	/** Scheduler-side commit. Payload is already a frozen primitive/string DTO. */
	public static function consumeHookEvent(event:solarflare.runtime.HookEvent):Void {
		if (event == null || event.kind != HOOK_EVENT_LINE || event.payload == null)
			return;
		try {
			var line:CombatLogLine = cast event.payload;
			commitNow(line);
		} catch (_:Dynamic) {}
	}

	static var lastLoggedInRift:Bool = false;
	static var lastLoggedBossFight:Bool = false;
	static var riftEdgeSeeded:Bool = false;

	static function stampRift(line:CombatLogLine):Void {
		if (line == null)
			return;
		try {
			line.inRift = GetRiftyCache.inInstance;
			line.inBossFight = GetRiftyCache.inBossFight;
			line.riftRemain = GetRiftyCache.remainingTime;
		} catch (_:Dynamic) {}
	}

	/**
	 * After GetRiftyCache.observeApp: when inRift / inBossFight flips, write an
	 * encounter row to JSONL so Wave B exact readers are convictable without telemetry.
	 */
	public static function noteRiftState():Void {
		try {
			if (!CombatLogRecorder.enabled.get())
				return;
			var inR = GetRiftyCache.inInstance;
			var boss = GetRiftyCache.inBossFight;
			if (riftEdgeSeeded && inR == lastLoggedInRift && boss == lastLoggedBossFight)
				return;
			riftEdgeSeeded = true;
			lastLoggedInRift = inR;
			lastLoggedBossFight = boss;
			var line = new CombatLogLine();
			line.kind = KIND_ENCOUNTER;
			line.t = haxe.Timer.stamp();
			try
				line.wallMs = Date.now().getTime()
			catch (_:Dynamic)
				line.wallMs = line.t * 1000;
			line.sourceRole = ROLE_YOU;
			line.heroInvolved = true;
			line.skillId = inR ? (boss ? "rift.boss" : "rift.in") : "rift.out";
			line.skillName = line.skillId;
			line.skillLabel = line.skillId;
			stampRift(line);
			CombatLogRecorder.queue(line);
		} catch (_:Dynamic) {}
	}

	static function commitNow(line:CombatLogLine):Void {
		solarflare.aura.signal.AuraCombatEvents.bind(HealthCache.identityGen,HealthCache.statusOwnerGen);
		if (line.kind == KIND_HIT && (!damageEnabled() || !line.localPacket() || line.identityGen != HealthCache.identityGen)) return;
		if(line.kind==KIND_HIT) solarflare.aura.signal.AuraCombatEvents.note(line.t,
			false,
			line.sourceRole==ROLE_YOU && line.crit,
			line.targetRole==ROLE_YOU && line.blocked);
		stampRift(line);
		line.sequence = ++latestSequence;
		// Independent subscriber: consume once before the shared history can roll over.
		if (line.kind != KIND_ENCOUNTER) {
			if (lines.length < CAP) {
				lines.push(line);
				writeAt = lines.length % CAP;
				count++;
			} else {
				lines[writeAt] = line;
				writeAt = (writeAt + 1) % CAP;
				if (count < CAP)
					count++;
			}
		}
		try {
			var cfg = CombatLogConfig.live;
			if (line.kind == KIND_ENCOUNTER || cfg == null || cfg.shouldRecord(line))
				CombatLogRecorder.queue(line);
		} catch (_:Dynamic) {}
	}

	static function isDupe(line:CombatLogLine):Bool {
		if (count <= 0)
			return false;
		var lastIdx = count < CAP ? count - 1 : (writeAt + CAP - 1) % CAP;
		var last = lines[lastIdx];
		if (last == null)
			return false;
		if (line.t - last.t > DEDUPE_S) return false;
		return last.identityGen == line.identityGen && last.kind == line.kind && last.statusStart == line.statusStart
			&& last.skillId == line.skillId && last.sourceRole == line.sourceRole
			&& last.sourceName == line.sourceName && last.targetName == line.targetName;
	}

	static function shouldCapture(a:Dynamic, b:Dynamic):Bool {
		var cfg = CombatLogConfig.live;
		if (cfg != null && cfg.recordWorld.get() && (CombatLogRecorder.enabled.get() || !cfg.hidden.get())
			&& (a != null || b != null)) return true;
		if (HealthCache.isLocalHero(a) || HealthCache.isLocalHero(b))
			return true;
		// Skill and status filters may include other heroes in a rift.
		if (GetRiftyCache.inInstance && (HealthCache.isHeroObject(a) || HealthCache.isHeroObject(b)))
			return true;
		if (inLocalGroup(a) || inLocalGroup(b))
			return true;
		if (ownedByLocalHero(a) || ownedByLocalHero(b))
			return true;
		if (sameUnit(a, currentTarget) || sameUnit(b, currentTarget))
			return true;
		var me = HealthCache.localHero;
		if (me == null)
			return false;
		return inCombatWithLocal(a, me) || inCombatWithLocal(b, me);
	}

	/** Compare the game's shared party object; no roster scans or inferred ownership. */
	static function inLocalGroup(unit:Dynamic):Bool {
		if (unit == null || HealthCache.localHero == null)
			return false;
		try {
			var player = UniqueHeroName.playerOf(unit);
			var me = UniqueHeroName.playerOf(HealthCache.localHero);
			if (player == null || me == null)
				return false;
			var group = me.group;
			var other = player.group;
			return group != null && other != null && (cast group : Dynamic) == (cast other : Dynamic);
		} catch (_:Dynamic) {
			return false;
		}
	}

	static function ownedByLocalHero(unit:Dynamic):Bool {
		if (unit == null)
			return false;
		var owner = CombatOwnership.summonOwnerOf(unit, extractObject);
		if (HealthCache.isLocalHero(owner))
			return true;
		var credited = CombatOwnership.resolve(unit, extractObject, ownerOfSkill);
		return HealthCache.isLocalHero(credited);
	}

	static function inCombatWithLocal(unit:Dynamic, me:Dynamic):Bool {
		if (unit == null)
			return false;
		try {
			var u:ent.Unit = cast unit;
			var local:ent.Unit = cast me;
			return u.inCombatWith(local);
		} catch (_:Dynamic) {
			return false;
		}
	}

	/** Typed Entity.get_pos2D distance vs local hero — no new hooks. */
	static function nearLocal(unit:Dynamic):Bool {
		if (unit == null)
			return false;
		var me = HealthCache.localHero;
		if (me == null)
			return false;
		try {
			var a:ent.Entity = cast me;
			var b:ent.Entity = cast unit;
			var pa = a.get_pos2D();
			var pb = b.get_pos2D();
			if (pa == null || pb == null)
				return false;
			return pa.distance(pb) <= CombatLogConfig.PROXIMITY;
		} catch (_:Dynamic) {
			return false;
		}
	}

	static function partyKeyOf(player:st.Player):String {
		try {
			if (player == null || player.group == null || player.group.get_isSolo()) return "";
			var state:st.BaseState = cast player.group;
			var uid = state.__uid;
			if (!haxe.Int64.isZero(uid)) return "network:" + haxe.Int64.toStr(uid);
			var id = player.group.groupId;
			return haxe.Int64.isZero(id) ? "" : "group:" + haxe.Int64.toStr(id);
		} catch (_:Dynamic) { return ""; }
	}
	public static function localPartyKey():String { return partyKeyOf(UniqueHeroName.playerOf(HealthCache.localHero)); }

	static function classify(unit:Dynamic):Int {
		if (unit == null)
			return ROLE_UNKNOWN;
		if (HealthCache.isLocalHero(unit))
			return ROLE_YOU;
		if (UniqueHeroName.playerOf(unit) != null)
			return ROLE_PLAYER;
		if (HealthCache.isHeroObject(unit)) return ROLE_PLAYER;
		// getPlayer is Hero-only; on a monster it would read the object at Hero offsets.
		if (HealthCache.isHeroObject(unit)) {
			try {
				var hero:ent.Hero = cast unit;
				if (hero.getPlayer() != null)
					return ROLE_PLAYER;
			} catch (_:Dynamic) {}
		}
		if (extractObject(unit, "player") != null)
			return ROLE_PLAYER;
		if (extractObject(unit, "foeState") != null)
			return ROLE_ENEMY;
		try {
			var foe:ent.Foe = cast unit;
			if (foe != null && extractObject(foe, "controller") != null)
				return ROLE_ENEMY;
		} catch (_:Dynamic) {}
		return ROLE_UNKNOWN;
	}

	static function unitName(unit:Dynamic):String {
		if (unit == null)
			return "";
		if (solarflare.runtime.NativeTypes.is(unit, "ent.Unit")) try {
			var u:ent.Unit = cast unit;
			var n = u.getName();
			if (n != null && n.length > 0 && GeauxCache.sanitizeSkillId(n).length > 0)
				return n;
			if (n != null && n.length > 0 && isPlainName(n))
				return n;
		} catch (_:Dynamic) {}
		var name = cleanString(extractObject(unit, "name"));
		if (name.length > 0)
			return name;
		var kind = cleanString(extractObject(unit, "kind"));
		if (kind.length > 0)
			return kind;
		return "";
	}

	static function isPlainName(s:String):Bool {
		if (s == null || s.length == 0)
			return false;
		// Avoid toLowerCase alloc on hot hit path; reject dumps / object traces.
		if (s.charCodeAt(0) == "{".code)
			return false;
		return s.indexOf("bytes") < 0 && s.indexOf("Bytes") < 0;
	}

	static function cleanString(v:Dynamic):String {
		if (v == null)
			return "";
		try {
			if (Std.isOfType(v, String)) {
				var s:String = v;
				if (s != null && isPlainName(s))
					return s;
			}
		} catch (_:Dynamic) {}
		return "";
	}

	static function skillLabel(id:String):String {
		return solarflare.EngineSkillId.display(id);
	}

	static function skillIdOf(skill:Dynamic):String {
		if (skill == null)
			return "";
		var shown = solarflare.EngineSkillId.ofSkill(skill);
		if (shown.length > 0)
			return shown;
		var id = GeauxCache.getSkillId(skill);
		if (id.length > 0)
			return id;
		return GeauxCache.sanitizeSkillId(cleanString(extractObject(skill, "kind")));
	}

	/**
	 * Authoritative skill id for a hit: DamageResult.get_skillId() → BaseSkill.kind
	 * (physical ordinal 28). serverSource is actor attribution (GameObject), not a skill string.
	 */
	static function unitHealth(unit:Dynamic):{cur:Float, max:Float} {
		var cur = 0.0;
		var max = 0.0;
		if (unit == null)
			return {cur: cur, max: max};
		try {
			var u:ent.Unit = cast unit;
			if (u != null) {
				cur = u.get_health();
				max = u.get_maxHealth();
				if (cur > 0 || max > 0)
					return {cur: cur, max: max};
			}
		} catch (_:Dynamic) {}
		cur = extractNumber(unit, "health", 0);
		max = extractNumber(unit, "maxHealth", 0);
		return {cur: cur, max: max};
	}

	static function ownerOfSkill(skill:Dynamic):Dynamic {
		try {
			var bs:st.skill.BaseSkill = skill;
			var u = bs.get_ownerUnit();
			if (u != null)
				return u;
			var h = bs.get_ownerHero();
			if (h != null)
				return h;
			var f = bs.get_ownerFoe();
			if (f != null)
				return f;
		} catch (_:Dynamic) {}
		var owner = extractObject(skill, "owner");
		if (owner != null)
			return owner;
		var parent = extractObject(skill, "parent");
		return extractObject(parent, "owner");
	}

	static function aimOfSkill(skill:Dynamic):Dynamic {
		try {
			var bs:st.skill.BaseSkill = skill;
			var aim = bs.get_aimTarget();
			if (aim != null)
				return aim;
		} catch (_:Dynamic) {}
		var ctx = extractObject(skill, "curCtx");
		if (ctx == null)
			ctx = extractObject(skill, "ctx");
		var aim2 = extractObject(ctx, "aimTarget");
		if (aim2 != null)
			return aim2;
		return extractObject(skill, "aimTarget");
	}

	static function sameUnit(a:Dynamic, b:Dynamic):Bool {
		if (a == null || b == null)
			return false;
		return (cast a : Dynamic) == (cast b : Dynamic);
	}

	static function extractObject(obj:Dynamic, propertyName:String):Dynamic {
		return FieldWalk.extractObject(obj, propertyName);
	}

	static function extractNumber(obj:Dynamic, propertyName:String, fallback:Float = 0.0):Float {
		return FieldWalk.extractNumber(obj, propertyName, fallback);
	}

	static function extractBool(obj:Dynamic, propertyName:String, fallback:Bool = false):Bool {
		return FieldWalk.extractBool(obj, propertyName, fallback);
	}
}
