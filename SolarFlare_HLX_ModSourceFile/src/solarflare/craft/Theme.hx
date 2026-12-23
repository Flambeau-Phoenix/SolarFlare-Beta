package solarflare.craft;

import imgui.ImGui;
import imgui.Enums.ImGuiStyleVar;
import imgui.Enums.ImGuiChildFlags;
import imgui.Enums.ImGuiTableFlags;
import imgui.Enums.ImGuiTableColumnFlags;
import imgui.Enums.ImGuiTableBgTarget;
import imgui.Structs.ImVec2;
import imgui.Enums.ImGuiCol;
import imgui.Structs.ImVec4;

// Scope every style change to this addon. SFimgui is shared with other mods.
class Theme {
    static function rgb(r:Int, g:Int, b:Int) return new ImVec4(r/255, g/255, b/255, 1);
    public static var missing = rgb(255,154,129);
    public static var learned = rgb(127,226,194);
    public static var unknown = rgb(248,207,127);
    public static var text = rgb(240,243,249);
    public static var caption = rgb(188,202,221);
    public static var band = rgb(43,57,76);
    public static var alertBg = rgb(72,48,48);
    public static var gold = rgb(238,196,119);
    public static var sky = rgb(130,220,246);
    public static var rim = rgb(136,153,177);
    static var colors = [
        ImGuiCol.Tab => rgb(32,43,61),
        ImGuiCol.TabHovered => rgb(64,86,110),
        ImGuiCol.TabSelected => rgb(70,57,39),
        ImGuiCol.TabSelectedOverline => gold,
        ImGuiCol.Header => rgb(49,72,94),
        ImGuiCol.HeaderHovered => rgb(53,81,103),
        ImGuiCol.HeaderActive => rgb(75,102,121),
        ImGuiCol.TableHeaderBg => band,
        ImGuiCol.ScrollbarGrab => rgb(101,126,151),
        ImGuiCol.WindowBg => rgb(16,19,28),
        ImGuiCol.ChildBg => rgb(19,27,40),
        ImGuiCol.Border => rim,
        ImGuiCol.Separator => rgb(64,76,96),
        ImGuiCol.TitleBg => rgb(44,54,73),
        ImGuiCol.TitleBgActive => rgb(77,59,36),
        ImGuiCol.Text => text,
        ImGuiCol.TextDisabled => caption,
        ImGuiCol.TableBorderStrong => rim,
        ImGuiCol.TableBorderLight => rgb(51,65,84),
        ImGuiCol.TableRowBg => rgb(29,38,52),
        ImGuiCol.TableRowBgAlt => rgb(39,51,69),
        ImGuiCol.Button => rgb(53,66,87),
        ImGuiCol.ButtonHovered => rgb(73,91,119),
        ImGuiCol.ButtonActive => rgb(85,105,137),
        ImGuiCol.FrameBg => rgb(12,20,33),
        ImGuiCol.PlotHistogram => rgb(45,117,110),
        ImGuiCol.CheckMark => learned
    ];
    static var pushed = 0;
    static var windowPadding = new ImVec2(12,10);
    static var framePadding = new ImVec2(9,5);
    static var cellPadding = new ImVec2(8,6);
    static var fill = new ImVec2(0,0);
    public static function heading(title:String) {
        label(title,gold,1.58);
        if (ImGui.getContentRegionAvail().x > 30*ImGui.getFontSize())
            ImGui.sameLine(ImGui.getWindowSize().x - ImGui.getFontSize()*18);
    }
    public static function pushStyles() {
        for (slot => color in colors) {
            ImGui.pushStyleColor(slot, color);
            pushed++;
        }
        ImGui.pushStyleVar(ImGuiStyleVar.FrameRounding,3.0);
        ImGui.pushStyleVar(ImGuiStyleVar.FrameBorderSize,1.0);
        ImGui.pushStyleVar(ImGuiStyleVar.ChildRounding,3.0);
        ImGui.pushStyleVar(ImGuiStyleVar.ChildBorderSize,2.0);
        ImGui.pushStyleVar(ImGuiStyleVar.WindowPadding,windowPadding);
        ImGui.pushStyleVar(ImGuiStyleVar.FramePadding,framePadding);
        ImGui.pushStyleVar(ImGuiStyleVar.CellPadding,cellPadding);
        ImGui.pushFont(ImGui.getFont(),Math.max(15,ImGui.getFontSize()));
        ImGui.setNextWindowBgAlpha(0.99);
    }
    public static function popStyles() {
        ImGui.popFont();
        ImGui.popStyleVar(7);
        ImGui.popStyleColor(pushed);
        pushed = 0;
    }

    public static function label(value:String, color:ImVec4, scale:Float=1) {
        ImGui.pushFont(ImGui.getFont(),ImGui.getFontSize()*scale);
        ImGui.pushStyleColor(ImGuiCol.Text,color);
        try ImGui.textWrapped(value) catch (e:Dynamic) {
            ImGui.popStyleColor(); ImGui.popFont(); throw e;
        }
        ImGui.popStyleColor();
        ImGui.popFont();
    }

    // A fixed heading and one continuous frame around the scrolling table.
    public static function list(id:String, heading:String, column:String, width:Float, rows:Void->Void) {
        var shown = ImGui.beginChild(id,fill,ImGuiChildFlags.Borders);
        try {
            if (shown && ImGui.beginTable("##rows",2,ImGuiTableFlags.ScrollY | ImGuiTableFlags.RowBg |
                    ImGuiTableFlags.BordersInnerH | ImGuiTableFlags.SizingStretchProp | ImGuiTableFlags.NoSavedSettings)) {
                try {
                    ImGui.tableSetupColumn("Name",ImGuiTableColumnFlags.WidthStretch);
                    ImGui.tableSetupColumn("Detail",ImGuiTableColumnFlags.WidthFixed,width);
                    ImGui.tableSetupScrollFreeze(0,1);
                    ImGui.tableNextRow();
                    ImGui.tableSetBgColor(ImGuiTableBgTarget.RowBg0,ImGui.colorConvertFloat4ToU32(band));
                    ImGui.tableNextColumn();
                    label(heading,gold,1.14);
                    ImGui.tableNextColumn();
                    label(column,caption);
                    rows();
                } catch (e:Dynamic) { ImGui.endTable(); throw e; }
                ImGui.endTable();
            }
        } catch (e:Dynamic) { ImGui.endChild(); throw e; }
        ImGui.endChild();
    }
    static var tabs = ["Crafting Plan","Recipe Collection","Materials"];
    public static function navigation(selected:Int,selectTab:Bool):Int {
        if (!ImGui.beginTabBar("##CraftViews",imgui.Enums.ImGuiTabBarFlags.FittingPolicyScroll)) return selected;
        try {

            for (i in 0...tabs.length) {
                var force = selectTab && selected == i;
                if (ImGui.beginTabItem(tabs[i],null,force ? imgui.Enums.ImGuiTabItemFlags.SetSelected : 0)) {
                    ImGui.endTabItem();
                    if (!selectTab) selected = i;
                }
            }

        } catch (e:Dynamic) { ImGui.endTabBar(); throw e; }
        ImGui.endTabBar();
        return selected;
    }
}
