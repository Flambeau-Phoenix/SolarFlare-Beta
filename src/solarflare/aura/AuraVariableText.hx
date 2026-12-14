package solarflare.aura;

/** Compiled on observation when the author changes the text or variable list. */
class AuraVariableText {
	var content:String;
	var list:Array<AuraVariableDef>;
	var sourceId:String;
	var parts:Array<String> = [];
	var slots:Array<AuraVariableDef> = [];
	public var invalid(default,null):String = "";
	var source:AuraVariableDef;
	var keys:Array<String> = [];
	var live:String;
	var prior:Array<Float> = [];
	var previousWhole:Bool;

	public function new() {}

	public function prepare(raw:String, vars:Array<AuraVariableDef>, id:String):Void {
		if (raw == content && vars == list && sourceId == id) return;
		content = raw;
		list = vars;
		sourceId = id;
		source = AuraVariableDef.find(vars,id);
		if (source != null) source.needsSource = true;
		invalid = id != "" && source == null ? "Unknown source" : "";
		parts.resize(0);
		slots.resize(0);
		keys.resize(0);
		live = null;
		prior.resize(0);
		var pattern = ~/\{([a-z][a-z0-9_]*)(\.active)?\}/;
		var offset = 0;
		var start = 0;
		while (pattern.matchSub(raw,offset)) {
			var pos = pattern.matchedPos();
			offset = pos.pos + pos.len;
			var key = pattern.matched(1);
			var active = pos.len > key.length + 2;
			if (!active && AuraVariableDef.STANDARD.indexOf(key) >= 0) {
				if (id == "" || (key != "time" && (key != "stacks" || (source != null && !source.statusSource())))) continue;
			}
			var v = AuraVariableDef.named(vars,key);
			if (!active && source != null && ((key == "time" && (source.property == "durationLeft" || source.property == "cooldownLeft"))
				|| (key == "stacks" && source.property == "stacks"))) v = source;
			if (active) key = ".active";
			if (v == null && key != "time" && key != "stacks") invalid = pattern.matched(0);
			parts.push(raw.substring(start,pos.pos));
			slots.push(v);
			// An empty slot can represent a bound standard token or a missing custom token.
			keys[slots.length - 1] = key;
			start = offset;
		}
		parts.push(raw.substr(start));
	}

	/** Observe only the precision that can affect the printed result. */
	public function refresh(whole:Bool):Void {
		var changed = live == null || previousWhole != whole;
		for (i in 0...slots.length) {
			var v = slots[i] != null ? slots[i].value : source == null ? null :
				keys[i] == "time" ? source.timeValue : keys[i] == "stacks" ? source.stackValue : null;
			var sample:Float = v == null || !v.known ? Math.NEGATIVE_INFINITY : switch (v.kind) {
				case Boolean: v.boolValue ? 1 : 0;
				case Count: v.intValue;
				case Percent: Math.round(v.numberValue * 100);
				case Number: v.numberValue;
				case Duration: whole ? Math.ceil(v.numberValue - 1e-9) : Math.round(v.numberValue * 10);
				default: 0;
			}
			if (keys[i] == ".active" && slots[i] != null) {
				var hit = slots[i].active();
				sample = hit == null ? Math.NEGATIVE_INFINITY : hit ? 1 : 0;
			}
			if (changed || prior[i] != sample) {
				changed = true;
				prior[i] = sample;
			}
		}
		if (changed) {
			previousWhole = whole;
			live = format(whole);
		}
	}

	public inline function read(whole:Bool, preview:Bool, stacks:Int, left:Float):String
		return !preview && live != null && previousWhole == whole ? live : format(whole,preview,stacks,left);

	public function format(whole:Bool, preview:Bool = false, stacks:Int = 0, left:Float = 0):String {
		if (slots.length == 0) return content;
		var result = parts[0];
		for (i in 0...slots.length) {
			var v = slots[i];
			if (preview && (v != null || (source != null && (keys[i] == "time" || keys[i] == "stacks")))) {
				var d = v == null ? null : v.descriptor;
				result += switch (keys[i] == ".active" ? "bool" : d == null ? (keys[i] == "time" ? "time" : "count") : switch (d.kind) {
					case Duration: "time"; case Percent: "percent"; case Count: "count"; case Number: "number"; default: "bool";
				}) {
					case "number": "42";
					case "count": Std.string(stacks);
					case "time": AuraTimeText.token(left,left == -1,whole);
					case "percent": "50%";
					default: "1";
				}
			} else if (keys[i] == ".active" && v != null) {
				var hit = v.active();
				result += hit == null ? "" : hit ? "1" : "0";
			} else if (v != null) result += AuraVariableDef.display(v.value,whole);
			else if (source != null) {
				if (keys[i] == "time") result += AuraVariableDef.display(source.timeValue,whole);
				else if (keys[i] == "stacks") result += AuraVariableDef.display(source.stackValue,whole);
			}
			result += parts[i+1];
		}
		return result;
	}
}
