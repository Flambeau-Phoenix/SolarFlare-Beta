package solarflare;

import solarflare.chaincast.Chaincast;
import solarflare.attackcombo.AttackComboCache;
import solarflare.attackcombo.AttackComboArt;
import solarflare.attackcombo.AttackComboOverlay;
import solarflare.combo.Combo;
import solarflare.conduit.Conduit;
import solarflare.combatlog.CombatLogCache;
import solarflare.combatlog.CombatLogOverlay;
import solarflare.castbar.PlayerCastOverlay;
import solarflare.geaux.GeauxBar;
import solarflare.geaux.GeauxCache;
import solarflare.getrifty.GetRifty;
import solarflare.lightsaber.Lightsaber;
import solarflare.preview.VitalsRenderer;
import solarflare.resourcetracker.GroupRenderer;
import solarflare.resourcetracker.GroupVitals;
import solarflare.target.TargetOverlay;
import solarflare.ui.ConfigPanel;
import solarflare.ui.CursorCaptureFix;
import solarflare.ui.GameIcons;
import solarflare.ui.HudChrome;
import solarflare.ui.VitalsConfig;
import imgui.ImGui;
import imgui.Enums.ImGuiCol;
import imgui.Enums.ImGuiCond;
import imgui.Enums.ImGuiStyleVar;
import solarflare.ui.HudFade;
import solarflare.ui.HudEditing;
import imgui.Enums.ImGuiWindowFlags;
import imgui.Theme;

#if solarflare_telemetry
import solarflare.debug.PayloadProbe;
import solarflare.debug.PayloadProbeOverlay;
import solarflare.debug.ResolutionLedger;
import solarflare.debug.ResolutionLedgerOverlay;
#end
import solarflare.HealthCache;

/**
 * SolarFlare panel: Resource Tracker vitals, Geaux, Auras, Lightsaber.
 * observe() = Layer 1 cache tick; draw() = Layer 2 ImGui from snaps only.
 * GetRifty overlay draws only when the user unhides it (opt-in).
 */
class SolarFlarePanel {
	static inline var VITALS_FLAGS:Int = ImGuiWindowFlags.NoTitleBar | ImGuiWindowFlags.NoCollapse
		| ImGuiWindowFlags.NoScrollbar | ImGuiWindowFlags.NoScrollWithMouse
		| ImGuiWindowFlags.NoDocking | ImGuiWindowFlags.NoSavedSettings;
	static inline var BAR_GAP:Single = 4;

	var config:ConfigPanel;
	var geauxBar:GeauxBar;
	var comboOverlay:ComboOverlay;
	var chaincastOverlay:ChaincastOverlay;
	var conduitOverlay:ConduitOverlay;
	var attackComboOverlay:AttackComboOverlay;
	var combatLogOverlay:CombatLogOverlay;
	var targetOverlay:TargetOverlay;
	var playerCastOverlay:PlayerCastOverlay;
	var launchers:solarflare.ui.HudLaunchers;
	var auraOverlay:solarflare.aura.AuraOverlay;
	var lightsaber:LightsaberOverlay;
	var getRiftyOverlay:GetRiftyOverlay;
	#if solarflare_telemetry
	var payloadProbe:PayloadProbeOverlay;
	var resolutionLedger:ResolutionLedgerOverlay;
	#end
	var vitalsTheme:Theme;
	/** Persistent VitalSnap pool — reused every frame (DRAW-002). */
	var snapHp:VitalSnap;
	var snapRage:VitalSnap;
	var snapMana:VitalSnap;
	/** Per-kind vitals callbacks and bound draw methods, created once (zero per-frame closures). */
	var resourceBodyFns:Array<imgui.Structs.ImVec2->Void> = [];
	var resourceHideFns:Array<Void->Void> = [];
	var resourceResizeFns:Array<Single->Single->Void> = [];
	var openResourceTrackerFn:Void->Void;
	var openXpFn:Void->Void;
	var openPartyFn:Void->Void;
	var drawVitalsFn:Void->Void;
	var drawOverlaysFn:Void->Void;

