package solarflare.craft;

import solarflare.ui.Localization;

import haxe.io.Path;
import imgui.ImGui;
import imgui.Enums.ImGuiCond;
import imgui.Enums.ImGuiWindowFlags;
import imgui.Structs.ImVec2;
import imgui.ref.BoolRef;
import solarflare.craft.Planner.Formula;
import solarflare.runtime.GameBuildIdentity;
import solarflare.ui.ModPaths;
import solarflare.ui.SettingsStore;
import solarflare.ui.WindowAutoHideEngine;
import solarflare.ui.WindowAutoHideSampler;
import ui.win.CraftUI;

/** CraftHelper 1.1.0 hosted by the SolarFlare panel. All game reads happen in observe. */
class CraftHelper {
    static inline var SUPPORTED = "faa9137e9099147e4916f14949f11aef266c6e68402eb3c9f3af4e8049559fd7";
    public var open = new BoolRef(false);
    public var hovered(default, null) = false;

    // Clear before the overlay pass, including frames where the editor is skipped.
    public inline function beginFrame():Void hovered = false;

    public var autoOpen = new BoolRef(false);
    var identity = new GameBuildIdentity();
    var windows = new WindowAutoHideEngine();
    var checkedStandalone = false;
    var standalone = false;
    var owner = -1;
    var nextRead = 0.0;
    var station:Dynamic;
    var recipe:String;
    var previousRecipe:String;
    var active = false;
    var pinned = false;
    var expanded = false;
    var wasExpanded = false;
    var browsing = false;
    var guideOpen = false;
    var requested = false;
    var view:PlanView;
    var collection:CollectionView;
    var guide:GuideView;
    var recipes:Array<Formula>;
    var start = new ImVec2(12,90);
    var expandedSize = new ImVec2(410,510);
    var minSize = new ImVec2(320,350);
    var maxSize = new ImVec2(4096,4096);

    public function new() {}

    public function show():Void {
        requested = true;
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
        view = new PlanView(data.items);
    }

