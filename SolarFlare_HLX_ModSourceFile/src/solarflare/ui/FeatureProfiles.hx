package solarflare.ui;

import imgui.ImGui;
import solarflare.HealthCache;
import solarflare.ui.ByteUtil;

/**
 * Observation-owned coordinator for a complete HUD profile and its geometry-only layout bank.
 * Native identity discovery stays in HealthHooks; the persistence policy is pure ProfileBank.
 */
class FeatureProfiles {
	public static inline var DEFAULT_KEY:String = "Default";

	public static var activeProfile:String="";
 public static var statusOwnerGen(get,never):Int;
 static function get_statusOwnerGen():Int return transition.generation;
 public static var transition(default,null)=new ProfileTransition();
 public static var bank:ProfileBank;
 public static var ready(get,never):Bool;
 static function get_ready():Bool return transition.ready;
 static var factory:Dynamic;
 static var owner:String="";
 static var nameBuf:hl.Bytes;
 public static var activeKey(get,never):String;
 static function get_activeKey():String return activeProfile;
 public static function activeName(domain:String=""):String return label(activeProfile);
 static function label(id:String):String {
  var p=bank==null || id==null ? null : bank.profiles.get(id); return p==null ? "Character unavailable" : p.name;
 }
 public static function captureFactory(cfg:ConfigPanel):Void {
  if(factory==null) factory=ProfileBank.copy(captureAll(cfg));
 }
 public static function init(cfg:ConfigPanel):Void {
  ensureBuffer(); captureFactory(cfg); if(bank==null) bank=new ProfileBank(factory);
 }
 public static function load(cfg:ConfigPanel,data:Dynamic,upgradeThemeDefault:Bool=false):Void {
  init(cfg); bank=new ProfileBank(factory); owner=""; transition=new ProfileTransition(transition.generation+1);
  var universal=Reflect.field(data,"universalProfiles");
  // Retain domain banks without mixing them with the outgoing/live configuration.
  if(universal==null) {
   var legacy=Reflect.field(data,"featureProfiles");
   if(legacy!=null && legacy.profiles!=null) universal=legacy;
   else if(legacy!=null && legacy.geaux!=null && legacy.geaux.profiles!=null) {
    var snapshots:Dynamic={};
    for(name in Reflect.fields(legacy.geaux.profiles)) Reflect.setField(snapshots,name,{geaux:ProfileBank.copy(Reflect.field(legacy.geaux.profiles,name))});
    universal={active:legacy.geaux.active,profiles:snapshots};
   }
  }
  var saved=captureAll(cfg);
  // Pure migration shares the same policy used by the preservation replay tests.
  bank.load(universal,saved,Reflect.field(data,"extraBarsCharacters"),data,HudChrome.viewportWidth,HudChrome.viewportHeight);
  if(upgradeThemeDefault) ProfileMigration.upgradeBankThemes(bank);
  activeProfile=bank.active;
 }
 public static function summary():String {
  if(bank==null) return "no bank";
  var d=[for(h in bank.defaults.keys()) h+"="+bank.defaults.get(h)];
  return "profiles="+bank.order.length+" owner="+owner+" active="+activeProfile+" ready="+ready+" gen="+statusOwnerGen+" defaults{"+d.join(",")+"}";
 }
 public static function storeCurrent(cfg:ConfigPanel,domain:String=""):Void {
  if(cfg!=null && ready && owner==currentCharacterUid()) bank.store(owner,captureAll(cfg));
 }
 public static function storeAll(cfg:ConfigPanel):Void storeCurrent(cfg);
 public static function dump(share:Bool=false,pruneRecovery:Bool=false):Dynamic return bank.dump(share,pruneRecovery);

	/**
	 * Profile Strip shared by the hub and every builder: selector, Save, and a More menu holding
	 * New / Copy / Delete and character assignment. Character details live on Profile hover.
	 */
	public static function drawToolbar(cfg:ConfigPanel, domain:String = "", id:String = "main"):Void {
		drawStrip(cfg, id, false);
	}

	/** Same strip for builder title rows; fixed-width selector, no chip line. */
	public static function drawInlineBar(cfg:ConfigPanel, id:String = "ab"):Void {
		drawStrip(cfg, id, true);
	}

