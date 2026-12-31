package solarflare.ui;

import solarflare.attackcombo.AttackComboConfig;
import solarflare.chaincast.Chaincast;
import solarflare.combo.Combo;
import solarflare.conduit.Conduit;
import solarflare.combatlog.CombatLogConfig;
import solarflare.castbar.CastBarConfig;
import solarflare.geaux.GeauxConfig;
import solarflare.geaux.GeauxBuilder;
import solarflare.getrifty.GetRifty;
import solarflare.lightsaber.Lightsaber;
import solarflare.loot.LootBrowser;
import solarflare.resourcetracker.ResourceTrackerBuilder;
import solarflare.target.TargetConfig;
import solarflare.ui.HudLaunchers;
import solarflare.ui.SettingsStore;
import solarflare.ui.ByteUtil;
import solarflare.ui.UiCol;
import solarflare.ui.UiActionQueue.UiActionKind;
import imgui.ImGui;
import imgui.Enums.ImGuiCond;
import imgui.Enums.ImGuiKey;
import imgui.ref.BoolRef;
import imgui.ref.FloatRef;

/**
 * F6 hub for SolarFlare: Auras, Geaux, Resource Tracker, Lightsaber, Combat Log, Theme.
 * GetRifty is opt-in via the hub sun button (opens settings; overlay stays hidden until enabled).
 * Local Time remains a hidden settings field for persistence.
 */
class ConfigPanel {
	static inline var HUB_LOGO:String = GameIcons.HUB_LOGO;
	static inline var HUB_LOGO_MAX_W:Single = 180;
	static inline var HUB_LOGO_ASPECT:Single = 526.0 / 1071.0;
	static inline var HUB_LOGO_U0:Single = 137.0 / 1400.0;
	static inline var HUB_LOGO_V0:Single = 156.0 / 900.0;
	static inline var HUB_LOGO_U1:Single = 1208.0 / 1400.0;
	static inline var HUB_LOGO_V1:Single = 682.0 / 900.0;
	static inline var TAB_RESOURCES:Int = 0;
	static inline var TAB_GEAUX:Int = 1;
	static inline var TAB_ATTACK:Int = 2;
	static inline var TAB_AURAS:Int = 3;
	/** Retired notebook tab id; saved selections map to Resources. */
	static inline var TAB_RETIRED_NOTEBOOK:Int = 4;
	static inline var TAB_LIGHTSABER:Int = 5;
	static inline var TAB_COMBAT_LOG:Int = 6;
	static inline var TAB_THEME:Int = 7;
	static inline var TAB_EXTRABARS:Int = 8;
	static inline var TAB_BARTER:Int = 9;
	/** Retired tab id. A saved hub tab of 10 is mapped to Resources (applyProfileUiTab). */
	static inline var TAB_NATIVE:Int = 10;
	static inline var TAB_STATUS:Int = 11;
	static inline var TAB_GETRIFTY:Int = 12;
	static inline var TAB_SETTINGS:Int = 13;
	static inline var TAB_UTILITIES:Int = 14;
	static inline var TAB_NATIVE_UI:Int = 15;
	static inline var TAB_LOOT:Int = 16;
	static inline var TAB_STACKS:Int = 17;
	static inline var TAB_LFG:Int = 19;
	static inline var TAB_CRAFT:Int = 20;
	static inline var TAB_WORLD_MAP:Int = 21;
	public var open:BoolRef;
	public var vitals:VitalsConfig;
	public var uiPack:UiPackConfig;
	public var nativeHide:NativeHideConfig;
	public var hideMove:HideMoveConfig;
	public var barter:solarflare.barter.BarTer;
	public var statusBoard:solarflare.statusboard.StatusBoard;
	public var stacks:solarflare.stacks.Stacks;
	public var geaux:GeauxConfig;
	public var getRifty:GetRiftyConfig;
	public var combo:ComboConfig;
	public var chaincast:ChaincastConfig;
	public var conduit:ConduitConfig;
	/** Inert legacy settings; archived feature code is outside the active source tree. */
	public var archivedHemorrhage:Dynamic = null;
	public var combatLog:CombatLogConfig;
	public var target:TargetConfig;
	public var castBar:CastBarConfig;
	public var lootBrowser:LootBrowser;
	public var craftHelper = new solarflare.craft.CraftHelper();
	public final quickMenu = new solarflare.quickmenu.QuickMenuWindow();
	public var lfg:solarflare.lfg.LfgWindow;
	public var launchers:HudLaunchers;
	public var auras:solarflare.aura.AuraConfig;
	public var lightsaber:LightsaberConfig;
	public var resourceTracker:ResourceTrackerBuilder;
	public var dash=new solarflare.resourcetracker.DashTracker();
	public var resourceArtwork=new solarflare.resourcetracker.ResourceArtwork();
	public var geauxBuilder:GeauxBuilder;
	public var auraBuilder:solarflare.aura.AuraBuilder;
	public var extraBarsPrototype:solarflare.extrabars.ExtraBars;
	public var attackCombo:AttackComboConfig;
	public var hubChrome:HudChrome;
	public var hubW:FloatRef;
	public var hubH:FloatRef;
	public var hubSizeDirty = true;
	public var rememberHubLayout = new BoolRef(true);
	public var uiLayouts=new UiLayouts();
 public var profileLayoutManager=new ProfileLayoutManager();
	public var preventCtrlFullscreen=new BoolRef(false);
	/** Clicks on open SolarFlare windows stay off the game's own UI (needs the sfcursor.hdll that ships with this build). */
	public var blockClickThrough=new BoolRef(false);
	var lastHubX:Float = Math.NaN;
	var lastHubY:Float = Math.NaN;

	public var dbgMetrics:BoolRef;
	public var dbgLog:BoolRef;

	var showSaber:BoolRef;
	var showGetRifty:BoolRef;
	var showHp:BoolRef;
	var showRage:BoolRef;
	var showMana:BoolRef;
	var showPrayers:BoolRef;
	var showCombo:BoolRef;
	var showAttack:BoolRef;
	var showTarget:BoolRef;
	var showCastBar:BoolRef;
	var showChain:BoolRef;
	var showConduit:BoolRef;
	var showF6Btn:BoolRef;
	var toggleCooldownUntil:Float = 0;
	var activeHubTab:Int = TAB_RESOURCES;
	/** Session-only: hub collapsed to a narrow module rail while builders are in use. */
	var railed:Bool = false;
	var railExpandedW:Float = 0;
	var railExpandedH:Float = 0;
	var hubWinH:Float = 0;
	static inline var HUB_TITLE:String = "SolarFlare###SolarFlare.Hub";
	static inline var RAIL_W:Float = 340;
	var savedHubOpen:Bool = false;
	var savedResourceBuilderOpen:Bool = false;
	var savedGeauxBuilderOpen:Bool = false;
	var savedAuraBuilderOpen:Bool = false;
	var resumeHubAfterCamera:Bool = false;
	/** Central registry of interactive tool open refs (camera close). */
	var interactiveOpenRefs:Array<BoolRef> = [];