	public function new() {
		snapHp = new VitalSnap();
		snapRage = new VitalSnap();
		snapMana = new VitalSnap();
		for (kind in 0...6) {
			var k = kind;
			resourceBodyFns.push(function(size) drawResourceBody(k, size));
			resourceHideFns.push(function() hideResource(k));
			resourceResizeFns.push(function(newW:Single, newH:Single) resizeResource(k, newW, newH));
		}
		openResourceTrackerFn = function() { config.resourceTracker.open.set(true); };
		openXpFn = function() config.resourceTracker.openFor("xp");
		openPartyFn = function() config.resourceTracker.openFor("party");
		drawVitalsFn = drawVitals;
		drawOverlaysFn = drawOverlays;
		config = new ConfigPanel();
		solarflare.ui.UiActionQueue.bind(config);
		geauxBar = new GeauxBar();
		comboOverlay = new ComboOverlay();
		chaincastOverlay = new ChaincastOverlay();
		conduitOverlay = new ConduitOverlay();
		attackComboOverlay = new AttackComboOverlay();
		combatLogOverlay = new CombatLogOverlay();
		targetOverlay = new TargetOverlay();
		playerCastOverlay = new PlayerCastOverlay();
		launchers = config.launchers;
		config.dash.openBuilder=function() config.resourceTracker.openFor("dash");
		auraOverlay = new solarflare.aura.AuraOverlay(config.auras);
		auraOverlay.openBuilder = function() { config.auraBuilder.open.set(true); };
		geauxBar.openBuilder = function() { config.geauxBuilder.open.set(true); };
		comboOverlay.openBuilder = function() { config.resourceTracker.open.set(true); };
		conduitOverlay.openBuilder = function() { config.resourceTracker.open.set(true); };
		chaincastOverlay.openBuilder = function() { config.resourceTracker.open.set(true); };
		attackComboOverlay.openBuilder = function() { config.resourceTracker.open.set(true); };
		if (config.statusBoard != null) config.statusBoard.openSettings = function() { config.showHubTab("status"); };

		targetOverlay.openBuilder = function() { config.target.open.set(true); };
		playerCastOverlay.openBuilder = function() { config.castBar.open.set(true); };
		lightsaber = new LightsaberOverlay();
		getRiftyOverlay = new GetRiftyOverlay();
		#if solarflare_telemetry
		payloadProbe = new PayloadProbeOverlay();
		resolutionLedger = new ResolutionLedgerOverlay();
		#end
		vitalsTheme = new Theme()
			.varV(ImGuiStyleVar.WindowPadding, ImGui.vec2(6, 6))
			.varV(ImGuiStyleVar.ItemSpacing, ImGui.vec2(4, BAR_GAP))
			.varF(ImGuiStyleVar.WindowRounding, 6)
			.varF(ImGuiStyleVar.FrameRounding, 3)
			.color(ImGuiCol.WindowBg, ImGui.vec4(0.08, 0.09, 0.11, 0.82))
			.color(ImGuiCol.Border, ImGui.vec4(0.22, 0.24, 0.28, 0.55))
			.color(ImGuiCol.ResizeGrip, ImGui.vec4(0.35, 0.40, 0.48, 0.45));
		CursorCaptureFix.ensureHardwareCursor();
	}

	var prevCursorFree:Bool = true;
	var cameraPolicy = new solarflare.ui.CameraTransitionPolicy();
	var castTimesShutdownFlushed:Bool = false;

	/** UI assets also load at the title screen, before GameApp exists. */
	public function resetExtraBarsSession():Void {
		if (config.extraBarsPrototype != null) config.extraBarsPrototype.clearSession();
		if (config.stacks != null) config.stacks.reset();
	}

