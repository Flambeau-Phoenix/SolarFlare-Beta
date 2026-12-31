package solarflare.runtime;

/** Inclusive elapsed time of one observer or presentation stage, in milliseconds. */
class WorkTimer {
	public var samples:Int = 0;
	public var totalMs:Float = 0;
	public var maxMs:Float = 0;
	public var lastMs:Float = 0;

	public function new() {}

	public inline function note(seconds:Float):Void {
		lastMs = Math.max(0, seconds * 1000);
		totalMs += lastMs;
		samples++;
		if (lastMs > maxMs) maxMs = lastMs;
	}

	public function reset():Void {
		samples = 0;
		lastMs = totalMs = maxMs = 0;
	}
}
