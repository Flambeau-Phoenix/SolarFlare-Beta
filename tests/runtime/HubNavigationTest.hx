import solarflare.ui.HubNavModel;
import solarflare.cdb.LootCatalog;

class HubNavigationTest {
	static var checks = 0;
	static function check(value:Bool, label:String):Void {
		if (!value) throw label;
		checks++;
	}

	static function main() {
		var nav = new HubNavModel();
		nav.load(null);
		check(nav.favorites.length == 0, "old settings");
		nav.load(haxe.Json.parse('["hub.1",false,7,null,"","hub.1","position.mana","barter.old.open"]'));
		check(nav.favorites.join("/") == "hub.1/position.mana/barter.old.open", "validate, deduplicate and retain missing bars");
		check(nav.move("hub.1", "barter.old.open"), "move right");
		check(nav.favorites.join("/") == "position.mana/barter.old.open/hub.1", "right drop index");
		check(nav.move("hub.1", "position.mana"), "move left");
		check(!nav.move("hub.1","missing") && !nav.move("missing","hub.1"), "stale drag target");
		nav.toggle("position.mana");
		nav.toggle("open.geaux");
		var restored = new HubNavModel();
		restored.load(haxe.Json.parse(haxe.Json.stringify(nav.favorites)));
		check(restored.favorites.join("/") == "hub.1/barter.old.open/open.geaux", "persist order");
		for (i in 0...8) nav.visit("hub." + i);
		nav.visit("hub.4");
		check(nav.recent.join("/") == "hub.4/hub.7/hub.6/hub.5/hub.3", "unique last five");
		nav.remember("hub.1", "hub.1");
		nav.remember("hub.1", "position.mana");
		nav.remember("position.mana", "hub.2");
		check(nav.history.pop() == "position.mana" && nav.history.pop() == "hub.1" && nav.history.length == 0, "Back");
		for (i in 0...50) nav.remember("hub." + i,"hub." + (i+1));
		check(nav.history.length == 32, "bounded history");
		nav.resetPages();
		check(nav.history.length == 0 && nav.recent.length == 5 && nav.favorites.length == 3, "profile transition");
		for (id in ["barter.replace","barter.a.fill","barter.a.replace","native.restore","settings.resetDock",
			"theme.gold","auras.set.test.1","settings.save","unknown","open.unknown"])
			check(!HubNavModel.allowed(id,"button",false), "unsafe " + id);
		for (id in ["hub.1","barter.one.open","extra.bar.two.open","stacks.three.edit","resource.mana",
			"lfg.page.All","combat.builder","open.monsterMap","hud.arrange"])
			check(HubNavModel.allowed(id,"button",false), "destination " + id);
		check(!HubNavModel.allowed("panel.1","button",true), "duplicate module");
		check(HubNavModel.allowed("position.mana","button",true), "embedded control");
		check(HubNavModel.allowed("show.mana","toggle",false), "toggle");
		check(HubNavModel.allowed("size.mana","slider",false), "slider");
		function score(q:String,id:String,name:String) return HubNavModel.score(HubNavModel.words(q),id,name,"Resources");
		check(score("mana","resource.mana","Open Mana/Spark settings") > score("mana","show.mana","Show Mana"), "prefer settings");
		check(score("  MOVE  mp ","position.mana","Mana/Spark position") > 0, "alias");
		check(score("HP lock","lock.health","Lock health bar") > 0, "multiword");
		check(score("mana lock","show.mana","Show Mana") < 0, "require all tokens");
		check(score("ressource","lock.health","Verrouiller la ressource") > 0, "translated caption");
		check(score("resources","lock.health","Lock health bar") > 0, "category");
		check(score("position.mana","position.mana","Position") >= 100, "exact stable ID");
		LootCatalog.keep();
		check(!LootCatalog.hasDropSource(null) && !LootCatalog.hasDropSource("missing.item"), "unknown ID");
		var data = haxe.Json.parse(haxe.Resource.getString("craft-helper"));
		var linked = 0, absent = 0;
		for (key in Reflect.fields(data.items)) {
			var item = LootCatalog.item(key);
			if (LootCatalog.hasDropSource(key)) {
				check(item != null && item.id == key && (item.bosses.length > 0 ||
					Lambda.exists(item.drops, d -> LootCatalog.table(d.table) != null)), "incorrect route for " + key);
				linked++;
			} else absent++;
		}
		check(linked > 0 && absent > 0, "both linked and unavailable ingredients");
		trace(checks + " checks, " + linked + " linked craft items, " + absent + " without a listed drop");
	}
}
