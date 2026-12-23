package solarflare.craft;

// Only probe methods actually called by this addon. Keep catalog browsing independent.
class Capabilities {
    public static inline var BASELINE = "faa9137e9099147e4916f14949f11aef266c6e68402eb3c9f3af4e8049559fd7";
    public static function diagnostic(hash:String):String {
        return hash == BASELINE ? "Verified baseline " + hash :
            "Warning: unverified game build " + (hash == null ? "(hash unavailable)" : hash) + ". Checking live bindings.";
    }

    public var lifecycle:Bool;
    public var inventory:Bool;
    public var learned:Bool;
    public var points:Bool;
    public function new(has:(String,String,Bool)->Bool) {
        lifecycle = has("ui.win.CraftUI","init",false) && has("ui.win.CraftUI","onRemove",false);
        var hero = has("ui.BaseElement","get_myHero",false);
        inventory = hero && has("st.Loadout","getItemCount",false)
            && has("ent.interactible.CraftStation","getInventories",true)
            && has("ent.interactible.CraftStation","getNeededCount",true);
        learned = hero && has("st.player.HeroSpecialization","getJob",false)
            && has("st.player.HeroSpecialization","hasJobCraft",false);
        points = learned && has("HItem","getCraft",true)
            && has("st.player.HeroSpecialization","getCompletedCrafts",false);
    }

    #if hl
    public static var live:Capabilities;
    public static function inspect(checkHooks:Bool=true):Void {
        if (live != null) return;
        if (checkHooks) {
            var hash:String = null;
            try hash = haxe.crypto.Sha256.make(sys.io.File.getBytes("hlboot.dat")).toHex() catch (_:Dynamic) {}
            trace("CraftHelper " + diagnostic(hash));
        }
        live = new Capabilities(function(name, method, isStatic) {
            if (!checkHooks && name == "ui.win.CraftUI") return true;
            try {
                var type = HlxRuntime.resolveType(name);
                if (type != null && (isStatic ? HlxRuntime.resolveStaticMember(type,method)
                        : HlxRuntime.resolveMember(type,method)) != null) return true;
            } catch (_:Dynamic) {}
            trace("CraftHelper missing binding " + name + "." + method);
            return false;
        });
    }
    #end

    public static function selection(panel:Dynamic):{id:String, limit:Int} {
        var id:String = null;
        var limit = -1;
        try {
            var entry = Reflect.field(panel,"selectedEntry");
            var craft = entry == null ? null : Reflect.field(entry,"craft");
            var item = craft == null ? null : Reflect.field(craft,"item");
            if (Std.isOfType(item,String) && item != "") id = item;
            var request = Reflect.field(panel,"request");
            if (id != null && request != null && Reflect.field(request,"craft") == id) {
                var count = Reflect.field(entry,"maxCount");
                if (Std.isOfType(count,Int) && count >= 0) limit = count;
            }
        } catch (_:Dynamic) {}
        return {id:id,limit:limit};
    }
}
