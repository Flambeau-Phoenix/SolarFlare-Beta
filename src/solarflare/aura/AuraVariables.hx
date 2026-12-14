package solarflare.aura;

import solarflare.aura.signal.*;

/** Definitions never participate in the activation rule. Only the demand list is shared. */
class AuraVariables {
	public static function demand(list:Array<AuraVariableDef>, out:Array<AuraConditionDef>):Void {
		for (v in list) {
			var c = new AuraConditionDef();
			c.signal = v.signal;
			c.subject = v.subject;
			out.push(c);
		}
	}

	public static function observe(list:Array<AuraVariableDef>, frame:AuraSignalFrame):Void {
		for (v in list) {
			AuraSignalReader.read(frame, v.signal, v.subject, v.value);
			if (!v.needsSource || !v.timeSource()) continue;
			// A text layer may select the entire source through any of its properties.
			if (v.statusSource() && v.property != "stacks") AuraSignalReader.read(frame,
				v.prefix == "status." ? "status.stacks" : "target.status.stacks", v.subject, v.stackValue);
			if (v.property == "durationLeft" || v.property == "cooldownLeft") continue;
			AuraSignalReader.read(frame, switch (v.prefix) {
				case "status.": "status.durationLeft";
				case "target.status.": "target.status.durationLeft";
				case "consumable.": "consumable.durationLeft";
				default: "skill.cooldownLeft";
			}, v.subject, v.timeValue);
		}
	}

	public static function bind(c:AuraConditionDef, v:AuraVariableDef, inherit:Bool = true):Void {
		var d = AuraSignalCatalog.find(v.signal);
		if (d == null) return;
		if (inherit && v.activation != null) {
			c.op = v.activation.op;
			c.numberValue = v.activation.numberValue;
			c.boolValue = v.activation.boolValue;
			c.negate = v.activation.negate;
		} else if (c.signal != v.signal) {
			c.op = AuraConditionValidator.defaultOperator(d);
			c.numberValue = d.kind == Percent ? 0.35 : 1;
			c.boolValue = true;
		}
		c.variableId = v.id;
		c.signal = v.signal;
		c.subject = v.subject;
		c.subjectLabel = "";
	}

	static function ruleReferences(r:AuraRuleDef, old:AuraVariableDef, replacement:AuraVariableDef, apply:Bool):Int {
		var count = 0;
		if (r != null) for (c in r.conditions) if (c != null && c.variableId == old.id) {
			count++;
			if (apply) {
				if (replacement != null) bind(c,replacement,c.signal != replacement.signal || old.matchesTest(c));
				else c.variableId = ""; // Keep the original typed comparison when explicitly unlinked.
			}
		}
		return count;
	}

	public static function references(elements:Array<AuraCanvasElement>, states:Array<AuraStateDef>,
			old:AuraVariableDef, replacement:AuraVariableDef = null, apply:Bool = false):Int {
		var count = 0;
		for (el in elements) {
			if (el.kind == "text" && (el.content.indexOf(old.token) >= 0 || el.content.indexOf(old.activeToken) >= 0)) {
				count++;
				if (apply) el.content = el.content.split(old.token).join(replacement == null ? "" : replacement.token)
					.split(old.activeToken).join(replacement == null ? "" : replacement.activeToken);
			}
			if (el.variableId == old.id) {
				count++;
				if (apply) {
					el.variableId = replacement == null ? "" : replacement.id;
					el.imageMatch = null;
					if (replacement == null || old.descriptor.kind != replacement.descriptor.kind) el.imageComparison = null;
				}
			}
			count += ruleReferences(el.visibilityRule,old,replacement,apply);
			count += ruleReferences(el.imageRule,old,replacement,apply);
		}
		for (st in states) count += ruleReferences(st.rule,old,replacement,apply);
		return count;
	}

	/** Import only used sources. Intermediate IDs prevent two-way alias/id collisions on paste. */
	public static function merge(dest:Array<AuraVariableDef>, incoming:Array<AuraVariableDef>, elements:Array<AuraCanvasElement>):Bool {
		var staged = dest.copy();
		var pending:Array<{old:AuraVariableDef, temp:AuraVariableDef, next:AuraVariableDef}> = [];
		for (v in incoming) {
			if (references(elements,[],v) == 0) continue;
			var next:AuraVariableDef = null;
			for (d in staged) if (d.signal == v.signal && d.subject == v.subject && d.alias == v.alias && d.matchesTest(v.activation)) { next = d; break; }
			if (next == null) {
				if (staged.length >= AuraVariableDef.MAX) return false;
				next = new AuraVariableDef(AuraVariableDef.nextId(staged), AuraVariableDef.unique(staged,v.alias), v.signal,v.subject,v.activation);
				staged.push(next);
			}
			var temp = new AuraVariableDef("#" + v.id, "#" + v.alias, v.signal,v.subject,v.activation);
			pending.push({old:v,temp:temp,next:next});
		}
		for (p in pending) references(elements,[],p.old,p.temp,true);
		for (p in pending) references(elements,[],p.temp,p.next,true);
		for (i in dest.length...staged.length) dest.push(staged[i]);
		return true;
	}
}
