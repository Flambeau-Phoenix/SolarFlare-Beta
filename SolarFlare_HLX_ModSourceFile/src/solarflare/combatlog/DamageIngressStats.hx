package solarflare.combatlog;

/** Bounded primitive-only receipt evidence, recorded before involvement filtering. */
class DamageIngressStats {
    public var received(default, null):Int = 0;
    public var accepted(default, null):Int = 0;
    public var filtered(default, null):Int = 0;
    public var overflow(default, null):Int = 0;
    var sources = new Map<String, {uid:String, role:Int, received:Int, accepted:Int, filtered:Int, binding:String, playerUid:String, player:String}>();
    var order:Array<String> = [];

    public function new() {}
    public function note(uid:String, role:Int, keep:Bool, binding:String = "", playerUid:String = "", player:String = ""):Void {
        received++;
        if (keep) accepted++; else filtered++;
        var row = sources.get(uid);
        if (row == null) {
            if (order.length >= 32) { overflow++; return; }
            row = {uid: uid, role: role, received: 0, accepted: 0, filtered: 0, binding: binding, playerUid: playerUid, player: player};
            sources.set(uid, row); order.push(uid);
        }
        if (role != 0) row.role = role;
        if (binding != "") row.binding = binding;
        if (playerUid != "") row.playerUid = playerUid;
        if (player != "") row.player = player;
        row.received++;
        if (keep) row.accepted++; else row.filtered++;
    }
    public function snapshot():Dynamic {
        return {received: received, accepted: accepted, filtered: filtered, sourceLimit: 32, overflow: overflow,
            sources: [for (uid in order) {
                var row = sources.get(uid);
                {uid: row.uid, role: row.role, received: row.received, accepted: row.accepted, filtered: row.filtered,
                    binding: row.binding, playerUid: row.playerUid, player: row.player};
            }]};
    }
}
