package solarflare.geaux;

/** One preferred cell per skill. Different loadouts can share a cell. */
class WeaponCellMemory {
	var pins:Array<{id:String, cell:Int}> = [];

	/** Whether the last reconcile altered a visible cell. A remembered position alone does not. */

	public var cellsChanged(default,null) = false;


	public function new() {}

	public function load(data:Dynamic, limit:Int):Void {
		pins = [];
		if (!Std.isOfType(data, Array)) return;
		for (row in (cast data:Array<Dynamic>)) {
			if (row == null || !Std.isOfType(row.id, String) || !Std.isOfType(row.cell, Int)) continue;
			var id:String = row.id;
			var cell:Int = row.cell;
			if (cell >= 0 && cell < limit && id.length > 0 && id.length <= 160 && ~/^[a-zA-Z0-9_-]+$/.match(id))
				remember(id, cell);
		}
	}

	public function dump() return [for (pin in pins) {id:pin.id, cell:pin.cell}];

	public function forgetCell(cell:Int):Void {
		pins = pins.filter(pin -> pin.cell != cell);
	}

	public function swap(a:Int, b:Int):Void {
		for (pin in pins) {
			if (pin.cell == a) pin.cell = b;
			else if (pin.cell == b) pin.cell = a;
		}
	}

	public function remember(id:String, cell:Int):Bool {
		for (pin in pins) if (pin.id == id) {
			if (pin.cell == cell) return false;
			pin.cell = cell;
			return true;
		}
		pins.push({id:id, cell:cell});
		return true;
	}

	/** Empty observations during loading are not evidence that a weapon was removed. */
	public function reconcile(active:Array<String>, slots:Array<String>, glyphs:Array<String>, count:Int):Bool {
		cellsChanged = false;
		if (active.length == 0) return false;
		var changed = false;
		for (id in active) {
			var cell = slots.indexOf(id);
			if (cell >= 0 && cell < count && remember(id, cell)) changed = true;
		}
		for (pin in pins) {
			var cell = pin.cell;
			if (cell >= count || slots[cell] != pin.id || active.contains(pin.id)) continue;
			slots[cell] = "";
			glyphs[cell] = "";
			changed = cellsChanged = true;
		}
		// A manual pin or a still-active skill wins a collision. Never fill unrelated cells.
		for (pin in pins) {
			var cell = pin.cell;
			if (cell >= count || slots[cell] != "" || !active.contains(pin.id) || slots.contains(pin.id)) continue;
			slots[cell] = pin.id;
			glyphs[cell] = "";
			changed = cellsChanged = true;
		}
		return changed;
	}
}
