package solarflare;

import solarflare.chaincast.Chaincast;
import solarflare.combo.Combo;
import solarflare.conduit.Conduit;
import solarflare.HealthCache;

/** Latched health.current / health.max rows for one ledgerHp emit site. */
#if solarflare_telemetry
class HpBinds {
	public var cur = new solarflare.debug.LedgerBinding();
	public var max = new solarflare.debug.LedgerBinding();
	public var maxName:String = "maxHealth";

	public function new() {}
}
#end

/**
 * Ring-1 postfix + Layer 1 resource poll. ImGui draws from HealthCache only.
	 * Present sampling owns identity, vitals, status-derived class state, and cooldown state.
 */
class HealthHooks {
	/** Keep this class reachable under `-dce full` so the postfixes are retained. */
	public static function keep():Void {}

	static var conduitScratch:Array<ConduitSlotSnap> = [];
	static var conduitProcScratch:Array<ConduitProcSnap> = [];
	static var conduitProcCount:Int = 0;
	static var conduitSeen:Map<String, Bool> = new Map();
	static var regionFields:Array<String> = ["region", "serverRegion", "server", "serverName", "shard", "gateway", "world", "realm", "cluster", "datacenter", "dc"];
	static var manaFields:Array<String> = ["specialEnergy", "mana", "mp"];
	static var manaMaxFields:Array<String> = ["specialEnergyMax", "maxSpecialEnergy", "maxMana", "manaMax"];
	static var sparkMaxFields:Array<String> = ["maxSpark", "sparkMax"];

	/**
	 * Layer 1 per-present poll of HUD resource bars from identity-only `HealthCache.localHero`.
	 * Overlay subsystems (prayers / combo / chaincast / conduit / identity) resample on `st.Player.update`.
	 */
	public static function observeLocal():Void {
		var heroDyn = HealthCache.localHero;
		if (heroDyn == null)
			return;
		sampleResources(heroDyn, "HealthHooks.observeLocal", "", "localHero");
	}

	/** Present-loop identity authority; no per-frame player trampoline is installed. */
	public static function observeLocalPlayer(app:GameApp):Void {
		HealthCache.identityConfirmed=false;
  HealthCache.identityReason="Waiting for local hero";
		var heroDyn:Dynamic = app == null ? null : app.hero;
		if (heroDyn == null) {
			if (HealthCache.localHero != null) HealthCache.clearLocalHero();
			return;
		}
		if (HealthCache.localHero != heroDyn) {
			// Use the same local-player authority as hooks; never adopt an arbitrary unit.
			if (!HealthCache.isLocalHero(heroDyn)) { solarflare.ui.IdentityLog.note("app.hero present but isLocalHero=false"); return; }
			adoptLocalHero(heroDyn, "present", "isMyHero", "HealthHooks.observeLocalPlayer");
		} else if (ObserveDemand.dueIdentity(haxe.Timer.stamp())) {
			sampleIdentity(heroDyn);
		}
  sampleCharacterId(app);
  if(HealthCache.identityConfirmed) observeCapabilities(heroDyn);
  solarflare.ui.IdentityLog.note(HealthCache.identityConfirmed ? "confirmed "+HealthCache.characterId+" kind="+HealthCache.characterKind : HealthCache.identityReason);
	}


 /** Observation runs independently of enabled trackers and never reads Geaux's previous skill book. */
 static var capabilityAt:Float=-1;
 static function observeCapabilities(heroDyn:Dynamic):Void {
  var now=haxe.Timer.stamp();
  if(now<capabilityAt && ResourceCapabilities.current.heroId==HealthCache.characterId) return;
  capabilityAt=now+0.5;
  var chain=false;
  localIsMage=HealthCache.characterKind=="Mage"; mageGen=HealthCache.identityGen;
  if(localIsMage) try {
   var hero:ent.Hero=cast heroDyn; var spec=hero.specialization;
   if(spec!=null && (spec.hero==null || spec.hero==hero)) chain=spec.hasTalent(ChaincastCache.talentId());
  } catch(_:Dynamic) {}
  var old=ResourceCapabilities.current;
  ResourceCapabilities.publish(HealthCache.characterId,HealthCache.characterKind,chain);
  if(old!=ResourceCapabilities.current) ObserveDemand.markStatusDemandDirty();
 }
 public static function resetCharacterResources():Void {
  HealthCache.rage=0; HealthCache.rageValid=false; HealthCache.rageAlertUntil=0;
  HealthCache.clearMana(); HealthCache.clearSpark(); HealthCache.shield=0;
  localIsMage=false; mageGen=-1; capabilityAt=-1; ResourceCapabilities.reset();
  PrayerCache.clear(); ComboPointsCache.clear(); ChaincastCache.clear(); ConduitCache.clear();
  solarflare.aura.AuraMovementObserver.reset(); solarflare.aura.AuraStatusCache.invalidateOwner();
  solarflare.geaux.GeauxCache.sample(null,0); ObserveDemand.markOverlayDirty(); ObserveDemand.markStatusDemandDirty();
 }

