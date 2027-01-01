package solarflare.craft;

import solarflare.ui.Localization;
import solarflare.craft.Theme as UiChrome;

import imgui.ImGui;
import imgui.Enums.ImGuiCond;
import imgui.Enums.ImGuiWindowFlags;
import imgui.Structs.ImVec2;
import imgui.ref.BoolRef;
import solarflare.craft.Planner.Formula;
import solarflare.ui.SettingsStore;
import solarflare.ui.WindowAutoHideEngine;
import solarflare.ui.WindowAutoHideSampler;
import ui.win.CraftUI;

/** CraftHelper hosted by the SolarFlare panel. All game reads happen in observe. */
class CraftHelper {
    public var open = new BoolRef(false);
    public var hovered(default, null) = false;

    // Clear before the overlay pass, including frames where the editor is skipped.
    public inline function beginFrame():Void hovered = false;

    public var autoOpen = new BoolRef(true);
    var windows = new WindowAutoHideEngine();
    var owner = -1;
    var nextRead = 0.0;
    var station:Dynamic;
    var recipe:String;
    var previousRecipe:String;
    var active = false;
    var pinned = false;
    var expanded = false;
    var foldMin = new ImVec2(380,0);
    var foldMax = new ImVec2(380,4096);
    var selectTab = true;
    var buildIdentity = new solarflare.runtime.GameBuildIdentity();
    var loggedBuild = false;
    var wasExpanded = false;
    var browsing = false;
    var guideOpen = false;
    var requested = false;
    var view:PlanView;
    var collection:CollectionView;
    var guide:GuideView;
    var recipes:Array<Formula>;
    var start = new ImVec2(12,90);
    var expandedSize = new ImVec2(550,680);
    var minSize = new ImVec2(420,500);
    var maxSize = new ImVec2(4096,4096);

    final hasSource:String->Bool;
    final findSource:String->Void;

    public function new(?hasSource:String->Bool, ?findSource:String->Void) {
        this.hasSource = hasSource;
        this.findSource = findSource;
    }

    public function show():Void {
        selectTab = requested = true;
        open.set(true);
        nextRead = 0;
    }

    public function reset():Void {
        open.set(false);
        hovered = false;
        requested = active = pinned = expanded = wasExpanded = browsing = guideOpen = false;
        station = null;
        previousRecipe = recipe = null;
        view = null;
        collection = null;
        guide = null;
        recipes = null;
        nextRead = 0;
        windows.reset();
    }

    function loadCatalog():Void {
        var data = haxe.Json.parse(haxe.Resource.getString("craft-helper"));
        var rows:Array<Formula> = data.recipes;
        var combinations:Array<Formula> = data.combinations;
        recipes = rows.concat(combinations);
        collection = new CollectionView(rows, data.items);
        guide = new GuideView(new MaterialGuide(data.items, recipes));
        view = new PlanView(data.items, hasSource, findSource);
    }

    function findStation(app:GameApp):Dynamic {
        var gui = windows.gui(app);
        if (gui == null) return null;
        var list = windows.windows(gui);
        if (list == null) return null;
        var count = windows.count(list);
        if (count < 1 || count > WindowAutoHideSampler.MAX_WINDOWS) return null;
        for (i in 0...count) {
            var window = windows.at(list, i);
            if (window == null) continue;
            var type = hl.Type.getDynamic(window);
            if (type != null && type.kind == hl.Type.TypeKind.HObj && type.getTypeName() == "ui.win.CraftUI"
                    && windows.isOpen(window) && HlxRuntime.resolveField(window,"station") != null)
                return window;
        }
        return null;
    }

    function bindOwner(generation:Int):Void {
        if (owner == generation) return;
        reset();
        owner = generation;
    }

    inline function automaticEnabled():Bool return autoOpen.get();

    public function observe(app:GameApp, now:Float, generation:Int):Void {
        bindOwner(generation);
        if (now < nextRead) return;
        nextRead = now + 0.2;
        var automatic = automaticEnabled();
        if (!automatic && !open.get() && !pinned) {
            station = null;
            active = false;
            return;
        }
        if (!solarflare.HealthCache.identityConfirmed) {
            reset();
            return;
        }
        // Read the live window on every supported layout, independent of patch hashes.
        var next:Dynamic = null;
        try next = findStation(app) catch (_:Dynamic) {}
        if (!observeStation(next, automatic)) return;
        if (!loggedBuild && buildIdentity.advance()) {
            trace("CraftHelper " + Capabilities.diagnostic(buildIdentity.hash == "" ? null : buildIdentity.hash));
            loggedBuild = true;
        }
        Capabilities.inspect(false);
        CraftArt.prepare();
        CraftArt.upload();
        var current:CraftUI = cast next;
        var limit = readSelection(current);
        view.refresh(current, recipes, recipe, limit);
        if (browsing && expanded) collection.refresh(current);
    }

    // Selection updates before the craft request. Only trust a matching batch limit.
    function readSelection(current:Dynamic):Int {
        var selection = Capabilities.selection(HlxRuntime.resolveField(current,"craftPanel"));
        followSelection(selection.id);
        return selection.limit;
    }

