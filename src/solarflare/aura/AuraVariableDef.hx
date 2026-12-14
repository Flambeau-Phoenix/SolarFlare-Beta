package solarflare.aura;

import solarflare.aura.signal.AuraConditionDef;
import solarflare.aura.signal.AuraConditionValidator;
import solarflare.aura.signal.AuraRuleEvaluator;
import solarflare.aura.signal.AuraResolvedValue;
import solarflare.aura.signal.AuraSignalCatalog;

/** Scope and property are encoded in the existing typed signal ID. */
class AuraVariableDef {
	public static final STATUS = ["present","stacks","durationLeft","durationProgress"];
	public static final SKILL = ["ready","inCooldown","cooldownLeft","cooldownProgress","charges","chargesMax","affordable"];
	public static final STANDARD = ["time","stacks","counter","name","distance"];
	public static inline var MAX = 128;
	public final id:String;
	public final alias:String;
	public final signal:String;
	public final descriptor:solarflare.aura.signal.AuraSignalDescriptor;
	public final subject:String;
	public final token:String;
	public final activeToken:String;
	public final activation:AuraConditionDef;
	public final value = new AuraResolvedValue();
	public var needsSource:Bool = false;
	public final stackValue = new AuraResolvedValue();
	public final timeValue = new AuraResolvedValue();
	public final prefix:String;
	public final property:String;

	public function new(id:String, alias:String, signal:String, subject:String, ?test:AuraConditionDef) {
		this.id = id;
		this.alias = alias;
		this.signal = signal;
		descriptor = AuraSignalCatalog.find(signal);
		meterSignal = canMeter(signal);
		this.subject = subject;
		token = "{" + alias + "}";
		activeToken = "{" + alias + ".active}";
		activation = test == null ? null : test.clone();
		if (activation != null) {
			activation.signal = signal;
			activation.subject = subject;
			activation.variableId = "";
			activation.subjectLabel = "";
		}
		var split = signal.lastIndexOf(".") + 1;
		prefix = signal.substr(0, split);
		property = signal.substr(split);
	}

	public static function supported(signal:String):Bool return signal != null && AuraSignalCatalog.find(signal) != null;

	public static function batch(signal:String):Bool {
		var n = signal.lastIndexOf(".") + 1;
		return switch (signal.substr(0,n)) {
			case "skill.": SKILL.indexOf(signal.substr(n)) >= 0;
			case "status.", "target.status.": STATUS.indexOf(signal.substr(n)) >= 0;
			default: false;
		}
	}

	public static function validSubject(signal:String,subject:String):Bool {
		var d = AuraSignalCatalog.find(signal);
		if (d == null || subject == null) return false;
		if (d.subjectKind == "") return subject == "";
		if (StringTools.trim(subject) == "") return false;
		if (signal == "custom.script") return haxe.io.Bytes.ofString(subject).length <= 4096 && subject.indexOf("\x00") < 0;
		return subject.length <= 256 && !~/[\x00-\x1f]/.match(subject);
	}

	public inline function statusSource():Bool return subject != "" && (prefix == "status." || prefix == "target.status.");
	public inline function timeSource():Bool return statusSource() || prefix == "skill." || prefix == "consumable.";

	public static function suffix(prop:String):String return switch (prop) {
		case "durationLeft","cooldownLeft": "time";
		case "durationProgress","cooldownProgress": "percent";
		case "present": "active";
		case "chargesMax": "max_charges";
		case "inCooldown": "on_cooldown";
		default: prop;
	}

	public static function slug(s:String):String {
		var base = ~/^_+|_+$/g.replace(~/[^a-z0-9]+/g.replace(s.toLowerCase(), "_"), "");
		if (base == "" || ~/^[0-9]/.match(base)) base = "effect_" + base;
		return base.substr(0,44);
	}

	static final aliasPattern = ~/^[a-z][a-z0-9_]{0,63}$/;
	public static function valid(alias:String):Bool
		return alias != null && aliasPattern.match(alias) && STANDARD.indexOf(alias) < 0;

	public static function find(list:Array<AuraVariableDef>, id:String):AuraVariableDef {
		if (list != null && id != null && id != "") for (v in list) if (v.id == id) return v;
		return null;
	}

	public static function named(list:Array<AuraVariableDef>, alias:String):AuraVariableDef {
		if (list != null) for (v in list) if (v.alias == alias) return v;
		return null;
	}

	public static function unique(list:Array<AuraVariableDef>, base:String):String {
		var alias = base;
		var i = 2;
		while (STANDARD.indexOf(alias) >= 0 || named(list,alias) != null) alias = base.substr(0,59) + "_" + i++;
		return alias;
	}

	public static function nextId(list:Array<AuraVariableDef>):String {
		var i = 1;
		while (find(list,"v" + i) != null) i++;
		return "v" + i;
	}

