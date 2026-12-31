package solarflare.runtime;
class NativeTypes {
	public static function is(v:Dynamic, name:String):Bool return v != null && Type.getClassName(Type.getClass(v)) == name;
}
