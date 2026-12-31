package solarflare.runtime;

/** Allocation-free counters exposed to the opt-in performance panel. */
class RuntimeMetrics {
	public static var hookEdges:Int = 0;
	/** BaseSkill.doStart invocations for every unit in the world (all players, foes), and how many were the local hero's. */
	public static var skillStartHooks:Int = 0;
	public static var skillStartLocal:Int = 0;
	/** Enemy-cast funnel: where BaseSkill.doStart casts drop out before an aura can see them. */
	public static var castSeen:Int = 0;      // CombatLogCache.noteCast entered
	public static var castLive:Int = 0;      // passed the demand gate and is not a passive
	public static var castCaptured:Int = 0;  // shouldCapture: you / yours / your target / in combat with you
	public static var castEnemy:Int = 0;     // owner classified as an enemy
	public static var castTracked:Int = 0;   // skill id is one an aura asked for (ObserveDemand.castSkillIds)
	public static var castWanted:Int = 0;    // not about you, but an aura asked for it: handed to the enemy-cast cache
	public static var coalescedEdges:Int = 0;
	public static var fastPasses:Int = 0;
	public static var heavyPasses:Int = 0;
	public static var backgroundPasses:Int = 0;
	public static var identityPolls:Int = 0;
	public static var vitalsPolls:Int = 0;
	public static var statusPolls:Int = 0;
	public static var skillPolls:Int = 0;
	public static var targetPolls:Int = 0;
	public static var encounterPolls:Int = 0;
	public static var auraTicks:Int = 0;
	public static final observeTime = new WorkTimer();
	public static final drawTime = new WorkTimer();
	public static final statusTime = new WorkTimer();
	public static final skillsTime = new WorkTimer();
	public static final targetTime = new WorkTimer();
	public static final aurasTime = new WorkTimer();
	public static final barterSkillsTime = new WorkTimer();
	public static final barterTime = new WorkTimer();
	public static final reportTime = new WorkTimer();
	public static final saveTime = new WorkTimer();
	public static final captureTime = new WorkTimer();
	public static final encodeTime = new WorkTimer();
	public static final diskTime = new WorkTimer();
	public static final readBackTime = new WorkTimer();
	public static final parseTime = new WorkTimer();
	public static final validateTime = new WorkTimer();
	public static final commitTime = new WorkTimer();
	/** Longest single stage of a save spread over frames. */
	public static final saveStepTime = new WorkTimer();
	/** Per-frame slices of a layout prepared in the background, and its start-to-install time. */
	public static final layoutSliceTime = new WorkTimer();
	public static final layoutBuildTime = new WorkTimer();
	public static var layoutRestarts = 0;
	public static var layoutFallbacks = 0;
	public static var profilesPrepared = 0;
	public static final layoutTime = new WorkTimer();
	public static final layoutBarTime = new WorkTimer();
	public static final layoutClassTime = new WorkTimer();
	public static final layoutBookTime = new WorkTimer();
	public static final layoutSlotsTime = new WorkTimer();
	public static final slotEditTime = new WorkTimer();
	public static final equipReadTime = new WorkTimer();
	public static var frameLayoutMs:Float = 0;

	public static function noteLayout(seconds:Float):Void {
		layoutTime.note(seconds);
		frameLayoutMs += layoutTime.lastMs;
	}

	public static function noteLayoutSlice(seconds:Float):Void {
		layoutSliceTime.note(seconds);
		frameLayoutMs += layoutSliceTime.lastMs;
	}

	public static function noteSaveStep(seconds:Float):Void {
		saveStepTime.note(seconds);
		frameSaveMs += saveStepTime.lastMs;
	}
	public static var hudPrepared = 0;
	public static var hudDiscarded = 0;
	public static var reusedProfiles = 0;
	public static var saveFailures = 0;
	public static var frameSaveMs:Float = 0;
	public static var frameHudMs:Float = 0;

	public static function noteSave(start:Float, failed:Bool):Void {
		saveTime.note(haxe.Timer.stamp() - start);
		frameSaveMs += saveTime.lastMs;
		if (failed) saveFailures++;
	}

