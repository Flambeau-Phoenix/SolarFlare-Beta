package solarflare.ui;

/** Text and stable widget captions for the active SolarFlare language. */
class Loc {
	public static inline function raw(key:String):String return Localization.text(key);

	public static function id(key:String, stableId:String = null):String {
		return stableId == null ? Localization.label(key) : raw(key) + "###" + stableId;
	}
}
