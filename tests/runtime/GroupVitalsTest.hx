import solarflare.HealthCache;
import solarflare.resourcetracker.GroupVitals;
import solarflare.ui.VitalsConfig;

class GroupVitalsTest {
	static var checks = 0;
	static var now = 1.0;
	static var app = new GameApp();
	static var cfg = new VitalsConfig();
	static function check(ok:Bool, label:String):Void { checks++; if (!ok) throw label; }
	static function poll():Int { now += 1; GroupVitals.observe(app, cfg, now); return GroupVitals.count; }

	static function main():Void {
		var me = new st.Player("me", "Local");
		var hero = new ent.Hero(me);
		app.me = me; app.hero = hero; HealthCache.localHero = hero;
		check(poll() == 0, "No group shows nothing");

		var group = new st.Group(); group.players = [me]; me.group = group;
		app.gui = {get_hud: () -> {groupBar: {banners: [new ui.hud.UnitBanner(hero)]}}};
		lib.Lobby.inst = new lib.Lobby([new mpman.User("me", "Local")]);
		check(poll() == 0, "Solo group, banner and lobby show nothing");

		var ally = new st.Player("ally", "Ally"); var allyHero = new ent.Hero(ally);
		group.players.push(ally);
		check(poll() == 1 && GroupVitals.names[0] == "Ally", "Teammate appears without the local player");
		check(GroupVitals.health[0].valid && GroupVitals.health[0].ratio == .5, "Teammate health");

		lib.Lobby.inst = new lib.Lobby([new mpman.User("me", "Local"), new mpman.User("ally", "Ally"), new mpman.User("far", "Far")]);
		check(poll() == 2 && GroupVitals.names[1] == "Far", "Lobby merges by ID");
		check(!GroupVitals.health[1].valid, "Distant teammate has no health");

		allyHero.maxHp = 0;
		check(poll() == 2 && !GroupVitals.health[0].valid, "Bad health keeps the row");
		allyHero.maxHp = 100; allyHero.dead = true;
		poll(); check(GroupVitals.health[0].dead, "Dead teammate");
		ally.hero = null;
		check(poll() == 2 && !GroupVitals.health[0].dead, "Unloaded hero clears old health");

		app.loading = true; check(poll() == 0, "Loading hides rows");
		app.loading = false; check(poll() == 2, "Rows return after a zone change");

		group.players = [me]; lib.Lobby.inst = null;
		check(poll() == 0, "Leaving clears stale lobby rows");

		new ent.Hero(ally); me.group = null;
		app.gui = {get_hud: () -> {groupBar: {banners: [new ui.hud.UnitBanner(hero), new ui.hud.UnitBanner(ally.hero)]}}};
		check(poll() == 1 && GroupVitals.names[0] == "Ally", "Banner fallback");
		cfg.partyHidden.set(true); check(poll() == 0, "Hidden setting");
		trace('Group vitals: $checks checks passed');
	}
}
