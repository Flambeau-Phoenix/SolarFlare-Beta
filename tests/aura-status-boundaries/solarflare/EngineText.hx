package solarflare;

/** Isolated JSON-string boundary; native HL string materialization is not under test. */
class EngineText {
	public static function cleanId(raw:Dynamic):String return raw == null ? "" : StringTools.trim(Std.string(raw));
}