	/**
	 * Idempotent: re-adopting the already-pinned hero must not re-mark the overlay dirty,
	 * or dueOverlayReconcile can never fall back to OVERLAY_IDLE_S.
	 */
	static function adoptLocalHero(heroDyn:Dynamic, idMethod:String, idName:String,
			src:String = "HealthHooks.onPlayerUpdate"):Void {
		var changed = true;
		try
			changed = HealthCache.localHero == null
				|| (cast HealthCache.localHero : Dynamic) != (cast heroDyn : Dynamic)
		catch (_:Dynamic)
			changed = true;
		HealthCache.setLocalHero(heroDyn);
		if (!changed)
			return;
		ledgerIdent(idMethod, src, idName, idMethod == "present" ? "" : "st.Player.update",
			idMethod == "present" ? "ent.Hero" : "st.Player", idMethod == "present" ? "GameApp.hero" : "hook.self");
		// Identity + dirty only — full overlay reconcile is cadence-gated in observe().
		ObserveDemand.markOverlayDirty();
		var now = haxe.Timer.stamp();
		if (ObserveDemand.dueIdentity(now))
			sampleIdentity(heroDyn);
	}

	/** HP / max / shield / rage / mana / spark — HealthCache bars. Mana has no setter postfix. */
	static function sampleResources(heroDyn:Dynamic, src:String, hook:String, role:String):Void {
		sampleHp(heroDyn, src, hook, role);
		// Class resources: only while a vitals bar is shown or an aura may read them.
		if (ObserveDemand.resourceBars || ObserveDemand.auras) {
			sampleRage(heroDyn);
			sampleMana(heroDyn);
			sampleSpark(heroDyn);
			sampleShield(heroDyn);
		}
	}


	/**
	 * Bounded overlay reconcile from observe(). Hooks mark ObserveDemand.overlayDirty;
	 * this runs prayers / combo / chaincast / conduit only when demanded and due.
	 */
	public static function reconcileOverlays():Void {
		var heroDyn = HealthCache.localHero;
		if (heroDyn == null)
			return;
		var now = haxe.Timer.stamp();
		if (!ObserveDemand.dueOverlayReconcile(now))
			return;
		if (ObserveDemand.prayers)
			samplePrayers(heroDyn);
		if (ObserveDemand.comboPoints)
			sampleComboPoints(heroDyn);
		if (ObserveDemand.chaincast)
			sampleChaincast(heroDyn);
		if (ObserveDemand.conduit)
			sampleConduit(heroDyn);
	}

	static function sampleHp(heroDyn:Dynamic, src:String, hook:String, role:String):Void {
		HealthCache.deadKnown = false; HealthCache.dead = false;
		try {
			var go:ent.GameObject = cast heroDyn;
			HealthCache.dead = go.isDead(); HealthCache.deadKnown = true;
		} catch (_:Dynamic) {}
		try {
			var hero:ent.Hero = cast heroDyn;
			var hp = hero.get_health();
			var maxHp = hero.get_maxHealth();
			HealthCache.set(hp, maxHp);
			ledgerHp("typed", src, hp, maxHp, "get_health", "", hook, "ent.Hero", role);
		} catch (_:Dynamic) {
			var hp = FieldWalk.extractNumber(heroDyn, "health", Math.NaN);
			var maxHp = FieldWalk.extractNumber(heroDyn, "maxHealth", Math.NaN);
			HealthCache.set(hp, maxHp);
			#if solarflare_telemetry
			ledgerHp("fieldwalk", src, hp, maxHp, "health",
				solarflare.debug.ResolutionLedger.fieldStep(heroDyn, "health"), hook, "ent.Hero", role);
			#end
		}
	}