    // The standalone module registers no Registry entry. Check its normal install
    // location once, without modifying it or loading its bytecode into SolarFlare.
    function detectStandalone():Bool {
        var mods = Path.directory(ModPaths.modDir());
        for (path in [Path.join([mods,"CraftHelper","crafthelper.hl"]), Path.join([mods,"crafthelper.hl"])])
            if (sys.FileSystem.exists(path)) return true;
        return false;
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

    inline function automaticEnabled():Bool return autoOpen.get() && !standalone;

    public function observe(app:GameApp, now:Float, generation:Int):Void {
        bindOwner(generation);
        if (!checkedStandalone) {
            standalone = detectStandalone();
            checkedStandalone = true;
        }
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
        if (!identity.advance()) return;
        var next:Dynamic = null;
        if (identity.hash == SUPPORTED) {
            try next = findStation(app) catch (_:Dynamic) {}
        }
        if (!observeStation(next, automatic)) return;
        var current:CraftUI = cast next;
        var selected:String = null;
        var limit = -1;
        try {
            var panel = current.craftPanel;
            if (panel != null && panel.selectedEntry != null && panel.request != null) {
                var id = panel.request.craft;
                if (id != null && panel.selectedEntry.craft != null && panel.selectedEntry.craft.item == id) {
                    limit = panel.selectedEntry.maxCount;
                    selected = id;
                }
            }
        } catch (_:Dynamic) {}
        followSelection(selected);
        view.refresh(current, recipes, recipe, limit);
        if (browsing && expanded) collection.refresh(current);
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
                expanded = true;
                browsing = guideOpen = false;
            }
        }
    }

    public function drawSettings():Void {
        if (standalone)
            ImGui.textWrapped("Standalone CraftHelper found. It handles automatic station popups. Open the built-in helper here whenever you need it.");
        else if (ImGui.checkbox(Localization.label("Open at crafting stations##craft_auto"), autoOpen))
            SettingsStore.markDirty();
        ImGui.textWrapped("Select a recipe at a station to see how many you can make, which ingredients to prepare and where to get missing materials. Keep goal follows the same recipe across stations. Pin keeps the last plan visible.");
        if (identity.done && identity.hash != SUPPORTED)
            ImGui.textWrapped("Station reading is unavailable for this game build. You can still search Materials.");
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
        }
        wasExpanded = large;
        Theme.begin();
        var shown = ImGui.begin("Craft Helper###SolarFlare.CraftHelper", passive ? null : open,
            (passive ? ImGuiWindowFlags.NoInputs : 0) | (large ? 0 : ImGuiWindowFlags.AlwaysAutoResize) | ImGuiWindowFlags.NoCollapse | ImGuiWindowFlags.NoSavedSettings);
        try {
            if (shown) {
                hovered = !passive && ImGui.isWindowHovered(imgui.Enums.ImGuiHoveredFlags.ChildWindows);
                var prefix = !active ? "Last seen - " : view.goal != null ? "Goal - " : "";
                var amount = recipe == null && active && view.goal == null ? "" : "  |  " + view.summary;
                var title = active && recipe == null && view.goal == null ? "Select a recipe" : view.title;
                if (!large) {
                    if (ImGui.button(prefix + title + amount + "###Recipe")) expanded = true;
                    if (ImGui.smallButton(Localization.label("Collection"))) {
                        browsing = expanded = true;
                        if (active) collection.invalidate();
                    }
                    ImGui.sameLine();
                    if (ImGui.smallButton(Localization.label("Materials"))) guideOpen = expanded = true;
                } else {
                    var size = ImGui.getWindowSize();
                    expandedSize.x = size.x;
                    expandedSize.y = size.y;
                    if (ImGui.smallButton(Localization.label("Fold"))) expanded = browsing = guideOpen = false;
                    ImGui.sameLine();
                    if (ImGui.smallButton(browsing ? "Back to plan" : "Collection")) {
                        guideOpen = false;
                        browsing = !browsing;
                        if (browsing && active) collection.invalidate();
                    }
                    ImGui.sameLine();
                    if (ImGui.smallButton(guideOpen ? "Plan" : "Materials")) {
                        guideOpen = !guideOpen;
                        browsing = false;
                    }
                    if (size.x >= 21 * ImGui.getFontSize()) ImGui.sameLine();
                    if (ImGui.smallButton(pinned ? "Unpin" : "Pin")) pinned = !pinned;
                    if (!guideOpen && !browsing && view.goal != null) {
                        if (size.x >= 32 * ImGui.getFontSize() || size.x < 21 * ImGui.getFontSize()) ImGui.sameLine();
                        if (ImGui.smallButton(Localization.label("Follow selection"))) { view.goal = null; view.reset(); }
                    } else if (!guideOpen && !browsing && active && view.total != "Unknown" && recipe != null) {
                        if (size.x >= 32 * ImGui.getFontSize() || size.x < 21 * ImGui.getFontSize()) ImGui.sameLine();
                        if (ImGui.smallButton(Localization.label("Keep goal"))) view.goal = recipe;
                    }

                    ImGui.spacing();
                    if (browsing || guideOpen) {
                        ImGui.pushFont(ImGui.getFont(), ImGui.getFontSize() * 1.25);
                        try ImGui.textWrapped(guideOpen ? "Material sources" : "Recipe collection")
                        catch (e:Dynamic) { ImGui.popFont(); throw e; }
                        ImGui.popFont();
                        ImGui.separator();
                        if (guideOpen) guide.draw(); else collection.draw(active);
                    } else view.draw(prefix);
                }
            }
        } catch (e:Dynamic) { ImGui.end(); Theme.end(); throw e; }
        ImGui.end();
        Theme.end();
        if (!passive && !open.get()) {
            wasExpanded = false;
            pinned = false;
            browsing = guideOpen = expanded = false;
            view.goal = null;
            view.reset();
        }
    }
}