	public function observeAssets():Void {
		if (solarflare.cdb.UserCdbNames.service(solarflare.ui.ModPaths.child("cdb"), solarflare.ui.Localization.language, readGameLanguage)) {
			solarflare.cdb.AuraCatalog.refreshDisplayNames();
			solarflare.cdb.StatusTypeCatalog.refreshDisplayNames();
			solarflare.cdb.LootCatalog.refreshDisplayNames();
		}
		solarflare.runtime.TelemetryKernel.observeAssets();
	}

	static function readGameLanguage(path:String):Null<String> {
		var loader = hxd.Res.get_loader();
		return loader != null && loader.exists(path) ? loader.load(path).toText() : null;
	}

	/** Layer 1: cursor + caches. Reactionary polling driven by state change & visibility. */
	public function observe(app:GameApp):Void {
		solarflare.ui.PlayerMenuVisibility.observe(app);
		if (app == null) {
   if(HealthCache.localHero!=null) HealthCache.clearLocalHero();
   HealthCache.identityConfirmed=false; HealthCache.setCharacterId("");
   solarflare.ui.FeatureProfiles.observeCharacter(config);
			return;
  }
		castTimesShutdownFlushed = false;

		try
			HealthCache.releaseStaleLocalHero(app)
		catch (_:Dynamic) {}

		CursorCaptureFix.apply(app);
		solarflare.ui.FullscreenShortcutGuard.observe(config);
		// Keep the guard ready for panel clicks. WantCaptureMouse decides which clicks it takes.
		solarflare.ui.MouseGuard.observe(!solarflare.ui.PlayerMenuVisibility.active && config.blockClickThrough.get() && (CursorCaptureFix.keyboardCaptureActive
			|| (CursorCaptureFix.cursorFree && config.craftHelper.open.get())));
		// Every independently retained editor closes on entry to camera mode.
		// An open editor cannot exempt itself: NoMouse alone leaves its lifetime
		// and drag/text state alive behind the hidden cursor.
		// Alt-tabbing makes the game drop (and later retake) the free cursor too; that must not close anything.
		var focused = true;
		try focused = hxd.Window.getInstance().get_isFocused() catch (_:Dynamic) {}
		var now = haxe.Timer.stamp();
		cameraPolicy.note(now, focused);
		var cursorLeft = prevCursorFree && !CursorCaptureFix.cursorFree;
		var enteringCamera = cameraPolicy.closesWindows(prevCursorFree, CursorCaptureFix.cursorFree, now, focused);
		if (enteringCamera) {
			try config.closeInteractiveWindows() catch (_:Dynamic) {}
		} else if (cursorLeft) {
			try config.clearTransientState() catch (_:Dynamic) {}
		}
		prevCursorFree = CursorCaptureFix.cursorFree;

		HealthHooks.observeLocalPlayer(app);
		var checkedOwner = HealthCache.statusOwnerGen;
  solarflare.ui.FeatureProfiles.observeCharacter(config);
		if (solarflare.ui.UiActionQueue.hasPending()) checkedOwner = -1;
		try
			solarflare.ui.UiActionQueue.drain()
		catch (_:Dynamic) {}
		solarflare.ui.ImageDrop.observe();
		solarflare.ui.JpegBridge.install();
		solarflare.ui.PngBridge.install();
		solarflare.ui.CanvasImageRotation.observe();

  if(!solarflare.ui.FeatureProfiles.ready) { config.extraBarsPrototype.clearTransientState(); return; }
		solarflare.runtime.TelemetryKernel.observe(app, config, checkedOwner);
		// A character/profile restore in this observation can restore open refs.
		if (enteringCamera && config.anyInteractiveOpen()) {
			try config.closeInteractiveWindows() catch (_:Dynamic) {}
		}

		if (config.extraBarsPrototype != null) {
			try config.extraBarsPrototype.observe(app) catch (_:Dynamic) {}
		}
		if (config.barter != null) {
			var started = haxe.Timer.stamp();
			try config.barter.observe() catch (_:Dynamic) {}
			solarflare.runtime.RuntimeMetrics.barterTime.note(haxe.Timer.stamp() - started);
		}
		try solarflare.geaux.GeauxBindingLabels.observe(config,now) catch(_:Dynamic) {}
		if (config.statusBoard != null) {
			try config.statusBoard.observe() catch (_:Dynamic) {}
		}
		if (config.stacks != null) {
			try config.stacks.observe() catch (_:Dynamic) {}
		}
		try config.craftHelper.observe(app, now, solarflare.ui.FeatureProfiles.statusOwnerGen)
		catch (_:Dynamic) config.craftHelper.reset();
		if (config.lootBrowser != null) {
			try config.lootBrowser.observe() catch (_:Dynamic) {}
		}
		try config.uiLayouts.reconcile(config) catch (_:Dynamic) {}
		config.resourceArtwork.observe(config);
		solarflare.ui.NativeHideCache.apply(app, config.nativeHide);
		if(HudEditing.arranging) {
			try solarflare.ui.NativeHideCache.observeGuide(app,HudEditing.nativeGuide(),now) catch(_:Dynamic) {}
		}
		try
			solarflare.ui.HideMoveCache.apply(config.hideMove)
		catch (_:Dynamic) {}

	}

