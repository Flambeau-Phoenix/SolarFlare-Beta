package solarflare.craft;

import solarflare.craft.Planner.Formula;

// Keep collection state independent of level checks and material availability.
class RecipeBook {
    public static inline var MISSING = 0;
    public static inline var LEARNED = 1;
    public static inline var UNKNOWN = 2;
    public static inline var ALL = 3;
    public var counts:Array<Int> = [0, 0, 0, 0];
    public var entries:Array<{recipe:Formula, state:Int}> = [];

    public function new(rows:Array<Formula>, job:String, known:Map<String,Bool>, dropsOnly:Bool = false) {
        for (r in rows) {
            if (dropsOnly && r.drop == null) continue;
            if (job != "" && r.job != job) continue;
            var learned:Null<Bool> = known.get(r.item);
            var status = learned == null ? UNKNOWN : learned ? LEARNED : MISSING;
            counts[status]++;
            counts[ALL]++;
            entries.push({recipe:r, state:status});
        }
        entries.sort(function(a,b) {
            var x = a.recipe, y = b.recipe;
            if (x.job != y.job) return Reflect.compare(x.job, y.job);
            if (x.level != y.level) return x.level - y.level;
            return Reflect.compare(x.item, y.item);
        });
    }
}
