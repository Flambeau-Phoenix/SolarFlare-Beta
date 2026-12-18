package solarflare.chaincast;

import solarflare.ui.Localization;

import solarflare.ui.GameIcons;
import solarflare.ui.HudChrome;
import solarflare.ui.SettingsStore;
import solarflare.ui.ByteUtil;
import solarflare.ui.UiLayout;
import solarflare.EngineSkillId;
import solarflare.geaux.GeauxCache;
import solarflare.geaux.GeauxCache.GeauxSlotSnap;
import solarflare.chaincast.ChaincastModules.ChaincastSnapMemo;
import imgui.ImGui;
import imgui.Enums.ImGuiCol;
import imgui.Enums.ImGuiCond;
import imgui.Enums.ImGuiStyleVar;
import imgui.Enums.ImGuiWindowFlags;
import imgui.Theme;
import imgui.ref.BoolRef;
import imgui.ref.FloatRef;
import imgui.ref.IntRef;

/**
 * Mage Chaincast snapshot. Accumul is Mage_Talent_Chaincast_Accum_Status
 * (maxStacks 4). Ready is Mage_Talent_Chaincast_Status (free weapon skill).
 * Engine owns apply/clear; we only mirror.
 */
class ChaincastCache {
	public static inline var ACCUM_MAX:Int = 4;
	public static inline var SLOT_COUNT:Int = 5;

	public static var active:Bool = false;
	public static var current:Int = 0;
	public static var max:Int = ACCUM_MAX;
	public static var valid:Bool = false;
	public static var ready:Bool = false;
	public static var remainLeft:Float = 0;
	public static var remainProg:Float = 0;
	public static var remainValid:Bool = false;
	public static var readyLeft:Float = 0;
	public static var readyProgress:Float = 0;
	public static var pulseUntil:Float = 0;
	static var lastShown:Int = 0;
	/** Stamp of the last not-ready -> ready edge (Free Cast Banner). */
	public static var readyEdgeAt:Float = -1000;
	/** Icon keys of the casts that charged the chain (slot i = charge i + 1); "" = unknown cast. */
	public static var trail:Array<String> = ["", "", "", ""];
	public static var trailCount:Int = 0;
	/** Icon key of the cast that spent the free charge; "" while the free slot is still open. */
	public static var freeIcon:String = "";

	static var talentKey:String = "Mage_Talent_Chaincast";
	static var talentHash:String = "";
	static var statusKey:String = "Mage_Talent_Chaincast_Status";
	static var accumKey:String = "Mage_Talent_Chaincast_Accum_Status";
	static var hashesReady:Bool = false;

	public static function clear():Void {
		active = false;
		current = 0;
		max = ACCUM_MAX;
		valid = false;
		ready = false;
		remainLeft = 0;
		remainProg = 0;
		remainValid = false;
		readyLeft = 0;
		readyProgress = 0;
		pulseUntil = 0;
		lastShown = 0;
		readyEdgeAt = -1000;
		resetTrail();
	}

	static function resetTrail():Void {
		for (i in 0...trail.length)
			trail[i] = "";
		trailCount = 0;
		freeIcon = "";
	}

	/**
	 * Trail bookkeeping on the stack edge (called from the status sample, not from draw). The cast that
	 * produced the charge is the newest LocalCastHistory record; a record older than the window is unknown.
	 */
	static function noteTrail(prev:Int, now:Int, wasReady:Bool):Void {
		if (now == 0) {
			if (wasReady) {
				// Free charge spent (a record after the ready edge), or the window simply expired.
				freeIcon = ChaincastSnapMemo.latestCastIcon(readyEdgeAt, 0);
			} else if (prev > 0)
				resetTrail();
			return;
		}
		if (prev == 0 && now > 0)
			resetTrail();
		if (now > prev) {
			var icon = ChaincastSnapMemo.latestCastIcon(0, 2.5);
			for (k in prev...now)
				trail[k] = icon;
			trailCount = now;
		}
	}

	public static function noteMage():Void {
		active = true;
		max = ACCUM_MAX;
	}

