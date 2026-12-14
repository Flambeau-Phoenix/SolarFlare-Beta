package solarflare.craft;

import imgui.ImGui;
import imgui.Structs.ImVec2;
import solarflare.craft.MaterialGuide.GuideEntry;

class GuideView {
    var guide:MaterialGuide;
    var visible:Array<GuideEntry>;
    var search = new hl.Bytes(96);
    var area = new ImVec2(0,0);
    var scrollTop = true;

    public function new(guide:MaterialGuide) {
        this.guide = guide;
        visible = guide.entries;
        search.setUI8(0,0);
    }

    public function draw() {
        ImGui.setNextItemWidth(Math.max(90,ImGui.getContentRegionAvail().x - 62));
        if (ImGui.inputTextWithHint("##material_search","Material, source or profession",search,96)) {
            var n = 0;
            while (n < 96 && search.getUI8(n) != 0) n++;
            visible = guide.find(n == 0 ? "" : search.toBytes(n).getString(0,n));
            scrollTop = true;
        }
        ImGui.sameLine();
        if (ImGui.smallButton("Clear##material_search")) {
            search.setUI8(0,0);
            visible = guide.entries;
            scrollTop = true;
        }
        ImGui.textDisabled(visible.length + " of " + guide.entries.length + " materials");
        var shown = ImGui.beginChild("##MaterialSources",area);
        try {
            if (shown) {
                if (scrollTop) { ImGui.setScrollY(0); scrollTop = false; }
                if (visible.length == 0) ImGui.textWrapped("No matches. Clear the search to see all materials.");
                for (entry in visible) {
                    ImGui.separator();
                    ImGui.pushTextWrapPos(0);
                    try {
                        ImGui.textColored(Theme.learned,entry.label);
                        ImGui.textWrapped(entry.hint);
                    } catch (e:Dynamic) { ImGui.popTextWrapPos(); throw e; }
                    ImGui.popTextWrapPos();
                }
            }
        } catch (e:Dynamic) { ImGui.endChild(); throw e; }
        ImGui.endChild();
    }
}
