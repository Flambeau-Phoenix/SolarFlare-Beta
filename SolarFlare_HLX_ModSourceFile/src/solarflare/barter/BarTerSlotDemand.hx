package solarflare.barter;

/** Persistent assignments only. Native skills and click eligibility stay live. */
class BarTerSlotDemand {
	public var skills(default,null):Array<String> = [];
	public var statuses(default,null):Array<String> = [];
	public var hasItems(default,null):Bool = false;
	var source:Array<BarTerBarConfig>;
	var count = -1;
	var visible = false;
	var enabled = false;

	public function new() {}

	public function refresh(cfg:BarTerConfig, wanted:Bool, dirty:Bool):Void {
		var observeItems = wanted || cfg.enabled.get();
		if (!dirty && source == cfg.bars && count == cfg.activeBarCount
			&& visible == wanted && enabled == observeItems) return;

		skills.resize(0);
		statuses.resize(0);
		hasItems = false;
		// Only commit the cache key after successful collection.
		source = null;
		if (observeItems) {
			for (bar in cfg.bars) {
				if (bar == null || !cfg.isActive(bar.id)) continue;
				for (i in 0...bar.slotCount) {
					var slot = bar.slots[i];
					if (slot == null) continue;
					if (slot.hasItem()) hasItems = true;
					if (!wanted) continue;
					if (slot.hasStatus() && statuses.indexOf(slot.statusId) < 0)
						statuses.push(slot.statusId);
					if (slot.hasSkill() && slot.nativeActionId.length == 0 && skills.length < 192) {
						var id = solarflare.geaux.GeauxCache.sanitizeSkillId(slot.skillId);
						if (id.length > 0 && skills.indexOf(id) < 0) skills.push(id);
					}
				}
			}
		}
		source = cfg.bars;
		count = cfg.activeBarCount;
		visible = wanted;
		enabled = observeItems;
	}
}
