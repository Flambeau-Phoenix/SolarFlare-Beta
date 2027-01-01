package solarflare.ui;

import imgui.ImGui;
import imgui.ref.BoolRef;

/** Shared presentation only. Each builder still owns its settings and undo behavior. */
class HudControls {
 public static inline var SHOW=0;
 public static inline var LOCK=1;
 public static inline var TRANSPARENT=2;
 public static function draw(id:String,shown:Null<Bool>,locked:Bool,transparent:Bool,
   change:Int->Bool->Void,?after:Int->Void):Void {
  var available=ImGui.getContentRegionAvail().x;
  var used:Float=0;
  for(i in (shown==null?1:0)...3) {
   var label=Localization.text(i==SHOW?"Show":i==LOCK?"Lock":"Transparent");
   var state:Bool=i==SHOW?shown==true:i==LOCK?locked:transparent;
   var w:Single=Math.min(available,Math.max(76,ImGui.calcTextSize(label).x+40));
   if(used>0 && used+6+w<=available) { ImGui.sameLine(0,6); used+=6; } else used=0;
   if(UiChrome.toggleTile("##hud_"+id+"_"+i,label,state,w,28)) change(i,!state);
   if(after!=null) after(i);
   used+=w;
  }
 }
 public static function window(id:String,hidden:BoolRef,ch:HudChrome,?after:Int->Void):Bool {
  var changed=false;
  draw(id,hidden==null?null:!hidden.get(),ch.locked.get(),ch.transparent.get(),function(i,on) {
   if(i==SHOW) hidden.set(!on);
   else if(i==LOCK) ch.locked.set(on);
   else ch.transparent.set(on);
   changed=true;
  },after);
  return changed;
 }
}
