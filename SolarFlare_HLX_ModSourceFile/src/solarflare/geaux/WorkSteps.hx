package solarflare.geaux;

/** Ordered main-thread work spread over frames. A step returns true once it is finished. */
class WorkSteps {
	final steps:Array<Void->Bool> = [];
	var at = 0;

	public function new() {}

	public function add(step:Void->Bool):Void steps.push(step);

	/** Repeat the previous step after the current one returns false. */
	public function back():Void if (at > 0) at--;

	/** Always makes progress, then continues until the deadline. True when every step is finished. */
	public function run(deadline:Float):Bool {
		while (at < steps.length) {
			if (steps[at]()) at++;
			if (haxe.Timer.stamp() >= deadline) break;
		}
		return at >= steps.length;
	}
}
