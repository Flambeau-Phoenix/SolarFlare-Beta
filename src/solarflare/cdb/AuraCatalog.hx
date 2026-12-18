package solarflare.cdb;

private typedef CatalogEntry = {id:String, name:String, kind:String, searchKey:String};

/** Immutable build-time CastleDB catalog, initialized by ModEntry before drawing. */
class AuraCatalog {
	public static var entries(default, null):Array<CatalogEntry> = [];
	public static var icons(default, null):Array<CatalogEntry> = [];
	static var baseEntries:Array<CatalogEntry>;
	static var itemIcons:Array<CatalogEntry> = [];
	static var names = new Map<String, String>();
	static var ready = false;
	public static function keep():Void {
		if (ready) return;
		ready = true;
		ItemIconCatalog.keep();
		var raw:Dynamic = haxe.Json.parse(haxe.Resource.getString("aura-catalog"));
		var rows:Array<Dynamic> = raw.entries;
		for (row in rows) {
			var id:String = row.id;
			var name:String = row.name;
			var kind:String = row.kind;
			if (kind == "icon" && ItemIconCatalog.find(id) != null) continue;
			if (!validName(name)) name = id;
			var key = normalizeKey(id) + "\n" + normalizeKey(name);
			entries.push({id:id, name:name, kind:kind, searchKey:key});
		}
		baseEntries = entries;
		for (item in ItemIconCatalog.entries) {
			var key = "item_" + item.id;
			itemIcons.push({id:key, name:item.name, kind:"item", searchKey:normalizeKey(key) + "\n" + normalizeKey(item.name)});
		}
		refreshDisplayNames();
	}

	/** Rebuild display and search data in the asset service. IDs and entry ordering are preserved. */
	public static function refreshDisplayNames():Void {
		entries = baseEntries.map(displayEntry);
		// Inventory art belongs in icon pickers only, never the condition subject list.
		icons = entries.concat(itemIcons.map(displayEntry));
		names = [];
		for (entry in entries) {
			// Generic ID lookups prefer the concrete skill. Categories have StatusTypeCatalog.
			if (entry.kind == "skill" || !names.exists(entry.id))
				names.set(entry.id, entry.name);
		}
	}

	static function displayEntry(entry:CatalogEntry):CatalogEntry {
		var id = entry.kind == "item" ? entry.id.substr("item_".length) : entry.id;
		var name = UserCdbNames.name(entry.kind, id, entry.name);
		if (name == entry.name)
			return entry;
		return {id:entry.id, name:name, kind:entry.kind, searchKey:entry.searchKey + "\n" + normalizeKey(name)};
	}
	public static function label(id:String):String {
		var art = ItemIconCatalog.find(id);
		if (art != null) return UserCdbNames.name("item", art.id, art.name);
		var weapon = WeaponCatalog.find(id);
		if (weapon != null) return UserCdbNames.name("item", weapon.id, weapon.name);
		var item = ConsumableCatalog.find(id);
		if (item != null) return UserCdbNames.name("item", item.id, item.name);
		var cByStatus = ConsumableCatalog.findByStatus(id);
		if (cByStatus != null) return UserCdbNames.name("skill", id, UserCdbNames.name("item", cByStatus.id, cByStatus.name));
		var name = names.get(id);
		return name == null ? "" : name;
	}
	/** Status instances use skill IDs; statustype is broad category. */
	public static function matchesSubject(entryKind:String, subjectKind:String):Bool {
		if (subjectKind == "statusType") return entryKind == "statustype";
		if (subjectKind == "weapon") return entryKind == "weapon";
		if (subjectKind == "consumable") return entryKind == "consumable";
		if (subjectKind == "unit") return entryKind == "unit";
		if (subjectKind.indexOf("skill") >= 0) return entryKind == "skill";
		// status.* signals: applied IDs are skills (often *_Status).
		return entryKind == "skill" || entryKind == "statustype";
	}

	/** Status picker: status/proc skills, then other skills, then categories. */
	public static function statusPickRank(id:String, kind:String):Int {
		if (kind == "statustype") return 3;
		if (kind != "skill") return 4;
		if (id == null) return 2;
		if (CdbAuraTable.isStatus(id)) return 0;
		var low = id.toLowerCase();
		if (StringTools.endsWith(low, "_status") || StringTools.endsWith(low, "_proc")
			|| StringTools.endsWith(low, "status") || StringTools.endsWith(low, "proc")
			|| low.indexOf("_status_") >= 0 || low.indexOf("status_") >= 0
			|| low.indexOf("_proc_") >= 0 || low.indexOf("proc_") >= 0)
			return 0;
		return 2;
	}

	public static function matchesSearch(id:String, name:String, query:String):Bool {
		var needle = normalizeKey(query);
		if (needle.length == 0)
			return true;
		return normalizeKey(id).indexOf(needle) >= 0 || normalizeKey(name).indexOf(needle) >= 0;
	}

	/** Fast path when caller already has a catalog entry. */
	public static function entryMatchesSearch(e:{id:String, name:String, kind:String, searchKey:String}, query:String):Bool {
		if (e == null)
			return false;
		var needle = normalizeKey(query);
		return needle.length == 0 || e.searchKey.indexOf(needle) >= 0;
	}

	public static function normalizeKey(value:String):String {
		if (value == null) return "";
		return StringTools.replace(StringTools.replace(StringTools.replace(value.toLowerCase(), "_", ""), "-", ""), " ", "");
	}
	public static function validName(name:String):Bool {
		if (name == null || name.indexOf("::") >= 0) return false;
		return switch (StringTools.trim(name).toLowerCase()) {
			case "", "n/a", "na", "none", "null": false;
			default: true;
		};
	}
}