	public static function setAccum(stacks:Int):Void {
		var n = stacks;
		if (n < 0)
			n = 0;
		if (n > ACCUM_MAX)
			n = ACCUM_MAX;
		var wasReady = ready;
		var prev = valid && !wasReady ? current : 0;
		current = n;
		max = ACCUM_MAX;
		ready = false;
		valid = true;
		active = true;
		noteTrail(prev, n, wasReady);
		notePulse(n);
	}

	public static function setRemain(left:Float, progress:Float, validRemain:Bool):Void {
		remainLeft = left >= 0 ? left : 0;
		var p = progress;
		if (p < 0)
			p = 0;
		if (p > 1)
			p = 1;
		remainProg = p;
		remainValid = validRemain && remainLeft > 0.02;
		readyLeft = remainLeft;
		readyProgress = remainProg;
	}

	public static function setReady():Void {
		if (!ready) {
			readyEdgeAt = solarflare.ui.ResourceMaxAlert.nowSec();
			// The fourth charge can arrive folded into the ready status; close the trail on the edge.
			if (trailCount < ACCUM_MAX)
				noteTrail(trailCount, ACCUM_MAX, false);
			freeIcon = "";
		}
		current = ACCUM_MAX;
		max = ACCUM_MAX;
		ready = true;
		valid = true;
		active = true;
		notePulse(SLOT_COUNT);
	}

	static function notePulse(shown:Int):Void {
		if (shown > lastShown)
			pulseUntil = solarflare.ui.ResourceMaxAlert.nowSec() + 0.55;
		lastShown = shown;
	}

	public static function pulseActive():Bool {
		return solarflare.ui.ResourceMaxAlert.nowSec() < pulseUntil;
	}

	public static function set(stacks:Int, cap:Int = -1):Void {
		setAccum(stacks);
	}

	public static function talentId():String {
		ensureHashes();
		return talentKey;
	}

	public static function talentHashId():String {
		ensureHashes();
		return talentHash;
	}

	public static function statusId():String {
		ensureHashes();
		return statusKey;
	}

	/** Accumulating (pre-ready) status id; non-allocating twin of lookupAccumIds(). */
	public static function accumId():String {
		ensureHashes();
		return accumKey;
	}

	public static function lookupReadyIds():Array<String> {
		ensureHashes();
		return [statusKey];
	}

	public static function lookupAccumIds():Array<String> {
		ensureHashes();
		return [accumKey];
	}

	public static function isChaincastKind(id:String):Bool {
		if (id == null || id.length == 0)
			return false;
		ensureHashes();
		var shown = solarflare.EngineSkillId.display(id);
		var s = shown != null && shown.length > 0 ? shown : id;
		if (s == talentKey || s == statusKey || s == accumKey)
			return true;
		if (talentHash.length > 0 && (s == talentHash || id == talentHash))
			return true;
		var low = s.toLowerCase();
		return low.indexOf("mage_talent_chaincast") >= 0
			|| low.indexOf("chaincast_accum") >= 0
			|| low.indexOf("chaincast_status") >= 0
			|| low == "chaincast";
	}

	public static function isReadyKind(id:String):Bool {
		if (id == null || id.length == 0)
			return false;
		ensureHashes();
		var shown = solarflare.EngineSkillId.display(id);
		var s = shown != null && shown.length > 0 ? shown : id;
		if (s == statusKey)
			return true;
		var low = s.toLowerCase();
		if (low.indexOf("accum") >= 0)
			return false;
		return low.indexOf("mage_talent_chaincast_status") >= 0
			|| (low.indexOf("chaincast_status") >= 0 && low.indexOf("accum") < 0);
	}

	public static function isAccumKind(id:String):Bool {
		if (id == null || id.length == 0)
			return false;
		ensureHashes();
		var shown = solarflare.EngineSkillId.display(id);
		var s = shown != null && shown.length > 0 ? shown : id;
		if (s == accumKey)
			return true;
		var low = s.toLowerCase();
		return low.indexOf("chaincast_accum") >= 0
			|| low.indexOf("mage_talent_chaincast_accum") >= 0;
	}

