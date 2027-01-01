package solarflare.ui;

import imgui.ImGui;
import imgui.Enums.ImGuiKey;
import imgui.Enums.ImGuiFocusedFlags;
import solarflare.quickmenu.QuickMenuActions.QuickMenuAction;
import solarflare.quickmenu.QuickMenuWindow;

class HubNavigation {
	static inline var BYTES = 192;
	static inline var PAYLOAD = "SF_HUB_FAVORITE";
	public final model = new HubNavModel();
	final host:ConfigPanel;
	final menu:QuickMenuWindow;
	final buffer = new hl.Bytes(BYTES);
	final payload = new hl.Bytes(1);
	var dragging:String;
	var detail:String;
	var query = "";
	var selected = 0;
	var editing = false;
	var cachedQuery:String;
	var cachedLanguage:String;
	var catalog:Array<QuickMenuAction>;
	var matches:Array<QuickMenuAction> = [];

	public function new(config:ConfigPanel) {
		host = config;
		menu = config.quickMenu;
		payload.setUI8(0, 1);
	}

	public function reset():Void {
		clearSearch();
		dragging = detail = null;
		model.resetPages();
		catalog = null;
		matches = [];
	}

	function clearSearch():Void {
		query = "";
		editing = false;
		selected = 0;
	}

	public function searching():Bool return query != "";

	static function eligible(a:QuickMenuAction):Bool {
		return a != null && HubNavModel.allowed(a.id, a.kind, a.panel != null);
	}

	static function ready(a:QuickMenuAction):Bool return a.ready == null || a.ready();

	static function title(a:QuickMenuAction):String {
		return StringTools.replace(StringTools.startsWith(a.id, "hub.") ? Loc.raw(a.section) : Loc.raw(a.caption), "##", "# #");
	}

	function pin(id:String):Void {
		model.toggle(id);
		SettingsStore.markDirty();
	}

	public function context(a:QuickMenuAction):Void {
		if (!eligible(a)) return;
		if (ImGui.menuItem(Loc.id(model.favorites.contains(a.id) ? "Unpin from F6" : "Pin to F6", "hub_pin"))) pin(a.id);
		if (StringTools.startsWith(a.id, "hub.")) {
			var key = ConfigPanel.moduleLauncher(Std.parseInt(a.id.substr(4)));
			var launch = key == null ? null : menu.findAction(key);
			if (launch != null && ImGui.menuItem(Loc.id(launch.caption, "hub_open"))) go(launch.id);
		}
	}

	function current():String return detail == null ? "hub." + host.profileUiTab() : detail;

	public function choose(id:Int):Void {
		var key = "hub." + id;
		model.remember(current(), key);
		model.visit(key);
		detail = null;
		clearSearch();
	}

	public function go(id:String, back:Bool = false):Void {
		var a = menu.findAction(id);
		if (!eligible(a) || !ready(a)) return;
		clearSearch();
		if (StringTools.startsWith(id, "hub.")) {
			if (back) host.restoreHubSection(Std.parseInt(id.substr(4)));
			else a.run();
			detail = null;
			return;
		}
		model.visit(id);
		if (a.panel != null || a.kind == "toggle" || a.kind == "slider") {
			if (!back) model.remember(current(), id);
			detail = id;
			host.expandHub();
		} else a.run();
	}

	function previous():Void {
		while (model.history.length > 0) {
			var id = model.history.pop();
			var a = menu.findAction(id);
			if (eligible(a) && ready(a) && id != current()) {
				go(id, true);
				return;
			}
		}
		detail = null;
	}

	function search(actions:Array<QuickMenuAction>):Void {
		if (catalog == actions && cachedQuery == query && cachedLanguage == Localization.language) return;
		catalog = actions;
		cachedLanguage = Localization.language;
		cachedQuery = query;
		selected = 0;
		var words = HubNavModel.words(query);
		var ranked = [];
		for (a in actions) {
			if (!eligible(a)) continue;
			var section = a.section + " " + Loc.raw(a.section);
			var score = HubNavModel.score(words, a.id, title(a) + " " + a.caption, section);
			if (score >= 0) ranked.push({a:a, score:score, order:ranked.length});
		}
		ranked.sort((x,y) -> x.score == y.score ? x.order - y.order : y.score - x.score);
		matches = [for (row in ranked) row.a];
	}