	public function new() {
		open = new BoolRef(false);
		hubW = new FloatRef(720);
		hubH = new FloatRef(820);
		dbgMetrics = new BoolRef(false);
		dbgLog = new BoolRef(false);
		showSaber = new BoolRef(false);
		showGetRifty = new BoolRef(false);
		showHp = new BoolRef(false);
		showRage = new BoolRef(false);
		showMana = new BoolRef(false);
		showPrayers = new BoolRef(false);
		showCombo = new BoolRef(false);
		showAttack = new BoolRef(false);
		showTarget = new BoolRef(false);
		showCastBar = new BoolRef(false);
		showChain = new BoolRef(false);
		showConduit = new BoolRef(false);
		showF6Btn = new BoolRef(false);
		ThemePalette.init();
		vitals = new VitalsConfig();
		uiPack = new UiPackConfig();
		nativeHide = new NativeHideConfig();
		hideMove = new HideMoveConfig();
		barter = new solarflare.barter.BarTer();
		barter.host = this;
		statusBoard = new solarflare.statusboard.StatusBoard();
		stacks = new solarflare.stacks.Stacks(this);
		geaux = new GeauxConfig();
		getRifty = new GetRiftyConfig();
		combo = new ComboConfig();
		chaincast = new ChaincastConfig();
		conduit = new ConduitConfig();
		combatLog = new CombatLogConfig();
		target = new TargetConfig();
		castBar = new CastBarConfig();
		lootBrowser = new LootBrowser();
		lfg = new solarflare.lfg.LfgWindow();
		lfg.openLoot=function(){lootBrowser.open.set(true);};
		launchers = new HudLaunchers();
		auras = new solarflare.aura.AuraConfig();
		lightsaber = new LightsaberConfig();
		resourceTracker = new ResourceTrackerBuilder(this);
		geauxBuilder = new GeauxBuilder(geaux, this);
		auraBuilder = new solarflare.aura.AuraBuilder(auras, this);
		extraBarsPrototype = new solarflare.extrabars.ExtraBars(this);
		attackCombo = new AttackComboConfig();
		hubChrome = new HudChrome(40, 80);
		// Fresh installs leave gameplay and the native HUD alone. F6 opens the hub.
		vitals.hpHidden.set(true);
		vitals.rageHidden.set(true);
		vitals.manaHidden.set(true);
		vitals.prayersHidden.set(true);
		combo.hidden.set(true);
		attackCombo.hidden.set(true);
		target.hidden.set(true);
		castBar.hidden.set(true);
		chaincast.hidden.set(true);
		conduit.hidden.set(true);
		geaux.enabled.set(false);
		auras.enabled.set(false);
		lightsaber.hidden.set(true);
		lightsaber.dpsHidden.set(true);
		getRifty.hidden.set(true);
		combatLog.hidden.set(true);
		if (launchers != null) {
			if (launchers.f6 != null) launchers.f6.hidden.set(true);
			if (launchers.f7 != null) launchers.f7.hidden.set(true);
		}
		rebuildInteractiveRegistry();
		SettingsStore.bind(this);
  // Seed migration from the actual client extent; this does not call ImGui before its first frame.
  try { var window=hxd.Window.getInstance(); if(window!=null) HudChrome.observeViewport(window.get_width(),window.get_height()); } catch(_:Dynamic) {}
		SettingsStore.load(this);
		// Preserve the resource tracker's saved visibility; only retire legacy aura trackers.
		if (showCombo != null)
			showCombo.set(false);
		if (auras != null)
			auras.disableUnanchoredComboTrackers();
		// Personal HP: fixed screen coords above Geaux (not world-projected).
		if (vitals != null && geaux != null)
			vitals.anchorHpAboveGeaux(geaux);
		FeatureProfiles.init(this);
		UiActionQueue.bind(this);
		quickMenu.bind(this);
	}

	function rebuildInteractiveRegistry():Void {
		interactiveOpenRefs = [];
		registerInteractive(open);
		registerInteractive(quickMenu.open);
		registerInteractive(lootBrowser.monsterMap.open);
		registerInteractive(dbgMetrics);
		registerInteractive(dbgLog);
		registerInteractive(solarflare.debug.DebugSystem.open);
		#if solarflare_telemetry
		registerInteractive(solarflare.debug.PayloadProbe.enabled);
		registerInteractive(solarflare.debug.ResolutionLedger.enabled);
		#end
		if (resourceTracker != null) registerInteractive(resourceTracker.open);
		if (geauxBuilder != null) registerInteractive(geauxBuilder.open);
		if (auraBuilder != null) { registerInteractive(auraBuilder.open); registerInteractive(auraBuilder.canvasEditor.open); }
		if (stacks != null) registerInteractive(stacks.open);
		if (extraBarsPrototype != null) registerInteractive(extraBarsPrototype.open);
		if (barter != null && barter.config != null) registerInteractive(barter.config.open);
		if (lootBrowser != null) registerInteractive(lootBrowser.open);
		if (lfg != null) registerInteractive(lfg.open);
		if (vitals != null) registerInteractive(vitals.open);
		if (geaux != null) registerInteractive(geaux.open);
		if (combo != null) registerInteractive(combo.open);
		if (chaincast != null) {
			registerInteractive(chaincast.open);
			for (m in chaincast.modules.all) registerInteractive(m.open);
		}
		if (conduit != null) registerInteractive(conduit.open);
		if (target != null) registerInteractive(target.open);
		if (castBar != null) registerInteractive(castBar.open);
		if (attackCombo != null) registerInteractive(attackCombo.open);
		if (lightsaber != null) {
			
			registerInteractive(lightsaber.showLog);
		}
	}

	function registerInteractive(ref:BoolRef):Void {
		if (ref != null)
			interactiveOpenRefs.push(ref);
	}

	/** Close every independently retained editor. Explicit closes do not auto-resume. */
	public function closeInteractiveWindows():Void {
		resumeHubAfterCamera = false;
		closeInteractiveWindowsImpl();
	}

	/** Camera mode closes interactive windows to free the view. */
	public function suspendForCamera():Void {
		resumeHubAfterCamera = false;
		closeInteractiveWindowsImpl();
	}

	/** Transitions out of camera lock never auto-pop the F6 hub (F6 toggle is explicit only). */
	public function resumeAfterCamera():Void {
		resumeHubAfterCamera = false;
	}

	function closeInteractiveWindowsImpl():Void {
		// Craft Helper follows editor lifetime without owning the entire game window.
		var changed = craftHelper.open.get();
		craftHelper.open.set(false);
		for (ref in interactiveOpenRefs) {
			if (ref != null && ref.get()) {
				ref.set(false);
				changed = true;
			}
		}
		clearTransientState();
		if (changed) SettingsStore.markDirty();
	}

	/**
	 * Drops drags, text focus and armed confirmations in every tool but leaves windows open. Used when the cursor
	 * goes away because the game lost or regained focus (alt-tab) rather than because the player locked it.
	 */
	public function clearTransientState():Void {
		if (geauxBuilder != null)
			geauxBuilder.clearTransientState();
		if (auraBuilder != null)
			auraBuilder.clearTransientState();
		if (extraBarsPrototype != null) extraBarsPrototype.clearTransientState();
		if (stacks != null) stacks.clearTransientState();
		if (lootBrowser != null) lootBrowser.clearTransientState();
		if (lfg != null) lfg.clearTransientState();
		if (barter != null) barter.clearTransientState();
		if (chaincast != null) chaincast.modules.clearTransientState();
		uiLayouts.clearTransientState();
  profileLayoutManager.clearTransientState();
	}

	/**
	 * Engine key codes, resolved once.
	 *
	 * `hxd.Key.F6` is a GameLib proxy read: a native companion lookup plus a
	 * Reflect.field on every access. Cache these off the polling path.
	 */
	static var f6Code:Int = -1;
	static var f7Code:Int = -1;
	var quickToggleUntil:Float = 0;
	static var f12Code:Int = -1;

	static function ensureHotkeyCodes():Void {
		if (f6Code >= 0)
			return;
		try {
			f6Code = hxd.Key.F6;
			f12Code = hxd.Key.F12;
		} catch (_:Dynamic) {
			f6Code = 0;
			f12Code = 0;
		}
		try f7Code = hxd.Key.F7 catch (_:Dynamic) f7Code = 0;
	}