	/** Layer 2: ImGui presentation from caches only. */
	public function draw():Void {
		// Sample every present, including title/logout frames where HUD drawing skips.
		solarflare.ui.PerformanceMonitor.update();
		config.craftHelper.beginFrame();
		if (solarflare.ui.PlayerMenuVisibility.active) {
			HudEditing.cancel();
			CursorCaptureFix.beginFrameCapture(false);
			CursorCaptureFix.finishFrame(false, false, false);
			return;
		}
		CursorCaptureFix.beginFrameCapture(config.wantsFullCapture());
		solarflare.ui.ThemePalette.init();
		try
			solarflare.ui.ThemePalette.wrap(drawOverlaysFn)
		catch (_:Dynamic) {}
		// Safety net: no panel may stay open into the next frame. Empty on healthy frames.
		HudChrome.unwindPanels(0);
		config.pollToggle();
		var manageConfinement = HealthCache.localHero != null && (config.anyInteractiveOpen()
			|| ObserveDemand.resourceBars || ObserveDemand.prayers || ObserveDemand.comboPoints || ObserveDemand.chaincast
			|| ObserveDemand.conduit || ObserveDemand.attackCombo || ObserveDemand.targetHud || ObserveDemand.castBars
			|| ObserveDemand.combatLog || ObserveDemand.geaux || ObserveDemand.barter || ObserveDemand.auras
			|| ObserveDemand.statusBoard || ObserveDemand.extraBarsNeedConsumables
			|| !config.getRifty.hidden.get() || config.lightsaber.meterWanted());
		CursorCaptureFix.finishFrame(config.wantsFullCapture(), config.craftHelper.open.get() && config.craftHelper.hovered, manageConfinement);
	}

