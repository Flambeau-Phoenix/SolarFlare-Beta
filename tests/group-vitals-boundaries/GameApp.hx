class GameApp {
	public var hero:ent.Hero;
	public var me:st.Player;
	public var gui:Dynamic;
	public var loading = false;
	public function new() {}
	public function get_isLoading():Bool return loading;
}
