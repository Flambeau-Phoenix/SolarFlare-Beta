package solarflare.ui;

/** Optional helper. Earlier installations can still show and edit unrotated artwork. */
class CanvasImageRotation {
	public static var available(default, null) = false;
	#if hl
	static var checked = false;
	@:hlNative("?sfcanvas", "canvas_rotation_init")
	static function init():Bool return false;
	@:hlNative("?sfcanvas", "canvas_image")
	public static function draw(texture:hl.I64, w:Single, h:Single, cx:Single, cy:Single, degrees:Single):Void {}

	public static function observe():Void {
		if (checked) return;
		checked = true;
		try available = hl.Api.isPrimLoaded(init) && hl.Api.isPrimLoaded(draw) && init()
		catch (_:Dynamic) available = false;
	}
	#end
}
