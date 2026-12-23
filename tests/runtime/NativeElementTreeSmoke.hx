import solarflare.ui.NativeElementController;
import solarflare.ui.NativeVisibilityEngine;
import solarflare.ui.NativeHideConfig;
import solarflare.ui.NativeHideElement;

private class Hud extends ui.UIElement {
 public var menuBar:ui.UIElement;
 public var compass:ui.UIElement;
 public var chat:ui.UIElement;
 public var groupBar:ui.UIElement;
 public var bossesInfo:ui.UIElement;
 public var oxygen:ui.UIElement;
 public var combatMeter:ui.UIElement;
 public var feed:ui.UIElement;
 public function new() super();
}
class NativeElementTreeSmoke {
 static var checks=0;
 static function check(ok:Bool,label:String):Void { checks++; if(!ok) throw label; }
 static function row(cfg:NativeHideConfig,id:String):NativeHideElement {
  for(e in cfg.elements) if(e.id==id) return e; throw id;
 }
 static function main():Void {
  var cfg=new NativeHideConfig(); cfg.hideBottomBar.set(false);
  var controller=new NativeElementController(new NativeVisibilityEngine());
  var hud=new Hud(); var bottom=new ui.UIElement(hud); var bar=new ui.UIElement(bottom);
  var wheel=new ui.hud.ConsumableWheel(bar); var skills=new ui.hud.SkillBar(bar);
  var vehicle=new ui.hud.VehicleSkillBar(bar);
  var base=new ui.hud.BaseSkillsBar(bar);
  new ui.hud.ExpBar(bar); new ui.hud.CastingInfo(hud);
  var center=new ui.UIElement(bar); var statuses=new ui.UIElement(center);
  var buffs=new ui.hud.StatusBar(statuses); var debuffs=new ui.hud.StatusBar(statuses);
  var resources=new ui.UIElement(center);
  var health=new ui.comp.HealthBar(resources); var mana=new ui.comp.RessourceHeroBar(resources);
  var safeZone=new ui.UIElement(hud); hud.menuBar=new ui.UIElement(hud); hud.compass=new ui.UIElement(safeZone);
  hud.chat=new ui.UIElement(safeZone); hud.groupBar=new ui.UIElement(safeZone);
  hud.bossesInfo=new ui.UIElement(safeZone); hud.oxygen=new ui.UIElement(safeZone);
  hud.combatMeter=new ui.UIElement(safeZone); hud.feed=new ui.UIElement(safeZone);
  for(e in cfg.elements) e.hidden.set(true);
  controller.apply(hud,bar,null,cfg,0);
  check(!wheel.visible && row(cfg,"consumables").state==NativeHideElement.STATE_HIDDEN,"2x2 wheel discovered through real HashLink child arrays");
  check(!skills.visible,"Keyboard skill section hidden");
  check(!buffs.visible && !debuffs.visible,"Both nested status bars hidden");
  check(!health.visible && !mana.visible,"Nested health and resource sections hidden");
  for(e in cfg.elements) check(e.state==NativeHideElement.STATE_HIDDEN,e.id+" reached a real attached fixture");
  cfg.showAll(); controller.apply(hud,bar,null,cfg,0.1);
  check(wheel.visible && skills.visible && buffs.visible && health.visible && hud.compass.visible,"Showing sections releases production ownership");
  row(cfg,"baseActions").hidden.set(true); controller.apply(hud,bar,null,cfg,0.11);
  check(!base.visible && skills.visible && wheel.visible,"Basic actions hide independently of weapon skills and consumables");
  row(cfg,"baseActions").hidden.set(false); row(cfg,"skills").hidden.set(true);
  controller.apply(hud,bar,null,cfg,0.12);
  check(base.visible && !skills.visible && vehicle.visible,"Weapon skills do not hide basic actions or vehicle subclasses");
  row(cfg,"baseActions").hidden.set(true);
  controller.apply(hud,bar,null,cfg,0.121,false,true);
  controller.reassert(hud);
  check(base.visible && skills.visible && vehicle.visible,"Vehicle mode releases actions through the late pass");
  controller.apply(hud,bar,null,cfg,0.122);
  check(!base.visible && !skills.visible && vehicle.visible,"Dismount reapplies preferences");
  row(cfg,"baseActions").hidden.set(false);
  row(cfg,"skills").hidden.set(false); row(cfg,"chat").hidden.set(true);
  controller.apply(hud,bar,null,cfg,0.13);
  hud.chat.visible=true; controller.reassertChat(hud);
  check(!hud.chat.visible,"Late pass reverses a native chat re-show through the real setter");
  var oldChat=hud.chat; var replacement=new ui.UIElement(safeZone); hud.chat=replacement;
  oldChat.visible=true; controller.reassertChat(hud);
  check(oldChat.visible && replacement.visible,"Late pass never mutates a replaced chat");
  controller.apply(hud,bar,null,cfg,0.14); check(!replacement.visible,"Observation reacquires replaced chat");
  row(cfg,"chat").hidden.set(false); replacement.visible=true; controller.reassertChat(hud);
  check(replacement.visible,"Preference release disables late hiding immediately");
  controller.apply(hud,bar,null,cfg,0.15);
  row(cfg,"chat").hidden.set(true); controller.apply(hud,bar,null,cfg,0.16);
  replacement.parent=null; replacement.visible=true; controller.reassertChat(hud);
  check(replacement.visible,"Detached chat is never written by the late pass");
  cfg.showAll(); controller.apply(hud,bar,null,cfg,0.17);
  var pad=new ui.UIElement(bottom); var padWheel=new ui.hud.ConsumableWheelPad(pad); var padSkills=new ui.hud.SkillBarPad(pad);
  bar.parent=null; row(cfg,"consumables").hidden.set(true); row(cfg,"skills").hidden.set(true);
  controller.apply(hud,null,pad,cfg,0.2);
  check(!padWheel.visible && !padSkills.visible,"Input-mode change rediscovers controller sections");
  check(wheel.visible && skills.visible,"Detached keyboard sections are left alone");
  cfg.hideBottomBar.set(true); controller.apply(hud,null,pad,cfg,0.3);
  check(row(cfg,"consumables").state==NativeHideElement.STATE_COVERED,"Whole bar precedence is retained");
  cfg.showAll(); controller.apply(hud,null,pad,cfg,0.4);
  check(padWheel.visible && padSkills.visible,"Restore all releases controller sections");
  cfg.dimInstead.set(true);
  row(cfg,"skills").fade.set(true);
  controller.apply(hud,null,pad,cfg,1,true);
  controller.reassert(hud,2.5);
  check(Math.abs(padSkills.alpha-0.15)<0.00001 && padWheel.alpha==1,"Controller skills fade independently");
  cfg.dimInstead.set(false);
  controller.apply(hud,null,pad,cfg,3,true);
  check(!padSkills.visible && padWheel.visible,"Controller skill bar can disappear independently");
  controller.clear(true);
  check(padSkills.visible && padSkills.alpha==1,"Session cleanup restores controller alpha");
  Sys.println("Native element HashLink tree: "+checks+" production-path checks passed");
 }
}