	/** Hub, Quick Menu and debug toggles polled from draw(). */
	public function pollToggle():Void {
		if(lfg!=null)lfg.pollHotkey();
		var now = 0.0;
		try
			now = haxe.Timer.stamp()
		catch (_:Dynamic)
			now = Date.now().getTime() / 1000.0;
		ensureHotkeyCodes();
		if (now >= quickToggleUntil) {
			var quickHit = false;
			try quickHit = f7Code > 0 && hxd.Key.isPressed(f7Code) catch (_:Dynamic) {}
			if (!quickHit)
				try quickHit = ImGui.isKeyPressed(ImGuiKey.F7, false) catch (_:Dynamic) {}
			if (quickHit) {
				quickMenu.open.set(!quickMenu.open.get() || quickMenu.editing);
				quickMenu.editing = false;
				quickToggleUntil = now + 0.25;
			}
		}
		if (now < toggleCooldownUntil)
			return;

		var hit = false;
		try
			hit = f6Code > 0 && hxd.Key.isPressed(f6Code)
		catch (_:Dynamic) {}
		if (!hit) {
			try
				hit = ImGui.isKeyPressed(ImGuiKey.F6, false)
			catch (_:Dynamic) {}
		}
		if (hit) {
			open.set(!open.get());
			SettingsStore.markDirtyDeferred();
			toggleCooldownUntil = now + 0.25;
		}

		var hitF12 = false;
		try
			hitF12 = f12Code > 0 && hxd.Key.isPressed(f12Code)
		catch (_:Dynamic) {}
		if (!hitF12) {
			try
				hitF12 = ImGui.isKeyPressed(ImGuiKey.F12, false)
			catch (_:Dynamic) {}
		}
		if (hitF12) {
			solarflare.debug.DebugSystem.toggle();
		}

		pollHideAll(now);
	}

	/**
	 * Hide All blackout key. Polled next to F6/F12 so it works during plain HUD play,
	 * with no editor open and no keyboard capture.
	 */
	function pollHideAll(now:Float):Void {
		// A numpad digit is a character while a field has focus; never steal it.
		try {
			if (ImGui.isAnyItemActive())
				return;
		} catch (_:Dynamic) {}

		var hit = false;
		var code = solarflare.ui.HideAllBind.code();
		if (code > 0) {
			try
				hit = hxd.Key.isPressed(code)
			catch (_:Dynamic) {}
		}
		// Middle click is only honoured with a free cursor: during camera look it
		// belongs to Farever, and the player is not reaching for an NPC anyway.
		if (!hit && solarflare.ui.HideAllBind.middleMouse.get() && CursorCaptureFix.cursorFree) {
			try
				hit = ImGui.isMouseClicked(imgui.Enums.ImGuiMouseButton.Middle, false)
			catch (_:Dynamic) {}
		}
		if (!hit)
			return;

		var next = !solarflare.ui.HudSuppress.hideAll.get();
		solarflare.ui.HudSuppress.hideAll.set(next);
		toggleCooldownUntil = now + 0.25;
		try
			ToastManager.info(next ? "SolarFlare HUD hidden" : "SolarFlare HUD shown")
		catch (_:Dynamic) {}
	}

	public function anyInteractiveOpen():Bool return craftHelper.open.get() || wantsFullCapture();

	/** Only the hub and ordinary editors request exclusive game input. */
	public function wantsFullCapture():Bool {
		for (ref in interactiveOpenRefs)
			if (ref != null && ref.get())
				return true;
		return false;
	}

	public function anyBarVisible():Bool {
		return vitals != null && (!vitals.xpHidden.get() || !vitals.partyHidden.get() || vitals.anyBarVisible());
	}

	public function draw():Void {
		if (dbgMetrics.get())
			ImGui.showMetricsWindow(dbgMetrics);
		if (dbgLog.get())
			ImGui.showDebugLogWindow(dbgLog);

		pollHubDismissKeys();
		pollToolShortcuts();

		if (open.get()) {
			ImGui.setNextWindowSizeConstraints(ImGui.vec2(520, 600), ImGui.vec2(1920, 1200));
			EditorWindow.drawMenuWindow("SolarFlare###SolarFlare.Hub", open,
				Math.max(720, hubW.get()), Math.max(820, hubH.get()), function() {
				var pos = ImGui.getWindowPos();
				var size = ImGui.getWindowSize();
				hubWinH = size.y;
				if (!railed && rememberHubLayout.get() && (pos.x != lastHubX || pos.y != lastHubY
					|| size.x != hubW.get() || size.y != hubH.get())) {
					lastHubX = pos.x;
					lastHubY = pos.y;
					hubW.set(size.x);
					hubH.set(size.y);
					SettingsStore.markDirty();
				}
				drawHubMenuBar();
				if (railed) {
					drawHubRail();
					return;
				}
				drawHubLogo();
				// One profile strip for every module tab; builders show the same strip.
				FeatureProfiles.drawToolbar(this, "hub", "hub");
				ImGui.separator();
				drawModuleTabs();
				ImGui.separator();
				HudChrome.safeChild("##hub_active_settings", ImGui.vec2(0, 0), 0, drawActiveModule,
					imgui.Enums.ImGuiChildFlags.Borders | imgui.Enums.ImGuiChildFlags.AutoResizeY | imgui.Enums.ImGuiChildFlags.AlwaysUseWindowPadding);
			}, false, rememberHubLayout.get());
		}
		if (resourceTracker != null)
			UiScope.guard("Resource Tracker", resourceTracker.draw);
		if (geauxBuilder != null)
			UiScope.guard("Geaux Builder", geauxBuilder.draw);
		if (auraBuilder != null)
			{ UiScope.guard("Aura Builder", auraBuilder.draw); UiScope.guard("Canvas Editor", auraBuilder.canvasEditor.draw); }
		if (extraBarsPrototype != null)
			UiScope.guard("ExtraBars", extraBarsPrototype.draw);
		if (stacks != null) UiScope.guard("StacksBuilder", stacks.builder.draw);
		trackProfileWindowState();
		if (target != null)
			UiScope.guard("Target Frame", target.draw);
		if (castBar != null)
			UiScope.guard("Player Cast Bar", castBar.draw);
		if (lootBrowser != null)
			UiScope.guard("Loot Browser", lootBrowser.draw);
		UiScope.guard("World Map", lootBrowser.monsterMap.draw);
		if (lfg != null) UiScope.guard("LFG", lfg.draw);
		UiScope.guard("Craft Helper", craftHelper.draw);
		UiScope.guard("Quick Menu", quickMenu.draw);
		
	}

	function drawHubMenuBar():Void {
		if (!ImGui.beginMenuBar())
			return;
		if (ImGui.beginMenu(Localization.label("Open"))) {
			if (ImGui.menuItem(Loc.id("Quick Menu", "hub_quick_menu"), "F7")) {
				quickMenu.editing = false;
				quickMenu.open.set(true);
			}
			if (ImGui.menuItem(Loc.id("Edit Quick Menu", "hub_edit_quick_menu")))
				quickMenu.showEditor();
			if (ImGui.menuItem(Localization.label("Aura Builder"), "F6"))
				auraBuilder.open.set(true);
			quickMenu.offerQuickAdd("open.auras");
			if (ImGui.menuItem(Localization.label("Geaux Builder")))
				geauxBuilder.open.set(true);
			quickMenu.offerQuickAdd("open.geaux");
			if (ImGui.menuItem("ExtraBars"))
				extraBarsPrototype.open.set(true);
			quickMenu.offerQuickAdd("open.extra");
			if (ImGui.menuItem("BarTer"))
				if (barter != null) barter.config.open.set(true);
			quickMenu.offerQuickAdd("open.barter");
			if (ImGui.menuItem(Localization.label("Stacks"))) stacks.open.set(true);
			quickMenu.offerQuickAdd("open.stacks");
			if (ImGui.menuItem(Localization.label("Status Board")))
				showHubTab("status");
			quickMenu.offerQuickAdd("hub.11");
			if (ImGui.menuItem(Localization.label("Resource Tracker")))
				resourceTracker.open.set(true);
			quickMenu.offerQuickAdd("open.resources");
			if (ImGui.menuItem(Localization.label("Player Cast Bar")))
				castBar.open.set(true);
			quickMenu.offerQuickAdd("resource.castbar");
			if (ImGui.menuItem(Localization.label("Loot Browser")))
				lootBrowser.open.set(true);
			quickMenu.offerQuickAdd("open.loot");
			if (ImGui.menuItem(Loc.id("World Map", "hub_open_monster_map"))) lootBrowser.monsterMap.show();
			quickMenu.offerQuickAdd("open.monsterMap");
			if (ImGui.menuItem("LFG")) lfg.open.set(true);
			quickMenu.offerQuickAdd("open.lfg");
			if (ImGui.menuItem(Localization.label("Craft Helper"))) craftHelper.show();
			quickMenu.offerQuickAdd("open.craft");
			if (ImGui.menuItem("Lightsaber"))
				{ activeHubTab = TAB_LIGHTSABER; setRail(false); open.set(true); }
			quickMenu.offerQuickAdd("hub.5");
			if (ImGui.menuItem("GetRifty"))
				showHubTab("getrifty");
			quickMenu.offerQuickAdd("hub.12");
			ImGui.endMenu();
		}
		if (ImGui.beginMenu(Localization.label("File"))) {
			if (ImGui.menuItem(Localization.label("Save"), "Ctrl+S"))
				UiActionQueue.save();
			quickMenu.offerQuickAdd("settings.save");
			if (ImGui.menuItem(Localization.label("Reset Dock Layout")))
				UiActionQueue.enqueue(UiActionKind.ResetDockLayout);
			quickMenu.offerQuickAdd("settings.resetDock");
			ImGui.separator();
			if (ImGui.menuItem(Localization.label("Hub Settings")))
				showHubTab("settings");
			quickMenu.offerQuickAdd("hub.13");
			ImGui.endMenu();
		}
		ImGui.endMenuBar();
	}

