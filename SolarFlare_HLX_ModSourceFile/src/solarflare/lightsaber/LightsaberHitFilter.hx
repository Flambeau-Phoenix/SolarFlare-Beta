package solarflare.lightsaber;

import solarflare.combatlog.CombatLogCache;
import solarflare.combatlog.CombatLogLine;

/** Select frozen damage events without reading live engine objects from the meter. */
class LightsaberHitFilter {
	static function playerHit(line:CombatLogLine):Bool {
		if (line == null || line.kind != CombatLogCache.KIND_HIT || !Math.isFinite(line.amount) || line.amount <= 0)
			return false;
		return line.sourceRole == CombatLogCache.ROLE_YOU || line.sourceRole == CombatLogCache.ROLE_PLAYER;
	}
	public static function acceptsParty(line:CombatLogLine):Bool {
		return playerHit(line) && (line.sourceRole == CombatLogCache.ROLE_YOU || line.sourceInGroup);
	}
	public static function acceptsRift(line:CombatLogLine):Bool {
		return playerHit(line) && line.inRift;
	}
}
