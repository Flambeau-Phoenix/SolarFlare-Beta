package solarflare.quickmenu;

import imgui.ref.BoolRef;
import imgui.ref.FloatRef;
import imgui.ref.IntRef;
import solarflare.ui.*;
import solarflare.ui.UiActionQueue.UiActionKind;
import solarflare.combatlog.CombatLogRecorder;
import solarflare.resourcetracker.ResourceTrackerBuilder;
import solarflare.geaux.GeauxConfig;
import solarflare.getrifty.GetRifty.GetRiftyConfig;
import solarflare.lightsaber.Lightsaber.LightsaberConfig;

/** Saved widgets contain only stable IDs. The owning module supplies the actual operation. */
class QuickMenuActions {
	final c:ConfigPanel;
	public final entries:Array<QuickMenuAction> = [];
	final current:Array<Void->Bool> = [];
	var section:String;

	public function isCurrent():Bool {
		for (check in current) if (!check()) return false;
		return true;
	}

	// Profile loads, renames and builder undo can replace objects without changing IDs.
	function watch<T:{var name:String; var id:String;}>(items:Array<T>, get:Void->Array<T>):Void {
		var count = items.length;
		current.push(() -> get() == items && items.length == count);
		for (index in 0...count) {
			var item = items[index];
			if (item == null) continue;
			var name = item.name;
			var id = item.id;
			current.push(() -> items[index] == item && item.name == name && item.id == id);
		}
	}

	public function new(config:ConfigPanel) {
		c = config;
		var count = c.barter.config.activeBarCount;
		var style = c.geaux.style;
		var hpStyle = c.vitals.hpStyle.get();
		var manaStyle = c.vitals.manaStyle.get();
		current.push(() -> c.vitals.hpStyle.get() == hpStyle && c.vitals.manaStyle.get() == manaStyle);
		var rageStyle = c.vitals.rageStyle.get();
		var rageVertical = c.vitals.rageVertical.get();
		current.push(() -> c.vitals.rageStyle.get() == rageStyle && c.vitals.rageVertical.get() == rageVertical);
		var dashW = c.dash.minWidth();
		var dashH = c.dash.minHeight();
		current.push(() -> c.dash.minWidth() == dashW && c.dash.minHeight() == dashH);
		current.push(() -> c.barter.config.activeBarCount == count && c.geaux.style == style);
		watch(c.barter.config.bars, () -> c.barter.config.bars);
		watch(c.extraBarsPrototype.model.bars, () -> c.extraBarsPrototype.model.bars);
		watch(c.stacks.config.trackers, () -> c.stacks.config.trackers);
		watch(c.auras.sets, () -> c.auras.sets);
		for (page in ConfigPanel.quickSections()) {
			section = page.label;
			button("hub." + page.id, "Open " + section + " in F6", () -> c.openQuickSection(page.id));
			panel("panel." + page.id, section + " options", () -> c.drawQuickSection(page.id));
			switch (section) {
				case "Resources": resources();
				case "Geaux": geaux();
				case "BarTer": barter();
				case "ExtraBars": extraBars();
				case "Attack Combo": resource("attack", "Attack Combo", c.attackCombo.hidden, c.attackCombo.chrome, c.attackCombo.width, c.attackCombo.height);
				case "Status Board": status();
				case "Stacks": stacks();
				case "Native UI": nativeUi();
				case "Auras": auras();
				case "Combat Log": combatLog();
				case "Loot Browser":
					button("open.loot", "Open Loot Browser", () -> c.lootBrowser.open.set(true));
				case "World Map":
					// Existing Quick Menu layouts refer to the original action ID.
					button("open.monsterMap", "World Map", c.lootBrowser.monsterMap.show);
				case "Craft Helper":
					button("open.craft", "Open Craft Helper", c.craftHelper.show);
					flag("craft.auto", "Open at crafting stations", c.craftHelper.autoOpen);
				case "LFG":
					button("open.lfg", "Open LFG", () -> c.lfg.open.set(true));
					for (view in ["Browse", "Post", "People", "Settings"])
						button("lfg.page." + view, "LFG / " + view, () -> c.lfg.openPage(view));
					flag("lfg.watch", "Watch chat", c.lfg.watching);
					flag("lfg.overlay", "Show LFG overlay", c.lfg.overlay, false, function() {
						if (c.lfg.overlay.get()) c.lfg.watching.set(true);
					});
					slider("lfg.width", "LFG overlay width", c.lfg.overlayWidth, 240, 1200);
					slider("lfg.height", "LFG overlay height", c.lfg.overlayHeight, 120, 1000);
					chrome("lfg", "LFG", c.lfg.chrome);
				case "Lightsaber":
					var l = c.lightsaber;
					flag("show.lightsaber", "Show Lightsaber", l.hidden, true);
					flag("lightsaber.skills", "Expand skills", l.expandSkills);
					flag("lightsaber.log", "Show Lightsaber log", l.showLog);
					flag("lightsaber.rift", "Show rift meter", l.showRiftMeter);
					slider("lightsaber.width", "Lightsaber width", l.width, LightsaberConfig.MIN_W, LightsaberConfig.MAX_W, () -> l.sizeDirty = true);
					slider("lightsaber.height", "Lightsaber height", l.height, LightsaberConfig.MIN_H, LightsaberConfig.MAX_H, () -> l.sizeDirty = true);
					chrome("lightsaber", "Lightsaber", l.chrome);
					chrome("riftmeter", "Rift meter", l.riftChrome);
					flag("show.dpsmeter", "Show DPS meter", l.dpsHidden, true, l.dpsToggled);
					flag("lock.dpsmeter", "Lock DPS meter", l.dpsChrome.locked);
				case "Theme":
					for (preset in ThemePalette.presetIds())
						button("theme." + preset, ThemePalette.themeLabel(preset), function() {
							SettingsStore.setActiveTheme(preset);
							SettingsStore.markDirty();
						});
					slider("theme.opacity", "Window opacity", ThemePalette.windowOpacity, 0.2, 1, null, "%.2f");
				case "GetRifty":
					flag("show.getrifty", "Show GetRifty", c.getRifty.hidden, true);
					slider("getrifty.size", "GetRifty size", c.getRifty.size, GetRiftyConfig.MIN_SIZE, GetRiftyConfig.MAX_SIZE, () -> c.getRifty.sizeDirty = true);
					chrome("getrifty", "GetRifty", c.getRifty.chrome);
				case "Utilities": utilities();
				case "Hub Settings": hub();
			}
		}
	}

