import solarflare.quickmenu.QuickMenuModel;

class QuickMenuModelTest {
	static function equal(expected:Dynamic, actual:Dynamic):Void {
		if (expected != actual) throw 'Expected $expected, got $actual';
	}

	static function main():Void {
		var model = new QuickMenuModel();
		equal(0, model.tabs.length);
		var first = model.addTab();
		first.label = "Équipement";
		var source = first.rows[0];
		source.columns = 3;
		var a = model.insert(source, 0, "button", "open.auras");
		var b = model.insert(source, 1, "keybind", "open.loot");
		b.shortcut = 3;
		Reflect.setField(b.style.colors, "Button", [0.1, 0.2, 0.3, 1]);
		Reflect.setField(model.style.metrics, "WindowPadding", 14);
		var target = model.addTab().rows[0];
		equal(false, QuickMenuModel.move(source, source, a, 1));
		equal(true, QuickMenuModel.move(source, source, a, 2));
		equal(b.id, source.widgets[0].id);
		equal(true, QuickMenuModel.move(source, target, b, 0));
		equal(false, QuickMenuModel.move(source, target, b, 0));
		equal(1, source.widgets.length);

		var restored = new QuickMenuModel();
		restored.load(haxe.Json.parse(haxe.Json.stringify(model.dump())));
		equal(2, restored.tabs.length);
		equal("Équipement", restored.tabs[0].label);
		equal(3, restored.tabs[0].rows[0].columns);
		equal(a.id, restored.tabs[0].rows[0].widgets[0].id);
		var saved = restored.tabs[1].rows[0].widgets[0];
		equal(b.id, saved.id);
		equal("open.loot", saved.action);
		equal(3, saved.shortcut);
		equal(0.3, (cast Reflect.field(saved.style.colors, "Button") : Array<Float>)[2]);
		equal(14, Reflect.field(restored.style.metrics, "WindowPadding"));

		var tab = restored.tabs[0];
		var original = tab.rows[0];
		var other = restored.addRow(tab);
		equal(false, QuickMenuModel.moveRow(tab, original, -1));
		equal(false, QuickMenuModel.moveRow(tab, other, 1));
		equal(false, QuickMenuModel.moveRow(tab, restored.tabs[1].rows[0], -1));
		equal(true, QuickMenuModel.moveRow(tab, original, 1));
		equal(original, tab.rows[1]);
		equal(a.id, tab.rows[1].widgets[0].id);
		equal(true, QuickMenuModel.moveRow(tab, original, -1));
		equal(original, tab.rows[0]);
		// Drop before/after a sibling, then append to a different row.
		var toggle = restored.insert(original, 1, "toggle", "show.health");
		var slider = restored.insert(original, 2, "slider", "size.health");
		equal(true, QuickMenuModel.move(original, original, slider, 0));
		equal(false, QuickMenuModel.move(original, original, slider, 1));
		equal(true, QuickMenuModel.move(original, original, slider, 3));
		equal(slider, original.widgets[2]);
		equal(true, QuickMenuModel.move(original, other, slider, 0));
		equal(false, QuickMenuModel.move(original, other, toggle, 3));

		var menuColor = [0.1, 0.2, 0.3, 0.4];
		var tabColor = [0.2, 0.3, 0.4, 0.5];
		var localColor = [0.3, 0.4, 0.5, 0.6];
		Reflect.setField(restored.style.colors, "ChildBg", menuColor);
		equal(menuColor, tab.style.color("WindowBg", restored.style));
		Reflect.setField(restored.style.colors, "Button", menuColor);
		Reflect.setField(tab.style.colors, "Button", tabColor);
		Reflect.setField(toggle.style.colors, "Button", localColor);
		equal(localColor, toggle.style.color("Button", tab.style, restored.style));
		Reflect.deleteField(toggle.style.colors, "Button");
		equal(tabColor, toggle.style.color("Button", tab.style, restored.style));
		Reflect.deleteField(tab.style.colors, "Button");
		equal(menuColor, toggle.style.color("Button", tab.style, restored.style));
		toggle.style.setMetric("FrameRounding", 0);
		toggle.style.setMetric("FramePadding", 12);
		toggle.style.setMetric("FramePadding", -1);
		toggle.style.setMetric("FrameBorderSize", 50);
		var fixture = haxe.Json.stringify(restored.dump());
		restored.load(haxe.Json.parse(fixture));
		equal(1, restored.dump().version);
		equal(2, restored.tabs.length);
		equal(slider.id, restored.tabs[0].rows[1].widgets[0].id);
		var persisted = restored.tabs[0].rows[0].widgets[1].style;
		equal(0, Reflect.field(persisted.metrics, "FrameRounding"));
		equal(8, Reflect.field(persisted.metrics, "FrameBorderSize"));
		equal(false, Reflect.hasField(persisted.metrics, "FramePadding"));
		equal(false, Reflect.hasField(persisted.colors, "Button"));
		equal(0.4, persisted.color("Button", restored.tabs[0].style, restored.style)[3]);
		Reflect.deleteField(restored.style.colors, "Button");
		equal(null, persisted.color("Button", restored.tabs[0].style, restored.style));

		var future = {version:2, extra:"keep"};
		restored.load(future);
		equal(false, restored.supported);
		equal("keep", Reflect.field(restored.dump(), "extra"));
		restored.load(null);
		equal(true, restored.supported);
		equal(0, restored.tabs.length);
		var firstAddition = restored.append("button", "open.auras");
		equal(1, restored.tabs.length);
		equal("open.auras", firstAddition.widget.action);
		var anotherTab = restored.addTab();
		var secondAddition = restored.append("toggle", "show.health", anotherTab, firstAddition.row);
		equal(anotherTab.id, secondAddition.tab.id);
		equal(anotherTab.rows[0].id, secondAddition.row.id);
		equal(1, firstAddition.row.widgets.length);
		equal(1, secondAddition.row.widgets.length);
		restored.tabs.remove(anotherTab);
		var afterRemoval = restored.append("button", "open.loot", anotherTab, secondAddition.row);
		equal(firstAddition.row.id, afterRemoval.row.id);
		equal(2, firstAddition.row.widgets.length);
		Sys.println("Quick Menu model PASS");
	}
}
