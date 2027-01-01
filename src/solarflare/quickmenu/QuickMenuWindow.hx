package solarflare.quickmenu;

import imgui.ImGui;
import imgui.Enums.ImGuiCol;
import imgui.Enums.ImGuiKey;
import imgui.Enums.ImGuiPopupFlags;
import imgui.Enums.ImGuiStyleVar;
import imgui.Enums.ImGuiWindowFlags;
import imgui.Structs.ImVec4;
import imgui.ref.BoolRef;
import imgui.Enums.ImGuiChildFlags;
import imgui.Enums.ImGuiCond;
import imgui.Enums.ImGuiDir;
import imgui.Enums.ImGuiDragDropFlags;
import imgui.Enums.ImGuiTabBarFlags;
import imgui.Enums.ImGuiTabItemFlags;
import solarflare.ui.ThemePalette;
import solarflare.ui.UiActionQueue;
import solarflare.quickmenu.QuickMenuActions.QuickMenuAction;
import solarflare.quickmenu.QuickMenuModel.QuickMenuRow;
import solarflare.quickmenu.QuickMenuModel.QuickMenuTab;
import solarflare.quickmenu.QuickMenuModel.QuickMenuWidget;
import solarflare.ui.ByteUtil;
import solarflare.ui.CursorCaptureFix;
import solarflare.ui.Loc;
import solarflare.ui.SettingsStore;
import solarflare.ui.UiChrome;
import solarflare.ui.UiLayout;
import solarflare.ui.UiScope;

private typedef QuickMenuDrag = {
	var kind:String;
	var action:String;
	var row:QuickMenuRow;
	var widget:QuickMenuWidget;
}

class QuickMenuWindow {
	static inline var PAYLOAD = "SF_QUICK_MENU";
	static inline var LABEL_BYTES = 160;
	static final shortcuts = ["None", "F8", "F9", "F10", "F11"];
	static final shortcutKeys = [0, ImGuiKey.F8, ImGuiKey.F9, ImGuiKey.F10, ImGuiKey.F11];

	public final open = new BoolRef(false);
	public final model = new QuickMenuModel();
	public var editing = false;
	var actions:Array<QuickMenuAction> = [];
	var host:solarflare.ui.ConfigPanel;
	var catalog:QuickMenuActions;
	var sections:Array<String> = [];
	var entries:Map<String, Array<QuickMenuAction>> = [];
	var expanded:String;
	var embedded = false;
	var category = "All";
	static final categories = ["All", "Launchers", "Toggles", "Sliders / Values", "Settings", "Keybind", "Layout"];
	var actionById:Map<String, QuickMenuAction> = [];
	var selectedTab:QuickMenuTab;
	var selectedRow:QuickMenuRow;
	var selectedWidget:QuickMenuWidget;
	var pendingTab:QuickMenuTab;
	var scope = "Widget style";
	var drag:QuickMenuDrag;
	var mutation:Void->Void;
	var keyUsed = false;
	final labelBuffer = new hl.Bytes(LABEL_BYTES);
	final payloadBuffer = new hl.Bytes(1);
	final styles = new QuickMenuStyles();
	final searchBuffer = new hl.Bytes(LABEL_BYTES);
	var filter = "";
	var inspecting = false;
	var reveal:QuickMenuWidget;
	var resetInspector = false;
	var lastMode:Null<Bool>;

	public function new() {
		payloadBuffer.setUI8(0, 1);
	}

	public function bind(config:solarflare.ui.ConfigPanel):Void {
		host = config;
		catalog = new QuickMenuActions(config);
		actions = catalog.entries;
		sections = [];
		entries = [];
		for (action in actions) {
			if (!entries.exists(action.section)) {
				sections.push(action.section);
				entries.set(action.section, []);
			}
			entries.get(action.section).push(action);
		}
		actionById = [for (action in actions) action.id => action];
	}

	public function currentActions():Array<QuickMenuAction> {
		if (host != null && (catalog == null || !catalog.isCurrent())) bind(host);
		return actions;
	}

	public function findAction(id:String):QuickMenuAction return actionById.get(id);

	public function load(data:Dynamic):Void {
		model.load(data);
		expanded = null;
		catalog = null;
		category = "All";
		selectedTab = null;
		selectedRow = null;
		selectedWidget = null;
		pendingTab = null;
		drag = null;
		mutation = null;
		reveal = null;
		inspecting = false;
		filter = "";
		lastMode = null;
	}

	public function showEditor():Void {
		editing = true;
		open.set(true);
	}

	/** Adds a registered control from the context menu of the item just drawn. */
	public function offerQuickAdd(actionId:String, sectionMenu:Bool = false):Void {
		if (embedded) return;
		if (host != null && (catalog == null || (sectionMenu && ImGui.isItemClicked(1) && !catalog.isCurrent()))) bind(host);
		var action = actionById.get(actionId);
		if (action == null
				|| !ImGui.beginPopupContextItem("##qm_source_" + actionId, ImGuiPopupFlags.MouseButtonRight))
			return;
		if (host != null) host.hubNavigation.context(action);
		if (!model.supported) {
			ImGui.endPopup();
			return;
		}
		var pick = ImGui.menuItem(Loc.id("Add to Quick Menu", "qm_source_add")) ? action : null;
		if (sectionMenu) {
			ImGui.separator();
			ImGui.textDisabled(Loc.raw(action.section));
			for (kind in ["Launchers", "Toggles", "Sliders / Values", "Settings"]) {
				var options = [for (a in entries.get(action.section)) if (a.id != actionId && categoryFor(a) == kind) a];
				if (options.length == 0 || !ImGui.beginMenu(Loc.raw(kind))) continue;
				for (a in options)
					if (ImGui.menuItem(safeCaption(Loc.raw(a.caption)) + "###qm_pick_" + a.id)) pick = a;
				ImGui.endMenu();
			}
		} else if (StringTools.startsWith(actionId, "show.")) {
			var resource = actionId.substr(5);
			var related = switch (resource) {
				case "statuses": ["hub.11", "panel.11"];
				case "geaux": ["open.geaux", "panel.1"];
				default: ["resource." + resource, "options." + resource];
			};
			for (key in related) {
				var option = actionById.get(key);
				if (option != null && ImGui.menuItem(safeCaption(Loc.raw("Add to Quick Menu") + " / " + Loc.raw(option.caption)) + "###qm_related_" + key))
					pick = option;
			}
		}
		ImGui.endPopup();
		if (pick == null) return;
		action = pick;
		appendToSelection(action.kind, action.id);
		pendingTab = selectedTab;
		inspecting = true;
		showEditor();
	}

