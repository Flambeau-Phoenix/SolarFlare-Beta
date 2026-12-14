package solarflare.aura;

import solarflare.ui.GameIcons;
import solarflare.ui.FeatureProfiles;

/** Observe-only. Walk the loaded profile regardless of trigger, look, or layer visibility. */
class AuraAssetPreload {
	static var owner:Array<AuraDef>;
	static var count = -1;
	static var profile = -1;
	static var revision = -1;
	static var cursor = 0;
	static var layer = -1;
	static var sounds:Array<String> = [];
	static var queued = new Map<String,Bool>();
	static var soundIndex = 0;

	static function cue(stem:String):Void {
		if (stem == null || stem.length == 0 || queued.exists(stem)) return;
		queued.set(stem,true);
		sounds.push(stem);
	}

	public static function observe(cfg:AuraConfig):Void {
		if (cfg == null || cfg.auras == null) return;
		if (owner != cfg.auras || count != cfg.auras.length || profile != FeatureProfiles.statusOwnerGen
			|| revision != GameIcons.preloadRevision) {
			owner = cfg.auras;
			count = owner.length;
			profile = FeatureProfiles.statusOwnerGen;
			revision = GameIcons.preloadRevision;
			cursor = soundIndex = 0;
			layer = -1;
			sounds.resize(0);
			queued.clear();
		}
		// The normal GameIcons pump handles deduplication, decode and GPU upload under its time limit.
		var budget = 64;
		while (cursor < count && budget-- > 0) {
			var a = owner[cursor];
			if (a == null) { cursor++; layer = -1; continue; }
			if (layer < 0) {
				if (!GameIcons.queueAhead(a.iconId) || !GameIcons.queueAhead(a.preferredIconId())) return;
				layer = 0;
			}
			if (a.canvasElements == null || layer >= a.canvasElements.length) {
				cursor++;
				layer = -1;
				continue;
			}
			var el = a.canvasElements[layer];
			if (el != null) {
				if (el.kind == "icon" && (!GameIcons.queueAhead(el.content) || !GameIcons.queueAhead(el.inactiveImage))) return;
				cue(el.soundShow);
				cue(el.soundHide);
			}
			layer++;
		}
		if (cursor == count && soundIndex < sounds.length && !GameIcons.hasPending())
			AuraSoundPlayer.preload(sounds[soundIndex++]);
	}
}
