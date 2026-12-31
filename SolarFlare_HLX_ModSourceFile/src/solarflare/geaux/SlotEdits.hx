package solarflare.geaux;

/** Remembers which override each visible slot was last filled from, so an
 * edit refills only the cells it touched. Holds strings only. */
class SlotEdits {
	final filled:Array<String> = [];

	public function new() {}

	static inline function at(overrides:Array<String>, i:Int):String
		return overrides != null && i < overrides.length && overrides[i] != null ? overrides[i] : "";

	/** Call after a full layout refresh has filled every visible slot. */
	public function record(overrides:Array<String>, visible:Int):Void {
		filled.resize(0);
		for (i in 0...visible) filled.push(at(overrides, i));
	}

	/** Returns changed or newly visible cells and records them as filled. */
	public function take(overrides:Array<String>, visible:Int):Array<Int> {
		var out:Array<Int> = [];
		if (filled.length > visible) filled.resize(visible);
		for (i in 0...visible) {
			var id = at(overrides, i);
			if (i < filled.length && filled[i] == id) continue;
			out.push(i);
			filled[i] = id;
		}
		return out;
	}
}
