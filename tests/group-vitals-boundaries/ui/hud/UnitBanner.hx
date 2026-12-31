package ui.hud;
class UnitBanner {
	var hero:ent.Hero;
	public function new(h:ent.Hero) hero = h;
	public function get_hero():ent.Hero return hero;
}
