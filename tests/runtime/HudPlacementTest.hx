import solarflare.ui.HudPlacement;
import solarflare.ui.HudPlacement.HudSnapAxis;

class HudPlacementTest {
 static var checks=0;
 static function eq(actual:Float,expected:Float,label:String):Void {
  checks++;
  if(!Math.isFinite(actual) || Math.abs(actual-expected)>0.001) throw label+" expected "+expected+", got "+actual;
 }
 static function main() {
  var axis=new HudSnapAxis();
  axis.begin(6,24,1000); axis.screen(); eq(axis.result(),0,"six-pixel threshold");
  axis.begin(7,24,1000); axis.screen(); eq(axis.result(),7,"outside threshold");
  if(axis.guide!=null) throw "stale guide";
  axis.begin(484,24,1000); axis.screen(); eq(axis.result(),488,"center");
  axis.begin(973,24,1000); axis.screen(); eq(axis.result(),976,"right edge");
  axis.begin(127,24,1000); axis.peer(150,70); eq(axis.result(),126,"adjacent edges");
  axis.begin(176,24,1000); axis.peer(150,70); eq(axis.result(),173,"peer centers");
  axis.begin(98,24,1000); axis.peer(103,70); axis.peer(99,70); eq(axis.result(),99,"closest peer");
  axis.begin(200,20,1010); axis.grid(50); eq(axis.result(),205,"grid relative to center");
  axis.begin(202,20,1010); axis.peer(199,70); axis.grid(50); eq(axis.result(),199,"peer wins a tie");
  axis.begin(-50,24,1000); eq(axis.result(),0,"clamp negative");
  axis.begin(58,1100,1000); eq(axis.result(),0,"oversized");
  var a=new HudPlacement(10,20,20,40);
  var b=new HudPlacement(124,37,16,12);
  var c=new HudPlacement(45,40,30,50);
  var set=[b,c,a];
  var box=HudPlacement.bounds(set);
  eq(box.w,130,"group width"); eq(box.h,70,"group height");
  HudPlacement.align(set,true,3);
  eq(c.x-a.x-a.w,b.x-c.x-c.w,"equal horizontal gaps");
  eq(a.x,10,"first edge"); eq(b.x+b.w,140,"last edge");
  HudPlacement.align(set,false,2); eq(b.y+b.h,90,"bottom");
  HudPlacement.align(set,true,1); eq(c.x+c.w/2,75,"horizontal center");
  HudPlacement.align(set,false,0); eq(a.y,c.y,"top");
  if(!a.contains(a.x,a.y) || a.contains(a.x+a.w,a.y)) throw "hit area";
  var nativeBox=HudPlacement.fromBounds(-8,24,132,1130,1920,1080);
  eq(nativeBox.x,0,"clip native left"); eq(nativeBox.w,132,"clip native width");
  eq(nativeBox.h,1056,"clip native bottom");
  if(HudPlacement.fromBounds(0,0,1920,1080,1920,1080)!=null ||
     HudPlacement.fromBounds(0,0,0,0,1920,1080)!=null ||
     HudPlacement.fromBounds(0,0,Math.NaN,32,1920,1080)!=null ||
     HudPlacement.fromBounds(1923,5,1976,100,1920,1080)!=null) throw "invalid native bounds";
  trace(checks+" placement checks passed");
 }
}