	public static var barHudSamples:Int = 0;
	public static var barHudTotalMs:Float = 0;
	public static var barHudLastReason:String = "";
	public static var barHudMaxReason:String = "";
	public static var barHudLastAt:Float = 0;
	public static var barHudCandidates:Int = 0;
	public static var barHudGeneric:Int = 0;
	public static var barHudOver16:Int = 0;
	public static var barHudRetries:Int = 0;
	public static var barHudSkills:Int = 0;
	public static var barterNativeTotalMs:Float = 0;
	public static var barHudNodes:Int = 0;
	public static var barHudMs:Float = 0;
	public static var barHudMaxMs:Float = 0;
	public static var barterNativeSamples:Int=0;
	public static var barterNativeEntries:Int=0;
	public static var barterNativeMs:Float=0;
	public static var barterNativeMaxMs:Float=0;
	public static var layoutRecoveryPolls:Int = 0;
	public static var eventQueued:Int = 0;
	public static var eventDrained:Int = 0;
	public static var eventDropped:Int = 0;
	public static var maxQueueDepth:Int = 0;
	public static var clipChecks:Int = 0;
	public static var clipUpdates:Int = 0;
	public static var clipReleases:Int = 0;
	public static var clipFailures:Int = 0;

	public static function noteHudWalk(reason:String, nodes:Int, candidates:Int, generic:Int, ms:Float, skills:Int = 0, retried:Bool = false):Void {
		barHudSamples++;
		frameHudMs += ms;
		barHudSkills = skills;
		if (retried) barHudRetries++;
		barHudNodes = nodes;
		barHudCandidates = candidates;
		barHudGeneric = generic;
		barHudLastReason = reason;
		barHudLastAt = StatusWorkMetrics.elapsedSeconds();
		barHudMs = ms;
		barHudTotalMs += ms;
		if (ms > 1000.0 / 60) barHudOver16++;
		if (ms > barHudMaxMs) {
			barHudMaxMs = ms;
			barHudMaxReason = reason;
		}
	}

	public static function reset():Void {
		saveTime.reset(); captureTime.reset(); encodeTime.reset(); diskTime.reset(); readBackTime.reset();
		parseTime.reset(); validateTime.reset(); commitTime.reset(); saveStepTime.reset();
		layoutSliceTime.reset(); layoutBuildTime.reset(); layoutRestarts = layoutFallbacks = profilesPrepared = 0;
		layoutTime.reset(); layoutBarTime.reset(); layoutClassTime.reset(); layoutBookTime.reset();
		layoutSlotsTime.reset(); slotEditTime.reset(); equipReadTime.reset();
		hudPrepared = hudDiscarded = reusedProfiles = saveFailures = 0;
		frameSaveMs = frameHudMs = frameLayoutMs = 0;
		observeTime.reset(); drawTime.reset(); statusTime.reset(); skillsTime.reset();
		targetTime.reset(); aurasTime.reset(); barterSkillsTime.reset(); barterTime.reset(); reportTime.reset();
		barHudSamples = barHudCandidates = barHudGeneric = barHudOver16 = barHudRetries = barHudSkills = 0;
		barHudLastReason = barHudMaxReason = "";
		barHudTotalMs = barHudLastAt = barterNativeTotalMs = 0;
		StatusWorkMetrics.reset();
		solarflare.ui.NativeVisibilityWork.reset();
		hookEdges = coalescedEdges = skillStartHooks = skillStartLocal = 0;
		castSeen = castLive = castCaptured = castEnemy = castTracked = castWanted = 0;
		fastPasses = heavyPasses = backgroundPasses = 0;
		identityPolls = vitalsPolls = statusPolls = skillPolls = 0;
		targetPolls = encounterPolls = auraTicks = layoutRecoveryPolls = 0;
		barHudNodes = 0; barHudMs = barHudMaxMs = 0;
		barterNativeSamples=barterNativeEntries=0; barterNativeMs=barterNativeMaxMs=0;
		eventQueued = eventDrained = eventDropped = maxQueueDepth = 0;
		clipChecks = clipUpdates = clipReleases = clipFailures = 0;
	}

	public static function toJson():String return haxe.Json.stringify(snapshot());