	public function draw():Void {
		if (!open.get()) return;
		currentActions();
		keyUsed = false;
		if (ImGui.getDragDropPayload() == null) drag = null;
		if (lastMode != editing) {
			lastMode = editing;
			pendingTab = selectedTab;
			ImGui.setNextWindowSize(editing ? ImGui.vec2(860, 600) : playSize(), ImGuiCond.FirstUseEver);
		}

		// Keep the original Play window's saved position and size independent of the editor.
		var title = Loc.id("Quick Menu", editing ? "SolarFlare.QuickMenu.Builder" : "SolarFlare.QuickMenu");
		ImGui.setNextWindowSizeConstraints(editing ? ImGui.vec2(430, 300) : ImGui.vec2(240, 115), ImGui.vec2(2000, 1300));
		UiChrome.pushCelShade();
		var accents = pushAccents();
		try {
			QuickMenuStyles.apply(model.style, "window", function() {
				var visible = ImGui.begin(title, open, CursorCaptureFix.windowFlags(ImGuiWindowFlags.NoDocking));
				try {
					if (visible) drawContents();
				} catch (error:Dynamic) {
					ImGui.end();
					throw error;
				}
				ImGui.end();
			}, true);
		} catch (error:Dynamic) {
			ImGui.popStyleColor(accents);
			UiChrome.popCelShade();
			throw error;
		}
		ImGui.popStyleColor(accents);
		UiChrome.popCelShade();
		if (mutation != null) {
			var apply = mutation;
			mutation = null;
			apply();
		}
	}

	/** Accent the controls the shared theme leaves blue, and keep text readable on hover. Saved styles still win. */
	static function pushAccents():Int {
		var theme = ThemePalette.current();
		var accent = theme.accent;
		var hover = mix(theme.cellBg, accent, 0.26);
		var active = mix(theme.cellBg, accent, 0.40);
		var colors = [
			{slot: ImGuiCol.SliderGrab, color: mix(theme.cellBg, accent, 0.78)},
			{slot: ImGuiCol.SliderGrabActive, color: accent},
			{slot: ImGuiCol.CheckMark, color: accent},
			{slot: ImGuiCol.ButtonHovered, color: hover},
			{slot: ImGuiCol.ButtonActive, color: active},
			{slot: ImGuiCol.FrameBgHovered, color: mix(theme.cellBg, accent, 0.14)},
			{slot: ImGuiCol.FrameBgActive, color: mix(theme.cellBg, accent, 0.20)},
			{slot: ImGuiCol.ResizeGrip, color: alpha(accent, 0.25)},
			{slot: ImGuiCol.ResizeGripHovered, color: alpha(accent, 0.60)},
			{slot: ImGuiCol.ResizeGripActive, color: accent}
		];
		for (entry in colors) ImGui.pushStyleColor(entry.slot, entry.color);
		return colors.length;
	}

	static function mix(a:ImVec4, b:ImVec4, t:Single):ImVec4
		return ImGui.vec4(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t, 1);

	static function alpha(color:ImVec4, value:Single):ImVec4 return ImGui.vec4(color.x, color.y, color.z, value);

	static function u32(color:ImVec4):Int return ImGui.colorConvertFloat4ToU32(color);

	function playSize():imgui.Structs.ImVec2 {
		var tab = selectedTab != null ? selectedTab : model.tabs[0];
		var width:Float = 280;
		var height:Float = 112 + ImGui.getFrameHeightWithSpacing();
		if (tab != null) for (row in tab.rows) {
			if (row.widgets.length == 0) continue;
			var cell:Float = 132;
			var line = Math.max(32, ImGui.getFrameHeight()) + 8;
			for (widget in row.widgets) {
				cell = Math.max(cell, ImGui.calcTextSize(captionFor(widget)).x + 42);
				// Play Mode sliders carry their caption above the track.
				if (widget.kind == "slider") line = Math.max(line, ImGui.getTextLineHeight() + ImGui.getFrameHeight() + 16);
			}
			width = Math.max(width, 60 + row.columns * (cell + 8));
			height += Math.ceil(row.widgets.length / row.columns) * line;
		}
		return ImGui.vec2(Math.min(920, width), Math.min(680, Math.max(154, height)));
	}

	function drawContents():Void {
		if (!model.supported) {
			ImGui.textWrapped(Loc.raw("This Quick Menu was saved by a newer version."));
			return;
		}
		if (editing) drawHeader();
		else {
			// Keep Edit outside the scrolling tab strip, including with many tabs or no tabs.
			var label = Loc.raw("Edit Mode");
			var available = ImGui.getContentRegionAvail().x;
			var width = Math.min(available, ImGui.calcTextSize(label).x + 24);
			ImGui.setCursorPosX(ImGui.getCursorPosX() + available - width);
			var shown = UiChrome.fitText(label, width - 12);
			if (modeButton(shown + "###qm_play_edit", width, 0)) mutation = showEditor;
			if (shown != label) tip("Edit Mode");
			if (ImGui.beginPopupContextWindow("##qm_mode", ImGuiPopupFlags.MouseButtonRight | ImGuiPopupFlags.NoOpenOverItems)) {
				var edit = ImGui.menuItem(Loc.id("Edit Mode", "qm_edit"));
				ImGui.endPopup();
				if (edit) mutation = showEditor;
			}
		}
		if (model.tabs.length == 0) {
			if (editing && UiChrome.ghostButton(Loc.id("Add Tab", "qm_first_tab"))) addTab();
			if (!editing) ImGui.textWrapped(Loc.raw("Add a tab in Edit Mode to start your Quick Menu."));
			return;
		}

		var available = ImGui.getContentRegionAvail();
		var side:Single = Math.max(310, Math.min(340, available.x * 0.40));
		var compact = available.x < side + 377 || available.y < 332;
		var flags = ImGuiTabBarFlags.FittingPolicyScroll | ImGuiTabBarFlags.DrawSelectedOverline;
		// The bar takes its height from the padding here, so it must match the tab items.
		ImGui.pushStyleVar(ImGuiStyleVar.FramePadding, ImGui.vec2(14, 8));
		var bar = ImGui.beginTabBar("##qm_tabs", flags);
		ImGui.popStyleVar();
		if (!bar) return;
		try {
			for (i in 0...model.tabs.length) {
				var tab = model.tabs[i];
				var label = tabCaption(tab, i);
				var itemFlags = pendingTab == tab ? ImGuiTabItemFlags.SetSelected : 0;
				if (UiChrome.beginTabItem(label + "###qm_tab_" + tab.id, itemFlags, true)) {
					if (pendingTab == null || pendingTab == tab) {
						pendingTab = null;
						UiScope.guard("Quick Menu tab", () -> drawTab(tab, compact, side));
					}
					ImGui.endTabItem();
				}
			}
			if (editing) {
				if (tabAction("+###qm_add_tab")) mutation = addTab;
				tip("Add Tab");
				if (compact && tabAction(Loc.id(inspecting ? "Back" : "Inspector", "qm_inspect")))
					inspecting = !inspecting;
			}
		} catch (error:Dynamic) {
			ImGui.endTabBar();
			throw error;
		}
		ImGui.endTabBar();
	}

