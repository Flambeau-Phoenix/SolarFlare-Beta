package solarflare.geaux;

import solarflare.geaux.GeauxCache.GeauxSlotSnap;

/**
 * The next action-bar layout, prepared over several frames. While a slice runs, GeauxCache exchanges these
 * containers with its own, so readers see the complete old layout until the complete new one is installed.
 */
class LayoutBuild {
	public final hero:Dynamic;
	public final barOnly:Bool;
	public final count:Int;
	/** The live slot list, not a copy: an edit made during the build is noticed before it is installed. */
	public final overrides:Array<String>;
	public final overrideKey:String;
	public final print:String;
	public final startedAt:Float;
	public final steps = new WorkSteps();
	public var walk:BarHudRecovery;
	public var nextCandidate = 0;
	public var retries = 0;

	public var liveById:Map<String, Dynamic>;
	public var rememberedSkill:Map<String, Dynamic>;
	public var rememberedGen:Map<String, Int>;
	public var barSkillById:Map<String, Dynamic>;
	public var barBtnById:Map<String, Dynamic>;
	public var costsById:Map<String, Dynamic>;
	public var costsKnown:Map<String, Bool>;
	public var costSpecsById:Map<String, Array<{atb:String, amount:Float}>>;
	public var weapons:Array<GeauxSlotSnap> = [];
	public var classSkills:Array<GeauxSlotSnap>;
	public var signatures:Array<GeauxSlotSnap>;
	public var slots:Array<GeauxSlotSnap>;
	public var bookIds:Array<String>;
	public var bookIconIds:Array<String>;
	public var bookLabels:Array<String>;
	public var bookGroups:Array<String>;
	public var nativeActionPairs:Array<{id:String, action:String}> = [];
	public var loadoutKey = "";
	public var countPrint = "";
	public var characterId = "";
	public var generation = 0;
	public var walkedAt:Float = 0;

	public function new(hero:Dynamic, barOnly:Bool, count:Int, overrides:Array<String>, overrideKey:String, print:String, startedAt:Float) {
		this.hero = hero;
		this.barOnly = barOnly;
		this.count = count;
		this.overrides = overrides;
		this.overrideKey = overrideKey;
		this.print = print;
		this.startedAt = startedAt;
	}
}