	/** Set from the More menu, consumed outside the popup scope so the modal's ID stack matches. */
	static var openNewFor:String = "";
 static var openRenameFor:String="";
 static var duplicating=false;
 static var renameKey:String="";
 static var renameError:String="";
 static var renameDone=false;
 static var renamePending=false;
 static var renameButton:imgui.Structs.ImVec2;
 static var modalGeneration:Int=-1;

	static function drawStrip(cfg:ConfigPanel, id:String, compact:Bool):Void {
		if (cfg == null) return;
		ensureBuffer();
		var rowH:Single = 26;
		var gap:Single = 6;
		var saveW:Single = Math.max(56, ImGui.calcTextSize(Localization.text("Save")).x + 14);
		var moreW:Single = Math.max(60, ImGui.calcTextSize(Localization.text("More")).x + 14);
		var extraButtonWidth = saveW - 56 + moreW - 60;
		var uid = currentCharacterUid();
		var assigned = uid.length > 0 ? bank.defaults.get(uid) : null;
		var follows = assigned != null && assigned == activeProfile;
		var stripWidth = ImGui.getContentRegionAvail().x;
		var paired = stripWidth >= 640 + 2 * extraButtonWidth;

		ImGui.textDisabled(Localization.text("Profile"));
		if (ImGui.isItemHovered()) ImGui.setTooltip(ready
			? currentCharacterLabel() + " | Active: " + label(activeProfile) + " | Default: " + label(assigned) + " | Layout: " + cfg.uiLayouts.bank.active
			: HealthCache.identityReason);
		ImGui.sameLine(0, 8);
		var comboW:Single = (paired ? (stripWidth - 410) / 2 : stripWidth - 190) - extraButtonWidth;
		if (comboW > 210) comboW = 210;
		if (comboW < 80) comboW = 80;
		ImGui.setNextItemWidth(comboW);
		if (ImGui.beginCombo("##fp_select_" + id, label(activeProfile))) {
			for (key in bank.order) {
				var p=bank.profiles.get(key);
				var label = p.name + (p.ownerHeroId=="" ? "  (retained setup; copy)" : p.ownerHeroId!=uid ? "  (copy from hero "+p.ownerHeroId+")" : key == assigned ? "  (character default)" : "");
				if (ImGui.selectable(label + "##fp_opt_" + id + "_" + key, key == activeProfile)) {
					if (key != activeProfile)
						{ var chosen=key; UiActionQueue.custom(function() switchTo(cfg,chosen)); }
				}
			}
			ImGui.endCombo();
		}
		ImGui.sameLine(0, gap);
		if (UiChrome.ghostButton(Localization.label("Save##fp_save_" + id), ImGui.vec2(saveW, rowH)))
			UiActionQueue.custom(function() save(cfg));
		if (ImGui.isItemHovered()) ImGui.setTooltip(Loc.raw("Save profile") + " / " + label(activeProfile));
		ImGui.sameLine(0, gap);
		if (UiChrome.ghostButton(Localization.label("More##fp_more_" + id), ImGui.vec2(moreW, rowH)))
			ImGui.openPopup("##fp_more_pop_" + id);
		drawMoreMenu(cfg, id, uid, follows);
		if (paired) ImGui.sameLine(0, 18);
		cfg.uiLayouts.drawToolbar(cfg, id, comboW);
		if (!compact && !ready)
			ImGui.textWrapped(HealthCache.identityReason + ". Character HUD and saving suspended.");
		if (openNewFor == id) {
			openNewFor = "";
			ByteUtil.clearBytes(nameBuf, 49);
   modalGeneration=statusOwnerGen;
			ImGui.openPopup("New Universal Profile##fp_new_popup_" + id);
		}
		drawNewProfileModal(cfg, id);
  if(openRenameFor==id) {
   openRenameFor="";renameKey=activeProfile;renameError="";renameDone=false;renamePending=false;
   modalGeneration=statusOwnerGen;ByteUtil.fillBuf(nameBuf,49,duplicating ? "" : label(renameKey));
   ImGui.openPopup((duplicating ? "Duplicate Profile" : "Rename Profile")+"##fp_rename_popup_"+id);
  }
  drawRenameProfileModal(cfg,id);
  cfg.profileLayoutManager.draw(cfg,id);
	}

