package imgui;
/** UI binding boundary: these tests exercise the production persistence model. */
class ImGui {
 public static function text(s:String):Void {}
 public static function textWrapped(s:String):Void {}
 public static function textDisabled(s:String):Void {}
 public static function vec2(x:Float,y:Float):Dynamic return {x:x,y:y};
}
