package solarflare.ui;

import imgui.ImGui;
import imgui.ref.BoolRef;
import hl.Bytes;

/**
 * Performance & telemetry monitor showing real-time frame rates and draw statistics.
 */
class PerformanceMonitor {
	public static var open = new BoolRef(false);
	static var frameTimes=new solarflare.util.SampleRing(MAX_SAMPLES);
	static var fpsGeneration=-1;
	static var statsGeneration=-1;
	static var cachedStats:Dynamic=null;
	/** Roughly ten seconds at 60 FPS: enough for stable p95/p99 inspection. */
	static inline var MAX_SAMPLES:Int = 600;
	static var fps:Float = 60.0;
	static var lastTime:Float = 0.0;
	static var plotValues = new Bytes(MAX_SAMPLES * 4);

	public static function update():Void {
		var now = haxe.Timer.stamp();
		var dt = (lastTime > 0.0) ? (now - lastTime) : 0.016;
		lastTime = now;
		if (dt < 0) dt = 0;

        frameTimes.push(dt);
    }

    static function refreshFps():Void {
        if(fpsGeneration==frameTimes.generation) return;
        fpsGeneration=frameTimes.generation;
        var avg=frameTimes.length>0 ? frameTimes.sumChronological()/frameTimes.length : 0;
        fps=avg>0.0001 ? 1.0/avg : 60.0;
	}

	static function percentile(sorted:Array<Float>, p:Float):Float {
		if (sorted == null || sorted.length == 0)
			return 0;
		var rank = Std.int(Math.ceil(p * sorted.length)) - 1;
		if (rank < 0) rank = 0;
		if (rank >= sorted.length) rank = sorted.length - 1;
		return sorted[rank] * 1000.0;
	}

	public static function frameStats():Dynamic {
		if(statsGeneration==frameTimes.generation && cachedStats!=null) return cachedStats;
		statsGeneration=frameTimes.generation;
		if (frameTimes.length == 0)
			return {samples: 0, averageMs: 0.0, medianMs: 0.0, p95Ms: 0.0, p99Ms: 0.0, maxMs: 0.0};
		var sorted = frameTimes.copy();
		sorted.sort(function(a:Float, b:Float):Int return a < b ? -1 : (a > b ? 1 : 0));
		var sum = 0.0;
		for (value in sorted)
			sum += value;
		cachedStats = {
			samples: sorted.length,
			averageMs: sum * 1000.0 / sorted.length,
			medianMs: percentile(sorted, 0.50),
			p95Ms: percentile(sorted, 0.95),
			p99Ms: percentile(sorted, 0.99),
			maxMs: sorted[sorted.length - 1] * 1000
		};
		return cachedStats;
	}

	public static function toJson():String {
		var runtime:Dynamic = {};
		try runtime = solarflare.runtime.RuntimeMetrics.snapshot() catch (_:Dynamic) {}
		return haxe.Json.stringify({frame: frameStats(), runtime: runtime});
	}

	public static function reset():Void {
		solarflare.runtime.PerformanceReport.reset();
		frameTimes.clear(); fpsGeneration=-1; statsGeneration=-1; cachedStats=null;
		fps = 60.0;
		lastTime = 0.0;
	}