	static function sampleIdentity(heroDyn:Dynamic):Void {
		var name = "";
		var region = "";
		var uid = "";
		try {
			var hero:ent.Hero = cast heroDyn;
			if (hero != null) {
				name = solarflare.combatlog.UniqueHeroName.of(hero);
				if (name == null || name.length == 0) {
					try
						name = hero.getName()
					catch (_:Dynamic) {}
				}
				if (name == null || name.length == 0) {
					try
						name = hero.name
					catch (_:Dynamic) {}
				}
				try {
					var p:st.Player = hero.getPlayer();
					if (p == null)
						p = hero.player;
					region = firstRegionString(p);
					uid = playerUidOf(p);
				} catch (_:Dynamic) {}
			}
		} catch (_:Dynamic) {}
		if (name == null || name.length == 0)
			name = solarflare.combatlog.UniqueHeroName.of(heroDyn);
		if (name == null || name.length == 0)
			name = cleanIdent(FieldWalk.extractString(heroDyn, "name"));
		if (name == null || name.length == 0)
			name = cleanIdent(FieldWalk.extractString(heroDyn, "networkPropName"));
		if (region == null || region.length == 0)
			region = firstRegionString(FieldWalk.extractObject(heroDyn, "player"));
		if (uid == null || uid.length == 0)
			uid = playerUidOf(FieldWalk.extractObject(heroDyn, "player"));
		if (region == null || region.length == 0) {
			try
				region = firstRegionString(GameApp.get())
			catch (_:Dynamic) {}
		}
		if (region == null || region.length == 0) {
			try {
				var hero:ent.Hero = cast heroDyn;
				var loc:Dynamic = hero.getWorldLocation();
				region = cleanIdent(loc);
			} catch (_:Dynamic) {}
		}
		if (name == null)
			name = "";
		if (region == null)
			region = "";
		if (uid == null)
			uid = "";
		HealthCache.setIdentity(name, region, uid);
		#if solarflare_telemetry
		if (solarflare.debug.ResolutionLedger.armed()) {
			var L = solarflare.debug.ResolutionLedger;
			if (name.length > 0)
				L.touch("identity.heroName", "typed", "HealthHooks.sampleIdentity", "UniqueHeroName", "string", L.clip(name, 48));
			if (region.length > 0)
				L.touch("identity.region", "fieldwalk", "HealthHooks.sampleIdentity", "region", "string", L.clip(region, 48));
			if (uid.length > 0)
				L.touch("identity.playerUid", "typed", "HealthHooks.sampleIdentity", "uid", "string", L.clip(uid, 48));
		}
		#end
	}

	static function playerUidOf(obj:Dynamic):String {
		if (obj == null)
			return "";
		try {
			var p:st.Player = obj;
			if (p != null && p.uid != null && p.uid.length > 0)
				return cleanIdent(p.uid);
		} catch (_:Dynamic) {}
		var s = cleanIdent(FieldWalk.extractString(obj, "uid"));
		if (s.length > 0)
			return s;
		return cleanIdent(FieldWalk.extractString(obj, "_uid"));
	}

	static function firstRegionString(obj:Dynamic):String {
		if (obj == null)
			return "";
		for (n in regionFields) {
			var s = cleanIdent(FieldWalk.extractString(obj, n));
			if (s.length > 0)
				return s;
		}
		return "";
	}

	static function cleanIdent(v:Dynamic):String {
		if (v == null)
			return "";
		try {
			if (Std.isOfType(v, String)) {
				var s:String = v;
				if (s == null)
					return "";
				s = StringTools.trim(s);
				if (s.length == 0)
					return "";
				if (s.indexOf("bytes") >= 0 || s.indexOf("Bytes") >= 0 || s.indexOf("{") >= 0)
					return "";
				return s;
			}
		} catch (_:Dynamic) {}
		return "";
	}

	static function samplePrayers(heroDyn:Dynamic):Void {
  if(!ResourceCapabilities.current.prayers) { PrayerCache.clear(); return; }
		try {
			var hero:ent.Hero = cast heroDyn;
			var priest = hero.get_priest();
			if (priest == null) {
				PrayerCache.clear();
				return;
			}
			var charged = 0;
			var slots = 0;
			try
				charged = priest.getChargedPrayerCount()
			catch (_:Dynamic) {}
			try
				slots = priest.getAvailablePrayerSlots()
			catch (_:Dynamic) {}
			#if solarflare_telemetry
			if (solarflare.debug.ResolutionLedger.armed())
				solarflare.debug.ResolutionLedger.touch("prayer.ready", "typed", "HealthHooks.samplePrayers", "getChargedPrayerCount", "number", Std.string(charged));
			#end
			PrayerCache.notePriest(charged, slots);
		} catch (_:Dynamic) {
			PrayerCache.clear();
		}
	}

	static function onHeroSkillUse(self:Dynamic, skill:Dynamic):Void {
		if (!HealthCache.isLocalHero(self))
			return;
		if (ObserveDemand.auras || ObserveDemand.auraBuilderOpen || ObserveDemand.chainTrail) {
			var casts = solarflare.aura.LocalCastHistory.shared;
			casts.bindHero(self);
			casts.note(EngineSkillId.ofSkill(skill), haxe.Timer.stamp(), solarflare.aura.AuraStatusCache.capturePresentIds(self),
				solarflare.aura.AuraStatusCache.isCurrent(self) && solarflare.aura.AuraStatusCache.domainKnown);
		}
		// Reuse the existing local skill-use edge; broad work stays sliced/coalesced.
		if (ObserveDemand.aurasNeedStatus) ObserveDemand.markAuraStatusDirty();
		if (!ensureLocalPriest(self))
			return;
		PrayerCache.applySkill(skill);
	}


	static function ensureLocalPriest(heroDyn:Dynamic):Bool {
		if (PrayerCache.active)
			return true;
		try {
			var hero:ent.Hero = cast heroDyn;
			if (hero.get_priest() == null)
				return false;
			PrayerCache.notePriest(0, 0);
			return true;
		} catch (_:Dynamic) {
			return PrayerCache.active;
		}
	}