	static function ensureHashes():Void {
		if (hashesReady)
			return;
		hashesReady = true;
		try {
			var h = script.skills.Mage_Talent_Chaincast.HASH;
			if (h != null && h.length > 0)
				talentHash = h;
		} catch (_:Dynamic) {}
	}
}

/**
 * F6 → Chaincast. Hide + size + lock/transparent chrome.
 * Mirrors Mage_Talent_Chaincast_Accum_Status stacks; layout is ours to move/resize.
 */
class ChaincastConfig {
	public static inline var MIN_W:Single = 220;
	public static inline var MAX_W:Single = 720;
	public static inline var MIN_H:Single = 96;
	public static inline var MAX_H:Single = 480;
	public static inline var MAX_ROT:Int = 6;
	public static inline var TITLE_BUF:Int = 80;

	public var open = new BoolRef(false);
	public var hidden = new BoolRef(false);
	public var width = new FloatRef(320);
	public var height = new FloatRef(200);
	public var sizeDirty = true;
	public var chrome:HudChrome;
	public var title:String = "Chaincast";
	public var rotation:Array<String> = [];
	public var spendId:String = "";
	public var style = new IntRef(ChaincastRenderer.STYLE_RAIL);
	/** Left stack badge (N/4 or READY). Hide to use pip rail only. */
	public var showStackBadge = new BoolRef(true);
	public var titleBuf:hl.Bytes;
	/** Independent movable Chaincast windows (counter, timer, gem, skill watch, trail, banner). */
	public var modules:ChaincastModules;

	public function new() {
		chrome = new HudChrome(40, 210);
		titleBuf = new hl.Bytes(TITLE_BUF);
		syncTitleBuf();
		modules = new ChaincastModules(this);
	}

	public function syncTitleBuf():Void {
		fillBuf(titleBuf, TITLE_BUF, title);
	}

	public function watchesCooldowns():Bool {
		if ((rotation == null || rotation.length == 0) && (spendId == null || spendId.length == 0))
			return false;
		return !hidden.get() || !modules.watch.hidden.get() || !modules.gem.hidden.get()
			|| (!modules.counter.hidden.get() && ChaincastRenderer.isFlagship(modules.counter.style.get()));
	}

	public function draw():Void {
		if (!open.get())
			return;
		ImGui.setNextWindowSize(ImGui.vec2(400, 0), ImGuiCond.FirstUseEver);
		if (HudChrome.beginPanel("Chaincast", open, "Chaincast")) {
			ImGui.separatorText(Localization.text("Window"));
			chrome.drawWindowSettings(hidden, "chaincast");
			UiLayout.propertyGrid("##chain_window_props", function() {
				UiLayout.propertyRow(Localization.text("Size"), function() {
					UiLayout.inlinePair(
						"##chain_size",
						function(_:Single) {
							if (ImGui.sliderFloat(Localization.label("Width##chain_w"), width, MIN_W, MAX_W, "%.0f px")) {
								sizeDirty = true;
								SettingsStore.markDirty();
							}
						},
						function(_:Single) {
							if (ImGui.sliderFloat(Localization.label("Height##chain_h"), height, MIN_H, MAX_H, "%.0f px")) {
								sizeDirty = true;
								SettingsStore.markDirty();
							}
						}
					);
				});
			});
			drawAppearanceSettings();
			drawSettings();
		}
		HudChrome.endPanel();
	}