	function button(id:String, caption:String, run:Void->Void, ?ready:Void->Bool):Void {
		entries.push({id:id, section:section, caption:caption, kind:"button", run:run, ready:ready});
	}

	function panel(id:String, caption:String, draw:Void->Void):Void {
		entries.push({id:id, section:section, caption:caption, kind:"button", panel:draw});
	}

	function toggle(id:String, caption:String, read:Void->Bool, write:Bool->Void, ?ready:Void->Bool):Void {
		entries.push({id:id, section:section, caption:caption, kind:"toggle", read:read, write:write, ready:ready});
	}

	function flag(id:String, caption:String, ref:BoolRef, inverse:Bool = false, ?after:Void->Void, ?ready:Void->Bool):Void {
		toggle(id, caption, () -> ref.get() != inverse, function(on) {
			ref.set(on != inverse);
			if (after != null) after();
		}, ready);
	}

	function slider(id:String, caption:String, ref:FloatRef, min:Float, max:Float, ?after:Void->Void, format:String = "%.0f"):Void {
		entries.push({id:id, section:section, caption:caption, kind:"slider", value:ref, min:min, max:max, run:after, format:format});
	}

	function integer(id:String, caption:String, ref:IntRef, min:Int, max:Int):Void {
		entries.push({id:id, section:section, caption:caption, kind:"slider", integer:ref, min:min, max:max});
	}

