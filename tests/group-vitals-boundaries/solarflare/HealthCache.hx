package solarflare;
class HealthCache {
	public static var localHero:Dynamic;
	public static var statusOwnerGen = 0;
	public static function isHeroObject(v:Dynamic):Bool return Std.isOfType(v, ent.Hero);
}
