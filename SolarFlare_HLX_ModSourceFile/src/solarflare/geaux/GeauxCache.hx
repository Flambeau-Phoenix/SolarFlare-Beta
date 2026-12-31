package solarflare.geaux;

import solarflare.HealthCache;
import solarflare.FieldWalk;
import solarflare.combo.Combo;
import hlx.runtime.ResolvedMember;

/**
 * Snapshot of hero skill slots + skill book for ImGui.
 * Slot snaps are primitives only. Live Skill pointers live in `liveById` (identity-only,
 * observe/postfix) — draw must never walk them.
 * Game arrays are hl.types.ArrayObj; never recast them to ArrayBase/ArrayDyn across modules.
 */
class GeauxSlotSnap {
	public var index:Int = 0;
	public var id:String = "";
	/** PNG stem for GameIcons (`{iconId}.png`) — prefer script-style `inf.id` over HASH. */
	public var iconId:String = "";
	public var label:String = "";
	public var group:String = "";
	/** Frozen input action from the actual HUD cell, never inferred from position. */
	public var nativeActionId:String = "";
	public var present:Bool = false;
	public var ready:Bool = false;
	public var cooldownValid:Bool = false;
	public var readyFlashUntil:Float = 0;
	public var readyAt:Float=0;
	public var procValid:Bool=false;
	public var procSource:String="";
 public var observedAt:Float=0;
	/** False when off cooldown but missing cast resources (rage/spark/etc.). */
	public var affordable:Bool = true;
	/** SkillScript.shouldPlayInstantly — frozen observe; draw must not query scripts. */
	public var procReady:Bool = false;
	/** Monotonic stamp when procReady last turned on; drives the glimmer. */
	public var procStart:Float = 0;
	public var cdLeft:Float = 0;
	public var cdMax:Float = 0;
	/** Exact observer-provided native total; cdMax can instead be synthesized. */
	public var nativeCdTotal:Float = 0;
	public var nativeCdTotalValid:Bool = false;
	public var observedRank:Null<Int> = null;
	public var nativeCdTotalStatic:Float = 0;
	public var nativeCdRankStatic:Null<Int> = null;
	public var remaining:Float = 0;
	/** Live remaining charges; 0 when skill has no charge pool. */
	public var charges:Int = 0;
	/** Live max charges; 0 = not a charged skill (draw skips). */
	public var chargesMax:Int = 0;
	/** SkillScript stacks (Status-backed); draw when showStacks && stacks > 1. */
	public var stacks:Int = 0;
	/** True while this snap occupies a visible bar cell; replaces an O(count) scan. */
	public var onBar:Bool = false;
	/**
	 * Charge capacity is cached on the equip cadence. Current cooldown duration is
	 * sampled with its live timer to retain trigger-time modifiers; the legacy build caches it.
	 * Separate stamps: the two are written by different callers in the same tick.
	 */
	public var cdStaticGen:Int = -1;
	public var cdMaxStatic:Float = 0;
	public var chargeStaticGen:Int = -1;
	public var chargesMaxStatic:Int = 0;
	/** Frozen PNG stems — draw must not call findSkillById. */
	public var iconCandidates:Array<String> = [];

	public function new() {}
}

/** Reused cooldown poll — no per-slot allocation. */
class GeauxCdPoll {
	public var valid:Bool = false;
	public var max:Float = 0;
	public var nativeTotal:Float = 0;
	public var left:Float = Math.NaN;
	public var prog:Float = Math.NaN;
	public var inCd:Bool = false;
	public var inCdKnown:Bool = false;

	public function new() {}

	public function reset():Void {
		valid = false;
		max = 0;
		nativeTotal = 0;
		left = Math.NaN;
		prog = Math.NaN;
		inCd = false;
		inCdKnown = false;
	}
}

/** Latched ledger rows for one GeauxCache cooldown emit site. */
#if solarflare_telemetry
class GeauxCdBinds {
	public var owner:String = "";
	public var cdLeft = new solarflare.debug.LedgerBinding();
	public var cdMax = new solarflare.debug.LedgerBinding();
	public var ready = new solarflare.debug.LedgerBinding();
	public var id = new solarflare.debug.LedgerBinding();
	public var lastId:String = "";

	public function new() {}
}
#end

class GeauxCache {
 public static function canonicalGlowId(id:String):String {
  var clean=sanitizeSkillId(id); var script=classSignatureScriptId(clean);
  return script.length>0 ? script : clean;
 }
	public static var actionBarLoadoutKey:String = "";
	public static var actionBarCharacterId:String = "";
	public static var actionBarGeneration:Int = 0;
	/** Exact primitive HUD action/skill pairs, including a skill used by multiple actions. */
	public static var nativeActionPairs:Array<{id:String,action:String}> = [];
	static var hudWalkVisited = new haxe.ds.ObjectMap<Dynamic, Bool>();
	static var readyFlashes = new Map<String, ReadyFlashState>();
	static var readySkillRefs = new Map<String, Dynamic>();
	static var attentionStates=new Map<String,SkillAttentionState>();
	static function clearReadyFlashes():Void { readyFlashes.clear(); readySkillRefs.clear(); attentionStates.clear(); }
 public static function invalidateAttention():Void { clearReadyFlashes(); clearLiveRecords(); }

	public static var slots:Array<GeauxSlotSnap> = [];
	/** Observe-only snapshots for aura subjects, including skills outside visible slots. */
	public static var auraSkills:Array<GeauxSlotSnap> = [];
	/** BarTer-assigned skills — light poll, not full Geaux layout. */
	public static var barTerSkills:Array<GeauxSlotSnap> = [];
	static var barTerSeedAt:Float = 0;
	static inline var BARTER_SEED_S:Float = 1.0;
	/** Consecutive action-bar walks that found nothing; drives the seed back-off. */
	static var emptySeedStreak:Int = 0;
	public static var count:Int = 0;
	public static var bookIds:Array<String> = [];
	/** Cached PNG stem parallel to bookIds; resolved during observation, never in a picker draw. */
	public static var bookIconIds:Array<String> = [];
	public static var bookLabels:Array<String> = [];
	public static var bookGroups:Array<String> = [];
	/** Skills currently on the vanilla action bar (flat list). */
	public static var weapons:Array<GeauxSlotSnap> = [];
	/** Unused — kept for older settings / API compat. */
	public static var classSkills:Array<GeauxSlotSnap> = [];
	public static var signatures:Array<GeauxSlotSnap> = [];
	public static var lastUseAt:Map<String, Float> = new Map();
	/** Game-time when CD ends, keyed by Solarflare skill id / kind / inf.id. */
	public static var cdUntil:Map<String, Float> = new Map();
	public static var cdMaxById:Map<String, Float> = new Map();

	/** Identity-only Skill instances keyed by script/HASH id. Observe polls getters; draw never reads this. */
	static var liveById:Map<String, Dynamic> = new Map();
	/** Advances whenever liveById changes. A skill already remembered under an id at this generation needs no second pass. */
	static var liveGen:Int = 0;
	static var rememberedSkill:Map<String, Dynamic> = new Map();
	static var rememberedGen:Map<String, Int> = new Map();
	/** Set when a put was withheld to protect an in-cooldown skill; such a pass is never memoized, so it retries as before. */
	static var rememberDeferred:Bool = false;
	/** Static `inf.props.costs` per layout pass; affordability still evaluates live resource values. */
	static var costsById:Map<String, Dynamic> = new Map();
	static var costsKnown:Map<String, Bool> = new Map();
	static var costSpecsById:Map<String, Array<{atb:String, amount:Float}>> = new Map();
	/** How often the cheap layout fingerprint is re-checked for a missed dirty edge. */
	static inline var LAYOUT_RECOVERY_S:Float = 15.0;
	/** Unconditional rebuild interval; the full HUD walk costs tens of ms, so it is rare. */
	static inline var LAYOUT_FORCED_S:Float = 120.0;
	static var layoutCheckAt:Float = 0;
	static var layoutPrint:String = "";
	/** BarTer's seed walk only re-runs on change (weapon key, slot counts); this is its slow safety net. */
	static inline var BARTER_RECOVERY_S:Float = 300.0;
	static var actionBarCountPrint:String = "";
	static var barTerWalkAt:Float = 0;
	static inline var TELEMETRY_IDLE_S:Float = 0.12; // ~8 Hz idle
	static inline var TELEMETRY_HOT_S:Float = 0.05; // ~20 Hz while CD/drag/builder/dirty
	static var layoutAt:Float = 0;
	static var layoutDirty:Bool = true;
	static var slotsDirty:Bool = false;
	static final slotEdits = new SlotEdits();
	static var layoutHero:Dynamic = null;
	static var layoutCount:Int = -1;
	static var layoutOverrideKey:String = "";
	static inline var EQUIP_S:Float = 0.35;
	/** Safety net for what the source fingerprint cannot see (talent ranks, gear stats): the full re-read is forced this often. */
	static inline var EQUIP_FORCED_S:Float = 2.0;
	static var equipAt:Float = 0;
	static var equipForcedAt:Float = 0;
	/** References of every equipped skill source at the last read; the fingerprint is "same references, same order". */
	static var equipSources:Array<Dynamic> = [];
	static var equipSourcesNext:Array<Dynamic> = [];
	static var equipDirty:Bool = true;
	static var telemetryAt:Float = 0;
	static var telemetryDirty:Bool = true;
	/** Advances with the equip cadence; invalidates per-snap static skill metadata. */
	static var staticGen:Int = 0;

	/** Vanilla action-bar Skill / SkillButton pinned by id (layout / equip). Observe polls these pointers only. */
	static var barSkillById:Map<String, Dynamic> = new Map();
	static var barBtnById:Map<String, Dynamic> = new Map();
	/** Cached HUD bar roots after first successful resolve — skip full HUD crawl on later layouts. */
	static var cachedBarRoots:Array<Dynamic> = null;
	/** Observer-owned typed slot descriptors, retained across native strip visibility changes. */
	static var nativeSlots:Map<String,Dynamic>=new Map();
	static var nativeSlotTypes:Map<String,hl.Type>=new Map();
	public static function nativeSlotSkill(action:String,hero:Dynamic):{readable:Bool,base:Dynamic,effective:Dynamic} {
		var node=nativeSlots.get(action);
		if (node==null || hero==null) return {readable:false,base:null,effective:null};
		return solarflare.barter.BarTerNativeSlotAccess.read(node,action,hero);
	}
	static function captureNativeSlot(node:Dynamic):Void {
		#if hl
		try {
			var type=hl.Type.getDynamic(node); var wanted=nativeSlotTypes.get("ui.hud.SkillSlotButton"); var valid=false;
			if (wanted!=null) valid=type.safeCast(wanted);
			else { var depth=0; while (type.kind==hl.Type.TypeKind.HObj && depth++<16) { if (type.getTypeName()=="ui.hud.SkillSlotButton") { nativeSlotTypes.set("ui.hud.SkillSlotButton",type); valid=true; break; } type=type.getSuper(); } }
			if (!valid) return;
			var slot:ui.hud.SkillSlotButton=node; var input=solarflare.EngineText.cleanId(slot.input);
			var action=solarflare.barter.BarTerWeaponLayouts.normalize(input);
			if (action.length>0 && slot.unit==hudHero) nativeSlots.set(action,node);
		} catch (_:Dynamic) {}
		#end
	}
	static var iconCandidatesCache:Map<String, Array<String>> = new Map();
	static var cdMaxFieldWin:String = "";
	static var cdPoll = new GeauxCdPoll();

	static var availMem:ResolvedMember;
	static var detailsMem:ResolvedMember;
	static var overrideMem:ResolvedMember;
	static var cdLeftMem:ResolvedMember;
	static var cdEffMem:ResolvedMember;
	static var cdMem:ResolvedMember;
	static var cdProgMem:ResolvedMember;
	static var levelMem:ResolvedMember;
	static var activeWepMem:ResolvedMember;
	static var wep1Mem:ResolvedMember;
	static var wep2Mem:ResolvedMember;
	static var offWepMem:ResolvedMember;
	static var secondaryWepMem:ResolvedMember;
	static var offSkillMem:ResolvedMember;
	static var arsSkillsMem:ResolvedMember;
	static var arsSlotsMem:ResolvedMember;
	static var byInputMem:ResolvedMember;
	static var passiveMem:ResolvedMember;
	static var isPassiveMem:ResolvedMember;
	static var isActiveMem:ResolvedMember;
	static var fromArsMem:ResolvedMember;
	static var isClassSkillMem:ResolvedMember;
	static var wepSkillMem:ResolvedMember;
	static var fromWepMem:ResolvedMember;
	static var isSignatureMem:ResolvedMember;
	static var isDashMem:ResolvedMember;
	static var skillMainWepMem:ResolvedMember;
	/** One getSkillByInput pass per observe — matching snaps does not re-hit Hero. */
	static var barInputSkills:Array<Dynamic> = [];

	/**
	 * Inputs the installed build's Hero.getSkillByInput accepts (HLB v6, 5f288029: a string switch over exactly
	 * these; every other name throws, and each throw captures a stack). Names outside this list are still tried
	 * once so a future build that accepts more keeps working; a throwing name is remembered and skipped.
	 */
	static var inputMiss:Map<String, Bool> = new Map();
	static inline function heroInputKnown(input:String):Bool {
		return input == "Attack" || input == "Secondary" || input == "WeaponSkill1" || input == "WeaponSkill2"
			|| input == "WeaponSkill3" || input == "WeaponSkill4";
	}

	/** Guarded Hero.getSkillByInput: never throws, throws internally at most once per unsupported name. */
	public static function skillByInput(hero:Dynamic, input:String):Dynamic {
		if (hero == null || input == null || input.length == 0 || inputMiss.exists(input))
			return null;
		try {
			var h:ent.Hero = cast hero;
			return h.getSkillByInput(input);
		} catch (_:Dynamic) {
			if (!heroInputKnown(input))
				inputMiss.set(input, true);
		}
		return null;
	}
	static var hudWalkNodes:Int = 0;
	static var hudCandidates:Int = 0;
	static var hudGeneric:Int = 0;
	static var hudHero:Dynamic = null;
	/** When true, pushSkillSnap trusts the vanilla action bar (skip isActiveSkill gate). */
	static var trustHudSkills:Bool = false;

	/** Class signature script ids (Warrior/Mage do not use `_Sig_` naming). */
	public static inline var WARRIOR_SIG_SCRIPT:String = "Warrior_Rage_Strike";
	public static inline var MAGE_SIG_SCRIPT:String = "Mage_RayOfSpark";
	public static inline var PRIEST_SIG_SCRIPT:String = "Priest_Sig_DivineIntervention";
	public static inline var ROGUE_SIG_SCRIPT:String = "Rogue_Sig_Finisher";

	public static var CLASS_SIGNATURE_SCRIPTS:Array<String> = [
		WARRIOR_SIG_SCRIPT,
		MAGE_SIG_SCRIPT,
		PRIEST_SIG_SCRIPT,
		ROGUE_SIG_SCRIPT
	];

	/** True while Judgment / Divine Intervention still has remaining CD. Vitals prayers ignore this. */
	public static function judgmentOnCooldown():Bool {
		if (!solarflare.PrayerCache.active)
			return false;
		var snap = findSnap(PRIEST_SIG_SCRIPT);
		if (snap == null)
			snap = findSnap(solarflare.PrayerCache.judgmentId());
		if (snap == null || !snap.present)
			return false;
		return !snap.ready || snap.cdLeft > 0.05 || snap.remaining > 0.02;
	}

	static var signatureHashesReady:Bool = false;
	static var warriorSigHash:String = "";
	static var mageSigHash:String = "";
	static var priestSigHash:String = "";
	static var rogueSigHash:String = "";

	/**
	 * Frozen slot lookup for observe/draw. Never walks live Skill pointers.
	 * Matches script id, HASH, icon stem, and iconCandidates.
	 */
	public static function findSnap(id:String):GeauxSlotSnap {
		if (id == null || id.length == 0)
			return null;
		var found = matchSnapList(slots, id);
		if (found != null)
			return found;
		found = matchSnapList(weapons, id);
		if (found != null)
			return found;
		return matchSnapList(signatures, id);
	}

	/** Cooldown links use skill identity. Art and display labels can be shared by different skills. */
	public static function findActionSkillSnap(id:String):GeauxSlotSnap {
		if (id == null || id.length == 0)
			return null;
		var want = id.toLowerCase();
		var script = solarflare.EngineSkillId.display(id).toLowerCase();
		var found = matchSkillIdentity(weapons, want, script);
		if (found == null) found = matchSkillIdentity(classSkills, want, script);
		if (found == null) found = matchSkillIdentity(signatures, want, script);
		if (found == null) found = matchSkillIdentity(slots, want, script);
		return found;
	}

	static function matchSkillIdentity(list:Array<GeauxSlotSnap>, want:String, script:String):GeauxSlotSnap {
		for (snap in list)
			if (snap != null && snap.present && snapTokenEq(snap.id, want, script))
				return snap;
		return null;
	}

	static function matchSnapList(list:Array<GeauxSlotSnap>, id:String):GeauxSlotSnap {
		if (list == null)
			return null;
		var want = id.toLowerCase();
		var shown = solarflare.EngineSkillId.display(id);
		var shownLow = shown.toLowerCase();
		var labelHit:GeauxSlotSnap = null;
		for (s in list) {
			if (s == null)
				continue;
			if (!s.present && (s.id == null || s.id.length == 0))
				continue;
			if (snapTokenEq(s.id, want, shownLow) || snapTokenEq(s.iconId, want, shownLow))
				return s;
			if (s.iconCandidates != null) {
				for (c in s.iconCandidates) {
					if (snapTokenEq(c, want, shownLow))
						return s;
				}
			}
			if (labelHit == null && s.label != null && s.label.toLowerCase() == want)
				labelHit = s;
		}
		return labelHit;
	}

	static function snapTokenEq(have:String, wantLow:String, shownLow:String):Bool {
		if (have == null || have.length == 0)
			return false;
		var h = have.toLowerCase();
		if (h == wantLow)
			return true;
		if (shownLow.length > 0 && h == shownLow)
			return true;
		var hs = solarflare.EngineSkillId.display(have).toLowerCase();
		if (hs.length == 0)
			return false;
		return hs == wantLow || (shownLow.length > 0 && hs == shownLow);
	}

	public static function markLayoutDirty():Void {
		layoutDirty = true;
		equipDirty = true;
		telemetryDirty = true;
		solarflare.ObserveDemand.markGeauxDirty();
	}

	/** A cell edit or grid resize. The native bar is unchanged, so skip its HUD walk. */
	public static function markSlotsDirty():Void {
		slotsDirty = true;
		telemetryDirty = true;
		solarflare.ObserveDemand.markGeauxDirty();
	}

	/** Drop cached HUD roots (zone unload / hero change). Next layout rediscovers. */
	public static function invalidateBarRoots():Void {
		nativeSlots.clear();
		clearReadyFlashes();
		cancelBuild();
		cachedBarRoots = null;
	}

	/** The no-hero reset has run; cleared again once a hero is sampled. */
	static var noHeroCleared:Bool = false;

