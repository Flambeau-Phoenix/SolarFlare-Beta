package solarflare.combatlog;

import solarflare.FieldWalk;

/**
 * Unique long-form hero callout. Never class tokens (Warrior/Mage/…).
 * Draw loops must not call this — snapshot strings only.
 */
class UniqueHeroName {
	public static function keep():Void {}

	/** Use a typed hero, or a reciprocal player.hero link; never infer a player from proximity. */
	public static function playerOf(unit:Dynamic):st.Player {
		if (unit == null) return null;
		try {
			if (isHero(unit)) {
				var hero:ent.Hero = cast unit;
				var player = hero.player;
				return player != null ? player : hero.getPlayer();
			}
			var raw = FieldWalk.extractObject(unit, "player");
			if (raw != null && FieldWalk.extractObject(raw, "hero") == unit) return cast raw;
		} catch (_:Dynamic) {}
		return null;
	}

	public static function of(unit:Dynamic):String {
		var linkedPlayer = playerOf(unit);
		if (unit == null || (!isHero(unit) && linkedPlayer == null))
			return "";
		var best = "";
		if (linkedPlayer != null) try best = consider(best, linkedPlayer.name) catch (_:Dynamic) {}
		try {
			var hero:ent.Hero = cast unit;
			if (hero != null) {
				try
					best = consider(best, hero.name)
				catch (_:Dynamic) {}
				try {
					var p:st.Player = hero.getPlayer();
					if (p == null)
						p = hero.player;
					if (p != null)
						best = consider(best, p.name);
				} catch (_:Dynamic) {}
			}
		} catch (_:Dynamic) {}
		best = consider(best, FieldWalk.extractString(unit, "networkPropName"));
		best = consider(best, FieldWalk.extractString(unit, "name"));
		var player = FieldWalk.extractObject(unit, "player");
		best = consider(best, FieldWalk.extractString(player, "name"));
		return best;
	}

	public static function isClassToken(s:String):Bool {
		if (s == null)
			return false;
		var t = StringTools.trim(s).toLowerCase();
		return t == "priest" || t == "warrior" || t == "mage" || t == "rogue" || t == "cleric";
	}

	public static function rejectClass(s:String):String {
		if (s == null || s.length == 0 || isClassToken(s))
			return "";
		return s;
	}

	/**
	 * ent.Hero is a GameLib abstract: `cast` never fails, so it cannot test the type, and
	 * of() calls Hero-only getPlayer. Use the runtime type check instead.
	 */
	static function isHero(unit:Dynamic):Bool {
		return solarflare.HealthCache.isHeroObject(unit);
	}

	static function consider(best:String, cand:String):String {
		var s = clean(cand);
		if (s.length == 0 || isClassToken(s))
			return best;
		if (s.length > best.length)
			return s;
		return best;
	}

	static function clean(s:String):String {
		if (s == null)
			return "";
		s = StringTools.trim(s);
		if (s.length == 0)
			return "";
		var low = s.toLowerCase();
		if (low.indexOf("bytes") >= 0 || s.indexOf("{") >= 0)
			return "";
		return s;
	}
}