	public function drawAppearanceSettings():Void {
		UiLayout.propertyGrid("##chain_appearance", function() {
			UiLayout.propertyRow("Graphic", function() {
				var selected = ChaincastRenderer.clampGraphic(style.get());
				if (ImGui.beginCombo("##chain_style", ChaincastRenderer.GRAPHIC_LABELS[selected])) {
					var group = 0;
					for (i in 0...ChaincastRenderer.GRAPHIC_COUNT) {
						if (group < ChaincastRenderer.GRAPHIC_FIRST.length && i == ChaincastRenderer.GRAPHIC_FIRST[group]) {
							ImGui.separatorText(ChaincastRenderer.GRAPHIC_GROUPS[group]);
							group++;
						}
						if (ImGui.selectable(ChaincastRenderer.GRAPHIC_ITEMS[i], selected == i)) {
							style.set(i);
							sizeDirty = true;
							SettingsStore.markDirty();
						}
					}
					ImGui.endCombo();
				}
			});
		});
		if (style.get() >= ChaincastRenderer.STYLE_COUNT)
			ImGui.textWrapped("This graphic is drawn by the matching Chaincast module, in this window's graphic band. The module's own window below is separate.");
		if (ChaincastRenderer.isFlagship(style.get()))
			ImGui.textWrapped("Four illuminated segments track Chaincast. The center checks the linked skill: check = off cooldown; X = cooldown with seconds remaining. ? = no current data. The ring fills as cooldown recovers. This does not check resource cost or range.");
	}

	/** Stable link: explicit spend selection, otherwise the first weapon in the list. */
	public function linkedSkillId():String {
		if (spendId != null && spendId.length > 0) return spendId;
		if (rotation != null) for (id in rotation)
			if (isWeaponSnap(GeauxCache.findActionSkillSnap(id))) return id;
		return "";
	}

	public function drawSettings():Void {
		ImGui.textWrapped("Four skill procs charge Chaincast. At full stacks, the next weapon skill spends it and triggers Conduits. The center seal shows the linked skill's own cooldown. The stack badge tracks the talent.");
		UiLayout.propertyGrid("##chain_settings_props", function() {
			UiLayout.propertyRow("Badge", function() {
				if (ImGui.checkbox("Show stack count##chain_badge", showStackBadge))
					SettingsStore.markDirty();
			});
			UiLayout.propertyRow("Title", function() {
				if (ImGui.inputText("##chain_title", titleBuf, TITLE_BUF)) {
					title = bytesToString(titleBuf, TITLE_BUF);
					SettingsStore.markDirty();
				}
			});
		});
		drawRotationEditor();
		modules.drawHub();
	}

	/** Skills the legacy hint list and the Skill Watch module both read. */
	public function drawRotationEditor():Void {
		ImGui.separatorText("Next-cast list");
		ImGui.textWrapped("Pick from your action bar and class skills. Highlight is a reminder only.");
		var i = 0;
		while (i < rotation.length) {
			var id = rotation[i];
			var snap = GeauxCache.findActionSkillSnap(id);
			var lab = snapLabel(snap, id);
			ImGui.alignTextToFramePadding();
			ImGui.text((i + 1) + ". " + lab);
			ImGui.sameLine();
			if (ImGui.smallButton("Up##chup" + i) && i > 0) {
				var tmp = rotation[i - 1];
				rotation[i - 1] = rotation[i];
				rotation[i] = tmp;
				SettingsStore.markDirty();
			}
			ImGui.sameLine();
			if (ImGui.smallButton("Dn##chdn" + i) && i < rotation.length - 1) {
				var tmp = rotation[i + 1];
				rotation[i + 1] = rotation[i];
				rotation[i] = tmp;
				SettingsStore.markDirty();
			}
			ImGui.sameLine();
			if (ImGui.smallButton("X##chrm" + i)) {
				if (spendId == id)
					spendId = "";
				rotation.splice(i, 1);
				SettingsStore.markDirty();
				continue;
			}
			i++;
		}
		if (rotation.length < MAX_ROT) {
			var preview = "Add skill";
			if (ImGui.beginCombo("##chain_add", preview)) {
				var seen = new Map<String, Bool>();
				addComboSnaps(GeauxCache.weapons, seen);
				addComboSnaps(GeauxCache.classSkills, seen);
				addComboSnaps(GeauxCache.slots, seen);
				addComboSnaps(GeauxCache.signatures, seen);
				ImGui.endCombo();
			}
		}
		var spendPrev = spendId.length > 0 ? snapLabel(GeauxCache.findActionSkillSnap(spendId), spendId) : "(first weapon in list)";
		if (ImGui.beginCombo("Linked skill / spend on##chain_spend", spendPrev)) {
			if (ImGui.selectable("(first weapon in list)", spendId.length == 0)) {
				spendId = "";
				SettingsStore.markDirty();
			}
			for (id in rotation) {
				if (ImGui.selectable(snapLabel(GeauxCache.findActionSkillSnap(id), id) + "##chain_spend_" + id, spendId == id)) {
					spendId = GeauxCache.coerceSkillId(id);
					if (spendId.length == 0)
						spendId = GeauxCache.sanitizeSkillId(id);
					SettingsStore.markDirty();
				}
			}
			ImGui.endCombo();
		}
	}