	function chrome(id:String, label:String, win:HudChrome):Void {
		if (win == null) return;
		flag("lock." + id, "Lock " + label, win.locked);
		flag("transparent." + id, "Transparent " + label, win.transparent);
		slider("opacity." + id, label + " opacity", win.opacity, 20, 100, null, "%.0f%%");
		if (win.bindPos) panel("position." + id, label + " position", () ->
			UiLayout.propertyGrid("##qm_pos", () -> win.drawPositionRow("quick_" + id)));
	}

	function resource(id:String, label:String, hidden:BoolRef, win:HudChrome, width:FloatRef, height:FloatRef):Void {
		var tracker = c.resourceTracker;
		flag("show." + id, id == "health" ? "Show health bar" : "Show " + label, hidden, true);
		button("resource." + id, "Open " + label + " settings", () -> tracker.openFor(id));
		panel("options." + id, label + " options", () -> tracker.drawQuickSettings(id));
		chrome(id, label, win);
		slider("size." + id, label + " width", width, tracker.windowMinWidth(id),
			ResourceTrackerBuilder.maxWidth(id), () -> tracker.markSizeDirty(id));
		if (id != "chaincast" && id != "prayers") {
			slider("height." + id, label + " height", height, tracker.windowMinHeight(id),
				id == "dash" ? 400 : ResourceTrackerBuilder.maxHeight(id), () -> tracker.markSizeDirty(id));
			entries[entries.length - 1].ready = () -> !tracker.contentFit(id);
		}
		if (id == "attack") {
			flag("attack.vertical", "Vertical attack combo", c.attackCombo.vertical);
			flag("attack.labels", "Show combo labels", c.attackCombo.showLabels);
			flag("attack.glow", "Show combo glow", c.attackCombo.showGlow);
		}
	}

	function resources():Void {
		var v = c.vitals;
		button("open.resources", "Resource Tracker", () -> c.resourceTracker.open.set(true));
		resource("xp", "XP bar", v.xpHidden, v.xpChrome, v.xpWidth, v.xpHeight);
		resource("party", "Party frames", v.partyHidden, v.partyChrome, v.partyWidth, v.partyHeight);
		resource("health", "Health bar", v.hpHidden, v.chrome, v.hpWidth, v.hpHeight);
		flag("vertical.health", "Vertical health bar", v.hpVertical);
		resource("rage", "Rage bar", v.rageHidden, v.rageChrome, v.rageWidth, v.rageHeight);
		flag("vertical.rage", "Vertical rage bar", v.rageVertical);
		resource("mana", "Mana/Spark", v.manaHidden, v.manaChrome, v.manaWidth, v.manaHeight);
		flag("vertical.mana", "Vertical Mana/Spark", v.manaVertical);
		resource("prayers", "Prayers", v.prayersHidden, v.prayersChrome, v.prayersWidth, v.prayersHeight);
		resource("combo", "Rogue Combo Points", c.combo.hidden, c.combo.chrome, c.combo.width, c.combo.height);
		flag("vertical.combo", "Vertical combo points", c.combo.vertical);
		resource("conduit", "Conduits", c.conduit.hidden, c.conduit.chrome, c.conduit.width, c.conduit.height);
		flag("vertical.conduit", "Vertical conduits", c.conduit.vertical);
		resource("chaincast", "Chaincast", c.chaincast.hidden, c.chaincast.chrome, c.chaincast.width, c.chaincast.height);
		flag("chaincast.badge", "Chaincast stack badge", c.chaincast.showStackBadge);
		var t = c.target;
		resource("target", "Target Frame", t.hidden, t.chrome, t.width, t.height);
		flag("target.always", "Always show target", t.alwaysShow);
		flag("target.name", "Target name", t.showName);
		flag("target.badge", "Target badge", t.showBadge);
		flag("target.portrait", "Target portrait", t.showPortrait);
		flag("target.percent", "Target health percent", t.showPercent);
		flag("target.hp", "Target health text", t.showHpText);
		flag("target.distance", "Target distance", t.showDistance);
		flag("target.empty", "Empty target bar", t.showEmptyBar);
		flag("target.cast", "Target cast bar", t.showCastBar);
		flag("target.pulse", "Target low health pulse", t.lowHpPulse);
		var castBar = c.castBar;
		resource("castbar", "Player Cast Bar", castBar.hidden, castBar.chrome, castBar.width, castBar.height);
		flag("castbar.icon", "Cast icon", castBar.showIcon);
		flag("castbar.name", "Cast name", castBar.showName);
		flag("castbar.time", "Cast time", castBar.showTime);
		var d = c.dash;
		resource("dash", "Dash / Recharge", d.hidden, d.chrome, d.width, d.height);
		flag("dash.count", "Dash count", d.showCount);
		flag("dash.time", "Dash recharge time", d.showTime);
		flag("dash.recharging", "Only while recharging", d.onlyRecharging);
		flag("dash.colors", "Dash custom colors", d.useColors);
	}