	static function heroAttr(heroDyn:Dynamic):Dynamic {
		try {
			var hero:ent.Hero = cast heroDyn;
			if (hero != null && hero.attr != null)
				return hero.attr;
		} catch (_:Dynamic) {}
		return FieldWalk.extractObject(heroDyn, "attr");
	}

	static function sampleRage(heroDyn:Dynamic):Void {
  if(!ResourceCapabilities.current.rage) { HealthCache.rageValid=false; return; }
		var attr = heroAttr(heroDyn);
		if (attr == null)
			return;
		var rv = Math.NaN;
		var method = "typed";
		try {
			var ha:ent.HeroAttributes = attr;
			if (ha != null)
				rv = ha.rage;
		} catch (_:Dynamic) {}
		if (Math.isNaN(rv)) {
			rv = FieldWalk.extractNumber(attr, "rage", HealthCache.rage);
			method = "fieldwalk";
		}
		// No engine getMaxRage; Warrior rage cap is a typed constant.
		var mx = HealthCache.RAGE_CAP;
		HealthCache.setRage(rv, mx);
		ledgerNum("health.rage", method, "HealthHooks.sampleRage", "rage", rv, "ent.HeroAttributes", "hero.attr");
		ledgerNum("health.rageMax", "typed", "HealthHooks.sampleRage", "defaultRageCap", mx, "ent.HeroAttributes", "hero.attr");
	}

	static function sampleMana(heroDyn:Dynamic):Void {
  if(!ResourceCapabilities.current.mana) { HealthCache.clearMana(); return; }
		var attr = heroAttr(heroDyn);
		if (attr == null) {
			HealthCache.clearMana();
			return;
		}
		// v6 exposes no `mana` field on ent.UnitAttributes; the generic class resource is
		// `specialEnergy` (cdb attribute `SpecialEnergyRegen`). Legacy mana names stay as a
		// last-ditch fallback so this still resolves if a build renames the field.
		var m = Math.NaN;
		var method = "typed";
		try {
			var ua:ent.UnitAttributes = attr;
			if (ua != null)
				m = ua.specialEnergy;
		} catch (_:Dynamic) {}
		if (Math.isNaN(m)) {
			m = FieldWalk.extractNumberAny(attr, manaFields, -1);
			method = "fieldwalk";
		}
		if (m < 0) {
			HealthCache.clearMana();
			return;
		}
		// The engine keeps maxima as CDB attributes (MaxSpecialEnergy), not as fields on the
		// attribute class, so these names never resolve on v6. Probe once, then stop.
		var mx = 100.0;
		if (!manaMaxMissing) {
			var found = FieldWalk.extractNumberAny(attr, manaMaxFields, -1);
			if (found > 0)
				mx = found;
			else if (found < 0)
				manaMaxMissing = true;
		}
		HealthCache.setMana(m, mx);
		ledgerNum("health.specialEnergy", method, "HealthHooks.sampleMana", "specialEnergy", m, "ent.UnitAttributes", "hero.attr");
	}

	static var manaMaxMissing:Bool = false;
	static var sparkMaxMissing:Bool = false;

	static function sampleSpark(heroDyn:Dynamic):Void {
  if(!ResourceCapabilities.current.spark) { HealthCache.clearSpark(); return; }
		var isMage = false;
		try {
			var hero:ent.Hero = cast heroDyn;
			if (hero.get_mage() != null)
				isMage = true;
		} catch (_:Dynamic) {}
		var attr = heroAttr(heroDyn);
		if (attr == null) {
			HealthCache.clearSpark();
			return;
		}
		var s = Math.NaN;
		var method = "typed";
		try {
			var ha:ent.HeroAttributes = attr;
			if (ha != null)
				s = ha.spark;
		} catch (_:Dynamic) {}
		if (Math.isNaN(s)) {
			s = FieldWalk.extractNumber(attr, "spark", -1);
			method = "fieldwalk";
		}
		if (s < 0 || (!isMage && s <= 0)) {
			HealthCache.clearSpark();
			return;
		}
		// MaxSpark is a CDB attribute, not a field; the probed names do not exist on v6.
		var mx = 100.0;
		if (!sparkMaxMissing) {
			var found = FieldWalk.extractNumberAny(attr, sparkMaxFields, -1);
			if (found > 0)
				mx = found;
			else if (found < 0)
				sparkMaxMissing = true;
		}
		HealthCache.setSpark(s, mx);
		ledgerNum("health.spark", method, "HealthHooks.sampleSpark", "spark", s, "ent.HeroAttributes", "attr");
	}

	static function sampleShield(heroDyn:Dynamic):Void {
		var amount = 0.0;
		var method = "typed";
		var name = "getShield";
		var typedOk = false;
		try {
			var hero:ent.Unit = cast heroDyn;
			amount = hero.getShield();
			typedOk = true;
		} catch (_:Dynamic) {
			amount = 0;
		}
		// Zero absorb is a valid typed result; demote only on cast/call failure.
		if (!typedOk) {
			amount = FieldWalk.extractNumber(heroDyn, "shield", 0);
			method = "fieldwalk";
			name = "shield";
		}
		HealthCache.setShield(amount);
		ledgerNum("health.shield", method, "HealthHooks.sampleShield", name, amount, "ent.Unit", "localHero");
	}