	public static function sample(heroDyn:Dynamic, visibleCount:Int, overrides:Array<String> = null,
			watchedSkills:Array<String> = null, linkedSkill:String = ""):Void {
		if (visibleCount < 0)
			visibleCount = 0;
		ensureSlots(visibleCount);
		count = visibleCount;
		markOnBar();
		if (heroDyn == null) {
			for (i in 0...visibleCount)
				clearSlot(slots[i], i);
			// Loading screens run this every heavy pass: reset the containers once, not per call.
			if (noHeroCleared)
				return;
			noHeroCleared = true;
			clearLiveRecords();
			auraSnapPool.clear();
			barTerPool.clear();
			availMemo.clear();
			availWeapons = null;
			auraSkills = [];
			clearReadyFlashes();
			weapons = [];
			classSkills = [];
			signatures = [];
			bookIds = [];
			bookIconIds = [];
			bookLabels = [];
			bookGroups = [];
			liveById = new Map();
			resetRemembered();
			clearEquipSources();
			barSkillById = new Map();
			barBtnById = new Map();
			costsById = new Map();
			costsKnown = new Map();
			costSpecsById = new Map();
			cancelBuild();
			cachedBarRoots = null;
			nativeSlots.clear();
			layoutDirty = true;
			layoutHero = null;
			layoutCount = -1;
			layoutOverrideKey = "";
			telemetryAt = 0;
			telemetryDirty = true;
			return;
		}
		noHeroCleared = false;
		var okey = overrideKey(overrides, visibleCount);
		var heroChanged = false;
		try
			heroChanged = (cast heroDyn : Dynamic) != (cast layoutHero : Dynamic)
		catch (_:Dynamic)
			heroChanged = true;
		if (heroChanged) {
			clearEquipSources();
			cancelBuild();
			cachedBarRoots = null;
			auraSkills = [];
			clearReadyFlashes();
			// Live records and pools hold the previous hero's snaps.
			clearLiveRecords();
			auraSnapPool.clear();
			barTerPool.clear();
			availMemo.clear();
			availWeapons = null;
		}
		var now = nowStamp();
		// Layout only on dirty / identity / slot-count change; rare time fallback for missed dirty edges.
		// The time fallback only pays for the full rebuild when the cheap fingerprint moved (or on the long interval).
		var changed = layoutDirty || heroChanged;
		var building = build != null && !build.barOnly;
		// A newer edit makes the bar being prepared obsolete.
		if (building && (slotsDirty || layoutCount != visibleCount || okey != build.overrideKey))
			changed = true;
		if (!building && !changed && (slotsDirty || layoutCount != visibleCount || okey != layoutOverrideKey)) {
			// Any doubt about the cached native bar falls back to full discovery.
			if (layoutAt <= 0 || cachedBarRoots == null || weapons.length == 0 || layoutFingerprint(heroDyn) != layoutPrint)
				changed = true;
			else {
				slotsDirty = false;
				layoutCount = visibleCount;
				layoutOverrideKey = okey;
				refreshSlots(heroDyn, visibleCount, overrides);
				telemetryDirty = true;
			}
		}
		var recovery = false;
		if (!building && layoutAt > 0 && now >= layoutCheckAt) {
			layoutCheckAt = now + LAYOUT_RECOVERY_S;
			var moved = layoutFingerprint(heroDyn) != layoutPrint;
			recovery = moved || now >= layoutAt + LAYOUT_FORCED_S;
		}
		if (changed || recovery) {
			if (recovery && !changed) solarflare.runtime.RuntimeMetrics.layoutRecoveryPolls++;
			// A new hero, a resized grid or an incomplete bar has nothing worth showing meanwhile: rebuild at once.
			var spread = !heroChanged && layoutAt > 0 && layoutCount == visibleCount && canSpread(now);
			layoutHero = heroDyn;
			layoutCount = visibleCount;
			layoutAt = now;
			layoutCheckAt = now + LAYOUT_RECOVERY_S;
			layoutDirty = slotsDirty = false;
			if (spread)
				beginBuild(heroDyn, false, visibleCount, overrides, okey, now);
			else {
				if (building) solarflare.runtime.RuntimeMetrics.layoutFallbacks++;
				build = null;
				buildWantedAt = 0;
				buildFailed = false;
				layoutOverrideKey = okey;
				refreshLayout(heroDyn, visibleCount, overrides, heroChanged ? "hero" : recovery ? "layoutRecovery" : "layout");
				layoutPrint = layoutFingerprint(heroDyn);
				equipDirty = true;
				telemetryDirty = true;
			}
		}
		var telemInterval = telemetryInterval();
		if (telemetryDirty || now >= telemetryAt) {
			telemetryDirty = false;
			solarflare.ObserveDemand.geauxDirty = false;
			telemetryAt = now + telemInterval;
			tickTelemetry(heroDyn, watchedSkills, linkedSkill);
		}
	}

	/** Weapons plus the skill-list lengths the layout is built from. A few field reads, no HUD walk. */
	/** Slot-list lengths: the cheap part of the layout fingerprint, also watched by the BarTer action-bar walk. */
	static function slotCountPrint(hero:Dynamic):String {
		if (hero == null)
			return "";
		var print = arrayLen(field(hero, "skillSlots")) + "|" + arrayLen(field(hero, "weaponSkills"));
		try {
			print += "|" + arrayLen(field(field(hero, "specialization"), "skillSlots"));
		} catch (_:Dynamic) {}
		return print;
	}

	static function layoutFingerprint(hero:Dynamic):String {
		if (hero == null)
			return "";
		return solarflare.barter.BarTerCache.weaponLoadoutKey(hero) + "|" + slotCountPrint(hero);
	}

	static function telemetryInterval():Float {
		// Aura skill subjects ride the same sampler; do NOT force 20 Hz solely because
		// auras exist — that doubled combat cost with Geaux slot polls. Idle unless CD/hot.
		if (solarflare.ObserveDemand.geauxBuilder || solarflare.ObserveDemand.geauxDirty || telemetryDirty)
			return TELEMETRY_HOT_S;
		// Hot while any visible slot has a live cooldown.
		var n = count < slots.length ? count : slots.length;
		for (i in 0...n) {
			var s = slots[i];
			if (s != null && (s.cdLeft > 0.05 || s.remaining > 0.02))
				return TELEMETRY_HOT_S;
		}
		return TELEMETRY_IDLE_S;
	}

	static function overrideKey(overrides:Array<String>, n:Int):String {
		if (overrides == null || n <= 0)
			return "";
		var b = new StringBuf();
		for (i in 0...n) {
			if (i > 0)
				b.add("|");
			if (i < overrides.length && overrides[i] != null)
				b.add(overrides[i]);
		}
		return b.toString();
	}

	/** Work per frame while a layout is prepared. One step may finish slightly past it. */
	static inline var SLICE_S:Float = 0.003;
	/** Repeated changes may restart a build only this long before the bar is rebuilt in one frame. */
	static inline var SPREAD_LIMIT_S:Float = 0.75;
	static var build:LayoutBuild;
	static var buildWantedAt:Float = 0;
	static var buildFailed:Bool = false;

	static function canSpread(now:Float):Bool {
		return !buildFailed && cachedBarRoots != null && weapons != null && weapons.length > 0
			&& (buildWantedAt <= 0 || now - buildWantedAt < SPREAD_LIMIT_S);
	}

	/** Forget unfinished work. A full layout is still owed, so the next sample starts again. */
	static function cancelBuild():Void {
		if (build == null) return;
		if (build.barOnly) barTerSeedAt = buildWantedAt = 0;
		else layoutDirty = true;
		build = null;
	}

	static function beginBuild(hero:Dynamic, barOnly:Bool, count:Int, overrides:Array<String>, okey:String, now:Float):Void {
		if (build != null) solarflare.runtime.RuntimeMetrics.layoutRestarts++;
		if (buildWantedAt <= 0) buildWantedAt = now;
		var b = new LayoutBuild(hero, barOnly, count, overrides, okey, layoutFingerprint(hero), now);
		// A BarTer refresh replaces only the bar list; everything else stays shared with the visible layout.
		b.liveById = barOnly ? liveById : new Map();
		b.rememberedSkill = barOnly ? rememberedSkill : new Map();
		b.rememberedGen = barOnly ? rememberedGen : new Map();
		b.barSkillById = barOnly ? barSkillById : new Map();
		b.barBtnById = barOnly ? barBtnById : new Map();
		b.costsById = barOnly ? costsById : new Map();
		b.costsKnown = barOnly ? costsKnown : new Map();
		b.costSpecsById = barOnly ? costSpecsById : new Map();
		b.classSkills = barOnly ? classSkills : [];
		b.signatures = barOnly ? signatures : [];
		b.slots = barOnly ? slots : [];
		b.bookIds = barOnly ? bookIds : [];
		b.bookIconIds = barOnly ? bookIconIds : [];
		b.bookLabels = barOnly ? bookLabels : [];
		b.bookGroups = barOnly ? bookGroups : [];
		addBarSteps(b);
		if (!barOnly) addLayoutSteps(b);
		build = b;
	}

	/** Same discovery order as sampleActionBar, in resumable pieces. */
	static function addBarSteps(b:LayoutBuild):Void {
		var hero = b.hero;
		function bar(step:Void->Void):Void b.steps.add(function() { trustHudSkills = true; step(); trustHudSkills = false; return true; });
		b.steps.add(function() {
			if (b.walk == null) {
				refreshBarRoots();
				b.walk = new BarHudRecovery(cachedBarRoots, nowStamp());
			}
			b.walk.step(plainField, objectChildren, arrayLen, arrayAt, 256, nowStamp() + 0.001);
			return b.walk.complete;
		});
		b.steps.add(function() {
			refreshBarRoots();
			if (b.walk.usable(cachedBarRoots, plainField, objectChildren, arrayAt)) {
				solarflare.runtime.RuntimeMetrics.hudPrepared++;
				return true;
			}
			// The game rebuilt its bar while it was being read. Read it again.
			solarflare.runtime.RuntimeMetrics.hudDiscarded++;
			if (++b.retries > 5) throw "The action bar keeps changing";
			b.walk = null;
			b.steps.back();
			return false;
		});
		b.steps.add(function() {
			if (b.nextCandidate < b.walk.candidates.length) {
				hudHero = hero;
				trustHudSkills = true;
				ingestAnyBarSlot(b.walk.candidates[b.nextCandidate++]);
				trustHudSkills = false;
				hudHero = null;
				return false;
			}
			if (weapons.length == 0) throw "No skills found by the short scan";
			return true;
		});
		bar(function() fillBarFromInputs(hero));
		bar(function() fillBarFromWeaponSkills(hero));
		bar(function() fillBarFromSkillSlots(hero));
		bar(function() fillBarFromEquipment(hero));
		bar(function() fillBarFromArsenalApi(hero));
		bar(function() { fillBarFromOffhand(hero); finishActionBar(hero); });
	}

	/** Same order as refreshLayout, in resumable pieces. */
	static function addLayoutSteps(b:LayoutBuild):Void {
		var hero = b.hero;
		function step(f:Void->Void):Void b.steps.add(function() { f(); return true; });
		step(function() sampleClassSkills(hero));
		step(function() sampleSignatures(hero));
		step(function() { refreshBook(hero); refreshBookFromBar(); refreshBookFromSignatures(); });
		for (i in 0...b.count) step(function() {
			// Carry the visible cell's state across, as refilling it in place does.
			var snap = new GeauxSlotSnap();
			if (i < b.slots.length && b.slots[i] != null) copySnap(snap, b.slots[i], i);
			slots[i] = snap;
			fillSlots(hero, b.overrides, [i]);
		});
		step(function() { refreshPrayerReady(); freezeSlotIcons(b.count); });
	}

	/** Exchange the prepared containers with the visible ones. Calling it twice restores both. */
	static function exchangeLayout(b:LayoutBuild):Void {
		var liveByIdNow = liveById; liveById = b.liveById; b.liveById = liveByIdNow;
		var rememberedSkillNow = rememberedSkill; rememberedSkill = b.rememberedSkill; b.rememberedSkill = rememberedSkillNow;
		var rememberedGenNow = rememberedGen; rememberedGen = b.rememberedGen; b.rememberedGen = rememberedGenNow;
		var barSkillByIdNow = barSkillById; barSkillById = b.barSkillById; b.barSkillById = barSkillByIdNow;
		var barBtnByIdNow = barBtnById; barBtnById = b.barBtnById; b.barBtnById = barBtnByIdNow;
		var costsByIdNow = costsById; costsById = b.costsById; b.costsById = costsByIdNow;
		var costsKnownNow = costsKnown; costsKnown = b.costsKnown; b.costsKnown = costsKnownNow;
		var costSpecsByIdNow = costSpecsById; costSpecsById = b.costSpecsById; b.costSpecsById = costSpecsByIdNow;
		var weaponsNow = weapons; weapons = b.weapons; b.weapons = weaponsNow;
		var classSkillsNow = classSkills; classSkills = b.classSkills; b.classSkills = classSkillsNow;
		var signaturesNow = signatures; signatures = b.signatures; b.signatures = signaturesNow;
		var slotsNow = slots; slots = b.slots; b.slots = slotsNow;
		var bookIdsNow = bookIds; bookIds = b.bookIds; b.bookIds = bookIdsNow;
		var bookIconIdsNow = bookIconIds; bookIconIds = b.bookIconIds; b.bookIconIds = bookIconIdsNow;
		var bookLabelsNow = bookLabels; bookLabels = b.bookLabels; b.bookLabels = bookLabelsNow;
		var bookGroupsNow = bookGroups; bookGroups = b.bookGroups; b.bookGroups = bookGroupsNow;
		var nativeActionPairsNow = nativeActionPairs; nativeActionPairs = b.nativeActionPairs; b.nativeActionPairs = nativeActionPairsNow;
		var actionBarLoadoutKeyNow = actionBarLoadoutKey; actionBarLoadoutKey = b.loadoutKey; b.loadoutKey = actionBarLoadoutKeyNow;
		var actionBarCountPrintNow = actionBarCountPrint; actionBarCountPrint = b.countPrint; b.countPrint = actionBarCountPrintNow;
		var actionBarCharacterIdNow = actionBarCharacterId; actionBarCharacterId = b.characterId; b.characterId = actionBarCharacterIdNow;
		var actionBarGenerationNow = actionBarGeneration; actionBarGeneration = b.generation; b.generation = actionBarGenerationNow;
		var barTerWalkAtNow = barTerWalkAt; barTerWalkAt = b.walkedAt; b.walkedAt = barTerWalkAtNow;
	}

	/** Once per frame, outside draw: continue a prepared layout and install it when complete. */
	public static function advanceLayout(heroDyn:Dynamic):Void {
		var b = build;
		if (b == null)
			return;
		// This runs before sampling. An edit since the last sample can replace
		// the overrides array, leaving the build's own copy apparently valid.
		if (heroDyn == null || b.hero != heroDyn || (!b.barOnly && (layoutDirty || slotsDirty))) {
			cancelBuild();
			return;
		}
		var started = nowStamp();
		var generation = actionBarGeneration;
		var done = false;
		var failed = false;
		exchangeLayout(b);
		identityScope = true;
		try done = b.steps.run(started + SLICE_S) catch (_:Dynamic) failed = true;
		clearIdentityScope();
		trustHudSkills = false;
		hudHero = null;
		exchangeLayout(b);
		if (failed) {
			solarflare.runtime.RuntimeMetrics.layoutFallbacks++;
			buildFailed = true;
			cancelBuild();
			solarflare.ObserveDemand.markGeauxDirty();
		} else if (done) {
			if (overrideKey(b.overrides, b.count) != b.overrideKey || layoutFingerprint(heroDyn) != b.print) {
				// Weapons or cells moved on while this was prepared. Never install an outdated bar.
				solarflare.runtime.RuntimeMetrics.layoutRestarts++;
				cancelBuild();
				solarflare.ObserveDemand.markGeauxDirty();
			} else {
				exchangeLayout(b);
				actionBarGeneration = generation + 1;
				build = null;
				buildWantedAt = 0;
				if (!b.barOnly) {
					slotEdits.record(b.overrides, b.count);
					layoutOverrideKey = b.overrideKey;
					layoutPrint = b.print;
					equipDirty = true;
				}
				telemetryDirty = true;
				// Poll live cooldowns and procs before this frame is drawn.
				solarflare.ObserveDemand.markGeauxDirty();
				solarflare.runtime.RuntimeMetrics.layoutBuildTime.note(nowStamp() - b.startedAt);
			}
		}
		solarflare.runtime.RuntimeMetrics.noteLayoutSlice(nowStamp() - started);
	}

	/** HUD walk + slot identity in one pass, for a new hero or when a spread build is not possible. Not for draw(). */
	static function refreshLayout(heroDyn:Dynamic, visibleCount:Int, overrides:Array<String>, reason:String):Void {
		identityScope = true;
		try { rebuildLayout(heroDyn, visibleCount, overrides, reason); clearIdentityScope(); }
		catch (e:Dynamic) { clearIdentityScope(); throw e; }
	}

	static function rebuildLayout(heroDyn:Dynamic, visibleCount:Int, overrides:Array<String>, reason:String):Void {
		var started = nowStamp();
		liveById = new Map();
		resetRemembered();
		barSkillById = new Map();
		barBtnById = new Map();
		costsById = new Map();
		costsKnown = new Map();
		costSpecsById = new Map();
		sampleActionBar(heroDyn, reason);
		var at = nowStamp();
		solarflare.runtime.RuntimeMetrics.layoutBarTime.note(at - started);
		sampleClassSkills(heroDyn);
		sampleSignatures(heroDyn);
		var next = nowStamp();
		solarflare.runtime.RuntimeMetrics.layoutClassTime.note(next - at);
		refreshBook(heroDyn);
		refreshBookFromBar();
		refreshBookFromSignatures();
		at = nowStamp();
		solarflare.runtime.RuntimeMetrics.layoutBookTime.note(at - next);
		fillSlots(heroDyn, overrides, [for (i in 0...visibleCount) i]);
		slotEdits.record(overrides, visibleCount);
		refreshPrayerReady();
		freezeSlotIcons(visibleCount);
		next = nowStamp();
		solarflare.runtime.RuntimeMetrics.layoutSlotsTime.note(next - at);
		solarflare.runtime.RuntimeMetrics.noteLayout(next - started);
	}

	/** Refill only the edited cells. Every untouched cell keeps its live cooldown state. */
	static function refreshSlots(heroDyn:Dynamic, visibleCount:Int, overrides:Array<String>):Void {
		var started = nowStamp();
		var edited = slotEdits.take(overrides, visibleCount);
		fillSlots(heroDyn, overrides, edited);
		refreshPrayerReady();
		for (i in edited) freezeSlotIcon(slots[i]);
		solarflare.runtime.RuntimeMetrics.slotEditTime.note(nowStamp() - started);
	}

	static function fillSlots(heroDyn:Dynamic, overrides:Array<String>, indexes:Array<Int>):Void {
		var runtimeSlots = field(heroDyn, "skillSlots");
		var specSlots = null;
		try {
			var spec = field(heroDyn, "specialization");
			specSlots = field(spec, "skillSlots");
		} catch (_:Dynamic) {}
		for (i in indexes) {
			var overrideId = "";
			if (overrides != null && i < overrides.length && overrides[i] != null)
				overrideId = overrides[i];
			fillSlot(heroDyn, runtimeSlots, specSlots, slots[i], i, overrideId);
		}
	}

	/** Per-observe: one slot loop binds Skill, cooldown, and afford. HUD / cdUntil never write snaps. */
	static function tickTelemetry(heroDyn:Dynamic, watchedSkills:Array<String>, linkedSkill:String):Void {
		var now = nowStamp();
		if (equipDirty || now >= equipAt) {
			// Comparing references is cheap; the full re-read (parse, pin, alias and input-skill lookups) runs on an edge,
			// when a source moved, or on the forced safety net.
			var moved = equipSourcesMoved(heroDyn);
			if (equipDirty || moved || now >= equipForcedAt) {
				// Recheck aliases/prayer classification even when the skill object survived a metadata change.
				resetRemembered();
				var equipStart = nowStamp();
				// Each skill's aliases are needed several times in this pass; read them once.
				identityScope = true;
				try { rememberEquipped(heroDyn); clearIdentityScope(); }
				catch (e:Dynamic) { clearIdentityScope(); throw e; }
				solarflare.runtime.RuntimeMetrics.equipReadTime.note(nowStamp() - equipStart);
				equipForcedAt = now + EQUIP_FORCED_S;
				// Gear / talents may have changed, so re-read static skill metadata once.
				staticGen++;
			}
			equipDirty = false;
			equipAt = now + EQUIP_S;
		}
		tickSlots(heroDyn);
		tickAuraSkills(heroDyn);
		refreshFromLive(weapons);
		if (watchedSkills != null) for (id in watchedSkills)
			tickSlot(cast heroDyn, heroDyn, findActionSkillSnap(id), true);
		if (linkedSkill != null && linkedSkill.length > 0 && (watchedSkills == null || watchedSkills.indexOf(linkedSkill) < 0))
			tickSlot(cast heroDyn, heroDyn, findActionSkillSnap(linkedSkill), true);
		var active = activeIdsBuf;
		active.clear();
		for (s in slots) if (s.present) active.set(s.id, true);
		for (s in auraSkills) if (s.present) active.set(s.id, true);
		// Geaux must never retire the edges of a skill demanded only by BarTer.
		for (id in solarflare.ObserveDemand.barterSkillIds) active.set(id,true);
		for (s in barTerSkills) if(s.present) active.set(s.id,true);
  if(solarflare.ObserveDemand.barter) for(s in solarflare.barter.BarTerNativeKeys.skills) if(s.fresh!=false) active.set(s.id,true);
		staleKeysBuf.resize(0);
		for (key in readyFlashes.keys()) if (!active.exists(key)) staleKeysBuf.push(key);
		for (key in staleKeysBuf) { readyFlashes.remove(key); readySkillRefs.remove(key); attentionStates.remove(key); }
		staleKeysBuf.resize(0);
	}

	/** Reused every telemetry tick (was a new Map per tick at up to 20 Hz). */
	static var activeIdsBuf:Map<String, Bool> = new Map();
	static var staleKeysBuf:Array<String> = [];

	/** Keep liveById pointed at whatever is currently equipped so CD polls hit the real Skill. */
	/** Reused by rememberEquipped (runs on the equip timer; was a new array of arrays each time). */
	static var equipListsBuf:Array<Dynamic> = [];

