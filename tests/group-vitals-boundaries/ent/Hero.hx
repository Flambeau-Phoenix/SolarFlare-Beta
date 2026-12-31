package ent;
class Hero extends GameObject {
	public var player:st.Player;
	public var hp = 50.0;
	public var maxHp = 100.0;
	public function new(p:st.Player) { super(); player = p; p.hero = this; }
	public function get_health():Float return hp;
	public function get_maxHealth():Float return maxHp;
	public function getShield():Float return 0;
	public function get_level():Int return 10;
	public function getExpToNextLevelRatio():Float return .5;
}