	static function sampleComboPoints(heroDyn:Dynamic):Void {
		if (!ResourceCapabilities.current.combo) {
			ComboPointsCache.clear();
			return;
		}
		ComboPointsCache.noteRogue();
		var attr = heroAttr(heroDyn);
		if (attr == null)
			return;
		var pts = Math.NaN;
		var method = "typed";
		try {
			var ha:ent.HeroAttributes = attr;
			if (ha != null)
				pts = ha.comboPoint;
		} catch (_:Dynamic) {}
		if (Math.isNaN(pts)) {
			pts = FieldWalk.extractNumber(attr, "comboPoint", ComboPointsCache.current);
			method = "fieldwalk";
		}
		ComboPointsCache.set(pts);
		ledgerNum("combo.points", method, "HealthHooks.sampleComboPoints", "comboPoint", pts, "ent.HeroAttributes", "hero.attr");
	}

	/** No get_rogue — detect via Finisher / ComboPoints overrides, skill book, or Rogue_ ids. */
	static function detectRogue(heroDyn:Dynamic):Bool {
		if (heroDyn == null)
			return false;
		try {
			var hero:ent.Hero = cast heroDyn;
			if (hero.getSkillOverride(ComboPointsCache.comboId()) != null
				|| hero.getSkillOverride(ComboPointsCache.finisherId()) != null) {
				ComboPointsCache.noteRogue();
				return true;
			}
			// Guarded lookup: these names are not accepted by the installed Hero.getSkillByInput and
			// used to throw on every call (and skip the Rogue-signature check below).
			var sig = solarflare.geaux.GeauxCache.skillByInput(hero, "SignatureSkill");
			if (sig == null)
				sig = solarflare.geaux.GeauxCache.skillByInput(hero, "Signature");
			if (ComboPointsCache.isFinisherSkill(sig) || ComboPointsCache.isRogueSkillId(skillIdOf(sig))) {
				ComboPointsCache.noteRogue();
				return true;
			}
			if (hero.getSkillOverride(solarflare.geaux.GeauxCache.ROGUE_SIG_SCRIPT) != null) {
				ComboPointsCache.noteRogue();
				return true;
			}
		} catch (_:Dynamic) {}
		for (id in solarflare.geaux.GeauxCache.bookIds) {
			if (ComboPointsCache.isRogueSkillId(id)) {
				ComboPointsCache.noteRogue();
				return true;
			}
		}
		for (s in solarflare.geaux.GeauxCache.signatures) {
			if (s != null && ComboPointsCache.isRogueSkillId(s.id)) {
				ComboPointsCache.noteRogue();
				return true;
			}
		}
		if (scanSkillLists(heroDyn))
			return true;
		try {
			if (scanSkillLists(FieldWalk.extractObject(heroDyn, "specialization")))
				return true;
		} catch (_:Dynamic) {}
		return ComboPointsCache.active;
	}

	static function scanSkillLists(owner:Dynamic):Bool {
		if (owner == null)
			return false;
		var names = ["skillSlots", "attackSkills", "weaponSkills", "skills"];
		for (name in names) {
			var arr = FieldWalk.extractObject(owner, name);
			if (arr == null)
				continue;
			var len = 0;
			try
				len = untyped arr.length
			catch (_:Dynamic)
				continue;
			if (len > 64)
				len = 64;
			for (i in 0...len) {
				var item:Dynamic = null;
				try
					item = untyped arr.getDyn(i)
				catch (_:Dynamic) {}
				var id = skillIdOf(item);
				if (id.length == 0) {
					try {
						var asStr:String = item;
						if (asStr != null)
							id = asStr;
					} catch (_:Dynamic) {}
				}
				if (ComboPointsCache.isRogueSkillId(id)) {
					ComboPointsCache.noteRogue();
					return true;
				}
			}
		}
		return false;
	}

	static function skillIdOf(skill:Dynamic):String {
		if (skill == null)
			return "";
		try {
			var shown = EngineSkillId.ofSkill(skill);
			if (shown != null && shown.length > 0)
				return shown;
		} catch (_:Dynamic) {}
		try {
			var s:st.skill.BaseSkill = skill;
			var k = s.kind;
			if (k != null && k.length > 0)
				return k;
		} catch (_:Dynamic) {}
		try {
			var k:String = FieldWalk.extractObject(skill, "kind");
			if (k != null && k.length > 0)
				return k;
		} catch (_:Dynamic) {}
		try {
			var id:String = FieldWalk.extractObject(skill, "id");
			if (id != null && id.length > 0)
				return id;
		} catch (_:Dynamic) {}
		try {
			var inf = FieldWalk.extractObject(skill, "inf");
			var id:String = FieldWalk.extractObject(inf, "id");
			if (id != null && id.length > 0)
				return id;
		} catch (_:Dynamic) {}
		return "";
	}