	/** The skill lists the equipped set is read from. Typed GameLib reads first; the generic field walk only when a typed read yields nothing. */
	static function collectEquipLists(heroDyn:Dynamic):Array<Dynamic> {
		var lists = equipListsBuf;
		lists.resize(0);
		var hero:ent.Hero = null;
		try
			hero = cast heroDyn
		catch (_:Dynamic) {}
		var slotsList:Dynamic = null;
		var weaponList:Dynamic = null;
		var attackList:Dynamic = null;
		try {
			slotsList = hero.skillSlots;
			weaponList = hero.weaponSkills;
			attackList = hero.attackSkills;
		} catch (_:Dynamic) {}
		lists.push(slotsList != null ? slotsList : field(heroDyn, "skillSlots"));
		lists.push(weaponList != null ? weaponList : field(heroDyn, "weaponSkills"));
		lists.push(attackList != null ? attackList : field(heroDyn, "attackSkills"));
		try {
			var spec = field(heroDyn, "specialization");
			lists.push(field(spec, "skillSlots"));
		} catch (_:Dynamic) {}
		return lists;
	}

	/** Drop observation-only engine references when their hero leaves. */
	static function clearEquipSources():Void {
		equipSources.resize(0);
		equipSourcesNext.resize(0);
		equipListsBuf.resize(0);
		equipAt = 0;
		equipForcedAt = 0;
		equipDirty = true;
	}

	/** True when any equipped skill reference (or list length) differs from the previous call. References only: no parsing, no allocation per skill. */
	static function equipSourcesMoved(heroDyn:Dynamic):Bool {
		if (heroDyn == null)
			return true;
		var next = equipSourcesNext;
		next.resize(0);
		for (arr in collectEquipLists(heroDyn)) {
			var n = arrayLen(arr);
			next.push(n);
			if (n <= 0 || n > 64)
				continue;
			for (i in 0...n)
				next.push(arrayAt(arr, i));
		}
		next.push(field(heroDyn, "dashSkill"));
		next.push(field(heroDyn, "secondarySkill"));
		next.push(field(heroDyn, "attackComboSkill"));
		var prev = equipSources;
		var moved = prev.length != next.length;
		if (!moved) {
			for (i in 0...next.length) {
				if (prev[i] != next[i]) {
					moved = true;
					break;
				}
			}
		}
		equipSources = next;
		equipSourcesNext = prev;
		return moved;
	}

	static function rememberEquipped(heroDyn:Dynamic):Void {
		if (heroDyn == null)
			return;
		var lists = collectEquipLists(heroDyn);
		for (arr in lists) {
			var n = arrayLen(arr);
			if (n <= 0 || n > 64)
				continue;
			for (i in 0...n) {
				var item = arrayAt(arr, i);
				if (item == null)
					continue;
				var parsed = parseSkillish(item);
				var skill = parsed.skill != null ? parsed.skill : item;
				rememberSkill(skill, parsed.id);
				pinBarEntry([parsed.id], skill, null);
			}
		}
		if (byInputMem == null)
			byInputMem = resolveMem("ent.Hero", "getSkillByInput");
		barInputSkills = [];
		for (inp in classBarInputNames())
			stashEquippedInput(skillByInput(heroDyn, inp));
		var extra = [
			"ArsenalSkill1", "ArsenalSkill2", "ArsenalSkill3", "ArsenalSkill4",
			"WeaponSkill1", "WeaponSkill2", "OffhandSkill", "OffhandSkill1",
			"SignatureSkill", "Signature"
		];
		for (inp in extra)
			stashEquippedInput(skillByInput(heroDyn, inp));
		stashEquippedInput(field(heroDyn, "dashSkill"));
		stashEquippedInput(field(heroDyn, "secondarySkill"));
		stashEquippedInput(field(heroDyn, "attackComboSkill"));
	}

	static function pinBarEntry(ids:Array<String>, skill:Dynamic, btn:Dynamic):Void {
		if ((ids == null || ids.length == 0) && skill == null)
			return;
		var prayer = skillIsPrayer(skill);
		if (ids != null) {
			for (id in ids)
				pinOneBarId(id, skill, btn, prayer);
		}
		if (skill != null) {
			try {
				for (a in skillIdAliases(skill))
					pinOneBarId(a, skill, btn, prayer);
			} catch (_:Dynamic) {}
		}
	}

	static function pinOneBarId(id:String, skill:Dynamic, btn:Dynamic, prayer:Bool):Void {
		var k = sanitizeSkillId(id);
		if (k.length == 0)
			return;
		if (solarflare.PrayerCache.isPrayerId(k) != prayer)
			return;
		var sig = isKnownClassSignature(k) || classSignatureScriptId(k).length > 0;
		if (prayer && sig)
			return;
		if (skill != null)
			barSkillById.set(k, skill);
		if (btn != null && buttonShowsId(btn, k))
			barBtnById.set(k, btn);
		var script = classSignatureScriptId(k);
		if (script.length > 0 && !prayer) {
			if (skill != null)
				barSkillById.set(script, skill);
			if (btn != null && buttonShowsId(btn, script))
				barBtnById.set(script, btn);
		}
	}

	static function stashEquippedInput(skill:Dynamic):Void {
		if (skill == null)
			return;
		rememberSkill(skill);
		try {
			for (have in barInputSkills) {
				if ((cast have : Dynamic) == (cast skill : Dynamic))
					return;
			}
		} catch (_:Dynamic) {}
		barInputSkills.push(skill);
	}

	static function resetRemembered():Void {
		liveGen++;
		rememberedSkill.clear();
		rememberedGen.clear();
	}

	static function rememberSkill(skill:Dynamic, ?id:String):Void {
		if (skill == null)
			return;
		var memo = id != null && id.length > 0;
		// Same skill, same id, liveById untouched since: the previous pass already wrote every alias.
		if (memo && rememberedSkill.get(id) == skill && rememberedGen.get(id) == liveGen)
			return;
		var prayer = skillIsPrayer(skill);
		rememberDeferred = false;
		if (memo) {
			try {
				var typed:st.skill.Skill = skill;
				if (typed != null && !skillMatches(typed, id))
					return;
			} catch (_:Dynamic) {}
			bindLiveId(id, skill, prayer);
		}
		try {
			for (a in skillIdAliases(skill))
				bindLiveId(a, skill, prayer);
		} catch (_:Dynamic) {}
		if (memo && !rememberDeferred) {
			rememberedSkill.set(id, skill);
			rememberedGen.set(id, liveGen);
		}
	}

	static function bindLiveId(id:String, skill:Dynamic, prayer:Bool):Void {
		var k = sanitizeSkillId(id);
		if (k.length == 0 || skill == null)
			return;
		if (prayer || solarflare.PrayerCache.isPrayerId(k)) {
			if (isKnownClassSignature(k) || classSignatureScriptId(k).length > 0)
				return;
			putLiveId(k, skill);
			return;
		}
		putLiveId(k, skill);
		var script = classSignatureScriptId(k);
		if (script.length > 0)
			putLiveId(script, skill);
	}

	static function skillIsPrayer(skill:Dynamic):Bool {
		if (skill == null)
			return false;
		try {
			if (solarflare.PrayerCache.isPrayerId(getSkillId(skill)))
				return true;
		} catch (_:Dynamic) {}
		try {
			for (a in skillIdAliases(skill)) {
				if (solarflare.PrayerCache.isPrayerId(a))
					return true;
			}
		} catch (_:Dynamic) {}
		return false;
	}

	/** Keep an in-CD equipped Skill; never replace it with a ready book stub. */
	static function putLiveId(k:String, skill:Dynamic):Void {
		if (liveById.exists(k)) {
			var have = liveById.get(k);
			if (have == skill)
				return;
			if (skillCdActive(have) && !skillCdActive(skill)) {
				rememberDeferred = true;
				return;
			}
		}
		liveById.set(k, skill);
		liveGen++;
	}

	static function skillCdActive(skill:Dynamic):Bool {
		if (skill == null)
			return false;
		try {
			var typed:st.skill.Skill = skill;
			if (typed == null)
				return false;
			if (typed.isInCooldown())
				return true;
			return typed.getCooldownLeft() > 0.05;
		} catch (_:Dynamic) {}
		return false;
	}

	static function cachedSkill(id:String):Dynamic {
		if (id == null || id.length == 0)
			return null;
		if (liveById.exists(id))
			return liveById.get(id);
		var script = classSignatureScriptId(id);
		if (script.length > 0 && liveById.exists(script))
			return liveById.get(script);
		return null;
	}

	/** Live Skill pointer from identity map (Geaux sample / noteUse). Null if never remembered. */
	public static function liveSkill(id:String):Dynamic {
		if (id == null || id.length == 0)
			return null;
		var k = sanitizeSkillId(id);
		if (k.length == 0)
			return null;
		return cachedSkill(k);
	}

	/** Most recently polled snap for a skill id, from whichever list polled it; O(1). */
	public static function liveSnap(id:String):GeauxSlotSnap {
		if (id == null || id.length == 0)
			return null;
		var rec = liveRecords.get(id);
		var at=liveAt.get(id);
		return rec != null && rec.present && rec.id == id && at!=null && nowStamp()-at<=0.35 ? rec : null;
	}

	public static function weaponSnaps():Array<GeauxSlotSnap> {
		return weapons;
	}

	/** True when Geaux's book (every skill its builder offers this hero) lists the id. */
	public static function inBook(id:String):Bool {
		return id != null && id.length > 0 && bookIds.indexOf(id) >= 0;
	}

	/** Skills currently on the vanilla action bar (class + weapon + signature strips). */
	public static function barSnaps():Array<GeauxSlotSnap> {
		return weapons;
	}
	public static function observeNativeSkill(skill:Dynamic,id:String):Void {
		if (solarflare.barter.BarTerNativeAccess.owned(skill,solarflare.HealthCache.localHero)) rememberSkill(skill,id);
	}

	/** True while any BarTer-polled skill is on cooldown (drives ObserveDemand.dueBarTer hot). */
	public static function barTerHot():Bool {
		for (s in barTerSkills) {
			if (s != null && (s.cdLeft > 0.05 || s.remaining > 0.02))
				return true;
		}
		return false;
	}

	/**
	 * Light BarTer path: tick assigned skill ids only.
	 * Action-bar HUD walk at most ~1 Hz when needSeed (seed / builder).
	 */
	static function barSeedStale(hero:Dynamic, now:Float):Bool {
		if (hero == null || weapons == null || weapons.length == 0)
			return true;
		if (actionBarLoadoutKey == "" || actionBarCharacterId != solarflare.HealthCache.characterId)
			return true;
		if (solarflare.barter.BarTerCache.weaponLoadoutKey(hero) != actionBarLoadoutKey)
			return true;
		if (slotCountPrint(hero) != actionBarCountPrint)
			return true;
		return now - barTerWalkAt >= BARTER_RECOVERY_S;
	}

	public static function sampleBarTer(heroDyn:Dynamic, needSeed:Bool):Void {
		var now = nowStamp();
		if (needSeed && (barTerSeedAt <= 0 || now >= barTerSeedAt)) {
			barTerSeedAt = now + BARTER_SEED_S;
			// The HUD walk is tens of ms: only repeat it when the bar can have changed.
			if (build != null) {
				// The bar being prepared already answers this.
			} else if (barSeedStale(heroDyn, now)) {
				if (heroDyn != null && heroDyn == layoutHero && actionBarLoadoutKey != ""
						&& actionBarCharacterId == solarflare.HealthCache.characterId && canSpread(now))
					beginBuild(heroDyn, true, 0, null, "", now);
				else {
					buildFailed = false;
					buildWantedAt = 0;
					try sampleActionBar(heroDyn, "barterSeed") catch (_:Dynamic) {}
				}
				// A walk that finds nothing (no weapons / empty loadout key) stays "stale" forever and would repeat at 1 Hz:
				// back off 1,2,4,8 s while it keeps coming back empty, and return to 1 s on the first real result.
				if (weapons == null || weapons.length == 0 || actionBarLoadoutKey == "") {
					if (emptySeedStreak < 3) emptySeedStreak++;
					barTerSeedAt = now + BARTER_SEED_S * (1 << emptySeedStreak);
				} else emptySeedStreak = 0;
			}
		}
		barTerSkills.resize(0);
		if (heroDyn == null) {
			barTerPool.clear();
			return;
		}
		var hero:ent.Hero = null;
		try
			hero = cast heroDyn
		catch (_:Dynamic) {}
		// Availability only changes with the native action bar (new weapons array) or gear/talents.
		if (weapons != availWeapons || weapons.length != availWeaponsLen || staticGen != availStaticGen) {
			availMemo.clear();
			availWeapons = weapons;
			availWeaponsLen = weapons.length;
			availStaticGen = staticGen;
		}
		var demanded=barTerDemandBuf; demanded.resize(0); barTerDemandSet.clear();
        for(id in solarflare.ObserveDemand.barterSkillIds) { demanded.push(id); barTerDemandSet.set(id,true); }
        for(native in solarflare.barter.BarTerNativeKeys.skills) if(native.fresh!=false && native.id.length>0 && !barTerDemandSet.exists(native.id)) {
            demanded.push(native.id); barTerDemandSet.set(native.id,true);
        }
		for (id in demanded) {
			if (id == null || id.length == 0) continue;
			// Large grids may contain the entire catalog. Only observed native actions
			// are available in BarTer, so inactive assignments never pay native CD polls.
			var known = availMemo.get(id);
			var available = false;
			if (known != null)
				available = known;
			else {
				for (native in weapons) if (native.present && (native.id == id || skillMatches(cachedSkill(native.id),id))) {
						available = true; break;
					}
					// The signature (T) skill is not on the HUD-walked bar list; Geaux polls it from its own list.
					if (!available) for (sig in signatures) if (sig.present && (sig.id == id || skillMatches(cachedSkill(sig.id),id))) {
						available = true; break;
					}
					// Anything Geaux's builder can offer this hero is trackable here too (same book, same poll).
					if (!available && bookIds.indexOf(id) >= 0) available = true;
				availMemo.set(id, available);
			}
			for (native in solarflare.barter.BarTerNativeKeys.skills) if (native.id==id && native.fresh!=false) { available=true; break; }
			if (!available) continue;
			var snap = barTerPool.get(id);
			if (snap == null) {
				snap = new GeauxSlotSnap();
				snap.id = id;
				snap.iconId = id;
				snap.label = id;
				snap.present = true;
				barTerPool.set(id, snap);
			}
			tickSlot(hero, heroDyn, snap);
			barTerSkills.push(snap);
		}
		prunePool(barTerPool, barTerSkills);
		refreshFromLive(weapons);
	}

	/** BarTer cell snaps by id; barTerSkills is rebuilt in place from it each poll. */
	static var barTerPool:Map<String, GeauxSlotSnap> = new Map();
    static var barTerDemandBuf:Array<String>=[];
    static var barTerDemandSet:Map<String,Bool>=new Map();
	/** id -> on the native action bar; valid for availWeapons / availWeaponsLen / availStaticGen. */
	static var availMemo:Map<String, Bool> = new Map();
	static var availWeapons:Array<GeauxSlotSnap> = null;
	static var availWeaponsLen:Int = -1;
	static var availStaticGen:Int = -1;

	/*
	 * One live record per skill id: the snap whose native poll is current. Geaux slots, aura
	 * subjects and BarTer cells ticking the same id within LIVE_REUSE_S copy from it instead of
	 * polling the engine again; never-ticked lists (weapons) refresh from it once per pass.
	 * (Replaced distributeLiveSkill, which scanned every list after every single poll.)
	 */
	static var liveRecords:Map<String, GeauxSlotSnap> = new Map();
	static var liveAt:Map<String, Float> = new Map();
	/** Just under the 20 Hz sample interval: one native poll per skill per interval. */
	static inline var LIVE_REUSE_S:Float = 0.05;

	static function clearLiveRecords():Void {
		liveRecords.clear();
		liveAt.clear();
	}

	/** O(n) refresh for lists that are never ticked themselves. */
	static function refreshFromLive(list:Array<GeauxSlotSnap>):Void {
		if (list == null)
			return;
		for (s in list) {
			if (s == null || !s.present || s.id == null || s.id.length == 0)
				continue;
			var rec = liveRecords.get(s.id);
			if (rec != null && rec != s && rec.id == s.id)
				copyLiveSkillFields(s, rec);
		}
	}

	static function copyLiveSkillFields(dest:GeauxSlotSnap, src:GeauxSlotSnap):Void {
		if (dest == null || src == null || dest == src)
			return;
		dest.ready = src.ready;
		dest.cooldownValid = src.cooldownValid;
		dest.readyFlashUntil = src.readyFlashUntil;
		dest.readyAt=src.readyAt; dest.procValid=src.procValid; dest.procSource=src.procSource; dest.observedAt=src.observedAt;
		dest.affordable = src.affordable;
		dest.procReady = src.procReady;
		dest.procStart = src.procStart;
		dest.cdLeft = src.cdLeft;
		dest.cdMax = src.cdMax;
		dest.nativeCdTotal = src.nativeCdTotal;
		dest.nativeCdTotalValid = src.nativeCdTotalValid;
		dest.observedRank = src.observedRank;
		dest.remaining = src.remaining;
		dest.charges = src.charges;
		dest.chargesMax = src.chargesMax;
		dest.stacks = src.stacks;
	}

	/**
	 * Resolve every skill live on the vanilla action bar (3 strips):
	 *   left  = main-hand + off-hand + arsenal weapon skills
	 *   mid   = signature
	 *   right = class skills
	 * HUD widgets first (WeaponSkillSlotButton / SkillSlotButton), then inputs / live arrays.
	 */
	public static function sampleActionBar(hero:Dynamic, reason:String = "manual"):Void {
		actionBarLoadoutKey = "";
		nativeActionPairs.resize(0);
		weapons = [];
		if (hero == null)
			return;
		if (byInputMem == null)
			byInputMem = resolveMem("ent.Hero", "getSkillByInput");
		if (passiveMem == null)
			passiveMem = resolveMem("st.skill.BaseSkill", "isWeaponPassive");
		if (isPassiveMem == null)
			isPassiveMem = resolveMem("st.skill.BaseSkill", "isPassive");
		if (isActiveMem == null)
			isActiveMem = resolveMem("st.skill.BaseSkill", "isActiveSkill");
		if (wepSkillMem == null)
			wepSkillMem = resolveMem("st.skill.BaseSkill", "isWeaponSkill");
		if (fromArsMem == null)
			fromArsMem = resolveMem("st.skill.BaseSkill", "isFromArsenal");
		if (fromWepMem == null)
			fromWepMem = resolveMem("st.skill.BaseSkill", "isFromWeapon");
		if (isClassSkillMem == null)
			isClassSkillMem = resolveMem("st.skill.BaseSkill", "isClassSkill");
		if (isSignatureMem == null)
			isSignatureMem = resolveMem("st.skill.BaseSkill", "isSignature");
		if (arsSkillsMem == null)
			arsSkillsMem = resolveMem("st.player.HeroSpecialization", "getArsenalSkills");
		if (wep1Mem == null)
			wep1Mem = resolveMem("ent.Hero", "get_weapon1");
		if (wep2Mem == null)
			wep2Mem = resolveMem("ent.Hero", "get_weapon2");
		if (activeWepMem == null)
			activeWepMem = resolveMem("ent.Hero", "get_activeWeapon");
		if (offWepMem == null)
			offWepMem = resolveMem("ent.Hero", "get_activeOffhand");
		if (secondaryWepMem == null)
			secondaryWepMem = resolveMem("ent.Hero", "get_secondaryWeapon");
		if (offSkillMem == null)
			offSkillMem = resolveMem("ent.Hero", "getOffhandWeaponSkill");
		if (skillMainWepMem == null)
			skillMainWepMem = resolveMem("ent.Hero", "getSkillMainWeapon");
		if (arsSlotsMem == null)
			arsSlotsMem = resolveMem("ent.Hero", "getNbArsenalSkillSlots");

		trustHudSkills = true;
		hudWalkNodes = hudCandidates = hudGeneric = 0;
		hudWalkVisited.clear();
		var hudWalkStart = nowStamp();
		hudHero = hero;
		var retried = false;
		try {
			refreshBarRoots();
			if (cachedBarRoots != null) {
				for (root in cachedBarRoots) walkActionBarAll(root, 0, false);
				// A game update can expose incomplete class metadata. Retry discovery
				// with all original probes before using the independent engine sources.
				if (weapons.length == 0 && hudWalkNodes > hudGeneric) {
					retried = true;
					hudWalkVisited.clear();
					hudWalkNodes = hudCandidates = hudGeneric = 0;
					for (root in cachedBarRoots) walkActionBarAll(root, 0, true);
				}
			}
		} catch (_:Dynamic) {}
		hudWalkVisited.clear();
		solarflare.runtime.RuntimeMetrics.noteHudWalk(reason, hudWalkNodes, hudCandidates, hudGeneric,
			(nowStamp() - hudWalkStart) * 1000, weapons.length, retried);
		hudHero = null;

		fillBarFromInputs(hero);

		// Fallbacks when HUD / input names miss sheathed arsenal or class slots.
		fillBarFromWeaponSkills(hero);
		fillBarFromSkillSlots(hero);
		fillBarFromEquipment(hero);
		fillBarFromArsenalApi(hero);
		fillBarFromOffhand(hero);

		trustHudSkills = false;
		finishActionBar(hero);
	}

