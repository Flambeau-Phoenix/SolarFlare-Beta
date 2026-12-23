package solarflare.craft;

import ent.interactible.CraftStation;
import solarflare.craft.Planner.Access;
import solarflare.craft.Planner.Formula;

// The only source of spendable quantities is the live station inventory list.
// The separate per-tab probe is diagnostic and never contributes cached counts.
class StationRead {
    static function eligibility(hero:ent.Hero, r:Formula):Access {
        var result:Access = {level:null, learned:null};
        try {
            if (!Capabilities.live.learned) return result;
            var spec = hero.specialization;
            if (spec == null || spec.jobs == null) return result;
            var job = spec.getJob(r.job);
            if (job == null) return result;
            result.level = job.level;
            if (job.learnedCrafts != null) result.learned = spec.hasJobCraft(r.job, r.item);
            if (Capabilities.live.points && r.cost != null && r.cost > 0) {
                var live = HItem.getCraft(r.item);
                if (live != null && live.item == r.item && live.cost == r.cost)
                    result.completed = spec.getCompletedCrafts(live);
            }
        } catch (_:Dynamic) {}
        return result;
    }

    public static function read(win:ui.win.CraftUI, rows:Array<Formula>, id:String):Planner {
        if (!Capabilities.live.inventory) throw "Inventory bindings unavailable";
        var hero = win.get_myHero();
        if (hero == null || hero.loadout == null) throw "Waiting for inventory";
        var p = new Planner(rows, id);
        var inv = CraftStation.getInventories(hero);
        if (inv == null) throw "Station inventory unavailable";
        if (p.order.indexOf("CraftPoint") >= 0) {
            try p.mastery = Const.Crafts.Craft_MasteredCount catch (_:Dynamic) {}
        }
        for (key in p.order) {
            if (key != id) {
                var n = hero.loadout.getItemCount(null, key, inv);
                if (n >= 0) p.stock[key] = n;
            }
            var r = p.formulas[key];
            if (r == null) continue;
            if (r.job == "Combine") {
                p.access[key] = {level:0, learned:true};
                continue;
            }
            p.access[key] = eligibility(hero, r);
            // Read one batch using the same helper as CraftEntry. Keep the
            // shared catalog immutable when live quantities change.
            var parts = [];
            for (part in r.input) {
                var count = CraftStation.getNeededCount(part.item, key, hero, null);
                if (count <= 0) throw "Invalid ingredient count";
                parts.push({item:part.item, count:count});
            }
            p.formulas[key] = {item:key, job:r.job, level:r.level, input:parts,
                count:r.count, cost:r.cost, slots:r.slots};
        }
        return p;
    }
}