	function pollToolShortcuts():Void {
		// Keyboard ownership follows interactive tools, not cursorFree.
		if (!anyInteractiveOpen())
			return;
		try {
			var ctrl = ImGui.isKeyDown(ImGuiKey.LeftCtrl) || ImGui.isKeyDown(ImGuiKey.RightCtrl);
			if (ctrl && ImGui.isKeyPressed(ImGuiKey.S, false))
				UiActionQueue.save();
		} catch (_:Dynamic) {}
	}

	/** Close hub on Escape only — never letter keys (typing must not dismiss). */
	function pollHubDismissKeys():Void {
		if (!open.get())
			return;
		try {
			// isAnyItemActive alone misses a text field that holds keyboard focus
			// without being in an active edit this frame; Escape there would throw
			// away what was typed. Both signals have to be clear.
			var typing = false;
			try
				typing = ImGui.isAnyItemActive() || ImGui.isAnyItemFocused()
			catch (_:Dynamic) {}
			if (typing)
				return;
			if (ImGui.isKeyPressed(ImGuiKey.Escape, false))
				open.set(false);
		} catch (_:Dynamic) {}
	}

	function drawHubLogo():Void {
		var avail = ImGui.getContentRegionAvail();
		if (avail == null || avail.x < 40)
			return;
		var w:Single = avail.x < HUB_LOGO_MAX_W ? avail.x : HUB_LOGO_MAX_W;
		var h:Single = w * HUB_LOGO_ASPECT;
		var startX = ImGui.getCursorPosX();
		var startY = ImGui.getCursorPosY();
		ImGui.setCursorPosX(startX + (avail.x - w) * 0.5);

		if (!GameIcons.imageKeyUv(HUB_LOGO, w, h, HUB_LOGO_U0, HUB_LOGO_V0, HUB_LOGO_U1, HUB_LOGO_V1))
			ImGui.dummy(ImGui.vec2(w, h));

		var label = Loc.id("Edit Quick Menu", "hub_quick_builder");
		var buttonW:Single = Math.min(avail.x, Math.max(164, ImGui.calcTextSize(Loc.raw("Edit Quick Menu")).x + 28));
		var buttonH:Single = Math.max(34, ImGui.getFrameHeight());
		if ((avail.x - w) * 0.5 >= buttonW + 10 && h >= buttonH)
			ImGui.setCursorPosY(startY + h - buttonH);
		ImGui.setCursorPosX(startX + avail.x - buttonW);
		if (UiChrome.navButton(label, quickMenu.open.get() && quickMenu.editing, ImGui.vec2(buttonW, buttonH)))
			quickMenu.showEditor();
		if (ImGui.isItemHovered()) ImGui.setTooltip(Loc.raw("Quick Menu") + "  [F7]");
	}

	static var NAV_GROUP_NAMES:Array<String> = ["Display", "Automation", "Tools"];
	static var NAV_GROUPS:Array<Array<Int>> = [
		[TAB_RESOURCES, TAB_GEAUX, TAB_BARTER, TAB_EXTRABARS, TAB_ATTACK, TAB_STATUS, TAB_STACKS, TAB_NATIVE_UI],
		[TAB_AURAS, TAB_COMBAT_LOG],
		[TAB_WORLD_MAP, TAB_LOOT, TAB_CRAFT, TAB_LFG, TAB_LIGHTSABER, TAB_THEME, TAB_GETRIFTY, TAB_UTILITIES, TAB_SETTINGS]
	];

	static function tabLabel(id:Int):String {
		return switch (id) {
			case TAB_RESOURCES: "Resources";
			case TAB_GEAUX: "Geaux";
			case TAB_ATTACK: "Attack Combo";
			case TAB_AURAS: "Auras";
			case TAB_LIGHTSABER: "Lightsaber";
			case TAB_COMBAT_LOG: "Combat Log";
			case TAB_THEME: "Theme";
			case TAB_EXTRABARS: "ExtraBars";
			case TAB_BARTER: "BarTer";
			case TAB_GETRIFTY: "GetRifty";
			case TAB_UTILITIES: "Utilities";
			case TAB_NATIVE_UI: "Native UI";
			case TAB_LOOT: "Loot Browser";
			case TAB_WORLD_MAP: "World Map";
			case TAB_STACKS: "Stacks";
			case TAB_LFG: "LFG";
			case TAB_CRAFT: "Craft Helper";
			case TAB_SETTINGS: "Hub Settings";
			default: "Status Board";
		}
	}

	/** 1 = module overlay on, 0 = off, -1 = no simple on/off flag. */
	function tabState(id:Int):Int {
		switch (id) {
			case TAB_GEAUX:
				return geaux != null ? (geaux.enabled.get() ? 1 : 0) : -1;
			case TAB_ATTACK:
				return attackCombo != null ? (attackCombo.hidden.get() ? 0 : 1) : -1;
			case TAB_AURAS:
				return auras != null ? (auras.enabled.get() ? 1 : 0) : -1;
			case TAB_LIGHTSABER:
				return lightsaber != null ? (lightsaber.meterWanted() ? 1 : 0) : -1;
			case TAB_STACKS:
				if (stacks != null) for(t in stacks.config.trackers) if(t.enabled && !t.hidden) return 1;
				return 0;
			case TAB_STATUS:
				return statusBoard != null ? (statusBoard.config.hidden.get() ? 0 : 1) : -1;
			case TAB_GETRIFTY:
				return getRifty != null ? (getRifty.hidden.get() ? 0 : 1) : -1;
			default:
				return -1;
		}
	}

	/** Grouped module navigation: Display / Automation / Tools, with an on-dot per module. */
	function drawModuleTabs():Void {
		var available = ImGui.getContentRegionAvail().x;
		var minWidth:Single = 120;
		for (group in NAV_GROUPS)
			for (id in group)
				minWidth = Math.max(minWidth, ImGui.calcTextSize(Localization.text(tabLabel(id))).x + 26);
		var columns = UiLayout.columnCount(available, minWidth, 4, 8);
		for (g in 0...NAV_GROUPS.length) {
			var ids = NAV_GROUPS[g];
			var total = ids.length;
			ImGui.textDisabled(Localization.text(NAV_GROUP_NAMES[g]));
			if (g == 0) {
				ImGui.sameLine(0, 0);
				ImGui.setCursorPosX(ImGui.getCursorPosX() + Math.max(0, available - 190));
				if (UiChrome.ghostButton(Localization.label("Collapse##hub_rail_toggle"), ImGui.vec2(80, 22)))
					setRail(true);
			}
			var start = 0;
			var row = 0;
			while (start < total) {
				var rowCount = (total - start) < columns ? (total - start) : columns;
				var rowStart = start;
				UiLayout.inlineSplit("##hub_nav_" + g + "_" + row, columns, function(cell:Int, width:Single) {
					var index = rowStart + cell;
					if (index >= total) return;
					var id = ids[index];
					if (moduleTab(tabLabel(id), id, width))
						onModuleChosen(id);
				}, 8);
				start += rowCount;
				row++;
			}
			UiChrome.gap(UiChrome.SP_S);
		}
	}

