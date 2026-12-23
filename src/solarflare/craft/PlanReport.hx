package solarflare.craft;

// Prepare display values on inventory refresh, outside the scrollable UI.
typedef PlanLine = {
    label:String, value:String, ?key:String, ?gap:String, ?last:String, ?hint:String, ?shortage:Bool, ?pending:Bool, ?capacity:String, ?needs:Bool
};

class PlanReport {
    public var total = "Unknown";
    public var summary = "Unknown";
    public var badge = "Unknown";
    public var immediate = "?";
    public var prepared = "?";
    public var merchant = "?";
    public var required:Map<String,String> = [];
    public var assisted = false;
    public var inStock = false;
    public var subtitle = "";
    public var counts = "";
    public var scope = "";
    public var alert = "";
    public var issues:Array<PlanLine> = [];
    public var shopping:Array<PlanLine> = [];
    public var prep:Array<PlanLine> = [];
    public var ingredients:Array<PlanLine> = [];
    public var sources:Array<PlanLine> = [];
    public var hasCapacity = false;
    public var finalStep = "";
    public var note = "";
    var items:Dynamic;

    public function new(items:Dynamic) this.items = items;

    public function name(id:String):String {
        if (id == "CraftPoint") return "Craft points";
        var item = Reflect.field(items, id);
        return item == null ? id : item.name;
    }

    function issue(reason:String) {
        var parts = reason.split(" | ");
        if (parts[0] == "Need more" || reason == "") return;
        var why = switch parts[0] {
            case "Not learned": "Recipe not learned";
            case "Unknown access": "Recipe access unknown";
            case "Unknown stock": "Inventory unreadable";
            default: parts[0];
        };
        issues.push({label:parts.length > 1 ? name(parts[1]) : why, value:"",
            hint:parts.length > 1 ? why : null});
    }