	static function drawMoreMenu(cfg:ConfigPanel, id:String, uid:String, follows:Bool):Void {
		if (!ImGui.beginPopup("##fp_more_pop_" + id))
			return;
		try {
			if (ImGui.menuItem(Localization.label("New profile...##fp_new_" + id))) {
				openNewFor = id;
				ImGui.closeCurrentPopup();
			}
			ImGui.beginDisabled(!ready || bank.profiles.get(activeProfile)==null || bank.profiles.get(activeProfile).ownerHeroId!=uid);
   var deleteClicked=false;var ownedFailure:Dynamic=null;
   try {
    if(ImGui.menuItem(Localization.label("Duplicate Profile##fp_copy_"+id))){duplicating=true;openRenameFor=id;ImGui.closeCurrentPopup();}
    if(ImGui.menuItem(Localization.label("Change name##fp_rename_"+id))){duplicating=false;openRenameFor=id;ImGui.closeCurrentPopup();}
    if(ImGui.menuItem(Localization.label("Manage profiles...##fp_manage_"+id))){cfg.profileLayoutManager.request(cfg,id,false);ImGui.closeCurrentPopup();}
    deleteClicked=ImGui.menuItem(Localization.label("Delete this profile##fp_del_"+id));
   }catch(e:Dynamic)ownedFailure=e;
			ImGui.endDisabled();
   if(ownedFailure!=null)throw ownedFailure;
			if (deleteClicked)
				{ var chosen=activeProfile; UiActionQueue.custom(function() delete(cfg,chosen)); }
			ImGui.separator();
			if (uid.length == 0) {
				ImGui.textDisabled(Localization.text("Character unavailable"));
			} else {
				if (!follows && ImGui.menuItem(Localization.label("Set as character default##fp_assign_" + id)))
					UiActionQueue.custom(function() assignCurrentCharacter(cfg));
    if(ImGui.menuItem(Localization.label("Reset character default##fp_unassign_"+id))) UiActionQueue.custom(function() unassignCurrentCharacter(cfg));
			}
		} catch (e:Dynamic) {
			ImGui.endPopup();
			throw e;
		}
		ImGui.endPopup();
	}

	static function drawNewProfileModal(cfg:ConfigPanel, id:String):Void {
		if (!ImGui.beginPopupModal("New Universal Profile##fp_new_popup_" + id, null, imgui.Enums.ImGuiWindowFlags.AlwaysAutoResize))
			return;
  if(!ready || modalGeneration!=statusOwnerGen) { ImGui.closeCurrentPopup(); ImGui.endPopup(); return; }
		try {
			UiChrome.heading("New Profile", 1.15);
			ImGui.spacing();
			ImGui.text("Enter profile name:");
			ImGui.inputText("##fp_name_" + id, nameBuf, 49);
			ImGui.spacing();
			UiLayout.inlinePair("##fp_modal_btns_" + id, function(w:Single) {
				if (UiChrome.accentButton("Create##fp_create_" + id, ImGui.vec2(w, 28))) {
					var requested = ByteUtil.readBytes(nameBuf, 49);
					if(normalizeName(requested).length>0 && ready) { UiActionQueue.custom(function() create(cfg,requested)); ImGui.closeCurrentPopup(); }
				}
			}, function(w:Single) {
				if (UiChrome.ghostButton(Localization.label("Cancel##fp_cancel_" + id), ImGui.vec2(w, 28)))
					ImGui.closeCurrentPopup();
			}, 8);
		} catch (e:Dynamic) {
			ImGui.endPopup();
			throw e;
		}
		ImGui.endPopup();
	}

