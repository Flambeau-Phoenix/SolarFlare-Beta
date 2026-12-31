package solarflare.resourcetracker;

import solarflare.FieldWalk;
import solarflare.preview.VitalsRenderer.VitalSnap;
import solarflare.runtime.NativeTypes;
import solarflare.ui.VitalsConfig;

/** Observation owns all native reads. No player or hero handles survive a poll. */
class GroupVitals {
	public static var xpValid = false;
	public static var ratio = 0.0;
	public static var level = 0;
	public static var count = 0;
	public static final names:Array<String> = [];
	public static final health:Array<VitalSnap> = [];
	static var owner = -1;
	static var nextXp = 0.0;
	static var nextParty = 0.0;
	static var nextLobby = 0.0;
	static final ids:Array<String> = [];
	static final lobbyIds:Array<String> = [];
	static final lobbyNames:Array<String> = [];
	static inline var LIMIT = 8;

	public static function observe(app:GameApp, v:VitalsConfig, now:Float):Void {
		if (v == null) return;
		var xp = !v.xpHidden.get();
		var party = !v.partyHidden.get();
		if (!xp && !party) {
			count = 0;
			xpValid = false;
			nextXp = nextParty = nextLobby = 0;
			return;
		}
		if (owner != HealthCache.statusOwnerGen || HealthCache.localHero == null) {
			owner = HealthCache.statusOwnerGen;
			count = 0;
			xpValid = false;
			nextXp = nextParty = nextLobby = 0;
		}
		if (!xp) { xpValid = false; nextXp = 0; }
		if (!party) { count = 0; nextParty = nextLobby = 0; }
		if (HealthCache.localHero == null || ((!xp || now < nextXp) && (!party || now < nextParty))) return;
		try {
			if (app.get_isLoading() || app.hero != HealthCache.localHero) {
				count = 0;
				xpValid = false;
				return;
			}
			if (xp && now >= nextXp) {
				nextXp = now + 0.25;
				xpValid = false;
				try {
					if (HealthCache.isHeroObject(HealthCache.localHero)) {
						var hero:ent.Hero = cast HealthCache.localHero;
						level = hero.get_level();
						ratio = hero.getExpToNextLevelRatio();
						xpValid = level >= 0 && Math.isFinite(ratio) && ratio >= 0 && ratio <= 1;
					}
				} catch (_:Dynamic) {}
			}
			if (party && now >= nextParty) {
				nextParty = now + 0.1;
				count = 0;
				try sampleParty(app, now) catch (_:Dynamic) {}
			}
		} catch (_:Dynamic) {
			count = 0;
			xpValid = false;
		}
	}

	// Match ui.hud.GroupBar: the in-world roster belongs to the local hero.
	// Lobby members may have no replicated hero in this zone.
	static function sampleParty(app:GameApp, now:Float):Void {
		var local = app.hero;
		if (!HealthCache.isHeroObject(local)) return;
		var me = local.player;
		if (!NativeTypes.is(me, "st.Player")) me = app.me;
		if (!NativeTypes.is(me, "st.Player")) return;
		var self = clean(me.uid, 128);
		try {
			var group = me.group;
			if (NativeTypes.is(group, "st.Group")) {
				var players = group.players;
				var n = Std.int(Math.min(LIMIT, FieldWalk.arrayLen(players)));
				for (i in 0...n) try {
					var raw = FieldWalk.arrayAt(players, i);
					if (!NativeTypes.is(raw, "st.Player") || raw == me) continue;
					var player:st.Player = cast raw;
					addPlayer(player, player.hero, local, self);
				} catch (_:Dynamic) {}
			}
		} catch (_:Dynamic) {}

		// Native banners can already be populated while group replication catches up.
		if (count == 0) try {
			var gui = app.gui;
			var hud = gui == null ? null : gui.get_hud();
			var bar = hud == null ? null : hud.groupBar;
			var banners = bar == null ? null : bar.banners;
			var n = Std.int(Math.min(LIMIT, FieldWalk.arrayLen(banners)));
			for (i in 0...n) try {
				var raw = FieldWalk.arrayAt(banners, i);
				if (!NativeTypes.is(raw, "ui.hud.UnitBanner")) continue;
				var banner:ui.hud.UnitBanner = cast raw;
				var hero = banner.get_hero();
				if (HealthCache.isHeroObject(hero) && hero != local)
					addPlayer(hero.player, hero, local, self);
			} catch (_:Dynamic) {}
		} catch (_:Dynamic) {}

		if (self == "") return;
		if (now >= nextLobby) {
			nextLobby = now + 0.5;
			lobbyIds.resize(0);
			lobbyNames.resize(0);
			try {
				var lobby = lib.Lobby.inst;
				var mp = lobby == null ? null : lobby.mpLobby;
				var members = mp == null ? null : FieldWalk.callLive(mp, "getMembers");
				var n = Std.int(Math.min(LIMIT, FieldWalk.arrayLen(members)));
				for (i in 0...n) {
					var raw = FieldWalk.arrayAt(members, i);
					if (!NativeTypes.is(raw, "mpman.User")) continue;
					var user:mpman.User = cast raw;
					var uid = clean(user.id, 128);
					if (uid == "" || uid == self) continue;
					var name = clean(user.name, 80);
					lobbyIds.push(uid);
					lobbyNames.push(name);
				}
			} catch (_:Dynamic) {}
		}
		for (i in 0...lobbyIds.length) addRow(lobbyIds[i], lobbyNames[i]);
	}

	static inline function clean(value:String, length:Int):String {
		return solarflare.lfg.Config.clean(value, length);
	}

	static function addRow(uid:String, name:String):VitalSnap {
		if (count >= LIMIT) return null;
		for (i in 0...count) if (ids[i] == uid) return null;
		ids[count] = uid;
		names[count] = name == null || name.length == 0 ? "Party member" : name;
		if (health.length <= count) health.push(new VitalSnap());
		var snap = health[count++];
		snap.valid = snap.deadKnown = snap.dead = snap.tapped = false;
		snap.shield = snap.current = snap.ratio = 0;
		snap.max = 1;
		return snap;
	}

	static function addPlayer(player:st.Player, hero:ent.Hero, local:ent.Hero, self:String):Void {
		if (hero == local || !NativeTypes.is(player, "st.Player")) return;
		var uid = clean(player.uid, 128);
		if (uid == "" || uid == self) return;
		var name = "";
		try name = clean(player.getName(), 80) catch (_:Dynamic) {}
		if (name == "") try name = clean(player.name, 80) catch (_:Dynamic) {}
		var snap = addRow(uid, name);
		if (snap == null || !HealthCache.isHeroObject(hero)) return;
		var hp = hero.get_health();
		var max = hero.get_maxHealth();
		if (!Math.isFinite(hp) || !Math.isFinite(max) || max <= 0) return;
		snap.current = Math.max(0, hp);
		snap.max = max;
		snap.ratio = Math.min(1, snap.current / max);
		snap.valid = true;
		var go:ent.GameObject = cast hero;
		snap.dead = go.isDead();
		snap.deadKnown = true;
		var shield = hero.getShield();
		if (Math.isFinite(shield) && shield > 0) snap.shield = shield;
	}
}
