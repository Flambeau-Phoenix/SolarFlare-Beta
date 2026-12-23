package solarflare.craft;

import solarflare.craft.Planner.Formula;
import imgui.ImGui;
import imgui.Structs.ImVec2;
import imgui.Structs.ImVec4;
import imgui.ref.BoolRef;

class CollectionView {
    var rows:Array<Formula>;
    var items:Dynamic;
    var book:RecipeBook;
    var levels:Map<String,Int> = [];
    var filter = RecipeBook.MISSING;
    var labels = ["Missing", "Learned", "Unknown", "All"];
    var area = new ImVec2(0, 0);
    var scope = "";
    var nextRead = 0.0;
    var allJobs = new BoolRef(false);
    var drops = new BoolRef(true);
    var accent = new ImVec4(0.50, 0.89, 0.81, 1);
    var bar = new ImVec2(-1, 16);
    var lastReport = "";

    public function new(rows:Array<Formula>, items:Dynamic) {
        this.rows = rows;
        this.items = items;
    }

    public function invalidate() {
        nextRead = 0;
        book = null;
    }

    public function refresh(win:ui.win.CraftUI) {
        var job = "";
        try {
            if (!allJobs.get() && win.job != null && win.job.id != null) job = win.job.id;
        } catch (_:Dynamic) {}
        var now = Sys.time();
        if (book != null && job == scope && now < nextRead) return;
        scope = job;
        nextRead = now + 3;
        levels = [];
        var known:Map<String,Bool> = [];
        var readable:Map<String,Bool> = [];
        try {
            if (!Capabilities.live.learned) throw "Recipe access unavailable";
            var hero = win.get_myHero();
            if (hero == null || hero.specialization == null || hero.specialization.jobs == null)
                throw "No specialization";
            var spec = hero.specialization;
            for (r in rows) {
                if (scope != "" && scope != r.job) continue;
                if (drops.get() && r.drop == null) continue;
                if (!readable.exists(r.job)) {
                    readable[r.job] = false;
                    try {
                        var state = spec.getJob(r.job);
                        if (state != null) {
                            levels[r.job] = state.level;
                            readable[r.job] = state.learnedCrafts != null;
                        }
                    } catch (_:Dynamic) {}
                }
                if (readable[r.job]) {
                    try known[r.item] = spec.hasJobCraft(r.job, r.item)
                    catch (_:Dynamic) {}
                }
            }
        } catch (_:Dynamic) {}
        book = new RecipeBook(rows, scope, known, drops.get());
        #if craft_debug
        var report = (drops.get() ? "drops " : "all ") + scope + " missing/learned/unknown/total " + book.counts.join("/");
        if (report != lastReport) {
            trace("CraftHelper collection " + report);
            lastReport = report;
        }
        #end
    }

    function name(id:String):String {
        var row = Reflect.field(items, id);
        return row == null ? id : row.name;
    }

    public function draw(active:Bool) {
        if (book == null) {
            ImGui.text("Open the station to read recipes");
            return;
        }
        var total = book.counts[RecipeBook.ALL];
        var learned = book.counts[RecipeBook.LEARNED];
        var title = scope == "" ? "All professions" : scope;
        Theme.label(title + (drops.get() ? "  /  Drops" : "  /  Recipes"),Theme.gold,1.25);
        ImGui.progressBar(total > 0 ? learned / total : 0, bar, learned + " / " + total + " learned");
        if (active) {
            var changed = ImGui.checkbox("Drops only", drops);
            ImGui.sameLine();
            if (ImGui.checkbox("All professions", allJobs) || changed) {
                invalidate();
                return;
            }
        }
        ImGui.textColored(Theme.missing, "[!] " + book.counts[RecipeBook.MISSING] + " missing");
        ImGui.sameLine();
        ImGui.textColored(Theme.unknown, "[?] " + book.counts[RecipeBook.UNKNOWN] + " unknown");
        for (i in 0...labels.length) {
            if (i > 0) ImGui.sameLine();
            if (i == filter) ImGui.textColored(stateColor(i), labels[i]);
            else if (ImGui.smallButton(labels[i])) filter = i;
        }
        ImGui.spacing();
        Theme.list("CollectionList" + filter + scope + drops.get(),"Recipe journal","Status",ImGui.getFontSize()*5.6,function() {
            if (book.counts[filter] == 0) {
                ImGui.tableNextRow();
                ImGui.tableNextColumn();
                ImGui.textWrapped(filter == RecipeBook.MISSING && book.counts[RecipeBook.UNKNOWN] > 0
                    ? "No confirmed missing recipes. Check Unknown." : "No recipes in this view.");
            }
            var group = "";
            for (entry in book.entries) {
                if (filter != RecipeBook.ALL && entry.state != filter) continue;
                var r = entry.recipe;
                if (group != r.job) {
                    group = r.job;
                    var level = levels[group];
                    ImGui.tableNextRow();
                    ImGui.tableSetBgColor(imgui.Enums.ImGuiTableBgTarget.RowBg0,ImGui.colorConvertFloat4ToU32(Theme.band));
                    ImGui.tableNextColumn();
                    Theme.label(group,Theme.gold,1.08);
                    ImGui.tableNextColumn();
                    ImGui.text("Lv " + (level == null ? "?" : Std.string(level)));
                }
                ImGui.tableNextRow(0,ImGui.getFontSize()*2.6);
                ImGui.tableNextColumn();
                CraftArt.row(r.item,ImGui.getFontSize()*1.55);
                Theme.label(r.unlockName != null ? r.unlockName : name(r.item),Theme.text,1.05);
                var subtitle = "Lv " + r.level;
                if (r.drop != null) subtitle += "   " + r.drop;
                else if (r.unlockSource != null) subtitle += "   Source unknown";
                Theme.label(subtitle,Theme.caption,0.92);
                if (r.drop == "World loot" && ImGui.isItemHovered())
                    ImGui.setTooltip("World crates and humanoids roll for profession recipes. Individual drops are unconfirmed.");
                ImGui.tableNextColumn();
                Theme.label(labels[entry.state],stateColor(entry.state));
            }
        });
    }

    static function stateColor(state:Int):ImVec4 {
        return switch (state) {
            case RecipeBook.MISSING: Theme.missing;
            case RecipeBook.LEARNED: Theme.learned;
            case RecipeBook.UNKNOWN: Theme.unknown;
            default: Theme.text;
        }
    }
}
