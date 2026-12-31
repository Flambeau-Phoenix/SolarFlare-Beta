package solarflare;

#if macro
import haxe.macro.Context;

/** Strip indentation at compile time. JSON strings can only contain escaped line breaks. */
class CompactResource {
	public static function embed(name:String):Void {
		var path = Context.resolvePath("assets/cdb/" + name + ".json");
		Context.registerModuleDependency("solarflare.CompactResource", path);
		var source = sys.io.File.getContent(path);
		var compact = ~/[\r\n]+[ \t]*/g.replace(source, "");
		Context.addResource(name, haxe.io.Bytes.ofString(compact));
	}
}
#end
