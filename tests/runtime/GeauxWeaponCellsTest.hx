import solarflare.geaux.WeaponCellMemory;

class GeauxWeaponCellsTest {
	static function check(ok:Bool, msg:String) {
		if (!ok) throw msg;
	}

	static function main() {
		var pins = new WeaponCellMemory();
		var slots = ["Heal", "Slash", "Smite", ""];
		var glyphs = ["heart", "sword", "", ""];
		function sync(active:Array<String>) return pins.reconcile(active, slots, glyphs, slots.length);

		check(sync(["Slash"]), "learn existing active assignment");
		check(!sync(["Slash"]) && !sync([]), "unchanged and loading samples preserve the layout");
		check(sync(["Volley"]) && slots[1] == "" && glyphs[1] == "", "hide unequipped skill");
		check(slots[0] == "Heal" && glyphs[0] == "heart" && slots[2] == "Smite", "protect class and signature");
		slots[1] = "Volley";
		check(sync(["Volley"]), "alternate weapon shares a cell");
		var saved = haxe.Json.parse(haxe.Json.stringify(pins.dump()));
		check(sync(["Slash"]) && slots[1] == "Slash", "restore first weapon");
		check(!sync(["Slash","Volley"]) && slots[1] == "Slash", "occupied cell wins");
		pins.load(saved, 36);
		check(sync(["Volley"]) && slots[1] == "Volley", "round trip second weapon");
		slots[1] = "Fixed";
		check(!sync(["Slash"]) && slots[1] == "Fixed", "manual assignment wins");
		slots[1] = "";
		pins.swap(1,3);
		check(!pins.reconcile(["Slash"], slots, glyphs, 3), "hidden destination left alone");
		check(sync(["Slash"]) && slots[3] == "Slash", "swap preserves alternate destinations");
		pins.forgetCell(3);
		slots[3] = "";
		check(!sync(["Volley"]) && slots[3] == "", "explicit clear forgets alternatives");
		pins.load(saved, 36);
		pins.load(null, 36);
		check(!sync(["Slash"]) && pins.dump().length == 0, "legacy profile does not inherit pins");
		pins.load([{id:"outside",cell:99}, {id:"",cell:2}], 36);
		check(pins.dump().length == 0, "reject malformed saves");
		Sys.println("Geaux weapon cells PASS");
	}
}