	function addComboSnaps(list:Array<GeauxSlotSnap>, seen:Map<String, Bool>):Void {
		if (list == null)
			return;
		for (s in list) {
			if (s == null || !s.present || s.id == null || s.id.length == 0)
				continue;
			if (seen.exists(s.id))
				continue;
			seen.set(s.id, true);
			if (rotation.indexOf(s.id) >= 0)
				continue;
			var g = s.group != null ? s.group : "";
			if (g != "WEP" && g != "BAR" && g != "CLS" && g != "SIG" && g != "")
				continue;
			if (ImGui.selectable(snapLabel(s, s.id) + "##chain_add_" + s.id, false)) {
				var addId = GeauxCache.coerceSkillId(s.id);
				if (addId.length == 0)
					addId = GeauxCache.sanitizeSkillId(s.id);
				if (addId.length > 0)
					rotation.push(addId);
				SettingsStore.markDirty();
			}
		}
	}

	public static function snapLabel(snap:GeauxSlotSnap, id:String):String {
		var catalog = solarflare.cdb.AuraCatalog.label(snap != null ? snap.id : id);
		if (catalog != null && catalog.length > 0)
			return catalog;
		if (snap != null && snap.label != null && snap.label.length > 0) {
			var lab = snap.label;
			if (lab.indexOf("{") < 0 && lab.toLowerCase().indexOf("bytes") < 0 && lab.indexOf("haxe.io") < 0)
				return lab;
		}
		var clean = GeauxCache.coerceSkillId(id);
		if (clean.length == 0)
			clean = GeauxCache.sanitizeSkillId(id);
		var short = GeauxCache.shortLabel(clean.length > 0 ? clean : id);
		if (short != null && short.length > 0)
			return short;
		var shown = EngineSkillId.display(clean.length > 0 ? clean : id);
		if (shown != null && shown.length > 0 && shown.indexOf("{") < 0 && shown.toLowerCase().indexOf("bytes") < 0)
			return shown;
		return "";
	}

	static function fillBuf(buf:hl.Bytes, cap:Int, s:String):Void ByteUtil.fillBuf(buf, cap, s);

	static function bytesToString(buf:hl.Bytes, max:Int):String {
		return ByteUtil.readString(buf, max);
	}

	public static function isWeaponSnap(snap:GeauxSlotSnap):Bool {
		if (snap == null)
			return false;
		var g = snap.group != null ? snap.group : "";
		return g == "WEP" || g == "BAR";
	}
}

/** Offsets of the combined window's bands (see ChaincastOverlay.layout). */
class ChaincastLayout {
	public var rowW:Single = 0;
	public var headH:Single = 0;
	public var timerY:Single = 0;
	public var headY:Single = 0;
	public var hintsY:Single = 0;
	public var contentH:Single = 0;
	public var rows:Int = 0;

	public function new() {}
}

/**
 * Movable/resizable block gauge for mage Chaincast stacks.
 * Reads ChaincastCache only — never live status objects from the draw loop.
 */
class ChaincastOverlay {
	/** Cached callbacks; current UI configuration and frozen snaps are refreshed per draw. */
	var hudCfg:ChaincastConfig;
	var hudBodyFn:imgui.Structs.ImVec2->Void;
	var hudHideFn:Void->Void;
	var hudResizeFn:Single->Single->Void;
	var hudWindowFn:Void->Void;