	function geaux():Void {
		var g = c.geaux;
		button("open.geaux", "Open Geaux", () -> c.geauxBuilder.open.set(true));
		flag("geaux.rememberWeapons", "Remember weapon cells", g.rememberWeapons, false, g.weaponModeChanged);
		flag("show.geaux", "Show Geaux", g.enabled, false, function() {
			g.sizeDirty = true;
			if (g.chrome != null) g.chrome.posDirty = true;
		});
		chrome("geaux", "Geaux", g.chrome);
		var style = g.style;
		slider("geaux.width", "Geaux width", g.width, GeauxConfig.MIN_W, GeauxConfig.MAX_W, () -> g.sizeDirty = true);
		slider("geaux.height", "Geaux height", g.height, GeauxConfig.MIN_H, GeauxConfig.MAX_H, () -> g.sizeDirty = true);
		slider("geaux.binding", "Binding text size", style.bindingScale, 0.5, 3, null, "%.2fx");
		slider("geaux.chargeScale", "Charge / stack size", style.chargeScale, 0.5, 3, null, "%.2fx");
		flag("geaux.labels", "Geaux labels", style.showLabels);
		flag("geaux.tags", "Geaux group tags", style.showGroupTags);
		flag("geaux.cooldown", "Cooldown text", style.showCdText);
		flag("geaux.pinwheel", "Cooldown pinwheel", style.showPinwheel);
		flag("geaux.hotkeys", "Geaux hotkeys", style.showHotkeys);
		flag("geaux.charges", "Geaux charges", style.showCharges);
		flag("geaux.stacks", "Geaux stacks", style.showStacks);
		flag("geaux.dim", "Dim without resources", style.dimOnNoResource);
		slider("geaux.padding", "Geaux outer padding", style.padding, 0, 32, () -> g.sizeDirty = true);
		slider("geaux.gap", "Geaux cell gap", style.gap, 0, 24);
		slider("geaux.border", "Geaux border", style.border, 0, 6, null, "%.1f");
		slider("geaux.rounding", "Geaux rounding", style.rounding, 0, 16);
		slider("geaux.scale", "Geaux icon scale", style.glyphScale, 0.5, 1.4, null, "%.2fx");
		slider("geaux.alpha", "Geaux background", style.bgAlpha, 0, 1, null, "%.2f");
	}