	public static function draw():Void {
		if (!open.get())
			return;

		refreshFps();
		if (HudChrome.beginPanel("Performance & Telemetry##sf_perf", open, "Performance Monitor")) {
			var ms:Float = fps > 0 ? (1000.0 / fps) : 0;
			var stats:Dynamic = frameStats();
			ImGui.text('FPS: ${Std.int(fps)} (${Math.round(ms * 10) / 10} ms)');
			ImGui.separator();

			for (i in 0...frameTimes.length) {
				plotValues.setF32(i * 4, frameTimes.at(i) * 1000.0);
			}

			ImGui.plotLines("Frametime (ms)", plotValues, frameTimes.length, 0, null, 0.0,
				Math.max(33.3, stats.maxMs), ImGui.vec2(0, 65));

			ImGui.separatorText("ImGui Render Statistics");
			var io = ImGui.getIO();
			if (io != null) {
				ImGui.text('Framerate: ${Std.int(fps)} FPS');
			}

			ImGui.separatorText("SolarFlare Runtime");
			var m = solarflare.runtime.RuntimeMetrics;
			UiLayout.propertyGrid("##sf_runtime_metrics", function() {
				UiLayout.propertyRow("Frame latency", function() {
					ImGui.text('median ${roundMs(stats.medianMs)} ms  p95 ${roundMs(stats.p95Ms)} ms  p99 ${roundMs(stats.p99Ms)} ms  max ${roundMs(stats.maxMs)} ms');
				});
				UiLayout.propertyRow("Cursor confinement", function() {
					ImGui.text('${m.clipChecks} checks  ${m.clipUpdates} updates  ${m.clipReleases} releases  ${m.clipFailures} failures');
				});
				UiLayout.propertyRow("Hook ingress", function() {
					ImGui.text('${m.hookEdges} edges  ${m.coalescedEdges} coalesced');
				});
				UiLayout.propertyRow("Scheduler", function() {
					ImGui.text('${m.fastPasses} fast  ${m.heavyPasses} active  ${m.backgroundPasses} bg');
				});
				UiLayout.propertyRow("Polls", function() {
					ImGui.text('id ${m.identityPolls}  vitals ${m.vitalsPolls}  status ${m.statusPolls}');
					ImGui.text('skills ${m.skillPolls}  target ${m.targetPolls}  rift ${m.encounterPolls}  recover ${m.layoutRecoveryPolls}');
				});
				UiLayout.propertyRow("Event ring", function() {
					ImGui.text('${solarflare.runtime.EventRing.depth()}/512  max ${m.maxQueueDepth}  dropped ${m.eventDropped}');
				});
				UiLayout.propertyRow("Status discovery", function() {
					var s = solarflare.runtime.StatusWorkMetrics;
					ImGui.text('${s.lastSliceEntries}/16 entries  ${roundMs(s.lastSliceSeconds * 1000)} ms  max ${roundMs(s.maxSliceSeconds * 1000)} ms');
					ImGui.text('${s.discoverySlices} slices  ${s.discoveryCompletions} complete scans  ${s.discoveryEntries} entries total');
				});
				UiLayout.propertyRow("Demanded statuses", function() {
					var s = solarflare.runtime.StatusWorkMetrics;
					ImGui.text('${s.lastTypedSubjects}/16 subjects  ${roundMs(s.lastTypedSeconds * 1000)} ms  max ${roundMs(s.maxTypedSeconds * 1000)} ms');
				});
				UiLayout.propertyRow("Native bar discovery", function() {
					ImGui.text('${m.barHudNodes} unique nodes  ${roundMs(m.barHudMs)} ms  max ${roundMs(m.barHudMaxMs)} ms');
				});
				UiLayout.propertyRow("Settings saves", function() {
				ImGui.text('${m.saveTime.samples} saves  ${roundMs(m.saveTime.lastMs)} ms  max ${roundMs(m.saveTime.maxMs)} ms');
				ImGui.text('${m.reusedProfiles} profiles reused  ${m.saveFailures} failures');
			});
			UiLayout.propertyRow("BarTer native actions", function() {
					ImGui.text('${m.barterNativeEntries}/9 actions  ${roundMs(m.barterNativeMs)} ms  max ${roundMs(m.barterNativeMaxMs)} ms');
				});
				UiLayout.propertyRow("Native UI visibility", function() {
					var n=NativeVisibilityWork;
					ImGui.text('${roundMs(n.lastMs)} ms  max ${roundMs(n.maxMs)} ms  ${n.scans} scans  ${n.nodes}/192 nodes');
					ImGui.text('Late chat: ${roundMs(n.lateMs)} ms  max ${roundMs(n.lateMaxMs)} ms');
				});
			});
			UiLayout.inlinePair("##sf_runtime_metric_actions",
				function(w:Single) {
					if (ImGui.button("Copy JSON##sf_runtime_copy", ImGui.vec2(w, 26)))
						ImGui.setClipboardText(toJson());
				},
				function(w:Single) {
					if (ImGui.button("Reset counters##sf_runtime_reset", ImGui.vec2(w, 26))) {
						reset();
						m.reset();
					}
				}
			);
		}
		HudChrome.endPanel();
	}

	static inline function roundMs(value:Float):Float {
		return Math.round(value * 100.0) / 100.0;
	}
}
