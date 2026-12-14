package solarflare.aura;

/** Runtime links only. The owner's existing rule remains the sole demand and evaluation source. */
class AuraCanvasGroupEffects {
	public final name:String;
	public final members:Array<AuraCanvasElement> = [];
	public var shared(default,null) = false;
	public var conflicting(default,null) = false;
	public var visibility(default,null):AuraCanvasElement;
	public var image(default,null):AuraCanvasElement;

	public function new(name:String) this.name = name;

	public function resolve():Void {
		visibility = null;
		image = null;
		conflicting = false;
		shared = members.length > 1;
		var images = 0;
		for (el in members) {
			if (el.localEffects) shared = false;
			if (el.visibilityRule != null) {
				if (visibility != null) conflicting = true;
				visibility = el;
			}
			if (el.kind == "icon" && el.hasImageBinding()) {
				image = el;
				images++;
			}
		}
		// Multiple independently conditioned indicators must not gate one another.
		if (conflicting) shared = false;
		if (!shared) visibility = null;
		if (!shared || images != 1) image = null;
	}

	public function setShared(on:Bool):Void {
		for (el in members) el.localEffects = !on;
		resolve();
	}

	/** Deleting the original drawing must not delete a surviving group's condition. */
	public function beforeRemove(el:AuraCanvasElement):Void {
		if (visibility == el) for (other in members) if (other != el) {
			other.visibilityRule = el.visibilityRule;
			other.clearVisibility();
			break;
		}
		members.remove(el);
		el.effects = null;
		resolve();
	}
}

/** Rebuild only on structural edits. No allocations or repeated comparisons of rules during rendering. */
class AuraCanvasEffectIndex {
	var layers:Array<AuraCanvasElement> = [];
	var groups:Array<AuraCanvasGroupEffects> = [];

	public function new() {}

	public function refresh(els:Array<AuraCanvasElement>):Void {
		if (els == null) return;
		var rebuild = layers.length != els.length;
		if (!rebuild) for (i in 0...els.length) {
			var el = els[i];
			if (layers[i] != el || (el != null && (el.effects == null ? "" : el.effects.name) != el.group)) {
				rebuild = true;
				break;
			}
		}
		if (rebuild) {
			layers = els.copy();
			groups.resize(0);
			var byName = new Map<String,AuraCanvasGroupEffects>();
			for (el in els) if (el != null) {
				el.effects = null;
				if (el.group == "") continue;
				var group = byName.get(el.group);
				if (group == null) {
					group = new AuraCanvasGroupEffects(el.group);
					byName.set(el.group,group);
					groups.push(group);
				}
				group.members.push(el);
				el.effects = group;
			}
		}
		for (group in groups) group.resolve();
	}
}
