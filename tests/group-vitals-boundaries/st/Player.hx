package st;
class Player {
	public var uid:String;
	public var name:String;
	public var hero:ent.Hero;
	public var group:Group;
	public function new(uid:String, name:String) { this.uid = uid; this.name = name; }
	public function getName():String return name;
}
