package solarflare.ui;
class VitalsConfig {
	public var xpHidden = new Flag(true);
	public var partyHidden = new Flag(false);
	public function new() {}
}
class Flag {
	var v:Bool;
	public function new(v:Bool) this.v = v;
	public function get():Bool return v;
	public function set(n:Bool):Void v = n;
}