	static function onHeroReceiveDamage(self:Dynamic, dmgObj:Dynamic):Void {
		if (HealthCache.isLocalHero(self))
			solarflare.combatlog.CombatLogCache.noteHit(self, dmgObj, "ent.Hero.onReceiveDamage");
	}

	/** The connection hero ID is stable per character; st.Player.uid is account-wide. */
	static var lastHeroId:haxe.Int64 = 0;
	static var lastHeroIdText:String = "";

	static function sampleCharacterId(app:GameApp):Void {
		if (app == null)
			return;
		var id = "";
		try {
			// Runs every identity/vitals pass: stringify only when the raw id changes.
			var raw = app.connectionInfo.heroID;
			if (lastHeroIdText.length == 0 || raw != lastHeroId) {
				lastHeroId = raw;
				lastHeroIdText = haxe.Int64.toStr(raw);
			}
			id = lastHeroIdText;
		} catch (_:Dynamic) {}
		if (id == null || id.length == 0 || id == "0") { HealthCache.identityReason="Waiting for connection hero ID"; HealthCache.setCharacterId(""); return; }
  try {
   var hero:ent.Hero=cast HealthCache.localHero;
   if(hero==null) { HealthCache.setCharacterId(""); return; }
   var player=hero.getPlayer();
   if(player==null || player.hero!=hero) { HealthCache.identityReason="Waiting for matching local player"; HealthCache.setCharacterId(""); return; }
   // heroData is not replicated to the client (null in game); the hero unit's own kind is the class id (unit sheet: Warrior/Mage/Priest/Rogue).
   var unit:ent.Unit=cast hero;
   var kind=unit.kind;
   var data=player.heroData;
   if(data!=null) {
    var dbId=data.databaseID;
    if(!haxe.Int64.isZero(dbId) && dbId!=lastHeroId) { HealthCache.identityReason="Character data belongs to another hero (db "+haxe.Int64.toStr(dbId)+" vs "+id+")"; HealthCache.setCharacterId(""); return; }
    if(kind==null || kind.length==0) kind=data.kind;
   }
   if(kind==null || kind.length==0) { HealthCache.identityReason="Waiting for hero class"; HealthCache.setCharacterId(""); return; }
   HealthCache.setCharacterId(id); HealthCache.characterKind=kind;
   HealthCache.identityConfirmed=true; HealthCache.identityReason="";
  } catch(e:Dynamic) { HealthCache.identityReason="Character data not readable yet ("+Std.string(e)+")"; HealthCache.setCharacterId(""); return; }
		#if solarflare_telemetry
		if (solarflare.debug.ResolutionLedger.armed()) {
			var L = solarflare.debug.ResolutionLedger;
			L.touch("identity.characterId", "typed", "HealthHooks.sampleCharacterId",
				"GameApp.connectionInfo.heroID", "haxe.Int64", L.clip(id, 48));
		}
		#end
	}

	/**
	 * Native: ent.Unit.onInflictDamage(a0:st.skill.DamageResult):Void
	 * Postfix N+1: (self, damageResult, result:Void)
	 * CheatSheet Phase 0 DPS path — `self` is attacker (hero or owned summon).
	 */
	static function onInflictDamage(self:Dynamic, dmgObj:Dynamic):Void {
		if (self == null || dmgObj == null)
			return;
		// Credit bee/imp/… via summonOwner; Lightsaber ingests ROLE_YOU combat-log lines.
		try
			solarflare.combatlog.CombatLogCache.noteInflict(self, dmgObj)
		catch (_:Dynamic) {}
	}

	static function sampleChaincast(heroDyn:Dynamic):Void {
		if (!ResourceCapabilities.current.chaincast) {
			ChaincastCache.clear();
			return;
		}
		// Statuses come from the one owner (AuraStatusCache); wait until it has sampled this hero.
		if (!solarflare.aura.AuraStatusCache.isCurrent(heroDyn))
			return;
		try {
			var readySt = chaincastStatus(true);
			if (readySt != null) {
				ChaincastCache.noteMage();
				applyChainRemain(readySt);
				ChaincastCache.setReady();
				return;
			}
			var st = chaincastStatus(false);
			if (st == null) {
				if (ChaincastCache.active)
					ChaincastCache.setAccum(0);
				ChaincastCache.setRemain(0, 0, false);
				return;
			}
			ChaincastCache.noteMage();
			applyChainRemain(st);
			ChaincastCache.setAccum(st.stacks > 0 ? st.stacks : 0);
		} catch (_:Dynamic) {
			if (!ChaincastCache.active)
				ChaincastCache.clear();
		}
	}

	/** Local hero has a MageComponent; gates the mage overlays' status demand (ObserveDemand). */
	public static var localIsMage(default, null):Bool = false;
	static var mageGen:Int = -1;

