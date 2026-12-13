package solarflare.combatlog;

import solarflare.ui.HudChrome;
import solarflare.ui.ImGuiLists;
import imgui.ImGui;
import imgui.Enums.ImGuiCol;
import imgui.Enums.ImGuiCond;
import imgui.Enums.ImGuiStyleVar;
import imgui.Enums.ImGuiTableColumnFlags;
import imgui.Enums.ImGuiTableFlags;
import imgui.Enums.ImGuiWindowFlags;
import imgui.Theme;

/**
 * Scrolling combat log. Draws snapshots from CombatLogCache only.
 */
class CombatLogOverlay {
	static inline var FLAGS:Int = ImGuiWindowFlags.NoTitleBar | ImGuiWindowFlags.NoCollapse
		| ImGuiWindowFlags.NoScrollbar | ImGuiWindowFlags.NoScrollWithMouse;
	static inline var RESIZE_INSET:Single = 8;
	static inline var RESIZE_FOOTER:Single = HudChrome.RESIZE_GRIP + RESIZE_INSET + 4;
	static inline var MIN_W:Single = 280;
	static inline var MIN_H:Single = 120;
	static inline var MAX_W:Single = 2400;
	static inline var MAX_H:Single = 1400;

	var theme:Theme;

	public function new() {
		theme = new Theme()
			.varV(ImGuiStyleVar.WindowPadding, ImGui.vec2(8, 6))
			.varV(ImGuiStyleVar.ItemSpacing, ImGui.vec2(4, 2))
			.varF(ImGuiStyleVar.WindowRounding, 6)
			.varF(ImGuiStyleVar.WindowBorderSize, 1.5)
			.color(ImGuiCol.WindowBg, ImGui.vec4(0.07, 0.08, 0.10, 0.88))
			.color(ImGuiCol.Border, ImGui.vec4(0.42, 0.62, 0.92, 0.55))
			.color(ImGuiCol.ChildBg, ImGui.vec4(0.05, 0.06, 0.08, 0.55))
			.color(ImGuiCol.TableHeaderBg, ImGui.vec4(0.12, 0.14, 0.18, 0.9))
			.color(ImGuiCol.TableRowBg, ImGui.vec4(0.06, 0.07, 0.09, 0.35))
			.color(ImGuiCol.TableRowBgAlt, ImGui.vec4(0.09, 0.10, 0.13, 0.45));
	}

	public function draw(cfg:CombatLogConfig):Void {
		if (cfg == null || cfg.hidden.get())
			return;
		theme.wrap(() -> drawWindow(cfg));
	}

	function drawWindow(cfg:CombatLogConfig):Void {
		var trans = cfg.chrome != null && cfg.chrome.isTransparent();
		var w:Single = Math.max(MIN_W, Math.min(MAX_W, cfg.width.get()));
		var h:Single = Math.max(MIN_H, Math.min(MAX_H, cfg.height.get()));
		ImGui.setNextWindowBgAlpha(trans ? 0 : 0.88);
		var collapsed = cfg.chrome != null && cfg.chrome.isCollapsed();
		ImGui.setNextWindowSizeConstraints(
			ImGui.vec2(collapsed ? HudChrome.SUN + HudChrome.CLOSE + 18 : MIN_W,
				collapsed ? HudChrome.STRIP + 6 : MIN_H), ImGui.vec2(MAX_W, MAX_H));
		if (cfg.chrome != null && cfg.chrome.takeExpandDirty())
			cfg.sizeDirty = true;
		ImGui.setNextWindowSize(ImGui.vec2(w, h), cfg.sizeDirty ? ImGuiCond.Always : ImGuiCond.FirstUseEver);
		cfg.sizeDirty = false;
		if (cfg.chrome != null) {
			cfg.chrome.clampToViewport();
			cfg.chrome.applyPos();
		}
		var flags = cfg.chrome != null ? cfg.chrome.windowFlagsKeepClicks(FLAGS) : FLAGS;
		var began = ImGui.begin("SolarFlare Combat Log", null, flags);
		var failure:Dynamic = null;
		try {
			if (began) {
				if (cfg.chrome == null || !cfg.chrome.isLocked()) {
					if (cfg.chrome != null)
						cfg.chrome.capturePos();
				}
				if (cfg.chrome == null || cfg.chrome.beginBody(function() {
					cfg.hidden.set(true);
					solarflare.ui.SettingsStore.markDirty();
				}, null, "Combat Log", false, ImGuiWindowFlags.NoScrollWithMouse, 0, RESIZE_FOOTER)) {
					var rows = CombatLogCache.linesForDraw(cfg);
					var avail = ImGui.getContentRegionAvail();
					drawRows(rows, avail.x, avail.y);
				}
				if (cfg.chrome != null) {
					cfg.chrome.closeBodyChild();
					cfg.chrome.drawResizeCorner("combat_log", !cfg.chrome.isLocked(),
						MIN_W, MIN_H, MAX_W, MAX_H, function(nextW:Single, nextH:Single) {
							cfg.width.set(nextW);
							cfg.height.set(nextH);
							solarflare.ui.SettingsStore.markDirty();
						}, RESIZE_INSET);
					cfg.chrome.pollTransparentSurfaceDrag("combat_log", !cfg.chrome.isLocked());
				}
			}
		} catch (e:Dynamic) failure = e;
		// End must run on every path or later overlays submit into this window.
		HudChrome.endOverlayWindow(began, cfg.chrome);
		if (failure != null) solarflare.ui.UiScope.reportOnce("window", "combat_log", failure);
	}

