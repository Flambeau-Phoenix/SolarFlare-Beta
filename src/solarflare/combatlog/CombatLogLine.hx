package solarflare.combatlog;

class CombatLogLine {
	public var sequence:Float = 0;
	public var statusStart:Bool = false;
	public inline function visibleEvent(damage:Bool):Bool {
		return kind == CombatLogCache.KIND_CAST || (damage && localPacket());
	}

	public function activityText():String {
		if (kind != CombatLogCache.KIND_CAST || sourceRole != CombatLogCache.ROLE_YOU) return "";
		var label = skillName.length > 0 ? skillName : skillId;
		return (statusStart ? "Status   " : "Skill    ") + (label.length > 0 ? label : "Unknown");
	}

	public inline function localPacket():Bool {
		return kind == CombatLogCache.KIND_HIT && networkDamageInfo && sourceRole == CombatLogCache.ROLE_YOU && sourceUid != null && sourceUid != "" && sourceUid != "0" && Math.isFinite(amount) && amount > 0;
	}
	public var kind:Int = 0;
	public var skillId:String = "";
	public var skillName:String = "";
	public var skillLabel:String = "";
	public var sourceName:String = "";
	public var sourcePlayer:String = "";
	/** Summoned unit that dealt hit; source remains credited owner. */
	public var minionName:String = "";
	public var targetName:String = "";
	public var targetPlayer:String = "";
	public var sourceRole:Int = 0;
	/** Party membership at capture time, independent of the rift display gate. */
	public var sourceInGroup:Bool = false;
	public var targetRole:Int = 0;
	public var amount:Float = 0;
	public var blockAmt:Float = 0;
	/** Network payload provenance; unavailable DamageResult fields stay null in JSON. */
	public var networkDamageInfo:Bool = false;
	public var sourceUid:String = "";
	public var sourcePlayerUid:String = "";
	public var targetUid:String = "";
	public var blockerId:String = "";
	public var crit:Bool = false;
	public var kill:Bool = false;
	public var blocked:Bool = false;
	public var physical:Bool = false;
	public var magic:Bool = false;
	/** Unknown is distinct from a known direct hit. */
	public var isDoT:Bool = false;
	public var isDoTKnown:Bool = false;
	public var identityGen:Int = -1;
	public var auto:Bool = false;
	public var affinity:String = "";
	public var involvesCurrentTarget:Bool = false;
	public var heroInvolved:Bool = false;
	/** Source or target within CombatLogConfig.PROXIMITY of local hero (pos2D). */
	public var inProximity:Bool = false;
	public var t:Float = 0;
	public var wallMs:Float = 0;
	public var targetHp:Float = 0;
	public var targetMaxHp:Float = 0;
	/** Snapshotted from GetRiftyCache at commit — convict for Wave B exact rift readers. */
	public var inRift:Bool = false;
	public var inBossFight:Bool = false;
	public var riftRemain:Float = -1;
	var cachedTimeMs:Float = -1;
	var cachedTimeText:String = "";

	public function new() {}

	/** Cached local HH:MM:SS label; recomputed only if the snapshot timestamp changes. */
	public function timeText():String {
		var ms = wallMs > 0 ? wallMs : t * 1000;
		if (ms == cachedTimeMs)
			return cachedTimeText;
		cachedTimeMs = ms;
		if (wallMs > 0) {
			var d = Date.fromTime(ms);
			cachedTimeText = two(d.getHours()) + ":" + two(d.getMinutes()) + ":" + two(d.getSeconds());
		} else {
			var sec = Std.int(t);
			cachedTimeText = two(Std.int(sec / 3600) % 24) + ":" + two(Std.int(sec / 60) % 60) + ":" + two(sec % 60);
		}
		return cachedTimeText;
	}

	static function two(v:Int):String return v < 10 ? "0" + v : Std.string(v);

	public function toJson():String {
		var isCast = kind == CombatLogCache.KIND_CAST;
		var isHit = kind == CombatLogCache.KIND_HIT;
		var o:Dynamic = {
			type: "event",
			kind: statusStart ? "status" : kindName(kind),
			skill: isHit ? "" : jsonStr(skillId),
			skillName: isHit ? "" : jsonStr(skillName.length > 0 ? skillName : skillLabel),
			sourcePlayer: jsonStr(sourcePlayer),
			sourcePlayerUid: jsonStr(sourcePlayerUid),
			source: jsonStr(sourceName),
			minion: jsonStr(minionName),
			sourceRole: sourceRole,
			sourceInGroup: sourceInGroup,
			targetPlayer: isCast ? "" : jsonStr(targetPlayer),
			target: isCast ? "" : jsonStr(targetName),
			targetRole: isCast ? CombatLogCache.ROLE_UNKNOWN : targetRole,
			amount: round1(amount),
			block: round1(blockAmt),
			crit: crit,
			kill: kill,
			blocked: blocked,
			physical: physical,
			magic: magic,
			isDoT: isDoT,
			isDoTKnown: isDoTKnown,
			auto: auto,
			affinity: jsonStr(affinity),
			targetHp: isCast ? 0 : round1(targetHp),
			targetMaxHp: isCast ? 0 : round1(targetMaxHp),
			targetHpPct: !isCast && targetMaxHp > 0 ? round2(targetHp / targetMaxHp) : 0,
			inRift: inRift,
			inBossFight: inBossFight,
			riftRemain: round2(riftRemain),
			t: round2(t),
			ms: wallMs
		};
		if (networkDamageInfo) {
			o.payload = "DamageInfo";
			o.sourceUid = sourceUid;
			o.targetUid = targetUid;
			if (targetUid == "" || targetMaxHp <= 0) {
				o.targetHpPct = null;
				o.targetHp = null;
				o.targetMaxHp = null;
			}
			o.blocker = blockerId;
			o.block = null;
			o.blocked = null;
			o.kill = null;
			o.hitCount = null;
			o.shield = null;
			o.physical = null;
			o.magic = null;
		}
		return haxe.Json.stringify(o);
	}

	static function kindName(k:Int):String {
		if (k == CombatLogCache.KIND_CAST)
			return "cast";
		if (k == CombatLogCache.KIND_HIT)
			return "hit";
		if (k == CombatLogCache.KIND_ENCOUNTER)
			return "encounter";
		return "?";
	}

	static function jsonStr(s:String):String {
		if (s == null || s.length == 0)
			return "";
		try {
			var out = new StringBuf();
			var i = 0;
			while (i < s.length) {
				var c = s.charCodeAt(i);
				if (c != null)
					out.addChar(c);
				i++;
			}
			return out.toString();
		} catch (_:Dynamic) {
			return "";
		}
	}

	static function round1(v:Float):Float {
		return Math.isFinite(v) ? Math.ffloor(v * 10 + 0.5) / 10 : 0;
	}

	static function round2(v:Float):Float {
		return Math.isFinite(v) ? Math.ffloor(v * 100 + 0.5) / 100 : 0;
	}
}
