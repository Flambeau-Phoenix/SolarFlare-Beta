package solarflare.craft;

import solarflare.craft.PlanReport.PlanLine;
import imgui.Enums.ImGuiTableFlags;
import imgui.Enums.ImGuiTableColumnFlags;
import imgui.Enums.ImGuiTableBgTarget;
import imgui.Enums.ImGuiStyleVar;
import imgui.Structs.ImVec4;
import imgui.Enums.ImGuiCol;
import solarflare.craft.Planner.Formula;
import imgui.ImGui;
import imgui.Structs.ImVec2;

class PlanView {
    public var title = "Unknown";
    public var total(get,never):String;
    public var summary(get,never):String;
    inline function get_total() return report.total;
    inline function get_summary() return report.summary;
    var items:Dynamic;
    var report:PlanReport;
    var area = new ImVec2(0, 0);
    public var required(get,never):Map<String,String>;
    inline function get_required() return report.required;
    var padding = new ImVec2(7, 6);
    var scrollTop = true;
    var selected = "";
    public var goal:String = null;
    var nextRead = 0.0;
    var signature = "";
    var all = -1;

    final hasSource:String->Bool;
    final findSource:String->Void;

    public function new(items:Dynamic, ?hasSource:String->Bool, ?findSource:String->Void) {
        this.hasSource = hasSource;
        this.findSource = findSource;
        this.items = items;
        report = new PlanReport(items);
    }

    public function reset() {
        selected = "";
        title = "Unknown";
        report = new PlanReport(items);
        nextRead = 0;
    }

    public function refresh(win:ui.win.CraftUI, rows:Array<Formula>, id:String, limit:Int) {
        if (goal != null && id != goal) {
            id = goal;
            limit = -1;
        }
        if (id == null) {
            if (selected != "") reset();
            return;
        }
        var now = Sys.time();
        if (selected == id && limit == all && now < nextRead) return;
        nextRead = now + 0.8;
        if (selected != id) {
            scrollTop = true;
        }
        selected = id;
        all = limit;
        report = new PlanReport(items);
        title = report.name(id);
        try {
            report.build(StationRead.read(win, rows, id), limit, limit < 0 && goal == id);
        } catch (e:Dynamic) {
            report = new PlanReport(items);
            report.alert = "Plan unavailable";
            report.issues.push({label:"Could not read the station",value:"",hint:Std.string(e)});
        }
        #if craft_debug
        var summary = id + " " + report.counts + " " + report.summary;
        if (signature != summary) {
            signature = summary;
            trace("CraftHelper plan " + summary);
        }
        #end
    }

    static function wrapped(text:String, color:ImVec4) {
        ImGui.pushStyleColor(ImGuiCol.Text, color);
        try ImGui.textWrapped(text) catch (e:Dynamic) { ImGui.popStyleColor(); throw e; }
        ImGui.popStyleColor();
    }

    function metric(caption:String, value:String, color:ImVec4, main:Bool) {
        ImGui.tableNextColumn();
        if (main) ImGui.tableSetBgColor(ImGuiTableBgTarget.CellBg,ImGui.colorConvertFloat4ToU32(Theme.band));
        Theme.label(caption,main ? Theme.gold : Theme.caption,0.94);
        var scale = main ? 2.35 : 1.55;
        scale = Math.min(scale,ImGui.getContentRegionAvail().x / Math.max(1,ImGui.calcTextSize(value).x));
        Theme.label(value,value == "?" ? Theme.caption : value == "0" ? Theme.missing : color,Math.max(1,scale));
    }

    function header(prefix:String) {
        if (CraftArt.draw(selected,ImGui.getFontSize()*2.65)) ImGui.sameLine();
        Theme.label(prefix + title,Theme.text,1.4);
        if (report.subtitle != "") Theme.label(report.subtitle,Theme.caption,0.93);
        ImGui.spacing();
        if (ImGui.beginTable("##potential",3,ImGuiTableFlags.SizingStretchSame | ImGuiTableFlags.BordersOuter | ImGuiTableFlags.BordersInnerV)) {
            try {
                ImGui.tableNextRow();
                metric("Ready now",report.immediate,Theme.learned,!report.assisted && report.prepared == report.immediate);
                metric("After prep",report.prepared,Theme.gold,!report.assisted && report.prepared != report.immediate);
                metric("With merchant",report.merchant,Theme.sky,report.assisted);
            } catch (e:Dynamic) { ImGui.endTable(); throw e; }
            ImGui.endTable();
        }
        if (report.assisted) Theme.label(report.counts + "  /  Assumes sufficient coins",Theme.sky,0.94);
        else if (report.counts != "") Theme.label(report.counts,Theme.caption,0.94);
        ImGui.spacing();
    }

    public function folded(prefix:String) {
        if (selected == "") { ImGui.textWrapped("Select a recipe at the station"); return; }
        if (CraftArt.draw(selected,ImGui.getFontSize()*1.65)) ImGui.sameLine();
        Theme.label(prefix + title,Theme.text,1.15);
        Theme.label(report.summary,report.total == "0" ? Theme.missing : Theme.gold,1.35);
        Theme.label("Ready now  " + report.immediate + "     After prep  " + report.prepared + "     Merchant  " + report.merchant,Theme.caption,0.94);
        if (report.issues.length > 0) {
            var issue = report.issues[0];
            Theme.label(issue.label + "  " + issue.value,Theme.missing);
        } else if (report.shopping.length > 0) {
            var buy = report.shopping[0];
            Theme.label("Buy " + buy.value + " x " + buy.label + " at the Guild Merchant",Theme.sky);
        } else if (report.prep.length > 0) {
            var first = report.prep[0];
            Theme.label("Prepare " + first.last + " x " + first.label,Theme.learned);
        }
    }