	var sortCol:Int = -1;
	var sortAsc:Bool = true;

	function drawRows(rows:Array<CombatLogLine>, width:Single, height:Single):Void {
		var tbl = ImGuiTableFlags.RowBg | ImGuiTableFlags.SizingStretchProp
			| ImGuiTableFlags.NoPadOuterX | ImGuiTableFlags.Hideable | ImGuiTableFlags.Resizable
			| ImGuiTableFlags.BordersInnerV | ImGuiTableFlags.ScrollY | ImGuiTableFlags.Sortable;
		var hits = CombatLogCache.damageEnabled();
		if (!ImGui.beginTable(hits ? "clog_local" : "clog_activity", hits ? 8 : 4, tbl, ImGui.vec2(width, height)))
			return;
		// ScrollY gives the table its own child window; EndTable must close it before the body child.
		var failure:Dynamic = null;
		try
			drawRowsBody(rows)
		catch (e:Dynamic)
			failure = e;
		ImGui.endTable();
		if (failure != null)
			throw failure;
	}

	function drawRowsBody(rows:Array<CombatLogLine>):Void {
		ImGui.tableSetupColumn("Time", ImGuiTableColumnFlags.WidthFixed | ImGuiTableColumnFlags.DefaultSort, 62);
		ImGui.tableSetupColumn("Type", ImGuiTableColumnFlags.WidthFixed, 58);
		ImGui.tableSetupColumn("Owner", ImGuiTableColumnFlags.WidthStretch, 0.35);
		ImGui.tableSetupColumn("Skill / status", ImGuiTableColumnFlags.WidthStretch, 0.45);
		if (CombatLogCache.damageEnabled()) {
			ImGui.tableSetupColumn("Target", ImGuiTableColumnFlags.WidthStretch, 0.30);
			ImGui.tableSetupColumn("Damage", ImGuiTableColumnFlags.WidthFixed, 64);
			ImGui.tableSetupColumn("Crit", ImGuiTableColumnFlags.WidthFixed, 40);
			ImGui.tableSetupColumn("HP", ImGuiTableColumnFlags.WidthFixed, 64);
		}
		ImGui.tableSetupScrollFreeze(0, 1);
		ImGui.tableHeadersRow();

		var specs = ImGui.tableGetSortSpecs();
		if (specs != null && ImGui.tableSortSpecsGetSpecsDirty(specs)) {
			var count = ImGui.tableSortSpecsGetSpecsCount(specs);
			if (count > 0) {
				sortCol = ImGui.tableSortSpecsGetColumnIndex(specs, 0);
				sortAsc = ImGui.tableSortSpecsGetSortDirection(specs, 0) == imgui.Enums.ImGuiSortDirection.Ascending;
			} else {
				sortCol = -1;
			}
			ImGui.tableSortSpecsSetSpecsDirty(specs, false);
		}

		var displayRows = rows;
		if (sortCol >= 0 && rows.length > 1) {
			displayRows = rows.copy();
			displayRows.sort(function(a, b) {
				var cmp = 0;
				switch (sortCol) {
					case 0:
						cmp = a.t < b.t ? -1 : (a.t > b.t ? 1 : 0);
					case 1:
						cmp = a.kind < b.kind ? -1 : (a.kind > b.kind ? 1 : 0);
					case 2:
						cmp = a.sourceName < b.sourceName ? -1 : (a.sourceName > b.sourceName ? 1 : 0);
					case 3:
						cmp = a.skillName < b.skillName ? -1 : (a.skillName > b.skillName ? 1 : 0);
					case 4:
						cmp = a.targetName < b.targetName ? -1 : (a.targetName > b.targetName ? 1 : 0);
					case 5:
						cmp = a.amount < b.amount ? -1 : (a.amount > b.amount ? 1 : 0);
					case 6:
						cmp = (a.crit ? 1 : 0) - (b.crit ? 1 : 0);
					case 7:
						cmp = a.targetHp < b.targetHp ? -1 : (a.targetHp > b.targetHp ? 1 : 0);
				}
				return sortAsc ? cmp : -cmp;
			});
		}

		ImGuiLists.forVisible(displayRows.length, function(i:Int) drawLine(displayRows[i]));
		if (sortCol <= 0 && ImGui.getScrollY() >= ImGui.getScrollMaxY() - 8)
			ImGui.setScrollHereY(1);
	}