	/** Selecting a module also opens the editors that are their own window. */
	function onModuleChosen(id:Int):Void {
		if (id == TAB_WORLD_MAP) lootBrowser.monsterMap.show();
		if (id == TAB_LOOT) lootBrowser.open.set(true);
		if (id == TAB_LFG) lfg.open.set(true);
		if (id == TAB_CRAFT) craftHelper.show();
		if (id == TAB_EXTRABARS) extraBarsPrototype.open.set(true);
		if (id == TAB_STACKS && stacks != null) stacks.open.set(true);
		if (id == TAB_BARTER && barter != null) barter.config.open.set(true);
	}

	/** Open the hub on a module's settings page (used by overlay context menus and the Open menu). */
	public function showHubTab(which:String):Void {
		var id = switch (which) {
			case "status": TAB_STATUS;
			case "stacks": TAB_STACKS;
			case "getrifty": TAB_GETRIFTY;
			case "settings": TAB_SETTINGS;
			case "utilities": TAB_UTILITIES;
			case "nativeui": TAB_NATIVE_UI;
			default: -1;
		};
		if (id >= 0) openQuickSection(id);
	}

	function moduleTab(label:String, id:Int, width:Single):Bool {
		var selected = activeHubTab == id;
		var clicked = UiChrome.navButton(Localization.text(label) + "###hub_tab_" + id, selected, ImGui.vec2(width, 32));
		quickMenu.offerQuickAdd("hub." + id, true);
		var state = tabState(id);
		if (state >= 0) {
			// Status dot (theme accent when on, hollow when off) in the chip's top-right corner.
			var max = ImGui.getItemRectMax();
			var min = ImGui.getItemRectMin();
			var dl = ImGui.getWindowDrawList();
			var theme = ThemePalette.current();
			var center = ImGui.vec2(max.x - 9, min.y + 9);
			if (state == 1)
				ImGui.ImDrawList_AddCircleFilled(dl, center, 3.5, ImGui.colorConvertFloat4ToU32(theme.accent), 12);
			else
				ImGui.ImDrawList_AddCircle(dl, center, 3.5, ImGui.colorConvertFloat4ToU32(theme.border), 12, 1.25);
		}
		if (clicked) {
			activeHubTab = id;
			SettingsStore.markDirty();
			return true;
		}
		return false;
	}

	/** Narrow window: profile strip plus one button per module; editors open as their own windows. */
	function setRail(on:Bool):Void {
		if (on == railed) return;
		if (on) {
			railExpandedW = Math.max(720, hubW.get());
			railExpandedH = Math.max(820, hubH.get());
			ToolWindow.requestSize(HUB_TITLE, RAIL_W, Math.max(420, Math.min(hubWinH, 760)), true);
		} else {
			ToolWindow.requestSize(HUB_TITLE, railExpandedW, railExpandedH, false);
		}
		railed = on;
	}

	function drawHubRail():Void {
		if (UiChrome.ghostButton(Localization.label("Expand hub##hub_rail_toggle"), ImGui.vec2(140, 28)))
			setRail(false);
		FeatureProfiles.drawInlineBar(this, "hub_rail");
		ImGui.separator();
		for (g in 0...NAV_GROUPS.length) {
			ImGui.textDisabled(Localization.text(NAV_GROUP_NAMES[g]));
			var ids = NAV_GROUPS[g];
			for (i in 0...ids.length) {
				var id = ids[i];
				if (moduleTab(tabLabel(id), id, ImGui.getContentRegionAvail().x)) {
					onModuleChosen(id);
					openModuleWindow(id);
				}
			}
			UiChrome.gap(UiChrome.SP_S);
		}
	}

	/** Rail click: open the module's own window if it has one, otherwise bring the hub back. */
	function openModuleWindow(id:Int):Void {
		switch (id) {
			case TAB_RESOURCES: if (resourceTracker != null) resourceTracker.open.set(true);
			case TAB_GEAUX: if (geauxBuilder != null) geauxBuilder.open.set(true);
			case TAB_AURAS: if (auraBuilder != null) auraBuilder.open.set(true);
			case TAB_LIGHTSABER: activeHubTab = id; setRail(false);
			case TAB_ATTACK: if (resourceTracker != null) resourceTracker.openFor("attack");
			case TAB_WORLD_MAP | TAB_LOOT | TAB_CRAFT | TAB_EXTRABARS | TAB_BARTER | TAB_STACKS:
			case TAB_LFG: lfg.open.set(true);
			default: setRail(false);
		}
	}

	/** Module card header: title band, status line and one right-aligned primary action. */
	function drawModuleHeader(title:String, status:String, openLabel:String, id:String, ?quickAction:String):Bool {
		UiChrome.sectionHeader(Localization.text(title));
		var startX = ImGui.getCursorPosX();
		var avail = ImGui.getContentRegionAvail().x;
		var btnW:Single = 168;
		var y = ImGui.getCursorPosY();
		ImGui.setCursorPosY(y + 5);
		if (ImGui.calcTextSize(status).x + btnW + 8 <= avail) {
			ImGui.textDisabled(status);
			ImGui.sameLine(0, 0);
			ImGui.setCursorPosY(y);
		} else {
			ImGui.textWrapped(status);
		}
		ImGui.setCursorPosX(startX + Math.max(0, avail - btnW));
		var clicked = UiChrome.accentButton(Localization.text(openLabel) + "###" + id, ImGui.vec2(btnW, 30));
		if (quickAction != null) quickMenu.offerQuickAdd(quickAction);
		UiChrome.gap(UiChrome.SP_S);
		return clicked;
	}

	/**
	 * Shared basics for overlay modules: visibility plus lock/transparent chrome in one grid,
	 * so every module tab opens with the same two rows.
	 */
	function drawOverlayBasics(id:String, hidden:BoolRef, chrome:HudChrome):Void {
		UiLayout.propertyGrid("##hub_basics_" + id, function() {
			if (hidden != null) {
				UiLayout.propertyRow(Localization.text("Overlay"), function() {
					if (UiChrome.showingTile("##hub_show_" + id, Localization.text("Showing"), hidden, 140, 28))
						SettingsStore.markDirty();
					quickMenu.offerQuickAdd("show." + id);
				});
			}
			if (chrome != null) {
				UiLayout.propertyRow(Localization.text("Window"), function() {
					UiLayout.inlinePair("##hub_chrome_" + id,
						function(w:Single) {
							if (UiChrome.toggleTileRef("##hub_lock_" + id, Localization.text("Lock"), chrome.locked, w, 28))
								SettingsStore.markDirty();
						quickMenu.offerQuickAdd("lock." + id);
						},
						function(w:Single) {
							if (UiChrome.toggleTileRef("##hub_trans_" + id, Localization.text("Transparent"), chrome.transparent, w, 28))
								SettingsStore.markDirty();
						quickMenu.offerQuickAdd("transparent." + id);
						});
				}, Localization.text("Unlock to drag the overlay; resize it from the bottom-right grip."));
				chrome.drawPositionRow("hub_pos_" + id);
			}
		});
	}

	public static function quickSections():Array<{id:Int, label:String}> {
		return [for (group in NAV_GROUPS) for (id in group) {id:id, label:tabLabel(id)}];
	}