	static function refreshLocalMage(heroDyn:Dynamic):Bool {
		// A confirmed mage stays one for the identity; a non-mage is rechecked (component can arrive late).
		if (localIsMage && mageGen == HealthCache.identityGen)
			return true;
		var was = localIsMage;
		localIsMage = false;
		try {
			var hero:ent.Hero = cast heroDyn;
			localIsMage = heroDyn != null && hero.get_mage() != null;
		} catch (_:Dynamic) {}
		mageGen = HealthCache.identityGen;
		if (was != localIsMage)
			ObserveDemand.markStatusDemandDirty();
		return localIsMage;
	}

 static function detectMageChaincast(heroDyn:Dynamic):Bool return ResourceCapabilities.current.chaincast;

	/*
	 * Status reads for the mage overlays. AuraStatusCache is the single status owner: these ids
	 * are in ObserveDemand.statusIds while an overlay is visible on a mage, so the cache samples
	 * them on its targeted path. These readers never touch the engine.
	 */
	static function chaincastStatus(ready:Bool):solarflare.aura.AuraStatusSnap {
		var snap = solarflare.aura.AuraStatusCache.find(ready ? ChaincastCache.statusId() : ChaincastCache.accumId());
		if (snap != null && snap.present)
			return snap;
		// Variant ids (talent/rank suffixes) only appear here when discovery published them.
		var i = 0;
		while (i < solarflare.aura.AuraStatusCache.count) {
			var row = solarflare.aura.AuraStatusCache.snaps[i];
			i++;
			if (row == null || !row.present)
				continue;
			if (ready ? ChaincastCache.isReadyKind(row.id) : ChaincastCache.isAccumKind(row.id))
				return row;
		}
		return null;
	}

	static function ensureConduitScratch():Void {
		while (conduitScratch.length < ConduitCache.MAX_SLOTS)
			conduitScratch.push(new ConduitSlotSnap());
	}

	static function resetConduitSlot(snap:ConduitSlotSnap):Void {
		if (snap == null)
			return;
		snap.id = "";
		snap.filled = false;
		snap.stacks = 0;
		snap.power = false;
	}

	static function sampleConduit(heroDyn:Dynamic):Void {
		if (!ResourceCapabilities.current.conduits) {
			ConduitCache.clear();
			return;
		}
		try {
			var hero:ent.Hero = cast heroDyn;
			var mage = hero.get_mage();
			ensureConduitScratch();
			var i = 0;
			while (i < ConduitCache.MAX_SLOTS) {
				resetConduitSlot(conduitScratch[i]);
				i++;
			}
			var nSlots = ConduitCache.DEFAULT_SLOTS;
			var filled = 0;
			if (mage != null) {
				var cap = 0;
				try
					cap = mage.getAvailableConduitLevel()
				catch (_:Dynamic)
					cap = 0;
				if (cap < 1 || cap > ConduitCache.MAX_SLOTS)
					cap = 0;
				var lastFilled = -1;
				i = 0;
				while (i < ConduitCache.MAX_SLOTS) {
					var skill:Dynamic = null;
					try
						skill = mage.getConduitSlot(i)
					catch (_:Dynamic)
						skill = null;
					var snap = conduitScratch[i];
					if (skill != null) {
						var id = skillIdOf(skill);
						snap.id = ConduitCache.canonical(id);
						if (snap.id.length == 0)
							snap.id = id != null ? id : "";
						snap.filled = snap.id.length > 0;
						snap.power = ConduitCache.isPowerKind(snap.id);
						if (snap.filled)
							lastFilled = i;
					}
					i++;
				}
				if (cap > 0)
					nSlots = cap;
				else if (lastFilled >= 0)
					nSlots = lastFilled + 1;
				if (nSlots < 1)
					nSlots = ConduitCache.DEFAULT_SLOTS;
				if (nSlots > ConduitCache.MAX_SLOTS)
					nSlots = ConduitCache.MAX_SLOTS;
			}
			var power = 0;
			var left = 0.0;
			// Proc statuses from the one status owner; skip until it has sampled this hero.
			if (!solarflare.aura.AuraStatusCache.isCurrent(heroDyn))
				return;
			collectConduitProcs();
			var pi = 0;
			while (pi < conduitProcCount) {
				var p = conduitProcScratch[pi];
				pi++;
				if (p.power && p.stacks > power) {
					power = p.stacks;
					left = p.left;
				}
			}
			var si = 0;
			while (si < nSlots) {
				var snap = conduitScratch[si];
				si++;
				if (!snap.filled)
					continue;
				filled++;
				var match = findProcForSlot(snap.id);
				if (match != null)
					snap.stacks = match.stacks;
				else if (snap.power)
					snap.stacks = power;
			}
			if (power > 0 && filled == 0) {
				var extra = conduitScratch[0];
				extra.id = ConduitCache.powerId();
				extra.filled = true;
				extra.power = true;
				extra.stacks = power;
				filled = 1;
				if (nSlots < 1)
					nSlots = 1;
			}
			ConduitCache.setSlots(conduitScratch, nSlots, filled, power, left);
		} catch (_:Dynamic) {
			if (!ConduitCache.active)
				ConduitCache.clear();
		}
	}

