package solarflare.ui;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;

/** Raw draw-list colors and explicit background alpha bypass ImGui style alpha.
    Adapt the inline public wrappers at compile time, leaving the native ABI untouched. */
class HudFadeBuild {
 static var applied=false;
 public static function install():Void {
  haxe.macro.Compiler.addGlobalMetadata("imgui","@:build(solarflare.ui.HudFadeBuild.wrap())",true,true,false);
  Context.onGenerate(function(_) {
   if(!applied) Context.error("Missing HUD draw-list opacity support",Context.currentPos());
  });
 }

 public static function wrap():Array<Field> {
  // Haxe generates a private implementation class for the ImGui abstract.
  var cls=Context.getLocalClass();
  if(cls==null || cls.get().module!="imgui.ImGui") return null;
  var fields=Context.getBuildFields();
  for(field in fields) switch field.kind {
   case FFun(fn) if(StringTools.startsWith(field.name,"ImDrawList_") || field.name=="setNextWindowBgAlpha"):
    switch fn.expr.expr {
     case ECall(_,args):
      for(i in 0...fn.args.length) {
       var name=fn.args[i].name;
       var arg=args[i];
       if(StringTools.startsWith(name,"col")) {
        args[i]=macro solarflare.ui.HudFade.color($arg);
        if(field.name=="ImDrawList_AddRectFilled") applied=true;
       } else if(field.name=="setNextWindowBgAlpha" && name=="alpha")
        args[i]=macro $arg * solarflare.ui.HudFade.alpha;
      }
     default:
    }
   default:
  }
  return fields;
 }
}
#end
