package solarflare.craft;

import imgui.ImGui;
import imgui.Structs.ImVec2;
import solarflare.craft.MaterialGuide.GuideEntry;

class GuideView {
    var guide:MaterialGuide;
    var visible:Array<GuideEntry>;
    var search = new hl.Bytes(96);
    var selected = "";
    var hit = new ImVec2(0,1);
    var scrollTop = true;

    public function new(guide:MaterialGuide) {
        this.guide = guide;
        visible = guide.entries;
        search.setUI8(0,0);
    }

    public function draw(required:Map<String,String>) {
        ImGui.setNextItemWidth(Math.max(90,ImGui.getContentRegionAvail().x - ImGui.calcTextSize("Clear").x - 36));
        if (ImGui.inputTextWithHint("##material_search","Material, source or profession",search,96)) {
            var n = 0;
            while (n < 96 && search.getUI8(n) != 0) n++;
            visible = guide.find(n == 0 ? "" : search.toBytes(n).getString(0,n));
            scrollTop = true;
        }
        ImGui.sameLine();
        if (ImGui.button("Clear##material_search")) {
            search.setUI8(0,0);
            visible = guide.entries;
            scrollTop = true;
        }
        ImGui.spacing();
        Theme.list("##MaterialSources","Materials  /  " + visible.length + " of " + guide.entries.length,
            "In plan",ImGui.getFontSize()*5.0,function() {
                if (scrollTop) { ImGui.setScrollY(0); scrollTop = false; }
                if (visible.length == 0) {
                    ImGui.tableNextRow();
                    ImGui.tableNextColumn();
                    ImGui.textWrapped("No matches. Clear the search to see all materials.");
                }
                hit.y = ImGui.getFontSize()*2.7;
                for (entry in visible) {
                    ImGui.tableNextRow(0,ImGui.getFontSize()*2.7);
                    ImGui.tableNextColumn();
                    var x = ImGui.getCursorPosX(), y = ImGui.getCursorPosY();
                    if (ImGui.selectable("##material_"+entry.id,selected == entry.id,
                        imgui.Enums.ImGuiSelectableFlags.SpanAllColumns,hit)) selected = entry.id;
                    ImGui.setCursorPosX(x);
                    ImGui.setCursorPosY(y);
                    CraftArt.row(entry.id,ImGui.getFontSize()*1.55);
                    Theme.label(entry.label,selected == entry.id ? Theme.gold : Theme.text,1.05);
                    Theme.label(entry.hint,Theme.caption,0.92);
                    ImGui.tableNextColumn();
                    Theme.label(required.exists(entry.id) ? required[entry.id] : "-",required.exists(entry.id) ? Theme.gold : Theme.caption);
                }
        });
    }
}
