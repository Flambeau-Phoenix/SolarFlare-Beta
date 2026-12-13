package solarflare.lightsaber;

import solarflare.combatlog.CombatLogCache;
import solarflare.combatlog.CombatLogLine;

/** Select frozen damage events without reading live engine objects from the meter. */
class LightsaberHitFilter {
	public static function acceptsLocal(line:CombatLogLine):Bool {
		return line != null && line.localPacket();
	}
	public static function acceptsParty(line:CombatLogLine):Bool {
		return acceptsLocal(line);
	}
	public static function acceptsRift(line:CombatLogLine):Bool {
		return acceptsLocal(line) && line.inRift;
	}
}