	static function fillBarFromInputs(hero:Dynamic):Void {
		// Installed HLB v6, Hero.getSkillByInput (findex 7814): these are its
		// complete accepted actions. Class/arsenal identities come from HUD nodes.
		var inputs = ["Attack", "Secondary", "WeaponSkill1", "WeaponSkill2", "WeaponSkill3", "WeaponSkill4"];
		for (inp in inputs) {
			var sk:Dynamic = skillByInput(hero, inp);
			if (sk != null) pushBarSkill(hero, sk, getSkillId(sk), inp);
		}
	}

	static function fillBarFromOffhand(hero:Dynamic):Void {
		pushBarSkill(hero, field(hero, "secondarySkill"), getSkillId(field(hero, "secondarySkill")));
		pushBarSkill(hero, callResolved(offSkillMem, [hero]), "");
	}

	static function finishActionBar(hero:Dynamic):Void {
		actionBarLoadoutKey = solarflare.barter.BarTerCache.weaponLoadoutKey(hero);
		actionBarCountPrint = slotCountPrint(hero);
		actionBarCharacterId = solarflare.HealthCache.characterId;
		actionBarGeneration++;
		barTerWalkAt = nowStamp();
	}

	static function sampleClassSkills(hero:Dynamic):Void {
		classSkills = [];
		if (hero == null)
			return;
		if (isClassSkillMem == null)
			isClassSkillMem = resolveMem("st.skill.BaseSkill", "isClassSkill");
		if (isSignatureMem == null)
			isSignatureMem = resolveMem("st.skill.BaseSkill", "isSignature");
		if (wepSkillMem == null)
			wepSkillMem = resolveMem("st.skill.BaseSkill", "isWeaponSkill");
		if (byInputMem == null)
			byInputMem = resolveMem("ent.Hero", "getSkillByInput");
		var prevTrust = trustHudSkills;
		trustHudSkills = true;
		var inputs = classBarInputNames();
		for (inp in inputs) {
			var sk = skillByInput(hero, inp);
			if (sk != null && looksLikeClass(sk, getSkillId(sk)))
				pushSkillSnap(hero, classSkills, sk, getSkillId(sk), "CLS");
		}
		if (weapons != null) {
			for (s in weapons) {
				if (s == null || !s.present || s.id.length == 0)
					continue;
				var sk = cachedSkill(s.id);
				if (looksLikeClass(sk, s.id))
					pushSkillSnap(hero, classSkills, sk, s.id, "CLS");
			}
		}
		var lists = [field(hero, "skillSlots"), field(hero, "attackSkills")];
		try {
			var spec = field(hero, "specialization");
			lists.push(field(spec, "skillSlots"));
		} catch (_:Dynamic) {}
		for (arr in lists) {
			var n = arrayLen(arr);
			for (i in 0...n) {
				var parsed = parseSkillish(arrayAt(arr, i));
				if (parsed.id.length == 0)
					continue;
				if (callSkillBoolOpt(isClassSkillMem, parsed.skill) != true)
					continue;
				pushSkillSnap(hero, classSkills, parsed.skill, parsed.id, "CLS");
			}
		}
		trustHudSkills = prevTrust;
	}

	static function classBarInputNames():Array<String> {
		return [
			"Skill1", "Skill2", "Skill3", "Skill4", "Skill5", "Skill6", "Skill7", "Skill8",
			"ClassSkill1", "ClassSkill2", "ClassSkill3", "ClassSkill4",
			"ClassSkill5", "ClassSkill6", "ClassSkill7", "ClassSkill8"
		];
	}

	static function looksLikeClass(skill:Dynamic, id:String):Bool {
		if (isSignatureId(id, skill) || solarflare.PrayerCache.isPrayerId(id))
			return false;
		if (skillFromArsenal(skill))
			return false;
		if (isDashSkill(skill, id))
			return true;
		if (wepSkillMem == null)
			wepSkillMem = resolveMem("st.skill.BaseSkill", "isWeaponSkill");
		if (callSkillBoolOpt(wepSkillMem, skill) == true)
			return false;
		if (isClassSkillMem == null)
			isClassSkillMem = resolveMem("st.skill.BaseSkill", "isClassSkill");
		if (callSkillBoolOpt(isClassSkillMem, skill) == true)
			return true;
		try {
			var s:st.skill.BaseSkill = skill;
			if (s != null && s.isClassSkill())
				return true;
		} catch (_:Dynamic) {}
		return skill != null && callSkillBoolOpt(wepSkillMem, skill) != true;
	}

	/** Live weaponSkills array — includes sheathed arsenal entries marked isFromArsenal. */
	static function fillBarFromWeaponSkills(hero:Dynamic):Void {
		if (hero == null)
			return;
		var arr = field(hero, "weaponSkills");
		var n = arrayLen(arr);
		for (i in 0...n) {
			var skill = arrayAt(arr, i);
			if (skill == null)
				continue;
			var id = preferScriptId("", skill);
			if (id.length == 0)
				continue;
			if (callSkillBoolOpt(wepSkillMem, skill) == true
				|| skillFromArsenal(skill)
				|| field(skill, "originItem") != null
				|| callSkillBoolOpt(fromWepMem, skill) == true)
				pushBarSkill(hero, skill, id);
		}
	}

	/** Class / signature strip often mirrors hero.skillSlots (+ spec.skillSlots). */
	static function fillBarFromSkillSlots(hero:Dynamic):Void {
		if (hero == null)
			return;
		var lists = [field(hero, "skillSlots"), field(hero, "attackSkills"), field(hero, "skills")];
		try {
			var spec = field(hero, "specialization");
			lists.push(field(spec, "skillSlots"));
			lists.push(field(spec, "skills"));
		} catch (_:Dynamic) {}
		for (arr in lists) {
			var n = arrayLen(arr);
			for (i in 0...n) {
				var parsed = parseSkillish(arrayAt(arr, i));
				if (parsed.id.length == 0)
					continue;
				pushBarSkill(hero, parsed.skill, parsed.id);
			}
		}
	}

	/** MH / OH / active weapon skill lists from equipped items (not arsenal — that uses getArsenalSkills). */
	static function fillBarFromEquipment(hero:Dynamic):Void {
		if (hero == null)
			return;
		var weps = [
			resolveHeroWeapon(hero, wep1Mem, "get_weapon1", "weapon1"),
			resolveHeroWeapon(hero, wep2Mem, "get_weapon2", "weapon2"),
			resolveHeroWeapon(hero, activeWepMem, "get_activeWeapon", "activeWeapon"),
			resolveHeroWeapon(hero, offWepMem, "get_activeOffhand", "activeOffhand")
		];
		for (wep in weps)
			fillFromWeaponInf(hero, wep);
	}

	static function fillFromWeaponInf(hero:Dynamic, wep:Dynamic):Void {
		if (wep == null)
			return;
		var skills = field(field(wep, "inf"), "skills");
		var n = arrayLen(skills);
		for (i in 0...n) {
			var parsed = parseSkillish(arrayAt(skills, i));
			var id = sanitizeSkillId(parsed.id);
			if (id.length == 0)
				id = sanitizeSkillId(dynString(field(arrayAt(skills, i), "id")));
			if (id.length == 0)
				continue;
			// Weapon inf lists passives + unused arsenal options — keep actives / arsenal only.
			if (skipWeaponId(id))
				continue;
			if (parsed.skill != null) {
				if (callSkillBoolOpt(isPassiveMem, parsed.skill) == true)
					continue;
				if (callSkillBoolOpt(passiveMem, parsed.skill) == true)
					continue;
			}
			pushBarSkill(hero, parsed.skill, id);
		}
	}

	/**
	 * Selected arsenal skills for the secondary (arsenal) weapon via HeroSpecialization.getArsenalSkills.
	 * Tries multiple type keys — inventory ids vs weapon-family types differ.
	 */
	static function fillBarFromArsenalApi(hero:Dynamic):Void {
		if (hero == null)
			return;
		var secondary = resolveHeroWeapon(hero, secondaryWepMem, "get_secondaryWeapon", "secondaryWeapon");
		var weps = [
			secondary,
			resolveHeroWeapon(hero, wep1Mem, "get_weapon1", "weapon1"),
			resolveHeroWeapon(hero, wep2Mem, "get_weapon2", "weapon2"),
			resolveHeroWeapon(hero, activeWepMem, "get_activeWeapon", "activeWeapon")
		];
		for (wep in weps)
			fillSpecArsenalForWeapon(hero, wep);

		// Skills whose main weapon is the arsenal weapon (covers live instances not in getArsenalSkills).
		if (secondary != null) {
			var arr = field(hero, "weaponSkills");
			var n = arrayLen(arr);
			for (i in 0...n) {
				var skill = arrayAt(arr, i);
				if (skill == null)
					continue;
				if (skillFromArsenal(skill) || skillBelongsToWeapon(hero, skill, secondary))
					pushBarSkill(hero, skill, getSkillId(skill));
			}
		}
	}

	static function fillSpecArsenalForWeapon(hero:Dynamic, wep:Dynamic):Void {
		if (wep == null || hero == null)
			return;
		var spec = field(hero, "specialization");
		if (spec == null)
			return;
		for (tid in weaponTypeKeys(wep)) {
			var arsArr = callResolved(arsSkillsMem, [spec, tid]);
			var arsN = arrayLen(arsArr);
			for (i in 0...arsN) {
				var parsed = parseSkillish(arrayAt(arsArr, i));
				if (parsed.id.length == 0)
					continue;
				pushBarSkill(hero, parsed.skill, parsed.id);
			}
		}
		try {
			var h:ent.Hero = cast hero;
			var sp = h.specialization;
			if (sp != null) {
				for (tid in weaponTypeKeys(wep)) {
					var arr2 = sp.getArsenalSkills(tid);
					var n2 = arrayLen(arr2);
					for (i in 0...n2) {
						var parsed2 = parseSkillish(arrayAt(arr2, i));
						if (parsed2.id.length == 0)
							continue;
						pushBarSkill(hero, parsed2.skill, parsed2.id);
					}
				}
			}
		} catch (_:Dynamic) {}
	}

	static function skillBelongsToWeapon(hero:Dynamic, skill:Dynamic, wep:Dynamic):Bool {
		if (skill == null || wep == null)
			return false;
		try {
			var origin = field(skill, "originItem");
			if (origin != null && sameWeapon(origin, wep))
				return true;
		} catch (_:Dynamic) {}
		var main = callResolved(skillMainWepMem, [hero, skill]);
		if (main == null) {
			try {
				var h:ent.Hero = cast hero;
				main = h.getSkillMainWeapon(skill);
			} catch (_:Dynamic) {}
		}
		return sameWeapon(main, wep);
	}

	static function resolveHeroWeapon(hero:Dynamic, mem:ResolvedMember, typedName:String, fieldName:String):Dynamic {
		try {
			var h:ent.Hero = cast hero;
			if (typedName == "get_weapon1")
				return h.get_weapon1();
			if (typedName == "get_weapon2")
				return h.get_weapon2();
			if (typedName == "get_activeWeapon")
				return h.get_activeWeapon();
			if (typedName == "get_secondaryWeapon")
				return h.get_secondaryWeapon();
			if (typedName == "get_activeOffhand")
				return h.get_activeOffhand();
		} catch (_:Dynamic) {}
		var w = callResolved(mem, [hero]);
		if (w != null)
			return w;
		return field(hero, fieldName);
	}

	static function sameWeapon(a:Dynamic, b:Dynamic):Bool {
		if (a == null || b == null)
			return false;
		try
			return (cast a : Dynamic) == (cast b : Dynamic)
		catch (_:Dynamic) {}
		return false;
	}

	static function weaponTypeKeys(wep:Dynamic):Array<String> {
		var out:Array<String> = [];
		addTypeKey(out, dynString(field(field(wep, "inf"), "type")));
		addTypeKey(out, dynString(field(wep, "kind")));
		addTypeKey(out, dynString(field(wep, "baseId")));
		var inf = field(wep, "inf");
		addTypeKey(out, dynString(field(inf, "type")));
		addTypeKey(out, dynString(field(inf, "baseId")));
		var id = dynString(field(inf, "id"));
		addTypeKey(out, id);
		if (id.length > 0) {
			var us = id.indexOf("_");
			if (us > 0)
				addTypeKey(out, id.substr(0, us));
		}
		return out;
	}

	static function addTypeKey(out:Array<String>, key:String):Void {
		if (key == null || key.length == 0)
			return;
		for (e in out) {
			if (e == key)
				return;
		}
		out.push(key);
	}

	static function pushBarSkill(hero:Dynamic, skill:Dynamic, id:String, action:String = ""):Void {
		var iconHint = preferScriptId(id, skill);
		id = sanitizeSkillId(iconHint.length > 0 ? iconHint : (id.length > 0 ? id : getSkillId(skill)));
		if (id.length == 0)
			return;
		if (skipWeaponId(id))
			return;
		if (skill != null) {
			if (callSkillBoolOpt(isPassiveMem, skill) == true)
				return;
			if (callSkillBoolOpt(passiveMem, skill) == true)
				return;
		}
		pushSkillSnap(hero, weapons, skill, id, "BAR");
		if (action.length > 0) for (s in weapons) if (s.id == id) s.nativeActionId = action;
		if (action.length > 0) {
			for (pair in nativeActionPairs) if (pair.action == action) { pair.id=id; return; }
			nativeActionPairs.push({id:id,action:action});
		}
	}

	static function resolveHud():Dynamic {
		var hud:Dynamic = null;
		try
			hud = ui.GameUI.getHud()
		catch (_:Dynamic) {}
		if (hud == null) {
			try {
				var gui = ui.GameUI.get();
				if (gui != null)
					hud = gui.get_hud();
			} catch (_:Dynamic) {}
		}
		if (hud == null) {
			try {
				var app = GameApp.get();
				if (app != null && app.gui != null)
					hud = app.gui.get_hud();
			} catch (_:Dynamic) {}
		}
		return hud;
	}

	/** Recheck roots on layout/seed discovery only. A temporarily hidden strip may have no roots. */
	static function refreshBarRoots():Void {
		var roots:Array<Dynamic> = [];
		try {
			var hud = resolveHud();
			if (hud == null)
				return;
			var bottom = plainField(hud, "bottomBar");
			pushBarRoot(roots, plainField(bottom, "skillBar"));
			pushBarRoot(roots, plainField(bottom, "heroBar"));
			pushBarRoot(roots, plainField(bottom, "heroBarPad"));
			pushBarRoot(roots, bottom);
			pushBarRoot(roots, plainField(hud, "widgets"));
			pushBarRoot(roots, plainField(hud, "skillBar"));
		} catch (_:Dynamic) {}
		if (roots.length > 0)
			cachedBarRoots = roots;
	}

	static function pushBarRoot(roots:Array<Dynamic>, node:Dynamic):Void {
		if (node == null)
			return;
		for (have in roots) {
			if (have == node)
				return;
		}
		roots.push(node);
	}

	static function walkActionBarAll(node:Dynamic, depth:Int, exhaustive:Bool):Void {
		if (node == null || depth > 18 || hudWalkNodes > 1800)
			return;
		// Roots, named fields and children overlap. Never ingest an object twice.
		if (hudWalkVisited.exists(node)) return;
		hudWalkVisited.set(node, true);
		hudWalkNodes++;
		var plan = exhaustive ? BarHudPlan.fallback : BarHudPlan.of(node);
		if (plan.generic) hudGeneric++;
		if (plan.candidate) {
			hudCandidates++;
			ingestAnyBarSlot(node);
		}
		for (name in plan.follow)
			walkActionBarAll(plainField(node, name), depth + 1, exhaustive);
		for (name in plan.collections) {
			var arr = plainField(node, name);
			var n = arrayLen(arr);
			if (n <= 0 || n > 64)
				continue;
			for (i in 0...n)
				walkActionBarAll(arrayAt(arr, i), depth + 1, exhaustive);
		}
		if (!plan.inspectChildren) return;
		var kids = objectChildren(node);
		var kn = arrayLen(kids);
		for (i in 0...kn)
			walkActionBarAll(arrayAt(kids, i), depth + 1, exhaustive);
	}

	static function ingestAnyBarSlot(node:Dynamic):Void {
		if (node == null || hudHero == null)
			return;
		captureNativeSlot(node);

		// Typed wrappers first — arsenal / weapon strip skills live on WeaponSkillSlotButton,
		// class strip on SkillSlotButton; the live Skill is often only on getOverrideSkill().
			try {
			var wslot:ui.hud.WeaponSkillSlotButton = node;
			if (wslot != null) {
				var wSkill:Dynamic = callOverrideSkill(node);
				if (wSkill == null && wslot.button != null) {
					try
						wSkill = wslot.button.skill
					catch (_:Dynamic) {}
					if (wSkill == null)
						wSkill = callOverrideSkill(wslot.button);
				}
				var wId = "";
				if (wslot.button != null)
					wId = skillIdFromButton(wslot.button);
				if (wId.length == 0 || !isScriptStyleId(wId))
					wId = preferScriptId(wId, wSkill);
				var wInput = nativeInputOf(node,wslot.button);
				if ((wSkill == null || wId.length == 0) && wInput.length > 0)
					wSkill = skillByInput(hudHero, wInput);
				if (wId.length == 0 || !isScriptStyleId(wId))
					wId = preferScriptId(wId, wSkill);
				if (wId.length > 0 || wSkill != null) {
					pushBarSkill(hudHero, wSkill, wId, wInput);
					return;
				}
			}
		} catch (_:Dynamic) {}

		try {
			var slot:ui.hud.SkillSlotButton = node;
			if (slot != null) {
				var sSkill:Dynamic = null;
				try
					sSkill = (slot.skill == null ? null : slot.skill.getEffectiveSkill())
				catch (_:Dynamic) {}
				if (sSkill == null)
					sSkill = callOverrideSkill(node);
				if (sSkill == null && slot.button != null) {
					try
						sSkill = slot.button.skill
					catch (_:Dynamic) {}
					if (sSkill == null)
						sSkill = callOverrideSkill(slot.button);
				}
				var sId = "";
				if (slot.button != null)
					sId = skillIdFromButton(slot.button);
				if (sId.length == 0 || !isScriptStyleId(sId))
					sId = preferScriptId(sId, sSkill);
				var sInput = nativeInputOf(node,slot.button);
				if ((sSkill == null || sId.length == 0) && sInput.length > 0)
					sSkill = skillByInput(hudHero, sInput);
				if (sId.length == 0 || !isScriptStyleId(sId))
					sId = preferScriptId(sId, sSkill);
				if (sId.length > 0 || sSkill != null) {
					pushBarSkill(hudHero, sSkill, sId, sInput);
					return;
				}
			}
		} catch (_:Dynamic) {}

		var btn = plainField(node, "button");
		var hasSlot = plainField(node, "index") != null || plainField(node, "input") != null
			|| plainField(node, "weapon") != null || btn != null;
		var isSkillBtn = plainField(node, "cdTimer") != null || plainField(node, "skill") != null
			|| plainField(node, "inf") != null;
		if (!hasSlot && !isSkillBtn)
			return;

		var target = btn != null ? btn : node;
		var skill:Dynamic = null;
		var id = "";

		try {
			var typed:ui.hud.SkillButton = target;
			if (typed != null) {
				try {
					if (typed.inf != null) {
						if (typed.inf.id != null)
							id = sanitizeSkillId(typed.inf.id);
						if (!isScriptStyleId(id)) {
							var script = sanitizeSkillId(dynString(field(typed.inf, "script")));
							if (isScriptStyleId(script))
								id = script;
						}
					}
				} catch (_:Dynamic) {}
				try
					skill = typed.skill
				catch (_:Dynamic) {}
				try {
					var over = (typed.skill == null ? null : typed.skill.getEffectiveSkill());
					if (over != null)
						skill = over;
				} catch (_:Dynamic) {}
			}
		} catch (_:Dynamic) {}

		if (skill == null)
			skill = plainField(target, "skill");
		if (skill == null)
			skill = callOverrideSkill(target);
		if (skill == null)
			skill = callOverrideSkill(node);

		var input = nativeInputOf(node,target);
		if ((skill == null || getSkillId(skill).length == 0) && input.length > 0)
			skill = skillByInput(hudHero, input);

		if (id.length == 0)
			id = sanitizeSkillId(skillIdFromButton(target));
		if (id.length == 0 || !isScriptStyleId(id))
			id = preferScriptId(id, skill);
		if (id.length == 0 && skill == null)
			return;
		pushBarSkill(hudHero, skill, id, input);
	}
	/** Actual HUD input identity, including the retained InputKey wrapper. */
	static function nativeInputOf(node:Dynamic,button:Dynamic):String {
		var input=solarflare.EngineText.cleanId(plainField(node,"input"));
		if (input.length == 0) input=solarflare.EngineText.cleanId(plainField(button,"input"));
		if (input.length == 0) input=solarflare.EngineText.cleanId(plainField(plainField(node,"inputKey"),"input"));
		if (input.length == 0) input=solarflare.EngineText.cleanId(plainField(plainField(button,"inputKey"),"input"));
		return input;
	}