 public static function save(cfg:ConfigPanel):Void {
  if(!ready) return; storeCurrent(cfg); SettingsStore.markDirty(); SettingsStore.saveNow();
 }
 static function drawRenameProfileModal(cfg:ConfigPanel,id:String):Void {
  if(!ImGui.beginPopupModal((duplicating ? "Duplicate Profile" : "Rename Profile")+"##fp_rename_popup_"+id,null,imgui.Enums.ImGuiWindowFlags.AlwaysAutoResize|imgui.Enums.ImGuiWindowFlags.NoDocking))return;
  var failure:Dynamic=null;
  try {
   if(!ready || modalGeneration!=statusOwnerGen || renameKey!=activeProfile || renameDone || (!renamePending && ImGui.isKeyPressed(imgui.Enums.ImGuiKey.Escape,false))){ImGui.closeCurrentPopup();}
   else {
    ImGui.setNextItemWidth(280);ImGui.inputText(Localization.label("Name##fp_rename_name_"+id),nameBuf,49);
    if(renameError!="")ImGui.textDisabled(renameError);
    ImGui.beginDisabled(renamePending);var error:Dynamic=null;
    try {
     if(UiChrome.ghostButton((duplicating ? "Duplicate" : "Rename")+"##fp_rename_apply_"+id,renameButton) && !renamePending){
      var key=renameKey,requested=ByteUtil.readBytes(nameBuf,49),generation=modalGeneration;
      var copyProfile=duplicating;
      renamePending=true;
      UiActionQueue.custom(function(){
       if(generation!=statusOwnerGen || key!=activeProfile || !renamePending)return;
       renameDone=copyProfile ? duplicateCurrent(cfg,key,requested,generation) : rename(cfg,key,requested,generation);
       renamePending=false;
       if(!renameDone)renameError="Use a unique name for this character.";
      });
     }
    }catch(e:Dynamic)error=e;
    ImGui.endDisabled();if(error!=null)throw error;
    ImGui.sameLine(0,8);if(UiChrome.ghostButton(Localization.label("Cancel##fp_rename_cancel_"+id),renameButton) && !renamePending)ImGui.closeCurrentPopup();
   }
  }catch(e:Dynamic)failure=e;
  ImGui.endPopup();if(failure!=null)throw failure;
 }
 public static function rename(cfg:ConfigPanel,key:String,requested:String,generation:Int=-1):Bool {
  if(!ready || cfg==null || (generation>=0 && generation!=statusOwnerGen))return false;
  if(!bank.rename(owner,key,requested))return false;
  SettingsStore.markDirty();return true;
 }
 public static function switchTo(cfg:ConfigPanel,key:String,automatic:Bool=false):Void {
  if(!ready || cfg==null) return;
  storeCurrent(cfg); ProfileTrace.note("profile","SELECT requested="+describe(key)+" hero="+owner); activeProfile=bank.select(owner,key); applyUniversal(cfg,activeProfile); SettingsStore.markDirty();
 }
 /** Identity is sampled before any configuration queue or module observer can run. */
 public static function observeCharacter(cfg:ConfigPanel):Void {
  var id=currentCharacterUid();
  var confirmed=id!="" && HealthCache.localHero!=null && HealthCache.identityConfirmed;
  if(!transition.begin(id,confirmed,HealthCache.statusOwnerGen,function(outgoing) bank.store(outgoing,captureAll(cfg)),function() { cfg.clearTransientState(); ImageDrop.disarm(); })) {
   if(transition.resumed) {
    HUDWidgetWindow.invalidateGeometry(); cfg.uiLayouts.requestReconcile();
    ProfileTrace.note("profile","RESUME hero="+id+" -> "+describe(activeProfile)+" (live profile/layout retained)");
    if(transition.captureWarning.length>0) {
     ProfileTrace.note("profile","Capture retry needed after same-owner resume: "+transition.captureWarning);
     SettingsStore.markDirty();
    }
   }
   return;
  }
  owner=id; activeProfile=bank.login(id);
  ProfileTrace.note("profile","LOGIN hero="+id+" -> "+describe(activeProfile)+" (default="+describe(bank.defaults.get(id))+")");
  applyUniversal(cfg,activeProfile); SettingsStore.markDirty();
 }
 public static function assignCurrentCharacter(cfg:ConfigPanel):Void {
  if(!ready) return; bank.setDefault(owner); ProfileTrace.note("profile","SET DEFAULT hero="+owner+" -> "+describe(bank.active)); SettingsStore.markDirty();
 }
 public static function unassignCurrentCharacter(cfg:ConfigPanel):Void {
  if(!ready) return; var reset=bank.resetDefault(owner); ProfileTrace.note("profile","RESET DEFAULT hero="+owner+" -> "+describe(reset)); SettingsStore.markDirty();
 }
 public static function create(cfg:ConfigPanel,requested:String):Bool {
  if(!ready || normalizeName(requested)=="") return false;
  storeCurrent(cfg); activeProfile=bank.create(owner,normalizeName(requested)); bank.active=activeProfile;
  applyUniversal(cfg,activeProfile); SettingsStore.markDirty(); return true;
 }
 static function duplicateCurrent(cfg:ConfigPanel,key:String,requested:String,generation:Int):Bool {
  if(!ready || cfg==null || generation!=statusOwnerGen || owner!=currentCharacterUid() || key!=activeProfile || !bank.canDuplicate(owner,key,requested)) return false;
  storeCurrent(cfg);
  var next=bank.duplicate(owner,key,requested);
  if(next=="")return false;
  activeProfile=next;
  applyUniversal(cfg,next); SettingsStore.markDirty(); return true;
 }
 public static function delete(cfg:ConfigPanel,key:String):Void {
  if(!ready) return; activeProfile=bank.remove(owner,key); applyUniversal(cfg,activeProfile); SettingsStore.markDirty();
 }

