package solarflare.geaux;

import solarflare.geaux.GeauxBindingPolicy.GeauxBindingLabel;
import solarflare.barter.BarTerNativeKeys;
import solarflare.barter.BarTerWeaponLayouts;

/** Native discovery runs only during observation; draw reads retained strings by cell index. */
class GeauxBindingLabels {
	static var labels:Array<GeauxBindingLabel>=[];
	static var empty:GeauxBindingLabel={primary:"",secondary:""};
	public static function at(index:Int):GeauxBindingLabel return index>=0 && index<labels.length ? labels[index] : empty;
	public static function observe(c:solarflare.ui.ConfigPanel,now:Float):Void {
		var cfg=c.geaux;
		if(cfg==null || (!cfg.enabled.get() && !c.geauxBuilder.open.get())) { labels.resize(0); return; }
		// Reuse the action observer when BarTer is disabled, including its identity and freshness gates.
		if(!c.barter.config.enabled.get() && !c.barter.config.open.get()) solarflare.barter.BarTerNativeKeys.sample(now);
		if (cfg.rememberWeapons.get() && BarTerNativeKeys.weaponReadable && cfg.weaponGeneration != BarTerNativeKeys.observationGeneration) {
			// Only fresh native weapon actions can move pins. Match the same aliases as the key badges.
			var active:Array<String> = [];
			for (row in BarTerNativeKeys.skills) {
				if (row.fresh != true || row.availability != "present" || !BarTerWeaponLayouts.weapon(row.action)) continue;
				for (id in [row.id, row.icon, row.baseId])
					if (id != null && id != "" && !active.contains(id) && BarTerNativeKeys.find(id) == row)
						active.push(id);
			}
			cfg.updateWeaponCells(active);
			cfg.weaponGeneration = BarTerNativeKeys.observationGeneration;
		}
		var n=cfg.visibleCount();
		while(labels.length<n) labels.push({primary:"",secondary:""});
		labels.resize(n);
		for(i in 0...n) {
			var id=i<cfg.slotIds.length ? cfg.slotIds[i] : "";
			var slot=i<GeauxCache.slots.length ? GeauxCache.slots[i] : null;
			var observed=slot!=null && slot.present && slot.id==id ? slot.iconId : "";
			var native=observed!=null && observed.length>0 ? solarflare.barter.BarTerNativeKeys.find(observed) : null;
			if(native==null) native=solarflare.barter.BarTerNativeKeys.find(id);
			var key=native!=null && native.fresh==true && native.availability=="present" ? solarflare.barter.BarTerBindingResolver.badgeLabel(native.keyText) : "";
			labels[i].primary=key;
			labels[i].secondary="";
		}
	}
}