	/** Trailing tab-strip action, sized like the tabs beside it. */
	static function tabAction(label:String):Bool {
		var theme = ThemePalette.current();
		ImGui.pushStyleVar(ImGuiStyleVar.FramePadding, ImGui.vec2(14, 8));
		ImGui.pushStyleVar(ImGuiStyleVar.TabRounding, 3);
		ImGui.pushStyleColor(ImGuiCol.Tab, theme.windowBg);
		ImGui.pushStyleColor(ImGuiCol.TabHovered, theme.border);
		ImGui.pushStyleColor(ImGuiCol.Text, theme.accent);
		var clicked = ImGui.tabItemButton(label, ImGuiTabItemFlags.Trailing);
		ImGui.popStyleColor(3);
		ImGui.popStyleVar(2);
		return clicked;
	}

	// One primary action switches between the editor and play views.
	static function modeButton(label:String, width:Single, height:Single):Bool {
		return UiChrome.accentButton(label, ImGui.vec2(width, height));
	}

	function drawHeader():Void {
		var play = ImGui.calcTextSize(Loc.raw("Play Mode")).x + 28;
		var save = ImGui.calcTextSize(Loc.raw("Save")).x + 24;
		var close = ImGui.calcTextSize(Loc.raw("Close")).x + 24;
		var width = ImGui.getContentRegionAvail().x;
		var title = Loc.raw("Builder");
		var tight = width < ImGui.calcTextSize(title).x + play + save + close + 32;
		if (tight) close = 30;
		var start = ImGui.getCursorPosX() + width - play - save - close - 12;
		var size = ImGui.calcTextSize(title);
		if (start > ImGui.getCursorPosX() + size.x + 22) {
			var accent = ThemePalette.current().accent;
			var p = ImGui.getCursorScreenPos();
			var dl = ImGui.getWindowDrawList();
			ImGui.dummy(ImGui.vec2(size.x + 18, 30));
			ImGui.ImDrawList_AddRectFilled(dl, ImGui.vec2(p.x, p.y + 2), ImGui.vec2(p.x + size.x + 18, p.y + 28),
				ImGui.colorConvertFloat4ToU32(ImGui.vec4(accent.x, accent.y, accent.z, 0.15)), 10);
			ImGui.ImDrawList_AddText_Vec2(dl, ImGui.vec2(p.x + 9, p.y + (30 - size.y) / 2), ImGui.colorConvertFloat4ToU32(accent), title);
			ImGui.sameLine(start);
		}
		if (modeButton(Loc.id("Play Mode", "qm_mode"), play, 30))
			mutation = () -> editing = false;
		ImGui.sameLine(0, 6);
		if (UiChrome.ghostButton(Loc.id("Save", "qm_save"), ImGui.vec2(save, 30))) UiActionQueue.save();
		ImGui.sameLine(0, 6);
		if (UiChrome.ghostButton(tight ? "X###qm_close" : Loc.id("Close", "qm_close"), ImGui.vec2(close, 30))) open.set(false);
		if (tight) tip("Close");
	}

	static function tabCaption(tab:QuickMenuTab, i:Int):String {
		return tab.label == "" ? Loc.raw("Tab") + " " + (i + 1) : safeCaption(tab.label);
	}

	function addTab():Void {
		pendingTab = model.addTab();
		inspecting = false;
		changed();
	}

	function drawTab(tab:QuickMenuTab, compact:Bool, side:Single):Void {
		if (selectedTab != tab) {
			selectedTab = tab;
			selectedRow = tab.rows[0];
			selectedWidget = null;
			inspecting = false;
			resetInspector = true;
		}
		if (!editing) {
			canvas(tab, 0, 0);
			return;
		}
		var height:Single = Math.max(80, ImGui.getContentRegionAvail().y);
		var removing = drag != null && drag.widget != null;
		if (compact) {
			if (inspecting) {
				UiChrome.celChild("##qm_inspector", ImGui.vec2(0, height), drawInspector);
				return;
			}
			// Keep drag sources and destinations together even at the minimum size.
			var tray = Math.min(Math.max(88, height * 0.46), 120);
			if (removing) dropZone(null, tray);
			else {
				ImGui.pushStyleVar(ImGuiStyleVar.WindowPadding, ImGui.vec2(8, 4));
				ImGui.pushStyleVar(ImGuiStyleVar.ItemSpacing, ImGui.vec2(6, 4));
				UiScope.child("##qm_tray", ImGui.vec2(0, tray), () -> drawPalette(true), ImGuiChildFlags.Borders);
				ImGui.popStyleVar(2);
			}
			canvas(tab, 0, 0);
			return;
		}
		canvas(tab, -side - 10, height);
		ImGui.sameLine(0, 10);
		UiScope.child("##qm_side", ImGui.vec2(0, height), function() {
			var paletteHeight = Math.max(170, Math.min(420, height * 0.50));
			UiChrome.celChild("##qm_palette", ImGui.vec2(0, paletteHeight), () -> drawPalette(false));
			if (removing) dropZone(null, 32);
			UiChrome.celChild("##qm_inspector", ImGui.vec2(0, 0), drawInspector);
		});
	}

