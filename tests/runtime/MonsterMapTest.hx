import solarflare.loot.WorldMapModel;
import solarflare.loot.WorldMapModel.MapView;
import solarflare.cdb.LootCatalog;
import solarflare.cdb.ItemIconCatalog;

class MonsterMapTest {
	static function frames(sheet:String):Dynamic {
		return haxe.Json.parse(sys.io.File.getContent("assets/icons/" + sheet + ".json")).frames;
	}

	static function checkFrame(atlas:Dynamic, key:String):Void {
		var frame = Reflect.field(atlas, key);
		if (frame == null || frame.w <= 0 || frame.h <= 0 || frame.x < 0 || frame.y < 0
			|| frame.x + frame.w > frame.atlas_w || frame.y + frame.h > frame.atlas_h)
			throw "Missing or invalid World Map art: " + key;
	}

	static function main() {
		var model = new WorldMapModel();
		ItemIconCatalog.keep();
		var portraits = frames("atlas2");
		var loot = frames("atlas_loot");
		var consumables = frames("atlas_consumables");
		var unitIds = new Map<String, Bool>();
		var itemIds = new Map<String, Bool>();
		var data = model.chart;
		var image = new format.png.Reader(new haxe.io.BytesInput(haxe.Resource.getBytes("monster-chart"))).read();
		var header = format.png.Tools.getHeader(image);
		if (header.width != data.width || header.height != data.height) throw "Map size mismatch";
		var pixels = format.png.Tools.extract32(image);
		var entries = data.entries;
		var linked = 0;
		var names = new Map<String,Bool>();
		var points = 0;
		var groups = 0;
		for (monster in entries) {
			if (monster.name == null || monster.name == "" || names.exists(monster.name)) throw "Invalid name";
			names.set(monster.name, true);
			if (monster.variants.length == 0) throw "No portrait for " + monster.name;
			for (form in monster.variants) {
				if (model.area(form.zone) == null || form.level <= 0 || form.maxLevel < form.level)
					throw "Invalid variant for " + monster.name;
				checkFrame(portraits, form.portrait + ".png");
				unitIds.set(form.portrait, true);
			}
			var locations = monster.points;
			if (monster.unitTable != "" || monster.familyTable != "") linked++;
			for (id in [monster.unitTable, monster.familyTable]) {
				if (id == "") continue;
				if (LootCatalog.table(id) == null) throw "Missing table " + id;
				var items = model.loot(id);
				if (items == null || items.length == 0) throw "No items for " + id;
				for (item in items) {
					if (item != LootCatalog.item(item.id)) throw "Unlinked item " + item.id;
					if (item.art == "" && (item.id == "WorldLoot" || item.id == "WorldRecipeWithJob")) continue;
					var icon = ItemIconCatalog.find(item.art);
					if (icon == null) throw "No art for " + item.id;
					checkFrame(icon.sheet == "atlas_loot" ? loot : consumables, item.art);
					itemIds.set(item.id, true);
				}
			}
			if (locations.length == 0) throw "Missing locations";
			for (p in locations) {
				var x:Int = p.x, y:Int = p.y;
				if (model.zoneAt(x,y) != model.area(p.zone)) throw "Wrong area for " + monster.name;
				if (x < 0 || x >= header.width || y < 0 || y >= header.height || p.place == null || p.place == "")
					throw "Invalid point for " + monster.name;
				var pixel = pixels.getInt32((y * header.width + x) * 4) & 0xFFFFFF;
				if (pixel == 0x101D31 || pixel == 0x172940) throw "Marker outside mapped regions for " + monster.name;
				if (p.group) groups++;
				points++;
			}
		}
		if (groups == 0 || points == groups || data.labels.length == 0 || data.landmarks.length == 0)
			throw "Missing groups, spawners, areas or landmarks";
		var view = new MapView(data);
		view.resize(392, 350);
		var filtered = 0, localPoints = 0;
		for (area in data.labels) {
			if (model.zoneAt(area.x, area.y) != area) throw "Misplaced zone label " + area.name;
			model.filter(area.id, "");
			view.fit(model);
			if (model.selected != null || model.results.length != model.count(area.id)) throw area.id;
			for (monster in model.results) {
				if (model.variant(monster).zone != area.id) throw "Wrong portrait zone for " + monster.name;
				model.select(monster);
				if (model.points.length == 0) throw "Unexpected zone member";
				view.fit(model);
				for (p in model.points) {
					if (p.zone != area.id) throw "Leaking zone";
					if (Math.abs(p.x-view.cx) > view.halfX || Math.abs(p.y-view.cy) > view.halfY) throw "Marker outside view";
					filtered++;
				}
			}
			for (place in model.placeOptions()) {
				if (place == "") continue;
				model.filter(area.id, "", place);
				if (model.results.length == 0) throw "Empty place " + place;
				view.fit(model);
				for (m in model.results) {
					model.select(m);
					for (p in model.points) {
						if (p.zone != area.id || p.place != place) throw "Wrong location";
						if (Math.abs(p.x-view.cx) > view.halfX || Math.abs(p.y-view.cy) > view.halfY) throw "Place bounds";
						localPoints++;
					}
				}
			}
		}
		if (filtered != points || localPoints != points) throw "Lost or duplicated zone points";
		model.filter("Z1_Enripit", "Nightspawn");
		if (model.variant(model.selected).portrait != "ImpDemon_Red") throw "Expected Enripit Nightspawn";
		model.filter("Z2_Krisomal", "Nightspawn");
		if (model.variant(model.selected).portrait != "ImpDemon_GreyBlue") throw "Expected Krisomal Nightspawn";
		model.filter("Z1_Primevalley", " GOLEM ");
		if (model.selected == null || model.selected.name != "Golem" || model.loot(model.selected.familyTable).length == 0)
			throw "Expected Golem's nested drop tables";
		model.filter("", "Spirit of Lava");
		if (model.selected.unitTable != "LavaFoes" || model.selected.familyTable != "Spirits") throw "Loot provenance";
		model.filter("", "no such monster");
		if (model.selected != null || model.points.length != 0 || model.results.length != 0) throw "Stale selection";
		view.reset();
		view.magnify(4);
		var x = view.cx + 42/view.scale, y = view.cy - 27/view.scale;
		view.magnify(1.4, 42, -27);
		if (Math.abs(view.cx + 42/view.scale - x) > 0.001 || Math.abs(view.cy - 27/view.scale - y) > 0.001)
			throw "Zoom anchor drift";
		view.pan(100000, -100000);
		if (view.cx != view.halfX || view.cy != data.height - view.halfY) throw "Pan bounds";
		view.magnify(0.001);
		if (view.zoom != 1 || view.cx != data.width/2 || view.cy != data.height/2) throw "Reset bounds";
		Sys.println('World Map PASS: ${entries.length} monsters, $linked with loot, $points locations, $groups group possibilities');
		Sys.println('Artwork PASS: ${Lambda.count(unitIds)} portrait keys, ${Lambda.count(itemIds)} item icons');
	}
}
