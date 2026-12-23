package solarflare.craft;

import solarflare.craft.Planner.Formula;

typedef GuideEntry = {id:String, label:String, hint:String, search:String};

class MaterialGuide {
    var items:Dynamic;
    public var entries:Array<GuideEntry> = [];

    public function new(items:Dynamic, recipes:Array<Formula>) {
        this.items = items;
        var byId = [for (r in recipes) r.item => r];
        var used:Map<String,Bool> = [];
        for (r in recipes) for (part in r.input) used[part.item] = true;
        for (id in used.keys()) {
            var label = name(id);
            var hint = describe(items,id,byId[id],1);
            entries.push({id:id,label:label,hint:hint,search:(label + " " + hint).toLowerCase()});
        }
        entries.sort((a,b) -> Reflect.compare(a.label,b.label));
    }

    function name(id:String):String {
        var item = Reflect.field(items,id);
        return item == null ? id : item.name;
    }

    public function find(query:String):Array<GuideEntry> {
        var term = StringTools.trim(query).toLowerCase();
        return term == "" ? entries : entries.filter(e -> e.search.indexOf(term) >= 0);
    }

    public static function describe(items:Dynamic, id:String, recipe:Formula, missing:Int):String {
        if (id == "CraftPoint") return "Earn more craft points before crafting.";
        var price = Planner.price(id);
        if (price > 0) return "Guild Merchant / " + price + " coins each";
        var item = Reflect.field(items,id);
        if (item != null && item.combine != null) {
            var count:Int = item.combine.count;
            return "Combine " + (count * missing) + " x " + item.combine.name
                + (missing > 1 ? " (" + count + " per fragment)" : "");
        }
        if (recipe != null) {
            var parts = [for (part in recipe.input) {
                var input = Reflect.field(items,part.item);
                part.count + " x " + (input == null ? part.item : input.name);
            }];
            return recipe.job + " Lv " + recipe.level + " / Per batch: " + parts.join(", ");
        }
        return item != null && item.source != null ? item.source : "Source unknown";
    }
}