	function canvas(tab:QuickMenuTab, width:Single, height:Single):Void {
		QuickMenuStyles.apply(model.style, "window", () ->
			QuickMenuStyles.apply(tab.style, "tab", () ->
				UiScope.child("##qm_page", ImGui.vec2(width, height), () -> drawRows(tab),
					ImGuiChildFlags.AlwaysUseWindowPadding | ImGuiChildFlags.Borders)));
	}

	function drawRows(tab:QuickMenuTab):Void {
		for (i in 0...tab.rows.length) {
			var row = tab.rows[i];
			if (editing) {
				ImGui.pushStyleVar(ImGuiStyleVar.WindowPadding, ImGui.vec2(10, 8));
				ImGui.pushStyleColor(ImGuiCol.ChildBg, ImGui.vec4(0, 0, 0, 0));
				UiScope.child("##qm_row_" + row.id, ImGui.vec2(0, 0), function() {
					// Saved menu and tab styles preview on widgets, never on the builder's own controls.
					var theme = ThemePalette.current();
					ImGui.pushStyleVar(ImGuiStyleVar.FramePadding, ImGui.vec2(6, 4));
					ImGui.pushStyleVar(ImGuiStyleVar.FrameRounding, 8);
					ImGui.pushStyleVar(ImGuiStyleVar.FrameBorderSize, 1.25);
					ImGui.pushStyleColor(ImGuiCol.Button, theme.cellBg);
					ImGui.pushStyleColor(ImGuiCol.ButtonHovered, mix(theme.cellBg, theme.accent, 0.26));
					ImGui.pushStyleColor(ImGuiCol.ButtonActive, mix(theme.cellBg, theme.accent, 0.40));
					ImGui.pushStyleColor(ImGuiCol.Border, theme.border);
					ImGui.pushStyleColor(ImGuiCol.Text, theme.text);
					UiScope.guard("Quick Menu row header", () -> rowHeader(tab, row, i));
					ImGui.popStyleColor(5);
					ImGui.popStyleVar(3);
					grid(row);
					dropZone(row, 30);
				}, ImGuiChildFlags.AutoResizeY | ImGuiChildFlags.Borders | ImGuiChildFlags.AlwaysUseWindowPadding,
					ImGuiWindowFlags.NoScrollbar | ImGuiWindowFlags.NoScrollWithMouse);
				ImGui.popStyleColor();
				ImGui.popStyleVar();
				// Clicking a palette entry appends here.
				if (selectedRow == row) ImGui.ImDrawList_AddRect(ImGui.getWindowDrawList(), ImGui.getItemRectMin(), ImGui.getItemRectMax(),
					u32(alpha(ThemePalette.current().accent, 0.55)), 6, 1.5);
				if (reveal != null && row.widgets.indexOf(reveal) >= 0) {
					ImGui.setScrollHereY(0.5);
					reveal = null;
				}
			} else if (row.widgets.length > 0) grid(row);
		}
		if (editing && UiChrome.ghostButton(Loc.id("Add Row", "qm_add_row"), ImGui.vec2(ImGui.getContentRegionAvail().x, 30))) {
			mutation = function() {
				selectedRow = model.addRow(tab);
				selectedWidget = null;
				inspecting = false;
				changed();
			};
		}
	}

	function rowHeader(tab:QuickMenuTab, row:QuickMenuRow, i:Int):Void {
		var width = ImGui.getContentRegionAvail().x;
		var label = Loc.raw("Row") + " " + (i + 1);
		var columns = Loc.raw("Columns");
		var remove = Loc.raw("Remove Row");
		var arrow = ImGui.getFrameHeight();
		var full = ImGui.calcTextSize(label).x + ImGui.calcTextSize(columns).x
			+ ImGui.calcTextSize(remove).x + 2 * arrow + 144;
		var compact = width < full;
		var removeWidth:Single = compact ? 26 : ImGui.calcTextSize(remove).x + 20;
		var start = ImGui.getCursorPosX();
		var room = width - removeWidth - 2 * arrow - 96;
		if (compact && room < ImGui.calcTextSize(label).x + 12) label = Std.string(i + 1);
		var current = selectedRow == row;
		ImGui.pushStyleVar(ImGuiStyleVar.SelectableTextAlign, ImGui.vec2(0, 0.5));
		if (current) ImGui.pushStyleColor(ImGuiCol.Text, ThemePalette.current().accent);
		var picked = ImGui.selectable(label + "###select", false, 0, ImGui.vec2(Math.max(14, ImGui.calcTextSize(label).x + 6), arrow));
		if (current) ImGui.popStyleColor();
		ImGui.popStyleVar();
		if (picked) {
			selectedRow = row;
			selectedWidget = null;
		}
		ImGui.sameLine(0, 6);
		if (!compact || width >= full - ImGui.calcTextSize(remove).x) {
			ImGui.alignTextToFramePadding();
			ImGui.textDisabled(columns);
			ImGui.sameLine(0, 4);
		}
		if (step("-", row.columns > 1)) {
			row.columns--;
			changed();
		}
		ImGui.sameLine(0, 5);
		ImGui.textUnformatted(Std.string(row.columns));
		tip("Columns");
		ImGui.sameLine(0, 5);
		if (step("+", row.columns < 8)) {
			row.columns++;
			changed();
		}
		ImGui.sameLine(start + width - removeWidth - 2 * arrow - 12);
		if (moveButton("##up", ImGuiDir.Up, i > 0, "Move up")) moveRow(tab, row, -1);
		ImGui.sameLine(0, 4);
		if (moveButton("##down", ImGuiDir.Down, i + 1 < tab.rows.length, "Move down")) moveRow(tab, row, 1);
		ImGui.sameLine(0, 8);
		var danger = ThemePalette.status(ThemePalette.STATUS_DANGER);
		ImGui.pushStyleColor(ImGuiCol.ButtonHovered, mix(ThemePalette.current().cellBg, danger, 0.35));
		ImGui.pushStyleColor(ImGuiCol.ButtonActive, mix(ThemePalette.current().cellBg, danger, 0.55));
		var removed = ImGui.button((compact ? "X" : remove) + "###remove", ImGui.vec2(removeWidth, arrow));
		ImGui.popStyleColor(2);
		if (removed) {
			mutation = function() {
				tab.rows.remove(row);
				if (selectedRow == row) {
					selectedRow = tab.rows[0];
					selectedWidget = null;
				}
				changed();
			};
		}
		if (compact) tip("Remove Row");
	}