	function barter():Void {
		var b = c.barter;
		var cfg = b.config;
		var ready = () -> b.managedEditsReady;
		button("open.barter", "Open BarTer settings", () -> cfg.open.set(true));
		toggle("show.barter", "Show BarTer", () -> cfg.enabled.get() && !cfg.hidden.get(), function(on) {
			if (on) cfg.enabled.set(true);
			cfg.hidden.set(!on);
			b.changed();
		});
		button("barter.repair", "Repair skills", b.requestRepair, ready);
		button("barter.check", "Check native skills", b.requestNativeCheck);
		button("barter.fill", "Fill empty cells", () -> b.requestPopulation(b.builder.currentBar().id), ready);
		button("barter.replace", "Replace skills", () -> b.requestPopulation(b.builder.currentBar().id, true), ready);
		flag("barter.follow", "Follow native skills", cfg.autoSeedOnWeaponSwap, false, () -> b.changed());
		flag("barter.hotkeys", "BarTer hotkeys", cfg.showHotkeys, false, () -> b.changed());
		for (bar in cfg.activeBars()) {
			var key = "barter." + bar.id + ".";
			var name = bar.name;
			button(key + "open", "Edit " + name, function() {
				b.builder.selectBar(bar);
				cfg.open.set(true);
			});
			button(key + "fill", "Fill empty cells / " + name, () -> b.requestPopulation(bar.id), ready);
			button(key + "replace", "Replace skills / " + name, () -> b.requestPopulation(bar.id, true), ready);
			toggle(key + "show", "Show " + name, () -> bar.enabled && !bar.hidden, function(on) {
				bar.enabled = on;
				bar.hidden = !on;
				if (on) { cfg.enabled.set(true); cfg.hidden.set(false); }
				b.changed();
			});
			toggle(key + "lock", "Lock " + name, () -> bar.locked, function(on) { bar.locked = on; b.changed(); });
			toggle(key + "transparent", "Transparent " + name, () -> bar.transparent, function(on) { bar.transparent = on; b.changed(); });
			toggle(key + "counts", name + " counts", () -> bar.showCounts, function(on) { bar.showCounts = on; b.changed(); });
			toggle(key + "empty", name + " empty cells", () -> bar.showEmptyCells, function(on) { bar.showEmptyCells = on; b.changed(); });
		}
	}

	function extraBars():Void {
		var e = c.extraBarsPrototype;
		var m = e.model;
		button("open.extra", "Open ExtraBars", () -> e.open.set(true));
		function option(key:String, label:String, read:Void->Bool, write:Bool->Void):Void {
			toggle("extra." + key, label, read, on -> e.builder.change(label, () -> write(on)));
		}
		option("enabled", "All bars enabled", () -> m.enabled, on -> m.enabled = on);
		option("spark", "Show Spark Cube", () -> m.sparkEnabled, on -> m.sparkEnabled = on);
		option("spark.lock", "Lock Spark Cube", () -> m.sparkLocked, on -> m.sparkLocked = on);
		option("spark.transparent", "Transparent Spark Cube", () -> m.sparkTransparent, on -> m.sparkTransparent = on);
		option("spark.hotkey", "Spark Cube hotkey", () -> m.sparkShowHotkey, on -> m.sparkShowHotkey = on);
		for (bar in m.bars) {
			var key = "bar." + bar.id + ".";
			button("extra." + key + "open", "Edit " + bar.name, function() { e.builder.selectBar(bar.id); e.open.set(true); });
			option(key + "enabled", "Enable " + bar.name, () -> bar.enabled, on -> bar.enabled = on);
			option(key + "show", "Show " + bar.name, () -> !bar.hidden, on -> bar.hidden = !on);
			option(key + "lock", "Lock " + bar.name, () -> bar.locked, on -> bar.locked = on);
			option(key + "transparent", "Transparent " + bar.name, () -> bar.transparent, on -> bar.transparent = on);
			option(key + "counts", bar.name + " counts", () -> bar.showCounts, on -> bar.showCounts = on);
			option(key + "keys", bar.name + " bindings", () -> bar.showBindings, on -> bar.showBindings = on);
		}
	}

	function stacks():Void {
		var st = c.stacks;
		button("open.stacks", "Open Stacks", () -> st.open.set(true));
		for (t in st.config.trackers) {
			var key = "stacks." + t.id + ".";
			button(key + "edit", "Edit " + t.name, function() { st.builder.select(t.id); st.open.set(true); });
			toggle(key + "show", "Show " + t.name, () -> t.enabled && !t.hidden, function(on) {
				if (on) t.enabled = true;
				t.hidden = !on;
				solarflare.ObserveDemand.markStatusDemandDirty();
			});
			toggle(key + "zero", t.name + " hide at zero", () -> t.hideAtZero, on -> t.hideAtZero = on);
			toggle(key + "count", t.name + " count", () -> t.showCount, on -> t.showCount = on);
		}
	}