	public function openQuickSection(id:Int):Void {
		open.set(true);
		activeHubTab = id;
		if (railed) setRail(false);
		SettingsStore.markDirty();
	}

	function drawActiveModule():Void {
		drawQuickSection(activeHubTab);
	}

	/** Share the actual F6 controls without changing the Hub's active page. */
	public function drawQuickSection(id:Int):Void {
		switch (id) {
			case TAB_GEAUX:
				drawGeauxHubSummary();
			case TAB_ATTACK:
				if (drawModuleHeader("Attack Combo", Localization.text(attackCombo.hidden.get() ? "Overlay hidden" : "Overlay shown"), "Open settings", "tab_attack_open", "resource.attack"))
					resourceTracker.openFor("attack");
				UiHints.noteWrapped(Localization.text("Weapon attack-chain overlay."));
				drawOverlayBasics("attack", attackCombo.hidden, attackCombo.chrome);
			case TAB_AURAS:
				drawAurasModule();
			case TAB_LIGHTSABER:
				ImGui.separatorText("Lightsaber");
				lightsaber.drawEditorContents();
			case TAB_COMBAT_LOG:
				UiHints.noteWrapped(Localization.text("Skill and status starts. Optional damage includes direct hits from your hero only."));
				combatLog.drawEditorContents();
			case TAB_EXTRABARS:
				drawExtraBarsModule();
			case TAB_STACKS:
				if (stacks != null && drawModuleHeader("Stacks", Localization.format("{count} tracker(s)", ["count" => Std.string(stacks.config.trackers.length)]), "Open builder", "stacks_open", "open.stacks")) stacks.open.set(true);
			case TAB_STATUS:
				if (statusBoard != null)
					statusBoard.drawContents();
			case TAB_BARTER:
				if (barter != null) {
					barter.config.drawHubSummary();
					quickMenu.offerQuickAdd("open.barter");
				}
			case TAB_THEME:
				ThemePalette.drawThemeEditorPane();
			case TAB_GETRIFTY:
				if (getRifty != null) {
					UiChrome.sectionHeader("GetRifty");
					getRifty.drawContents();
				}
			case TAB_UTILITIES:
				drawUtilities();
			case TAB_NATIVE_UI:
				NativeUiPanel.draw(nativeHide);
			case TAB_WORLD_MAP:
				if (drawModuleHeader("World Map", "Siagarta", "Open map", "tab_world_map", "open.monsterMap"))
					lootBrowser.monsterMap.show();
				UiHints.noteWrapped(Loc.raw("Select a zone to browse monsters and possible loot."));
			case TAB_LOOT:
				if (drawModuleHeader("Loot Browser", Localization.format("{tables} loot tables / {items} items", [
					"tables" => Std.string(solarflare.cdb.LootCatalog.tables.length),
					"items" => Std.string(solarflare.cdb.LootCatalog.items.length)
				]), "Open browser", "tab_loot_open", "open.loot"))
					lootBrowser.open.set(true);
				UiHints.noteWrapped(Localization.text("Search every CDB loot table and item, with thumbnails, drop chances and which units use each table."));
			case TAB_CRAFT:
				if (drawModuleHeader("Craft Helper", Localization.text("Recipe plans, inventory and material sources"), "Open helper", "tab_craft_open", "open.craft"))
					craftHelper.show();
				craftHelper.drawSettings();
			case TAB_LFG:
				if (drawModuleHeader("LFG", Localization.text("Local chat watcher, friends and party actions"), "Open LFG", "tab_lfg_open", "open.lfg")) lfg.open.set(true);
				UiHints.noteWrapped(Localization.text("Watch ordinary game chat and show recently advertised groups in a compact ten-minute overlay."));
			case TAB_SETTINGS:
				drawHubSettings();
			default:
				if (drawModuleHeader("Resources", Localization.text("Tracking bars and overlay flags"), "Open builder", "tab_rt_open", "open.resources"))
					resourceTracker.open.set(true);
				drawResourceToggleGrid();
		}
	}

	function drawAurasModule():Void {
		if (drawModuleHeader("Auras", Localization.format("{count} aura(s) / {state}", [
			"count" => Std.string(auras.auras.length),
			"state" => Localization.text(auras.enabled.get() ? "Enabled" : "Disabled")
		]), "Open builder", "tab_aura_open", "open.auras"))
			auraBuilder.open.set(true);
		UiLayout.propertyGrid("##tab_aura_system", function() {
			UiLayout.propertyRow(Localization.text("Aura system"), function() {
				if (UiChrome.toggleTileRef("##tab_aura_show", Localization.text("Enabled"), auras.enabled, 140, 28))
					SettingsStore.markDirty();
				quickMenu.offerQuickAdd("auras.enabled");
			}, Localization.text("Enable the aura system, then open the builder to create auras."));
		});
		UiChrome.subHeader(Localization.text("Aura Sets"));
		auraBuilder.drawSetSwitches("auras");
		UiChrome.subHeader(Localization.text("Status countdowns"));
		UiLayout.propertyGrid("##tab_aura_countdown", function() {
			UiLayout.propertyRow(Localization.text("Every status"), function() {
				if (ImGui.checkbox("##tab_aura_cd_all", auras.countdownAll))
					SettingsStore.markDirty();
				quickMenu.offerQuickAdd("auras.countdown");
			}, Localization.text("Draws remaining seconds on any aura with a known duration, not just short buffs."));
			UiLayout.propertyRow(Localization.text("Only under"), function() {
				if (ImGui.sliderFloat("##tab_aura_cd_max", auras.countdownAutoMax, 0, 300, "%.0f s (0 = no limit)"))
					SettingsStore.markDirty();
				quickMenu.offerQuickAdd("auras.duration");
			});
			UiLayout.propertyRow(Localization.text("Text size"), function() {
				if (ImGui.sliderFloat("##tab_aura_cd_scale", auras.countdownScale, 0.5, 3, "%.2fx"))
					SettingsStore.markDirty();
				quickMenu.offerQuickAdd("auras.scale");
			});
		});
		UiChrome.subHeader(Localization.text("Timers window"));
		UiLayout.propertyGrid("##tab_aura_timerboard", function() {
			UiLayout.propertyRow(Localization.text("Hide window"), function() {
				if (ImGui.checkbox("##tab_aura_tb_hide", auras.timerBoardHidden))
					SettingsStore.markDirty();
				quickMenu.offerQuickAdd("auras.timers");
			});
			UiLayout.propertyRow(Localization.text("Max rows"), function() {
				if (ImGui.sliderInt("##tab_aura_tb_max", auras.timerBoardMax, 1, 20))
					SettingsStore.markDirty();
				quickMenu.offerQuickAdd("auras.rows");
			});
			UiLayout.propertyRow(Localization.text("Row height"), function() {
				if (ImGui.sliderFloat("##tab_aura_tb_row", auras.timerBoardRowH, 16, 64, "%.0f px"))
					SettingsStore.markDirty();
				quickMenu.offerQuickAdd("auras.height");
			});
			auras.timerBoardChrome.drawPositionRow("tab_aura_tb_pos");
		});
	}

	/** Read-only roll call of the configured bars; editing stays in the ExtraBars window. */
	function drawExtraBarsModule():Void {
		var cfg = extraBarsPrototype.model;
		if (drawModuleHeader("ExtraBars", Localization.format("{count} bar(s) configured", ["count" => Std.string(cfg.bars.length)]), "Open editor", "extra_open", "open.extra"))
			extraBarsPrototype.open.set(true);
		UiHints.noteWrapped(Localization.text("Consumable bars and the optional Spark Cube tracker. Settings are remembered across all characters and gear builds."));
		UiLayout.propertyGrid("##hub_extra_bars", function() {
			for (bar in cfg.bars) {
				UiLayout.propertyRow(bar.name, function() {
					var state = !bar.enabled ? "off" : (bar.hidden ? "hidden" : "active");
					ImGui.text(Localization.format("{count} slots, {columns} x {rows} - {state}", [
						"count" => Std.string(bar.slotCount),
						"columns" => Std.string(bar.columns),
						"rows" => Std.string(bar.rows),
						"state" => Localization.text(state)
					]));
				});
			}
			UiLayout.propertyRow("Spark Cube", function() {
				ImGui.text(Localization.text(cfg.sparkEnabled ? "Tracker on" : "Tracker off"));
			});
		});
	}

