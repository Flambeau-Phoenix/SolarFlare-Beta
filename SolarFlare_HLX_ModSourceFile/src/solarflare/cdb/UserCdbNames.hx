package solarflare.cdb;

import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;

private typedef NameSheets = Map<String, Map<String, String>>;

/** Optional per-install display names. Catalog identity and gameplay data stay with their existing owners. */
class UserCdbNames {
	static final sheets = ["skill", "statusType", "item", "unit", "icon"];
	static inline final MAX_CDB_BYTES = 64 * 1024 * 1024;
	static inline final MAX_XML_BYTES = 8 * 1024 * 1024;
	static var base:NameSheets = [];
	static var translated:NameSheets = [];
	static var reload = true;
	static var loadedLanguage:String = null;
	static var baseStatus = "Using bundled game names";

	public static var status(default, null) = "Using bundled game names";
	public static var revision(default, null) = 0;

	public static function requestReload():Void {
		reload = true;
	}

	/** Called during asset service, including at the title screen. */
	public static function service(directory:String, language:String, ?readGame:String->Null<String>):Bool {
		if (!reload && loadedLanguage == language)
			return false;
		if (reload) {
			reload = false;
			base = [];
			baseStatus = "Using bundled game names";
			try {
				var content = readOptional(Path.join([directory, "data.cdb"]), MAX_CDB_BYTES);
				if (content != null) {
					base = readCdb(content);
					baseStatus = "Custom data.cdb loaded";
				}
			} catch (_:Dynamic) {
				baseStatus = "Could not read data.cdb. Using bundled game names.";
			}
		}
		loadedLanguage = language;
		translated = [];
		status = baseStatus;
		if (language != "en" && ~/^[a-z]+(-[a-z]+)?$/.match(language)) {
			var member = "lang/export_" + language + ".xml";
			try {
				var content = readOptional(Path.join([directory, member]), MAX_XML_BYTES);
				if (content != null) {
					translated = readLanguage(content, language);
					status = "Game language file loaded";
				}
			} catch (_:Dynamic) {
				status = "Could not read the game language file.";
			}
			if (!translated.keys().hasNext() && readGame != null) {
				try {
					var content = readGame(member);
					if (content != null && content.length <= MAX_XML_BYTES) {
						translated = readLanguage(content, language);
						status = "Game names loaded from Farever";
					}
				} catch (_:Dynamic) {} // Retain the local CDB or bundled names if the mounted resource is unavailable.
			}
		}
		revision++;
		return true;
	}

	public static function name(kind:String, id:String, fallback:String):String {
		var sheet = switch (kind) {
			case "statustype": "statusType";
			case "consumable", "weapon": "item";
			default: kind;
		};
		var value = find(translated, sheet, id);
		if (value == null)
			value = find(base, sheet, id);
		return value == null ? fallback : value;
	}

	static function find(source:NameSheets, sheet:String, id:String):Null<String> {
		var names = source.get(sheet);
		return names == null || id == null ? null : names.get(id);
	}

	static function readOptional(path:String, limit:Int):Null<String> {
		if (!FileSystem.exists(path))
			return null;
		if (FileSystem.isDirectory(path) || FileSystem.stat(path).size > limit)
			throw "Invalid catalog file";
		return File.getContent(path);
	}

	static function readCdb(content:String):NameSheets {
		var result:NameSheets = [];
		var document:Dynamic = haxe.Json.parse(content);
		var rows:Dynamic = Reflect.field(document, "sheets");
		if (!Std.isOfType(rows, Array))
			throw "Missing CastleDB sheets";
		for (sheet in (cast rows : Array<Dynamic>)) {
			var sheetName = stringField(sheet, "name");
			var lines:Dynamic = Reflect.field(sheet, "lines");
			if (sheets.indexOf(sheetName) < 0 || !Std.isOfType(lines, Array))
				continue;
			for (row in (cast lines : Array<Dynamic>)) {
				var texts:Dynamic = Reflect.field(row, "texts");
				var label:Dynamic = texts == null ? null : Reflect.field(texts, "name");
				var name = Std.isOfType(label, String) ? cast(label, String) : stringField(label, "v");
				add(result, sheetName, stringField(row, "id"), name == null ? stringField(row, "name") : name);
			}
		}
		if (!result.keys().hasNext())
			throw "Missing supported CastleDB names";
		return result;
	}

	static function readLanguage(content:String, language:String):NameSheets {
		var result:NameSheets = [];
		var root = Xml.parse(content).firstElement();
		var locale = root == null ? null : root.get("lang");
		if (root == null || root.nodeName != "cdb" || root.get("project") != "Farever" || locale == null || locale.toLowerCase() != language)
			throw "Invalid Farever language file";
		for (sheet in root.elementsNamed("sheet")) {
			var sheetName = sheet.get("name");
			if (sheets.indexOf(sheetName) < 0)
				continue;
			for (row in sheet.elements()) {
				for (field in row.elements()) {
					if (field.nodeName == "texts.name" || field.nodeName == "texts.name.v" || field.nodeName == "name") {
						var value = field.firstChild();
						if (value != null && (value.nodeType == Xml.PCData || value.nodeType == Xml.CData))
							add(result, sheetName, row.nodeName, value.nodeValue);
					}
				}
			}
		}
		if (!result.keys().hasNext())
			throw "Missing supported translation names";
		return result;
	}

	static function stringField(value:Dynamic, field:String):Null<String> {
		var text:Dynamic = value == null ? null : Reflect.field(value, field);
		return Std.isOfType(text, String) ? cast text : null;
	}

	static function add(result:NameSheets, sheet:String, id:String, name:String):Void {
		if (id == null || id.length == 0 || name == null)
			return;
		var clean = StringTools.trim(name);
		if (clean.length == 0 || clean.indexOf("::") >= 0 || (clean.charAt(0) == "[" && StringTools.endsWith(clean, "]")))
			return;
		var names = result.get(sheet);
		if (names == null) {
			names = [];
			result.set(sheet, names);
		}
		names.set(id, clean);
	}
}