	static inline var FLAGS:Int = ImGuiWindowFlags.NoTitleBar | ImGuiWindowFlags.NoCollapse
		| ImGuiWindowFlags.NoScrollbar | ImGuiWindowFlags.NoScrollWithMouse;
	static inline var PAD:Single = 6;
	/** Content inset inside the window body. */
	static inline var INSET:Single = 4;
	static inline var HEAD_H:Single = 30;
	static inline var TIMER_H:Single = 38;
	static inline var HINT_H:Single = 22;
	static inline var GAP:Single = 3;
	/** Chain-time label reads over game art, so it runs larger than body text. */
	static inline var LABEL_FONT:Single = 17;

	var theme:Theme;
	var skillState = new ChaincastSkillState();
	var lay = new ChaincastLayout();

	public function new() {
		hudBodyFn = hudBody;
		hudHideFn = hudHide;
		hudResizeFn = hudResize;
		hudWindowFn = hudWindow;

		theme = new Theme()
			.varV(ImGuiStyleVar.WindowPadding, ImGui.vec2(PAD, PAD))
			.varF(ImGuiStyleVar.WindowRounding, 8)
			.varF(ImGuiStyleVar.WindowBorderSize, 0)
			.color(ImGuiCol.WindowBg, ImGui.vec4(0.05, 0.07, 0.12, 0.55))
			.color(ImGuiCol.Border, ImGui.vec4(0.35, 0.55, 0.90, 0.35))
			.color(ImGuiCol.ResizeGrip, ImGui.vec4(0.45, 0.65, 0.95, 0.40));
	}

	public function draw(cfg:ChaincastConfig):Void {
		if (cfg == null)
			return;
		if(!solarflare.ResourceCapabilities.current.chaincast) return;
		// Modules own their windows and visibility; the combined window below is just one more consumer.
		if (cfg.modules != null)
			cfg.modules.draw();
		if (cfg.hidden.get())
			return;
		if (!ChaincastCache.active)
			return;
		hudCfg = cfg;
		theme.wrap(hudWindowFn);
	}

	public var openBuilder:Void->Void;

	/**
	 * The single layout of the combined window. drawWindow, hudBody and hudResize all read it, so the
	 * rail, the timer band and the hint rows sit at fixed offsets and the window height never depends on
	 * transient state (the chain timer is a reserved band, not an insertion above the rail).
	 */
	function layout(cfg:ChaincastConfig, w:Single):ChaincastLayout {
		var rows:Int = cfg.rotation != null ? cfg.rotation.length : 0;
		lay.rowW = w - INSET * 2;
		var g = cfg.style.get();
		lay.headH = g >= ChaincastRenderer.STYLE_COUNT && cfg.modules != null ? cfg.modules.graphicHeight(ChaincastRenderer.clampGraphic(g))
			: ChaincastRenderer.headHeight(g, lay.rowW);
		lay.timerY = INSET;
		lay.headY = lay.timerY + TIMER_H + GAP;
		lay.hintsY = lay.headY + lay.headH + GAP;
		lay.rows = rows;
		lay.contentH = (rows > 0 ? lay.hintsY + rows * (HINT_H + GAP) - GAP : lay.headY + lay.headH) + INSET;
		return lay;
	}

	function drawWindow(cfg:ChaincastConfig):Void {
		var w:Single = Math.max(ChaincastConfig.MIN_W, Math.min(ChaincastConfig.MAX_W, cfg.width.get()));
		var h:Single = Math.max(layout(cfg, w).contentH, cfg.height.get());
		hudCfg = cfg;
		solarflare.ui.HUDWidgetWindow.draw("SolarFlare Chaincast", "Chaincast", cfg.chrome, w, h, hudBodyFn, openBuilder, hudHideFn, false, null, hudResizeFn);
		hudCfg = null;
	}