	/** Hub-wide options that used to sit under every tab as collapsing headers. */
	function drawHubSettings():Void {
		UiChrome.sectionHeader(Localization.text("Hub Settings"));
		UiLayout.propertyGrid("##hub_language_settings", function() {
			UiLayout.propertyRow(Localization.text("Language"), function() {
				var selected = UiLayout.stringCombo("hub_language", Localization.language, Localization.languages, LanguageFonts.name);
				if (selected != null && Localization.setLanguage(selected))
					SettingsStore.markPresentationDirty();
				if (!LanguageFonts.hasLocale(Localization.language))
					ImGui.textWrapped("The shared ImGui font is missing characters for this language.");
			});
			UiLayout.propertyRow(Localization.text("Game names"), function() {
				ImGui.textWrapped(Localization.text(solarflare.cdb.UserCdbNames.status));
				if (ImGui.smallButton(Localization.label("Reload CDB##hub_reload_cdb")))
					solarflare.cdb.UserCdbNames.requestReload();
			}, Localization.text("Place data.cdb in the cdb folder next to solarflare.hl."));
		});
		UiChrome.subHeader(Localization.text("MENU launcher"));
		UiLayout.propertyGrid("##hub_show_props", function() {
			if (launchers != null) {
				UiLayout.propertyRow(Localization.text("MENU button"), function() {
					visCheck(Localization.label("Show##hub_f6b"), launchers.f6.hidden, showF6Btn);
				});
				UiLayout.propertyRow(Localization.text("MENU size"), function() {
					if (ImGui.sliderFloat("##hub_f6s", launchers.f6.size, HudLaunchers.F6_MIN, HudLaunchers.F6_MAX, "%.0f")) {
						launchers.f6.sizeDirty = true;
						SettingsStore.markDirty();
					}
				});
				UiLayout.propertyRow(Localization.text("MENU chrome"), function() {
					UiLayout.inlinePair(
						"##hub_f6_chrome",
						function(w:Single) {
							if (UiChrome.toggleTileRef("##hub_f6_lock", Localization.text("Lock"), launchers.f6.chrome.locked, w, 28))
								SettingsStore.markDirty();
						},
						function(w:Single) {
							if (UiChrome.toggleTileRef("##hub_f6_trans", Localization.text("Transparent"), launchers.f6.chrome.transparent, w, 28))
								SettingsStore.markDirty();
						}
					);
				}, Localization.text("Unlock MENU, then drag its sun icon; click to collapse/expand. Resize from the bottom-right grip."));
				launchers.f6.chrome.drawPositionRow("hub_f6_pos");
			}
		});

		UiChrome.subHeader(Localization.text("Workspace and docking"));
		UiLayout.propertyGrid("##hub_workspace_props", function() {
			UiLayout.propertyRow(Localization.text("Geometry"), function() {
				if (ImGui.checkbox(Localization.label("Remember F6 position/size##hub_remember"), rememberHubLayout))
					SettingsStore.markDirty();
			});
			UiLayout.propertyRow(Localization.text("Help text"), function() {
				UiHints.drawToggle("hub_show_hints");
			}, Localization.text("Shows a short sentence under options in the builders. Off by default."));
			UiLayout.propertyRow(Localization.text("Mode"), function() {
				ImGui.text(Localization.text(DockingHelper.isWindowDocked() ? "Docked into another window" : "Floating windows"));
			}, Localization.text("Drag one tool window onto another to tab or split. No screen-edge dock anchors."));
			UiLayout.propertyRow(Localization.text("Layout"), function() {
				UiLayout.inlinePair(
					"##hub_dock_actions",
					function(w:Single) {
						if (ImGui.button(Localization.label("Save Docking##sf_save_dock"), ImGui.vec2(w, 26)))
							UiActionQueue.save();
					},
					function(w:Single) {
						if (ImGui.button(Localization.label("Reset Docking##sf_reset_dock"), ImGui.vec2(w, 26)))
							UiActionQueue.enqueue(UiActionKind.ResetDockLayout);
					}
				);
			});
		});

		UiChrome.subHeader(Localization.text("Diagnostics"));
		var tools:Array<{label:String, ref:BoolRef}> = [
			{label: "Perf monitor", ref: solarflare.ui.PerformanceMonitor.open},
			{label: "Metrics", ref: dbgMetrics},
			{label: "Debug log", ref: dbgLog}
		];
		#if solarflare_telemetry
		tools.push({label: "Payload probe", ref: solarflare.debug.PayloadProbe.enabled});
		#end
		UiLayout.propertyGrid("##hub_debug_props", function() {
			UiLayout.propertyRow(Localization.text("Windows"), function() {
				UiLayout.inlineSplit("##hub_debug_windows", tools.length, function(i:Int, w:Single) {
					if (UiChrome.toggleTileRef("##sf_dbg_" + i, Localization.text(tools[i].label), tools[i].ref, w, 28))
						SettingsStore.markDirty();
				}, 6);
			});
			#if solarflare_telemetry
			UiLayout.propertyRow("Ledger", function() {
				ImGui.checkbox("Resolution ledger##sf_ledger", solarflare.debug.ResolutionLedger.enabled);
			}, "Panel open is session-only. Recording never auto-starts. JSONL: hlx/mods/solarflare/logs/");
			#end
		});
		#if solarflare_telemetry
		if (solarflare.debug.FieldWalkLog.lastPath.length > 0)
			ImGui.textDisabled(solarflare.debug.FieldWalkLog.lastPath);
		if (ImGui.smallButton("Copy FieldWalk log path##sf_fwlog"))
			UiActionQueue.copyText(solarflare.debug.FieldWalkLog.lastPath, "FieldWalk path copied");
		#end
	}

	function drawResourceToggleGrid():Void {
		UiChrome.subHeader(Localization.text("Tracking Bars"));
		var v = vitals;
		var items:Array<{id:String, label:String, hidden:BoolRef}> = [];
		if (v != null) items.push({id: "xp", label: "XP Bar", hidden: v.xpHidden});
		if (v != null) items.push({id: "party", label: "Party Frames", hidden: v.partyHidden});
		if (v != null) items.push({id: "health", label: "Health Bar", hidden: v.hpHidden});
		if (v != null) items.push({id: "rage", label: "Rage Bar", hidden: v.rageHidden});
		if (v != null) items.push({id: "mana", label: "Mana/Spark", hidden: v.manaHidden});
		if (v != null) items.push({id: "prayers", label: "Prayers", hidden: v.prayersHidden});
		if (combo != null) items.push({id: "combo", label: "Rogue Combo Points", hidden: combo.hidden});
		if (attackCombo != null) items.push({id: "attack", label: "Combo Tracker", hidden: attackCombo.hidden});
		if (chaincast != null) items.push({id: "chaincast", label: "Chaincast", hidden: chaincast.hidden});
		if (conduit != null) items.push({id: "conduit", label: "Conduits", hidden: conduit.hidden});
		if (target != null) items.push({id: "target", label: "Target Frame", hidden: target.hidden});
		if (castBar != null) items.push({id: "castbar", label: "Player Cast Bar", hidden: castBar.hidden});
		items.push({id:"dash",label:"Dash / Recharge",hidden:dash.hidden});
		if (statusBoard != null) items.push({id: "statuses", label: "Status Board", hidden: statusBoard.config.hidden});

		var avail = ImGui.getContentRegionAvail().x;
		var cols = UiLayout.columnCount(avail, 120, 3, 4);
		var start = 0;
		while (start < items.length) {
			var remaining = items.length - start;
			var rowCount = remaining < cols ? remaining : cols;
			var rowStart = start;
			UiLayout.inlineSplit("##hub_res_row_" + Std.int(start / cols), rowCount, function(col:Int, w:Single) {
				var item = items[rowStart + col];
				if (item != null && item.hidden != null) {
					if (UiChrome.showingTile("##res_" + item.id, Localization.text(item.label), item.hidden, w, 32)) {
						SettingsStore.markDirty();
						if (item.id == "statuses")
							solarflare.ObserveDemand.markAuraStatusDirty();
					}
					quickMenu.offerQuickAdd("show." + item.id);
				}
			}, 6);
			start += rowCount;
		}
	}

