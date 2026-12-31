package solarflare.ui;

/** Match the actual player interaction popup, regardless of the key bound to it. */
class PlayerMenuVisibility {
	static var menu:Dynamic;
	public static var active(default, null) = false;

	public static function opened(result:Dynamic):Void {
		menu = result;
		active = result != null;
	}

	public static function observe(app:GameApp):Void {
		if (menu == null) return;
		try {
			var gui = app == null ? null : app.gui;
			if (gui != null && gui.contextMenu == menu && gui.hasContextMenu()) return;
		} catch (_:Dynamic) {}
		opened(null);
	}
}
