package solarflare.ui;
import imgui.ref.BoolRef;
class PrimitiveRef {
 var value:Float;
 public function new(v:Float) value=v;
 public function set(v:Float):Void value=v;
 public function get():Float return value;
}
class HudChrome {
 public var locked=new BoolRef(false);
 public var transparent=new BoolRef(false);
 public var collapsed=new BoolRef(false);
 public var showGrip=new BoolRef(false);
 public var x:PrimitiveRef;
 public var y:PrimitiveRef;
 public var hudLayoutVersion:Int=0;
 public var posDirty:Bool=false;
 public var expandSizeDirty:Bool=false;
 public var referenceWidth:Float=1920; public var referenceHeight:Float=1080;
 public static var viewportWidth:Float=1920; public static var viewportHeight:Float=1080;
 public function restoreReference(data:Dynamic):Void {
  var w:Dynamic=data==null ? null : Reflect.field(data,"referenceWidth");
  var h:Dynamic=data==null ? null : Reflect.field(data,"referenceHeight");
  referenceWidth=HudLayoutModel.finite(w) && w>=320 && w<=32768 ? w : 0;
  referenceHeight=HudLayoutModel.finite(h) && h>=240 && h<=32768 ? h : 0;
  posDirty=true;
 }
 public function new(x:Float,y:Float) { this.x=new PrimitiveRef(x); this.y=new PrimitiveRef(y); }
}