 /** Batch changes are validated before mutation; restore the HUD only if its active profile was removed. */
 public static function removeSelected(cfg:ConfigPanel,keys:Array<String>):Bool {
  if(!ready || cfg==null) return false;
  var previous=activeProfile;
  if(!bank.canRemoveMany(owner,keys)) return false;
  storeCurrent(cfg);
  bank.removeMany(owner,keys); activeProfile=bank.active;
  if(activeProfile!=previous) applyUniversal(cfg,activeProfile);
  SettingsStore.markDirty(); return true;
 }

	static function captureAll(cfg:ConfigPanel):Dynamic {
		if (cfg == null) return {};
		// Repair live geometry before any module copies it into the profile snapshot.
		var layouts=cfg.uiLayouts.dumpCurrent(cfg);
		return {
			geaux: {layout: SettingsStore.geauxDump(cfg.geaux)},
			barter: cfg.barter != null ? cfg.barter.dump() : {},
			statusBoard: cfg.statusBoard != null ? cfg.statusBoard.dump() : {},
			stacks: cfg.stacks != null ? cfg.stacks.dump() : {},
			auras: {config: SettingsStore.aurasDump(cfg.auras)},
			resources: captureResources(cfg),
			uiLayouts: layouts,
			theme: SettingsStore.currentTheme(),
   extraBars:cfg.extraBarsPrototype.model.dump(),extraBarsPlacement:cfg.extraBarsPrototype.dumpPlacement(),
   auxiliary:SettingsStore.captureProfileAuxiliary(cfg)
		};
	}

	static function captureResources(cfg:ConfigPanel):Dynamic {
		return {
			vitals: SettingsStore.vitalsDump(cfg.vitals),
			resourceTracker:SettingsStore.resourceTrackerDump(cfg),
			combo: SettingsStore.comboDump(cfg.combo),
			attackCombo: SettingsStore.attackComboDump(cfg.attackCombo),
			target: SettingsStore.targetDump(cfg.target),
			castBar: SettingsStore.castBarDump(cfg.castBar),
			chaincast: SettingsStore.chaincastDump(cfg.chaincast),
			conduit: SettingsStore.conduitDump(cfg.conduit),
			hemorrhage: cfg.archivedHemorrhage
		};
	}

	static function describe(id:String):String {
  var p=bank==null || id==null ? null : bank.profiles.get(id);
  return p==null ? "none" : id+"\""+p.name+"\" owner="+p.ownerHeroId+(p.sourceId!="" ? " copyOf="+p.sourceId : "");
 }

