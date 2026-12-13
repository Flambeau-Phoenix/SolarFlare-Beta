package solarflare.combatlog;

typedef ActorIdentityStamp = {
    var uid:String;
    var playerUid:String;
    var name:String;
    var role:Int;
    var partyKey:String;
    var minion:String;
}

/** Exact network-UID identity facts only; never correlate hits to cast timing or skill IDs. */
class ActorIdentityCache {
    var epoch = -1;
    var entries = new Map<String, {stamp:ActorIdentityStamp, at:Float}>();
    var order:Array<String> = [];
    var replaceAt = 0;
    public function new() {}
    function bind(generation:Int):Void {
        if (generation == epoch) return;
        epoch = generation; entries = new Map(); order = []; replaceAt = 0;
    }
    public function remember(generation:Int, fact:ActorIdentityStamp, now:Float):Void {
        bind(generation);
        if (fact == null || fact.uid == "" || fact.uid == "0" || (fact.name == "" && fact.playerUid == "")) return;
        if (!entries.exists(fact.uid)) {
            if (order.length < 256) order.push(fact.uid);
            else { entries.remove(order[replaceAt]); order[replaceAt] = fact.uid; replaceAt = (replaceAt + 1) % 256; }
        }
        entries.set(fact.uid, {at: now, stamp: {uid: fact.uid, playerUid: fact.playerUid, name: fact.name,
            role: fact.role, partyKey: fact.partyKey, minion: fact.minion}});
    }
    public function find(generation:Int, uid:String, now:Float):ActorIdentityStamp {
        bind(generation);
        var entry = entries.get(uid);
        if (entry == null || now - entry.at > 30) return null;
        return entry.stamp;
    }
}
