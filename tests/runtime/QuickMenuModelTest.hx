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