	static function applyUniversal(cfg:ConfigPanel, key:String):Void {
		ProfileTrace.note("profile","APPLY "+describe(key)+" snapshotKeys="+(bank.profiles.get(key)==null ? "MISSING" : Reflect.fields(bank.profiles.get(key).snapshot).join(",")));
		transition.restoring();
		if (cfg == null) return;
  cfg.clearTransientState(); cfg.extraBarsPrototype.clearTransientState();
  openNewFor="";openRenameFor="";renameKey="";renameError="";renameDone=false;renamePending=false; modalGeneration=-1; ImageDrop.disarm();
  if(cfg.geauxBuilder!=null) cfg.geauxBuilder.resetProfileState();
  if(cfg.auraBuilder!=null) cfg.auraBuilder.resetProfileState();
		var snap = bank.normalized(key);
		if (snap == null) return;
  // Reset schema defaults first, including fields omitted inside collection entries.
  applySnapshot(cfg,ProfileBank.copy(factory));
  applySnapshot(cfg,snap);
  transition.complete();
 }
 static function applySnapshot(cfg:ConfigPanel,snap:Dynamic):Void {
		if (cfg.barter != null) { cfg.barter.clearTransientState(); cfg.barter.builder.history.clear(); }

		// 1. Geaux Layout
		var geauxSnap = Reflect.field(snap, "geaux");
		if (geauxSnap != null) {
			SettingsStore.applyGeauxProfile(cfg.geaux, Reflect.field(geauxSnap, "layout"));
		}

		// 1b. BarTer (bars + chrome positions — per profile)
		var barterSnap = Reflect.field(snap, "barter");
		if (barterSnap != null && cfg.barter != null)
			cfg.barter.apply(barterSnap);

		if (cfg.stacks != null) cfg.stacks.apply(Reflect.field(snap,"stacks"));
		var statusBoardSnap = Reflect.field(snap, "statusBoard");
        if (statusBoardSnap != null && cfg.statusBoard != null) cfg.statusBoard.apply(statusBoardSnap);

        // 2. Auras
		var aurasSnap = Reflect.field(snap, "auras");
		if (aurasSnap != null) {
			SettingsStore.applyAurasProfile(cfg.auras, Reflect.field(aurasSnap, "config"));
		}

		// 3. Resources
		var resSnap = Reflect.field(snap, "resources");
		if (resSnap != null) {
			var tracker=Reflect.field(resSnap,"resourceTracker");
			cfg.dash.apply(tracker==null ? null : Reflect.field(tracker,"dash"));
			cfg.resourceArtwork.apply(tracker==null ? null : Reflect.field(tracker,"artwork"));
			SettingsStore.applyVitals(cfg.vitals, Reflect.field(resSnap, "vitals"));
			SettingsStore.applyCombo(cfg.combo, Reflect.field(resSnap, "combo"));
			SettingsStore.applyAttackCombo(cfg.attackCombo, Reflect.field(resSnap, "attackCombo"));
			SettingsStore.applyTarget(cfg.target, Reflect.field(resSnap, "target"));
			SettingsStore.applyCastBar(cfg.castBar, Reflect.field(resSnap, "castBar"));
			SettingsStore.applyChaincast(cfg.chaincast, Reflect.field(resSnap, "chaincast"));
			SettingsStore.applyConduit(cfg.conduit, Reflect.field(resSnap, "conduit"));
			cfg.archivedHemorrhage = Reflect.field(resSnap, "hemorrhage");
		}

  cfg.extraBarsPrototype.applyProfile(snap.extraBars,snap.extraBarsPlacement);
  SettingsStore.applyProfileAuxiliary(cfg,snap.auxiliary);
  HUDWidgetWindow.invalidateGeometry();
		cfg.uiLayouts.load(cfg,Reflect.field(snap,"uiLayouts"),HudLayoutModel.legacy(snap,HudChrome.viewportWidth,HudChrome.viewportHeight));

		solarflare.ObserveDemand.markStatusDemandDirty();
		// 4. Theme
		var themeSnap = Reflect.field(snap, "theme");
		if (themeSnap != null && Std.isOfType(themeSnap, String)) {
			SettingsStore.setActiveTheme(cast themeSnap);
		}
	}

	static function ensureBuffer():Void {
		if(renameButton==null)renameButton=ImGui.vec2(120,28);
		if (nameBuf == null) {
			nameBuf = new hl.Bytes(49);
			ByteUtil.clearBytes(nameBuf, 49);
		}
	}

	public static function normalizeName(v:Dynamic):String {
		if (v == null) return "";
		var s = StringTools.trim(Std.string(v));
		s = StringTools.replace(s, "\n", " ");
		s = StringTools.replace(s, "\r", "");
		if (s.length > 48) s = s.substr(0, 48);
		return s;
	}

 static function currentCharacterUid():String return ProfileBank.heroId(HealthCache.characterId);

	static function currentCharacterLabel():String {
		var name = HealthCache.heroName != null ? StringTools.trim(HealthCache.heroName) : "";
		return (name.length > 0 ? name : "Current character")+" ["+currentCharacterUid()+"]";
	}

}