	public static function skillFromArsenal(skill:Dynamic):Bool {
		if (skill == null)
			return false;
		if (fromArsMem == null)
			fromArsMem = resolveMem("st.skill.BaseSkill", "isFromArsenal");
		if (callSkillBoolOpt(fromArsMem, skill) == true)
			return true;
		try {
			var s:st.skill.BaseSkill = skill;
			return s.isFromArsenal();
		} catch (_:Dynamic) {}
		return false;
	}

	public static function isArsenalSkill(skill:Dynamic, id:String = ""):Bool {
		return skillFromArsenal(skill);
	}

	public static function sampleSignatures(hero:Dynamic):Void {
		signatures = [];
		if (hero == null)
			return;
		if (isSignatureMem == null)
			isSignatureMem = resolveMem("st.skill.BaseSkill", "isSignature");
		if (byInputMem == null)
			byInputMem = resolveMem("ent.Hero", "getSkillByInput");
		var native=nativeSlotSkill("SignatureSkill",hero);
		if (native.readable && native.base!=null)
			pushSkillSnap(hero,signatures,native.base,getSkillId(native.base),"SIG");

		// Signature inputs are not accepted by the installed Hero.getSkillByInput (see skillByInput); the
		// guarded lookup keeps this working on a build that accepts them without a throw per call.
		var typed = skillByInput(hero, "SignatureSkill");
		if (typed == null)
			typed = skillByInput(hero, "Signature");
		typed = stableSignatureInput(hero, typed);
		if (typed != null)
			pushSkillSnap(hero, signatures, typed, getSkillId(typed), "SIG");

		for (input in [
			"SignatureSkill", "Signature", "SigSkill", "ClassSignature",
			"Ultimate", "UltimateSkill", "HeroSignature"
		]) {
			var skill = stableSignatureInput(hero, skillByInput(hero, input));
			if (skill != null)
				pushSkillSnap(hero, signatures, skill, getSkillId(skill), "SIG");
		}

		var lists = [
			field(hero, "skillSlots"),
			field(hero, "attackSkills"),
			field(hero, "weaponSkills"),
			field(hero, "skills")
		];
		try {
			var spec = field(hero, "specialization");
			lists.push(field(spec, "skillSlots"));
			lists.push(field(spec, "skills"));
		} catch (_:Dynamic) {}
		// Available / base details often hold class signatures that aren't on the weapon bar.
		var level = heroLevel(hero);
		if (availMem == null)
			availMem = resolveMem("ent.Hero", "getAvailableSkillsForLevel");
		lists.push(callResolved(availMem, [hero, level]));
		if (detailsMem == null)
			detailsMem = resolveMem("ent.Hero", "getBaseSkillDetails");
		lists.push(callResolved(detailsMem, [hero]));

		for (arr in lists) {
			var n = arrayLen(arr);
			for (i in 0...n) {
				var item = arrayAt(arr, i);
				if (item == null)
					continue;
				var parsed = parseSkillish(item);
				if (!isSignatureId(parsed.id, parsed.skill))
					continue;
				pushSkillSnap(hero, signatures, parsed.skill, parsed.id, "SIG");
			}
		}

		ensureSignatureHashes();
		// A list of possible class signatures is catalog knowledge, never evidence of ownership.
		if (solarflare.PrayerCache.active)
			forceSignature(hero, solarflare.PrayerCache.judgmentId());
	}

	static function ensureSignatureHashes():Void {
		if (signatureHashesReady)
			return;
		signatureHashesReady = true;
		try {
			var h = script.skills.Warrior_Rage_Strike.HASH;
			if (h != null && h.length > 0)
				warriorSigHash = h;
		} catch (_:Dynamic) {}
		try {
			var h = script.skills.Mage_RayOfSpark.HASH;
			if (h != null && h.length > 0)
				mageSigHash = h;
		} catch (_:Dynamic) {}
		try {
			var h = script.skills.Priest_Sig_DivineIntervention.HASH;
			if (h != null && h.length > 0)
				priestSigHash = h;
		} catch (_:Dynamic) {}
		try {
			var h = script.skills.Rogue_Sig_Finisher.HASH;
			if (h != null && h.length > 0)
				rogueSigHash = h;
		} catch (_:Dynamic) {}
	}

	/** True for the four known class signatures (script id or runtime HASH). */
	public static function isKnownClassSignature(id:String):Bool {
		if (id == null || id.length == 0)
			return false;
		ensureSignatureHashes();
		if (id == WARRIOR_SIG_SCRIPT || id == MAGE_SIG_SCRIPT || id == PRIEST_SIG_SCRIPT || id == ROGUE_SIG_SCRIPT)
			return true;
		if (warriorSigHash.length > 0 && id == warriorSigHash)
			return true;
		if (mageSigHash.length > 0 && id == mageSigHash)
			return true;
		if (priestSigHash.length > 0 && id == priestSigHash)
			return true;
		if (rogueSigHash.length > 0 && id == rogueSigHash)
			return true;
		if (solarflare.PrayerCache.isJudgementId(id))
			return true;
		return false;
	}

	/** Prefer stable script-style id for icons / book entries. */
	static function classSignatureScriptId(id:String):String {
		if (id == null || id.length == 0)
			return "";
		ensureSignatureHashes();
		if (id == WARRIOR_SIG_SCRIPT || (warriorSigHash.length > 0 && id == warriorSigHash))
			return WARRIOR_SIG_SCRIPT;
		if (id == MAGE_SIG_SCRIPT || (mageSigHash.length > 0 && id == mageSigHash))
			return MAGE_SIG_SCRIPT;
		if (id == PRIEST_SIG_SCRIPT || (priestSigHash.length > 0 && id == priestSigHash)
			|| solarflare.PrayerCache.isJudgementId(id))
			return PRIEST_SIG_SCRIPT;
		if (id == ROGUE_SIG_SCRIPT || (rogueSigHash.length > 0 && id == rogueSigHash))
			return ROGUE_SIG_SCRIPT;
		return "";
	}

	static function forceSignature(hero:Dynamic, id:String):Void {
		if (id == null || id.length == 0)
			return;
		if (!isSignatureId(id, null) && !isKnownClassSignature(id))
			return;
		var scriptId = classSignatureScriptId(id);
		if (scriptId.length == 0) {
			if (isUsableSkillId(id) && (id.indexOf("_Sig_") >= 0 || id.indexOf("_sig_") >= 0))
				scriptId = id;
			else
				scriptId = id;
		}
		var skill = skillOverride(hero, id);
		if (skill == null && scriptId.length > 0 && id != scriptId)
			skill = skillOverride(hero, scriptId);
		if (skill == null)
			skill = findSkillById(hero, id);
		if (skill == null && scriptId.length > 0)
			skill = findSkillById(hero, scriptId);
		if (!solarflare.barter.BarTerNativeAccess.owned(skill,hero) || !skillMatches(cast skill,id)) return;
		// Prefer script id so GameIcons hits Warrior_Rage_Strike.png / Mage_RayOfSpark.png / etc.
		var storeId = scriptId;
		var resolved = getSkillId(skill);
		if (isUsableSkillId(resolved)) {
			var resolvedScript = classSignatureScriptId(resolved);
			if (resolvedScript.length > 0)
				storeId = resolvedScript;
			else if (resolved.indexOf("_Sig_") >= 0 || resolved.indexOf("_sig_") >= 0)
				storeId = resolved;
		} else if (isUsableSkillId(id)) {
			var idScript = classSignatureScriptId(id);
			if (idScript.length > 0)
				storeId = idScript;
			else if (id.indexOf("_Sig_") >= 0 || id.indexOf("_sig_") >= 0)
				storeId = id;
		}
		pushSkillSnap(hero, signatures, skill, storeId, "SIG");
	}

	public static function isBarSkillId(id:String):Bool return !skipWeaponId(id);

	static function skipWeaponId(id:String):Bool {
		if (id == null || id.length == 0)
			return true;
		if (id.indexOf("_Passive") >= 0)
			return true;
		if (id.indexOf("_Base_Attack") >= 0)
			return true;
		if (id.indexOf("_Status") >= 0)
			return true;
		if (StringTools.endsWith(id, "_Upgrade") || StringTools.endsWith(id, "Upgrade"))
			return true;
		return false;
	}

	static function isUpgradeLabel(label:String):Bool {
		if (label == null || label.length == 0)
			return false;
		var s = label.toLowerCase();
		if (s == "upgrade" || s == "weapon upgraded")
			return true;
		if (s.indexOf("passive") >= 0)
			return true;
		return false;
	}

	static function callSkillBoolOpt(mem:ResolvedMember, skill:Dynamic):Null<Bool> {
		if (mem == null || skill == null)
			return null;
		try
			return solarflare.ResolvedCalls.one(mem, skill)
		catch (_:Dynamic) {}
		return null;
	}

	public static function isSignatureId(id:String, skill:Dynamic = null):Bool {
		if (id != null && id.length > 0) {
			if (isKnownClassSignature(id))
				return true;
			if (id.indexOf("_Sig_") >= 0 || id.indexOf("_sig_") >= 0)
				return true;
		}
		if (skill == null)
			return false;
		if (isSignatureMem == null)
			isSignatureMem = resolveMem("st.skill.BaseSkill", "isSignature");
		return callSkillBoolOpt(isSignatureMem, skill) == true;
	}

	static function skipInactive(skill:Dynamic, id:String, label:String = ""):Bool {
		if (isSignatureId(id, skill))
			return false;
		// Arsenal weapon skills must stay visible even if isActiveSkill flaps.
		if (isArsenalSkill(skill, id))
			return false;
		if (skipWeaponId(id))
			return true;
		var lab = label;
		if ((lab == null || lab.length == 0) && skill != null)
			lab = dynString(field(field(field(skill, "inf"), "texts"), "name"));
		if (isUpgradeLabel(lab))
			return true;
		if (skill == null)
			return false;
		if (isPassiveMem == null)
			isPassiveMem = resolveMem("st.skill.BaseSkill", "isPassive");
		if (isActiveMem == null)
			isActiveMem = resolveMem("st.skill.BaseSkill", "isActiveSkill");
		if (passiveMem == null)
			passiveMem = resolveMem("st.skill.BaseSkill", "isWeaponPassive");
		if (wepSkillMem == null)
			wepSkillMem = resolveMem("st.skill.BaseSkill", "isWeaponSkill");
		if (callSkillBoolOpt(isPassiveMem, skill) == true)
			return true;
		if (callSkillBoolOpt(passiveMem, skill) == true)
			return true;
		// Sheathed secondary/arsenal weapons still show on the action bar but report inactive.
		if (callSkillBoolOpt(isActiveMem, skill) == false) {
			if (trustHudSkills)
				return false;
			if (callSkillBoolOpt(wepSkillMem, skill) == true)
				return false;
			if (skillFromArsenal(skill))
				return false;
			return true;
		}
		return false;
	}

	static function pushSkillSnap(hero:Dynamic, dest:Array<GeauxSlotSnap>, skill:Dynamic, id:String, group:String):Void {
		if ((id == null || id.length == 0) && skill != null)
			id = getSkillId(skill);
		id = sanitizeSkillId(id);
		if (id.length == 0 && skill != null) {
			for (a in skillIdAliases(skill)) {
				id = sanitizeSkillId(a);
				if (id.length > 0)
					break;
			}
		}
		if (id.length == 0)
			return;
		for (s in dest) {
			if (s.id == id)
				return;
		}
		if (skill == null && id.length > 0) {
			try {
				var h:ent.Hero = cast hero;
				skill = equippedSkillByInput(h, id);
			} catch (_:Dynamic) {}
		}
		if (skill == null)
			skill = findSkillById(hero, id);
		if (skill == null)
			skill = skillOverride(hero, id);
		if (group=="SIG" && (!solarflare.barter.BarTerSignaturePolicy.present(hero,skill) || !skillMatches(cast skill,id))) return;
		// Weapon / class / HUD paths must keep skills the vanilla bar still shows.
		var prevTrust = trustHudSkills;
		if (group == "BAR" || group == "WEP" || group == "CLS")
			trustHudSkills = true;
		var skip = skipInactive(skill, id, labelOf(skill, id));
		trustHudSkills = prevTrust;
		if (skip)
			return;
		var snap = new GeauxSlotSnap();
		snap.index = dest.length;
		snap.id = id;
		snap.iconId = preferScriptId(id, skill);
		if (snap.iconId.length == 0)
			snap.iconId = id;
		// Prefer script-style id for both identity and PNG lookup when we have one.
		if (isScriptStyleId(snap.iconId) && !isScriptStyleId(snap.id))
			snap.id = snap.iconId;
		snap.group = group;
		snap.label = labelOf(skill, snap.id);
		snap.present = true;
		if (skill == null)
			snap.ready = true;
		else {
			rememberSkill(skill, snap.id);
			applyCooldown(hero, snap, skill);
		}
		dest.push(snap);
	}

	static function callSkillBool(mem:ResolvedMember, skill:Dynamic):Bool {
		if (mem == null || skill == null)
			return false;
		try
			return solarflare.ResolvedCalls.one(mem, skill)
		catch (_:Dynamic) {}
		return false;
	}


	public static function refreshBook(heroDyn:Dynamic):Void {
		bookIds = [];
		bookIconIds = [];
		bookLabels = [];
		bookGroups = [];
		if (heroDyn == null)
			return;
		var level = heroLevel(heroDyn);
		if (availMem == null)
			availMem = resolveMem("ent.Hero", "getAvailableSkillsForLevel");
		addBookArray(callResolved(availMem, [heroDyn, level]));
		if (detailsMem == null)
			detailsMem = resolveMem("ent.Hero", "getBaseSkillDetails");
		addBookArray(callResolved(detailsMem, [heroDyn]));
		addBookArray(field(heroDyn, "weaponSkills"));
		addBookArray(field(heroDyn, "attackSkills"));
		addBookArray(field(heroDyn, "skillSlots"));
		try {
			var spec = field(heroDyn, "specialization");
			addBookArray(field(spec, "skillSlots"));
		} catch (_:Dynamic) {}
	}

	static function heroLevel(hero:Dynamic):Int {
		var level = 1;
		try {
			if (levelMem == null)
				levelMem = HlxRuntime.resolveMember(HlxRuntime.resolveType("ent.Unit"), "get_level");
			if (levelMem != null)
				level = solarflare.ResolvedCalls.one(levelMem, hero);
		} catch (_:Dynamic) {}
		if (level < 1)
			level = Std.int(FieldWalk.extractNumber(hero, "level", 1));
		if (level < 1)
			level = 1;
		return level;
	}

	static function resolveMem(typeName:String, name:String):ResolvedMember {
		try
			return HlxRuntime.resolveMember(HlxRuntime.resolveType(typeName), name)
		catch (_:Dynamic) {}
		return null;
	}

	static function callResolved(mem:ResolvedMember, args:Array<Dynamic>):Dynamic {
		if (mem == null)
			return null;
		try
			return HlxRuntime.callResolved(mem, args)
		catch (_:Dynamic) {}
		return null;
	}

	static function addBookArray(arr:Dynamic):Void {
		var n = arrayLen(arr);
		for (i in 0...n)
			addBookItem(arrayAt(arr, i));
	}

	static function addBookItem(item:Dynamic, group:String = ""):Void {
		if (item == null)
			return;
		var parsed = parseSkillish(item);
		if (parsed.id.length == 0)
			return;
		if (skipInactive(parsed.skill, parsed.id, parsed.label))
			return;
		if ((group == null || group.length == 0) && isSignatureId(parsed.id, parsed.skill))
			group = "SIG";
		if ((group == null || group.length == 0) && (skillFromArsenal(parsed.skill) || callSkillBool(wepSkillMem, parsed.skill))
			&& !solarflare.PrayerCache.isPrayerId(parsed.id))
			group = "WEP";
		addBookId(parsed.id, parsed.label.length > 0 ? parsed.label : shortFromId(parsed.id), group,
			preferScriptId(parsed.id, parsed.skill));
	}

	static function addBookId(id:String, label:String, group:String, iconId:String = ""):Void {
		id = sanitizeSkillId(id);
		if (id.length == 0)
			return;
		iconId = sanitizeSkillId(iconId);
		if (iconId.length == 0)
			iconId = id;
		var shown = solarflare.EngineSkillId.display(id);
		if (shown.length > 0)
			label = shown;
		else if (!isCleanLabel(label))
			label = id;
		if (!isCleanLabel(label))
			label = id;
		for (i in 0...bookIds.length) {
			if (bookIds[i] != id)
				continue;
			if (group != null && group.length > 0) {
				bookGroups[i] = group;
				bookLabels[i] = bookLabel(label, group);
			}
			if (i >= bookIconIds.length)
				bookIconIds.push(iconId);
			else if (bookIconIds[i] == null || bookIconIds[i].length == 0 || isScriptStyleId(iconId))
				bookIconIds[i] = iconId;
			return;
		}
		bookIds.push(id);
		bookIconIds.push(iconId);
		bookGroups.push(group != null ? group : "");
		bookLabels.push(bookLabel(label, group));
	}

	static function bookLabel(label:String, group:String):String {
		if (group != null && group.length > 0)
			return label + " (" + group + ")";
		return label;
	}

	static function refreshBookFromBar():Void {
		for (snap in weapons) {
			if (snap == null || !snap.present || snap.id == null || snap.id.length == 0)
				continue;
		addBookId(snap.id, snap.label.length > 0 ? snap.label : shortFromId(snap.id), "BAR", snap.iconId);
		}
		tagBookPrayers();
	}

	static function tagBookPrayers():Void {
		if (!solarflare.PrayerCache.active)
			return;
		addBookId(solarflare.PrayerCache.smiteId(), solarflare.PrayerCache.prayerLabel(solarflare.PrayerCache.smiteId()), "PR");
		addBookId(solarflare.PrayerCache.lifeId(), solarflare.PrayerCache.prayerLabel(solarflare.PrayerCache.lifeId()), "PR");
		addBookId(solarflare.PrayerCache.shieldId(), solarflare.PrayerCache.prayerLabel(solarflare.PrayerCache.shieldId()), "PR");
	}

	public static function groupForId(id:String):String {
		if (id == null || id.length == 0)
			return "";
		if (solarflare.PrayerCache.isPrayerId(id))
			return "PR";
		if (isSignatureId(id, null))
			return "SIG";
		for (s in weapons) {
			if (s != null && s.id == id)
				return "BAR";
		}
		for (i in 0...bookIds.length) {
			if (bookIds[i] == id)
				return bookGroups[i];
		}
		return "";
	}

	/**
	 * Priest Mouse Back swaps to a readied prayer. Geaux's signature cell must stay
	 * bound to Judgment, so never admit that temporary prayer pointer as a signature.
	 */
	static function stableSignatureInput(hero:Dynamic, skill:Dynamic):Dynamic {
		if (skill == null || !skillIsPrayer(skill))
			return skill;
		return ownerGetSkill(hero, PRIEST_SIG_SCRIPT);
	}

	static function refreshBookFromSignatures():Void {
		for (s in signatures) {
			if (s == null || !s.present || s.id == null || s.id.length == 0)
				continue;
			var label = s.label != null && s.label.length > 0 ? s.label : shortFromId(s.id);
		addBookId(s.id, label, "SIG", s.iconId);
		}
	}

	/** Keep prayer ready flags in sync every sample (charge / Judgment spend). */
	static function refreshPrayerReady():Void {
		for (i in 0...count) {
			var snap = slots[i];
			if (!snap.present || snap.id == null || snap.id.length == 0)
				continue;
			if (!solarflare.PrayerCache.isPrayerId(snap.id))
				continue;
			snap.group = "PR";
			snap.ready = solarflare.PrayerCache.prayerReady(snap.id);
			snap.affordable = snap.ready;
			snap.cdLeft = 0;
			snap.cdMax = 0;
			snap.remaining = 0;
		}
	}

