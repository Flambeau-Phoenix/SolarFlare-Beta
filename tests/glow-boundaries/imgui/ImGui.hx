package imgui;

/** Record the packed colors received at the draw-list boundary without loading SFImGui. */
class ImGui {
 public static var borders:Array<Int>=[];
 public static var sparks:Array<Int>=[];
 public static function vec2(x:Float,y:Float):Dynamic return {x:x,y:y};
 public static function ImDrawList_AddRect(dl:Dynamic,a:Dynamic,b:Dynamic,c:Int,r:Float,w:Float,flags:Int=0):Void borders.push(c);
 public static function ImDrawList_AddLine(dl:Dynamic,a:Dynamic,b:Dynamic,c:Int,w:Float):Void sparks.push(c);
 public static function getTime():Float return 0;
 public static function vec4(x:Float,y:Float,z:Float,w:Float):Dynamic throw "Unexpected vec4";
 public static function colorConvertU32ToFloat4(c:Int):Dynamic throw "Unexpected conversion";
 public static function colorConvertFloat4ToU32(c:Dynamic):Int throw "Unexpected conversion";
 public static function ImDrawList_AddCircleFilled(args:haxe.Rest<Dynamic>):Void throw "Unexpected circle";
 public static function ImDrawList_AddRectFilled(args:haxe.Rest<Dynamic>):Void throw "Unexpected fill";
 public static function ImDrawList_AddRectFilledMultiColor(args:haxe.Rest<Dynamic>):Void throw "Unexpected gradient";
 public static function ImDrawList_AddText_Vec2(args:haxe.Rest<Dynamic>):Void throw "Unexpected text";
}
