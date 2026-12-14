package solarflare;

/** Unknown during transitions or when the game field is unavailable. */
class HeroCombat {
	public static function read():Null<Bool> {
		var combatState:Null<Bool> = null;
		var combatHero = HealthCache.localHero;
		if (combatHero != null && HealthCache.isHeroObject(combatHero))
			try {
				// Same native isInCombat field as the GameLib getter, preserving a missing
				// field as unknown rather than coercing a null Dynamic into false.
				var raw = solarflare.FieldWalk.resolveNamed(combatHero, "isInCombat");
				if (Std.isOfType(raw, Bool)) combatState = cast raw;
			} catch (_:Dynamic) {}
		return combatState;
	}
}
