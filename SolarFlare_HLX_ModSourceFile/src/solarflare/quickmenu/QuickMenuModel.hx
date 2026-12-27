package solarflare.quickmenu;

/** Versioned settings payload. IDs belong to the layout and survive renames and moves. */
class QuickMenuModel {
	public static inline var VERSION = 1;
	public static final kinds = ["button", "toggle", "slider", "keybind", "separator", "label"];
	public var style(default, null) = new QuickMenuStyle();
	public var tabs(default, null):Array<QuickMenuTab> = [];
	public var supported(default, null) = true;
	var preserved:Dynamic;
	var used:Map<String, Bool> = [];
	var next = 0;

	public function new() {}

	public function addTab():QuickMenuTab {
		var tab:QuickMenuTab = {id:allocate(), label:"", style:new QuickMenuStyle(), rows:[]};
		addRow(tab);
		tabs.push(tab);
		return tab;
	}

	public function addRow(tab:QuickMenuTab):QuickMenuRow {
		var row:QuickMenuRow = {id:allocate(), columns:2, widgets:[]};
		tab.rows.push(row);
		return row;
	}

	public function insert(row:QuickMenuRow, index:Int, kind:String, action:String):QuickMenuWidget {
		var widget:QuickMenuWidget = {id:allocate(), kind:kind, action:action, label:"", shortcut:0, style:new QuickMenuStyle()};
		row.widgets.insert(index, widget);
		return widget;
	}

	public function append(kind:String, action:String, ?tab:QuickMenuTab, ?row:QuickMenuRow):{
		var tab:QuickMenuTab;
		var row:QuickMenuRow;
		var widget:QuickMenuWidget;
	} {
		if (tab == null || tabs.indexOf(tab) < 0)
			tab = tabs.length == 0 ? addTab() : tabs[0];
		if (row == null || tab.rows.indexOf(row) < 0)
			row = tab.rows.length == 0 ? addRow(tab) : tab.rows[0];
		return {tab:tab, row:row, widget:insert(row, row.widgets.length, kind, action)};
	}

	public static function moveRow(tab:QuickMenuTab, row:QuickMenuRow, delta:Int):Bool {
		var index = tab.rows.indexOf(row);
		var dest = index + delta;
		if (index < 0 || dest < 0 || dest >= tab.rows.length || dest == index) return false;
		tab.rows.splice(index, 1);
		tab.rows.insert(dest, row);
		return true;
	}

	public static function move(source:QuickMenuRow, target:QuickMenuRow, widget:QuickMenuWidget, index:Int):Bool {
		var old = source.widgets.indexOf(widget);
		if (old < 0 || index < 0 || index > target.widgets.length)
			return false;
		if (source == target && old < index) index--;
		if (source == target && old == index) return false;
		source.widgets.splice(old, 1);
		target.widgets.insert(index, widget);
		return true;
	}

	public function dump():Dynamic {
		return supported ? {version:VERSION, style:style, tabs:tabs} : preserved;
	}

	public function load(data:Dynamic):Void {
		tabs = [];
		used = [];
		next = 0;
		style = new QuickMenuStyle();
		preserved = null;
		supported = number(field(data, "version"), VERSION) <= VERSION;
		if (!supported) {
			preserved = data;
			return;
		}
		style = QuickMenuStyle.load(field(data, "style"));
		for (storedTab in list(field(data, "tabs"))) {
			var tab:QuickMenuTab = {
				id:allocate(string(field(storedTab, "id"))),
				label:string(field(storedTab, "label")),
				style:QuickMenuStyle.load(field(storedTab, "style")),
				rows:[]
			};
			for (storedRow in list(field(storedTab, "rows"))) {
				var row:QuickMenuRow = {
					id:allocate(string(field(storedRow, "id"))),
					columns:Std.int(clamp(number(field(storedRow, "columns"), 2), 1, 8)),
					widgets:[]
				};
				for (storedWidget in list(field(storedRow, "widgets"))) {
					var kind = string(field(storedWidget, "kind"));
					if (kinds.indexOf(kind) < 0)
						continue;
					row.widgets.push({
						id:allocate(string(field(storedWidget, "id"))),
						kind:kind,
						action:string(field(storedWidget, "action")),
						label:string(field(storedWidget, "label")),
						shortcut:Std.int(clamp(number(field(storedWidget, "shortcut"), 0), 0, 4)),
						style:QuickMenuStyle.load(field(storedWidget, "style"))
					});
				}
				tab.rows.push(row);
			}
			tabs.push(tab);
		}
	}

