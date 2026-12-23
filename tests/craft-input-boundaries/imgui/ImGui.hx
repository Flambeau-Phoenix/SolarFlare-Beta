package imgui;

typedef ImGuiIO = hl.Abstract<"ImGuiIO">;

/** Record only the input requests made by the production frame policy. */
class ImGui {
    public static var mouse = false;
    public static var keyboard = false;
    public static var block = false;
    public static var editing = false;
    public static function setNextFrameWantCaptureMouse(value:Bool) mouse = value;
    public static function setNextFrameWantCaptureKeyboard(value:Bool) keyboard = value;
    public static function setKeyboardBlock(value:Bool) block = value;
    public static function isAnyItemActive():Bool return editing;
    public static function getIO():ImGuiIO return null;
    public static function clearInput():Void {}
    public static function setWindowFocus(name:String):Void {}
}