	public static function snapshot():Dynamic {
		var statusSeconds = StatusWorkMetrics.elapsedSeconds();
		return {
			saveWork: {total: saveTime, capture:captureTime, encode:encodeTime, write:diskTime, readBack:readBackTime,
				parse:parseTime, validate:validateTime, commit:commitTime, step:saveStepTime, profilesPrepared:profilesPrepared, profilesReused:reusedProfiles, failures:saveFailures},
			layoutWork: {total:layoutTime, bar:layoutBarTime, classSkills:layoutClassTime, book:layoutBookTime,
				slots:layoutSlotsTime, slotEdits:slotEditTime, equipRead:equipReadTime,
				slices:layoutSliceTime, spreadBuilds:layoutBuildTime, restarts:layoutRestarts, fallbacks:layoutFallbacks},
			stageTimes: {observe: observeTime, draw: drawTime, status: statusTime, geaux: skillsTime,
				target: targetTime, auras: aurasTime, barterSkills: barterSkillsTime, barter: barterTime, report: reportTime},
			hookEdges: hookEdges,
			coalescedEdges: coalescedEdges,
			skillStarts: {all: skillStartHooks, local: skillStartLocal},
			castFunnel: {seen: castSeen, live: castLive, captured: castCaptured, enemy: castEnemy, tracked: castTracked, wanted: castWanted},
			passes: {fast: fastPasses, active: heavyPasses, background: backgroundPasses},
			cursor: {checks: clipChecks, updates: clipUpdates, releases: clipReleases, failures: clipFailures},
			polls: {identity: identityPolls, vitals: vitalsPolls, status: statusPolls,
				skills: skillPolls, target: targetPolls, encounter: encounterPolls, auras: auraTicks,
				layoutRecovery: layoutRecoveryPolls},
			statusWork: {
				measurementSeconds: statusSeconds,
				identityResolutionsPerSecond: StatusWorkMetrics.identityResolutions / statusSeconds,
				stateReadsPerSecond: StatusWorkMetrics.stateReads / statusSeconds,
				identityCacheEnabled: StatusWorkMetrics.identityCacheEnabled,
				stateRefreshEnabled: StatusWorkMetrics.stateRefreshEnabled,
				identityResolutions: StatusWorkMetrics.identityResolutions,
				identityCacheHits: StatusWorkMetrics.identityCacheHits,
				stateReads: StatusWorkMetrics.stateReads,
				stateFallbacks: StatusWorkMetrics.stateFallbacks,
				ingestAllocations: StatusWorkMetrics.ingestAllocations,
				recordAllocations: StatusWorkMetrics.recordAllocations,
				discoveryEntries: StatusWorkMetrics.discoveryEntries,
				slices: StatusWorkMetrics.discoverySlices,
				completedSweeps: StatusWorkMetrics.discoveryCompletions,
				lastEntries: StatusWorkMetrics.lastSliceEntries,
				maxEntries: StatusWorkMetrics.maxSliceEntries,
				lastMs: StatusWorkMetrics.lastSliceSeconds * 1000,
				maxMs: StatusWorkMetrics.maxSliceSeconds * 1000,
				typedLookups: StatusWorkMetrics.typedLookups,
				lastTypedSubjects: StatusWorkMetrics.lastTypedSubjects,
				maxTypedSubjects: StatusWorkMetrics.maxTypedSubjects,
				lastTypedMs: StatusWorkMetrics.lastTypedSeconds * 1000,
				maxTypedMs: StatusWorkMetrics.maxTypedSeconds * 1000,
				samples: StatusWorkMetrics.samples,
				lastSampleMs: StatusWorkMetrics.lastSampleSeconds * 1000,
				maxSampleMs: StatusWorkMetrics.maxSampleSeconds * 1000,
				lastRebuildRows: StatusWorkMetrics.lastRebuildRows,
				maxRebuildRows: StatusWorkMetrics.maxRebuildRows,
				lastRebuildMs: StatusWorkMetrics.lastRebuildSeconds * 1000,
				maxRebuildMs: StatusWorkMetrics.maxRebuildSeconds * 1000
			},
			barHudWork: {prepared: hudPrepared, discarded: hudDiscarded, nodes: barHudNodes, lastMs: barHudMs, maxMs: barHudMaxMs, samples: barHudSamples,
				totalMs: barHudTotalMs, candidates: barHudCandidates, genericNodes: barHudGeneric, over16ms: barHudOver16,
				skillsFound: barHudSkills, exhaustiveRetries: barHudRetries,
				lastReason: barHudLastReason, maxReason: barHudMaxReason, lastAtSeconds: barHudLastAt},
			nativeVisibilityWork: {lastMs: solarflare.ui.NativeVisibilityWork.lastMs, maxMs: solarflare.ui.NativeVisibilityWork.maxMs,
				scans: solarflare.ui.NativeVisibilityWork.scans, nodes: solarflare.ui.NativeVisibilityWork.nodes,
				lateMs: solarflare.ui.NativeVisibilityWork.lateMs, lateMaxMs: solarflare.ui.NativeVisibilityWork.lateMaxMs},
			barterNativeWork: {samples:barterNativeSamples,entries:barterNativeEntries,lastMs:barterNativeMs,maxMs:barterNativeMaxMs,totalMs:barterNativeTotalMs},
			events: {queued: eventQueued, drained: eventDrained, dropped: eventDropped,
				depth: EventRing.depth(), maxDepth: maxQueueDepth}
		};
	}
}