	function allocate(?requested:String):String {
		var id = requested;
		if (id == null || !~/^q[0-9]+$/.match(id) || used.exists(id)) {
			do id = "q" + (++next) while (used.exists(id));
		}
		used.set(id, true);
		return id;
	}

	static function list(value:Dynamic):Array<Dynamic> return Std.isOfType(value, Array) ? cast value : [];
	static function string(value:Dynamic):String return Std.isOfType(value, String) ? cast value : "";
	public static function field(value:Dynamic, key:String):Dynamic return value == null ? null : Reflect.field(value, key);
	public static function number(value:Dynamic, fallback:Float):Float return Std.isOfType(value, Float) && Math.isFinite(value) ? value : fallback;
	public static function clamp(value:Float, min:Float, max:Float):Float return Math.max(min, Math.min(max, value));
}

typedef QuickMenuTab = {
	var id:String;
	var label:String;
	var style:QuickMenuStyle;
	var rows:Array<QuickMenuRow>;
}

typedef QuickMenuRow = {
	var id:String;
	var columns:Int;
	var widgets:Array<QuickMenuWidget>;
}

typedef QuickMenuWidget = {
	var id:String;
	var kind:String;
	var action:String;
	var label:String;
	var shortcut:Int;
	var style:QuickMenuStyle;
}

class QuickMenuStyle {
	public static final metricsKeys = ["WindowPadding", "FramePadding", "ItemSpacing", "WindowRounding", "FrameRounding", "WindowBorderSize", "FrameBorderSize"];
	public static final colorKeys = ["Button", "ButtonHovered", "ButtonActive", "Text", "WindowBg", "ChildBg", "FrameBg", "Border"];

	// Plain JSON fields with Dear ImGui's style names.
	public var metrics:Dynamic = {};
	public var colors:Dynamic = {};

	public function new() {}

	public function setMetric(key:String, value:Int):Void {
		if (value < 0) Reflect.deleteField(metrics, key);
		else Reflect.setField(metrics, key, Math.min(value, metricLimit(key)));
	}

	/** Resolve the actual ImGui slot. A tab's WindowBg paints its child surface. */
	public function color(key:String, ?parent:QuickMenuStyle, ?menu:QuickMenuStyle):Array<Float> {
		var own:Array<Float> = Reflect.field(colors, key);
		if (own != null || parent == null) return own;
		return parent.color(key == "WindowBg" ? "ChildBg" : key, menu);
	}

	public static function load(data:Dynamic):QuickMenuStyle {
		var style = new QuickMenuStyle();
		var metrics = QuickMenuModel.field(data, "metrics");
		var colors = QuickMenuModel.field(data, "colors");
		for (key in metricsKeys) {
			var raw = QuickMenuModel.field(metrics, key);
			if (raw != null && Std.isOfType(raw, Float) && raw != -1)
				Reflect.setField(style.metrics, key, QuickMenuModel.clamp(QuickMenuModel.number(raw, 0), 0, metricLimit(key)));
		}
		for (key in colorKeys) {
			var raw:Dynamic = QuickMenuModel.field(colors, key);
			if (Std.isOfType(raw, Array)) {
				var values:Array<Dynamic> = cast raw;
				if (values.length == 4)
					Reflect.setField(style.colors, key, [for (v in values) QuickMenuModel.clamp(QuickMenuModel.number(v, 1), 0, 1)]);
			}
		}
		return style;
	}

	public static function metricLimit(key:String):Float return StringTools.endsWith(key, "BorderSize") ? 8 : 32;
}
