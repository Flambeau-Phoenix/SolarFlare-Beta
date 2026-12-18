package solarflare.quickmenu;

import imgui.ref.BoolRef;
import imgui.ref.FloatRef;
import solarflare.ui.ConfigPanel;
import solarflare.ui.SettingsStore;
import solarflare.ui.UiActionQueue;

/** Only actions defined here can be invoked by a saved layout. */
class QuickMenuActions {
	public static function build(config:ConfigPanel):Array<QuickMenuAction> {
		return [
			{id:"open.auras", caption:"Open Aura Builder", kind:"button", run:() -> config.auraBuilder.open.set(true)},
			{id:"open.loot", caption:"Open Loot Browser", kind:"button", run:() -> config.lootBrowser.open.set(true)},
			{id:"open.resources", caption:"Resource Tracker", kind:"button", run:() -> config.resourceTracker.open.set(true)},
			{id:"settings.save", caption:"Save settings", kind:"button", run:UiActionQueue.save},
			{id:"show.health", caption:"Show health bar", kind:"toggle", flag:config.vitals.hpHidden, inverse:true},
			{id:"show.geaux", caption:"Show Geaux", kind:"toggle", flag:config.geaux.enabled, run:function() {
				config.geaux.sizeDirty = true;
				if (config.geaux.chrome != null) config.geaux.chrome.posDirty = true;
			}},
			{id:"size.health", caption:"Health bar width", kind:"slider", value:config.vitals.hpWidth,
				min:80, max:1200, run:function() {
					config.vitals.hpSizeDirty = true;
					SettingsStore.markDirty();
				}}
		];
	}
}

typedef QuickMenuAction = {
	var id:String;
	var caption:String;
	var kind:String;
	@:optional var run:Void->Void;
	@:optional var flag:BoolRef;
	@:optional var inverse:Bool;
	@:optional var value:FloatRef;
	@:optional var min:Float;
	@:optional var max:Float;
}