	static function step(label:String, enabled:Bool):Bool {
		ImGui.beginDisabled(!enabled);
		var click = ImGui.button(label, ImGui.vec2(24, ImGui.getFrameHeight()));
		ImGui.endDisabled();
		tip("Columns");
		return click;
	}

	static function moveButton(id:String, dir:Int, enabled:Bool, hint:String):Bool {
		ImGui.beginDisabled(!enabled);
		var click = ImGui.arrowButton(id, dir);
		ImGui.endDisabled();
		tip(hint);
		return click;
	}

	function moveRow(tab:QuickMenuTab, row:QuickMenuRow, delta:Int):Void {
		mutation = function() {
			if (QuickMenuModel.moveRow(tab, row, delta)) changed();
		};
	}

	function grid(row:QuickMenuRow):Void {
		var spacing = Reflect.field(selectedTab.style.metrics, "ItemSpacing");
		if (spacing == null) spacing = Reflect.field(model.style.metrics, "ItemSpacing");
		var gap:Single = spacing == null ? UiChrome.SP_M : spacing;
		var columns = UiLayout.columnCount(ImGui.getContentRegionAvail().x, Math.max(100, ImGui.getFontSize() * 7), row.columns, gap);
		var start = 0;
		while (start < row.widgets.length) {
			var first = start;
			UiLayout.inlineSplit("##qm_grid_" + row.id + "_" + first, columns, function(column:Int, width:Single) {
				var index = first + column;
				if (index < row.widgets.length) drawWidget(row, index, width);
			}, gap);
			start += columns;
		}
		// Settings need the full row width, even when the launcher sits in a narrow cell.
		if (!editing && expanded != null) for (widget in row.widgets) {
			if (widget.id != expanded || widget.kind != "button") continue;
			var action = actionById.get(widget.action);
			if (action != null && action.panel != null) drawPanel(widget.id, ImGui.getContentRegionAvail().x, action);
		}
	}

	function captionFor(widget:QuickMenuWidget):String {
		var action = actionById.get(widget.action);
		return widget.label != "" ? widget.label : action != null ? Loc.raw(action.caption) : Loc.raw(kindLabel(widget.kind));
	}

	function drawWidget(row:QuickMenuRow, index:Int, width:Single):Void {
		var widget = row.widgets[index];
		var caption = safeCaption(captionFor(widget));
		var id = "###qm_widget_" + widget.id;
		var action = actionById.get(widget.action);
		QuickMenuStyles.apply(widget.style, "widget", function() {
			var height:Single = Math.max(32, ImGui.getFrameHeight());
			switch (widget.kind) {
				case "separator" | "label":
					if (!editing) {
						if (widget.kind == "label") ImGui.textWrapped(caption); else ImGui.separator();
					} else {
						var pos = ImGui.getCursorScreenPos();
						var clicked = ImGui.invisibleButton(id, ImGui.vec2(width, height));
						if (widget.kind == "label") {
							ImGui.ImDrawList_AddText_Vec2(ImGui.getWindowDrawList(), ImGui.vec2(pos.x + 4, pos.y + (height - ImGui.getFontSize()) / 2),
								ImGui.getColorU32_Col(ImGuiCol.Text), UiChrome.fitText(caption, width - 8));
						} else {
							ImGui.ImDrawList_AddLineH(ImGui.getWindowDrawList(), pos.x, pos.x + width, pos.y + height / 2, ImGui.getColorU32_Col(ImGuiCol.Border));
						}
						if (clicked) select(row, widget);
					}
				default:
					if (drawAction(widget, action, caption, id, width, height) && editing) select(row, widget);
			}
			if (editing) {
				if (selectedWidget == widget) {
					ImGui.ImDrawList_AddRect(ImGui.getWindowDrawList(), ImGui.getItemRectMin(), ImGui.getItemRectMax(),
						ImGui.colorConvertFloat4ToU32(ThemePalette.current().accent), 9, 2);
				}
				dragItem(caption, widget.kind, widget.action, row, widget);
				acceptDrop(row, index, true);
			}
		});
	}

	function drawAction(widget:QuickMenuWidget, action:QuickMenuAction, caption:String, id:String, width:Single, height:Single):Bool {
		var valid = action != null && (widget.kind == "keybind" ? action.kind == "button" && action.panel == null : widget.kind == action.kind);
		if (valid && !editing && action.ready != null && !action.ready()) valid = false;
		var padding:Single = (ImGui.getFrameHeight() - ImGui.getTextLineHeight()) * 0.5;
		var display = UiChrome.fitText(caption, width - (widget.kind == "toggle" ? 34 : Math.max(14, padding * 2)));
		var pressed = false;
		if (!valid) {
			ImGui.beginDisabled(!editing);
			pressed = ImGui.button(display + id, ImGui.vec2(width, height));
			ImGui.endDisabled();
		} else switch (widget.kind) {
			case "toggle":
				var checked = action.read();
				pressed = UiChrome.toggleTile(id, display, checked, width, height, false, true, true);
				if (!editing && pressed) {
					action.write(!checked);
					SettingsStore.markDirty();
				}
			case "slider":
				var min = QuickMenuModel.number(action.min, 0);
				var max = QuickMenuModel.number(action.max, 100);
				if (editing) {
					// A single item owns the entire drag surface. Do not bind the live FloatRef.
					var value:Float = action.integer == null ? action.value.get() : action.integer.get();
					var suffix = "  " + (Math.round(value * 100) / 100);
					pressed = ImGui.button(UiChrome.fitText(display, width - ImGui.calcTextSize(suffix).x - 12) + suffix + id, ImGui.vec2(width, height));
					var a = ImGui.getItemRectMin();
					var b = ImGui.getItemRectMax();
					var t = QuickMenuModel.clamp((value - min) / Math.max(1, max - min), 0, 1);
					ImGui.ImDrawList_AddLineH(ImGui.getWindowDrawList(), a.x + 6, a.x + 6 + (width - 12) * t, b.y - 4,
						ImGui.colorConvertFloat4ToU32(ThemePalette.current().accent), 3);
				} else {
					liveSlider(action, caption, id, width);
				}
			default:
				pressed = ImGui.button(display + id, ImGui.vec2(width, height));
				if (!editing && widget.kind == "keybind") {
					var key = shortcutKeys[widget.shortcut];
					if (!keyUsed && key != 0 && ImGui.isWindowFocused(imgui.Enums.ImGuiFocusedFlags.RootAndChildWindows)
							&& !ImGui.isAnyItemActive() && ImGui.isKeyPressed(key, false)) {
						keyUsed = true;
						pressed = true;
					}
				}
				if (!editing && action.panel != null) {
					if (pressed) expanded = expanded == widget.id ? null : widget.id;
				} else if (!editing && pressed) action.run();
		}
		if (display != caption && ImGui.isItemHovered()) ImGui.setTooltip(caption);
		return pressed;
	}

