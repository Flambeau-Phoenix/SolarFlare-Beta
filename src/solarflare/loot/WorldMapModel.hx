package solarflare.loot;

import solarflare.cdb.LootCatalog;
import solarflare.cdb.LootCatalog.LootItem;

typedef SpawnPoint = {x:Int, y:Int, place:String, zone:String, group:Bool};
typedef MonsterVariant = {zone:String, portrait:String, level:Int, maxLevel:Int};
typedef Monster = {
	name:String, unitTable:String, familyTable:String,
	variants:Array<MonsterVariant>, points:Array<SpawnPoint>
};
typedef MapZone = {id:String, name:String, x:Int, y:Int, left:Int, right:Int, top:Int, bottom:Int};
typedef Chart = {
	width:Int, height:Int,
	labels:Array<MapZone>,
	landmarks:Array<{x:Int, y:Int}>,
	entries:Array<Monster>
};

/** Index the static chart once. Zone identity never depends on a translated place name. */
class WorldMapModel {
	public final chart:Chart;
	final hits:haxe.io.Bytes;
	final boundaryPoints:Map<Int, MapZone> = [];
	final zones:Map<String, MapZone> = [];
	final members:Map<String, Array<Monster>> = [];
	final places:Map<String, Array<String>> = [];
	final locations:Map<String, Array<SpawnPoint>> = [];
	final drops:Map<String, Array<LootItem>> = [];
	public final zoneIds = [""];
	public var zone(default, null):String = "";
	public var place(default, null):String = "";
	public var query(default, null):String = "";
	public var results(default, null):Array<Monster>;
	public var selected(default, null):Monster;
	public var points(default, null):Array<SpawnPoint> = [];

	public function new() {
		chart = haxe.Json.parse(haxe.Resource.getString("monster-map"));
		hits = haxe.Resource.getBytes("world-map-zones");
		if (hits == null || hits.length != chart.width * chart.height / 16) throw "Invalid World Map zone index";
		LootCatalog.keep();
		members.set("", chart.entries);
		places.set("", [""]);
		for (area in chart.labels) {
			zones.set(area.id, area);
			members.set(area.id, []);
			places.set(area.id, [""]);
			zoneIds.push(area.id);
		}
		for (monster in chart.entries) {
			for (point in monster.points) {
				var list = members.get(point.zone);
				if (list.length == 0 || list[list.length - 1] != monster) list.push(monster);
				var key = point.zone + "/" + point.place;
				if (!locations.exists(key)) {
					locations.set(key, []);
					places.get(point.zone).push(point.place);
				}
				locations.get(key).push(point);
				// A 4x4 hit cell can straddle two authored zones. Resolve the exact exception.
				if (zoneAt(point.x, point.y) != zones.get(point.zone))
					boundaryPoints.set(point.y * chart.width + point.x, zones.get(point.zone));
			}
			for (id in [monster.unitTable, monster.familyTable]) {
				if (id == "" || drops.exists(id)) continue;
				var items = [];
				for (row in LootCatalog.flatten(id)) {
					var item = LootCatalog.item(row.item);
					if (item != null && row.chance > 0) items.push(item);
				}
				drops.set(id, items);
			}
		}
		for (options in places) options.sort(Reflect.compare);
		results = chart.entries;
	}

	public function area(id:String):MapZone return zones.get(id);
	public function count(id:String):Int return members.get(id).length;
	public function placeOptions():Array<String> return places.get(zone);
	public function focusPoints():Array<SpawnPoint> {
		return place != "" && points.length == 0 ? locations.get(zone + "/" + place) : points;
	}
	public function loot(id:String):Array<LootItem> return drops.get(id);

	public function variant(monster:Monster):MonsterVariant {
		if (zone != "") for (v in monster.variants) if (v.zone == zone) return v;
		return monster.variants[0];
	}

	public function zoneAt(x:Float, y:Float):MapZone {
		if (x < 0 || y < 0 || x >= chart.width || y >= chart.height) return null;
		var exact = boundaryPoints.get(Std.int(y) * chart.width + Std.int(x));
		if (exact != null) return exact;
		var i = hits.get(Std.int(y / 4) * Std.int(chart.width / 4) + Std.int(x / 4));
		return i == 0 ? null : chart.labels[i - 1];
	}

	public function filter(id:String, text:String, local:String = ""):Void {
		zone = id;
		place = places.get(id).contains(local) ? local : "";
		query = StringTools.trim(text).toLowerCase();
		results = members.get(id);
		if (place != "") results = results.filter(function(m) {
			for (p in m.points) if (p.zone == zone && p.place == place) return true;
			return false;
		});
		if (query.length > 0)
			results = results.filter(m -> m.name.toLowerCase().indexOf(query) >= 0);
		select(query.length > 0 && results.length > 0 ? results[0] : null);
	}

	public function select(monster:Monster):Void {
		selected = monster;
		points = monster == null ? [] : zone == "" ? monster.points :
			monster.points.filter(p -> p.zone == zone && (place == "" || p.place == place));
	}
}

/** Map camera in chart pixels. All controls use the same bounds and zoom limits. */
class MapView {
	final width:Int;
	final height:Int;
	public var cx(default, null):Float;
	public var cy(default, null):Float;
	public var zoom(default, null):Float = 1;
	public var scale(default, null):Float = 1;
	public var halfX(default, null):Float = 0;
	public var halfY(default, null):Float = 0;
	var base:Float = 1;
	var w:Float = 1;
	var h:Float = 1;

	public function new(chart:Chart) {
		width = chart.width;
		height = chart.height;
		reset();
	}

	public function reset():Void {
		zoom = 1;
		cx = width / 2;
		cy = height / 2;
		update();
	}

	public function resize(w:Float, h:Float):Void {
		this.w = w;
		this.h = h;
		base = Math.min(w / width, h / height);
		update();
	}

	function update():Void {
		zoom = Math.max(1, Math.min(16, zoom));
		scale = base * zoom;
		halfX = Math.min(width / 2, w / (2 * scale));
		halfY = Math.min(height / 2, h / (2 * scale));
		cx = Math.max(halfX, Math.min(width - halfX, cx));
		cy = Math.max(halfY, Math.min(height - halfY, cy));
	}

	public function pan(dx:Float, dy:Float):Void {
		cx -= dx / scale;
		cy -= dy / scale;
		update();
	}

	/** Offset from the viewport center to keep the point under the mouse stationary. */
	public function magnify(factor:Float, dx:Float = 0, dy:Float = 0):Void {
		var old = scale;
		zoom = Math.max(1, Math.min(16, zoom * factor));
		var shift = 1 / old - 1 / (base * zoom);
		cx += dx * shift;
		cy += dy * shift;
		update();
	}

	public function fit(model:WorldMapModel):Void {
		var x0 = width, y0 = height, x1 = 0, y1 = 0;
		var locations = model.focusPoints();
		if (locations.length > 0) {
			for (p in locations) {
				if (p.x < x0) x0 = p.x;
				if (p.y < y0) y0 = p.y;
				if (p.x > x1) x1 = p.x;
				if (p.y > y1) y1 = p.y;
			}
		} else {
			var area = model.area(model.zone);
			if (area == null) { reset(); return; }
			x0 = area.left; y0 = area.top; x1 = area.right; y1 = area.bottom;
		}
		var pad = locations.length > 0 ? 140 : 42;
		cx = (x0 + x1) / 2;
		cy = (y0 + y1) / 2;
		zoom = Math.min(10, Math.min(w / (x1 - x0 + pad), h / (y1 - y0 + pad)) / base);
		update();
	}
}
