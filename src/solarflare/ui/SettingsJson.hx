package solarflare.ui;

import haxe.Json;

private typedef Encoded = {snapshot:Dynamic, text:String, verified:Bool};

/** ProfileBank stores detached snapshots and replaces them on edits. Only
 * reuse a snapshot while its object identity survives. Metadata, bindings,
 * recovery data and the active profile are always encoded afresh.
 *
 * `checkText` is the same document with each already verified, unchanged
 * snapshot replaced by {}. Once the bytes on disk equal the encoded text,
 * parsing and validating it covers everything not proven by an earlier save. */
class SettingsJson {
	var cache = new Map<String,Encoded>();
	public var hits(default,null) = 0;
	public var checkText(default,null) = "";

	public function new() {}

	public function encode(data:Dynamic):String {
		hits = 0;
		var bank = Reflect.field(data, "universalProfiles");
		if (bank == null || !Std.isOfType(bank.records, Array)) {
			cache = new Map();
			return checkText = Json.stringify(data);
		}
		var next = new Map<String,Encoded>();
		var records:Array<Dynamic> = bank.records;
		var out = new StringBuf();
		var check = new StringBuf();
		function both(text:String) { out.addSub(text,0); check.addSub(text,0); }
		openObject(both, data, "universalProfiles");
		openObject(both, bank, "records");
		both("[");
		for (i in 0...records.length) {
			var record = records[i];
			var id:String = record.id;
			var snapshot:Dynamic = record.snapshot;
			var prior = cache.get(id);
			if (id != bank.active && prior != null && prior.snapshot == snapshot) hits++;
			else prior = {snapshot:snapshot, text:Json.stringify(snapshot), verified:false};
			next.set(id, prior);
			if (i > 0) both(",");
			openObject(both, record, "snapshot");
			out.addSub(prior.text, 0);
			check.addSub(prior.verified ? "{}" : prior.text, 0);
			both("}");
		}
		both("]}}");
		cache = next;
		checkText = check.toString();
		return out.toString();
	}

	/** True when this snapshot's text is ready to reuse. */
	public function knows(id:String, snapshot:Dynamic):Bool {
		var prior = cache.get(id);
		return prior != null && prior.snapshot == snapshot;
	}

	/**
	 * Encode one inactive snapshot ahead of a save. `check` receives the parsed text and throws if it is not
	 * a valid profile; then nothing is remembered and the save reports the problem itself.
	 */
	public function prepare(id:String, snapshot:Dynamic, check:Dynamic->Void):Bool {
		if (snapshot == null || knows(id, snapshot)) return false;
		var text = Json.stringify(snapshot);
		try check(Json.parse(text)) catch (_:Dynamic) return false;
		cache.set(id, {snapshot:snapshot, text:text, verified:true});
		return true;
	}

	/** Call only after the disk comparison, parse and validation all passed. */
	public function accept():Void {
		for (entry in cache) entry.verified = true;
		checkText = "";
	}

	// Leave the nested field last so the entire file uses one output buffer.
	static function openObject(add:String->Void, value:Dynamic, key:String):Void {
		add("{");
		for (name in Reflect.fields(value)) {
			if (name == key) continue;
			var field = Reflect.field(value,name);
			if (Reflect.isFunction(field)) continue;
			add(Json.stringify(name));
			add(":");
			add(Json.stringify(field));
			add(",");
		}
		add(Json.stringify(key));
		add(":");
	}
}