	function drawOverlays():Void {
		// Nothing is drawn (hub included) until a local hero is in the world; observation still runs.
		if (HealthCache.localHero == null) { HudEditing.cancel(); return; }
		HudEditing.beginFrame(config);
		// Overlays are siblings: each must leave the panel stack where it found it.
		var panelBase = HudChrome.panelDepth();
		try {
			solarflare.ui.DockingHelper.setupMainDockSpace();
		} catch (_:Dynamic) HudChrome.unwindPanels(panelBase);

		// Background layer under every overlay; ignores Hide All because it is a layout aid, not HUD.
		try
			solarflare.ui.AlignmentGrid.draw()
		catch (_:Dynamic) {}

		if(HudEditing.arranging) {
			try HudEditing.drawArrangement() catch(e:Dynamic) {
				HudEditing.cancel();
				solarflare.ui.UiScope.report("HUD","Arrange",e);
			}
			return;
		}
		try
			config.draw()
		catch (_:Dynamic) {}

		// Editors remain reachable while automatic/manual HUD suppression is active.
		try {
			if (config.barter != null) config.barter.drawBuilder();
		} catch (_:Dynamic) HudChrome.unwindPanels(panelBase);

		// Only draw in-game HUD elements when the hero/world is active:
		if (!solarflare.ui.FeatureProfiles.ready || !HealthCache.identityConfirmed || (!HealthCache.valid && HealthCache.localHero == null)) {
			return;
		}

		var opacity = config.nativeHide.fadeSolarFlare.get() && !config.anyInteractiveOpen()
			? HudFade.factor(haxe.Timer.stamp(), HudFade.start, config.nativeHide.dimInstead.get()) : 1.0;
		// Skip invisible windows entirely so their hit boxes cannot capture input.
		if (opacity > 0 && opacity < 1) {
			ImGui.pushStyleVar(ImGuiStyleVar.Alpha, opacity);
			HudFade.alpha = opacity;
			try drawGameplayHud(panelBase) catch (_:Dynamic) HudChrome.unwindPanels(panelBase);
			HudFade.alpha = 1;
			ImGui.popStyleVar(1);
		} else if (opacity >= 1) drawGameplayHud(panelBase);
		HudEditing.finishFrame();
		#if solarflare_telemetry
		try {
			if (payloadProbe != null)
				payloadProbe.draw(CursorCaptureFix.cursorFree);
		} catch (_:Dynamic) HudChrome.unwindPanels(panelBase);
		try {
			if (resolutionLedger != null)
				resolutionLedger.draw(CursorCaptureFix.cursorFree);
		} catch (_:Dynamic) HudChrome.unwindPanels(panelBase);
		#end
		try {
			solarflare.ui.PerformanceMonitor.draw();
		} catch (_:Dynamic) HudChrome.unwindPanels(panelBase);
		try {
			solarflare.debug.DebugSystem.draw();
		} catch (_:Dynamic) HudChrome.unwindPanels(panelBase);
		try {
			solarflare.ui.ToastManager.draw();
		} catch (_:Dynamic) HudChrome.unwindPanels(panelBase);
	}

	/** Flush pending layout/toggles when GameApp is gone (logout / shutdown). */
	public function flushPendingSettings():Void {
		solarflare.ui.PlayerMenuVisibility.opened(null);
		solarflare.ui.WindowAutoHide.reset();
		config.craftHelper.reset();
		solarflare.ui.NativeHideCache.clearSession();
		solarflare.aura.TargetStatusCache.reset();
		try
			solarflare.ui.HideMoveCache.clearSession()
		catch (_:Dynamic) {}
		config.nativeHide.bottomBarAccepted.set(false);
		config.nativeHide.status = "Waiting for native HUD";
		if (!castTimesShutdownFlushed) {
			castTimesShutdownFlushed = true;
			solarflare.castbar.CastCache.observe(null, null);
			solarflare.castbar.LearnedCastTimes.tick(haxe.Timer.stamp(), true);
		}
		solarflare.ui.SettingsStore.saveIfDue(config);
	}

