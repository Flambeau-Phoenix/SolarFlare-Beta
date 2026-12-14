package solarflare.craft;

import solarflare.craft.Planner.Plan;

typedef Material = {
    key:String, have:Null<Int>, need:Int, missing:Int, prep:Int
};

// The plan has already pooled every consumer. Do not subtract inventory again
// per recipe, or report the same shortfall for both a precursor and its inputs.
class Materials {
    public static function rows(p:Planner, plan:Plan):Array<Material> {
        var result:Array<Material> = [];
        for (key in p.order) {
            if (key == p.root || !plan.need.exists(key)) continue;
            var have = p.stock[key];
            if (have != null && have < 0) have = null;
            var need = plan.need[key];
            var gap = have != null && have < need ? need - have : 0;
            var prep = plan.make.exists(key) ? plan.make[key] : 0;
            result.push({key:key, have:have, need:need, missing:prep > 0 ? 0 : gap, prep:prep});
        }
        return result;
    }
}
