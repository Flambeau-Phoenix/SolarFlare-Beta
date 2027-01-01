package solarflare.ui;

/** Screen-space artwork rectangles. No window padding, mouse APIs or persisted coordinates. */
class HudPlacement {
 public var x:Float;
 public var y:Float;
 public var w:Float;
 public var h:Float;
 public var selected=false;
 public var shown=true;
 public function new(x:Float,y:Float,w:Float,h:Float) {
  this.x=x; this.y=y; this.w=w; this.h=h;
 }
 /** Reject empty/unmeasured nodes and full-screen containers. Clip partially visible HUD elements. */
 public static function fromBounds(left:Float,top:Float,right:Float,bottom:Float,width:Float,height:Float):HudPlacement {
  if(!Math.isFinite(left) || !Math.isFinite(top) || !Math.isFinite(right) || !Math.isFinite(bottom)) return null;
  var x=Math.max(0,left), y=Math.max(0,top);
  var w=Math.min(width,right)-x, h=Math.min(height,bottom)-y;
  if(w<4 || h<4 || w*h>=width*height*0.8) return null;
  return new HudPlacement(x,y,w,h);
 }
 public inline function contains(px:Float,py:Float):Bool return px>=x && px<x+w && py>=y && py<y+h;
 public static function bounds(items:Array<HudPlacement>):HudPlacement {
  var l=items[0].x, t=items[0].y, r=l+items[0].w, b=t+items[0].h;
  for(p in items) { l=Math.min(l,p.x); t=Math.min(t,p.y); r=Math.max(r,p.x+p.w); b=Math.max(b,p.y+p.h); }
  return new HudPlacement(l,t,r-l,b-t);
 }
 public static function align(items:Array<HudPlacement>,horizontal:Bool,mode:Int):Void {
  if(items.length<2) return;
  var box=bounds(items);
  var start=horizontal ? box.x : box.y;
  var span=horizontal ? box.w : box.h;
  var cursor=start, gap=0.;
  if(mode==3) {
   if(items.length<3) return;
   items=items.copy();
   items.sort(function(a,b) return Reflect.compare(horizontal?a.x:a.y,horizontal?b.x:b.y));
   var occupied=0.;
   for(p in items) occupied+=horizontal?p.w:p.h;
   gap=(span-occupied)/(items.length-1);
   if(gap<0) return;
  }
  for(p in items) {
   var length=horizontal?p.w:p.h;
   var value=mode==3 ? cursor : start+(span-length)*mode/2;
   if(horizontal) p.x=value; else p.y=value;
   cursor+=length+gap;
  }
 }
}

/** Reused per-axis solver. Prefer screen and peer guides over grid lines on ties. */
class HudSnapAxis {
 public var guide:Null<Float>;
 public var delta:Float=0;
 var start:Float;
 var length:Float;
 var limit:Float;
 public function new() {}
 public function begin(start:Float,length:Float,limit:Float):Void {
  this.start=start; this.length=length; this.limit=limit;
  guide=null; delta=0;
 }
 inline function candidate(point:Float,target:Float):Void {
  var shift=target-point;
  if(Math.abs(shift)<=6 && (guide==null || Math.abs(shift)<Math.abs(delta))
    && start+shift>=0 && start+shift+length<=limit) {
   guide=target; delta=shift;
  }
 }
 public function screen():Void {
  candidate(start,0); candidate(start+length/2,limit/2); candidate(start+length,limit);
 }
 public function peer(pos:Float,size:Float):Void {
  candidate(start,pos); candidate(start+length,pos);
  candidate(start+length/2,pos+size/2);
  candidate(start,pos+size); candidate(start+length,pos+size);
 }
 public function grid(step:Float):Void {
  if(step<1) return;
  for(i in 0...3) {
   var point=start+i*length/2;
   candidate(point,limit/2+Math.round((point-limit/2)/step)*step);
  }
 }
 public function result():Float return Math.max(0,Math.min(limit-length,start+delta));
}
