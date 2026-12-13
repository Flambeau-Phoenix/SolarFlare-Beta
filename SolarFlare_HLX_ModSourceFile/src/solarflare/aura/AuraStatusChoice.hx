package solarflare.aura;

import solarflare.aura.signal.AuraConditionDef;
import solarflare.cdb.ConsumableCatalog;

/** An item effect must keep its source item even when many items grant one status. */
class AuraStatusChoice {
	public static function itemSignal(signal:String):String {
		return switch (signal) {
			case "status.present": "consumable.active";
			case "status.durationLeft": "consumable.durationLeft";
			case "status.durationProgress": "consumable.durationProgress";
			default: "";
		};
	}

	public static function liveItem(signal:String, sourceId:String):solarflare.cdb.ConsumableCatalog.ConsumableEntry {
		if (itemSignal(signal) == "" || sourceId == null || sourceId == "") return null;
		var item = ConsumableCatalog.find(sourceId);
		return item != null && item.statuses.length > 0 ? item : null;
	}

	public static function canChooseCategory(signal:String):Bool {
		return signal == "status.present" || signal == "target.status.present";
	}

	public static function select(c:AuraConditionDef, kind:String, id:String, name:String):Bool {
		if (kind == "consumable") {
			var next = itemSignal(c.signal);
			var item = ConsumableCatalog.find(id);
			if (next == "" || item == null || item.statuses.length == 0) return false;
			if (next == "consumable.active") {
				c.boolValue = c.op != "absent";
				c.op = "is";
			}
			c.signal = next;
			c.subject = item.id;
			c.subjectLabel = item.name;
		} else if (kind == "statustype" && canChooseCategory(c.signal)) {
			c.signal = c.signal == "status.present" ? "statusType.present" : "target.statusType.present";
			c.subject = id;
			c.subjectLabel = name;
		} else return false;
		return true;
	}
}
