package lib;
class Lobby {
	public static var inst:Lobby;
	public var mpLobby:Dynamic;
	public function new(users:Array<mpman.User>) mpLobby = {getMembers: () -> users};
}
