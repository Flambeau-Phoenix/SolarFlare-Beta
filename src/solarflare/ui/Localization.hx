package solarflare.ui;

/** SolarFlare's interface language, shared by all profiles and characters. */
class Localization {
	public static inline var DEFAULT:String = "en";
	public static var language(default, null):String = DEFAULT;
	public static final languages:Array<String> = [DEFAULT, "es", "fr", "de", "ja", "ko", "pl", "pt-br", "ru", "zh"];

	static final translations:Map<String, Map<String, String>> = loadCatalogs();

	public static function languageName(code:String):String {
		return switch (code) {
			case "es": "Español";
			case "fr": "Français";
			case "de": "Deutsch";
			case "ja": "日本語";
			case "ko": "한국어";
			case "pl": "Polski";
			case "pt-br": "Português (Brasil)";
			case "ru": "Русский";
			case "zh": "简体中文";
			default: "English";
		};
	}

	/** Returns whether the effective language changed. Invalid settings revert to English. */
	public static function setLanguage(value:Dynamic):Bool {
		var next = Std.isOfType(value, String) && languages.indexOf(value) >= 0 ? cast(value, String) : DEFAULT;
		if (language == next)
			return false;
		language = next;
		return true;
	}

	public static function text(source:String):String {
		if (language == DEFAULT)
			return source;
		var dictionary = translations.get(language);
		var entry = dictionary == null ? null : dictionary.get(source);
		return entry == null ? source : entry;
	}

	static function loadCatalogs():Map<String, Map<String, String>> {
		var catalogs:Map<String, Map<String, String>> = [];
		for (code in languages) {
			var resource = haxe.Resource.getString("locale-" + code);
			if (resource == null)
				continue;
			try {
				var dictionary:Map<String, String> = [];
				var data:Dynamic = haxe.Json.parse(resource);
				for (key in Reflect.fields(data)) {
					var value:Dynamic = Reflect.field(data, key);
					if (Std.isOfType(value, String) && value != "")
						dictionary.set(key, value);
				}
				catalogs.set(code, dictionary);
			} catch (_:Dynamic) {} // A packaged locale can fall back to English without blocking startup.
		}
		return catalogs;
	}

	/** For ImGui captions. Keep the widget ID independent of the visible language. */
	public static function label(source:String):String {
		var suffix = source.indexOf("##");
		var caption = suffix < 0 ? source : source.substring(0, suffix);
		if (suffix >= 0 && source.substr(suffix, 3) == "###")
			return text(caption) + source.substr(suffix);
		return text(caption) + "###" + source;
	}

	/** Named placeholders allow translations to reorder counts and status text. */
	public static function format(source:String, values:Map<String, String>):String {
		var placeholder = ~/\{([a-zA-Z][a-zA-Z0-9_]*)\}/g;
		return placeholder.map(text(source), function(match) {
			var value = values.get(match.matched(1));
			return value == null ? match.matched(0) : value;
		});
	}
}