	function drawLine(line:CombatLogLine):Void {
		ImGui.tableNextRow();
		var isCast = line.kind == CombatLogCache.KIND_CAST;
		var isHit = line.kind == CombatLogCache.KIND_HIT;
		var srcCol = roleColor(line.sourceRole);
		var tgtCol = roleColor(line.targetRole);
		if (line.kill)
			srcCol = ImGui.vec4(1.0, 0.55, 0.2, 1);
		else if (line.crit)
			srcCol = ImGui.vec4(1.0, 0.78, 0.28, 1);

		ImGui.tableNextColumn();
		ImGui.text(line.timeText());

		ImGui.tableNextColumn();
		textCol(kindColor(line), line.statusStart ? "Status" : kindLabel(line.kind));

		ImGui.tableNextColumn();
		textCol(srcCol, actorWithPlayer(line.sourceRole, line.sourceName, line.sourcePlayer));

		ImGui.tableNextColumn();
		var skill = isHit ? "" : (line.skillName.length > 0 ? line.skillName : (line.skillLabel.length > 0 ? line.skillLabel : line.skillId));
		textCol(ImGui.vec4(0.72, 0.76, 0.82, 1), skill);

		if (!CombatLogCache.damageEnabled()) return;
		ImGui.tableNextColumn();
		if (!isCast && line.targetName.length > 0)
			textCol(tgtCol, actorWithPlayer(line.targetRole, line.targetName, line.targetPlayer));
		else
			ImGui.text("");

		ImGui.tableNextColumn();
		if (isHit && line.amount > 0)
			textCol(ImGui.vec4(0.95, 0.95, 0.97, 1), Std.string(Std.int(line.amount)));
		else
			ImGui.text("");

		ImGui.tableNextColumn();
		if (line.crit) textCol(ImGui.vec4(1.0, 0.78, 0.28, 1), "crit"); else ImGui.text("");

		ImGui.tableNextColumn();
		ImGui.text(isCast ? "" : hpText(line));
	}

	static function actorWithPlayer(role:Int, name:String, player:String):String {
		var base = actorLabel(role, name);
		if (player != null && player.length > 0 && player != name && player != base)
			return base + " | " + player;
		return base;
	}

	static function kindLabel(kind:Int):String {
		if (kind == CombatLogCache.KIND_CAST)
			return "cast";
		if (kind == CombatLogCache.KIND_HIT)
			return "hit";
		if (kind == CombatLogCache.KIND_ENCOUNTER)
			return "rift";
		return "?";
	}

	static function kindColor(line:CombatLogLine):imgui.Structs.ImVec4 {
		if (line.kind == CombatLogCache.KIND_CAST)
			return ImGui.vec4(0.95, 0.78, 0.38, 1);
		if (line.kill)
			return ImGui.vec4(1.0, 0.55, 0.2, 1);
		if (line.crit)
			return ImGui.vec4(1.0, 0.78, 0.28, 1);
		return ImGui.vec4(0.78, 0.80, 0.84, 1);
	}

	static function drawFlags(line:CombatLogLine):Void {
		var first = true;
		if (line.crit) {
			textCol(ImGui.vec4(1.0, 0.78, 0.28, 1), "crit");
			first = false;
		}
		if (line.blocked) {
			if (!first)
				ImGui.sameLine();
			textCol(ImGui.vec4(0.62, 0.66, 0.72, 1), "block");
			first = false;
		}
		if (line.kill) {
			if (!first)
				ImGui.sameLine();
			textCol(ImGui.vec4(1.0, 0.55, 0.2, 1), "kill");
			first = false;
		}
		if (first)
			ImGui.text("");
	}

	static function hpText(line:CombatLogLine):String {
		if (line.targetMaxHp > 0)
			return Std.string(Std.int((line.targetHp / line.targetMaxHp) * 100)) + "%";
		if (line.targetHp > 0)
			return Std.string(Std.int(line.targetHp));
		return "";
	}

	static function actorLabel(role:Int, name:String):String {
		var n = name != null && name.length > 0 ? name : "?";
		if (role == CombatLogCache.ROLE_YOU)
			return "YOU";
		return n;
	}

	static function roleColor(role:Int):imgui.Structs.ImVec4 {
		if (role == CombatLogCache.ROLE_YOU)
			return ImGui.vec4(0.95, 0.82, 0.32, 1);
		if (role == CombatLogCache.ROLE_ENEMY)
			return ImGui.vec4(0.92, 0.38, 0.32, 1);
		if (role == CombatLogCache.ROLE_PLAYER)
			return ImGui.vec4(0.62, 0.68, 0.78, 1);
		return ImGui.vec4(0.72, 0.74, 0.78, 1);
	}

	static function textCol(col:imgui.Structs.ImVec4, s:String):Void {
		ImGui.textColored(col, s != null ? s : "");
	}
}
