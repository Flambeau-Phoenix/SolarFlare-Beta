class HlxRuntime {
 public static function setField(node:Dynamic,name:String,value:Dynamic):Void Reflect.setField(node,name,value);
 public static var resolvedCalls=0;
 public static function resolveType(name:String):hl.Bytes return new hl.Bytes(16);
 public static function resolveMember(type:hl.Bytes,name:String):hlx.runtime.ResolvedMember return {name:name};
 public static function resolveField(node:Dynamic,name:String):Dynamic return node==null ? null : Reflect.field(node,name);
 public static function callResolved(member:hlx.runtime.ResolvedMember,args:Array<Dynamic>):Dynamic {
  resolvedCalls++;
  if(member.name=="set_visible" && args.length==2) {
   Reflect.setField(args[0],"visible",args[1]); return args[1];
  }
  // Test boundary must never dispatch an ArrayObj receiver method on a NativeArray payload.
  throw "Unexpected fallback call: "+member.name;
 }
}
