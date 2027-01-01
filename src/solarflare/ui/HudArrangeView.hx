package solarflare.ui;

import imgui.ImGui;
import imgui.Enums.ImGuiKey;
import imgui.Enums.ImGuiWindowFlags;
import imgui.Enums.ImGuiCond;
import imgui.ref.BoolRef;

class HudDraft {
 public var binding:HudLayoutBinding;
 public var box:HudPlacement;
 public var label:String;
 public var ghost:Bool;
 public var expand=false;
 public var x:Float;
 public var y:Float;
 public var grabX:Float;
 public var grabY:Float;
 public function new(b:HudLayoutBinding,name:String,live:Bool,eligible:Bool) {
  binding=b; label=name; ghost=!live;
  box=HudEditing.rect(b.chrome,b); box.shown=live || eligible;
  x=box.x; y=box.y;
 }
}

private typedef DraftState = { var item:HudDraft; var x:Float; var y:Float; var expand:Bool; }

/** Isolated arrangement canvas. Only Apply writes to the live widget owners. */
class HudArrangeView {
 var drafts:Array<HudDraft>=[];
 var boxes:Array<HudPlacement>=[];
 var selected:Array<HudDraft>=[];
 var moving:HudPlacement;
 var moved=false;
 var history=new UndoStack<Array<DraftState>>(40);
 var grabX:Float;
 var grabY:Float;
 var open=new BoolRef(true);
 public final nativeGuide=new NativeHudGuide();
 public var grid=new BoolRef(AlignmentGrid.enabled.get());
 public var magnet=new BoolRef(AlignmentGrid.snap.get());
 var first=true;
 var width=HudChrome.viewportWidth;
 var height=HudChrome.viewportHeight;
 var apply=false;
 var blocked=false;
 public function new(c:ConfigPanel,bindings:Array<HudLayoutBinding>,visible:Array<HudChrome>) {
  var labels=new Map<String,String>();
  var eligible=new Map<String,Bool>();
  var skip=new Map<String,Bool>();
  eligible.set("resources.castBar.chrome",!c.castBar.hidden.get());
  eligible.set("resources.target.chrome",!c.target.hidden.get());
  eligible.set("global.auraTimers",c.auras.enabled.get() && !c.auras.timerBoardHidden.get());
  eligible.set("statusBoard.chrome",c.statusBoard.config.demand());
  eligible.set("Debuffs",c.statusBoard.debuffs.demand());
  eligible.set("LFG",c.lfg.overlay.get());
  eligible.set("resources.vitals.manaChrome",!c.vitals.manaHidden.get());
  eligible.set("resources.vitals.prayersChrome",!c.vitals.prayersHidden.get());
  eligible.set("resources.vitals.partyChrome",!c.vitals.partyHidden.get());
  labels.set("global.auraTimers","Timers");
  labels.set("resources.vitals.chrome","Health");
  labels.set("resources.vitals.manaChrome","Mana");
  labels.set("resources.vitals.rageChrome","Rage");
  labels.set("resources.vitals.xpChrome","XP");
  labels.set("resources.vitals.prayersChrome","Prayers");
  labels.set("resources.vitals.partyChrome","Party");
  labels.set("resources.castBar.chrome","Cast Bar");
  labels.set("global.spark","Spark Cube");
  labels.set("global.launcherF6","MENU"); labels.set("global.launcherF7","Quick Menu");
  for(a in c.auras.auras) {
   var id="aura:"+a.id;
   var group=c.auras.groupOf(a);
   if(group!=null) skip.set(id,true);
   labels.set(id,a.displayLabel());
   if(c.auras.enabled.get() && a.visual.get() && a.enabled.get()) eligible.set(group==null?id:"auraGroup:"+group.id,true);
  }
  for(g in c.auras.groups) labels.set("auraGroup:"+g.id,g.name);
  for(b in c.extraBarsPrototype.model.bars) labels.set("global.extraBar:"+b.id,b.name);
  for(b in c.barter.config.bars) labels.set("barter.chromes."+b.id,b.name);
  for(s in c.stacks.views) labels.set("stacks:"+s.config.id,s.config.name);
  for(m in c.chaincast.modules.all) labels.set("resources.chaincast.modules."+m.key,m.name);
  for(b in bindings) {
   if(skip.exists(b.id)) continue;
   var name=labels.exists(b.id)?labels.get(b.id):b.chrome.lastCaptionText;
   if(name==null || name=="") name=StringTools.replace(StringTools.replace(StringTools.replace(b.id,"resources.",""),"global.",""),".chrome","");
   var d=new HudDraft(b,name,visible.indexOf(b.chrome)>=0,eligible.get(b.id)==true);
   drafts.push(d); boxes.push(d.box);
  }
 }
 function select(d:HudDraft,add:Bool):Void {
  if(!add) { for(v in selected) v.box.selected=false; selected.resize(0); }
  if(d==null) return;
  d.box.shown=true;
  d.box.selected=!d.box.selected;
  if(d.box.selected) selected.push(d); else selected.remove(d);
 }
 static function state(d:HudDraft):DraftState return {item:d,x:d.box.x,y:d.box.y,expand:d.expand};
 function remember(label:String):Void history.push(label,[for(d in selected) state(d)]);
 function restore(redo:Bool):Void {
  var step=redo?history.peekRedo():history.peek();
  if(step==null) return;
  var current=[for(s in step.data) state(s.item)];
  var saved=redo?history.redo(current):history.undo(current);
  select(null,false);
  for(s in saved) {
   s.item.box.x=s.x; s.item.box.y=s.y; s.item.expand=s.expand;
   select(s.item,true);
  }
 }
 function toolbar():Void {
  if(ImGui.button(Localization.label("Apply##arr_apply"))) apply=true;
  ImGui.sameLine();
  if(ImGui.button(Localization.label("Cancel##arr_cancel"))) open.set(false);
  ImGui.sameLine();
  ImGui.checkbox(Localization.label("Grid##arr_grid"),grid);
  ImGui.sameLine();
  ImGui.checkbox(Localization.label("Snap##arr_snap"),magnet);
  ImGui.sameLine();
  if(ImGui.button(Localization.label("Align##arr_align"))) ImGui.openPopup("##arr_actions");
  if(ImGui.beginPopup("##arr_actions")) {
   for(axis in 0...2) for(i in 0...4) {
    var name=(axis==0?["Left","Center X","Right","Distribute horizontally"]:["Top","Center Y","Bottom","Distribute vertically"])[i];
    if(ImGui.menuItem(Localization.label(name),null,false,selected.length>=(i==3?3:2))) {
     remember(name);
     HudPlacement.align([for(d in selected) d.box],axis==0,i);
    }
   }
   ImGui.endPopup();
  }
  ImGui.sameLine();
  nativeGuide.toggle();
  if(nativeGuide.empty()) ImGui.textDisabled(Localization.text("Waiting for native HUD bounds"));
  ImGui.setNextItemWidth(214);
  if(ImGui.beginCombo("##arr_pick",selected.length==1?selected[0].label:Localization.text("Find widget"))) {
   for(d in drafts) {
    var title=d.label+(d.ghost?" (preview)":"");
    if(ImGui.selectable(title+"###arr_"+d.binding.id,d.box.selected)) select(d,ctrl());
   }
   ImGui.endCombo();
  }
  ImGui.sameLine();
  ImGui.text(Std.string(selected.length)+" selected");
  ImGui.sameLine();
  if(ImGui.smallButton(Localization.label("Center##arr_center")) && selected.length>0) {
   remember("Center");
   var bounds=HudPlacement.bounds([for(d in selected) d.box]);
   for(d in selected) { d.box.x+=(width-bounds.w)/2-bounds.x; d.box.y+=(height-bounds.h)/2-bounds.y; }
  }
  if(selected.length==1 && selected[0].binding.chrome.isCollapsed() && !selected[0].expand) {
   ImGui.sameLine();
   if(ImGui.smallButton(Localization.label("Expand##arr_expand"))) { remember("Expand"); selected[0].expand=true; }
  }
  for(redo in [false,true]) {
   if(redo) ImGui.sameLine();
   ImGui.beginDisabled(redo?!history.canRedo():!history.canUndo());
   var hit=ImGui.smallButton(Localization.label(redo?"Redo##arr_redo":"Undo##arr_undo"));
   ImGui.endDisabled();
   if(hit) restore(redo);
  }
  ImGui.sameLine(0,12);
  ImGui.textDisabled(Localization.text("Ctrl-click to add. Alt bypasses snap."));
 }
 static function ctrl():Bool return ImGui.isKeyDown(ImGuiKey.LeftCtrl) || ImGui.isKeyDown(ImGuiKey.RightCtrl);
 public function draw():Bool {
  if(width!=HudChrome.viewportWidth || height!=HudChrome.viewportHeight || !CursorCaptureFix.cursorFree) return true;
  var ox=HudChrome.originX,oy=HudChrome.originY;
  if(first) ImGui.setNextWindowPos(ImGui.vec2(ox+Math.max(0,width/2-225),oy+16),ImGuiCond.Always);
  var shown=ImGui.begin(Localization.label("Arrange HUD###sf_arrange"),open,ImGuiWindowFlags.AlwaysAutoResize | ImGuiWindowFlags.NoCollapse | HudChrome.HUD_BASE);
  var failure:Dynamic=null;
  try {
   if(shown) {
    UiChrome.subHeader(selected.length==0?Localization.text("Widget placement"):selected[0].label);
    toolbar();
   }
   blocked=first || ImGui.isWindowHovered() || ImGui.isAnyItemActive() || ImGui.isAnyItemHovered()
    || ImGui.isPopupOpen("",imgui.Enums.ImGuiPopupFlags.AnyPopup);
  } catch(e:Dynamic) failure=e;
  ImGui.end();
  if(failure!=null) throw failure;
  first=false;
  if(!open.get() || ImGui.isKeyPressed(ImGuiKey.Escape,false)) return true;
  if(apply) {
   if(!HudEditing.applyDraft([for(d in drafts) if(d.expand || d.box.x!=d.x || d.box.y!=d.y) d])) return true;
   if(grid.get()!=AlignmentGrid.enabled.get() || magnet.get()!=AlignmentGrid.snap.get()) {
    AlignmentGrid.enabled.set(grid.get()); AlignmentGrid.snap.set(magnet.get());
    SettingsStore.markPresentationDirty();
   }
   return true;
  }
  var mouse=ImGui.getMousePos();
  var mx=mouse.x-ox,my=mouse.y-oy;
  var hit:HudDraft=null;
  if(!blocked) for(d in drafts) if(d.box.shown && d.box.contains(mx,my)) {
   if(hit==null || d.box.selected || (!hit.box.selected && d.box.w*d.box.h<=hit.box.w*hit.box.h)) hit=d;
  }
  if(!blocked && ImGui.isMouseClicked(0)) {
   var add=ctrl();
   if(hit==null || !hit.box.selected || add) select(hit,add);
   if(hit!=null && hit.box.selected) {
    moved=false;
    moving=HudPlacement.bounds([for(d in selected) d.box]);
    grabX=mx-moving.x; grabY=my-moving.y;
    for(d in selected) { d.grabX=d.box.x-moving.x; d.grabY=d.box.y-moving.y; }
   }
  }
  if(!ImGui.isMouseDown(0)) moving=null;
  if(moving!=null && ImGui.isMouseDragging(0,3)) {
   if(!moved) { remember("Move"); moved=true; }
   moving.x=mx-grabX; moving.y=my-grabY;
   HudEditing.snap(moving,boxes);
   for(d in selected) { d.box.x=moving.x+d.grabX; d.box.y=moving.y+d.grabY; }
  }
  var dl=ImGui.getBackgroundDrawList();
  nativeGuide.paint(dl,ox,oy);
  var accent=ImGui.colorConvertFloat4ToU32(ThemePalette.current().accent);
  for(layer in 0...2) for(d in drafts) {
   var b=d.box;
   if(!b.shown || (b.selected || d==hit)!=(layer==1)) continue;
   var x=ox+b.x,y=oy+b.y;
   var start=ImGui.vec2(x,y),end=ImGui.vec2(x+b.w,y+b.h);
   var col=layer==1?accent:d.ghost?0xBBDEBE92:0xEEDDE6EE;
   ImGui.ImDrawList_AddRectFilled(dl,start,end,b.selected?0x99475069:0x701B1510,3);
   ImGui.ImDrawList_AddRect(dl,start,end,col,3,layer+1);
   var label=d.label;
   if(moving!=null && b.selected) label+="  "+Math.round(b.x)+", "+Math.round(b.y);
   var size=ImGui.calcTextSize(label);
   var tx=Math.max(ox,Math.min(x,ox+width-size.x-8)),ty=Math.max(oy,y-size.y-5);
   if(layer==1 || size.x+8<=b.w) {
    ImGui.ImDrawList_AddRectFilled(dl,ImGui.vec2(tx,ty),ImGui.vec2(tx+size.x+8,ty+size.y+4),0xE6211914,2);
    ImGui.ImDrawList_AddText_Vec2(dl,ImGui.vec2(tx+4,ty+2),col,label);
   }
   for(i in 0...3) ImGui.ImDrawList_AddCircleFilled(dl,ImGui.vec2(x+4+i*4,y+5),1.2,col,8);
  }
  return false;
 }
}