	/** Utilities: switches that apply across every overlay. Settings are remembered across characters. */
	function drawUtilities():Void {
		UiChrome.sectionHeader(Localization.text("Utilities"));
		UiHints.noteWrapped(Localization.text("Quality-of-life switches that apply to all SolarFlare overlays."));
		UiChrome.subHeader(Localization.text("Hide All"));
		solarflare.ui.UtilitiesPanel.drawHideAll();
		UiChrome.subHeader(Localization.text("Auto-hide on game windows"));
		solarflare.ui.UtilitiesPanel.drawAutoHide();
		UiChrome.subHeader(Localization.text("Native UI"));
		solarflare.ui.UtilitiesPanel.drawNativeBottomBar(nativeHide);
		if (ImGui.collapsingHeader(Localization.label("Individual native elements##util_native_more"))) NativeUiPanel.drawElements(nativeHide,"utilities");
		UiChrome.subHeader(Localization.text("Combat recording"));
		UtilitiesPanel.drawCombatRecording(auraBuilder.openCombatLogsWindow);
		UiChrome.subHeader(Localization.text("Alignment grid"));
		AlignmentGrid.drawSettings("utilities");
		UiChrome.subHeader(Localization.text("Fullscreen shortcut"));
		UtilitiesPanel.drawFullscreenShortcut(preventCtrlFullscreen);
		UiChrome.subHeader(Localization.text("Window clicks"));
		UtilitiesPanel.drawClickThrough(blockClickThrough);
		UiChrome.subHeader(Localization.text("Live API files"));
		UtilitiesPanel.drawLiveApiExport();
	}

	function drawGeauxHubSummary():Void {
		if (drawModuleHeader("Geaux", Localization.text(geaux.enabled.get() ? "Grid visible" : "Grid hidden"), "Open builder", "tab_geaux_open", "open.geaux"))
			geauxBuilder.open.set(true);
		UiHints.noteWrapped(Localization.text("TellMeWhen-style floating cooldown grid (not the skill action bar; use BarTer for that)."));
		UiLayout.propertyGrid("##hub_geaux_properties", function() {
			UiLayout.propertyRow(Localization.text("Visible"), function() {
				if (UiChrome.toggleTileRef("##tab_geaux_show", Localization.text("Visible"), geaux.enabled, 108, 28)) {
					geaux.sizeDirty = true;
					if (geaux.chrome != null)
						geaux.chrome.posDirty = true;
					SettingsStore.markDirty();
				}
				quickMenu.offerQuickAdd("show.geaux");
			});
			UiLayout.propertyRow(Loc.raw("Weapons"), function() {
				if (ImGui.checkbox(Loc.id("Remember weapon cells", "hub_geaux_weapons"), geaux.rememberWeapons))
					geaux.weaponModeChanged();
				quickMenu.offerQuickAdd("geaux.rememberWeapons");
			}, Loc.raw("Assign each weapon skill once. Clear Slot forgets all weapons in that cell."));
			if (geaux.chrome != null) {
				UiLayout.propertyRow(Localization.text("Window"), function() {
					UiLayout.inlinePair("##hub_geaux_window_pair",
						function(w:Single) {
							if (UiChrome.toggleTileRef("##tab_geaux_lock", Localization.text("Lock"), geaux.chrome.locked, w, 28))
								SettingsStore.markDirty();
						quickMenu.offerQuickAdd("lock.geaux");
						},
						function(w:Single) {
							if (UiChrome.toggleTileRef("##tab_geaux_trans", Localization.text("Transparent"), geaux.chrome.transparent, w, 28))
								SettingsStore.markDirty();
						quickMenu.offerQuickAdd("transparent.geaux");
						});
				});
				geaux.chrome.drawPositionRow("hub_geaux_pos");
			}
		});
	}

	public function profileUiTab():Int return activeHubTab;
	public function statusSettingsOpen():Bool return open.get() && activeHubTab == TAB_STATUS;
	public function applyProfileUiTab(value:Int):Void {
		// 18 belonged to the removed build tool; retain the other modules' IDs.
		if (value == TAB_NATIVE || value == TAB_RETIRED_NOTEBOOK || value == 18)
			activeHubTab = TAB_RESOURCES;
		else if (value >= TAB_RESOURCES && value <= TAB_WORLD_MAP)
			activeHubTab = value;
	}

	function trackProfileWindowState():Void {
		var r = resourceTracker != null && resourceTracker.open.get();
		var g = geauxBuilder != null && geauxBuilder.open.get();
		var a = auraBuilder != null && auraBuilder.open.get();
		if (savedHubOpen != open.get() || savedResourceBuilderOpen != r || savedGeauxBuilderOpen != g || savedAuraBuilderOpen != a)
			SettingsStore.markDirtyDeferred();
		savedHubOpen = open.get(); savedResourceBuilderOpen = r; savedGeauxBuilderOpen = g; savedAuraBuilderOpen = a;
	}

	function visCheck(label:String, hidden:BoolRef, shown:BoolRef):Void {
		if (hidden == null || shown == null)
			return;
		shown.set(!hidden.get());
		if (ImGui.checkbox(label, shown)) {
			hidden.set(!shown.get());
			SettingsStore.markDirty();
		}
	}

	function resourceQuickRow(label:String, id:String, hidden:BoolRef, chrome:HudChrome,
			secondaryLabel:String = null, secondary:BoolRef = null):Void {
		ImGui.spacing();
		UiChrome.subHeader(label);
		UiLayout.propertyGrid("##hub_rt_quick_" + id, function() {
			UiLayout.propertyRow(Localization.text("Window"), function() {
				var avail:Single = ImGui.getContentRegionAvail().x;
				var colW:Single = (avail - 12) / 3;
				if (UiChrome.showingTile("##hub_rt_show_" + id, Localization.text("Showing"), hidden, colW, 28))
					SettingsStore.markDirty();
				ImGui.sameLine(0, 6);
				if (chrome != null && UiChrome.toggleTileRef("##hub_rt_lock_" + id, Localization.text("Lock"), chrome.locked, colW, 28))
					SettingsStore.markDirty();
				ImGui.sameLine(0, 6);
				if (chrome != null && UiChrome.toggleTileRef("##hub_rt_trans_" + id, Localization.text("Transparent"), chrome.transparent, colW, 28))
					SettingsStore.markDirty();
			});
			if (secondary != null) {
				UiLayout.propertyRow(secondaryLabel != null ? secondaryLabel : "Feature", function() {
					if (UiChrome.toggleTileRef("##hub_rt_secondary_" + id, Localization.text("Enabled"), secondary, 108, 28))
						SettingsStore.markDirty();
				}, "Displays the target's active cast directly beneath its health bar.");
			}
		});
		if (ImGui.button(Localization.label("Settings##hub_rt_settings_" + id), ImGui.vec2(140, 26)))
			resourceTracker.openFor(StringTools.startsWith(id, "tab_") ? id.substr(4) : id);
		ImGui.separator();
	}

	static function bytesToString(bytes:hl.Bytes, cap:Int):String {
		return ByteUtil.readBytes(bytes, cap);
	}

	static function clearBytes(bytes:hl.Bytes, cap:Int):Void ByteUtil.clearBytes(bytes, cap);
}
