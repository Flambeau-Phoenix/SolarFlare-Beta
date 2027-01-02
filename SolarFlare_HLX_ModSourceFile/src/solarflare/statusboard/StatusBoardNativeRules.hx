package solarflare.statusboard;

/** Frozen during observation, never queried by a renderer. */
class StatusBoardNativeRules {
 // CDB skill.flags bit 12 (Hidden) excludes the definition from automatic UIs.
 static inline var HIDDEN_SKILL_FLAG:Int=1<<12;
 public static function hidden(definition:Dynamic):Bool {
  if (definition==null) return false;
  var flags:Null<Int>=Reflect.field(definition,"flags");
  return flags!=null && (flags & HIDDEN_SKILL_FLAG)!=0;
 }

 static var debugRead:Bool=false;
 static var debugStacks:Bool=false;
 public static function beginPass():Void { debugRead=false; debugStacks=false; }
 public static function stacks(item:Dynamic,count:Int):Bool {
  if (!debugRead) {
   debugRead=true;
   #if hl
   try { var prefs=Config.prefs; debugStacks=prefs != null && prefs.skillsDebug; } catch (_:Dynamic) {}
   #end
  }
  if (debugStacks) return true;
  if (count<=1) return false;
  try { var status:st.skill.Status=item; return status.get_stackingPolicy()!=1; } catch (_:Dynamic) { return false; }
 }
}
