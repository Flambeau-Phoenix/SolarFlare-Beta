package solarflare.ui;

import haxe.iterators.StringIteratorUnicode;
import imgui.ImGui;
import imgui.ImGui.ImFont;

/** Reads the active shared font. The sfimgui backend owns the merged atlas. */
class LanguageFonts {
	static var font:ImFont;
	static var supported:Map<String, Bool> = [];

	public static function name(code:String):String {
		return hasLocale(code) ? Localization.languageName(code) : switch (code) {
			case "ja": "Japanese";
			case "ko": "Korean";
			case "ru": "Russian";
			case "zh": "Simplified Chinese";
			default: Localization.languageName(code);
		};
	}

	public static function hasLocale(code:String):Bool {
		var active = ImGui.getFont();
		if (active == null) return true;
		if (font != active) {
			font = active;
			supported.clear();
		}
		var cached = supported.get(code);
		if (cached != null) return cached;
		var sample = switch (code) {
			case "es": "Español áéíóú¿";
			case "fr": "Français Éèçœ";
			case "de": "Deutsch äöüß";
			case "ja": "日本語 あア";
			case "ko": "한국어";
			case "pl": "Polski ąęłż";
			case "pt-br": "Português ãç";
			case "ru": "Русский";
			case "zh": "简体中文";
			default: "English";
		};
		try {
			for (codepoint in new StringIteratorUnicode(sample))
				if (!ImGui.ImFont_IsGlyphInFont(active, codepoint)) {
					supported.set(code, false);
					return false;
				}
		} catch (_:Dynamic) {
			// Older optional bindings can continue to use the default font.
			return true;
		}
		supported.set(code, true);
		return true;
	}
}