	static function findProcForSlot(slotId:String):ConduitProcSnap {
		if (slotId == null || slotId.length == 0)
			return null;
		var want = ConduitCache.canonical(slotId);
		var pi = 0;
		while (pi < conduitProcCount) {
			var p = conduitProcScratch[pi];
			pi++;
			var have = ConduitCache.canonical(p.id);
			if (have == want)
				return p;
			if (want.length > 4 && have.indexOf(want) >= 0)
				return p;
			if (have.length > 4 && want.indexOf(have) >= 0)
				return p;
		}
		return null;
	}

	static function collectConduitProcs():Void {
		conduitProcCount = 0;
		conduitSeen.clear();
		var i = 0;
		while (i < solarflare.aura.AuraStatusCache.count) {
			var row = solarflare.aura.AuraStatusCache.snaps[i];
			i++;
			if (row != null && row.present)
				ingestConduitStatus(row);
		}
	}

	static function ingestConduitStatus(row:solarflare.aura.AuraStatusSnap):Void {
		var id = row.id;
		if (!ConduitCache.isConduitKind(id))
			return;
		var key = ConduitCache.canonical(id);
		if (key.length == 0)
			key = id;
		if (conduitSeen.exists(key))
			return;
		conduitSeen.set(key, true);
		var snap:ConduitProcSnap;
		if (conduitProcCount < conduitProcScratch.length)
			snap = conduitProcScratch[conduitProcCount];
		else {
			snap = new ConduitProcSnap();
			conduitProcScratch.push(snap);
		}
		conduitProcCount++;
		snap.id = key;
		snap.stacks = row.stacks < 1 ? 1 : row.stacks;
		snap.left = row.left;
		snap.power = ConduitCache.isPowerKind(key);
	}

	static function applyChainRemain(row:solarflare.aura.AuraStatusSnap):Void {
		ChaincastCache.setRemain(row.left, row.progress, row.durationKnown);
	}

 static function detectMageConduit(heroDyn:Dynamic):Bool return ResourceCapabilities.current.conduits;

	// Thin public surface for domain-specific hook adapter classes.
	public static inline function hookHeroSkillUse(self:Dynamic, skill:Dynamic):Void onHeroSkillUse(self, skill);
	public static inline function hookHeroDamage(self:Dynamic, dmgObj:Dynamic):Void onHeroReceiveDamage(self, dmgObj);
	public static inline function hookInflictDamage(self:Dynamic, dmgObj:Dynamic):Void onInflictDamage(self, dmgObj);

	/** Two bound rows per emit site; hp/max previews only rebuild when the value moves. */
	#if solarflare_telemetry
	static var hpBinds:Map<String, HpBinds> = new Map();
	static var lastHpMilli:Int = -1;
	static var lastMaxHpMilli:Int = -1;
	#end

	static inline function ledgerHp(method:String, src:String, hp:Float, maxHp:Float, name:String, step:String, hook:String, payloadType:String, role:String):Void {
		#if solarflare_telemetry
		if (!solarflare.debug.ResolutionLedger.armed())
			return;
		var L = solarflare.debug.ResolutionLedger;
		var bindKey = method + "|" + src + "|" + name + "|" + step + "|" + hook;
		var b = hpBinds.get(bindKey);
		if (b == null) {
			b = new HpBinds();
			b.maxName = method == "typed" ? "get_maxHealth" : "maxHealth";
			hpBinds.set(bindKey, b);
		}
		if (L.bind(b.cur, "health.current", method, src, name, step, hook)) {
			var milli = Math.round(hp * 1000);
			var prev:String = null;
			if (milli != lastHpMilli) {
				lastHpMilli = milli;
				prev = Std.string(milli / 1000);
			}
			L.bump(b.cur, prev);
		}
		if (L.bind(b.max, "health.max", method, src, b.maxName, step, hook)) {
			var milli = Math.round(maxHp * 1000);
			var prev:String = null;
			if (milli != lastMaxHpMilli) {
				lastMaxHpMilli = milli;
				prev = Std.string(milli / 1000);
			}
			L.bump(b.max, prev);
		}
		#end
	}

	static inline function ledgerIdent(method:String, src:String, name:String, hook:String, payloadType:String, role:String):Void {
		#if solarflare_telemetry
		if (!solarflare.debug.ResolutionLedger.armed())
			return;
		solarflare.debug.ResolutionLedger.touch("identity.localHero", method, src, name, "bool", "true", "", hook);
		#end
	}

	static inline function ledgerNum(key:String, method:String, src:String, name:String, v:Float, payloadType:String, role:String):Void {
		#if solarflare_telemetry
		if (!solarflare.debug.ResolutionLedger.armed())
			return;
		solarflare.debug.ResolutionLedger.touch(key, method, src, name, "number", Std.string(Math.round(v * 1000) / 1000));
		#end
	}
}
