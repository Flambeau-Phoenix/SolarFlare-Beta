package solarflare.ui;

import solarflare.runtime.RuntimeMetrics;

/**
 * One captured settings document on its way to disk: encode, write a staging file, read it back, check it, replace.
 * Stages may run in separate frames. The settings file itself is only touched by the last one.
 */
class SettingsWriteJob {
	public static inline var TMP_SUFFIX:String = ".tmp";

	public final path:String;
	/** Edit counters at capture. Anything newer is not in this document. */
	public final edits:Int;
	public final lazyEdits:Int;
	public var stage(default, null) = 0;
	public var length(default, null) = 0;
	public var done(get, never):Bool;
	/** Main-thread time so far, including the capture. */
	public var spent:Float = 0;

	final encoder:SettingsJson;
	var data:Dynamic;
	var text:String;
	var bytes:haxe.io.Bytes;
	var verified:Dynamic;

	public function new(path:String, data:Dynamic, encoder:SettingsJson, edits:Int, lazyEdits:Int) {
		this.path = path;
		this.data = data;
		this.encoder = encoder;
		this.edits = edits;
		this.lazyEdits = lazyEdits;
	}

	function get_done():Bool return stage > 4;

	/** Run one stage. Throws when it fails; the settings file then still holds its previous contents. */
	public function step():Void {
		if (done) return;
		var at = haxe.Timer.stamp();
		// Never write the live file in place: a crash mid-write would truncate it.
		var tmp = path + TMP_SUFFIX;
		switch (stage) {
			case 0:
				text = encoder.encode(data);
				data = null;
				length = text.length;
				RuntimeMetrics.reusedProfiles = encoder.hits;
				RuntimeMetrics.encodeTime.note(haxe.Timer.stamp() - at);
			case 1:
				bytes = haxe.io.Bytes.ofString(text);
				text = null;
				sys.io.File.saveBytes(tmp, bytes);
				RuntimeMetrics.diskTime.note(haxe.Timer.stamp() - at);
			case 2:
				// Do not replace anything until the bytes on disk match and parse.
				if (sys.io.File.getBytes(tmp).compare(bytes) != 0) throw "Settings verification failed";
				bytes = null;
				RuntimeMetrics.readBackTime.note(haxe.Timer.stamp() - at);
			case 3:
				// The bytes match. Parse all content no earlier check has already verified.
				verified = haxe.Json.parse(encoder.checkText);
				var parsedAt = haxe.Timer.stamp();
				RuntimeMetrics.parseTime.note(parsedAt - at);
				// Throwaway bank over the parsed text: references, not deep copies of every profile.
				new ProfileBank({}).load(verified.universalProfiles, null, null, null, 1920, 1080, true);
				encoder.accept();
				RuntimeMetrics.validateTime.note(haxe.Timer.stamp() - parsedAt);
			default:
				// Rename can't overwrite on Windows, so the old file is deleted once the verified .tmp is on disk.
				// Every crash point leaves the old file or the verified .tmp; load() checks both.
				VerifiedSettingsWrite.replace(tmp, path, null, verified);
				verified = null;
				RuntimeMetrics.commitTime.note(haxe.Timer.stamp() - at);
		}
		stage++;
	}
}
