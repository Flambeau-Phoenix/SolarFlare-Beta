import solarflare.craft.CraftHelper;

@:access(solarflare.craft.CraftHelper)
@:access(solarflare.craft.GuideView)
@:access(solarflare.craft.CollectionView)
class CraftHelperIntegrationTest {
    static var checks = 0;
    static function check(value:Bool, label:String):Void {
        if (!value) throw label;
        checks++;
    }

    static function main():Void {
        var helper = new CraftHelper();
        var a:Dynamic = {station:1};
        var b:Dynamic = {station:2};
        helper.bindOwner(1);
        check(helper.automaticEnabled(), "Default opens at stations");
        helper.autoOpen.set(false);
        check(!helper.automaticEnabled(), "Disabled preference suppresses popups");
        check(!helper.observeStation(a, false) && helper.view == null, "No catalog load when disabled");
        helper.show();
        check(helper.observeStation(a, false) && helper.open.get(), "Manual opening with auto-open disabled");
        check(helper.recipes.length == 299 && helper.collection.rows.length == 291, "Combination steps stay out of recipe collection");
        check(helper.guide.visible.length == 160, "Material guide loads from embedded catalog");
        var panel:Dynamic = {selectedEntry:{craft:{item:"Cook_13"}, maxCount:7}, request:null};
        var window:Dynamic = {craftPanel:panel};
        check(helper.readSelection(window) == -1 && helper.recipe == "Cook_13", "Selection before request");
        panel.request = {craft:"Cook_14"};
        check(helper.readSelection(window) == -1 && helper.recipe == "Cook_13", "Stale request cannot supply a limit");
        panel.request.craft = "Cook_13";
        check(helper.readSelection(window) == 7 && helper.recipe == "Cook_13", "Matching request supplies limit");
        check(helper.readSelection({}) == -1 && helper.recipe == null, "Missing panel clears selection");
        helper.readSelection(window);
        helper.expanded = false;
        helper.followSelection("Cook_13");
        check(!helper.expanded, "A manual fold survives the same selection");
        helper.followSelection("Cook_14");
        check(helper.expanded, "A selection change expands the panel");
        helper.view.goal = "Cook_13";
        helper.browsing = true;
        helper.followSelection("Cook_15");
        check(helper.browsing && helper.view.goal == "Cook_13", "Keep goal preserves the plan");
        helper.pinned = true;
        helper.observeStation(null,false);
        check(helper.open.get() && !helper.active, "Pinned plan survives station close");
        helper.observeStation(b,false);
        check(helper.view.goal == "Cook_13", "Goal survives a station change");
        helper.hovered = true;
        helper.beginFrame();
        check(!helper.hovered, "Skipped frames never retain panel mouse capture");
        helper.hovered = true;
        helper.bindOwner(2);
        check(!helper.hovered, "Character changes release panel mouse capture");
        check(!helper.open.get() && helper.view == null && helper.station == null && !helper.pinned, "No saved quantities or pin cross owners");
        helper.autoOpen.set(true);
        check(helper.automaticEnabled() && helper.observeStation(a,true), "Station entry auto-opens");
        helper.open.set(false);
        check(!helper.observeStation(a,true), "Dismiss stays closed at current station");
        check(helper.observeStation(b,true), "A new station can reopen");
        helper.observeStation(null,true);
        check(!helper.open.get(), "Unpinned plan closes");
        helper.autoOpen.set(false);
        check(!helper.automaticEnabled(), "Auto-open preference");
        helper.show();
        helper.observeStation(null,false);
        check(helper.guideOpen && helper.expanded, "Manual browsing outside a station opens Materials");
        Sys.println('Craft Helper integration: $checks checks passed');
    }
}