	/** Returns true while a search or a single setting occupies the module area. */
	public function draw(rail:Bool):Bool {
		var actions = menu.currentActions();
		var focused = ImGui.isWindowFocused(ImGuiFocusedFlags.RootAndChildWindows);
		var focus = focused && (ImGui.isKeyDown(ImGuiKey.LeftCtrl) || ImGui.isKeyDown(ImGuiKey.RightCtrl))
			&& ImGui.isKeyPressed(ImGuiKey.K, false);
		var hasBack = detail != null || model.history.length > 0;
		ImGui.beginDisabled(!hasBack);
		var back = UiChrome.ghostButton(Loc.id("Back", "hub_back"), ImGui.vec2(54, 24));
		ImGui.endDisabled();
		if (back) previous();
		ImGui.sameLine(0, 6);
		var clearing = focused && ImGui.isKeyPressed(ImGuiKey.Escape, false);
		var clear = query != "";
		ByteUtil.fillBuf(buffer, BYTES, query);
		ImGui.setNextItemWidth(Math.max(48, ImGui.getContentRegionAvail().x - 82 - (clear ? 34 : 0)));
		if (focus) ImGui.setKeyboardFocusHere();
		var wasEditing = editing;
		if (ImGui.inputTextWithHint("##hub_search", Loc.raw("Search") + "  (Ctrl+K)", buffer, BYTES))
			query = ByteUtil.readString(buffer, BYTES);
		editing = ImGui.isItemActive();
		var keys = focused && (editing || (wasEditing && ImGui.isItemDeactivated()));
		if (clear) {
			ImGui.sameLine(0, 6);
			if (ImGui.button("X###hub_clear", ImGui.vec2(28, 0))) clearSearch();
		}
		if (clearing) clearSearch();
		ImGui.sameLine(0, 6);
		recentMenu();
		if (StringTools.trim(query) != "") {
			var changed = cachedQuery != query || catalog != actions || cachedLanguage != Localization.language;
			search(actions);
			if (matches.length == 0) {
				ImGui.textDisabled(Loc.raw("No matches"));
				return true;
			}
			if (keys) {
				var move = ImGui.isKeyPressed(ImGuiKey.DownArrow) ? 1 : ImGui.isKeyPressed(ImGuiKey.UpArrow) ? -1 : 0;
				selected = (selected + move + matches.length) % matches.length;
				if (move != 0) changed = true;
				if (ImGui.isKeyPressed(ImGuiKey.Enter, false)) {
					go(matches[selected].id);
					return true;
				}
			}
			UiScope.child("##hub_results", ImGui.vec2(0, 320), function() {
				var rowSize = ImGui.vec2(ImGui.getContentRegionAvail().x, 26);
				for (i in 0...matches.length) {
					if (!(i == selected && changed) && !ImGui.isRectVisible(rowSize)) {
						ImGui.dummy(rowSize);
						continue;
					}
					var a = matches[i];
					var width = Math.max(48, ImGui.getContentRegionAvail().x - 36);
					var caption = title(a);
					if (!rail && !StringTools.startsWith(a.id, "hub.")) caption = Loc.raw(a.section) + "   /   " + caption;
					var enabled = ready(a);
					ImGui.beginDisabled(!enabled);
					var clicked = UiChrome.navButton(UiChrome.fitText(caption, width - 20) + "###hub_hit_" + a.id,
						i == selected, ImGui.vec2(width, 26));
					ImGui.endDisabled();
					if (i == selected && changed) ImGui.setScrollHereY();
					if (ImGui.isItemHovered()) ImGui.setTooltip(caption);
					menu.offerQuickAdd(a.id);
					ImGui.sameLine(0, 6);
					pinButton(a.id);
					if (clicked) go(a.id);
				}
			});
			return true;
		}
		shortcuts(rail);
		if (detail == null || rail) return false;
		var a = menu.findAction(detail);
		if (!eligible(a)) {
			detail = null;
			return false;
		}
		ImGui.separator();
		pinButton(a.id);
		ImGui.sameLine(0, 6);
		ImGui.textWrapped(Loc.raw(a.section) + "   /   " + title(a));
		if (!ready(a)) ImGui.textDisabled(Loc.raw("Unavailable"));
		else if (a.panel != null) UiScope.guard("F6 / " + a.id, a.panel);
		else if (a.kind == "slider") QuickMenuWindow.liveSlider(a, title(a), "##hub_value_" + a.id, ImGui.getContentRegionAvail().x);
		else {
			var checked = a.read();
			if (UiChrome.toggleTile("##hub_value_" + a.id, title(a), checked, ImGui.getContentRegionAvail().x, 32, false, true, true)) {
				a.write(!checked);
				SettingsStore.markDirty();
			}
		}
		return true;
	}

