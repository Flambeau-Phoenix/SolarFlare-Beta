package solarflare.ui;

/** Shared timing for native widgets and the independent SolarFlare overlay group. */
class HudFade {
 public static inline var DELAY=1.0;
 public static inline var DURATION=0.5;
 public static inline var DIMMED=0.15;
 public static inline function factor(now:Float,start:Float,dim:Bool):Float {
  if(start<0 || now<=start) return 1;
  return 1-(1-(dim ? DIMMED : 0.0))*Math.min(1,(now-start)/DURATION);
 }

 public static var start(default,null):Float=-1;
 public static function observe(enabled:Bool,outOfCombat:Bool,now:Float):Void {
  if(!enabled || !outOfCombat) start=-1;
  else if(start<0 || now+DELAY<start) start=now+DELAY;
 }

 // Non-unit only inside the gameplay HUD draw scope.
 public static var alpha:Float=1;
 public static inline function color(col:Int):Int {
  if(alpha>=1) return col;
  return (col & 0xFFFFFF) | (Math.round((col >>> 24)*alpha)<<24);
 }
}
