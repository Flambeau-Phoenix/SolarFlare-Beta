import solarflare.extrabars.ExtraBarsBindingIndex;
import solarflare.extrabars.ExtraBarsBindingSuggestions;
import solarflare.extrabars.ExtraBarsPrototypeSlot;
import solarflare.aura.signal.ConsumableSignalSnap;
import solarflare.extrabars.ExtraBarsPressState;
import solarflare.extrabars.ExtraBarsCaptureState;
import solarflare.extrabars.ExtraBarsPrototypeModel;
import solarflare.extrabars.ExtraBarsUsePolicy;
import solarflare.extrabars.ExtraBarsUsePolicy.ExtraBarsUseCandidate;

class ExtraBarsPrototypeTest {
	static var checks = 0;
	static function check(ok:Bool, label:String):Void { checks++; if (!ok) throw label; }
	static function main():Void {
		var bindings = new ExtraBarsBindingIndex();
		check(bindings.conflict(75).indexOf("inactive") >= 0, "Unknown binding inventory cannot claim a key is free");
		bindings.begin();
		check(bindings.add("ShiftRightClick", null), "Nullable native code is a valid row, not a global read failure");
		check(bindings.add("GamepadAction", null), "Pad-only row does not occupy a keyboard key");
		check(bindings.add("ClearedAction", null) && bindings.add("NoKey", 0), "Cleared and zero native keys are ignored");
		check(bindings.add("Forward", 87) && bindings.add("AlternateForward", 87), "Keyboard actions stay reserved");
		check(!bindings.known, "Partial binding read cannot validate a chord");
		check(bindings.complete(5) && bindings.known, "Complete mixed keyboard/pad/disabled inventory validates");
		check(bindings.conflict(75) == "", "Nullable ShiftRightClick no longer blocks an otherwise free key");
		check(bindings.conflict(87).indexOf("Forward") >= 0 && bindings.conflict(87).indexOf("AlternateForward") >= 0,
			"Known keyboard conflict names all native actions");
		bindings.begin(); bindings.add("Forward", 75); bindings.complete(1);
		check(bindings.conflict(87) == "" && bindings.conflict(75).indexOf("Forward") >= 0,
			"Native rebinding replaces previous reservations");
		bindings.fail("Native binding maps unavailable.");
		check(!bindings.known && bindings.conflict(87).indexOf("unavailable") >= 0, "Native read failure stays closed");
		bindings.begin(); bindings.add("Forward", 87);
		check(!bindings.add("Malformed", "75") && !bindings.complete(2), "Malformed non-integer native code keeps inventory inactive");
		check(!bindings.known && bindings.conflict(87).indexOf("inactive") >= 0, "Partial data is discarded on malformed binding");
		bindings.begin();
		check(!bindings.add("", 75) && !bindings.complete(1), "Missing native action identity is rejected");
		bindings.begin();
		check(!bindings.complete(0), "Empty native action inventory remains inactive");
		bindings.begin(); bindings.add("ClearedOnly", null);
		check(bindings.complete(1) && bindings.conflict(75) == "", "An explicitly unbound inventory can validate keyboard freedom");


		var suggestionIndex = new ExtraBarsBindingIndex();
		var choices = ExtraBarsBindingSuggestions.select([49, 75], function(code, _) return suggestionIndex.conflict(code));
		check(choices.length == 0, "Unknown native inventory cannot produce a free chord suggestion");
		suggestionIndex.begin(); suggestionIndex.add("WeaponSkill1", 49); suggestionIndex.complete(1);
		choices = ExtraBarsBindingSuggestions.select([0, -1, 49, 75, 75], function(code, _) return suggestionIndex.conflict(code));
		check(choices.length == 3 && choices[0].keyCode == 75 && choices[1].keyCode == 75 && choices[2].keyCode == 75,
			"Suggestions skip occupied, invalid, and repeated base keys");
		check(choices[0].modifiers == 1 && choices[1].modifiers == 2 && choices[2].modifiers == 4,
			"Suggestions retain distinct Ctrl Shift Alt chords");
		choices = ExtraBarsBindingSuggestions.select([75, 76], function(code, mods)
			return code == 75 && mods == 1 ? "Reserved Ctrl chord" : "");
		check(choices.length == 3 && choices[0].modifiers == 2 && choices[1].modifiers == 4 && choices[2].keyCode == 76,
			"Every suggested modifier combination is checked, including SolarFlare-specific reservations");
		choices = ExtraBarsBindingSuggestions.select([75], function(_, mods) { if (mods == 2) throw "read failure"; return ""; });
		check(choices.length == 0, "A validator exception discards even earlier passing suggestions");
		choices = ExtraBarsBindingSuggestions.select([75], function(_, _) return "", 1);
		check(choices.length == 1, "Suggestion output respects its requested bound");
		check(ExtraBarsBindingSuggestions.select([75], function(_, _) return "", 0).length == 0,
			"Disabled suggestions never claim a checked chord");

		var signal = new ConsumableSignalSnap(); signal.known = true; signal.count = 13;
		signal.usableKnown = true; signal.usable = true;
		var slot = new ExtraBarsPrototypeSlot();
		slot.update(true, "Potion", "portrait", "Ctrl+K", "", signal);
		check(slot.enabled && slot.known && slot.count == 13 && slot.ready, "Test slot copies usable presentation values");
		signal.count = 0; signal.usable = false;
		check(slot.count == 13 && slot.ready, "Rendering snapshot does not retain live sampler state");
		slot.update(true, "Potion", "portrait", "Ctrl+K", "Unavailable", signal);
		check(!slot.ready && slot.count == 0, "Depleted slot is visibly unavailable");
		slot.clear();
		check(!slot.enabled && !slot.known && slot.count == 0, "Session clear removes previous slot presentation");

		var state = new ExtraBarsPressState();
		check(!state.step(1, true, true, true, 0, 0), "Initial held press cannot activate");
		check(!state.step(2, true, false, false, 0, 0), "Release arms without firing");
		check(state.step(3, true, true, true, 0, 0), "Fresh physical press activates");
		check(!state.step(3, true, true, true, 0, 0), "Repeated game frame cannot activate twice");
		check(!state.step(4, true, true, true, 0, 0), "OS repeat cannot activate");
		check(!state.step(5, true, true, false, 0, 0), "Held key stays disarmed");
		state.step(6, true, false, false, 0, 0);
		check(!state.step(7, true, true, true, 3, 1), "Extra Shift prevents Ctrl chord");
		check(!state.step(8, true, true, false, 1, 1), "Removing modifier while held cannot activate");
		state.step(9, true, false, false, 0, 1);
		check(state.step(10, true, true, true, 1, 1), "Exact Ctrl chord activates");
		state.step(11, true, false, false, 0, 0);
		check(!state.step(12, false, true, true, 0, 0), "Blocked press cannot activate");
		check(!state.step(13, true, true, true, 0, 0), "Unblocking while held cannot activate");
		state.step(14, true, false, false, 0, 0);
		check(state.step(15, true, true, true, 0, 0), "Release after blocked input permits next press");
		state.reset();
		check(!state.step(15, true, true, true, 0, 0), "Session/config reset requires release even in same frame");
		for (mods in 0...8) {
			state.reset(); state.step(20, true, false, false, 0, mods);
			check(state.step(21, true, true, true, mods, mods), "Exact modifier combination " + mods);
		}

		state.reset();
		state.step(30, false, false, false, 1, 1);
		state.step(31, true, false, false, 1, 1);
		check(!state.step(32, true, true, true, 1, 1), "Held modifier after editing cannot re-arm activation");
		state.step(33, true, false, false, 0, 1);
		check(state.step(34, true, true, true, 1, 1), "All held chord keys must release before recovery");
		state.step(35, true, false, false, 1, 1);
		check(state.step(36, true, true, true, 1, 1), "Normal repeated base presses may keep Ctrl down");

		var capture = new ExtraBarsCaptureState();
		capture.start();
		capture.step(true, false, 75, 1);
		check(capture.active && capture.key == 0, "Held starting chord cannot be recorded");
		capture.step(false, false, 0, 0);
		capture.step(true, false, 75, 3);
		check(!capture.active && capture.waitingRelease && capture.takeKey() == 0, "Recorded chord waits for release");
		capture.step(true, false, 0, 1);
		check(capture.waitingRelease, "Remaining modifier keeps capture gate active");
		capture.step(false, false, 0, 0);
		check(capture.takeKey() == 75 && capture.modifiers == 3, "Release accepts exact chord");
		check(capture.takeKey() == 0, "Captured binding consumed once");
		capture.start(); capture.step(false, false, 0, 0);
		capture.step(true, true, 75, 1);
		check(!capture.active && capture.key == 0 && capture.waitingRelease, "Escape cancels instead of assigning");
		capture.step(true, false, 0, 0);
		check(capture.waitingRelease, "Held Escape keeps cancellation gate active");
		capture.step(false, false, 0, 0);
		check(!capture.waitingRelease && capture.takeKey() == 0, "Escape release completes cancellation");
		capture.start(); capture.step(false, false, 0, 0); capture.step(true, false, 76, 0); capture.clear();
		check(!capture.waitingRelease && capture.takeKey() == 0, "Camera/profile/session cancellation drops pending capture");

		var model = new ExtraBarsPrototypeModel();
		check(!model.enabled && model.itemKind == "" && model.keyCode == 0, "Fresh install disabled and empty");
		model.apply({enabled:true,itemKind:"UnknownFutureExactID",keyCode:75,modifiers:7});
		var json = haxe.Json.parse(haxe.Json.stringify(model.dump()));
		var restored = new ExtraBarsPrototypeModel(); restored.apply(json);
		check(restored.enabled && restored.itemKind == "UnknownFutureExactID" && restored.keyCode == 75 && restored.modifiers == 7, "Unknown exact ID and binding survive serialization");
		restored.apply(null);
		check(!restored.enabled && restored.itemKind == "" && restored.keyCode == 0, "Older missing profile clears previous configuration");
		restored.apply({});
		check(!restored.enabled && restored.keyCode == 0, "Older empty settings stay disabled");
		restored.apply({enabled:true,itemKind:"Potion",keyCode:-1,modifiers:0});
		check(restored.keyCode == 0, "Invalid key cannot activate");
		restored.apply({enabled:true,itemKind:"Potion",keyCode:75,modifiers:8});
		check(restored.keyCode == 0, "Invalid modifiers cannot silently become a bare key");
		restored.apply({enabled:true,itemKind:42,keyCode:75,modifiers:0});
		check(restored.itemKind == "", "Malformed item identity is not coerced");

		var calls = 0; var reads = 0; var sent:Dynamic = null;
		var first = {identity:"first"};
		var second = {identity:"replacement"};
		var candidates:Array<ExtraBarsUseCandidate> = [];
		function collect(kind:String):Array<ExtraBarsUseCandidate> { reads++; check(kind == "ExactPotion", "Resolver receives exact assigned kind"); return candidates; }
		function send(item:Dynamic):Void { calls++; sent = item; }
		function request(expected:Int = 1, current:Int = 1, allowed:Bool = true, known:Bool = true)
			return ExtraBarsUsePolicy.request("ExactPotion", known, expected, current, allowed, collect, send);
		check(!request(1, 2).submitted && reads == 0 && calls == 0, "Stale generation never touches inventory");
		check(!request(1, 1, false).submitted && reads == 0, "Blocked use never touches inventory");
		check(!request(1, 1, true, false).submitted && reads == 0, "Unaudited identity cannot request native use");
		check(!request().submitted && calls == 0, "Missing carried item is rejected");
		candidates = [{item:first,count:0,shortcut:false,usable:true}];
		check(!request().submitted && calls == 0, "Empty refillable item cannot activate");
		candidates = [{item:first,count:2,shortcut:false,usable:false}];
		check(!request().submitted && calls == 0, "Native canBeUsed rejection prevents request");
		candidates = [{item:first,count:2,shortcut:false,usable:true},{item:first,count:2,shortcut:true,usable:true},
			{item:second,count:1,shortcut:false,usable:true}];
		var outcome = request();
		check(outcome.submitted && outcome.countBefore == 3 && calls == 1 && sent == first, "Equipment shortcut cannot duplicate count or dispatch");
		candidates = [{item:second,count:4,shortcut:false,usable:true}];
		check(request().submitted && calls == 2 && sent == second, "Replacing stack resolves the current object at activation");
		candidates = [{item:null,count:99,shortcut:false,usable:true},{item:first,count:-3,shortcut:false,usable:true}];
		check(!request().submitted && calls == 2, "Null and negative-count candidates cannot activate");
		candidates = [{item:second,count:1,shortcut:false,usable:true}];
		var rejectedCalls = 0;
		outcome = ExtraBarsUsePolicy.request("ExactPotion", true, 1, 1, true, collect,
			function(_) { rejectedCalls++; throw "native rejection"; });
		check(!outcome.submitted && rejectedCalls == 1, "Native exception is reported once without retry");
		outcome = ExtraBarsUsePolicy.request("ExactPotion", true, 1, 1, true,
			function(_) throw "inventory unavailable", send);
		check(!outcome.submitted && calls == 2, "Inventory failure is closed");
        var state=new solarflare.extrabars.ExtraBarsActivationState();
        check(!state.step(1,0,true,false,"always",false,false,false,false,0,350),"Always initial release recovery");
        check(state.step(2,0.1,true,false,"always",false,false,true,true,0,350) && state.active,"Always ignores disabled prefix");
        check(!state.step(3,0.2,true,false,"always",false,false,true,true,0,350),"Always no repeated physical press");
        check(!state.step(4,0.3,false,false,"always",false,false,true,false,0,350),"Always gameplay gate cancels");
        check(!state.step(5,0.4,true,false,"always",false,false,true,false,0,350),"Always held after gate cannot rearm");
        state.step(6,0.5,true,false,"always",false,false,false,false,0,350);
        check(state.step(7,0.6,true,false,"always",false,false,true,true,0,350),"Always resumes after release");
        state.step(8,0.7,true,false,"always",false,false,false,false,0,350);
        check(!state.step(9,0.8,true,false,"always",false,false,true,true,1,350),"Always modified shortcut not routed");
		var slot = new solarflare.extrabars.ExtraBarsPrototypeSlot();
		slot.setInputState(false, "always");
		check(slot.inputLabel == "Always OFF", "Always Active cells never claim to be a Toggle");
		slot.setInputState(true, "always");
		check(slot.inputLabel == "Always ON" && slot.inputActive, "Always Active shows ON when the filter is live");
		slot.setInputState(true, "toggle"); check(slot.inputLabel == "Toggle ON", "Toggle label is unchanged");
		slot.setInputState(false, "hold"); check(slot.inputLabel == "Hold OFF", "Hold label is unchanged");
		var arm = solarflare.extrabars.ExtraBarsActivationConfig.describeArming;
		check(arm(true, true, "", 3, "", true, 1, "always") == "Always Active: live on 3 keys.", "A live filter says how many keys");
		check(arm(true, true, "", 1, "", true, 1, "always") == "Always Active: live on 1 key.", "Singular key");
		check(arm(false, true, "", 3, "", false, 0, "always").indexOf("switched off") > 0, "Master switch off is named");
		check(arm(true, true, "Editing: close SolarFlare tools to use items.", 3, "", false, 0, "always").indexOf("Editing") > 0, "A paused gate is quoted");
		check(arm(true, true, "", 0, "Cell 2 of bar1: Binding inactive: Cannot inspect bindings for X", false, 0, "always").indexOf("Cell 2 of bar1") > 0, "The first rejected cell is named when no key is live");
		check(arm(true, true, "", 0, "", false, 0, "always").indexOf("Assign an item and a key") > 0, "An empty setup explains what to assign");
		check(arm(true, true, "", 2, "", false, 2, "always").indexOf("released") > 0, "Held keys are named as the wait");
		check(arm(true, true, "", 2, "", false, 0, "always").indexOf("not armed") > 0, "An idle filter with ready keys says so");
		check(arm(true, false, "", 2, "", false, 0, "toggle").indexOf("modifier") > 0, "A missing modifier is named");
		var cue=new solarflare.extrabars.ExtraBarsPrototypeSlot();
		var itemSnap=new solarflare.aura.signal.ConsumableSignalSnap();
		itemSnap.known=true; itemSnap.count=1; itemSnap.usableKnown=true; itemSnap.usable=true;
		cue.observeRecovery("potion",itemSnap,true,1);
		check(cue.recovery.started==0,"Opening a ready item is silent");
		itemSnap.usable=false; cue.observeRecovery("potion",itemSnap,true,2);
		itemSnap.usable=true; cue.observeRecovery("potion",itemSnap,true,3);
		cue.observeRecovery("potion",itemSnap,true,4);
		check(cue.recovery.started==3,"Recovery fires once per edge");
		itemSnap.usable=false; cue.observeRecovery("potion",itemSnap,true,5);
		itemSnap.usable=true; cue.observeRecovery("food",itemSnap,true,6);
		check(cue.recovery.started==0,"Reassignment cannot inherit an armed cue");
		for(reason in 0...4) {
			itemSnap.usable=false; cue.observeRecovery("food",itemSnap,true,7);
			itemSnap.usableKnown=reason!=0; itemSnap.count=reason==1?0:1;
			cue.observeRecovery("food",reason==2?null:itemSnap,reason!=3,8);
			itemSnap.usableKnown=true; itemSnap.count=1; itemSnap.usable=true;
			cue.observeRecovery("food",itemSnap,true,9);
			check(cue.recovery.started==0,"Invalid / empty / hidden states disarm recovery "+reason);
		}
		Sys.println("Passed " + checks + " ExtraBars prototype checks");
	}
}