	function drawHead(cfg:ChaincastConfig, rowW:Single, rowH:Single):Void {
		var showBadge = cfg == null || cfg.showStackBadge == null || cfg.showStackBadge.get();
		var graphic = cfg.style.get();
		if (graphic >= ChaincastRenderer.STYLE_COUNT && cfg.modules != null) {
			var gp = ImGui.getCursorScreenPos();
			ImGui.dummy(ImGui.vec2(rowW, rowH));
			cfg.modules.drawGraphic(ChaincastRenderer.clampGraphic(graphic), gp.x, gp.y, rowW, rowH, showBadge);
			return;
		}
		var stacks = ChaincastCache.valid ? ChaincastCache.current : 0;
		var ready = ChaincastCache.ready;
		var pulse = ready || ChaincastCache.pulseActive();
		if (ChaincastRenderer.isFlagship(cfg.style.get())) {
			var id = cfg.linkedSkillId();
			var snap = GeauxCache.findActionSkillSnap(id);
			skillState.update(id.length > 0, snap != null && snap.present, snap != null && snap.cooldownValid,
				snap != null && snap.ready, snap != null ? snap.cdLeft : 0, snap != null ? snap.cdMax : 0);
		}
		ChaincastRenderer.drawHead(rowW, rowH, stacks, ready, showBadge, pulse, cfg.style.get(), skillState);
	}

	/** Always occupies its band; while no chain timer runs it shows a dim empty track instead. */
	static function drawTimer(rowW:Single, rowH:Single, live:Bool):Void {
		var origin = ImGui.getCursorScreenPos();
		var dl = ImGui.getWindowDrawList();
		var left = live ? ChaincastCache.remainLeft : 0;
		var prog = live ? ChaincastCache.remainProg : 0;
		if (prog < 0)
			prog = 0;
		if (prog > 1)
			prog = 1;
		var label = live ? "CHAIN TIME REMAINING: " + formatReadyLeft(left) + "s" : "CHAIN TIME";
		var dim:Single = live ? 1 : 0.38;
		ImGui.pushFont(ImGui.getFont(), LABEL_FONT);
		var ts = ImGui.calcTextSize(label);
		ImGui.ImDrawList_AddText_Vec2(dl, ImGui.vec2(origin.x + 3, origin.y + 1), u32(0, 0, 0, 0.85 * dim), label);
		ImGui.ImDrawList_AddText_Vec2(dl, ImGui.vec2(origin.x + 2, origin.y), u32(0.75, 0.88, 1.0, 0.98 * dim), label);
		ImGui.popFont();
		var barY:Single = origin.y + ts.y + 2;
		var barH:Single = rowH - ts.y - 4;
		if (barH < 6)
			barH = 6;
		var x1:Single = origin.x + rowW;
		var y1:Single = barY + barH;
		ImGui.ImDrawList_AddRectFilled(dl, ImGui.vec2(origin.x, barY), ImGui.vec2(x1, y1), u32(0.06, 0.08, 0.12, 0.95), 3);
		var fillW:Single = rowW * prog;
		if (fillW > 1)
			ImGui.ImDrawList_AddRectFilledMultiColor(dl, ImGui.vec2(origin.x, barY), ImGui.vec2(origin.x + fillW, y1),
				u32(0.15, 0.45, 0.95, 0.90),
				u32(0.45, 0.85, 1.0, 0.90),
				u32(0.20, 0.40, 0.85, 0.75),
				u32(0.10, 0.25, 0.55, 0.75));
		ImGui.dummy(ImGui.vec2(rowW, rowH));
	}

	static function drawHints(cfg:ChaincastConfig, rowW:Single):Void {
		var hi = highlightIndex(cfg);
		var i = 0;
		while (i < cfg.rotation.length) {
			var id = cfg.rotation[i];
			var snap = GeauxCache.findActionSkillSnap(id);
			var lab = ChaincastConfig.snapLabel(snap, id);
			var known = snap != null && snap.present && snap.cooldownValid;
			var active = i == hi;
			var prefix = "[" + Std.string(i + 1) + "] ";
			var tail = active && ChaincastCache.ready ? "  [CHAIN TARGET]" : "";
			if (!known)
				tail += "  no data";
			else if (!snap.ready)
				tail += snap.cdLeft > 0.05 ? "  " + formatReadyLeft(snap.cdLeft) + "s" : "  on cooldown";
			else
				tail += snap.affordable ? "  ready" : "  off cooldown";
			var col = active ? u32(0.45, 0.95, 1.0, 1) : u32(0.70, 0.78, 0.88, 0.72);
			var origin = ImGui.getCursorScreenPos();
			var dl = ImGui.getWindowDrawList();
			var icon:hl.I64 = 0;
			if (snap != null) {
				if (snap.iconId != null && snap.iconId.length > 0)
					icon = GameIcons.get(snap.iconId);
				if (icon == 0 && snap.iconCandidates != null) {
					for (c in snap.iconCandidates) {
						icon = GameIcons.get(c);
						if (icon.toInt() != 0)
							break;
					}
				}
			}
			if (icon.toInt() != 0)
				GameIcons.draw(dl, icon, origin.x, origin.y, 18, active ? 0xFFFFFFFF : u32(1, 1, 1, 0.45));
			ImGui.ImDrawList_AddText_Vec2(dl, ImGui.vec2(origin.x + 22, origin.y + 2), col, prefix + lab + tail);
			ImGui.dummy(ImGui.vec2(rowW, 22));
			i++;
		}
	}