    // Entering a different window re-arms auto-open. Closing the helper at an
    // existing station must not reopen it on the next observation.
    function observeStation(next:Dynamic, automatic:Bool):Bool {
        var entered = next != null && next != station;
        var left = next == null && station != null;
        station = next;
        active = next != null;
        if (entered && automatic) open.set(true);
        if (left && !pinned && !requested) {
            open.set(false);
            expanded = wasExpanded = browsing = guideOpen = false;
        }
        if (!open.get() && !pinned) return false;
        if (view == null) loadCatalog();
        if (entered) {
            selectTab = true;
            previousRecipe = null;
            collection.invalidate();
            if (view.goal == null) view.reset();
        }
        if (requested) {
            expanded = true;
            browsing = false;
            guideOpen = !active && view.goal == null;
            requested = false;
        }
        return active;
    }

    function followSelection(selected:String):Void {
        recipe = selected;
        if (recipe != null && recipe != previousRecipe) {
            previousRecipe = recipe;
            if (view.goal == null) {
                selectTab = expanded = true;
                browsing = guideOpen = false;
            }
        }
    }

    public function drawSettings():Void {
        if (ImGui.checkbox(Localization.label("Open at crafting stations##craft_auto"), autoOpen))
            SettingsStore.markDirty();
        ImGui.textWrapped("Select a recipe at a station to see how many you can make, which ingredients to prepare and where to get missing materials. Keep goal follows the same recipe across stations. Pin keeps the last plan visible.");
    }

    public function draw():Void {
        if (!open.get() && !pinned) return;
        if (view == null || requested) return;
        var passive = !open.get();
        if (passive && solarflare.ui.CursorCaptureFix.cursorFree) {
            open.set(true);
            passive = false;
        }
        if (passive && solarflare.ui.HudSuppress.active()) return;
        ImGui.setNextWindowPos(start, ImGuiCond.Once);
        var large = expanded;
        if (large) {
            if (!wasExpanded) ImGui.setNextWindowSize(expandedSize, ImGuiCond.Always);
            ImGui.setNextWindowSizeConstraints(minSize, maxSize);
        } else {
            // Constrain auto-fit so long names wrap and the compact view stays draggable.
            var width = Math.max(380,ImGui.getFontSize()*25);
            foldMin.x = foldMax.x = width;
            ImGui.setNextWindowSizeConstraints(foldMin,foldMax);
            selectTab = true;
        }
        wasExpanded = large;
        Theme.pushStyles();
        var shown = ImGui.begin("Farever   /   Crafting###SolarFlare.CraftHelper", passive ? null : open,
            (passive ? ImGuiWindowFlags.NoInputs : 0) | (large ? 0 : ImGuiWindowFlags.AlwaysAutoResize) | ImGuiWindowFlags.NoCollapse | ImGuiWindowFlags.NoSavedSettings);
        try {
            if (shown) {
                hovered = !passive && ImGui.isWindowHovered(imgui.Enums.ImGuiHoveredFlags.ChildWindows);
                var prefix = !active ? "Last seen - " : view.goal != null ? "Goal - " : "";
                if (!large) {
                    view.folded(prefix);
                    if (ImGui.button(Localization.label("Expand"))) expanded = true;
                    ImGui.sameLine();
                    if (ImGui.button(Localization.label("Collection"))) { browsing = expanded = true; guideOpen = false; collection.invalidate(); }
                    ImGui.sameLine();
                    if (ImGui.button(Localization.label("Materials"))) { guideOpen = expanded = true; browsing = false; }
                } else {
                    var size = ImGui.getWindowSize();
                    expandedSize.x = size.x;
                    expandedSize.y = size.y;
                    UiChrome.heading("Craft Helper");
                    if (ImGui.button(Localization.label("Fold"))) expanded = browsing = guideOpen = false;
                    ImGui.sameLine();
                    if (ImGui.button(pinned ? "Unpin" : "Pin")) pinned = !pinned;
                    if (!guideOpen && !browsing) {
                        if (view.goal != null) {
                            ImGui.sameLine();
                            if (ImGui.button(Localization.label("Follow selection"))) { view.goal = null; view.reset(); }
                        } else if (active && view.total != "Unknown" && recipe != null) {
                            ImGui.sameLine();
                            if (ImGui.button(Localization.label("Keep goal"))) view.goal = recipe;
                        }
                    }
                    ImGui.spacing();
                    var tab = Theme.navigation(browsing ? 1 : guideOpen ? 2 : 0,selectTab);
                    if (tab == 1 && !browsing) collection.invalidate();
                    browsing = tab == 1;
                    guideOpen = tab == 2;
                    selectTab = false;
                    ImGui.spacing();
                    if (guideOpen) guide.draw(view.required);
                    else if (browsing) collection.draw(active);
                    else view.draw(prefix);
                }
            }
        } catch (e:Dynamic) { ImGui.end(); Theme.popStyles(); throw e; }
        ImGui.end();
        Theme.popStyles();
        if (!passive && !open.get()) {
            wasExpanded = false;
            pinned = false;
            browsing = guideOpen = expanded = false;
            view.goal = null;
            view.reset();
        }
    }
}