	function drawGameplayHud(panelBase:Int):Void {
		// Hide All skips draws only; per-widget hidden refs stay untouched so the
		// HUD comes back exactly as configured once it is unhidden.
		var suppressed = false;
		try
			suppressed = solarflare.ui.HudSuppress.active()
		catch (_:Dynamic) {}
		try {
			if (!suppressed && config.anyBarVisible())
				vitalsTheme.wrap(drawVitalsFn);
		} catch (_:Dynamic) HudChrome.unwindPanels(panelBase);
		try {
			if (!suppressed && config.extraBarsPrototype != null) config.extraBarsPrototype.drawBar();
		} catch (_:Dynamic) HudChrome.unwindPanels(panelBase);
		try {
			if (!suppressed && config.barter != null) {
				config.barter.draw();
			}
			if (!suppressed && config.statusBoard != null) {
				config.statusBoard.draw();
			}
		} catch (_:Dynamic) HudChrome.unwindPanels(panelBase);
		try {
			if (!suppressed && config.stacks != null) config.stacks.draw();
		} catch (_:Dynamic) HudChrome.unwindPanels(panelBase);
		try { if(!suppressed) config.dash.draw(); } catch(_:Dynamic) HudChrome.unwindPanels(panelBase);
		// Each overlay isolated — a Geaux throw must not skip Lightsaber / Auras.
		try {
			if (!suppressed)
				geauxBar.draw(config.geaux);
		} catch (_:Dynamic) HudChrome.unwindPanels(panelBase);
		try {
			if (!suppressed)
				comboOverlay.draw(config.combo);
		} catch (_:Dynamic) HudChrome.unwindPanels(panelBase);
		try {
			if (!suppressed)
				chaincastOverlay.draw(config.chaincast);
		} catch (_:Dynamic) HudChrome.unwindPanels(panelBase);
		try {
			if (!suppressed)
				conduitOverlay.draw(config.conduit);
		} catch (_:Dynamic) HudChrome.unwindPanels(panelBase);
		try {
			if (!suppressed)
				attackComboOverlay.draw(config.attackCombo);
		} catch (_:Dynamic) HudChrome.unwindPanels(panelBase);
		try {
			if (!suppressed)
				combatLogOverlay.draw(config.combatLog);
		} catch (_:Dynamic) HudChrome.unwindPanels(panelBase);
		try {
			if (!suppressed)
				targetOverlay.draw(config.target);
		} catch (_:Dynamic) HudChrome.unwindPanels(panelBase);
		try {
			if (!suppressed)
				playerCastOverlay.draw(config.castBar);
		} catch (_:Dynamic) HudChrome.unwindPanels(panelBase);
		try {
			if (launchers != null && !suppressed)
				launchers.draw(config.open);
		} catch (_:Dynamic) HudChrome.unwindPanels(panelBase);
		try {
			if (auraOverlay != null && !suppressed)
				auraOverlay.draw();
		} catch (_:Dynamic) HudChrome.unwindPanels(panelBase);
		try {
			if (!suppressed)
				lightsaber.draw(config.lightsaber);
		} catch (_:Dynamic) HudChrome.unwindPanels(panelBase);
		try {
			if (getRiftyOverlay != null && !suppressed)
				getRiftyOverlay.draw(config.getRifty);
		} catch (_:Dynamic) HudChrome.unwindPanels(panelBase);
	}

	function drawVitals():Void {
		var v = config.vitals;
		if (v == null)
			return;
		// HP position is set once at startup (fresh-install default via ConfigPanel.new)
		// or restored from save. Never re-anchor per-frame — that would overwrite user drags.
		if (!v.xpHidden.get() && GroupVitals.xpValid)
			drawResourceWindow(v, 4, "SolarFlare XP", "XP", v.xpChrome, v.xpWidth, v.xpHeight);
		if (!v.partyHidden.get() && GroupVitals.count > 0)
			drawResourceWindow(v, 5, "SolarFlare Party", "Party", v.partyChrome, v.partyWidth, v.partyHeight);
		if (!v.hpHidden.get())
			drawResourceWindow(v, 0, "SolarFlare HP", "HP", v.chrome, v.hpWidth, v.hpHeight);
		if (!v.rageHidden.get() && ResourceCapabilities.current.rage && HealthCache.rageValid)
			drawResourceWindow(v, 1, "SolarFlare Rage", "Rage", v.rageChrome, v.rageWidth, v.rageHeight);
		if (!v.manaHidden.get() && ResourceCapabilities.current.mana && HealthCache.resourceValid()) {
			if (HealthCache.sparkValid)
				drawResourceWindow(v, 2, "SolarFlare Spark", "Spark", v.manaChrome, v.manaWidth, v.manaHeight);
			else
				drawResourceWindow(v, 2, "SolarFlare Mana", "Mana", v.manaChrome, v.manaWidth, v.manaHeight);
		}
		if (!v.prayersHidden.get() && ResourceCapabilities.current.prayers && PrayerCache.active)
			drawResourceWindow(v, 3, "SolarFlare Prayers", "Prayers", v.prayersChrome, v.prayersWidth, v.prayersHeight);
	}

