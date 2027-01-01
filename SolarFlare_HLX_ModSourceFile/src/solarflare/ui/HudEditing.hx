package solarflare.ui;

import imgui.ImGui;
import imgui.Enums.ImGuiKey;
import solarflare.ui.HudLayoutModel.HudLayoutRow;
import solarflare.ui.HudPlacement.HudSnapAxis;

private typedef HudEdit = {
 var row:HudLayoutRow;
 var owner:HudChrome;
 var size:Bool;
 var collapse:Null<Bool>;
}

/** One edit per gesture. Store geometry only, scoped to the active profile's layout bank. */
class HudEditing {
 static var cfg:ConfigPanel;
 static var bank:HudLayoutModel;
 static var generation=-1;
 static var histories=new Map<String,UndoStack<Array<HudEdit>>>();
 static var gesture:HudChrome;
 static var action="";
 static var layout="";
 static var located:HudChrome;
 static var locationBinding:HudLayoutBinding;
 static var until=0.;
 static var visible:Array<HudChrome>=[];
 static var previous:Array<HudChrome>=[];
 static var axisX=new HudSnapAxis();
 static var axisY=new HudSnapAxis();
 static var requested=false;
 static var view:HudArrangeView;
 public static var arranging(get,never):Bool;
 static function get_arranging():Bool return requested || view!=null;