	function drawPanel(id:String, width:Single, action:QuickMenuAction):Void {
		// Give F6 grids their original working width, even in a narrow Quick Menu cell.
		var position = StringTools.startsWith(action.id, "position.");
		ImGui.setNextWindowContentSize(ImGui.vec2(Math.max(position ? 430 : 630, width - 48), 0));
		UiScope.child("##qm_panel_" + id, ImGui.vec2(width, position ? 92 : 300), function() {
			embedded = true;
			UiScope.guard("Quick Menu / " + action.id, action.panel);
			embedded = false;
		}, ImGuiChildFlags.Borders, ImGuiWindowFlags.HorizontalScrollbar);
	}

	static function categoryFor(action:QuickMenuAction):String {
		if (action.panel != null) return "Settings";
		return switch (action.kind) {
			case "toggle": "Toggles";
			case "slider": "Sliders / Values";
			default: "Launchers";
		};
	}

	public static function liveSlider(action:QuickMenuAction, caption:String, id:String, width:Single):Void {
		var min = QuickMenuModel.number(action.min, 0);
		var max = QuickMenuModel.number(action.max, 100);
		ImGui.textWrapped(caption);
		ImGui.setNextItemWidth(width);
		var edited = action.integer == null
			? ImGui.sliderFloat(id, action.value, min, max, action.format == null ? "%.0f" : action.format, imgui.Enums.ImGuiSliderFlags.AlwaysClamp)
			: ImGui.sliderInt(id, action.integer, Std.int(min), Std.int(max), "%d", imgui.Enums.ImGuiSliderFlags.AlwaysClamp);
		if (edited) {
			if (action.run != null) action.run();
			SettingsStore.markDirty();
		}
	}

	function drawPalette(compact:Bool):Void {
		if (!compact) UiChrome.subHeader(Loc.raw("Widget Palette"));
		var clear = filter.length > 0;
		var width = ImGui.getContentRegionAvail().x;
		var categoryWidth = Math.min(125, width * 0.38);
		ImGui.setNextItemWidth(categoryWidth);
		var choice = UiLayout.stringCombo("qm_category", category, categories, Loc.raw);
		if (choice != null) category = choice;
		ImGui.sameLine(0, 6);
		ByteUtil.fillBuf(searchBuffer, LABEL_BYTES, filter);
		ImGui.setNextItemWidth(Math.max(40, ImGui.getContentRegionAvail().x - (clear ? 34 : 0)));
		var reset = ImGui.inputTextWithHint("##qm_search", Loc.raw("Search widgets"), searchBuffer, LABEL_BYTES);
		if (reset) filter = ByteUtil.readString(searchBuffer, LABEL_BYTES);
		if (clear) {
			ImGui.sameLine(0, 6);
			if (ImGui.button("X###qm_clear", ImGui.vec2(28, 0))) {
				filter = "";
				reset = true;
			}
			tip("Clear");
		}
		ImGui.pushStyleVar(ImGuiStyleVar.ItemSpacing, ImGui.vec2(8, 4));
		UiScope.child("##qm_entries", ImGui.vec2(0, 0), function() {
			if (reset || choice != null) ImGui.setScrollY(0);
			var query = StringTools.trim(filter).toLowerCase();
			var any = false;
			for (group in sections) {
				if (category == "Layout") break;
				var heading = Loc.raw(group);
				var searching = query != "";
				if (!searching && category == "All") {
					any = true;
					var shownGroup = UiChrome.groupHeader(heading + "###qm_group_" + group);
					var a = ImGui.getItemRectMin();
					var b = ImGui.getItemRectMax();
					var count = Std.string(entries.get(group).length);
					var size = ImGui.calcTextSize(count);
					if (b.x - a.x > ImGui.calcTextSize(heading).x + size.x + 60)
						ImGui.ImDrawList_AddText_Vec2(ImGui.getWindowDrawList(), ImGui.vec2(b.x - size.x - 10, (a.y + b.y - size.y) / 2),
							u32(ThemePalette.current().textDisabled), count);
					if (!shownGroup) continue;
				}
				var shown = false;
				for (a in entries.get(group)) {
					var type = categoryFor(a);
					var keys = category == "Keybind";
					if (category != "All" && category != type && !(keys && type == "Launchers")) continue;
					var label = Loc.raw(a.caption);
					var shortcut = type == "Launchers" && (keys || (category == "All" && query.indexOf("keybind") >= 0));
					if (shortcut) label += " (" + Loc.raw("Keybind") + ")";
					if (searching && (heading + " " + label + " " + Loc.raw(type) + " " + a.id).toLowerCase().indexOf(query) < 0) continue;
					if (!shown && (searching || category != "All")) ImGui.textColored(ThemePalette.current().accent, heading);
					shown = true;
					any = true;
					paletteEntry(label, shortcut ? "keybind" : a.kind, a.id);
				}
			}
			if (category == "All" || category == "Layout") {
				var shown = false;
				for (kind in ["separator", "label"]) {
					var label = Loc.raw(kindLabel(kind));
					if ((Loc.raw("Layout") + " " + label).toLowerCase().indexOf(query) < 0) continue;
					if (!shown) ImGui.textColored(ThemePalette.current().accent, Loc.raw("Layout"));
					shown = true;
					any = true;
					paletteEntry(label, kind, "");
				}
			}
			if (!any) ImGui.textWrapped(Loc.raw("No matches"));
		});
		ImGui.popStyleVar();
	}