	function pinButton(id:String):Void {
		var pinned = model.favorites.contains(id);
		if (ImGui.invisibleButton("##hub_pin_" + id, ImGui.vec2(28, 26))) pin(id);
		var at = ImGui.getItemRectMin();
		var theme = ThemePalette.current();
		var color = ImGui.colorConvertFloat4ToU32(pinned || ImGui.isItemHovered() ? theme.accent : theme.textDisabled);
		var dl = ImGui.getWindowDrawList();
		var previous = ImGui.vec2(at.x + 14, at.y + 4);
		for (i in 1...11) {
			var angle = Math.PI * i / 5;
			var radius = i % 2 == 0 ? 9 : 4.5;
			var pt = ImGui.vec2(at.x + 14 + radius * Math.sin(angle), at.y + 13 - radius * Math.cos(angle));
			ImGui.ImDrawList_AddLine(dl, previous, pt, color, pinned ? 2 : 1);
			previous = pt;
		}
		if (ImGui.isItemHovered()) ImGui.setTooltip(Loc.raw(pinned ? "Unpin from F6" : "Pin to F6"));
	}

	function recentMenu():Void {
		var hasRecent = false;
		for (id in model.recent) {
			if (eligible(menu.findAction(id))) {
				hasRecent = true;
				break;
			}
		}
		ImGui.beginDisabled(!hasRecent);
		var open = UiChrome.ghostButton(Loc.id("Recent", "hub_recent"), ImGui.vec2(76, 24));
		ImGui.endDisabled();
		if (open) ImGui.openPopup("##hub_recent_list");
		if (!ImGui.beginPopup("##hub_recent_list")) return;
		for (id in model.recent.copy()) {
			var a = menu.findAction(id);
			if (eligible(a) && ImGui.menuItem(title(a) + "###recent_" + id, null, false, ready(a))) go(id);
		}
		ImGui.endPopup();
	}

	function shortcuts(rail:Bool):Void {
		if (model.favorites.length == 0) return;
		if (ImGui.getDragDropPayload() == null) dragging = null;
		var count = rail ? 1 : Std.int(Math.max(1, Math.min(4, Math.floor(ImGui.getContentRegionAvail().x / 126))));
		if (model.favorites.length > count * 2)
			UiScope.child("##hub_favorites", ImGui.vec2(0, 84), () -> drawPins(count));
		else drawPins(count);
	}

	function drawPins(count:Int):Void {
		var width = ImGui.getContentRegionAvail().x;
		var ids = model.favorites.copy();
		var cell = Math.max(50, (width + 6) / Math.min(count, ids.length) - 6);
		for (i in 0...ids.length) {
			if (i % count != 0) ImGui.sameLine(0, 6);
			var id = ids[i];
			var a = menu.findAction(id);
			var valid = eligible(a);
			// Keep unavailable pins draggable and right-clickable so they can still be removed.
			var available = valid && ready(a);
			var label = available ? title(a) : Loc.raw("Unavailable");
			if (UiChrome.navButton(UiChrome.fitText(label, cell - 22) + "###fav_" + id, available && id == current(), ImGui.vec2(cell, 26)) && available) go(id);
			if (ImGui.isItemHovered()) ImGui.setTooltip((valid ? title(a) : id) + "\n" + Loc.raw("Drag to reorder"));
			if (ImGui.beginDragDropSource()) {
				dragging = id;
				ImGui.setDragDropPayload(PAYLOAD, payload, 1);
				ImGui.textUnformatted(label);
				ImGui.endDragDropSource();
			}
			if (dragging != null && ImGui.beginDragDropTarget()) {
				var drop = ImGui.acceptDragDropPayload(PAYLOAD);
				if (drop != null && ImGui.ImGuiPayload_IsDelivery(drop) && model.move(dragging, id)) SettingsStore.markDirty();
				ImGui.endDragDropTarget();
			}
			if (valid) menu.offerQuickAdd(id);
			else if (ImGui.beginPopupContextItem("##fav_remove_" + id, imgui.Enums.ImGuiPopupFlags.MouseButtonRight)) {
				if (ImGui.menuItem(Loc.raw("Unpin from F6"))) pin(id);
				ImGui.endPopup();
			}
		}
	}
}