	/** Literal ids/captions plus per-kind callbacks built once: no strings or closures per frame. */
	function drawResourceWindow(v:VitalsConfig, kind:Int, id:String, caption:String,
			chrome:solarflare.ui.HudChrome, width:imgui.ref.FloatRef, height:imgui.ref.FloatRef):Void {
		var minH = resourceMinHeight(v, kind);
		var h:Single = Math.max(minH, height.get());
		var minW:Single = kind == 1 ? VitalsConfig.rageMinWidth(v.rageStyle.get(), v.rageVertical.get()) : 80;
		var w:Single = Math.max(minW, width.get());
		if (kind == 5)
			h = 8 + GroupVitals.count * (GroupRenderer.header() + Math.max(28, height.get()) + 4);
		if (kind == 3) {
			// Prayers fit their icons: the row sets the size, not a stored height.
			h = solarflare.resourcetracker.PrayerRenderer.rowHeight(v.prayersLook, false) + 8;
			w = Math.max(w, solarflare.resourcetracker.PrayerRenderer.rowWidth(v.prayersLook, false) + 8);
		}
		solarflare.ui.HUDWidgetWindow.draw(id, caption, chrome, w, h, resourceBodyFns[kind],
			kind == 4 ? openXpFn : kind == 5 ? openPartyFn : openResourceTrackerFn,
			resourceHideFns[kind], false, null, resourceResizeFns[kind], null, minH, minW);
	}

	static function resourceMinHeight(v:VitalsConfig, kind:Int):Single {
		if (VitalsConfig.isThesd(resourceStyle(v, kind))) return VitalsConfig.THESD_MIN_H;
		if (kind == 1) return VitalsConfig.rageMinHeight(v.rageStyle.get(), v.rageVertical.get());
		return kind != 4 && VitalsConfig.compactRow(resourceStyle(v, kind), resourceVertical(v, kind)) ? 38 : 28;
	}

	static function resourceStyle(v:VitalsConfig, kind:Int):Int {
		return switch (kind) { case 0: v.hpStyle.get(); case 1: v.rageStyle.get(); case 2: v.manaStyle.get(); default: 0; };
	}

	static function resourceVertical(v:VitalsConfig, kind:Int):Bool {
		return switch (kind) { case 0: v.hpVertical.get(); case 1: v.rageVertical.get(); case 2: v.manaVertical.get(); default: false; };
	}

	static function resourceHidden(v:VitalsConfig, kind:Int):imgui.ref.BoolRef {
		return switch (kind) { case 0: v.hpHidden; case 1: v.rageHidden; case 2: v.manaHidden; case 4: v.xpHidden; case 5: v.partyHidden; default: v.prayersHidden; };
	}

	function drawResourceBody(kind:Int, size:imgui.Structs.ImVec2):Void {
		var v = config.vitals;
		if (v == null)
			return;
		var style = resourceStyle(v, kind);
		var vertical = resourceVertical(v, kind);
		var p = ImGui.getCursorScreenPos();
		ImGui.dummy(ImGui.vec2(size.x, size.y));
		ImGui.setCursorScreenPos(ImGui.vec2(p.x + 4, p.y + 4));
		var rowW:Single = size.x - 8;
		var rowH:Single = size.y - 8;
		switch (kind) {
			case 4: GroupRenderer.xp(v, rowW, rowH, GroupVitals.level, GroupVitals.ratio);
			case 5:
				var count = GroupVitals.count;
				if (count == 0) return;
				var step:Single = rowH / count;
				for (i in 0...count) {
					ImGui.setCursorScreenPos(ImGui.vec2(p.x + 4, p.y + 4 + i * step));
					GroupRenderer.member(v, rowW, Math.max(1, step - GroupRenderer.header() - 4), GroupVitals.names[i], GroupVitals.health[i]);
				}
			case 0: drawVital(true, false, false, VitalsConfig.normalizeStyle(style, true, true), rowW, rowH, vertical);
			case 1: drawVital(false, true, false, VitalsConfig.normalizeStyle(style, true, false), rowW, rowH, vertical);
			case 2: drawVital(false, false, true, VitalsConfig.normalizeStyle(style, true, !HealthCache.sparkValid), rowW, rowH, vertical);
			default:
				solarflare.resourcetracker.PrayerRenderer.draw(v.prayersLook, solarflare.resourcetracker.ResourceArtwork.forWindow("SolarFlare Prayers"),
					PrayerCache.smiteReady, PrayerCache.lifeReady, PrayerCache.shieldReady, rowW, false);
		}
	}

