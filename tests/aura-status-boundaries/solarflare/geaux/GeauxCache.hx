package solarflare.geaux;

/** Unrelated skill/cast reader dependency; no game polling in this snapshot suite. */
class GeauxCache {
	public static function sanitizeSkillId(id:String):String return id == null ? "" : StringTools.trim(id);
}
