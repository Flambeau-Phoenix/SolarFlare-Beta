package solarflare.ui;

/** Only IDs survive a catalog change. History and recent destinations are session-only. */
class HubNavModel {
	public var favorites(default, null):Array<String> = [];
	public var recent(default, null):Array<String> = [];
	public var history(default, null):Array<String> = [];

	public function new() {}

	public function load(data:Dynamic):Void {
		favorites = [];
		if (!Std.isOfType(data, Array)) return;
		for (v in (cast data:Array<Dynamic>)) {
			if (!Std.isOfType(v, String)) continue;
			var id:String = v;
			if (id.length > 0 && id.length <= 256 && !favorites.contains(id)) favorites.push(id);
		}
	}

	public function toggle(id:String):Void {
		if (!favorites.remove(id)) favorites.push(id);
	}

	public function move(id:String, target:String):Bool {
		var index = favorites.indexOf(target);
		if (index < 0 || id == target || !favorites.remove(id)) return false;
		favorites.insert(index, id);
		return true;
	}

	public function visit(id:String):Void {
		recent.remove(id);
		recent.unshift(id);
		if (recent.length > 5) recent.pop();
	}

	public function remember(current:String, next:String):Void {
		if (current == next || (history.length > 0 && history[history.length - 1] == current)) return;
		history.push(current);
		if (history.length > 32) history.shift();
	}

	public function resetPages():Void history = [];

	// Keep this explicit. The shared registry also contains import, reset and replace commands.
	public static function allowed(id:String, kind:String, panel:Bool):Bool {
		if (StringTools.startsWith(id, "panel.")) return false; // same destination as hub.*
		if (panel || kind == "toggle" || kind == "slider") return true;
		return switch id {
			case "open.resources" | "open.geaux" | "open.barter" | "open.extra" | "open.stacks" |
				"open.auras" | "combat.builder" | "open.monsterMap" | "open.loot" | "open.craft" |
				"open.lfg" | "hud.arrange": true;
			default: ~/^(hub\.[0-9]+|resource\.[a-z]+|lfg\.page\..+|(barter|extra\.bar)\..+\.open|stacks\..+\.edit)$/.match(id);
		}
	}

	public static function words(query:String):Array<String> {
		return [for (word in ~/\s+/g.split(query.toLowerCase())) if (word != "") switch word {
			case "hp": "health";
			case "mp": "mana";
			case "move" | "place": "position";
			case "hide" | "visibility": "show";
			case "transparency": "transparent";
			case "alpha": "opacity";
			case "align" | "snap": "arrange";
			default: word;
		}];
	}

	public static function score(tokens:Array<String>, id:String, caption:String, category:String):Int {
		var name = caption.toLowerCase();
		var key = id.toLowerCase();
		var group = category.toLowerCase();
		var rank = StringTools.startsWith(key, "resource.") || StringTools.startsWith(key, "open.") ? 6 :
			StringTools.startsWith(key, "hub.") ? 5 : 0;
		for (token in tokens) {
			if (key == token) rank += 100;
			else if (StringTools.startsWith(name, token)) rank += 16;
			else if (name.indexOf(token) >= 0 || key.indexOf(token) >= 0) rank += 14;
			else if (group.indexOf(token) >= 0) rank += 1;
			else return -1;
		}
		return rank;
	}
}