    // Auto-height cards share a single scroll region. Text wraps in the flexible
    // first column. Quantities keep stable positions down the entire card.
    function card(id:String, heading:String, rows:Array<PlanLine>, middle:String, last:String, color:ImVec4) {
        if (rows.length == 0) return;
        var alert = last == "";
        var materials = id == "##Materials";
        var flags = ImGuiTableFlags.SizingFixedFit | ImGuiTableFlags.BordersOuter |
            ImGuiTableFlags.BordersInnerH | ImGuiTableFlags.RowBg;
        if (!ImGui.beginTable(id,alert ? 2 : materials ? 4 : 3,flags)) return;
        try {
            ImGui.tableSetupColumn("Item",ImGuiTableColumnFlags.WidthStretch);
            var unit = ImGui.getFontSize();
            ImGui.tableSetupColumn("Count",ImGuiTableColumnFlags.WidthFixed,unit * (alert ? 5.6 : 3.6));
            if (!alert) ImGui.tableSetupColumn("Target",ImGuiTableColumnFlags.WidthFixed,unit * 3.9);
            if (materials) ImGui.tableSetupColumn("Short",ImGuiTableColumnFlags.WidthFixed,unit*3.35);
            ImGui.tableNextRow();
            ImGui.tableSetBgColor(ImGuiTableBgTarget.RowBg0,ImGui.colorConvertFloat4ToU32(id == "##Blockers" ? Theme.alertBg : Theme.band));
            ImGui.tableNextColumn();
            Theme.label(heading,Theme.gold,1.14);
            ImGui.tableNextColumn();
            if (middle != "") wrapped(middle,Theme.caption);
            if (!alert) {
                ImGui.tableNextColumn();
                wrapped(last,Theme.caption);
            }
            if (materials) { ImGui.tableNextColumn(); wrapped("Short",Theme.caption); }
            for (row in rows) {
                ImGui.tableNextRow();
                ImGui.tableNextColumn();
                if (row.key != null) CraftArt.row(row.key,unit*1.48);
                wrapped(row.label,Theme.text);
                if (materials && row.shortage == true && row.key != null && hasSource != null
                        && findSource != null && hasSource(row.key)) {
                    if (ImGui.smallButton("Find source##craft_loot_" + row.key)) findSource(row.key);
                }
                if (row.capacity != null) wrapped(row.capacity,Theme.learned);
                if (row.needs == true) wrapped("Needs more materials",Theme.missing);
                if (row.hint != null) wrapped(row.hint,Theme.caption);
                ImGui.tableNextColumn();
                if (row.value != "") wrapped(row.value,row.shortage == true ? Theme.missing :
                    row.pending == true ? Theme.unknown : color);
                if (!alert) {
                    ImGui.tableNextColumn();
                    wrapped(row.last,Theme.text);
                }
                if (materials) {
                    ImGui.tableNextColumn();
                    wrapped(row.gap,row.gap == "?" ? Theme.caption : row.gap == "0" ? Theme.learned :
                        row.shortage == true ? Theme.missing : Theme.unknown);
                }
            }
        } catch (e:Dynamic) { ImGui.endTable(); throw e; }
        ImGui.endTable();
        ImGui.spacing();
    }

    function body() {
        if (scrollTop) { ImGui.setScrollY(0); scrollTop = false; }
        card("##Blockers",report.alert,report.issues,"","",total == "0" ? Theme.missing : Theme.unknown);
        if (report.scope == "") return;
        Theme.label(total == "Unknown" || total == "0" ? report.scope : "Requirements for " + total,Theme.gold,1.16);
        card("##Materials","Ingredients",report.ingredients,"Have","Total",Theme.learned);
        card("##Merchant","Guild Merchant",report.shopping,"Buy","Coins",Theme.unknown);
        if (report.note != "" && !report.assisted) wrapped(report.note,Theme.caption);
        card("##Prep","Craft in order",report.prep,"Ready","Make",Theme.learned);
        if (report.finalStep != "") wrapped(report.finalStep,Theme.caption);
        if (report.hasCapacity) wrapped("Can Craft shows each item's maximum separately. The plan shares ingredients across steps.",Theme.caption);
        card("##Sources","Sources",report.sources,"","",Theme.unknown);
    }

    public function draw(prefix:String) {
        if (selected == "") { ImGui.text("Select a recipe"); return; }
        ImGui.pushStyleVar(ImGuiStyleVar.CellPadding,padding);
        try {
            header(prefix);
            var visible = ImGui.beginChild("Plan###CraftHelper.Plan", area,imgui.Enums.ImGuiChildFlags.Borders);
            try {
                if (visible) body();
            } catch (e:Dynamic) { ImGui.endChild(); throw e; }
            ImGui.endChild();
        } catch (e:Dynamic) { ImGui.popStyleVar(); throw e; }
        ImGui.popStyleVar();
    }
}
