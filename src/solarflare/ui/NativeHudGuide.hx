package solarflare.ui;

import imgui.ImGui;
import imgui.ref.BoolRef;

/** Session-local, read-only reference layer. Only rectangles cross from observe into draw. */
class NativeHudGuide {
 public final enabled=new BoolRef(false);
 var boxes:Array<{label:String,box:HudPlacement}>=[];
 var nextSample:Float=0;
 final types=new NativeVisibilityEngine();
 static final fields=["menuBar","chat","compass","groupBar","bossesInfo","oxygen","combatMeter","feed"];
 public function new() {}

 public function observe(hud:Dynamic,bottom:Dynamic,cfg:NativeHideConfig,now:Float):Void {
  if(!enabled.get() || now<nextSample) return;
  nextSample=now+0.5;
  boxes.resize(0);
  if(hud==null || !types.matches(hud,"h2d.Object")) return;
  var root:h2d.Object=cast hud;
  var scene=root.getScene();
  if(scene==null || scene.width<=0 || scene.height<=0) return;
  var sx=HudChrome.viewportWidth/scene.width, sy=HudChrome.viewportHeight/scene.height;
  function measure(node:Dynamic,label:String):Void {
   if(node==null) return;
   try {
    if(!types.matches(node,"h2d.Object")) return;
    var obj:h2d.Object=cast node;
    if(obj.getScene()!=scene) return;
    var bounds=obj.getBounds(cast scene,null);
    if(bounds==null) return;
    var box=HudPlacement.fromBounds(bounds.xMin*sx,bounds.yMin*sy,bounds.xMax*sx,bounds.yMax*sy,
     HudChrome.viewportWidth,HudChrome.viewportHeight);
    if(box!=null) boxes.push({label:label,box:box});
   } catch(_:Dynamic) {}
  }
  measure(bottom,"Action bar");
  if(boxes.length==0 && bottom!=null) {
   measure(HlxRuntime.resolveField(bottom,"heroBar"),"Action bar");
   if(boxes.length==0) measure(HlxRuntime.resolveField(bottom,"heroBarPad"),"Controller bar");
  }
  for(row in cfg.elements) if(fields.indexOf(row.id)>=0) {
   try measure(HlxRuntime.resolveField(hud,row.id),row.label) catch(_:Dynamic) {}
  }
 }

 public function toggle():Void {
  if(ImGui.checkbox(Localization.label("Native UI##arr_native"),enabled)) {
   boxes.resize(0); nextSample=0;
  }
  if(ImGui.isItemHovered()) ImGui.setTooltip("Outline measured game HUD regions without changing native visibility.");
 }
 public function paint(dl:Dynamic,ox:Float,oy:Float):Void {
  if(!enabled.get()) return;
  for(entry in boxes) {
   var r=entry.box;
   var x=ox+r.x, y=oy+r.y;
   var a=ImGui.vec2(x,y),b=ImGui.vec2(x+r.w,y+r.h);
   ImGui.ImDrawList_AddRectFilled(dl,a,b,0x3844B9F9,5);
   ImGui.ImDrawList_AddRect(dl,a,b,0xD05DCCFF,5,1.5);
   var label=Localization.text(entry.label);
   var size=ImGui.calcTextSize(label);
   if(size.x+14<=r.w && size.y+8<=r.h) {
    ImGui.ImDrawList_AddRectFilled(dl,a,ImGui.vec2(x+size.x+12,y+size.y+6),0xD5241D12,3);
    ImGui.ImDrawList_AddText_Vec2(dl,ImGui.vec2(x+6,y+3),0xFF90DEFF,label);
   }
  }
 }
 public function empty():Bool return enabled.get() && boxes.length==0;
}