	function status():Void {
		var board = c.statusBoard;
		var cfg = board.config;
		toggle("show.statuses", "Show Status Board", cfg.demand, function(on) {
			cfg.enabled.set(on);
			cfg.hidden.set(!on);
			solarflare.ObserveDemand.markAuraStatusDirty();
		});
		toggle("statuses.seconds", "Status duration", () -> cfg.showSeconds, on -> cfg.showSeconds = on);
		toggle("statuses.stacks", "Status stacks", () -> cfg.showStacks, on -> cfg.showStacks = on);
		flag("statuses.enabled", "Enable Status Board", cfg.enabled, false, solarflare.ObserveDemand.markAuraStatusDirty);
		toggle("statuses.split", "Separate debuff window", () -> board.debuffs.demand() && cfg.view == 1, board.setSplit);
		chrome("statuses", "Status Board", cfg.chrome);
		chrome("debuffs", "Debuffs", board.debuffs.chrome);
	}

	function nativeUi():Void {
		var n = c.nativeHide;
		flag("native.bottom", "Show native bottom bar", n.hideBottomBar, true);
		flag("native.fade", "Fade native HUD", n.fadeAllNative);
		flag("native.overlays", "Fade SolarFlare HUD", n.fadeSolarFlare);
		flag("native.dim", "Keep visible at 15%", n.dimInstead);
		button("native.restore", "Show native UI", function() { n.showAll(); SettingsStore.markDirty(); });
		for (e in n.elements) {
			var owned = () -> e.state != NativeHideElement.STATE_EXTERNAL;
			flag("native.show." + e.id, "Show " + e.label, e.hidden, true, null, owned);
			flag("native.fade." + e.id, "Fade " + e.label, e.fade, false, null, () -> owned() && !e.hidden.get() && !n.fadeAllNative.get());
		}
	}

	function auras():Void {
		var a = c.auras;
		button("open.auras", "Open Aura Builder", () -> c.auraBuilder.open.set(true));
		flag("auras.enabled", "Enable Auras", a.enabled);
		flag("auras.unlock", "Unlock all auras", a.unlockAll);
		panel("auras.sets", "Aura Sets", () -> c.auraBuilder.drawSetSwitches("quick"));
		for (set in a.sets) if (set != null) {
			var modes = ["Always on", "On chosen maps", "Off"];
			for (i in 0...modes.length) button("auras.set." + set.id + "." + i, set.name + " / " + modes[i], function() {
				set.mode = i;
				a.markSetsDirty();
				SettingsStore.markDirty();
			});
		}
		flag("auras.countdown", "Countdown every status", a.countdownAll);
		slider("auras.duration", "Countdown limit", a.countdownAutoMax, 0, 300);
		slider("auras.scale", "Countdown scale", a.countdownScale, 0.5, 3, null, "%.2fx");
		flag("auras.timers", "Show timers", a.timerBoardHidden, true);
		integer("auras.rows", "Max timer rows", a.timerBoardMax, 1, 20);
		slider("auras.height", "Timer row height", a.timerBoardRowH, 16, 64);
		chrome("timers", "Timers", a.timerBoardChrome);
	}

	function combatLog():Void {
		var log = c.combatLog;
		flag("show.combatlog", "Show Combat Log", log.hidden, true);
		chrome("combatlog", "Combat Log", log.chrome);
		flag("combat.damage", "Capture your hits", log.showDamage);
		flag("combat.you", "Show your actions", log.showYou);
		flag("combat.enemies", "Show enemies", log.showEnemy);
		flag("combat.rift", "Other players in rift", log.showPlayersInRift);
		flag("combat.players", "Other players always", log.showPlayer);
		flag("combat.heroes", "Heroes only", log.showHeroes);
		flag("combat.target", "Current target only", log.currentTargetOnly);
		toggle("combat.record", "Record combat", CombatLogRecorder.enabled.get, CombatLogRecorder.setCapture);
		flag("combat.world", "World activity", log.recordWorld, false, function() {
			if (!log.recordWorld.get()) log.recordInProximity.set(false);
		});
		flag("combat.near", "In proximity", log.recordInProximity, false, null, log.recordWorld.get);
		button("combat.builder", "Open Combat Log Aura Builder", c.auraBuilder.openCombatLogsWindow);
	}

