package solarflare.aura.signal;

import solarflare.aura.AuraCanvasElement;
import solarflare.aura.AuraStateDef;

/** Flatten only during configuration-demand rebuilds; never in rendering. */
class AuraRuleDemand {
 public var prayers(default,null)=false;
 public var comboPoints(default,null)=false;
 public var chaincast(default,null)=false;
 public var conduit(default,null)=false;
 public var attackCombo(default,null)=false;
 public var dash(default,null)=false;
 public var equipped(default,null)=false;

 public function new() {}

 /** Includes script, state, variable and canvas dependencies after expansion. */
 public function rebuild(conditions:Array<AuraConditionDef>):Void {
  prayers=comboPoints=chaincast=conduit=attackCombo=dash=equipped=false;
  for (c in conditions) {
   if (c == null || c.signal == null) continue;
   var signal = c.signal;
   if (StringTools.startsWith(signal,"prayer.")) prayers=true;
   else if (StringTools.startsWith(signal,"resource.combo.")) comboPoints=true;
   else if (StringTools.startsWith(signal,"chaincast.")) chaincast=true;
   else if (StringTools.startsWith(signal,"conduit.")) conduit=true;
   else if (StringTools.startsWith(signal,"attackCombo.")) attackCombo=true;
   else if (StringTools.startsWith(signal,"dash.") || StringTools.startsWith(signal,"event.dash.")) dash=true;
   else if (signal=="skill.equipped") equipped=true;
  }
 }

	public static function append(rule:AuraRuleDef, elements:Array<AuraCanvasElement>, out:Array<AuraConditionDef>, states:Array<AuraStateDef> = null):Void {
		appendRule(rule, out);
		if (states != null) for (s in states) if (s != null) appendRule(s.rule, out);
		if (elements != null) for (el in elements) if (el != null) { appendRule(el.visibilityRule, out); appendRule(el.imageRule, out); }
	}
	static function appendRule(rule:AuraRuleDef, out:Array<AuraConditionDef>):Void {
		if (rule == null || rule.conditions == null) return;
		var n = Std.int(Math.min(rule.conditions.length, AuraRuleDef.MAX_CONDITIONS));
		for (i in 0...n) if (rule.conditions[i] != null) out.push(rule.conditions[i]);
	}
}
