package solarflare.cdb;

typedef ItemArt = {
	var id:String;
	var name:String;
	var sheet:String;
	var key:String;
	var consumable:Bool;
	var loot:Bool;
}

/** Bare IDs belong to skills, portraits and UI art. Items use a separate namespace. */
class ItemIconCatalog {
	public static var entries(default,null):Array<ItemArt> = [];
	static var byKey = new Map<String, ItemArt>();
	static var ready = false;

	public static function keep():Void {
		if (ready) return;
		ready = true;
		var data = haxe.Resource.getString("item-icons");
		if (data == null) return;
		entries = haxe.Json.parse(data).items;
		for (item in entries) {
			register("item_" + item.id, item);
			if (item.consumable) register("consumable_" + item.id, item);
			if (item.loot) register("loot_" + item.id, item);
		}
	}

	static function register(key:String, item:ItemArt):Void {
		byKey.set(key, item);
		byKey.set(key + ".png", item);
	}

	public static inline function find(key:String):ItemArt {
		return key == null ? null : byKey.get(key);
	}

	public static function isConsumable(key:String):Bool {
		var item = find(key);
		return item != null && item.consumable;
	}
}
