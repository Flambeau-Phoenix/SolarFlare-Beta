package solarflare.combatlog;

/** One small overwritten diagnostic snapshot; no disk access in the damage callback. */
class DamageIngressTrace {
    static var generation = -1;
    static var stats = new DamageIngressStats();
    static var dirty = false;
    static var busy = false;
    static var nextWrite:Float = 0;
    static var mailbox = new sys.thread.Deque<Bool>();

    public static function note(epoch:Int, uid:String, role:Int, keep:Bool, binding:String = "", playerUid:String = "", player:String = ""):Void {
        if (generation != epoch) { generation = epoch; stats = new DamageIngressStats(); }
        stats.note(uid, role, keep, binding, playerUid, player); dirty = true;
    }
    public static function observe(now:Float):Void {
        if (busy && mailbox.pop(false) != null) busy = false;
        if (!dirty || busy || now < nextWrite) return;
        var snapshot:Dynamic = stats.snapshot();
        snapshot.identityGen = generation;
        snapshot.session = Date.now().toString();
        var text = haxe.Json.stringify(snapshot, null, "  ");
        var path = solarflare.ui.ModPaths.child("logs/combat-ingress.json");
        var queue = mailbox;
        busy = true; dirty = false; nextWrite = now + 5;
        sys.thread.Thread.create(function() {
            try {
                var dir = haxe.io.Path.directory(path);
                if (!sys.FileSystem.exists(dir)) sys.FileSystem.createDirectory(dir);
                sys.io.File.saveContent(path, text);
                queue.add(true);
            } catch (_:Dynamic) { queue.add(false); }
        });
    }
}
