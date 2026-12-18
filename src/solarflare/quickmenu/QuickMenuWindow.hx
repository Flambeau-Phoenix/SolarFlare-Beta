package solarflare.quickmenu;

import imgui.ImGui;
import imgui.Enums.ImGuiCol;
import imgui.Enums.ImGuiKey;
import imgui.Enums.ImGuiPopupFlags;
import imgui.Enums.ImGuiStyleVar;
import imgui.Enums.ImGuiWindowFlags;
import imgui.ref.BoolRef;
import imgui.ref.FloatRef;
import imgui.ref.IntRef;
import solarflare.quickmenu.QuickMenuActions.QuickMenuAction;
import solarflare.quickmenu.QuickMenuModel.QuickMenuRow;
import solarflare.quickmenu.QuickMenuModel.QuickMenuStyle;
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
	final colorBuffer = new hl.Bytes(16);
	final floatValue = new FloatRef(0);
	final intValue = new IntRef(0);
	final toggleValue = new BoolRef(false);

	public function new() {
		payloadBuffer.setUI8(0, 1);
	}

	public function bind(config:solarflare.ui.ConfigPanel):Void {
		actions = QuickMenuActions.build(config);
		actionById = [for (action in actions) action.id => action];
	}

	public function load(data:Dynamic):Void {
		model.load(data);
		selectedTab = null;
		selectedRow = null;
		selectedWidget = null;
		pendingTab = null;
		drag = null;
		mutation = null;
	}

	public function showEditor():Void {
		editing = true;
		open.set(true);
	}

	/** Adds a registered control from the context menu of the item just drawn. */
	public function offerQuickAdd(actionId:String):Void {
		var action = actionById.get(actionId);
		if (!model.supported || action == null
				|| !ImGui.beginPopupContextItem("##qm_source_" + actionId, ImGuiPopupFlags.MouseButtonRight))
			return;
		var add = ImGui.menuItem(Loc.id("Add to Quick Menu", "qm_source_add"));
		ImGui.endPopup();
		if (!add) return;
		appendToSelection(action.kind, action.id);
		pendingTab = selectedTab;
		showEditor();
	}

	public function draw():Void {
		if (!open.get()) return;
		keyUsed = false;
		ImGui.setNextWindowSize(ImGui.vec2(770, 515), imgui.Enums.ImGuiCond.FirstUseEver);
		ImGui.setNextWindowSizeConstraints(ImGui.vec2(430, 300), ImGui.vec2(2000, 1300));
		UiChrome.pushCelShade();
		try {
			withStyle(model.style, "window", function() {
				var flags = CursorCaptureFix.windowFlags(ImGuiWindowFlags.MenuBar | ImGuiWindowFlags.NoDocking);
				var visible = ImGui.begin(Loc.id("Quick Menu", "SolarFlare.QuickMenu"), open, flags);
				if (visible) UiScope.guard("Quick Menu", drawContents);
				ImGui.end();
			});
		} catch (error:Dynamic) {
			UiChrome.popCelShade();
			throw error;
		}
		UiChrome.popCelShade();
		if (mutation != null) {
			var apply = mutation;
			mutation = null;
			apply();
		}
	}

	function drawContents():Void {
		if (ImGui.beginMenuBar()) {
			if (model.supported && ImGui.menuItem(Loc.id(editing ? "Play Mode" : "Edit Mode", "qm_mode")))
				editing = !editing;
			ImGui.endMenuBar();
		}
		if (!model.supported) {
			ImGui.textWrapped(Loc.raw("This Quick Menu was saved by a newer version."));
			return;
		}
		if (editing && ImGui.smallButton(Loc.id("Add Tab", "qm_add_tab"))) {
			pendingTab = model.addTab();
			changed();
		}
		if (model.tabs.length == 0) {
			ImGui.textWrapped(Loc.raw("Add a tab in Edit Mode to start your Quick Menu."));
			return;
		}
		if (!ImGui.beginTabBar("##qm_tabs")) return;
		try {
			for (i in 0...model.tabs.length) {
				var tab = model.tabs[i];
				var label = tab.label == "" ? Loc.raw("Tab") + " " + (i + 1) : safeCaption(tab.label);
				var flags = pendingTab == tab ? imgui.Enums.ImGuiTabItemFlags.SetSelected : 0;
				if (ImGui.beginTabItem(label + "###qm_tab_" + tab.id, null, flags)) {
					if (pendingTab == null || pendingTab == tab) {
						pendingTab = null;
						UiScope.guard("Quick Menu tab", () -> drawTab(tab));
					}
					ImGui.endTabItem();
				}
			}
		} catch (error:Dynamic) {
			ImGui.endTabBar();
			throw error;
		}
		ImGui.endTabBar();
	}

	function drawTab(tab:QuickMenuTab):Void {
		if (selectedTab != tab) {
			selectedTab = tab;
			selectedRow = tab.rows[0];
			selectedWidget = null;
		}
		if (!editing) {
			withStyle(tab.style, "tab", () -> UiScope.child("##qm_page", ImGui.vec2(0, 0), () -> drawRows(tab), imgui.Enums.ImGuiChildFlags.AlwaysUseWindowPadding));
			return;
		}
		if (ImGui.smallButton(Loc.id("Add Row", "qm_add_row"))) {
			selectedRow = model.addRow(tab);
			selectedWidget = null;
			changed();
		}
		ImGui.sameLine();
		if (ImGui.smallButton(Loc.id("Remove Tab", "qm_remove_tab"))) {
			mutation = function() {
				model.tabs.remove(tab);
				selectedTab = null;
				selectedRow = null;
				selectedWidget = null;
				changed();
			};
		}
		var height:Single = Math.max(80, ImGui.getContentRegionAvail().y);
		var side:Single = Math.min(270, ImGui.getContentRegionAvail().x * 0.42);
		withStyle(tab.style, "tab", () -> UiScope.child("##qm_design", ImGui.vec2(-side - 10, height), () -> drawRows(tab), imgui.Enums.ImGuiChildFlags.Borders));
		ImGui.sameLine();
		UiScope.child("##qm_inspector", ImGui.vec2(0, height), drawInspector, imgui.Enums.ImGuiChildFlags.Borders);
	}

	function drawRows(tab:QuickMenuTab):Void {
		for (i in 0...tab.rows.length) {
			var row = tab.rows[i];
			if (editing) {
				if (ImGui.selectable(Loc.raw("Row") + " " + (i + 1) + "###qm_row_" + row.id, selectedRow == row)) {
					selectedRow = row;
					selectedWidget = null;
				}
				if (selectedRow == row) {
					intValue.set(row.columns);
					if (ImGui.sliderInt(Loc.id("Columns", "qm_columns_" + row.id), intValue, 1, 8)) {
						row.columns = intValue.get();
						changed();
					}
					if (ImGui.smallButton(Loc.id("Remove Row", "qm_remove_" + row.id))) {
						mutation = function() {
							tab.rows.remove(row);
							selectedRow = tab.rows[0];
							selectedWidget = null;
							changed();
						};
					}
				}
			}
			var start = 0;
			while (start < row.widgets.length) {
				var first = start;
				UiLayout.inlineSplit("##qm_grid_" + row.id + "_" + first, row.columns, function(column:Int, width:Single) {
					var index = first + column;
					if (index < row.widgets.length) drawWidget(row, index, width);
				}, 8);
				start += row.columns;
			}
			if (editing) {
				ImGui.button(Loc.id("Drop a widget here", "qm_drop_end_" + row.id), ImGui.vec2(-1, 26));
				acceptDrop(row, row.widgets.length);
			}
		}
	}

	function drawWidget(row:QuickMenuRow, index:Int, width:Single):Void {
		var widget = row.widgets[index];
		var action = actionById.get(widget.action);
		var caption = widget.label != "" ? widget.label : action != null ? Loc.raw(action.caption) : Loc.raw(kindLabel(widget.kind));
		var id = safeCaption(caption) + "###qm_widget_" + widget.id;
		if (editing) {
			if (ImGui.selectable(id, selectedWidget == widget, 0, ImGui.vec2(width, 30))) {
				selectedRow = row;
				selectedWidget = widget;
				scope = "Widget style";
			}
			dragItem(caption, widget.kind, widget.action, row, widget);
			acceptDrop(row, index);
			return;
		}
		withStyle(widget.style, "widget", function() {
			switch (widget.kind) {
				case "separator": ImGui.separator();
				case "label": ImGui.textWrapped(caption);
				default: drawAction(widget, action, id, width);
			}
		});
	}

	function drawAction(widget:QuickMenuWidget, action:QuickMenuAction, id:String, width:Single):Void {
		if (action == null || (widget.kind == "keybind" ? action.kind != "button" : widget.kind != action.kind)) {
			ImGui.beginDisabled();
			ImGui.button(id, ImGui.vec2(width, 0));
			ImGui.endDisabled();
			return;
		}
		switch (widget.kind) {
			case "toggle":
				toggleValue.set(action.inverse ? !action.flag.get() : action.flag.get());
				if (ImGui.checkbox(id, toggleValue)) {
					action.flag.set(action.inverse ? !toggleValue.get() : toggleValue.get());
					if (action.run != null) action.run();
					SettingsStore.markDirty();
				}
			case "slider":
				ImGui.textWrapped(widget.label == "" ? Loc.raw(action.caption) : widget.label);
				ImGui.setNextItemWidth(width);
				var min = QuickMenuModel.number(action.min, 0);
				var max = QuickMenuModel.number(action.max, 100);
				if (ImGui.sliderFloat("##qm_slider_" + widget.id, action.value, min, max, "%.0f")) action.run();
			case "keybind":
				var key = shortcutKeys[widget.shortcut];
				var pressed = ImGui.button(id, ImGui.vec2(width, 0));
				if (!keyUsed && key != 0 && ImGui.isWindowFocused(imgui.Enums.ImGuiFocusedFlags.RootAndChildWindows)
						&& !ImGui.isAnyItemActive() && ImGui.isKeyPressed(key, false)) {
					keyUsed = true;
					pressed = true;
				}
				if (pressed) action.run();
			default:
				if (ImGui.button(id, ImGui.vec2(width, 0))) action.run();
		}
	}

	function drawInspector():Void {
		UiChrome.subHeader(Loc.raw("Widget Palette"));
		for (action in actions) {
			palette(action.caption, action.kind, action.id);
			if (action.kind == "button") palette(action.caption, "keybind", action.id);
		}
		palette("Separator", "separator", "");
		palette("Custom label", "label", "");
		ImGui.button(Loc.id("Drop here to remove", "qm_drop_remove"), ImGui.vec2(-1, 24));
		if (ImGui.beginDragDropTarget()) {
			if (ImGui.acceptDragDropPayload(PAYLOAD) != null && drag != null && drag.widget != null) {
				var remove = drag;
				mutation = () -> removeWidget(remove.row, remove.widget);
			}
			ImGui.endDragDropTarget();
		}

		UiChrome.subHeader(Loc.raw("Inspector"));
		editLabel(selectedTab.id, "Tab", selectedTab.label, value -> selectedTab.label = value);
		var widget = selectedWidget;
		if (widget != null) {
			editLabel(widget.id, "Custom label", widget.label, value -> widget.label = value);
			if (widget.kind == "keybind") {
				var choice = UiLayout.stringCombo("qm_shortcut", Std.string(widget.shortcut),
					[for (i in 0...shortcuts.length) Std.string(i)], key -> Loc.raw(shortcuts[Std.parseInt(key)]));
				if (choice != null) {
					widget.shortcut = Std.parseInt(choice);
					changed();
				}
			}
			if (ImGui.smallButton(Loc.id("Remove", "qm_remove_widget"))) {
				var row = selectedRow;
				mutation = () -> removeWidget(row, widget);
			}
		}
		var styles = widget == null ? ["Menu style", "Tab style"] : ["Menu style", "Tab style", "Widget style"];
		if (styles.indexOf(scope) < 0) scope = styles[0];
		var selected = UiLayout.stringCombo("qm_style", scope, styles, Loc.raw);
		if (selected != null) scope = selected;
		switch (scope) {
			case "Menu style": editStyle(model.style, "window");
			case "Tab style": editStyle(selectedTab.style, "tab");
			default: if (widget != null) editStyle(widget.style, "widget");
		}
	}

	function palette(caption:String, kind:String, action:String):Void {
		var label = Loc.raw(caption) + (kind == "keybind" ? " · " + Loc.raw("Keybind") : "");
		if (ImGui.selectable(label + "###qm_palette_" + kind + "_" + action, false))
			appendToSelection(kind, action);
		dragItem(label, kind, action, null, null);
	}

	function appendToSelection(kind:String, action:String):Void {
		var added = model.append(kind, action, selectedTab, selectedRow);
		selectedTab = added.tab;
		selectedRow = added.row;
		selectedWidget = added.widget;
		scope = "Widget style";
		changed();
	}

	function dragItem(caption:String, kind:String, action:String, row:QuickMenuRow, widget:QuickMenuWidget):Void {
		if (!ImGui.beginDragDropSource()) return;
		drag = {kind:kind, action:action, row:row, widget:widget};
		ImGui.setDragDropPayload(PAYLOAD, payloadBuffer, 1);
		ImGui.text(caption);
		ImGui.endDragDropSource();
	}

	function acceptDrop(row:QuickMenuRow, index:Int):Void {
		if (!ImGui.beginDragDropTarget()) return;
		if (ImGui.acceptDragDropPayload(PAYLOAD) != null && drag != null) {
			var delivery = drag;
			mutation = function() {
				if (delivery.widget == null)
					selectedWidget = model.insert(row, index, delivery.kind, delivery.action);
				else {
					if (!QuickMenuModel.move(delivery.row, row, delivery.widget, index)) return;
					selectedWidget = delivery.widget;
				}
				selectedRow = row;
				scope = "Widget style";
				changed();
			};
		}
		ImGui.endDragDropTarget();
	}

	function removeWidget(row:QuickMenuRow, widget:QuickMenuWidget):Void {
		if (row == null || !row.widgets.remove(widget)) return;
		if (selectedWidget == widget) selectedWidget = null;
		changed();
	}

	function editLabel(key:String, caption:String, value:String, update:String->Void):Void {
		// Each visible input owns its keyboard edit state. The buffer is only scratch for the binding.
		ByteUtil.fillBuf(labelBuffer, LABEL_BYTES, value);
		if (ImGui.inputTextWithHint("##qm_name_" + key, Loc.raw(caption), labelBuffer, LABEL_BYTES)) {
			update(ByteUtil.readString(labelBuffer, LABEL_BYTES));
			changed();
		}
	}

	function editStyle(style:QuickMenuStyle, level:String):Void {
		for (key in QuickMenuStyle.metricsKeys) {
			if (!metricAllowed(key, level)) continue;
			floatValue.set(QuickMenuModel.number(Reflect.field(style.metrics, key), -1));
			if (ImGui.sliderFloat(Loc.id(metricCaption(key), "qm_metric_" + key), floatValue, -1, QuickMenuStyle.metricLimit(key), "%.0f")) {
				var value = Math.round(floatValue.get());
				if (value < 0) Reflect.deleteField(style.metrics, key); else Reflect.setField(style.metrics, key, value);
				changed();
			}
			if (ImGui.isItemHovered()) ImGui.setTooltip(Loc.raw("-1 uses the theme value"));
		}
		for (key in QuickMenuStyle.colorKeys) {
			if (!colorAllowed(key, level)) continue;
			var channels:Array<Float> = Reflect.field(style.colors, key);
			toggleValue.set(channels != null);
			if (ImGui.checkbox(Loc.id(key, "qm_color_enabled_" + key), toggleValue)) {
				if (toggleValue.get()) Reflect.setField(style.colors, key, channels = themeColor(key));
				else Reflect.deleteField(style.colors, key);
				changed();
			}
			if (!toggleValue.get() || channels == null) continue;
			for (i in 0...4) colorBuffer.setF32(i * 4, channels[i]);
			if (ImGui.colorEdit4("##qm_color_" + key, colorBuffer)) {
				for (i in 0...4) channels[i] = colorBuffer.getF32(i * 4);
				changed();
			}
		}
	}

	static function withStyle(style:QuickMenuStyle, level:String, draw:Void->Void):Void {
		var vars = 0;
		var colors = 0;
		try {
			for (key in QuickMenuStyle.metricsKeys) {
				if (!metricAllowed(key, level)) continue;
				var raw:Dynamic = Reflect.field(style.metrics, key);
				if (raw == null) continue;
				var value:Float = raw;
				switch (key) {
					case "WindowPadding": ImGui.pushStyleVar(ImGuiStyleVar.WindowPadding, ImGui.vec2(value, value));
					case "FramePadding": ImGui.pushStyleVar(ImGuiStyleVar.FramePadding, ImGui.vec2(value, value));
					case "ItemSpacing": ImGui.pushStyleVar(ImGuiStyleVar.ItemSpacing, ImGui.vec2(value, value));
					case "WindowRounding": ImGui.pushStyleVar(level == "tab" ? ImGuiStyleVar.ChildRounding : ImGuiStyleVar.WindowRounding, value);
					case "FrameRounding": ImGui.pushStyleVar(ImGuiStyleVar.FrameRounding, value);
					case "WindowBorderSize": ImGui.pushStyleVar(level == "tab" ? ImGuiStyleVar.ChildBorderSize : ImGuiStyleVar.WindowBorderSize, value);
					case "FrameBorderSize": ImGui.pushStyleVar(ImGuiStyleVar.FrameBorderSize, value);
					default: continue;
				}
				vars++;
			}
			for (key in QuickMenuStyle.colorKeys) {
				if (!colorAllowed(key, level)) continue;
				var c:Array<Float> = Reflect.field(style.colors, key);
				if (c == null) continue;
				ImGui.pushStyleColor(colorSlot(key, level), ImGui.vec4(c[0], c[1], c[2], c[3]));
				colors++;
			}
			draw();
		} catch (error:Dynamic) {
			if (colors > 0) ImGui.popStyleColor(colors);
			if (vars > 0) ImGui.popStyleVar(vars);
			throw error;
		}
		if (colors > 0) ImGui.popStyleColor(colors);
		if (vars > 0) ImGui.popStyleVar(vars);
	}

	static function metricAllowed(key:String, level:String):Bool {
		return level != "widget" || (key != "ItemSpacing" && !StringTools.startsWith(key, "Window"));
	}

	static function colorAllowed(key:String, level:String):Bool {
		return level == "window" || (key != "ChildBg" && (level == "tab" || key != "WindowBg"));
	}

	static function colorSlot(key:String, level:String):Int {
		return switch (key) {
			case "Button": ImGuiCol.Button;
			case "ButtonHovered": ImGuiCol.ButtonHovered;
			case "ButtonActive": ImGuiCol.ButtonActive;
			case "WindowBg": level == "tab" ? ImGuiCol.ChildBg : ImGuiCol.WindowBg;
			case "ChildBg": ImGuiCol.ChildBg;
			case "FrameBg": ImGuiCol.FrameBg;
			case "Border": ImGuiCol.Border;
			default: ImGuiCol.Text;
		};
	}

	static function themeColor(key:String):Array<Float> {
		var c = ImGui.colorConvertU32ToFloat4(ImGui.getColorU32_Col(colorSlot(key, "window")));
		return [c.x, c.y, c.z, c.w];
	}

	static function metricCaption(key:String):String {
		return switch (key) {
			case "WindowPadding": "Window padding";
			case "FramePadding": "Frame padding";
			case "ItemSpacing": "Item spacing";
			case "WindowRounding": "Window rounding";
			case "FrameRounding": "Frame rounding";
			case "WindowBorderSize": "Window border size";
			default: "Frame border size";
		};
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
