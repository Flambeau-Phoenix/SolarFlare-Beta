import solarflare.ui.Localization;
import solarflare.ui.Loc;
import solarflare.cdb.UserCdbNames;

class LocalizationTest {
	static function main():Void {
		equal("en", Localization.language);
		equal("Language", Localization.text("Language"));

		var window = "Aura Builder###SolarFlare.AuraBuilder";
		var checkbox = "Lock##resource_lock";
		equal(window, Localization.label(window));
		equal("Lock###Lock##resource_lock", Localization.label(checkbox));

		equal(true, Localization.setLanguage("es"));
		equal(false, Localization.setLanguage("es"));
		equal("Idioma", Localization.text("Language"));
		equal("Editor de auras###SolarFlare.AuraBuilder", Localization.label(window));
		equal("Bloquear###Lock##resource_lock", Localization.label(checkbox));
		equal("Ventana", Localization.text("Window"));
		equal("Unknown caption", Localization.text("Unknown caption"));

		equal(true, Localization.setLanguage("fr"));
		equal("Langue", Localization.text("Language"));
		equal("Éditeur d'auras###SolarFlare.AuraBuilder", Localization.label(window));
		equal("Verrouiller###Lock##resource_lock", Localization.label(checkbox));
		equal("3 tables de butin / 12 objets", Localization.format("{tables} loot tables / {items} items", [
			"tables" => "3", "items" => "12"
		]));
		equal("{items} / 12 / {missing}", Localization.format("{tables} / {items} / {missing}", [
			"tables" => "{items}", "items" => "12"
		]));

		for (code in Localization.languages) {
			Localization.setLanguage(code);
			equal(code, Localization.language);
			equal(Loc.raw("Language") + "###language", Loc.id("Language", "language"));
			equal("Untranslated string", Loc.raw("Untranslated string"));
			if (code == "en") continue;
			var translations = haxe.Json.parse(haxe.Resource.getString("locale-" + code));
			equal(false, Reflect.fields(translations).length == 0);
			for (source in Reflect.fields(translations)) {
				var translation:String = Reflect.field(translations, source);
				equal(false, translation.length == 0);
				equal(placeholders(source), placeholders(translation));
			}
		}
		var invalidValues:Array<Dynamic> = [null, 123, "xx", ["es"], {language: "fr"}];
		for (value in invalidValues) {
			Localization.setLanguage("fr");
			Localization.setLanguage(value);
			equal("en", Localization.language);
		}
		var memberRequested = "";
		equal(true, UserCdbNames.service("tests/runtime/no-language-fixture", "es", function(member) {
			memberRequested = member;
			return '<cdb project="Farever" lang="es"><sheet name="skill"><Parry><texts.name>Parada</texts.name></Parry></sheet></cdb>';
		}));
		equal("lang/export_es.xml", memberRequested);
		equal("Game names loaded from Farever", UserCdbNames.status);
		equal("Parada", UserCdbNames.name("skill", "Parry", "Parry"));
		equal(false, UserCdbNames.service("tests/runtime/no-language-fixture", "es", _ -> throw "Unexpected asset reload"));
		equal(true, UserCdbNames.service("tests/runtime/no-language-fixture", "en"));
		equal("Parry", UserCdbNames.name("skill", "Parry", "Parry"));
		Sys.println("Localization PASS");
	}

	static function placeholders(text:String):String {
		var token = ~/\{[a-zA-Z][a-zA-Z0-9_]*\}/g;
		var tokens = [];
		token.map(text, function(match) {
			tokens.push(match.matched(0));
			return "";
		});
		tokens.sort(Reflect.compare);
		return tokens.join(",");
	}

	static function equal(expected:Dynamic, actual:Dynamic):Void {
		if (expected != actual)
			throw 'Expected $expected, got $actual';
	}
}
