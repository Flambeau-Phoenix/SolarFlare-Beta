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
    var stockBg = new ImVec4(0.10,0.28,0.26,1.0);
    var padding = new ImVec2(7, 4);
    var scrollTop = true;
    var selected = "";
    public var goal:String = null;
    var nextRead = 0.0;
    var all = -1;

    public function new(items:Dynamic) {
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
    }

    static function wrapped(text:String, color:ImVec4) {
        ImGui.pushStyleColor(ImGuiCol.Text, color);
        try ImGui.textWrapped(text) catch (e:Dynamic) { ImGui.popStyleColor(); throw e; }
        ImGui.popStyleColor();
    }

    static function prominent(text:String, color:ImVec4) {
        ImGui.pushFont(ImGui.getFont(), ImGui.getFontSize() * 1.22);
        try wrapped(text,color) catch (e:Dynamic) { ImGui.popFont(); throw e; }
        ImGui.popFont();
    }

    function header(prefix:String) {
        if (ImGui.beginTable("##RecipeHeader",2,ImGuiTableFlags.SizingFixedFit)) {
            try {
                var badge = report.badge;
                ImGui.tableSetupColumn("Recipe",ImGuiTableColumnFlags.WidthStretch);
                ImGui.tableSetupColumn("Output",ImGuiTableColumnFlags.WidthFixed,ImGui.calcTextSize(badge).x * 1.35 + 6);
                ImGui.tableNextRow();
                ImGui.tableNextColumn();
                prominent(prefix + title,Theme.text);
                ImGui.tableNextColumn();
                ImGui.tableSetBgColor(ImGuiTableBgTarget.CellBg,ImGui.colorConvertFloat4ToU32(report.inStock ? stockBg : Theme.band));
                prominent(badge,report.inStock ? Theme.learned : Theme.unknown);
            } catch (e:Dynamic) { ImGui.endTable(); throw e; }
            ImGui.endTable();
        }
        if (report.subtitle != "") wrapped(report.subtitle,Theme.caption);
        if (report.counts != "") wrapped(report.counts,Theme.learned);
        ImGui.separator();
    }

    // Auto-height cards share a single scroll region. Text wraps in the flexible
    // first column. Quantities keep stable positions down the entire card.
    function card(id:String, heading:String, rows:Array<PlanLine>, middle:String, last:String, color:ImVec4) {
        if (rows.length == 0) return;
        var alert = last == "";
        var flags = ImGuiTableFlags.SizingFixedFit | ImGuiTableFlags.BordersOuter |
            ImGuiTableFlags.BordersInnerH | ImGuiTableFlags.RowBg;
        if (!ImGui.beginTable(id,alert ? 2 : 3,flags)) return;
        try {
            ImGui.tableSetupColumn("Item",ImGuiTableColumnFlags.WidthStretch);
            var unit = ImGui.getFontSize();
            ImGui.tableSetupColumn("Count",ImGuiTableColumnFlags.WidthFixed,unit * (alert ? 5.6 : 3.6));
            if (!alert) ImGui.tableSetupColumn("Target",ImGuiTableColumnFlags.WidthFixed,unit * 3.9);
            ImGui.tableNextRow();
            ImGui.tableSetBgColor(ImGuiTableBgTarget.RowBg0,ImGui.colorConvertFloat4ToU32(id == "##Blockers" ? Theme.alertBg : Theme.band));
            ImGui.tableNextColumn();
            wrapped(heading,color);
            ImGui.tableNextColumn();
            if (middle != "") wrapped(middle,Theme.caption);
            if (!alert) {
                ImGui.tableNextColumn();
                wrapped(last,Theme.caption);
            }
            for (row in rows) {
                ImGui.tableNextRow();
                ImGui.tableNextColumn();
                wrapped(row.label,Theme.text);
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
            }
        } catch (e:Dynamic) { ImGui.endTable(); throw e; }
        ImGui.endTable();
        ImGui.spacing();
    }

    function body() {
        if (scrollTop) { ImGui.setScrollY(0); scrollTop = false; }
        card("##Blockers",report.alert,report.issues,"","",total == "0" ? Theme.missing : Theme.unknown);
        if (report.scope == "") return;
        if (!report.inStock || report.shopping.length > 0) wrapped(report.scope,Theme.caption);
        card("##Merchant","Guild Merchant",report.shopping,"Buy","Coins",Theme.unknown);
        if (report.note != "") wrapped(report.note,Theme.caption);
        card("##Prep","Craft in order",report.prep,"Ready","Make",Theme.learned);
        if (report.finalStep != "") wrapped(report.finalStep,Theme.caption);
        card("##Materials","Ingredients",report.ingredients,"Have","Need",Theme.caption);
        if (report.hasCapacity) wrapped("Can Craft shows each item's maximum separately. The plan shares ingredients across steps.",Theme.caption);
        card("##Sources","Sources",report.sources,"","",Theme.unknown);
    }

    public function draw(prefix:String) {
        if (selected == "") { ImGui.text("Select a recipe"); return; }
        ImGui.pushStyleVar(ImGuiStyleVar.CellPadding,padding);
        try {
            header(prefix);
            var visible = ImGui.beginChild("Plan###SolarFlare.Craft.Plan", area);
            try {
                if (visible) body();
            } catch (e:Dynamic) { ImGui.endChild(); throw e; }
            ImGui.endChild();
        } catch (e:Dynamic) { ImGui.popStyleVar(); throw e; }
        ImGui.popStyleVar();
    }
}