	public static function defaultTest(c:AuraConditionDef):Void {
		var d = AuraSignalCatalog.find(c.signal);
		if (d == null) return;
		c.op = AuraConditionValidator.defaultOperator(d);
		c.numberValue = d.kind == Count || c.op == "within" ? 1 : 0;
		if (c.op == "gte" && d.kind != Count) c.op = "gt";
		c.boolValue = true;
		c.negate = false;
	}

	public function matchesTest(c:AuraConditionDef):Bool {
		return activation == null ? c == null : c != null && c.op == activation.op && c.negate == activation.negate
			&& (descriptor.kind == Boolean ? c.boolValue == activation.boolValue : c.numberValue == activation.numberValue);
	}

	public function toObj():Dynamic {
		var row:Dynamic = {id:id, alias:alias, signal:signal, subject:subject};
		var c = activation;
		if (c != null) row.activation = {op:c.op, threshold:c.numberValue, expected:c.boolValue, invert:c.negate};
		return row;
	}

	public static function parse(raw:Dynamic):Array<AuraVariableDef> {
		var out:Array<AuraVariableDef> = [];
		if (!Std.isOfType(raw, Array)) return out;
		var rows:Array<Dynamic> = cast raw;
		for (r in rows) {
			if (out.length >= MAX) break;
			if (r == null || !Std.isOfType(r.id,String) || !Std.isOfType(r.alias,String)
				|| !Std.isOfType(r.signal,String) || !Std.isOfType(r.subject,String)) continue;
			var subject:String = r.subject;
			if (!~/^[a-zA-Z0-9_-]{1,64}$/.match(r.id) || !valid(r.alias) || !supported(r.signal)
				|| !validSubject(r.signal,subject)
				|| find(out,r.id) != null || named(out,r.alias) != null) continue;
			var t:Dynamic = r.activation;
			var test:AuraConditionDef = null;
			if (t != null) {
				var desc = AuraSignalCatalog.find(r.signal);
				if (!Std.isOfType(t.op,String) || !AuraConditionValidator.isValidOperator(t.op,desc)
					|| !Std.isOfType(t.threshold,Float) || !Math.isFinite(t.threshold)
					|| !Std.isOfType(t.expected,Bool) || !Std.isOfType(t.invert,Bool)) continue;
				test = new AuraConditionDef();
				test.signal = r.signal;
				test.subject = subject;
				test.op = t.op;
				test.numberValue = t.threshold;
				test.boolValue = t.expected;
				test.negate = t.invert;
				if (AuraConditionValidator.validateCondition(test).length != 0 || test.numberValue != t.threshold) continue;
			}
			out.push(new AuraVariableDef(r.id,r.alias,r.signal,subject,test));
		}
		return out;
	}

	public static function canMeter(signal:String):Bool {
		var d = AuraSignalCatalog.find(signal);
		return d != null && (d.kind == Percent || switch (signal) {
			case "status.durationLeft","target.status.durationLeft","skill.cooldownLeft","consumable.durationLeft",
				"chaincast.remaining","dash.rechargeLeft","resource.combo.count": true;
			default: false;
		});
	}

	public final meterSignal:Bool;
	public inline function meter():Bool return meterSignal;

	public function active():Null<Bool> {
		if (!value.known || (value.kind == Duration && value.numberValue >= 1e9)) return null;
		if (activation != null) {
			var matched = AuraRuleEvaluator.compareValue(activation,value);
			return matched == null ? null : activation.negate ? !matched : matched;
		}
		return switch (value.kind) {
			case Boolean: value.boolValue;
			case Count: value.intValue > 0;
			case Duration: value.numberValue == -1 || value.numberValue > 0;
			default: value.numberValue > 0;
		}
	}

	public function progress():Float {
		var p = value.progress;
		return !value.known || !Math.isFinite(p) ? 0 : Math.max(0,Math.min(1,p));
	}

	public function gauge(mode:String, timerMode:Int):Float {
		if (!meter() || !value.known || !Math.isFinite(value.progress)) return 0;
		if (value.timeLeft == -1) return 1;
		if (value.kind != Duration && property != "durationProgress" && property != "cooldownProgress") return progress();
		return AuraGaugePolicy.fraction(mode,timerMode,progress(),progress());
	}

	public static function display(v:AuraResolvedValue, whole:Bool):String {
		if (!v.known) return "";
		return switch (v.kind) {
			case Count: Std.string(v.intValue);
			case Duration: v.numberValue >= 1e9 ? "" : AuraTimeText.token(v.numberValue, v.numberValue == -1, whole);
			case Number: Std.string(Math.round(v.numberValue * 100) / 100);
			case Identity: v.stringValue;
			case Percent: Math.round(v.numberValue * 100) + "%";
			case Boolean: v.boolValue ? "1" : "0";
			default: "";
		}
	}

	public function reset():Void {
		value.reset();
		stackValue.reset();
		timeValue.reset();
	}
}
