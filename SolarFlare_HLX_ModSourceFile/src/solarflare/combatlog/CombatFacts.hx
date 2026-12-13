package solarflare.combatlog;

class CombatFacts {
	public static inline function sameUid(a:String,b:String):Bool
		return a != null && a != "" && a != "0" && a == b;

	public static inline function acceptDamage(enabled:Bool,hero:String,source:String,amount:Float):Bool
		return enabled && sameUid(hero,source) && Math.isFinite(amount) && amount > 0;
}
