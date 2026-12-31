package solarflare.statusboard;

import solarflare.aura.AuraStatusSnap;

/** Board-local exclusions. Exact identities only; never alters observation. */
class StatusBoardState {
 public var hiddenIds:Array<String> = [];
 // Keep the ordered list for the settings UI and serialization.
 var hidden:Map<String,Bool> = new Map();
 public var revision(default,null):Int = 0;
 public function new() {}
 public static function key(id:String):String return id == null ? "" : StringTools.trim(id).toLowerCase();
 public function excluded(s:AuraStatusSnap):Bool {
  if (s == null || hiddenIds.length == 0) return false;
  if (hidden.exists(key(s.id))) return true;
  for (id in s.ids) if (hidden.exists(key(id))) return true;
  return false;
 }
 public function hide(id:String):Bool {
  var k = key(id);
  if (k.length == 0 || hidden.exists(k)) return false;
  hiddenIds.push(k); hidden.set(k,true); revision++; return true;
 }
 public function restore(id:String):Bool {
  var k=key(id);
  if (!hidden.remove(k)) return false;
  hiddenIds.remove(k); revision++; return true;
 }
 public function restoreAll():Void {
  hiddenIds.resize(0); hidden.clear(); revision++;
 }
 public function apply(data:Dynamic):Void {
  restoreAll();
  if (Std.isOfType(data, Array)) { var rows:Array<Dynamic> = cast data; for (id in rows) if (Std.isOfType(id, String)) hide(id); }
 }
 public function pack(source:Array<AuraStatusSnap>, count:Int, out:Array<AuraStatusSnap>, limit:Int = 512):Void {
  out.resize(0);
  for (i in 0...Std.int(Math.min(count, source.length))) {
   var s = source[i];
   if (s != null && s.known && s.present && s.id.length > 0 && !excluded(s)) {
    if (out.length < limit) out.push(s);
   }
  }
 }
 public static function seconds(s:AuraStatusSnap, now:Float):Float {
  if (s == null || !s.durationKnown) return Math.NaN;
  if (s.infinite) return -1;
  return s.endsAt > 0 ? Math.max(0, s.endsAt - now) : s.left;
 }
}