    public function build(p:Planner, all:Int, checkingGoal:Bool) {
        var row = p.formulas[p.root], gate = p.access[p.root];
        if (gate == null) gate = {level:null,learned:null};
        var yield = p.yieldOf(p.root);
        var direct = p.maxPlan(true), owned = p.maxPlan();
        var vendor = Lambda.exists(p.order, k -> Planner.price(k) > 0);
        // Compute the same three solver projections independently. The shopping list
        // and preparation rows must describe the quantity shown at the top.
        var offer = vendor ? p.maxPlan(false,true) : owned;
        var plan = offer.possible == true && offer.units > owned.units ? offer : owned;
        var mismatch = !checkingGoal && all >= 0 && direct.possible == true && direct.batches != all;
        var verified = (checkingGoal || all >= 0) && direct.possible == true && !mismatch && gate != null && gate.learned == true
            && gate.level != null && gate.level >= row.level && yield > 0;
        var known = verified && owned.possible == true;
        inStock = known && owned.units > 0;
        var canBuyMore = plan.possible == true && plan.units > owned.units;
        var exact = verified && plan.possible == true;
        var positive = exact && plan.batches > 0;
        if (exact) total = Std.string(plan.units);
        if (verified) immediate = Std.string(direct.units);
        if (known) prepared = Std.string(owned.units);
        if (verified && offer.possible == true) merchant = Std.string(offer.units);
        assisted = positive && canBuyMore;
        if (exact) badge = "Can make " + total;
        summary = badge + (assisted ? " with merchant" : "");
        if (!checkingGoal && all < 0) issue("Waiting for station quantity");
        subtitle = row.job + "  Lv " + row.level + " required   /   You  " +
            (gate.level == null ? "?" : Std.string(gate.level)) + "   /   " +
            (gate.learned == null ? "Learning unknown" : gate.learned ? "Learned" : "Not learned");
        if (inStock) {
            counts = direct.units == owned.units ? "Ready to craft now." :
                direct.units > 0 ? direct.units + " ready now. Make the rest after prep." : "You have all the materials. Craft the ingredients first.";
        }

        if (mismatch) issue("Inventory differs from station All");
        if (yield <= 0) issue("Variable output");
        if (!positive) issue(plan.reason);
        var show = positive ? plan : p.evaluate(1,false,true);
        scope = positive ? (canBuyMore ? "Shopping plan for " + total : "Using your materials") : "Plan for one batch";
        // Only explain shortages for the first batch when nothing is craftable.
        if (!positive) {
            for (m in Materials.rows(p,show)) {
                if (m.missing > 0 && !show.buy.exists(m.key))
                    issues.push({label:name(m.key), value:"Need " + m.missing, hint:MaterialGuide.describe(items,m.key,p.formulas[m.key],m.missing)});
            }
            alert = exact ? "Cannot craft yet" : "Check requirements";
        }
        if (!exact && issues.length == 0) issue("Unable to verify available materials");
        var ready = p.readyPrep(show);
        var order = p.order.copy();
        order.reverse();
        var cost = 0;
        for (key in order) {
            if (show.buy.exists(key)) {
                var n = show.buy[key], subtotal = n * Planner.price(key);
                cost += subtotal;
                shopping.push({key:key,label:name(key),value:Std.string(n),last:Std.string(subtotal),
                    hint:p.stock[key] > 0 ? p.stock[key] + " owned" : null});
            }
            if (key != p.root && show.make.exists(key)) {
                var runs = show.make[key], size = p.yieldOf(key);
                var available = ready.exists(key) ? ready[key] : 0;
                var combination = p.formulas[key].job == "Combine";
                prep.push({key:key,label:name(key), value:Std.string(available*size), pending:available < runs,
                    last:Std.string(runs*size), hint:combination ? MaterialGuide.describe(items,key,p.formulas[key],runs)
                        : size > 1 ? runs + (runs == 1 ? " batch" : " batches") : null});
            }
        }
        if (inStock && !canBuyMore && direct.units == 0 && prep.length == 1) {
            counts = "First, make " + prep[0].last + " x " + prep[0].label + ".";
        }
        if (assisted && shopping.length > 0) {
            var first = shopping[0];
            counts = "Buy " + first.value + " x " + first.label + (shopping.length > 1 ? " and " + (shopping.length-1) + " more items" : "") + "  /  " + cost + " coins";
        }
        if (shopping.length > 1) shopping.push({label:"Total",value:"",last:Std.string(cost)});
        if (shopping.length > 0) note = "Assumes sufficient coins.";
        if (positive && (prep.length > 0 || yield > 1))
            finalStep = "Finish with " + plan.batches + (plan.batches == 1 ? " batch" : " batches") + " of " + name(p.root) + ".";
        for (m in Materials.rows(p,show)) {
            var recipe = p.formulas[m.key];
            var gap = m.have == null ? 0 : m.need - m.have;
            var missing = gap > 0 && recipe == null;
            var capacity:String = null;
            var hint:String = m.have == null ? "Stock unknown" : null;
            var shortage = gap;
            if (recipe != null && gap > 0) {
                var limit = p.capacity(m.key);
                if (limit.possible == null) hint = "Craftable quantity unknown";
                else {
                    if (limit.units > 0) {
                        capacity = "Can Craft (" + limit.units + ")";
                        hasCapacity = true;
                    }
                    shortage -= limit.units;
                    if (shortage > 0) {
                        missing = StringTools.startsWith(limit.reason,"Need more | ");
                        if (!missing) {
                            var reason = limit.reason.split(" | ");
                            hint = reason[0] + (reason.length > 1 ? " / " + name(reason[1]) : "");
                        }
                    }
                }
            }
            // A shared input can cover either branch independently but not both.
            // Keep pooled deficits visible on their own raw material rows.
            // Only list what must be obtained, never intermediate steps as extra purchases.
            if (missing && recipe == null) sources.push({key:m.key,label:name(m.key),value:"Short " + gap,
                hint:MaterialGuide.describe(items,m.key,null,gap)});
            required[m.key] = Std.string(m.need);
            var buy = show.buy.exists(m.key);
            if (buy) hint = "Buy at Guild Merchant";
            if (positive && gap > 0 && recipe != null) {
                // A feasible merchant plan can cover intermediates whose independent
                // inventory-only capacity is zero. Show the actual preparation step.
                missing = false;
                hint = "Prepare " + show.make[m.key] * p.yieldOf(m.key) + " before crafting";
                capacity = null;
            }
            ingredients.push({key:m.key,gap:m.have == null ? "?" : Std.string(gap > 0 ? gap : 0),label:name(m.key),value:m.have == null ? "?" : Std.string(m.have),
                last:Std.string(m.need),shortage:missing && !buy,needs:missing && !buy,pending:gap > 0,capacity:capacity,hint:hint});
        }
        // Keep the solver order within each group, with work to do above held stock.
        ingredients = ingredients.filter(r -> r.gap != "0").concat(ingredients.filter(r -> r.gap == "0"));
        hasCapacity = Lambda.exists(ingredients,r -> r.capacity != null);
    }
}
