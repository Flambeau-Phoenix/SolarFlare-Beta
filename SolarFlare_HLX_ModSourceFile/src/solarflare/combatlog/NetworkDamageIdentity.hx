package solarflare.combatlog;

/** Exact source UID lookup, matching the game's map + pending-registration lookup. */
class NetworkDamageIdentity {
    @:hlNative("std", "hi64get")
    static function uidGet(refs:hl.Abstract<"hl_int64_map">, uid:haxe.Int64):Dynamic { return null; }

    public static function resolve(victim:Dynamic, uid:haxe.Int64):Dynamic {
        var recipientHost:hxbit.NetworkHost = null;
        try { var state:st.BaseState = cast victim; recipientHost = state.__host; } catch (_:Dynamic) {}
        var found = fromHost(recipientHost, uid);
        if (found != null) return found;
        var current = hxbit.NetworkHost.current;
        if ((cast current:Dynamic) != (cast recipientHost:Dynamic)) return fromHost(current, uid);
        return null;
    }

    static function fromHost(host:hxbit.NetworkHost, uid:haxe.Int64):Dynamic {
        if (host == null) return null;
        try {
            if (host.globalCtx != null && host.globalCtx.refs != null) {
                var found = uidGet(host.globalCtx.refs, uid);
                if (found != null) return found;
            }
            // A newly arrived actor can still be on the registration queue, not in refs.
            var node:Dynamic = host.registerHead;
            for (_ in 0...256) {
                if (node == null) break;
                var raw = HlxRuntime.resolveField(node, "__uid");
                if (raw != null && (cast raw:haxe.Int64) == uid) return node;
                var next = HlxRuntime.resolveField(node, "__next");
                if (next == node) break;
                node = next;
            }
        } catch (_:Dynamic) {}
        return null;
    }
}
