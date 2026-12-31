package solarflare.lfg;
class Config {
	public static function clean(v:String, n:Int):String return v == null ? "" : StringTools.trim(v).substr(0, n);
}
