package solarflare.combatlog;

import solarflare.HealthCache;
import solarflare.FieldWalk;
import solarflare.cdb.CdbUnitNames;
import solarflare.cdb.CdbSummonUnits;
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
	static var actorIdentities = new ActorIdentityCache();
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
	public static function maxDamageTakenRecent(windowSec:Float):Float {
		if (windowSec < 0.05)
			windowSec = 0.05;
		var now = haxe.Timer.stamp();
		var best:Float = 0;
		// Newest first; the ring is chronological, so stop at the first line outside the window.
		var i = lineCount() - 1;
		while (i >= 0) {
			var line = lineAt(i);
			i--;
			if (line == null)
				continue;
			if (now - line.t > windowSec)
				break;
			if (line.kind != KIND_HIT || line.targetRole != ROLE_YOU)
				continue;
			if (line.amount > best)
				best = line.amount;
		}
		return best;
	}

	/**
	 * Resolve current target pointer. Identity/classification only on pointer change;
	 * HP at ObserveDemand target cadence while the Target HUD is shown.
	 */
	public static function tick(localHero:Dynamic):Void {
		currentTarget = resolveCurrentTarget(localHero);
		solarflare.aura.StatusTypeService.setTarget(currentTarget);
		solarflare.aura.TargetStatusCache.observe(localHero,currentTarget,haxe.Timer.stamp());
		if (localHero == null) {
			// Cast observe must never abort identity cleanup.
			try
				solarflare.castbar.CastCache.observe(null, null)
			catch (_:Dynamic) {}
			if (lastTargetRef != null) {
				lastTargetRef = null;
				targetSnap.clear();
			}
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
			if (currentTarget == null)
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
		if (!solarflare.ObserveDemand.targetDistance) targetSnap.distanceValid = false;
		if (ptrChanged || solarflare.ObserveDemand.dueTargetHp(now) || !targetSnap.healthValid) {
			fillTargetHp(currentTarget);
			if (solarflare.ObserveDemand.targetDistance) {
				targetSnap.distanceValid = false;
				try {
					var hero:ent.Entity = cast localHero;
					var target:ent.Entity = cast currentTarget;
					var distance = hero.distanceBetween(target);
					if (Math.isFinite(distance)) {
						targetSnap.distance = Math.max(0, distance);
						targetSnap.distanceValid = true;
					}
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
		try {
			var bs:st.skill.BaseSkill = skill;
			if (bs.isPassive())
				return;
		} catch (_:Dynamic) {}
		solarflare.runtime.RuntimeMetrics.castLive++;
		var rawOwner = ownerOfSkill(skill);
		var owner = CombatOwnership.resolve(rawOwner, extractObject, ownerOfSkill);
		rememberActor(rawOwner, owner);
		if (owner != rawOwner) rememberActor(owner, owner);
		var aim = aimOfSkill(skill);
		if (!shouldCapture(owner, aim)) {
			noteWantedEnemyCast(skill, owner);
			return;
		}
		solarflare.runtime.RuntimeMetrics.castCaptured++;
		var sid = skillIdOf(skill);
		pushCast(sid, owner, aim);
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
		var amount = packet.amount;
		if (!Math.isFinite(amount) || amount < 0) return;
		var rawSource:Dynamic = NetworkDamageIdentity.resolve(victim, packet.source);
		var source = CombatOwnership.resolve(rawSource, extractObject, ownerOfSkill);
		if (source == null) source = rawSource;
		var sourceUid = haxe.Int64.toStr(packet.source);
		// Keep every received damage fact, including unresolved/world actors. Views filter later.
		// skill/target are not on the wire; the RPC receiver supplies the target.
		var skill = "";
		var line = beginLine(KIND_HIT, skill, source, victim, amount);
		line.networkDamageInfo = true;
		line.sourceUid = sourceUid;
		var binding = source != null ? "network_uid" : "unresolved";
		if (source == null || line.sourceRole == ROLE_UNKNOWN
			|| ((line.sourceRole == ROLE_YOU || line.sourceRole == ROLE_PLAYER) && line.sourcePlayer.length == 0)) {
			var fact = actorIdentities.find(HealthCache.identityGen, sourceUid, haxe.Timer.stamp());
			if (fact != null) {
				binding = "observed_uid";
				line.sourceRole = fact.role;
				line.sourcePlayer = fact.name;
				line.sourcePlayerUid = fact.playerUid;
				line.sourceName = fact.name.length > 0 ? fact.name : "Unit #" + sourceUid;
				line.sourceInGroup = fact.partyKey != "" && fact.partyKey == localPartyKey();
				line.minionName = fact.minion;
				line.heroInvolved = true;
			} else if (source == null) line.sourceName = "Unit #" + sourceUid;
		}
		DamageIngressTrace.note(HealthCache.identityGen, sourceUid, line.sourceRole, true, binding, line.sourcePlayerUid, line.sourcePlayer);
		line.targetUid = haxe.Int64.toStr(packet.target);
		line.crit = packet.critical;
		line.auto = packet.attack;
		line.blockerId = solarflare.ui.ByteUtil.materialize(packet.blocker);
		if (rawSource != null) line.minionName = minionNameOf(rawSource, source);
		if (line.minionName.length == 0) line.minionName = minionNameFromSkill(skill);
		try line.affinity = solarflare.ui.ByteUtil.materialize(packet.get_affinity()) catch (_:Dynamic) {}
		// This packet has no kill, block amount, hit count or absorbed-shield amount.
		// Do not use DamageResult getters or infer kills from a later health sample.
		// One RPC is one observation; identical simultaneous packets are not duplicates.
		commit(line);
	}

	public static function noteHit(victim:Dynamic, dmg:Dynamic, hook:String = ""):Void {
		if (dmg == null)
			return;
		#if solarflare_telemetry
		try
			solarflare.debug.PayloadProbe.capture("hit", dmg)
		catch (_:Dynamic) {}
		#end
		if (!solarflare.ObserveDemand.combatLines)
			return;
		var rawSource = sourceCandidateOfDamage(dmg);
		var source = CombatOwnership.resolve(rawSource, extractObject, ownerOfSkill);
		var minion = minionNameOf(rawSource, source);
		var target = targetOfDamage(dmg, victim);
		if (!shouldCapture(source, target) && !shouldCapture(rawSource, target))
			return;
		var skill = skillOfDamage(dmg);
		if (minion.length == 0)
			minion = minionNameFromSkill(skill);
		pushHit(skill, source, minion, target, dmg, hook);
	}

	/**
	 * CheatSheet Phase 0 DPS path: `ent.Unit.onInflictDamage`.
	 * v6 attribution comes from DamageResult first; hook `self` is fallback only.
	 * Credits owned summons (bee/imp/…) to summonOwner; dedupes against receive-side noteHit.
	 */
	public static function noteInflict(attacker:Dynamic, dmg:Dynamic):Void {
		if (attacker == null || dmg == null)
			return;
		#if solarflare_telemetry
		try
			solarflare.debug.PayloadProbe.capture("hit", dmg)
		catch (_:Dynamic) {}
		#end
		if (!solarflare.ObserveDemand.combatLines)
			return;
		// v6 may expose the hero in DamageResult even when hook self or the runtime
		// skill owner is the summoned foe. Prefer whichever candidate proves it has
		// summon ownership, then resolve that leaf back to its credited hero.
		var payloadSource = sourceCandidateOfDamage(dmg);
		var skillOwner = sourceSkillOwnerOfDamage(dmg);
		var rawSource = CombatOwnership.preferLeaf(attacker, skillOwner, payloadSource, extractObject);
		var source = CombatOwnership.resolve(rawSource, extractObject, ownerOfSkill);
		if (source == null)
			source = rawSource;
		var minion = minionNameOf(rawSource, source);
		var target = targetOfDamage(dmg, null);
		if (!shouldCapture(source, target) && !shouldCapture(rawSource, target))
			return;
		var skill = skillOfDamage(dmg);
		// Fallback: the v6 network payload can collapse a summoned actor to its
		// summoner. Resolve the minion from the CDB summon map on the hit skill
		// (e.g. Summon_Imp_Auto -> Summon_Imp "Nightling Terror").
		if (minion.length == 0)
			minion = minionNameFromSkill(skill);
		pushHit(skill, source, minion, target, dmg, "ent.Unit.onInflictDamage");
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
			if (line != null && cfg.passes(line))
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

	static function pushCast(skillId:String, source:Dynamic, target:Dynamic):Void {
		var line = beginLine(KIND_CAST, skillId, source, target, 0);
		if (isDupe(line.kind, line.skillId, line.sourceName, line.targetName, line.amount, line.t))
			return;
		commit(line);
	}

	static function pushHit(skillId:String, source:Dynamic, minion:String, target:Dynamic, dmg:Dynamic, hook:String = ""):Void {
		var amount = extractNumber(dmg, "amount", 0);
		var line = beginLine(KIND_HIT, skillId, source, target, amount);
		line.minionName = minion;
		fillDamage(line, dmg, hook);
		// Dedupe inflict vs receive paths within DEDUPE_S (same skill/src/tgt/amount).
		if (isDupe(line.kind, line.skillId, line.sourceName, line.targetName, line.amount, line.t))
			return;
		if (line.kill)
			noteKillOf(target);
		commit(line);
	}

	static function noteKillOf(target:Dynamic):Void {
		var k = unitKindId(target);
		if (k.length > 0)
			pendingKillKind = k;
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

	static function fillDamage(line:CombatLogLine, dmg:Dynamic, hook:String = ""):Void {
		// Exact DamageResult getters own the hot path. Valid 0/false must not trigger FieldWalk.
		var gotAmount = false;
		var gotBlock = false;
		var gotCrit = false;
		var gotKill = false;
		try {
			var dr:st.skill.DamageResult = dmg;
			if (dr != null) {
				try {
					line.amount = dr.get_amount();
					gotAmount = true;
				} catch (_:Dynamic) {}
				try {
					line.blockAmt = dr.get_block();
					gotBlock = true;
				} catch (_:Dynamic) {}
				try {
					line.crit = dr.get_critical();
					gotCrit = true;
				} catch (_:Dynamic) {}
				try {
					line.kill = dr.get_kill();
					gotKill = true;
				} catch (_:Dynamic) {}
				try line.physical = dr.get_isPhysical() catch (_:Dynamic) {}
				try line.magic = dr.get_isMagic() catch (_:Dynamic) {}
				try {
					line.isDoT = dr.get_isDoT();
					line.isDoTKnown = true;
				} catch (_:Dynamic) {}
				try line.auto = dr.get_isBaseAttack() catch (_:Dynamic) {}
				var aff = dr.affinity;
				if (aff != null && isPlainName(aff))
					line.affinity = aff;
				#if solarflare_telemetry
				if (solarflare.debug.ResolutionLedger.armed()) {
					var note = solarflare.debug.ResolutionLedger.note("combat.hit.amount")
						.withMethod("typed")
						.withSrc("CombatLogCache.fillDamage")
						.withName("get_amount")
						.withPayload("st.skill.DamageResult", "hook.dmgObj")
						.withArgs(["self", "dmgObj", "result"])
						.tryRoute("typed", "get_amount");
					if (hook != null && hook.length > 0)
						note.withHook(hook);
					note.num(line.amount).emit();
					solarflare.debug.ResolutionLedger.note("combat.hit.crit")
						.withMethod("typed")
						.withSrc("CombatLogCache.fillDamage")
						.withName("get_critical")
						.withPayload("st.skill.DamageResult", "hook.dmgObj")
						.bool(line.crit)
						.emit();
					solarflare.debug.ResolutionLedger.note("combat.hit.kill")
						.withMethod("typed")
						.withSrc("CombatLogCache.fillDamage")
						.withName("get_kill")
						.withPayload("st.skill.DamageResult", "hook.dmgObj")
						.bool(line.kill)
						.emit();
				}
				#end
			}
		} catch (_:Dynamic) {}
		if (!gotAmount)
			line.amount = extractNumber(dmg, "amount", 0);
		if (!gotBlock)
			line.blockAmt = extractNumber(dmg, "block", 0);
		if (!gotCrit)
			line.crit = extractBool(dmg, "critical", false);
		if (!gotKill)
			line.kill = extractBool(dmg, "kill", false);
		line.blocked = line.blockAmt > 0 || (!gotBlock && extractBool(dmg, "blocked", false));
		if (line.affinity.length == 0)
			line.affinity = cleanString(extractObject(dmg, "affinity"));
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
		if(line.kind==KIND_HIT && line.identityGen==HealthCache.identityGen) solarflare.aura.signal.AuraCombatEvents.note(line.t,
			line.targetRole==ROLE_YOU && line.amount>0,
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

	static function isDupe(kind:Int, skillId:String, src:String, tgt:String, amount:Float, now:Float):Bool {
		if (count <= 0)
			return false;
		var lastIdx = count < CAP ? count - 1 : (writeAt + CAP - 1) % CAP;
		var last = lines[lastIdx];
		if (last == null)
			return false;
		if (now - last.t > DEDUPE_S)
			return false;
		return last.kind == kind && last.skillId == skillId && last.sourceName == src && last.targetName == tgt
			&& Math.abs(last.amount - amount) < 0.01;
	}

	static function shouldCapture(a:Dynamic, b:Dynamic):Bool {
		var cfg = CombatLogConfig.live;
		if (cfg != null && cfg.recordWorld.get() && (CombatLogRecorder.enabled.get() || !cfg.hidden.get())
			&& (a != null || b != null)) return true;
		if (HealthCache.isLocalHero(a) || HealthCache.isLocalHero(b))
			return true;
		// Rift meter covers every visible hero in the instance, not just an explicit party.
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

	static function rememberActor(actor:Dynamic, credited:Dynamic):Void {
		if (actor == null || credited == null) return;
		var role = classify(credited);
		if (role != ROLE_YOU && role != ROLE_PLAYER) return;
		try {
			var state:st.BaseState = cast actor;
			var player = UniqueHeroName.playerOf(credited);
			actorIdentities.remember(HealthCache.identityGen, {uid: haxe.Int64.toStr(state.__uid),
				playerUid: player != null ? solarflare.ui.ByteUtil.materialize(player.uid) : "",
				name: UniqueHeroName.of(credited), role: role,
				partyKey: partyKeyOf(player),
				minion: minionNameOf(actor, credited)}, haxe.Timer.stamp());
		} catch (_:Dynamic) {}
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
	static function skillOfDamage(dmg:Dynamic):String {
		if (dmg == null)
			return "";
		try {
			var dr:st.skill.DamageResult = dmg;
			if (dr != null) {
				// Exact BaseSkillAccess.get_skillId first (REA); aliases only on miss/null skill.
				try {
					var typed = solarflare.EngineSkillId.display(dr.get_skillId());
					if (typed.length > 0)
						return typed;
				} catch (_:Dynamic) {}
				var skill = (dr.ctx != null) ? dr.ctx.skill : null;
				var viaSkill = skillIdOf(skill);
				if (viaSkill.length > 0)
					return viaSkill;
				var activeSkill = (dr.ctx != null) ? (cast dr.ctx : Dynamic).activeSkill : null;
				var viaActiveSkill = skillIdOf(activeSkill);
				if (viaActiveSkill.length > 0)
					return viaActiveSkill;
			}
		} catch (_:Dynamic) {}
		#if solarflare_telemetry
		var base = extractObject(dmg, "baseSkill");
		var id = skillIdOf(base);
		if (id.length > 0)
			return id;
		var ctx = extractObject(dmg, "ctx");
		id = skillIdOf(extractObject(ctx, "baseSkill"));
		if (id.length > 0)
			return id;
		id = skillIdOf(extractObject(ctx, "skill"));
		if (id.length > 0)
			return id;
		#end
		return "";
	}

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

	static function sourceCandidateOfDamage(dmg:Dynamic):Dynamic {
		var src:Dynamic = null;
		try {
			var dr:st.skill.DamageResult = dmg;
			src = dr.get_sourceUnit();
		} catch (_:Dynamic) {}
		if (src == null)
			src = extractObject(dmg, "serverSource");
		if (src == null)
			src = extractObject(dmg, "source");
		// Projectile / honey-bolt path: docs list ctx.owner as source fallback.
		if (src == null) {
			var ctx = extractObject(dmg, "ctx");
			src = extractObject(ctx, "owner");
		}
		if (src == null)
			src = ownerOfSkill(extractObject(dmg, "baseSkill"));
		return src;
	}

	/** Runtime skill owner is often the only surviving leaf summon on v6. */
	static function sourceSkillOwnerOfDamage(dmg:Dynamic):Dynamic {
		if (dmg == null)
			return null;
		try {
			var dr:st.skill.DamageResult = dmg;
			if (dr != null && dr.ctx != null) {
				var owner = ownerOfSkill(dr.ctx.skill);
				if (owner != null)
					return owner;
				var active = extractObject(dr.ctx, "activeSkill");
				owner = ownerOfSkill(active);
				if (owner != null)
					return owner;
			}
		} catch (_:Dynamic) {}
		return ownerOfSkill(extractObject(dmg, "baseSkill"));
	}

	/** Display minion only when runtime ownership changed its credited source. */
	static function minionNameOf(rawSource:Dynamic, creditedSource:Dynamic):String {
		if (rawSource == null || sameUnit(rawSource, creditedSource))
			return "";
		var kind = unitKindId(rawSource);
		if (kind.length == 0)
			return "";
		var label = CdbUnitNames.lookup(kind);
		return label.length > 0 ? label : unitName(rawSource);
	}

	/**
	 * Display-only fallback for summon-exclusive attacks after the network payload
	 * has collapsed the actor to the hero. Resolved from the CDB summon map, so the
	 * credited minion is the actual summoned unit (never inferred from ID prefixes).
	 * This never establishes ownership.
	 */
	static function minionNameFromSkill(skillId:String):String {
		if (skillId == null || skillId.length == 0)
			return "";
		return CdbSummonUnits.labelForSkill(skillId);
	}

	static function targetOfDamage(dmg:Dynamic, victim:Dynamic):Dynamic {
		try {
			var dr:st.skill.DamageResult = dmg;
			if (dr != null) {
				var u = dr.get_targetUnit();
				if (u != null)
					return u;
			}
		} catch (_:Dynamic) {}
		if (victim != null)
			return victim;
		return extractObject(dmg, "target");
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