	static function fillPrayerSnap(snap:GeauxSlotSnap, id:String, index:Int):Void {
		snap.index = index;
		snap.id = id;
		snap.iconId = id;
		snap.label = solarflare.PrayerCache.prayerLabel(id);
		snap.group = "PR";
		snap.present = true;
		snap.ready = solarflare.PrayerCache.prayerReady(id);
		snap.affordable = snap.ready;
		snap.cdLeft = 0;
		snap.cdMax = 0;
		snap.remaining = 0;
	}

	static function copySnap(dest:GeauxSlotSnap, src:GeauxSlotSnap, index:Int):Void {
		dest.index = index;
		dest.id = src.id;
		dest.iconId = src.iconId;
		dest.label = src.label;
		dest.group = src.group;
		dest.present = src.present;
		dest.ready = src.ready;
		dest.cooldownValid = src.cooldownValid;
		dest.readyFlashUntil = src.readyFlashUntil;
		dest.readyAt=src.readyAt; dest.procValid=src.procValid; dest.procSource=src.procSource; dest.observedAt=src.observedAt;
		dest.affordable = src.affordable;
		dest.procReady = src.procReady;
		dest.procStart = src.procStart;
		dest.cdLeft = src.cdLeft;
		dest.cdMax = src.cdMax;
		dest.nativeCdTotal = src.nativeCdTotal;
		dest.nativeCdTotalValid = src.nativeCdTotalValid;
		dest.observedRank = src.observedRank;
		dest.remaining = src.remaining;
		dest.charges = src.charges;
		dest.chargesMax = src.chargesMax;
		dest.stacks = src.stacks;
		dest.iconCandidates = src.iconCandidates != null ? src.iconCandidates.copy() : [];
	}

	static function freezeSlotIcons(n:Int):Void {
		for (i in 0...n) freezeSlotIcon(slots[i]);
	}

	static function freezeSlotIcon(snap:GeauxSlotSnap):Void {
		if (snap == null)
			return;
		if (!snap.present) {
			snap.iconCandidates = [];
			return;
		}
		var hint = snap.iconId != null && snap.iconId.length > 0 ? snap.iconId : snap.id;
		snap.iconCandidates = iconIdCandidates(hint, null);
		if (hint != snap.id && snap.id != null && snap.id.length > 0)
			for (extra in iconIdCandidates(snap.id, null))
				if (snap.iconCandidates.indexOf(extra) < 0)
					snap.iconCandidates.push(extra);
	}

	static function ensureSlots(n:Int):Void {
		while (slots.length < n)
			slots.push(new GeauxSlotSnap());
	}

	static function clearSlot(snap:GeauxSlotSnap, index:Int):Void {
		snap.nativeCdTotal = snap.nativeCdTotalStatic = 0;
		snap.nativeCdTotalValid = false;
		snap.observedRank = null;
		snap.nativeCdRankStatic = null;
		// These memos are keyed by generation only. The next skill must not inherit them.
		snap.cdStaticGen = snap.chargeStaticGen = -1;
		snap.index = index;
		snap.id = "";
		snap.iconId = "";
		snap.label = "";
		snap.group = "";
		snap.nativeActionId = "";
		snap.present = false;
		snap.cooldownValid = false;
		snap.readyFlashUntil = 0;
		snap.ready = false;
		snap.affordable = true;
		snap.cdLeft = 0;
		snap.cdMax = 0;
		snap.remaining = 0;
		snap.charges = 0;
		snap.chargesMax = 0;
		snap.stacks = 0;
		snap.iconCandidates = [];
	}

	static function fillSlot(hero:Dynamic, runtimeSlots:Dynamic, specSlots:Dynamic, snap:GeauxSlotSnap, index:Int, overrideId:String):Void {
		clearSlot(snap, index);
		var id = overrideId != null ? sanitizeSkillId(overrideId) : "";
		if (id.length == 0)
			return;
		var skill:Dynamic = null;

		if (solarflare.PrayerCache.isPrayerId(id)) {
			fillPrayerSnap(snap, id, index);
			return;
		}

		if (skill == null && id.length > 0) {
			try {
				var h:ent.Hero = cast hero;
				skill = equippedSkillByInput(h, id);
			} catch (_:Dynamic) {}
		}
		if (skill == null && id.length > 0)
			skill = findSkillById(hero, id);
		if (skill == null && id.length > 0)
			skill = skillOverride(hero, id);

		if (skill == null && id.length == 0)
			return;
		id = sanitizeSkillId(id.length > 0 ? id : getSkillId(skill));
		if (id.length == 0)
			return;
		if (skill != null)
			rememberSkill(skill, id);

		snap.id = id;
		snap.iconId = preferScriptId(id, skill);
		if (snap.iconId.length == 0)
			snap.iconId = id;
		if (isScriptStyleId(snap.iconId) && !isScriptStyleId(snap.id))
			snap.id = snap.iconId;
		snap.label = labelOf(skill, snap.id);
		snap.group = groupForId(snap.id);
		snap.present = true;
		if (skill == null) {
			snap.ready = true;
			return;
		}
		applyCooldown(hero, snap, skill);
	}

	static function parseSkillish(item:Dynamic):{id:String, label:String, skill:Dynamic} {
		var id = dynString(item);
		var label = "";
		var skill:Dynamic = null;
		if (id.length == 0) {
			id = getSkillId(item);
			var inf = field(item, "inf");
			label = dynString(field(field(inf, "texts"), "name"));
			if (label.length == 0)
				label = dynString(field(field(item, "texts"), "name"));
			if (id.length > 0 || inf != null || field(item, "kind") != null)
				skill = item;
		} else {
			label = shortFromId(id);
		}
		if (label.length == 0)
			label = shortFromId(id);
		return {id: id, label: label, skill: skill};
	}

	static function skillOverride(hero:Dynamic, id:String):Dynamic {
		try {
			if (overrideMem == null)
				overrideMem = HlxRuntime.resolveMember(HlxRuntime.resolveType("ent.Hero"), "getSkillOverride");
			if (overrideMem != null)
				return solarflare.ResolvedCalls.two(overrideMem, hero, id);
		} catch (_:Dynamic) {}
		return null;
	}

	public static function findSkillById(hero:Dynamic, id:String):Dynamic {
		if (id == null || id.length == 0)
			return null;
		var lists = [
			field(hero, "weaponSkills"),
			field(hero, "attackSkills"),
			field(hero, "skillSlots")
		];
		try {
			var spec = field(hero, "specialization");
			lists.push(field(spec, "skillSlots"));
		} catch (_:Dynamic) {}
		for (arr in lists) {
			var n = arrayLen(arr);
			for (i in 0...n) {
				var item = arrayAt(arr, i);
				if (item == null)
					continue;
				var parsed = parseSkillish(item);
				var skill = parsed.skill != null ? parsed.skill : item;
				if (parsed.id == id)
					return skill;
				for (a in skillIdAliases(skill)) {
					if (a == id)
						return skill;
				}
				if (preferScriptId("", skill) == id)
					return skill;
			}
		}
		return null;
	}

	/**
	 * Solarflare ENGINE_ID_REGISTRY §5.1: prefer script-style ids (contain `_`) for icons.
	 * Order: inf.id → kind → inf.script → skill.id. Never return `{bytes…}` dumps.
	 */
	public static function getSkillId(skill:Dynamic):String {
		if (skill == null)
			return "";
		return preferScriptId("", skill);
	}

	/** True for `Class_Skill_Name` style ids used by DPS-meter PNGs. */
	public static function isScriptStyleId(id:String):Bool {
		id = sanitizeSkillId(id);
		return id.length >= 3 && (id.indexOf("_") >= 0 || solarflare.EngineSkillId.isKnownSkillId(id));
	}

	/**
	 * Best PNG / identity stem: script-style first, then any clean usable id.
	 * Pulls from hint, skill.kind, skill.inf.id, skill.inf.script, skill.id.
	 */
	public static function preferScriptId(hint:String, skill:Dynamic = null):String {
		var cands:Array<String> = [];
		addAlias(cands, hint);
		if (skill != null) {
			try {
				var s:st.skill.BaseSkill = skill;
				if (s != null) {
					// Always coerce — kind/inf.id are often HASH Bytes at runtime.
					addAlias(cands, s.kind);
					if (s.inf != null) {
						addAlias(cands, s.inf.id);
						addAlias(cands, field(s.inf, "script"));
					}
				}
			} catch (_:Dynamic) {}
			addAlias(cands, field(skill, "kind"));
			addAlias(cands, field(field(skill, "inf"), "id"));
			addAlias(cands, field(field(skill, "inf"), "script"));
			addAlias(cands, field(skill, "id"));
		}
		var bestHash = "";
		for (c in cands) {
			if (!isUsableSkillId(c))
				continue;
			if (isScriptStyleId(c))
				return c;
			if (bestHash.length == 0)
				bestHash = c;
		}
		return bestHash;
	}

	/** Drop Bytes dumps / object toString garbage. Keeps HASH and script ids. */
	public static function sanitizeSkillId(value:Dynamic):String {
		if (value == null)
			return "";
		// On HashLink, HASH/script identifiers can satisfy the String type check
		// while still being backed by hl.Bytes. Decode that representation first
		// so it cannot leak into config arrays and JSON as {bytes,length}.
		var decoded = bytesAsCleanString(value);
		if (decoded.length > 0) {
			if (!isCleanLabel(decoded) || solarflare.ui.ByteUtil.isDumpShape(decoded))
				return "";
			return solarflare.ui.ByteUtil.materialize(decoded);
		}
		var id = "";
		try {
			if (Std.isOfType(value, String))
				id = cast value;
		} catch (_:Dynamic) {}
		if (id.length == 0)
			return "";
		id = solarflare.ui.ByteUtil.materialize(id);
		if (id.length == 0 || !isCleanLabel(id) || solarflare.ui.ByteUtil.isDumpShape(id))
			return "";
		return id;
	}

	/** Ids safe for PNG lookup / UI — reject object dumps and empty. */
	public static function isUsableSkillId(id:String):Bool {
		if (id == null || id.length < 3)
			return false;
		if (!isCleanLabel(id))
			return false;
		// Prefer script-style ids (Class_Skill_Name); still allow long alphanumeric HASH stems.
		if (id.indexOf("_") >= 0)
			return true;
		if (id.length >= 8 && ~/^[A-Za-z0-9]+$/.match(id))
			return true;
		return false;
	}

	/** Candidate PNG stems for a skill (script id, kind, HASH, aliases). Script-style first. */
	public static function iconIdCandidates(id:String, skill:Dynamic = null):Array<String> {
		if (id == null || id.length == 0)
			return [];
		if (skill == null) {
			var cached = iconCandidatesCache.get(id);
			if (cached != null)
				return cached;
		}
		var raw:Array<String> = [];
		addAlias(raw, preferScriptId(id, skill));
		addAlias(raw, id);
		if (skill != null) {
			for (a in skillIdAliases(skill))
				addAlias(raw, a);
		}
		if (solarflare.PrayerCache.isPrayerId(id)) {
			var k = solarflare.PrayerCache.prayerKind(id);
			if (k == "smite")
				addAlias(raw, "Priest_Prayer_Smite");
			else if (k == "life")
				addAlias(raw, "Priest_Prayer_Life");
			else if (k == "shield")
				addAlias(raw, "Priest_Prayer_Shield");
		}
		// Only Judgment aliases to priest sig assets — do not remap Warrior/Mage/Rogue.
		ensureSignatureHashes();
		if (solarflare.PrayerCache.isJudgementId(id)
			|| id == PRIEST_SIG_SCRIPT
			|| (priestSigHash.length > 0 && id == priestSigHash)) {
			addAlias(raw, PRIEST_SIG_SCRIPT);
			addAlias(raw, solarflare.PrayerCache.judgmentId());
		} else {
			var sigScript = classSignatureScriptId(id);
			if (sigScript.length > 0)
				addAlias(raw, sigScript);
		}
		// Script-style ids first so GameIcons hits DPS-meter PNGs before HASH misses.
		var out:Array<String> = [];
		for (c in raw) {
			if (isScriptStyleId(c))
				addAlias(out, c);
		}
		for (c in raw)
			addAlias(out, c);
		if (skill == null)
			iconCandidatesCache.set(id, out);
		return out;
	}

	static var identityScope=false;
    static var identityObjects:Array<Dynamic>=[];
    static var identityAliases:Array<Array<String>>=[];
    static var identityUsed=0;
    static function clearIdentityScope():Void {
        identityObjects.resize(0); identityUsed=0; identityScope=false;
    }
    static function skillIdAliases(skill:Dynamic):Array<String> {
        var out:Array<String>;
        if(identityScope) {
            var index=identityObjects.indexOf(skill);
            if(index>=0) return identityAliases[index];
            index=identityUsed++;
            if(index>=identityAliases.length) identityAliases.push([]);
            out=identityAliases[index]; out.resize(0); identityObjects.push(skill);
        } else out=[];
		addAlias(out, dynString(field(skill, "id")));
		addAlias(out, dynString(field(skill, "kind")));
		addAlias(out, dynString(field(field(skill, "inf"), "id")));
		addAlias(out, dynString(field(field(skill, "inf"), "script")));
		try {
			var typed:st.skill.Skill = skill;
			if (typed != null) {
				addAlias(out, typed.kind);
				if (typed.inf != null) {
					addAlias(out, typed.inf.id);
					addAlias(out, dynString(field(typed.inf, "script")));
				}
			}
		} catch (_:Dynamic) {}
		return out;
	}

	static function addAlias(out:Array<String>, id:Dynamic):Void {
		var s = coerceSkillId(id);
		if (s.length == 0)
			return;
		for (e in out) {
			if (e == s)
				return;
		}
		out.push(s);
	}

	/**
	 * Force a JSON-safe skill id string. HASH fields are often hl.Bytes at runtime;
	 * putting those in slotIds makes Json.stringify emit `{bytes,length}` and wipe on load.
	 */
	public static function coerceSkillId(v:Dynamic):String {
		if (v == null)
			return "";
		// Decode byte-backed HashLink strings before Std.isOfType(v, String).
		// HashLink may report those values as String even though Json.stringify
		// would serialize the underlying object instead of a JSON string.
		var fromBytes = bytesAsCleanString(v);
		if (fromBytes.length > 0)
			return sanitizeSkillId(fromBytes);
		return sanitizeSkillId(v);
	}

	static function bytesAsCleanString(v:Dynamic):String {
		if (v == null)
			return "";
		var len = 0;
		try {
			var L:Dynamic = Reflect.field(v, "length");
			if (L != null)
				len = Std.int(L);
		} catch (_:Dynamic) {}
		if (len < 3 || len > 128)
			return "";
		var buf = new StringBuf();
		var i = 0;
		while (i < len) {
			var c = -1;
			try
				c = v.getUI8(i)
			catch (_:Dynamic) {
				try
					c = v.get(i)
				catch (_2:Dynamic) {
					return "";
				}
			}
			if (c == 0)
				break;
			if (c < 32 || c > 126)
				return "";
			buf.addChar(c);
			i++;
		}
		return buf.toString();
	}

	public static function noteUse(hero:Dynamic, skill:Dynamic):Void {
		rememberSkill(skill);
		telemetryAt = 0;
		telemetryDirty = true;
		var now = nowStamp();
		for (id in skillIdAliases(skill))
			lastUseAt.set(id, now);
	}



	static function callOverrideSkill(obj:Dynamic):Dynamic {
		if (obj == null)
			return null;
		var types = ["ui.hud.WeaponSkillSlotButton", "ui.hud.SkillSlotButton", "ui.hud.SkillButton"];
		for (t in types) {
			try {
				var mem = resolveMem(t, "getOverrideSkill");
				if (mem != null) {
					var s = solarflare.ResolvedCalls.one(mem, obj);
					if (s != null)
						return s;
				}
			} catch (_:Dynamic) {}
		}
		try {
			var s:Dynamic = untyped obj.getOverrideSkill();
			if (s != null)
				return s;
		} catch (_:Dynamic) {}
		return null;
	}

	static function skillIdFromButton(btn:Dynamic):String {
		var id = dynString(plainField(plainField(btn, "inf"), "id"));
		if (!isScriptStyleId(id)) {
			var script = dynString(plainField(plainField(btn, "inf"), "script"));
			if (isScriptStyleId(script))
				id = script;
		}
		if (id.length == 0)
			id = dynString(plainField(plainField(btn, "skill"), "kind"));
		if (id.length == 0)
			id = dynString(plainField(plainField(plainField(btn, "skill"), "inf"), "id"));
		if (id.length == 0)
			id = dynString(plainField(plainField(btn, "skill"), "id"));
		return id;
	}

	static function plainField(obj:Dynamic, name:String):Dynamic {
		return FieldWalk.extractObject(obj, name);
	}

	static function objectChildren(node:Dynamic):Dynamic {
		try {
			var kids = HlxRuntime.resolveField(node, "children");
			if (kids != null && arrayLen(kids) > 0)
				return kids;
		} catch (_:Dynamic) {}
		try
			return HlxRuntime.resolveField(node, "_children")
		catch (_:Dynamic) {}
		return null;
	}



	static function applyCooldown(hero:Dynamic, snap:GeauxSlotSnap, skill:Dynamic):Void {
		writeCooldownFromSkill(snap, skill);
	}

	/** Ledger/production name: typed Skill getters. Raw cdUntil / cooldownDuration fields miss. */
	static function writeCooldownFromSkill(snap:GeauxSlotSnap, skill:Dynamic):Void {
		if (snap == null || skill == null)
			return;
		// getCooldown reads the current recharge duration, including trigger-time modifiers.
		var cached:Float = snap.cdStaticGen == staticGen ? snap.cdMaxStatic : -1;
		snap.observedRank = solarflare.castbar.ObservedSkillRank.read(skill);
		var cachedNative = snap.observedRank == snap.nativeCdRankStatic ? snap.nativeCdTotalStatic : 0;
		pollSkillCooldown(skill, cdPoll, cached, cachedNative);
		if (cdPoll.max > 0) {
			snap.cdMaxStatic = cdPoll.max;
			snap.nativeCdTotalStatic = cdPoll.nativeTotal;
			snap.nativeCdRankStatic = snap.observedRank;
			snap.cdStaticGen = staticGen;
		}
		commitCooldown(snap, cdPoll);
	}

	static function ensureCdMems():Void {
		if (cdLeftMem == null)
			cdLeftMem = resolveMem("st.skill.Skill", "getCooldownLeft");
		if (cdEffMem == null)
			cdEffMem = resolveMem("st.skill.Skill", "getEffectiveCooldown");
		if (cdMem == null)
			cdMem = resolveMem("st.skill.Skill", "getCooldown");
		if (cdProgMem == null)
			cdProgMem = resolveMem("st.skill.Skill", "getCooldownProgress");
	}

	/**
	 * Native remaining seconds stay authoritative. The revised route samples the current
     * recharge duration too, including the stored result of trigger-time modifiers.
	 */
	static function pollSkillCooldown(skill:Dynamic, out:GeauxCdPoll, cachedMax:Float = -1, cachedNative:Float = 0):Void {
		out.reset();
		var haveMax = cachedMax > 0;
		if (haveMax)
			out.max = cachedMax;
		var typedOk = false;
		try {
			var typed:st.skill.Skill = skill;
			if (typed != null) {
				typedOk = true;
				try out.max = typed.getCooldown() catch (_:Dynamic) {}
				if (!Math.isFinite(out.max) || out.max <= 0) {
					try
						out.max = typed.getEffectiveCooldown()
					catch (_:Dynamic) {}
					if (out.max <= 0) {
						try
							out.max = typed.getCooldown()
						catch (_:Dynamic) {}
					}
					if (out.max <= 0) {
						try
							out.max = typed.cooldownDuration
						catch (_:Dynamic) {}
					}
				}
				try {
					out.inCd = typed.isInCooldown();
					out.inCdKnown = true;
				}
				catch (_:Dynamic) {}
				try
					out.left = typed.getCooldownLeft()
				catch (_:Dynamic) {}
				try
					out.prog = typed.getCooldownProgress()
				catch (_:Dynamic) {}
			}
		} catch (_:Dynamic) {}
		var leftExact = typedOk && Math.isFinite(out.left);
		if (!typedOk || !Math.isFinite(out.left) || !Math.isFinite(out.prog)) {
			ensureCdMems();
			if (!Math.isFinite(out.max) || out.max <= 0) {
				out.max = callNamedFloat(skill, "getCooldown", cdMem);
				if (Math.isNaN(out.max) || out.max <= 0)
					out.max = callNamedFloat(skill, "getEffectiveCooldown", cdEffMem);
			}
			if (!Math.isFinite(out.left)) out.left = callNamedFloat(skill, "getCooldownLeft", cdLeftMem);
			if (!Math.isFinite(out.prog)) out.prog = callNamedFloat(skill, "getCooldownProgress", cdProgMem);
		}
		// Exact left already won: never use FieldWalk max aliases on this poll.
		if (leftExact && (!Math.isFinite(out.max) || out.max <= 0)) {
			// typed.cooldownDuration already tried above; leave max 0 → commit synthesizes from left.
		} else if (!leftExact && (!Math.isFinite(out.max) || out.max <= 0)) {
			var fw = readMaxCdField(skill);
			if (fw > 0)
				out.max = fw;
		}
		// Capture native provenance before normalize/synthesis. Cached totals carry their own provenance.
		var native = out.max;
		out.nativeTotal = Math.isFinite(native) && native > 0.05 ? native : 0;
		out.max = solarflare.EngineTimerMath.seconds(out.max);
		if (Math.isNaN(out.max) || out.max < 0)
			out.max = 0;
		out.valid = out.inCdKnown || Math.isFinite(out.left) && out.left >= 0
			|| out.max > 0 && Math.isFinite(out.prog) && out.prog >= 0 && out.prog <= 1;
		out.left = scaleCdLeft(out.left, out.max);
		out.prog = solarflare.EngineTimerMath.cooldownRemaining(out.prog);
	}

