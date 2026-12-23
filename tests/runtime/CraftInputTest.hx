import imgui.ImGui;
import solarflare.ui.CursorCaptureFix;

@:access(solarflare.ui.CursorCaptureFix)
class CraftInputTest {
    static function frame(editor:Bool, hovered:Bool, free:Bool, mouse:Bool, keys:Bool) {
        CursorCaptureFix.cursorFree = free;
        CursorCaptureFix.beginFrameCapture(editor);
        CursorCaptureFix.finishFrame(editor, hovered);
        if (ImGui.mouse != mouse || ImGui.keyboard != keys || ImGui.block != keys
                || CursorCaptureFix.keyboardCaptureActive != keys || CursorCaptureFix.blockGameKeys != keys)
            throw 'Capture mismatch for editor=$editor helperHover=$hovered free=$free';
    }
    static function main() {
        frame(false, false, true, false, false);
        frame(false, true, true, true, false);
        ImGui.editing = true;
        frame(false, false, true, false, false);
        if (!CursorCaptureFix.typingActive) throw "Active material search lost text protection";
        ImGui.editing = false;
        frame(true, true, true, true, true);
        frame(true, false, true, true, true);
        frame(false, true, false, false, false);
        frame(true, true, false, false, false);
        frame(false, false, true, false, false);
        if (CursorCaptureFix.typingActive) throw "Stale text protection";
        Sys.println("Craft input policy passed");
    }
}
