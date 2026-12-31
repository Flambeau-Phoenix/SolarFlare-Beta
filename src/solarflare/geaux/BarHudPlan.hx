package solarflare.geaux;

/**
 * Compile the existing search order once per concrete HL class. Cache only
 * type metadata. Children, buttons, skill overrides and owners stay live.
 */
class BarHudPlan {
	static final links = ["button", "skillBar", "skillBarPad", "primaryWeaponBar", "weapons",
		"secondaryWeaponBar", "offhandWeaponBar", "arsenalWeaponBar", "extraWeaponBar",
		"weaponBar", "classSkills", "skills"];
	static final lists = ["skillSlots", "slots", "buttons", "skillButtons", "weaponBars", "children"];
	static final slotFields = ["button", "index", "weapon", "input", "inputKey", "skill", "cdTimer", "inf", "getOverrideSkill"];
	public static final fallback = new BarHudPlan();
	static var plans:Array<BarHudPlan> = [];
	static var last:BarHudPlan;

	public var follow(default,null):Array<String>;
	public var collections(default,null):Array<String>;
	public var candidate(default,null):Bool;
	public var inspectChildren(default,null):Bool;
	public var generic(default,null):Bool;
	var type:hl.Type;

	function new(?t:hl.Type, ?fields:Map<String,Bool>, slot:Bool = false) {
		type = t;
		generic = fields == null;
		if (generic) {
			follow = links;
			collections = lists;
			candidate = inspectChildren = true;
			return;
		}
		follow = [for (key in links) if (fields.exists(key)) key];
		collections = [for (key in lists) if (fields.exists(key)) key];
		inspectChildren = fields.exists("children");
		candidate = slot;
		for (key in slotFields) if (fields.exists(key)) {
			candidate = true;
			break;
		}
	}

	public static function of(node:Dynamic):BarHudPlan {
		if (node == null) return fallback;
		try {
			var t = hl.Type.getDynamic(node);
			// Anonymous objects and virtuals can have different fields on every instance.
			if (t == null || t.kind != hl.Type.TypeKind.HObj) return fallback;
			if (last != null && last.type == t) return last;
			for (plan in plans) if (plan.type == t) {
				last = plan;
				return plan;
			}
			if (plans.length >= 256) return fallback;
			var names = t.getInstanceFields();
			if (names == null || names.length == 0) return fallback;
			var fields = new Map<String,Bool>();
			for (raw in names) {
				if (raw == null) return fallback;
				var name = @:privateAccess String.fromUCS2(raw);
				fields.set(name, true);
				// Match FieldWalk's backing fields and zero-argument property routes.
				if (StringTools.startsWith(name, "_")) fields.set(name.substr(1), true);
				else if (StringTools.startsWith(name, "get_")) fields.set(name.substr(4), true);
				else if (StringTools.startsWith(name, "is_")) fields.set(name.substr(3), true);
			}
			var slot = false;
			var current = t;
			while (current != null && current.kind == hl.Type.TypeKind.HObj) {
				switch current.getTypeName() {
					case "ui.hud.SkillSlotButton", "ui.hud.WeaponSkillSlotButton", "ui.hud.SkillButton": slot = true;
					default:
				}
				current = current.getSuper();
			}
			last = new BarHudPlan(t, fields, slot);
			plans.push(last);
			return last;
		} catch (_:Dynamic) {
			return fallback;
		}
	}
}