	function utilities():Void {
		button("hud.arrange","Arrange HUD",solarflare.ui.HudEditing.request);
		flag("util.snap","Snap HUD windows",AlignmentGrid.snap);
		flag("util.hide", "Hide All", HudSuppress.hideAll);
		flag("util.middle", "Middle mouse Hide All", HideAllBind.middleMouse);
		flag("util.auto", "Hide overlays automatically", WindowAutoHide.enabled);
		function auto(key:String, label:String, ref:BoolRef):Void {
			flag("auto." + key, "Auto-hide / " + label, ref, false, null, WindowAutoHide.enabled.get);
		}
		auto("inventory", "Inventory", WindowAutoHide.inventory);
		auto("bank", "Bank / vendor", WindowAutoHide.bankVendor);
		auto("craft", "Craft / upgrade", WindowAutoHide.craftUpgrade);
		auto("mount", "Mount / glider", WindowAutoHide.mountGlider);
		auto("travel", "Travel", WindowAutoHide.travel);
		auto("obelisk", "Obelisk", WindowAutoHide.obelisk);
		auto("dialogue", "Dialogue", WindowAutoHide.dialogue);
		auto("map", "Map", WindowAutoHide.map);
		auto("escape", "Escape menu", WindowAutoHide.escapeMenu);
		auto("codex", "Codex", WindowAutoHide.codex);
		auto("social", "Social", WindowAutoHide.social);
		flag("util.grid", "Alignment grid", AlignmentGrid.enabled);
		integer("util.spacing", "Grid spacing", AlignmentGrid.spacing, AlignmentGrid.MIN_SPACING, AlignmentGrid.MAX_SPACING);
		slider("util.opacity", "Grid opacity", AlignmentGrid.opacity, 0.05, 0.8, null, "%.2f");
		flag("util.fullscreen", "Prevent accidental fullscreen toggle", c.preventCtrlFullscreen);
		flag("util.click", "Block click-through", c.blockClickThrough);
		panel("util.api", "Live API files", UtilitiesPanel.drawLiveApiExport);
		panel("util.hideOptions", "Hide All options", UtilitiesPanel.drawHideAll);
		panel("util.autoOptions", "Auto-hide options", UtilitiesPanel.drawAutoHide);
		panel("util.recording", "Combat recording options", () -> UtilitiesPanel.drawCombatRecording(c.auraBuilder.openCombatLogsWindow));
	}

	function hub():Void {
		var f = c.launchers.f6;
		button("settings.save", "Save settings", UiActionQueue.save);
		button("settings.resetDock", "Reset Dock Layout", () -> UiActionQueue.enqueue(UiActionKind.ResetDockLayout));
		button("settings.reload", "Reload CDB", solarflare.cdb.UserCdbNames.requestReload);
		flag("show.menu", "Show MENU button", f.hidden, true);
		slider("size.menu", "MENU size", f.size, HudLaunchers.F6_MIN, HudLaunchers.F6_MAX, () -> f.sizeDirty = true);
		chrome("menu", "MENU", f.chrome);
		flag("settings.remember", "Remember F6 position/size", c.rememberHubLayout);
		flag("settings.hints", "Help text", UiHints.show);
		flag("settings.perf", "Perf monitor", PerformanceMonitor.open);
		flag("settings.metrics", "Metrics", c.dbgMetrics);
		flag("settings.debug", "Debug log", c.dbgLog);
	}
}

typedef QuickMenuAction = {
	var id:String;
	var caption:String;
	var section:String;
	var kind:String;
	@:optional var run:Void->Void;
	@:optional var panel:Void->Void;
	@:optional var ready:Void->Bool;
	@:optional var read:Void->Bool;
	@:optional var write:Bool->Void;
	@:optional var value:FloatRef;
	@:optional var integer:IntRef;
	@:optional var format:String;
	@:optional var min:Float;
	@:optional var max:Float;
}