	function paletteEntry(caption:String, kind:String, action:String):Void {
		var label = safeCaption(caption);
		var width = ImGui.getContentRegionAvail().x;
		var height = Math.max(24, ImGui.getTextLineHeight() + 8);
		var display = UiChrome.fitText(label, width - 34);
		if (ImGui.selectable("###qm_palette_" + kind + "_" + action, false, 0, ImGui.vec2(width, height)))
			appendToSelection(kind, action);
		var min = ImGui.getItemRectMin();
		var middle = (min.y + ImGui.getItemRectMax().y) / 2;
		var theme = ThemePalette.current();
		var dl = ImGui.getWindowDrawList();
		kindIcon(dl, kind, min.x + 8, middle, u32(ImGui.isItemHovered() ? theme.accent : theme.textDisabled));
		ImGui.ImDrawList_AddText_Vec2(dl, ImGui.vec2(min.x + 30, middle - ImGui.getTextLineHeight() / 2), u32(theme.text), display);
		if (display != label && ImGui.isItemHovered()) ImGui.setTooltip(label);
		dragItem(label, kind, action, null, null);
	}

	/** 14 px glyph showing what a palette entry becomes. */
	static function kindIcon(dl:ImDrawList, kind:String, x:Single, y:Single, color:Int):Void {
		switch (kind) {
			case "toggle":
				ImGui.ImDrawList_AddRect(dl, ImGui.vec2(x + 1, y - 6), ImGui.vec2(x + 13, y + 6), color, 2, 1.2);
				ImGui.ImDrawList_AddRectFilled(dl, ImGui.vec2(x + 4, y - 3), ImGui.vec2(x + 10, y + 3), color, 1);
			case "slider":
				ImGui.ImDrawList_AddLineH(dl, x, x + 14, y, color, 2);
				ImGui.ImDrawList_AddCircleFilled(dl, ImGui.vec2(x + 9, y), 4, color);
			case "separator":
				ImGui.ImDrawList_AddLineH(dl, x, x + 14, y, color, 1.5);
			case "label":
				ImGui.ImDrawList_AddLineH(dl, x + 2, x + 12, y - 5, color, 1.5);
				ImGui.ImDrawList_AddLineV(dl, x + 7, y - 5, y + 6, color, 1.5);
			case "keybind":
				ImGui.ImDrawList_AddRect(dl, ImGui.vec2(x + 1, y - 6), ImGui.vec2(x + 13, y + 6), color, 3, 1.2);
				ImGui.ImDrawList_AddLineH(dl, x + 4, x + 10, y + 3, color, 1.5);
			default:
				ImGui.ImDrawList_AddRect(dl, ImGui.vec2(x, y - 4), ImGui.vec2(x + 14, y + 4), color, 4, 1.2);
		}
	}

	function drawInspector():Void {
		if (resetInspector) {
			ImGui.setScrollY(0);
			resetInspector = false;
		}
		UiChrome.subHeader(Loc.raw("Inspector"));
		var tab = selectedTab;
		editLabel(tab.id, "Tab", tab.label, Loc.raw("Tab") + " " + (model.tabs.indexOf(tab) + 1), value -> tab.label = value);
		var widget = selectedWidget;
		if (widget != null) {
			var action = actionById.get(widget.action);
			editLabel(widget.id, "Custom label", widget.label, Loc.raw(action != null ? action.caption : kindLabel(widget.kind)), value -> widget.label = value);
			if (widget.kind == "keybind") {
				ImGui.setNextItemWidth(ImGui.getContentRegionAvail().x);
				var choice = UiLayout.stringCombo("qm_shortcut_" + widget.id, Std.string(widget.shortcut),
					[for (i in 0...shortcuts.length) Std.string(i)], key -> Loc.raw(shortcuts[Std.parseInt(key)]));
				if (choice != null) {
					widget.shortcut = Std.parseInt(choice);
					changed();
				}
			}
		}
		ImGui.separator();
		var options = widget == null ? ["Menu style", "Tab style"] : ["Menu style", "Tab style", "Widget style"];
		if (options.indexOf(scope) < 0) scope = "Tab style";
		var width = ImGui.getContentRegionAvail().x;
		var removeWidth = ImGui.calcTextSize(Loc.raw("Remove")).x + 20;
		var inlineRemove = widget != null && width >= removeWidth + ImGui.calcTextSize(Loc.raw(scope)).x + ImGui.getFrameHeight() + 28;
		ImGui.setNextItemWidth(inlineRemove ? width - removeWidth - 8 : width);
		var selected = UiLayout.stringCombo("qm_style", scope, options, Loc.raw);
		if (selected != null) scope = selected;
		if (widget != null) {
			if (inlineRemove) ImGui.sameLine(0, 8);
			if (UiChrome.ghostButton(Loc.id("Remove", "qm_remove_widget"), ImGui.vec2(removeWidth, 0))) {
				var row = selectedRow;
				mutation = () -> removeWidget(row, widget);
			}
		}
		switch (scope) {
			case "Menu style": styles.edit(model.style, "window", "menu");
			case "Tab style": styles.edit(tab.style, "tab", tab.id, model.style);
			default: if (widget != null) styles.edit(widget.style, "widget", widget.id, tab.style, model.style);
		}
		ImGui.separator();
		var popup = Loc.id("Remove Tab", "qm_confirm_" + tab.id);
		if (UiChrome.ghostButton(Loc.id("Remove Tab", "qm_remove_tab"))) ImGui.openPopup(popup);
		if (ImGui.beginPopupModal(popup, null, ImGuiWindowFlags.AlwaysAutoResize)) {
			UiScope.guard("Quick Menu remove tab", function() {
				ImGui.textUnformatted(tabCaption(tab, model.tabs.indexOf(tab)) + "?");
				if (ImGui.button(Loc.id("Cancel", "qm_cancel"))) ImGui.closeCurrentPopup();
				ImGui.sameLine();
				if (ImGui.button(Loc.id("Remove Tab", "qm_delete"))) {
					ImGui.closeCurrentPopup();
					mutation = function() {
						model.tabs.remove(tab);
						pendingTab = model.tabs[0];
						selectedTab = null;
						selectedRow = null;
						selectedWidget = null;
						inspecting = false;
						changed();
					};
				}
			});
			ImGui.endPopup();
		}
	}

	function select(row:QuickMenuRow, widget:QuickMenuWidget):Void {
		selectedRow = row;
		selectedWidget = widget;
		scope = "Widget style";
		resetInspector = true;
	}