 public static function cancel():Void {
  requested=false; view=null; gesture=null; located=null; locationBinding=null;
 }
 public static function request():Void {
  if(FeatureProfiles.ready && CursorCaptureFix.cursorFree) requested=true;
 }
 public static function beginFrame(c:ConfigPanel):Void {
  cfg=c;
  if(bank!=c.uiLayouts.bank || generation!=FeatureProfiles.statusOwnerGen) {
   bank=c.uiLayouts.bank; generation=FeatureProfiles.statusOwnerGen;
   histories.clear(); visible.resize(0); previous.resize(0); cancel();
  }
  if(layout!=bank.active) { layout=bank.active; cancel(); }
  if(!CursorCaptureFix.cursorFree || !FeatureProfiles.ready) cancel();
  if(gesture!=null && !ImGui.isMouseDown(0) && !ImGui.isAnyItemActive()) gesture=null;
  if(view==null) {
   var swap=previous; previous=visible; visible=swap; visible.resize(0);
  }
 }
 public static function nativeGuide():NativeHudGuide return view==null?null:view.nativeGuide;
 public static function gridVisible():Bool return view==null?AlignmentGrid.enabled.get():view.grid.get();
 public static function drawArrangement():Void {
  if(requested) {
   requested=false;
   view=new HudArrangeView(cfg,bindings(),previous);
  }
  if(view==null) return;
  if(view.draw()) { view=null; previous.resize(0); }
 }
 public static function note(ch:HudChrome,caption:String):Void {
  if(!ch.bindPos) return;
  if(caption!=null && caption.length>0) ch.lastCaptionText=caption;
  visible.push(ch);
 }
 static function bindings():Array<HudLayoutBinding> {
  var list=HudLayoutBindings.build(cfg);
  // These two windows have their own settings owners outside the layout bank.
  if(cfg.lfg!=null) list.push(new HudLayoutBinding("LFG",cfg.lfg.chrome,cfg.lfg.overlayWidth,cfg.lfg.overlayHeight));
  if(cfg.statusBoard!=null) {
   var s=cfg.statusBoard.debuffs;
   var b=new HudLayoutBinding("Debuffs",s.chrome);
   b.readExtra=function(r) { r.w=s.contentWidth; r.h=s.contentHeight; r.cellSize=s.slotSize; };
   b.applyExtra=function(r) { s.contentWidth=cast r.w; s.contentHeight=cast r.h; s.slotSize=Std.int(r.cellSize); };
   list.push(b);
  }
  return list;
 }
 static function history():UndoStack<Array<HudEdit>> {
  var key=cfg.uiLayouts.bank.active;
  if(!histories.exists(key)) histories.set(key,new UndoStack<Array<HudEdit>>(40));
  return histories.get(key);
 }
 public static function forget(key:String):Void histories.remove(key);
 public static function rename(old:String,key:String):Void {
  if(old==key) return;
  var h=histories.get(old); histories.remove(old);
  if(h!=null) histories.set(key,h);
 }
 static function snapshot(b:HudLayoutBinding,size:Bool,collapse:Bool):HudEdit {
  return {owner:b.chrome,row:b.capture(),size:size,collapse:collapse?b.chrome.collapsed.get():null};
 }
 public static function record(ch:HudChrome,label:String,continuous:Bool=false,size:Bool=false,collapse:Bool=false):Void {
  if(cfg==null || !ch.bindPos || !FeatureProfiles.ready || (continuous && gesture==ch && action==label)) return;
  gesture=continuous?ch:null; action=label;
  for(b in bindings()) if(b.chrome==ch) {
   history().push(label,[snapshot(b,size,collapse)]);
   return;
  }
 }
 public static function recordImport(c:ConfigPanel,rows:Array<HudLayoutRow>):Void {
  var ids=[for(r in rows) r.id=>true];
  var states=[for(b in HudLayoutBindings.build(c)) if(ids.exists(b.id)) snapshot(b,true,false)];
  if(states.length>0) history().push("Import layout",states);
 }
 public static function applyDraft(changes:Array<HudArrangeView.HudDraft>):Bool {
  var current=[for(b in bindings()) b.id=>b];
  var edits=[];
  for(d in changes) {
   var b=current.get(d.binding.id);
   if(b==null || b.chrome!=d.binding.chrome) { ToastManager.warn("HUD changed. Reopen Arrange HUD."); return false; }
   edits.push(snapshot(b,false,d.expand));
  }
  if(edits.length==0) return true;
  history().push("Arrange HUD",edits);
  for(d in changes) {
   var ch=d.binding.chrome;
   if(d.expand) { ch.collapsed.set(false); ch.expandSizeDirty=true; }
   if(d.box.x!=d.x || d.box.y!=d.y) place(ch,d.box.x,d.box.y);
  }
  SettingsStore.markPresentationDirty();
  return true;
 }
 static function restore(redo:Bool):Void {
  var h=history();
  var next=redo?h.peekRedo():h.peek();
  if(next==null) return;
  var current=[for(b in bindings()) b.id=>b];
  var inverse=[];
  for(e in next.data) {
   var b=current.get(e.row.id);
   if(b==null || b.chrome!=e.owner) {
    h.clear(); ToastManager.warn("Widget list changed. Cleared layout history."); return;
   }
   inverse.push(snapshot(b,e.size,e.collapse!=null));
  }
  var step=redo?h.takeRedo(inverse):h.takeUndo(inverse);
  for(e in step.data) {
   var b=current.get(e.row.id), ch=e.owner, r=e.row;
   if(e.size) b.apply(r);
   else {
    ch.x.set(r.x*r.referenceWidth); ch.y.set(r.y*r.referenceHeight);
    ch.referenceWidth=r.referenceWidth; ch.referenceHeight=r.referenceHeight; ch.posDirty=true;
   }
   if(e.collapse!=null) { ch.collapsed.set(e.collapse); ch.expandSizeDirty=true; }
  }
  gesture=null; SettingsStore.markDirty();
  ToastManager.info((redo?"Redo ":"Undo ")+step.actionName);
 }
 public static function toolbar():Void {
  if(cfg==null) return;
  if(UiChrome.ghostButton(Localization.label("Arrange HUD##sf_arrange"))) request();
  cfg.quickMenu.offerQuickAdd("hud.arrange");
  var h=history();
  for(redo in [false,true]) {
   var next=redo?h.peekRedo():h.peek();
   ImGui.sameLine(0,6); ImGui.beginDisabled(next==null);
   var hit=UiChrome.ghostButton(Localization.label(redo?"Redo layout##sf_redo":"Undo layout##sf_undo"));
   ImGui.endDisabled();
   if(next!=null && ImGui.isItemHovered()) ImGui.setTooltip(next.actionName);
   if(hit) restore(redo);
  }
 }
 public static function locate(ch:HudChrome):Void {
  located=ch; until=ImGui.getTime()+2.5;
  locationBinding=null;
  if(ch.winW<=0 && cfg!=null) for(b in bindings()) if(b.chrome==ch) { locationBinding=b; break; }
 }
 public static function recover(ch:HudChrome,kind:Int):Void {
  locate(ch);
  if(kind!=0) {
   record(ch,kind==1?"Center":kind==2?"Reset":"Expand",false,false,true);
   if(ch.collapsed.get()) { ch.collapsed.set(false); ch.expandSizeDirty=true; }
   if(kind==1) {
    var box=rect(ch,locationBinding);
    place(ch,Math.max(0,(HudChrome.viewportWidth-box.w)/2),Math.max(0,(HudChrome.viewportHeight-box.h)/2));
   } else if(kind==2) {
    ch.x.set(ch.defaultX); ch.y.set(ch.defaultY); ch.resetReference();
   }
   SettingsStore.markPresentationDirty();
  }
 }
 static inline function dx(c:HudChrome):Float return (c.isCollapsed()?0:c.contentLeadX)-c.visualOffsetX;
 static inline function dy(c:HudChrome):Float return (c.isCollapsed()?0:c.contentLeadY)-c.visualOffsetY;
 public static function rect(c:HudChrome,?b:HudLayoutBinding):HudPlacement {
  var face=!c.isCollapsed() && c.contentWidth>0;
  var w=face?c.contentWidth:c.winW, h=face?c.contentHeight:c.winH;
  var scale=b!=null && b.scale!=null?b.scale.get():1.;
  if(w<=0) w=b!=null && b.w!=null?b.w.get()*scale:100;
  if(h<=0) h=b!=null && b.h!=null?b.h.get()*scale:32;
  if(w<=0) w=100;
  if(h<=0) h=32;
  var box=new HudPlacement(c.projectedX()+dx(c),c.projectedY()+dy(c),w,h);
  if(c.winW<=0) {
   box.x=Math.max(0,Math.min(box.x,HudChrome.viewportWidth-w));
   box.y=Math.max(0,Math.min(box.y,HudChrome.viewportHeight-h));
  }
  return box;
 }
 static function place(c:HudChrome,x:Float,y:Float):Void {
  c.setDisplayPosition(x+HudChrome.originX-dx(c),y+HudChrome.originY-dy(c));
 }
 static function peer(p:HudPlacement):Void {
  axisX.peer(p.x,p.w); axisY.peer(p.y,p.h);
 }
 public static function snap(box:HudPlacement,others:Array<HudPlacement>,?moving:HudChrome):Void {
  var w=HudChrome.viewportWidth,h=HudChrome.viewportHeight;
  axisX.begin(box.x,box.w,w); axisY.begin(box.y,box.h,h);
  if((view==null?AlignmentGrid.snap.get():view.magnet.get()) && !ImGui.isKeyDown(ImGuiKey.LeftAlt) && !ImGui.isKeyDown(ImGuiKey.RightAlt)) {
   axisX.screen(); axisY.screen();
   if(others!=null) {
    for(p in others) if(p.shown && !p.selected) peer(p);
   } else for(c in previous) if(c!=moving) {
    var face=!c.isCollapsed() && c.contentWidth>0;
    axisX.peer(c.screenX-HudChrome.originX+dx(c),face?c.contentWidth:c.winW);
    axisY.peer(c.screenY-HudChrome.originY+dy(c),face?c.contentHeight:c.winH);
   }
   if(gridVisible()) {
    axisX.grid(AlignmentGrid.spacing.get()); axisY.grid(AlignmentGrid.spacing.get());
   }
   var dl=ImGui.getForegroundDrawList();
   var col=ImGui.colorConvertFloat4ToU32(ThemePalette.current().accent);
   var x=HudChrome.originX,y=HudChrome.originY;
   if(axisX.guide!=null) ImGui.ImDrawList_AddLine(dl,ImGui.vec2(x+axisX.guide,y),ImGui.vec2(x+axisX.guide,y+h),col,1);
   if(axisY.guide!=null) ImGui.ImDrawList_AddLine(dl,ImGui.vec2(x,y+axisY.guide),ImGui.vec2(x+w,y+axisY.guide),col,1);
  }
  box.x=axisX.result(); box.y=axisY.result();
 }
 public static function drag(c:HudChrome,nx:Float,ny:Float):imgui.Structs.ImVec2 {
  if(!c.bindPos || !AlignmentGrid.snap.get() || ImGui.isKeyDown(ImGuiKey.LeftAlt) || ImGui.isKeyDown(ImGuiKey.RightAlt))
   return ImGui.vec2(nx,ny);
  var box=rect(c);
  box.x=nx-HudChrome.originX+dx(c)+c.visualOffsetX;
  box.y=ny-HudChrome.originY+dy(c)+c.visualOffsetY;
  snap(box,null,c);
  return ImGui.vec2(box.x+HudChrome.originX-dx(c)-c.visualOffsetX,box.y+HudChrome.originY-dy(c)-c.visualOffsetY);
 }
 public static function finishFrame():Void {
  if(located!=null && ImGui.getTime()>until) { located=null; locationBinding=null; }
  if(located!=null) {
   var box=rect(located,locationBinding);
   outline(box,located.lastCaptionText,0xFF55DAFF);
  }
  if(gesture!=null && (action=="Move" || action=="Resize") && ImGui.isMouseDown(0)) {
   var box=rect(gesture);
   if(action=="Resize") { box.w=gesture.winW; box.h=gesture.winH; box.x-=gesture.contentLeadX; box.y-=gesture.contentLeadY; }
   outline(box,action=="Resize"?Math.round(box.w)+" x "+Math.round(box.h):"X "+Math.round(box.x)+"   Y "+Math.round(box.y),0xFF9CF5FC);
  }
 }
 static function outline(p:HudPlacement,label:String,col:Int):Void {
  var dl=ImGui.getForegroundDrawList();
  var x=p.x+HudChrome.originX, y=p.y+HudChrome.originY;
  ImGui.ImDrawList_AddRect(dl,ImGui.vec2(x,y),ImGui.vec2(x+p.w,y+p.h),col,3,2);
  if(label==null || label=="") return;
  var size=ImGui.calcTextSize(label);
  x=Math.max(HudChrome.originX,Math.min(x,HudChrome.originX+HudChrome.viewportWidth-size.x-10));
  y=Math.max(HudChrome.originY,y-size.y-8);
  ImGui.ImDrawList_AddRectFilled(dl,ImGui.vec2(x,y),ImGui.vec2(x+size.x+10,y+size.y+6),0xEE181818,3);
  ImGui.ImDrawList_AddText_Vec2(dl,ImGui.vec2(x+5,y+3),col,label);
 }
}
