package solarflare;
class FieldWalk {
	public static function arrayLen(a:Dynamic, fallback = 0):Int return a == null ? fallback : (a : Array<Dynamic>).length;
	public static function arrayAt(a:Dynamic, i:Int):Dynamic return (a : Array<Dynamic>)[i];
	public static function callLive(o:Dynamic, name:String):Dynamic return Reflect.callMethod(o, Reflect.field(o, name), []);
}