	function hideResource(kind:Int):Void {
		var v = config.vitals;
		if (v == null)
			return;
		resourceHidden(v, kind).set(true);
		solarflare.ui.SettingsStore.markDirty();
	}

	function resizeResource(kind:Int, newW:Single, newH:Single):Void {
		var v = config.vitals;
		if (v == null)
			return;
		var minH = resourceMinHeight(v, kind);
		var width = switch (kind) { case 0: v.hpWidth; case 1: v.rageWidth; case 2: v.manaWidth; case 4: v.xpWidth; case 5: v.partyWidth; default: v.prayersWidth; };
		var height = switch (kind) { case 0: v.hpHeight; case 1: v.rageHeight; case 2: v.manaHeight; case 4: v.xpHeight; case 5: v.partyHeight; default: v.prayersHeight; };
		width.set(Math.max(kind == 1 ? VitalsConfig.rageMinWidth(v.rageStyle.get(), v.rageVertical.get()) : 80, newW));
		if (kind == 5)
			height.set(Math.max(28, (newH - 8) / Math.max(1, GroupVitals.count) - GroupRenderer.header() - 4));
		else height.set(Math.max(minH, newH));
		solarflare.ui.SettingsStore.markDirty();
	}

	function drawVital(isHp:Bool, isRage:Bool, isMana:Bool, style:Int, w:Single, h:Single, vertical:Bool,
			thesdRight:Bool = false):Void {
		var origin = ImGui.getCursorScreenPos();
		var v = config.vitals;
		VitalsRenderer.draw(cacheSnap(isHp, isRage), style, w, h, vertical, thesdRight,
			v == null ? null : (isHp ? v.hpLook : (isRage ? v.rageLook : v.manaLook)));
		if (isRage && HealthCache.rageAlertActive())
			solarflare.ui.ResourceMaxAlert.drawOver(origin.x, origin.y, w, h);
	}

	/** Thin cache-reading shim: freezes HealthCache into a persistent renderer snapshot. */
	function cacheSnap(isHp:Bool, isRage:Bool):VitalSnap {
		var s:VitalSnap;
		if (isHp) s = snapHp;
		else if (isRage) s = snapRage;
		else s = snapMana;

		if (isHp) {
			s.kind = VitalSnap.HP;
			s.deadKnown = HealthCache.deadKnown;
			s.dead = HealthCache.dead;
			s.valid = HealthCache.valid;
			s.current = HealthCache.current;
			s.max = HealthCache.max;
			s.ratio = HealthCache.valid ? HealthCache.ratio() : 0;
			s.shield = HealthCache.shield;
			s.sparkValid = false;
		} else if (isRage) {
			s.kind = VitalSnap.RAGE;
			s.valid = HealthCache.rageValid;
			s.current = HealthCache.rage;
			s.max = HealthCache.rageMax;
			s.ratio = HealthCache.rageValid ? HealthCache.rageRatio() : 0;
			s.shield = 0;
			s.sparkValid = false;
		} else {
			s.kind = VitalSnap.MANA;
			s.valid = HealthCache.resourceValid();
			s.current = HealthCache.resourceCurrent();
			s.max = HealthCache.resourceMax();
			s.ratio = HealthCache.resourceValid() ? HealthCache.resourceRatio() : 0;
			s.shield = 0;
			s.sparkValid = HealthCache.sparkValid;
		}
		return s;
	}

}