	function appendToSelection(kind:String, action:String):Void {
		var added = model.append(kind, action, selectedTab, selectedRow);
		selectedTab = added.tab;
		select(added.row, added.widget);
		reveal = added.widget;
		changed();
	}

	function dragItem(caption:String, kind:String, action:String, row:QuickMenuRow, widget:QuickMenuWidget):Void {
		if (!ImGui.beginDragDropSource()) return;
		drag = {kind:kind, action:action, row:row, widget:widget};
		ImGui.setDragDropPayload(PAYLOAD, payloadBuffer, 1);
		ImGui.textUnformatted(caption);
		ImGui.endDragDropSource();
	}

	function dropZone(row:QuickMenuRow, height:Single):Void {
		var remove = row == null;
		var label = Loc.raw(remove ? "Drop here to remove" : "Drop a widget here");
		var width = Math.max(1, ImGui.getContentRegionAvail().x);
		ImGui.invisibleButton(remove ? "##qm_trash" : "##qm_end_" + row.id, ImGui.vec2(width, height));
		var a = ImGui.getItemRectMin();
		var b = ImGui.getItemRectMax();
		var hot = acceptDrop(row, remove ? 0 : row.widgets.length, false);
		var tint = remove ? ThemePalette.status(ThemePalette.STATUS_DANGER) : ThemePalette.current().accent;
		var idle = !remove && drag == null;
		var color = u32(idle ? ThemePalette.current().textDisabled : tint);
		var line = u32(idle ? ThemePalette.current().border : tint);
		var dl = ImGui.getWindowDrawList();
		ImGui.ImDrawList_AddRectFilled(dl, a, b, ImGui.colorConvertFloat4ToU32(ImGui.vec4(tint.x, tint.y, tint.z, hot ? 0.34 : idle ? 0.03 : 0.12)), 8);
		if (hot || remove) ImGui.ImDrawList_AddRect(dl, a, b, color, 8, hot ? 2 : 1);
		else {
			var x:Single = a.x + 6;
			while (x < b.x - 6) {
				var end = Math.min(x + 5, b.x - 5);
				ImGui.ImDrawList_AddLineH(dl, x, end, a.y + 1, line);
				ImGui.ImDrawList_AddLineH(dl, x, end, b.y - 1, line);
				x += 10;
			}
			var y:Single = a.y + 6;
			while (y < b.y - 6) {
				var end = Math.min(y + 5, b.y - 5);
				ImGui.ImDrawList_AddLineV(dl, a.x + 1, y, end, line);
				ImGui.ImDrawList_AddLineV(dl, b.x - 1, y, end, line);
				y += 10;
			}
		}
		var text = UiChrome.fitText(label, width - 8);
		var size = ImGui.calcTextSize(text);
		ImGui.ImDrawList_AddText_Vec2(dl, ImGui.vec2(a.x + (width - size.x) / 2, a.y + (height - size.y) / 2), color, text);
	}

	/** A null row is the trash target. Never mutate on a preview frame. */
	function acceptDrop(row:QuickMenuRow, index:Int, cell:Bool):Bool {
		if (drag == null || (row == null && drag.widget == null) || !ImGui.beginDragDropTarget()) return false;
		var payload = ImGui.acceptDragDropPayload(PAYLOAD, ImGuiDragDropFlags.AcceptBeforeDelivery | ImGuiDragDropFlags.AcceptNoDrawDefaultRect);
		var delivered = payload != null && ImGui.ImGuiPayload_IsDelivery(payload);
		ImGui.endDragDropTarget();
		if (payload == null) return false;
		if (cell) {
			var a = ImGui.getItemRectMin();
			var b = ImGui.getItemRectMax();
			var after = ImGui.getMousePos().x >= (a.x + b.x) / 2;
			if (after) index++;
			ImGui.ImDrawList_AddLineV(ImGui.getWindowDrawList(), after ? b.x - 2 : a.x + 2, a.y, b.y,
				ImGui.colorConvertFloat4ToU32(ThemePalette.current().accent), 3);
		}
		if (delivered) {
			var delivery = drag;
			mutation = function() {
				if (row == null) {
					removeWidget(delivery.row, delivery.widget);
					return;
				}
				var widget = delivery.widget;
				if (widget == null) widget = model.insert(row, index, delivery.kind, delivery.action);
				else if (!QuickMenuModel.move(delivery.row, row, widget, index)) return;
				select(row, widget);
				changed();
			};
		}
		return true;
	}

	static function tip(key:String):Void {
		if (ImGui.isItemHovered()) ImGui.setTooltip(Loc.raw(key));
	}

	function removeWidget(row:QuickMenuRow, widget:QuickMenuWidget):Void {
		if (row == null || !row.widgets.remove(widget)) return;
		if (selectedWidget == widget) selectedWidget = null;
		changed();
	}

	function editLabel(key:String, caption:String, value:String, hint:String, update:String->Void):Void {
		var labelWidth = Math.max(ImGui.calcTextSize(Loc.raw("Tab")).x, ImGui.calcTextSize(Loc.raw("Custom label")).x);
		var inlineLabel = ImGui.getContentRegionAvail().x >= labelWidth + 120;
		var inputStart = ImGui.getCursorPosX() + labelWidth + 10;
		if (inlineLabel) ImGui.alignTextToFramePadding();
		ImGui.textWrapped(Loc.raw(caption));
		if (inlineLabel) ImGui.sameLine(inputStart);
		ImGui.setNextItemWidth(ImGui.getContentRegionAvail().x);
		ByteUtil.fillBuf(labelBuffer, LABEL_BYTES, value);
		if (ImGui.inputTextWithHint("##qm_name_" + key, hint, labelBuffer, LABEL_BYTES)) {
			update(ByteUtil.readString(labelBuffer, LABEL_BYTES));
			changed();
		}
	}

	static function kindLabel(kind:String):String {
		return switch (kind) {
			case "separator": "Separator";
			case "label": "Custom label";
			case "toggle": "Toggle";
			case "slider": "Slider";
			case "keybind": "Keybind";
			default: "Button";
		};
	}

	static function safeCaption(label:String):String return StringTools.replace(label, "##", "# #");
	static inline function changed():Void SettingsStore.markPresentationDirty();
}