	static function highlightIndex(cfg:ChaincastConfig):Int {
		if (cfg == null || cfg.rotation == null || cfg.rotation.length == 0)
			return -1;
		if (ChaincastCache.ready) {
			if (cfg.spendId != null && cfg.spendId.length > 0) {
				var si = cfg.rotation.indexOf(cfg.spendId);
				if (si >= 0)
					return si;
			}
			var w = 0;
			while (w < cfg.rotation.length) {
				var snap = GeauxCache.findActionSkillSnap(cfg.rotation[w]);
				if (ChaincastConfig.isWeaponSnap(snap))
					return w;
				w++;
			}
			return 0;
		}
		var best = -1;
		var bestCd = 1e9;
		var j = 0;
		while (j < cfg.rotation.length) {
			var snap = GeauxCache.findActionSkillSnap(cfg.rotation[j]);
			if (snap != null && snap.present && snap.cooldownValid && snap.ready && snap.affordable) {
				var cd = snap.cdLeft;
				if (cd < bestCd) {
					bestCd = cd;
					best = j;
				}
			}
			j++;
		}
		return best;
	}

	static function formatReadyLeft(sec:Float):String {
		var n = sec;
		if (n < 0)
			n = 0;
		if (n >= 9.95)
			return Std.string(Std.int(Math.ceil(n)));
		var t = Math.floor(n * 10 + 0.5) / 10;
		return Std.string(t);
	}

	static function u32(r:Float, g:Float, b:Float, a:Float):Int {
		return ImGui.colorConvertFloat4ToU32(ImGui.vec4(r, g, b, a));
	}

	function hudBody(size:imgui.Structs.ImVec2):Void {
		var cfg = hudCfg;
		var L = layout(cfg, size.x);
		var p = ImGui.getCursorScreenPos();
		ImGui.dummy(size);
		// Chain time sits above the blocks in its own reserved band.
		ImGui.setCursorScreenPos(ImGui.vec2(p.x + INSET, p.y + L.timerY));
		drawTimer(L.rowW, TIMER_H, ChaincastCache.remainValid);
		ImGui.setCursorScreenPos(ImGui.vec2(p.x + INSET, p.y + L.headY));
		drawHead(cfg, L.rowW, L.headH);
		if (L.rows > 0) {
			ImGui.setCursorScreenPos(ImGui.vec2(p.x + INSET, p.y + L.hintsY));
			drawHints(cfg, L.rowW);
		}
	}

	function hudHide():Void {
		var cfg = hudCfg;
		cfg.hidden.set(true); SettingsStore.markDirty();
	}

	/** Persist what the player asked for; the layout floor is applied when drawing, never baked in. */
	function hudResize(newW:Single, newH:Single):Void {
		var cfg = hudCfg;
		cfg.width.set(Math.max(ChaincastConfig.MIN_W, Math.min(ChaincastConfig.MAX_W, newW)));
		cfg.height.set(Math.max(ChaincastConfig.MIN_H, Math.min(ChaincastConfig.MAX_H, newH)));
		SettingsStore.markDirty();
	}

	function hudWindow():Void { drawWindow(hudCfg); }
}