	static function scaleCdLeft(left:Float, max:Float):Float {
		return solarflare.EngineTimerMath.seconds(left);
	}

	static function commitCooldown(snap:GeauxSlotSnap, p:GeauxCdPoll):Void {
		snap.nativeCdTotal = p.nativeTotal;
		snap.nativeCdTotalValid = p.valid && p.nativeTotal > 0.05;
		snap.cooldownValid = p.valid;
		if (!p.valid) {
			snap.cdLeft = 0;
			snap.remaining = 0;
			snap.ready = false;
			return;
		}
		var max = p.max;
		var left = p.left;
		var prog = p.prog;
		if (!Math.isFinite(left) && Math.isFinite(prog) && max > 0)
			left = prog * max;
		var inCd = p.inCd;
		var prevMax = snap.cdMax;
		if (!inCd && left <= 0 && (Math.isNaN(prog) || prog <= 0)) {
			snap.cdLeft = 0;
			snap.remaining = 0;
			snap.cdMax = max;
			snap.ready = true;
			ledgerGeauxCd("typed", "writeCooldownFromSkill", "getCooldownLeft", "", snap);
			return;
		}
		if (left > 0) {
			snap.cdLeft = left;
			snap.cdMax = max > left ? max : left;
			snap.remaining = snap.cdMax > 0.05 ? clamp01(left / snap.cdMax) : 1;
			if (!Math.isNaN(prog) && prog > 0.02 && prog <= 1.0001)
				snap.remaining = clamp01(prog);
			snap.ready = solarflare.EngineTimerMath.cooldownReady(p.inCdKnown, inCd, left);
			ledgerGeauxCd("typed", "writeCooldownFromSkill", "getCooldownLeft", "", snap);
			return;
		}
		if (inCd && !Math.isNaN(prog) && prog > 0.05 && prog <= 1.0001) {
			snap.remaining = clamp01(prog);
			snap.cdMax = max > 0.05 ? max : prevMax;
			snap.cdLeft = snap.cdMax > 0.05 ? snap.remaining * snap.cdMax : 0;
			snap.ready = solarflare.EngineTimerMath.cooldownReady(p.inCdKnown, inCd, snap.cdLeft);
			ledgerGeauxCd("typed", "writeCooldownFromSkill", "getCooldownProgress", "", snap);
			return;
		}
		if (inCd) {
			// An observed cooldown without a readable duration is not zero seconds.
			snap.cdLeft = Math.isFinite(left) ? left : Math.NaN;
			snap.remaining = Math.isFinite(prog) ? prog : Math.NaN;
			if (max > 0.05)
				snap.cdMax = max;
			else if (prevMax > snap.cdMax)
				snap.cdMax = prevMax;
			snap.ready = false;
			ledgerGeauxCd("typed", "writeCooldownFromSkill", "isInCooldown", "", snap);
			return;
		}
		snap.cdLeft = 0;
		snap.cdMax = max;
		snap.remaining = 0;
		snap.ready = solarflare.EngineTimerMath.cooldownReady(p.inCdKnown, inCd, left);
		ledgerGeauxCd("typed", "writeCooldownFromSkill", "getCooldownLeft", "", snap);
	}

	static function tickSlots(heroDyn:Dynamic):Void {
		if (heroDyn == null)
			return;
		var hero:ent.Hero = null;
		try
			hero = cast heroDyn
		catch (_:Dynamic) {}
		var i = 0;
		while (i < count) {
			tickSlot(hero, heroDyn, slots[i]);
			i++;
		}
	}

	/** Aura subject snaps by id; auraSkills is rebuilt in place from it each tick. */
	static var auraSnapPool:Map<String, GeauxSlotSnap> = new Map();

	static function tickAuraSkills(heroDyn:Dynamic):Void {
		auraSkills.resize(0);
		if (!solarflare.ObserveDemand.auras || heroDyn == null) {
			auraSnapPool.clear();
			return;
		}
		var hero:ent.Hero = cast heroDyn;
		for (id in solarflare.ObserveDemand.auraSkillIds) {
			var snap = auraSnapPool.get(id);
			if (snap == null) {
				snap = new GeauxSlotSnap();
				snap.id = id; snap.iconId = id; snap.label = solarflare.cdb.AuraCatalog.label(id);
				snap.present = true;
				auraSnapPool.set(id, snap);
			}
			tickSlot(hero, heroDyn, snap);
			auraSkills.push(snap);
		}
		prunePool(auraSnapPool, auraSkills);
	}

	/** Drop pooled snaps whose id left the demand list (only when the pool outgrew it). */
	static function prunePool(pool:Map<String, GeauxSlotSnap>, live:Array<GeauxSlotSnap>):Void {
		var n = 0;
		for (_ in pool) n++;
		if (n <= live.length)
			return;
		staleKeysBuf.resize(0);
		for (key => snap in pool) if (live.indexOf(snap) < 0) staleKeysBuf.push(key);
		for (key in staleKeysBuf) pool.remove(key);
		staleKeysBuf.resize(0);
	}

	static function tickSlot(hero:ent.Hero, heroDyn:Dynamic, snap:GeauxSlotSnap, exactSkill:Bool = false):Void {
        identityScope=true;
        try { tickSlotCandidate(hero,heroDyn,snap,exactSkill); clearIdentityScope(); }
        catch(e:Dynamic) { clearIdentityScope(); throw e; }
    }
    static function tickSlotCandidate(hero:ent.Hero, heroDyn:Dynamic, snap:GeauxSlotSnap, exactSkill:Bool):Void {
		if (snap == null)
			return;
		var tickAt = haxe.Timer.stamp();
		if (snap.present && snap.id != null && snap.id.length > 0) {
			var rec = liveRecords.get(snap.id);
			if (rec != null && (rec != snap || exactSkill) && rec.present && rec.id == snap.id
					&& tickAt - liveAt.get(snap.id) < LIVE_REUSE_S
					&& (!exactSkill || skillMatches(readySkillRefs.get(snap.id), snap.id))) {
				if (rec != snap) copyLiveSkillFields(snap, rec);
				return;
			}
		}
		snap.observedAt=tickAt;
		snap.cooldownValid = false;
		snap.nativeCdTotal = 0;
		snap.nativeCdTotalValid = false;
		snap.observedRank = null;
		snap.readyFlashUntil = 0; snap.readyAt=0; snap.procValid=false; snap.procSource="unknown";
		if (!snap.present || snap.id == null || snap.id.length == 0) {
			snap.affordable = true;
			snap.procReady = false;
			snap.charges = 0;
			snap.chargesMax = 0;
			snap.stacks = 0;
			return;
		}
		if (solarflare.PrayerCache.isPrayerId(snap.id)) {
			snap.affordable = snap.ready;
			snap.procReady = false;
			snap.charges = 0;
			snap.chargesMax = 0;
			snap.stacks = 0;
			return;
		}
		var skill:Dynamic = bindSlotSkill(hero, snap);
		if (exactSkill && !skillMatches(skill, snap.id))
			skill = null;
		if (skill != null) {
			applyCooldown(heroDyn, snap, skill);
			applySkillCharges(snap, skill);
			applySkillStacks(snap, skill);
		} else {
			snap.charges = 0;
			snap.chargesMax = 0;
			// Still pull Status stacks from AuraStatusCache when Skill bind misses.
			applySkillStacks(snap, null);
		}
		// Charge pools: regenerating a charge is not "unusable" while ammo remains.
		if (snap.chargesMax > 0)
			snap.ready = snap.charges > 0;
		applyAffordSnap(hero, snap, skill);
		var key = snap.id;
		if (!readyFlashes.exists(key) || readySkillRefs.get(key) != skill) {
			var state=new SkillAttentionState();
			attentionStates.set(key,state);
			readyFlashes.set(key, state.flash);
			readySkillRefs.set(key, skill);
		}
		snap.readyFlashUntil = readyFlashes.get(key).observe(skill != null && snap.cooldownValid,
			snap.chargesMax>1 ? snap.charges<=0 : snap.cdLeft > 0.05 || snap.remaining > 0.02, tickAt);
		snap.readyAt=readyFlashes.get(key).started;
		applyProcReady(snap,skill);
		// This snap is now the id's live record for LIVE_REUSE_S.
		liveRecords.set(snap.id, snap);
		liveAt.set(snap.id, tickAt);
	}

	/** Observe-only: freeze Spell Activation Overlay flag from typed SkillScript. */
	static function applyProcReady(snap:GeauxSlotSnap, skill:Dynamic):Void {
		if(snap==null) return;
		var instant=skill==null ? null : scriptProc(skill,snap.id);
		var highlight=skill==null ? null : scriptHighlight(skill,snap.id);
		snap.procValid=instant!=null || highlight!=null;
		snap.procSource=instant==true ? "instant" : highlight==true ? "highlight" : snap.procValid ? "none" : "unknown";
		var state=attentionStates.get(snap.id);
		if(state==null) { state=new SkillAttentionState(); attentionStates.set(snap.id,state); }
		state.observeProc(snap.procValid,instant==true || highlight==true,haxe.Timer.stamp());
		snap.procReady=state.procReady; snap.procStart=state.procStart;
	}


	/**
	 * SkillScript.shouldPlayInstantly on the skill's own script. A typed `SkillScript` call binds
	 * the base body (`return false`); the per-skill overrides only run when the member is
	 * resolved on the script object's live type, as the engine's own virtual call does.
	 */
	public static function scriptProc(skill:Dynamic, id:String):Null<Bool> {
		return scriptBool(skill, id, "shouldPlayInstantly");
	}

	public static function scriptHighlight(skill:Dynamic, id:String):Null<Bool> {
		return scriptBool(skill, id, "shouldHighlightSkill");
	}

	/** SkillScript.get_stacks: Status.stacks when the script belongs to a Status, else 0. */
	public static function scriptStacks(skill:Dynamic, id:String):Int {
		var v = scriptCall(skill, id, "get_stacks");
		if (v == null)
			return 0;
		try {
			var f:Float = v;
			return Math.isFinite(f) && f > 0 ? Std.int(f) : 0;
		} catch (_:Dynamic) {}
		return 0;
	}

	static function scriptBool(skill:Dynamic, id:String, method:String):Null<Bool> {
		var v = scriptCall(skill, id, method);
		if (v == null)
			return null;
		try {
			return (v : Bool);
		} catch (_:Dynamic) {}
		return null;
	}

	/** Member metadata belongs to the live script type; receivers and return values are always read anew. */
	static function scriptCall(skill:Dynamic, id:String, method:String):Dynamic {
		if (skill == null || id == null || id.length == 0)
			return null;
		var sc:Dynamic = null;
		try {
			var bs:st.skill.BaseSkill = skill;
			sc = bs.script;
		} catch (_:Dynamic) {}
		if (sc == null)
			return null;
		return FieldWalk.callLive(sc, method);
	}

	static function bindSlotSkill(hero:ent.Hero, snap:GeauxSlotSnap):Dynamic {
		var signatureCandidate=isKnownClassSignature(snap.id);
		var skill:Dynamic = ownerGetSkill(hero, snap.id);
		if (skill == null && snap.iconId != null && snap.iconId != snap.id)
			skill = ownerGetSkill(hero, snap.iconId);
		if (skill != null && signatureCandidate && skillIsPrayer(skill))
			skill = ownerGetSkill(hero, PRIEST_SIG_SCRIPT);
		if (skill == null)
			skill = pinnedSkill(snap.id);
		if (skill == null && snap.iconId != null && snap.iconId != snap.id)
			skill = pinnedSkill(snap.iconId);
		if (skill != null && signatureCandidate && skillIsPrayer(skill))
			skill = pinnedSkill(PRIEST_SIG_SCRIPT);
		if (skill == null)
			skill = equippedSkillByInput(hero, snap.id);
		if (skill == null)
			skill = cachedSkill(snap.id);
		if (skill == null && hero != null)
			skill = resolveLiveSkill(hero, snap.id);
		if (skill != null && signatureCandidate && skillIsPrayer(skill))
			return pinnedSkill(PRIEST_SIG_SCRIPT);
		if (skill != null)
			rememberSkill(skill, snap.id);
		return skill;
	}

	/** Engine map lookup — not HUD, not SignatureSkill input, not array scan. */
	static function ownerGetSkill(hero:Dynamic, id:String):Dynamic {
		if (hero == null || id == null || id.length == 0)
			return null;
		try {
			var go:ent.GameObject = hero;
			var s = go.getSkill(id);
			if (s != null)
				return s;
		} catch (_:Dynamic) {}
		var script = classSignatureScriptId(id);
		if (script.length > 0 && script != id) {
			try {
				var go:ent.GameObject = hero;
				return go.getSkill(script);
			} catch (_:Dynamic) {}
		}
		return null;
	}

	static function pinnedSkill(id:String):Dynamic {
		if (id == null || id.length == 0)
			return null;
		if (barSkillById.exists(id))
			return barSkillById.get(id);
		var script = classSignatureScriptId(id);
		if (script.length > 0 && barSkillById.exists(script))
			return barSkillById.get(script);
		for (a in iconIdCandidates(id, null)) {
			if (barSkillById.exists(a))
				return barSkillById.get(a);
		}
		return null;
	}



	static function buttonShowsId(btn:Dynamic, id:String):Bool {
		if (btn == null || id == null || id.length == 0)
			return false;
		try {
			var typed:ui.hud.SkillButton = btn;
			if (typed != null) {
				if (typed.skill != null && skillMatches(typed.skill, id))
					return true;
				if (typed.inf != null && typed.inf.id != null) {
					var bid = sanitizeSkillId(typed.inf.id);
					if (bid == sanitizeSkillId(id) || classSignatureScriptId(bid) == classSignatureScriptId(id))
						return true;
				}
			}
		} catch (_:Dynamic) {}
		var fromBtn = sanitizeSkillId(skillIdFromButton(btn));
		if (fromBtn.length == 0)
			return false;
		var want = sanitizeSkillId(id);
		if (fromBtn == want)
			return true;
		var a = classSignatureScriptId(fromBtn);
		var b = classSignatureScriptId(want);
		return a.length > 0 && a == b;
	}





	static function isDashSkill(skill:Dynamic, id:String):Bool {
		if (id != null && (id == "Dash_Base" || StringTools.startsWith(id, "Dash_")))
			return true;
		if (isDashMem == null)
			isDashMem = resolveMem("st.skill.BaseSkill", "isDash");
		if (callSkillBoolOpt(isDashMem, skill) == true)
			return true;
		try {
			var s:st.skill.BaseSkill = skill;
			if (s != null && s.isDash())
				return true;
		} catch (_:Dynamic) {}
		return false;
	}

	/** Equipped class-bar / dash Skill for this id. Uses the once-per-observe input snapshot. */
	static function equippedSkillByInput(hero:ent.Hero, id:String):st.skill.Skill {
		if (id == null || id.length == 0)
			return null;
		if (wepSkillMem == null)
			wepSkillMem = resolveMem("st.skill.BaseSkill", "isWeaponSkill");
		if (barInputSkills != null) {
			for (item in barInputSkills) {
				try {
					var s:st.skill.Skill = item;
					if (s == null || !skillMatches(s, id))
						continue;
					if (isSignatureId(id, s) || solarflare.PrayerCache.isPrayerId(id))
						continue;
					if (callSkillBoolOpt(wepSkillMem, s) == true && !isDashSkill(s, id))
						continue;
					return s;
				} catch (_:Dynamic) {}
			}
		}
		if (hero != null) {
			try {
				var dash:Dynamic = field(hero, "dashSkill");
				if (dash != null) {
					var typed:st.skill.Skill = dash;
					if (typed != null && skillMatches(typed, id))
						return typed;
				}
			} catch (_:Dynamic) {}
		}
		return null;
	}

	static function resolveLiveSkill(hero:ent.Hero, id:String):st.skill.Skill {
		if (hero == null || id == null || id.length == 0)
			return null;
		var fromBar = equippedSkillByInput(hero, id);
		if (fromBar != null)
			return fromBar;
		try {
			var arr = hero.weaponSkills;
			if (arr != null) {
				var n = arr.length;
				for (i in 0...n) {
					var item:Dynamic = arr.getDyn(i);
					if (item == null)
						continue;
					var s:st.skill.Skill = item;
					if (skillMatches(s, id))
						return s;
				}
			}
		} catch (_:Dynamic) {}
		try {
			var found:Dynamic = findSkillById(hero, id);
			if (found != null) {
				var typed:st.skill.Skill = found;
				return typed;
			}
		} catch (_:Dynamic) {}
		var candidates = iconIdCandidates(id, null);
		if (candidates.length == 0)
			candidates = [id];
		for (cid in candidates) {
			try {
				var overrideId = hero.getSkillOverride(cid);
				var over = overrideId == null ? null : hero.getSkill(overrideId);
				if (over != null && skillMatches(over, id))
					return over;
			} catch (_:Dynamic) {}
		}
		var cached = cachedSkill(id);
		if (cached != null) {
			try {
				var typed:st.skill.Skill = cached;
				if (typed != null)
					return typed;
			} catch (_:Dynamic) {}
		}
		return null;
	}

	public static function skillMatches(skill:st.skill.Skill, id:String):Bool {
		if (skill == null || id == null || id.length == 0)
			return false;
		var idScript = classSignatureScriptId(id);
		for (alias in skillIdAliases(skill)) {
			if (alias == id)
				return true;
			if (idScript.length > 0 && alias == idScript)
				return true;
			var aScript = classSignatureScriptId(alias);
			if (aScript.length > 0 && (aScript == id || aScript == idScript))
				return true;
		}
		return false;
	}

	/** Four bound ledger rows per emit site — this is the highest-rate caller in the mod. */
	#if solarflare_telemetry
	static var cdBinds:Map<String, GeauxCdBinds> = new Map();
	static var lastCdLeftMilli:Int = -1;
	static var lastCdMaxMilli:Int = -1;
	static var affordBind = new solarflare.debug.LedgerBinding();
	#end

	static inline function ledgerGeauxCd(method:String, src:String, name:String, hook:String, snap:GeauxSlotSnap):Void {
		#if solarflare_telemetry
		if (snap == null || !solarflare.debug.ResolutionLedger.armed())
			return;
		if (!snap.onBar)
			return;
		var L = solarflare.debug.ResolutionLedger;
		var bindKey = method + "|" + src + "|" + name + "|" + hook;
		var b = cdBinds.get(bindKey);
		if (b == null) {
			b = new GeauxCdBinds();
			b.owner = "GeauxCache." + src;
			cdBinds.set(bindKey, b);
		}
		if (L.bind(b.cdLeft, "geaux.slot.cdLeft", method, b.owner, name, "", hook)) {
			// Preview strings are only rebuilt when the rounded value actually moved.
			var milli = Math.round(snap.cdLeft * 1000);
			var prev:String = null;
			if (milli != lastCdLeftMilli) {
				lastCdLeftMilli = milli;
				prev = Std.string(milli / 1000);
			}
			L.bump(b.cdLeft, prev);
		}
		if (L.bind(b.cdMax, "geaux.slot.cdMax", method, b.owner, name, "", hook)) {
			var milli = Math.round(snap.cdMax * 1000);
			var prev:String = null;
			if (milli != lastCdMaxMilli) {
				lastCdMaxMilli = milli;
				prev = Std.string(milli / 1000);
			}
			L.bump(b.cdMax, prev);
		}
		if (L.bind(b.ready, "geaux.slot.ready", method, b.owner, name, "", hook))
			L.bump(b.ready, snap.ready ? "true" : "false");
		if (snap.id != null && snap.id.length > 0 && L.bind(b.id, "geaux.slot.id", "typed", b.owner, "id"))
			L.bump(b.id, snap.id == b.lastId ? null : (b.lastId = solarflare.debug.ResolutionLedger.clip(snap.id, 48)));
		#end
	}

