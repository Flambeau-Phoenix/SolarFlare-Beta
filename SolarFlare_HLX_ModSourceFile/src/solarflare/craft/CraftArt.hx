package solarflare.craft;

import imgui.ImGui;
import imgui.Structs.ImVec2;

// A single optional atlas. Decode once during initialization, upload on the first station frame.
class CraftArt {
    static var size = new ImVec2(0,0);
    static var uv0 = new ImVec2(0,0);
    static var uv1 = new ImVec2(0,0);
    static var prepared = false;
    static var frames:Dynamic;
    static var pixels:haxe.io.Bytes;
    static var texture:hl.I64 = 0;
    public static function prepare() {
        if (prepared) return;
        prepared = true;
        try {
            var data = haxe.Resource.getBytes("craft-icons");
            if (data == null) return;
            var png = new format.png.Reader(new haxe.io.BytesInput(data)).read();
            var header = format.png.Tools.getHeader(png);
            if (header.width != 1024 || header.height != 1024) return;
            var rgba = format.png.Tools.extract32(png);
            for (i in 0...1048576) {
                var j = i * 4;
                var b = rgba.get(j);
                rgba.set(j,rgba.get(j+2));
                rgba.set(j+2,b);
            }
            frames = haxe.Json.parse(haxe.Resource.getString("craft-frames"));
            pixels = rgba;
        } catch (_:Dynamic) trace("CraftHelper icons unavailable");
    }
    public static function upload() {
        if (pixels == null) return;
        var data = pixels;
        pixels = null;
        try texture = ImGui.registerTexture(data.getData(),1024,1024,4096) catch (_:Dynamic) {}
    }
    public static function row(key:String,side:Float) {
        if (texture == 0) return;
        if (!draw(key,side)) {
            size.x = size.y = side;
            ImGui.dummy(size);
        }
        ImGui.sameLine();
    }
    public static function draw(key:String, side:Float):Bool {
        if (texture == 0 || key == null) return false;
        var i:Null<Int> = Reflect.field(frames,key);
        if (i == null || i < 0 || i >= 484) return false;
        var x = (i%22)*46+1, y = Std.int(i/22)*46+1;
        size.x = size.y = side;
        uv0.x = x/1024; uv0.y = y/1024;
        uv1.x = (x+44)/1024; uv1.y = (y+44)/1024;
        ImGui.image(texture,size,uv0,uv1);
        return true;
    }
}
