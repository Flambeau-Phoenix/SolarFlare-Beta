package solarflare.runtime;

import sys.FileSystem;
import sys.io.File;

/** Local, numeric-only performance samples. One line after login, then every 15 seconds. */
class PerformanceReport {
	public static inline var FILE = "performance-phase5-reviewed.jsonl";
	static inline var LIMIT = 4 * 1024 * 1024;
	static var previous:Float = -1;
	static var since:Float = -1;
	static var due:Float = -1;
	static var frames = 0;
	static var sumMs:Float = 0;
	static var maxMs:Float = 0;
	static var over16 = 0;
	static var over33 = 0;
	static var over50 = 0;
	static var writeFailures = 0;
	static var sequence = 0;
	static var session = "";
	// A start-to-start gap contains the previous callback, including the log write.
	static var priorObserve = 0.;
	static var priorDraw = 0.;
	static var priorSave = 0.;
	static var priorHud = 0.;
	static var priorReport = 0.;
	static var priorLayout = 0.;
	static var slow:Array<Dynamic> = [];
	// Per-frame share of each observer stage, so a slow frame names its cause.
	static final stageNames = ["status", "geaux", "target", "auras", "barterSkills", "barter", "equipRead"];
	static final stages = [RuntimeMetrics.statusTime, RuntimeMetrics.skillsTime, RuntimeMetrics.targetTime, RuntimeMetrics.aurasTime,
		RuntimeMetrics.barterSkillsTime, RuntimeMetrics.barterTime, RuntimeMetrics.equipReadTime];
	static final stageTotals = [for (_ in stages) 0.];
	static final stageMs = [for (_ in stages) 0.];

	static function remember():Void {
		priorObserve = RuntimeMetrics.observeTime.lastMs;
		priorDraw = RuntimeMetrics.drawTime.lastMs;
		priorSave = RuntimeMetrics.frameSaveMs;
		priorHud = RuntimeMetrics.frameHudMs;
		priorLayout = RuntimeMetrics.frameLayoutMs;
		priorReport = 0;
		for (i in 0...stages.length) {
			var total = stages[i].totalMs;
			stageMs[i] = total >= stageTotals[i] ? total - stageTotals[i] : total;
			stageTotals[i] = total;
		}
		RuntimeMetrics.frameSaveMs = RuntimeMetrics.frameHudMs = RuntimeMetrics.frameLayoutMs = 0;
	}

	public static function reset():Void {
		previous = since = due = -1;
		clearWindow();
	}

	static function clearWindow():Void {
		slow.resize(0);
		frames = over16 = over33 = over50 = 0;
		sumMs = maxMs = 0;
	}

	/** Called after presentation. Interval counters include spikes outside the 600-frame ring. */
	public static function ready(now:Float, playing:Bool):Bool {
		if (!playing) { remember(); return previous >= 0; }
		if (previous < 0 || now < previous) {
			clearWindow();
			remember();
			since = previous = now;
			due = now + 5;
			return false;
		}
		var ms = (now - previous) * 1000;
		previous = now;
		frames++;
		sumMs += ms;
		if (ms > maxMs) maxMs = ms;
		if (ms > 1000.0 / 60) over16++;
		if (ms > 1000.0 / 30) {
			over33++;
			var pos = 0;
			while (pos < slow.length && slow[pos].gapMs >= ms) pos++;
			if (pos < 8) {
				var parts:Dynamic = {};
				for (i in 0...stages.length) if (stageMs[i] >= 1) Reflect.setField(parts, stageNames[i], stageMs[i]);
				slow.insert(pos, {stages:parts, gapMs:ms, frame:frames, observeMs:priorObserve, drawMs:priorDraw,
					saveMs:priorSave, hudMs:priorHud, layoutMs:priorLayout, reportMs:priorReport});
				if (slow.length > 8) slow.pop();
			}
		}
		remember();
		if (ms > 50) over50++;
		return now >= due;
	}

	public static function write(path:String, now:Float, playing:Bool, recent:Dynamic):Void {
		var start = haxe.Timer.stamp();
		try {
			var date = Date.now().toString();
			if (session == "") session = date;
			var line = haxe.Json.stringify({
				build: "phase5-reviewed", session: session, at: date, sequence: ++sequence, playing: playing,
				writeFailures: writeFailures, frame: recent, runtime: RuntimeMetrics.snapshot(),
				interval: {slowFrames:slow, seconds: Math.max(0, now - since), frames: frames,
					averageMs: frames > 0 ? sumMs / frames : 0, maxMs: maxMs,
					over16ms: over16, over33ms: over33, over50ms: over50}
			}) + "\n";
			if (path == null || path == "") throw "Missing performance log directory";
			if (FileSystem.exists(path) && FileSystem.stat(path).size >= LIMIT) {
				File.copy(path, path + ".previous");
				File.saveContent(path, line);
			} else {
				var out = File.append(path, false);
				try out.writeString(line) catch (e:Dynamic) {
					out.close();
					throw e;
				}
				out.close();
			}
		} catch (_:Dynamic) {
			writeFailures++;
		}
		// Failed writes have the same backoff as successful ones.
		clearWindow();
		since = now;
		due = now + 15;
		if (!playing) reset();
		RuntimeMetrics.reportTime.note(haxe.Timer.stamp() - start);
		priorReport = RuntimeMetrics.reportTime.lastMs;
	}
}