	/**
	 * Freeze live charge pool onto the snap for ImGui. Ordinary single-CD skills
	 * leave chargesMax at 0 so draw skips. Prefer live max only (no CDB fake UI).
	 */
	static function applySkillCharges(snap:GeauxSlotSnap, skill:Dynamic):Void {
		if (snap == null) {
			return;
		}
		snap.charges = 0;
		snap.chargesMax = 0;
		if (skill == null)
			return;
		try {
			var typed:st.skill.Skill = cast skill;
			if (typed == null)
				return;
			// Charge capacity is static per equipped skill; only the live count is hot.
			var cachedMax = snap.chargeStaticGen == staticGen ? snap.chargesMaxStatic : -1;
			var max = cachedMax >= 0 ? cachedMax : typed.getMaxCharges();
			if (cachedMax < 0) {
				snap.chargesMaxStatic = max < 0 ? 0 : max;
				snap.chargeStaticGen = staticGen;
			}
			if (max <= 1)
				return;
			var current = typed.getCurrentCharges();
			if (current < 0)
				current = 0;
			snap.charges = current;
			snap.chargesMax = max;
			#if solarflare_telemetry
			if (solarflare.debug.ResolutionLedger.armed() && snap.onBar) {
				var L = solarflare.debug.ResolutionLedger;
				var key = snap.id != null ? snap.id : "";
				L.touch("geaux.slot.charges", "typed", "GeauxCache.applySkillCharges", "getCurrentCharges", "number", Std.string(current), key);
				L.touch("geaux.slot.chargesMax", "typed", "GeauxCache.applySkillCharges", "getMaxCharges", "number", Std.string(max), key);
			}
			#end
		} catch (_:Dynamic) {}
	}

	/**
	 * Freeze stacks for Geaux + BarTer.
	 * 1) script.SkillScript.get_stacks → skill.stacks (Farever IL fn 6670)
	 * 2) AuraStatusCache (Status.set_stacks hooks) for skill id / granted status
	 * Take the max so either path lights the corner badge.
	 */
	static function applySkillStacks(snap:GeauxSlotSnap, skill:Dynamic):Void {
		if (snap == null)
			return;
		snap.stacks = 0;
		if (skill != null)
			snap.stacks = scriptStacks(skill, snap.id);
		var auraN = auraStacksForSkill(snap.id);
		if (auraN > snap.stacks)
			snap.stacks = auraN;
	}

	/** Status stacks from AuraStatusCache for a skill (and its granted status companion). */
	static function auraStacksForSkill(skillId:String):Int {
		if (skillId == null || skillId.length == 0)
			return 0;
		var best = 0;
		try {
			best = auraStacksLookup(skillId, best);
			var grant = solarflare.cdb.CdbAuraTable.grantedStatusId(skillId);
			if (grant != null && grant.length > 0)
				best = auraStacksLookup(grant, best);
			var subject = solarflare.cdb.CdbAuraTable.statusSubjectId(skillId);
			if (subject != null && subject.length > 0 && subject != skillId && subject != grant)
				best = auraStacksLookup(subject, best);
			if (skillId.indexOf("_Status") < 0 && skillId.indexOf("_status") < 0)
				for (linked in solarflare.EngineSkillId.statusesOf(skillId))
					best = auraStacksLookup(linked, best);
		} catch (_:Dynamic) {}
		return best;
	}

	static function auraStacksLookup(id:String, best:Int):Int {
		if (id == null || id.length < 2)
			return best;
		var a = solarflare.aura.AuraStatusCache.find(id);
		if (a != null && a.present && a.stacks > best)
			return a.stacks;
		return best;
	}

	/**
	 * Stamp bar membership once per sample. Ledger emits used to answer this with an
	 * O(count) scan several times per slot per tick.
	 */
	static function markOnBar():Void {
		if (slots == null)
			return;
		var i = 0;
		var n = slots.length;
		while (i < n) {
			if (slots[i] != null)
				slots[i].onBar = i < count;
			i++;
		}
	}

	static function applyTrackedToSnap(snap:GeauxSlotSnap):Void {
		if (snap == null || !snap.present || snap.id == null || snap.id.length == 0)
			return;
		if (solarflare.PrayerCache.isPrayerId(snap.id))
			return;
		var until = trackedUntil(snap.id);
		if (Math.isNaN(until))
			return;
		var now = nowStamp();
		var left = until - now;
		if (left <= 0.05) {
			removeTracked(snap.id);
			if (snap.cdLeft <= 0.05) {
				snap.cdLeft = 0;
				snap.remaining = 0;
				snap.ready = true;
			}
			return;
		}
		// Never raise remaining above a good live poll. Overlay when live is 0 (stub) or tracked is lower (CDR).
		if (snap.cdLeft > 0.05 && left >= snap.cdLeft - 0.02)
			return;
		snap.cdLeft = left;
		var max = cdMaxForId(snap.id);
		if (max < left)
			max = left;
		if (max < snap.cdMax)
			max = snap.cdMax;
		snap.cdMax = max;
		snap.remaining = max > 0.05 ? clamp01(left / max) : 1;
		snap.ready = false;
		ledgerGeauxCd("engine", "applyTrackedToSnap", "cdUntil", "st.skill.Skill.onTriggerCD", snap);
	}


	static function skillRank(skill:Dynamic):Int {
		if (skill == null)
			return 1;
		try {
			var bs:st.skill.BaseSkill = skill;
			var r = bs.get_rank();
			if (r >= 1)
				return r;
		} catch (_:Dynamic) {}
		try {
			var r = Std.int(FieldWalk.extractNumber(skill, "internalRank", 1));
			if (r >= 1)
				return r;
		} catch (_:Dynamic) {}
		return 1;
	}


	/**
	 * Off-cooldown skills that the hero cannot afford / enable are marked unaffordable
	 * so the bar can dim them. Never clears present/ready — resource lack is dim-only.
	 * Uses cost props + Skill.isEnabled (not Hero.canUseSkill — that includes targeting).
	 */
	static function applyAffordSnap(hero:ent.Hero, snap:GeauxSlotSnap, skill:Dynamic = null):Void {
		if (snap == null) {
			return;
		}
		if (!snap.present || snap.id == null || snap.id.length == 0) {
			snap.affordable = true;
			return;
		}
		if (solarflare.PrayerCache.isPrayerId(snap.id)) {
			snap.affordable = snap.ready;
			return;
		}
		if (!snap.ready && !(snap.chargesMax>1 && snap.charges>0)) {
			snap.affordable = true;
			return;
		}
		if (solarflare.PrayerCache.isJudgementId(snap.id) || classSignatureScriptId(snap.id) == PRIEST_SIG_SCRIPT) {
			snap.affordable = solarflare.PrayerCache.anyReady();
			return;
		}
		if (snap.id == ROGUE_SIG_SCRIPT || classSignatureScriptId(snap.id) == ROGUE_SIG_SCRIPT) {
			if (ComboPointsCache.valid || ComboPointsCache.active) {
				snap.affordable = ComboPointsCache.current >= 1;
				return;
			}
		}
		// A skill handed in by the slot tick was just remembered under this id by the bind; only a fallback lookup needs it.
		var resolvedHere = skill == null;
		if (skill == null)
			skill = cachedSkill(snap.id);
		if (skill == null && hero != null) {
			try
				skill = resolveLiveSkill(hero, snap.id)
			catch (_:Dynamic) {}
		}
		if (skill != null && resolvedHere)
			rememberSkill(skill, snap.id);
		snap.affordable = skillAffordable(hero, skill, snap.id);
		#if solarflare_telemetry
		if (solarflare.debug.ResolutionLedger.armed() && snap.onBar
			&& solarflare.debug.ResolutionLedger.bind(affordBind, "geaux.slot.affordable", "typed",
				"GeauxCache.applyAffordSnap", "ownerHaveAllCost"))
			solarflare.debug.ResolutionLedger.bump(affordBind, snap.affordable ? "true" : "false");
		#end
	}

	static function skillAffordable(hero:ent.Hero, skill:Dynamic, snapId:String):Bool {
		if (skill != null) {
			try {
				var typed:st.skill.Skill = skill;
				if (typed != null) {
					var costs:Dynamic = liveCosts(skill, typed, snapId);
					if (costs != null) {
						var n = 0;
						try
							n = untyped costs.length
						catch (_:Dynamic)
							n = arrayLen(costs);
						if (n > 0) {
							try {
								if (!typed.ownerHaveAllCost(costs))
									return false;
								if (!liveCostsAffordable(snapId, costs, n))
									return false;
								return true;
							} catch (_:Dynamic) {
								if (!liveCostsAffordable(snapId, costs, n))
									return false;
							}
						}
					}
				}
			} catch (_:Dynamic) {}
		}
		var tableCosts = GeauxCdTable.costsForAliases(iconIdCandidates(snapId, null));
		if (tableCosts != null && tableCosts.length > 0) {
			for (c in tableCosts) {
				if (!cacheHasAtb(c.atb, c.amount))
					return false;
			}
			return true;
		}
		if (skill != null) {
			try {
				var typed:st.skill.Skill = skill;
				if (typed != null && !typed.isEnabled())
					return false;
			} catch (_:Dynamic) {}
		}
		return true;
	}

	static function liveCosts(skill:Dynamic, typed:st.skill.Skill, snapId:String):Dynamic {
		var key = snapId;
		if (key.length > 0 && costsKnown.exists(key))
			return costsById.exists(key) ? costsById.get(key) : null;
		var costs:Dynamic = null;
		try {
			if (typed != null && typed.inf != null) {
				// Sanctioned engine-field route (skill §3): HlxRuntime.resolveField, never Reflect.field.
				var props:Dynamic = null;
				try
					props = HlxRuntime.resolveField(typed.inf, "props")
				catch (_:Dynamic)
					props = null;
				if (props != null) {
					try
						costs = HlxRuntime.resolveField(props, "costs")
					catch (_:Dynamic)
						costs = null;
				}
			}
		} catch (_:Dynamic) {}
		#if solarflare_telemetry
		if (costs == null)
			costs = FieldWalk.extractPath(skill, ["inf", "props", "costs"]);
		#end
		if (key.length > 0) {
			costsKnown.set(key, true);
			if (costs != null)
				costsById.set(key, costs);
		}
		return costs;
	}

	static function liveCostsAffordable(snapId:String, costs:Dynamic, n:Int):Bool {
		var key = snapId;
		if (key.length == 0)
			return walkCostsAffordable(costs, n);
		var specs = costSpecsById.get(key);
		if (specs == null) {
			specs = [];
			for (i in 0...n) {
				var item:Dynamic = arrayAt(costs, i);
				if (item == null)
					continue;
				var atb = dynString(FieldWalk.extractObject(item, "atb"));
				if (atb.length == 0)
					atb = dynString(FieldWalk.extractObject(item, "attribute"));
				var amt = FieldWalk.extractNumber(item, "amount", 0);
				if (amt <= 0)
					amt = FieldWalk.extractNumber(item, "val", 0);
				if (atb.length > 0)
					specs.push({atb: atb, amount: amt});
			}
			costSpecsById.set(key, specs);
		}
		for (spec in specs) {
			if (!cacheHasAtb(spec.atb, spec.amount))
				return false;
		}
		return true;
	}

	static function walkCostsAffordable(costs:Dynamic, n:Int):Bool {
		if (costs == null || n <= 0)
			return true;
		for (i in 0...n) {
			var item:Dynamic = arrayAt(costs, i);
			if (item == null)
				continue;
			var atb = dynString(FieldWalk.extractObject(item, "atb"));
			if (atb.length == 0)
				atb = dynString(FieldWalk.extractObject(item, "attribute"));
			var amt = FieldWalk.extractNumber(item, "amount", 0);
			if (amt <= 0)
				amt = FieldWalk.extractNumber(item, "val", 0);
			if (atb.length > 0 && !cacheHasAtb(atb, amt))
				return false;
		}
		return true;
	}

	/** 1 rage, 2 spark, 3 mana, 4 combo, 0 unmetered. Classified once per attribute name. */
	static var atbKinds:Map<String, Int> = new Map();

	static function atbKind(atb:String):Int {
		var kind = atbKinds.get(atb);
		if (kind != null)
			return kind;
		var a = atb.toLowerCase();
		var k = 0;
		if (a == "rage")
			k = 1;
		else if (a == "spark")
			k = 2;
		else if (a.indexOf("mana") >= 0 || a == "mp")
			k = 3;
		else if (a.indexOf("combo") >= 0)
			k = 4;
		atbKinds.set(atb, k);
		return k;
	}

	static function cacheHasAtb(atb:String, amount:Float):Bool {
		if (atb == null || atb.length == 0)
			return true;
		return switch (atbKind(atb)) {
			case 1: HealthCache.rage + 0.01 >= amount;
			case 2: !HealthCache.sparkValid || HealthCache.spark + 0.01 >= amount;
			case 3: !HealthCache.manaValid || HealthCache.mana + 0.01 >= amount;
			case 4: ComboPointsCache.current + 0.01 >= amount;
			default: true;
		};
	}

	static function trackedUntil(id:String):Float {
		if (id == null || id.length == 0)
			return Math.NaN;
		if (cdUntil.exists(id))
			return cdUntil.get(id);
		for (a in iconIdCandidates(id, null)) {
			if (a != id && cdUntil.exists(a))
				return cdUntil.get(a);
		}
		var script = classSignatureScriptId(id);
		if (script.length > 0 && script != id && cdUntil.exists(script))
			return cdUntil.get(script);
		return Math.NaN;
	}

	static function cdMaxForId(id:String):Float {
		if (id != null && cdMaxById.exists(id))
			return cdMaxById.get(id);
		for (a in iconIdCandidates(id, null)) {
			if (cdMaxById.exists(a))
				return cdMaxById.get(a);
		}
		return 0;
	}

	static function clearLastUse(id:String):Void {
		if (id == null || id.length == 0)
			return;
		lastUseAt.remove(id);
		for (a in iconIdCandidates(id, null))
			lastUseAt.remove(a);
		var script = classSignatureScriptId(id);
		if (script.length > 0)
			lastUseAt.remove(script);
	}

	static function removeTracked(id:String):Void {
		if (id == null || id.length == 0)
			return;
		cdUntil.remove(id);
		clearLastUse(id);
		for (a in iconIdCandidates(id, null))
			cdUntil.remove(a);
		var script = classSignatureScriptId(id);
		if (script.length > 0)
			cdUntil.remove(script);
	}



	static function typedMaxCd(skill:Dynamic):Float {
		try {
			var typed:st.skill.Skill = skill;
			if (typed == null)
				return 0;
			var max = typed.getEffectiveCooldown();
			if (max <= 0)
				max = typed.getCooldown();
			if (max <= 0)
				max = typed.cooldownDuration;
			max = normalizeSeconds(max, 0);
			if (max <= 0) {
				try {
					max = GeauxCdTable.resolveMax("", skillIdAliases(skill), skillRank(skill), max);
					#if solarflare_telemetry
					if (max > 0 && solarflare.debug.ResolutionLedger.armed())
						solarflare.debug.ResolutionLedger.note("geaux.slot.cdMaxCdb")
							.withMethod("cdb")
							.withSrc("GeauxCache.typedMaxCd")
							.withName("GeauxCdTable.resolveMax")
							.num(max)
							.emit();
					#end
				} catch (_:Dynamic) {}
			}
			return max;
		} catch (_:Dynamic) {}
		return 0;
	}


	static function readMaxCdField(skill:Dynamic):Float {
		if (cdMaxFieldWin.length > 0) {
			var cached = maxCdFromWin(skill, cdMaxFieldWin);
			if (cached > 0)
				return cached;
			cdMaxFieldWin = "";
		}
		var v = FieldWalk.extractNumber(skill, "cooldownDuration", 0);
		if (v > 0) {
			cdMaxFieldWin = "cooldownDuration";
			return v;
		}
		v = FieldWalk.extractNumber(field(skill, "inf"), "cooldown", 0);
		if (v > 0) {
			cdMaxFieldWin = "inf.cooldown";
			return v;
		}
		v = FieldWalk.extractNumber(field(field(skill, "inf"), "vars"), "cooldown", 0);
		if (v > 0) {
			cdMaxFieldWin = "inf.vars.cooldown";
			return v;
		}
		return 0;
	}

	static function maxCdFromWin(skill:Dynamic, win:String):Float {
		if (win == "cooldownDuration")
			return FieldWalk.extractNumber(skill, "cooldownDuration", 0);
		if (win == "inf.cooldown")
			return FieldWalk.extractNumber(field(skill, "inf"), "cooldown", 0);
		if (win == "inf.vars.cooldown")
			return FieldWalk.extractNumber(field(field(skill, "inf"), "vars"), "cooldown", 0);
		return 0;
	}



	static function nowStamp():Float {
		// Observer deadlines and observedAt/liveAt must use the same live clock.
		// The engine's lastTimeStamp is frame-latched; elapsedTime is a frame delta.
		return haxe.Timer.stamp();
	}

	static function normalizeSeconds(v:Float, max:Float):Float {
		if (Math.isNaN(v) || v < 0)
			return Math.NaN;
		if (v > 200 && (max <= 0 || max > 200 || v > max * 20))
			return v / 1000.0;
		return v;
	}

	static function clamp01(v:Float):Float {
		if (v < 0)
			return 0;
		if (v > 1)
			return 1;
		return v;
	}

	static function callNamedFloat(obj:Dynamic, name:String, mem:ResolvedMember):Float {
		if (obj == null)
			return Math.NaN;
		if (mem != null) {
			try {
				var v:Dynamic = solarflare.ResolvedCalls.one(mem, obj);
				if (v != null) {
					var f:Float = v;
					if (!Math.isNaN(f))
						return f;
				}
			} catch (_:Dynamic) {}
		}
		try {
			if (name == "getCooldownLeft") {
				var v:Float = untyped obj.getCooldownLeft();
				return v;
			}
			if (name == "getEffectiveCooldown") {
				var v:Float = untyped obj.getEffectiveCooldown();
				return v;
			}
			if (name == "getCooldown") {
				var v:Float = untyped obj.getCooldown();
				return v;
			}
			if (name == "getCooldownProgress") {
				var v:Float = untyped obj.getCooldownProgress();
				return v;
			}
		} catch (_:Dynamic) {}
		return Math.NaN;
	}

	static function labelOf(skill:Dynamic, id:String):String {
		var shown = solarflare.EngineSkillId.ofSkill(skill);
		if (shown.length > 0 && isCleanLabel(shown))
			return shown;
		var clean = sanitizeSkillId(id);
		var disp = solarflare.EngineSkillId.display(clean.length > 0 ? clean : id);
		if (disp.length > 0 && isCleanLabel(disp))
			return disp;
		return isCleanLabel(clean) ? clean : "";
	}

	/** Confirmed engine id for UI (never `{bytes…}` dumps or menu names). */
	public static function shortLabel(id:String):String {
		return solarflare.EngineSkillId.display(sanitizeSkillId(id));
	}

	static function isCleanLabel(s:String):Bool {
		if (s == null || s.length == 0)
			return false;
		if (s.indexOf("{") >= 0 || s.indexOf("}") >= 0)
			return false;
		var low = s.toLowerCase();
		if (low.indexOf("bytes") >= 0)
			return false;
		if (low.indexOf("haxe.io") >= 0)
			return false;
		return true;
	}

	static function shortFromId(id:String):String {
		id = sanitizeSkillId(id);
		if (id.length == 0)
			return "";
		if (!isUsableSkillId(id))
			return "";
		var s = id;
		var us = s.lastIndexOf("_");
		if (us >= 0 && us < s.length - 1)
			s = s.substr(us + 1);
		if (s.length > 10)
			s = s.substr(0, 10);
		if (!isCleanLabel(s))
			return "";
		return s;
	}

	static function dynString(v:Dynamic):String {
		if (v == null)
			return "";
		var fromBytes = bytesAsCleanString(v);
		if (fromBytes.length > 0 && isCleanLabel(fromBytes))
			return fromBytes;
		try {
			if (Std.isOfType(v, String)) {
				var s:String = v;
				if (!isCleanLabel(s))
					return "";
				return s;
			}
		} catch (_:Dynamic) {}
		// Never Std.string(v) — Bytes / objects become "{bytes :…}".
		return "";
	}

	static function field(obj:Dynamic, name:String):Dynamic {
		if (obj == null || name == null)
			return null;
		return FieldWalk.extractObject(obj, name);
	}

	static function arrayLen(arr:Dynamic):Int {
		return FieldWalk.arrayLen(arr);
	}

	static function arrayAt(arr:Dynamic, i:Int):Dynamic {
		return FieldWalk.arrayAt(arr, i);
	}
}
