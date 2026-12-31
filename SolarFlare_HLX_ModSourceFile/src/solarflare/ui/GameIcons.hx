package solarflare.ui;

import format.png.Reader;
import format.png.Tools;
import haxe.io.BytesInput;
import haxe.io.Path;
import solarflare.cdb.ItemIconCatalog;
#if hl
import imgui.Enums.ImGuiStyleVar;
import imgui.ImGui;
#end
import sys.FileSystem;
import sys.io.File;

#if hl
typedef TextureHandle = hl.I64;
#else
typedef TextureHandle = Dynamic;
private typedef Single = Float;
#end

class AtlasFrame {
	public var key:String;
	public var x:Float;
	public var y:Float;
	public var w:Float;
	public var h:Float;
	public var u0:Single;
	public var v0:Single;
	public var u1:Single;
	public var v1:Single;
	/** Owning atlas texture — required when multiple atlas.png files are merged. */
	public var tex:TextureHandle;

	public function new(key:String, x:Float, y:Float, w:Float, h:Float, atlasW:Float, atlasH:Float, tex:TextureHandle = 0) {
		this.key = key;
		this.x = x;
		this.y = y;
		this.w = w;
		this.h = h;
		this.tex = tex;
		this.u0 = atlasW > 0 ? (x / atlasW) : 0;
		this.v0 = atlasH > 0 ? (y / atlasH) : 0;
		this.u1 = atlasW > 0 ? ((x + w) / atlasW) : 1;
		this.v1 = atlasH > 0 ? ((y + h) / atlasH) : 1;
	}
}

/**
 * Loads official skill/status PNGs via ImGui.registerTexture / ImGui.image.
 * Atlas1 contains skill art, atlas2 contains unit portraits, atlas3 contains custom UI art.
 * Callers fall back to DrawList glyphs when a PNG is missing.
 * Gate with AlertBlit.ENABLED (see docs/deadly-rift-mods/BLIT_READINESS.md).
 */
class GameIcons {
	/** registerTexture / image — flip with AlertBlit.ENABLED. */
	public static inline var ENABLED:Bool = true;
	static var cache = new Map<String, TextureHandle>();
	static var failed = new Map<String, Bool>();
	static var requested = new Map<String, Bool>();
	static var pending:Array<String> = [];
	static var searchDirs:Array<String> = null;

	public static function hasPending():Bool return pending.length > 0;

	static var atlasMap:Map<String, AtlasFrame> = null;
	/** @deprecated Kept for diagnostics; prefer AtlasFrame.tex after multi-atlas merge. */
	static var atlasTex:TextureHandle = 0;
	static var atlasAttempted = false;
	/** True once every planned sheet decoded; resetSearchDirs then keeps the textures instead of decoding again. */
	static var atlasComplete = false;
	/** Consumable status id -> consumable_* art key, resolved in observe so draw stays map-only. */
	static var statusAliases = new Map<String, String>();
	static var atlasSheetCount:Int = 0;

	/** Custom images only: outline loops of the visible shape, in the image's unit square (see AuraAlphaContour). */
	static var contours = new Map<String, Array<Array<Float>>>();
	static var dimW = new Map<String, Int>();
	static var dimH = new Map<String, Int>();
	static var customErrors=new Map<String,String>();
	public static function customImageError(id:String):String { var message=id==null ? null : customErrors.get(id.toLowerCase()); return message==null ? "" : message; }

	public static var lastRequestedKey:String = null;
	public static var lastFailedKey:String = null;

	public static inline var PRAYER_SMITE = "Priest_Prayer_Smite";
	public static inline var PRAYER_LIFE = "Priest_Prayer_Life";
	public static inline var PRAYER_SHIELD = "Priest_Prayer_Shield";
	public static inline var CHAINCAST = "Mage_Talent_Chaincast_Accum_Status";
	public static inline var CHAINCAST_FALLBACK = "Mage_Talent_Chaincast_Status";
	public static inline var RIFT_SUN = "rift-sun";
	public static inline var RIFT_TIMER_BG = "rifttimerbg";
	public static inline var COMBO_POINT = "Rogue_ComboPoints";
	public static inline var COMBO_MAX = "Rogue_ComboMax";
	public static inline var RESOURCE_MAX = "resource-max";
	public static inline var CHROME_SUN = "chrome-sun";
	public static inline var HUB_LOGO = "solarflarefulllogo";
	public static inline var F6_MENU = "cfg_f6";

	public static function prayerId(kind:String):String {
		if (kind == "smite")
			return PRAYER_SMITE;
		if (kind == "life")
			return PRAYER_LIFE;
		if (kind == "shield")
			return PRAYER_SHIELD;
		return "";
	}

	public static function initAtlas():Void {
		if (atlasAttempted)
			return;
		atlasAttempted = true;
		ItemIconCatalog.keep();
		atlasMap = new Map<String, AtlasFrame>();
		atlasTex = 0;
		atlasSheetCount = 0;
		ensureDirs();
		if (searchDirs == null)
			return;
		var loadedSheets = new Map<String, Bool>();
		var plan = atlasLoadPlan(searchDirs);
		for (entry in plan)
			tryLoadAtlasPair(entry.root, entry.stem, loadedSheets);
		// A current atlas family loads exactly its planned sheets; a partial or legacy set stays retryable.
		atlasComplete = plan.length > 0 && atlasSheetCount == plan.length;
	}

	/** A current atlas1 selects its whole family; stale legacy sheets cannot fill it in. */
	static function atlasLoadPlan(dirs:Array<String>):Array<{root:String, stem:String}> {
		var ordered = prioritizeAssetsIcons(dirs);
		for (root in ordered) {
			if (FileSystem.exists(Path.join([root, "atlas1.json"])) && FileSystem.exists(Path.join([root, "atlas1.png"])))
				return [{root:root, stem:"atlas3"}, {root:root, stem:"atlas1"}, {root:root, stem:"atlas2"}, {root:root, stem:"atlas_consumables"}];
		}
		// Compatibility with older installs that only have atlas.png.
		var plan:Array<{root:String, stem:String}> = [];
		for (root in ordered)
			for (stem in ["atlas3", "atlas", "atlas2", "atlas_consumables"])
				plan.push({root:root, stem:stem});
		return plan;
	}

	static function prioritizeAssetsIcons(dirs:Array<String>):Array<String> {
		var preferred:Array<String> = [];
		var rest:Array<String> = [];
		for (d in dirs) {
			if (d == null)
				continue;
			var low = d.toLowerCase();
			if (StringTools.endsWith(low, "assets\\icons") || StringTools.endsWith(low, "assets/icons"))
				preferred.push(d);
			else
				rest.push(d);
		}
		return preferred.concat(rest);
	}

	static function tryLoadAtlasPair(root:String, stem:String, loadedSheets:Map<String, Bool>):Void {
		var jsonPath = Path.join([root, stem + ".json"]);
		var pngPath = Path.join([root, stem + ".png"]);
		try {
			if (!FileSystem.exists(jsonPath) || !FileSystem.exists(pngPath))
				return;
		} catch (_:Dynamic) {
			return;
		}
		var sheetKey = pngPath.toLowerCase();
		if (loadedSheets.exists(sheetKey))
			return;
		loadedSheets.set(sheetKey, true);
		loadAtlasSheet(jsonPath, pngPath, stem);
	}

	/** Per-sheet load cost (JSON parse + PNG decode + texture register), shown in diagnostics. */
	static var atlasTimings:Array<String> = [];
	/** Optional sheets (not in the startup plan) by stem: true once decoded, false while absent. */
	static var optionalSheets = new Map<String, Bool>();

	/**
	 * Decode one optional sheet beside the main atlas on first use (e.g. "atlas_loot"). Observe-phase only:
	 * it reads the disk and registers a texture. Idempotent; a missing sheet is retried after resetSearchDirs.
	 */
	public static function ensureSheet(stem:String):Bool {
		if (!ENABLED || stem == null || stem.length == 0)
			return false;
		if (optionalSheets.exists(stem))
			return optionalSheets.get(stem);
		initAtlas();
		ensureDirs();
		optionalSheets.set(stem, false);
		if (atlasMap == null || searchDirs == null)
			return false;
		var before = atlasSheetCount;
		var loadedSheets = new Map<String, Bool>();
		for (root in prioritizeAssetsIcons(searchDirs)) {
			tryLoadAtlasPair(root, stem, loadedSheets);
			if (atlasSheetCount > before)
				break;
		}
		var loaded = atlasSheetCount > before;
		optionalSheets.set(stem, loaded);
		return loaded;
	}

	static function loadAtlasSheet(jsonPath:String, pngPath:String, stem:String = "atlas"):Void {
		var started = haxe.Timer.stamp();
		try {
			var parsed:Dynamic = haxe.Json.parse(File.getContent(jsonPath));
			var framesObj:Dynamic = Reflect.field(parsed, "frames");
			if (framesObj == null)
				return;
			var textureKey = stem + ":" + Path.withoutDirectory(Path.directory(pngPath));
			var tex = loadFilePng(pngPath, textureKey);
			if (tex == 0)
				return;
			if (atlasTex == (0:TextureHandle))
				atlasTex = tex;
			atlasSheetCount++;
			indexAtlasFrames(framesObj, tex, dimW.get(textureKey), dimH.get(textureKey));
			atlasTimings.push(stem + " " + Std.string(Std.int((haxe.Timer.stamp() - started) * 1000)) + "ms " + Std.string(dimW.get(textureKey)) + "x" + Std.string(dimH.get(textureKey)));
		} catch (_:Dynamic) {}
	}

	/** Index source keys and aliases with their owning texture and validated UV bounds. */
	static function indexAtlasFrames(framesObj:Dynamic, tex:TextureHandle, atlasW:Int, atlasH:Int):Void {
		for (field in Reflect.fields(framesObj)) {
			var f:Dynamic = Reflect.field(framesObj, field);
			if (f == null)
				continue;
			var x:Float = Std.parseFloat(Std.string(Reflect.field(f, "x")));
			var y:Float = Std.parseFloat(Std.string(Reflect.field(f, "y")));
			var w:Float = Std.parseFloat(Std.string(Reflect.field(f, "w")));
			var h:Float = Std.parseFloat(Std.string(Reflect.field(f, "h")));
			var aw:Float = Std.parseFloat(Std.string(Reflect.field(f, "atlas_w")));
			var ah:Float = Std.parseFloat(Std.string(Reflect.field(f, "atlas_h")));
			if (!Math.isFinite(x) || !Math.isFinite(y) || !Math.isFinite(w) || !Math.isFinite(h)
				|| aw != atlasW || ah != atlasH || x < 0 || y < 0 || w <= 0 || h <= 0
				|| x + w > atlasW || y + h > atlasH)
				continue;
			var frame = new AtlasFrame(field, x, y, w, h, aw, ah, tex);
			// Custom art is indexed first; equivalent IDs keep distinct aliases.
			if (!atlasMap.exists(field))
				atlasMap.set(field, frame);
			if (StringTools.endsWith(field, ".png")) {
				var baseKey = field.substr(0, field.length - 4);
				if (!atlasMap.exists(baseKey))
					atlasMap.set(baseKey, frame);
			}
		}
	}

	static inline function atlasHandle(frame:AtlasFrame):TextureHandle {
		if (frame == null)
			return 0;
		if (frame.tex != (0:TextureHandle))
			return frame.tex;
		return atlasTex;
	}

	public static function getFrame(id:String):AtlasFrame {
		if (atlasMap != null && id != null) {
			if (atlasMap.exists(id))
				return atlasMap.get(id);
			if (atlasMap.exists(id + ".png"))
				return atlasMap.get(id + ".png");
			// Shared pixels may be owned by a different category. The direct key above
			// always wins, including custom UI art loaded from atlas3.
			var item = ItemIconCatalog.find(id);
			if (item != null && atlasMap.exists(item.key)) return atlasMap.get(item.key);
			var alias = statusAliases.get(id);
			if (alias != null) {
				if (atlasMap.exists(alias))
					return atlasMap.get(alias);
				if (atlasMap.exists(alias + ".png"))
					return atlasMap.get(alias + ".png");
			}
		}
		return null;
	}

	/** True when a baked atlas frame backs this key. Map lookups only — safe in draw. */
	public static function hasKey(id:String):Bool {
		return id != null && id.length > 0 && getFrame(id) != null;
	}

	/** Item pages may be known before the first observe-phase texture load. */
	public static function canResolve(id:String):Bool {
		return hasKey(id) || ItemIconCatalog.find(id) != null;
	}

	public static function get(id:String):TextureHandle {
		if (!ENABLED)
			return 0;
		if (id == null || id.length == 0)
			return 0;
		lastRequestedKey = id;
		return resolveTexture(id, getFrame(id));
	}

	static function resolveTexture(id:String, frame:AtlasFrame):TextureHandle {
		var atex = atlasHandle(frame);
		if (frame != null && atex != (0:TextureHandle)) {
			dimW.set(id, Std.int(frame.w));
			dimH.set(id, Std.int(frame.h));
			return atex;
		}
		if (failed.exists(id))
			return 0;
		if (cache.exists(id))
			return cache.get(id);
		request(id);
		return 0;
	}

	/** File validation alone does not guarantee a usable GPU texture. Requests are drained in observe. */
	public static function customPickState(stem:String):String {
		var state = CustomImages.stateOf(stem);
		if (state == "") return "Image file is unavailable. Refresh the library.";
		if (state == "conforming") return "Converting image...";
		if (state != "ready") return state;
		return get(CustomImages.key(stem)) == (0:TextureHandle) ? "Loading texture..." : "ready";
	}

	/** Queue-only from draw; actual file/PNG/texture work runs in observe(). */
	public static var preloadRevision(default,null):Int = 0;

	/** Reserve the bulk of the normal queue for visible UI. False means retry this key next frame. */
	public static function queueAhead(id:String):Bool {
		if (!ENABLED || id == null || id.length == 0 || cache.exists(id) || failed.exists(id) || requested.exists(id)) return true;
		if (pending.length >= 12) return false;
		get(id);
		return true;
	}

	/** After a draw miss, distinguish an outstanding upload from a confirmed missing file. */
	public static inline function waitingForTexture(id:String):Bool {
		return ENABLED && id != null && id.length > 0 && !failed.exists(id) && !cache.exists(id);
	}

	static function request(id:String):Void {
		if (id == null || id.length == 0 || requested.exists(id) || pending.length >= 128)
			return;
		requested.set(id, true);
		pending.push(id);
	}

	/** Explicit observe-phase load for known assets. */
	public static function preload(id:String):TextureHandle {
		if (!ENABLED || id == null || id.length == 0)
			return 0;
		initAtlas();
		var frame = getFrame(id);
		if (frame == null) {
			var item = ItemIconCatalog.find(id);
			if (item != null && (item.sheet == "atlas_loot" || StringTools.startsWith(item.sheet, "atlas_items_"))) {
				ensureSheet(item.sheet);
				frame = getFrame(id);
			}
		}
		var atex = atlasHandle(frame);
		if (frame != null && atex != (0:TextureHandle)) {
			dimW.set(id, Std.int(frame.w));
			dimH.set(id, Std.int(frame.h));
			requested.remove(id);
			return atex;
		}
		if (frame == null && resolveStatusAlias(id)) {
			frame = getFrame(id);
			atex = atlasHandle(frame);
			if (frame != null && atex != (0:TextureHandle)) {
				dimW.set(id, Std.int(frame.w));
				dimH.set(id, Std.int(frame.h));
				requested.remove(id);
				return atex;
			}
		}
		if (cache.exists(id)) {
			requested.remove(id);
			return cache.get(id);
		}
		if (failed.exists(id)) {
			requested.remove(id);
			return 0;
		}
		var tex = loadPng(id);
		if (tex == 0 && id == CHAINCAST)
			tex = loadPng(CHAINCAST_FALLBACK);
		if (tex == 0 && id == RIFT_TIMER_BG)
			tex = loadPng(RIFT_SUN);
		if (tex == 0 && id == "menubutton")
			tex = loadPng("cfg_f6");
		if (tex == 0 && id == "RiftModsButtonNew_Test")
			tex = loadPng("cfg_f7");
		if (tex == 0) {
			lastFailedKey = id;
			failed.set(id, true);
			if (StringTools.startsWith(id, CustomImageKey.PREFIX)) {
				if (customImageError(id).length == 0) customErrors.set(id.toLowerCase(), "The image could not be loaded as a texture.");
				CustomImages.rejectLoaded(CustomImageKey.stemOf(id));
			}
			requested.remove(id);
			return 0;
		}
		cache.set(id, tex);
		requested.remove(id);
		return tex;
	}

	/**
	 * A consumable's status id (e.g. Whetstone_Status) has no art of its own; its item art is
	 * consumable_<item>. Records that mapping once so every caller resolves it, not just those
	 * that consult ConsumableCatalog themselves. Observe-phase only.
	 */
	static function resolveStatusAlias(id:String):Bool {
		if (statusAliases.exists(id))
			return true;
		var entry = solarflare.cdb.ConsumableCatalog.findByStatus(id);
		if (entry == null || atlasMap == null)
			return false;
		var art = solarflare.cdb.ConsumableCatalog.iconKey(entry.id);
		var frame = getFrame(art);
		if (frame == null) return false;
		statusAliases.set(id, frame.key);
		failed.remove(id);
		return true;
	}

	/** Drain draw-time requests outside the presentation path. */
	public static function tickPreload(maxPerTick:Int = 24):Void {
		initAtlas();
		var count = 0;
		var start = haxe.Timer.stamp();
		while (pending.length > 0 && count < maxPerTick) {
			var id = pending.shift();
			preload(id);
			count++;
			// Each id is a file read + PNG decode on the render thread: spend a bounded slice per tick, finish next tick.
			if (haxe.Timer.stamp() - start >= PRELOAD_BUDGET_S) break;
		}
	}
	/** Time slice for one preload tick; remaining ids stay queued (always at least one id per tick). */
	static inline var PRELOAD_BUDGET_S:Float = 0.004;

	public static function texW(id:String):Int {
		get(id);
		if (dimW.exists(id))
			return dimW.get(id);
		return 0;
	}

	public static function texH(id:String):Int {
		get(id);
		if (dimH.exists(id))
			return dimH.get(id);
		return 0;
	}

	/** Compatibility accessors used by fixed-viewport custom-art renderers. */
	public static inline function cached(id:String):TextureHandle return get(id);
	public static inline function cachedW(id:String):Int return texW(id);
	public static inline function cachedH(id:String):Int return texH(id);

	/** Preload common UI and launcher icons during observe phase. */
	public static function preloadAll():Void {
		ensureDirs();
		initAtlas();
		var standardKeys = [
			"menubutton", "cfg_f6", "RiftModsButtonNew_Test", "cfg_f7",
			"chrome-sun", "rift-sun", "rifttimerbg", "resource-max", "BlankButton", "solarflarefulllogo",
			PRAYER_SMITE, PRAYER_LIFE, PRAYER_SHIELD,
			CHAINCAST, CHAINCAST_FALLBACK, COMBO_POINT, COMBO_MAX
		];
		for (key in standardKeys) {
			preload(key);
		}
	}

	/** Re-scan asset folders and retry keys that previously failed to resolve. Keeps a complete atlas unless forceAtlas. */
	public static function resetSearchDirs(forceAtlas:Bool = false):Void {
		preloadRevision++;
		searchDirs = null;
		failed = new Map<String, Bool>();
		requested = new Map<String, Bool>();
		pending = [];
		// Decoding the sheets costs seconds and each decode registers new textures, so an intact
		// atlas survives a reload. Pass forceAtlas after replacing sheet files on disk.
		if (atlasComplete && !forceAtlas) {
			// Keep decoded optional sheets (their textures are still registered); retry the absent ones.
			for (stem in Lambda.array({iterator: function() return optionalSheets.keys()}))
				if (!optionalSheets.get(stem))
					optionalSheets.remove(stem);
			return;
		}
		optionalSheets = new Map<String, Bool>();
		atlasAttempted = false;
		atlasComplete = false;
		atlasMap = null;
		atlasTex = 0;
		atlasSheetCount = 0;
		atlasTimings = [];
		statusAliases = new Map<String, String>();
	}

	/** Observe-phase invalidation for custom images only; official atlas/loose icons stay cached. */
	public static function invalidateCustomImage(id:String, changed:Bool = true):Void {
		if (id == null || !StringTools.startsWith(id, CustomImageKey.PREFIX)) return;
		failed.remove(id); requested.remove(id);
		customErrors.remove(id.toLowerCase());
		if (changed) { cache.remove(id); dimW.remove(id); dimH.remove(id); contours.remove(id); }
	}
	/** One pass over retained custom keys also handles old/share keys with different filename casing. */
	public static function refreshCustomImages(changes:Map<String, Bool>):Void {
		if (CustomImages.conforming() == 0) preloadRevision++;
		var keys = new Map<String, Bool>();
		for (id in cache.keys()) keys.set(id, true);
		for (id in failed.keys()) keys.set(id, true);
		for (id in requested.keys()) keys.set(id, true);
		for (id in dimW.keys()) keys.set(id, true);
		for (id in dimH.keys()) keys.set(id, true);
		for (id in keys.keys()) {
			var stem = CustomImageKey.stemOf(id).toLowerCase();
			if (stem.length > 0 && changes.exists(stem)) invalidateCustomImage(id, changes.get(stem));
		}
	}

	/** Retry one asset without discarding already registered textures. */
	public static function retry(id:String):TextureHandle {
		if (id == null || id.length == 0)
			return 0;
		failed.remove(id);
		requested.remove(id);
		searchDirs = null;
		return preload(id);
	}

	/**
	 * Draw at screen position via ImGui.image (registerTexture handle).
	 * Native `image()` has no col/tint — dim via StyleVar.Alpha from tint's A channel (tintReady).
	 */
	public static function draw(dl:Dynamic, texId:TextureHandle, x:Single, y:Single, size:Single, tint:Int = 0xFFFFFFFF):Bool {
		return drawRect(dl, texId, x, y, size, size, tint);
	}

	public static function drawKey(dl:Dynamic, id:String, x:Single, y:Single, w:Single, h:Single, tint:Int = 0xFFFFFFFF, rotation:Float = 0):Bool {
		lastRequestedKey = id;
		if (!ENABLED || id == null || id.length == 0) return false;
		var frame = getFrame(id);
		var tex = resolveTexture(id, frame);
		return drawResolvedRect(dl, tex, x, y, w, h, tint, rotation, frame);
	}

	/** Draw a cached icon at the current ImGui cursor with the atlas frame UVs. */
	public static function imageKey(id:String, w:Single, h:Single):Bool {
		return imageKeyUv(id, w, h, 0, 0, 1, 1);
	}

	/** Draw a cropped portion of a cached icon without modifying the source PNG. */
	public static function imageKeyUv(id:String, w:Single, h:Single, u0:Single, v0:Single, u1:Single, v1:Single):Bool {
		#if !hl
		return false;
		#else
		if (id == null || id.length == 0)
			return false;
		if (!ENABLED) return false;
		lastRequestedKey = id;
		var frame = getFrame(id);
		var tex = resolveTexture(id, frame);
		if (tex == 0)
			return false;
		var atex = atlasHandle(frame);
		if (frame != null && atex != (0:TextureHandle) && tex == atex) {
			var du = frame.u1 - frame.u0;
			var dv = frame.v1 - frame.v0;
			ImGui.image(tex, ImGui.vec2(w, h),
				ImGui.vec2(frame.u0 + du * u0, frame.v0 + dv * v0),
				ImGui.vec2(frame.u0 + du * u1, frame.v0 + dv * v1));
		} else
			ImGui.image(tex, ImGui.vec2(w, h), ImGui.vec2(u0, v0), ImGui.vec2(u1, v1));
		return true;
		#end
	}

	/** Non-square blit (clock plaque, logo, etc.). Supports Atlas sub-rects. */
	public static function drawRect(dl:Dynamic, texId:TextureHandle, x:Single, y:Single, w:Single, h:Single, tint:Int = 0xFFFFFFFF):Bool {
		return drawResolvedRect(dl, texId, x, y, w, h, tint, 0, getFrame(lastRequestedKey));
	}

	static function drawResolvedRect(dl:Dynamic, texId:TextureHandle, x:Single, y:Single, w:Single, h:Single, tint:Int, rotation:Float, frame:AtlasFrame):Bool {
		#if !hl
		return false;
		#else
		if (!ENABLED || texId == 0 || w < 1 || h < 1)
			return false;
		var pushed = false;
		try {
			var a:Single = ((tint >>> 24) & 0xFF) / 255.0;
			if (a < 0.999) {
				ImGui.pushStyleVar(ImGuiStyleVar.Alpha, a * solarflare.ui.HudFade.alpha);
				pushed = true;
			}
			// Grow parent first — SetCursorScreenPos past CursorMaxPos without an item asserts at EndChild.
			var saved = ImGui.getCursorScreenPos();
			ImGui.setCursorScreenPos(ImGui.vec2(x, y));
			ImGui.dummy(ImGui.vec2(w, h));
			ImGui.setCursorScreenPos(ImGui.vec2(x, y));
			// Decorations must not steal hit-testing from invisibleButton / selectable underneath.
			ImGui.setNextItemAllowOverlap();
			var atex = atlasHandle(frame);
			if (frame != null && atex != (0:TextureHandle) && texId == atex) {
				var uv0 = ImGui.vec2(frame.u0, frame.v0);
				var uv1 = ImGui.vec2(frame.u1, frame.v1);
				ImGui.image(texId, ImGui.vec2(w, h), uv0, uv1);
			} else if (rotation != 0 && CanvasImageRotation.available) {
				CanvasImageRotation.draw(texId, w, h, x + w * 0.5, y + h * 0.5, rotation);
			} else {
				ImGui.image(texId, ImGui.vec2(w, h));
			}
			// Restore layout cursor; Dummy so EndChild does not see a bare SetCursorScreenPos extend.
			ImGui.setCursorScreenPos(saved);
			ImGui.dummy(ImGui.vec2(0.01, 0.01));
			if (pushed) {
				ImGui.popStyleVar(1);
				pushed = false;
			}
			return true;
		} catch (_:Dynamic) {
			if (pushed) {
				try
					ImGui.popStyleVar(1)
				catch (_2:Dynamic) {}
			}
			return false;
		}
		#end
	}

	public static function tintReady(ready:Bool):Int {
		#if !hl
		return ready ? 0xFFFFFFFF : 0x61FFFFFF;
		#else
		if (ready)
			return 0xFFFFFFFF;
		return ImGui.colorConvertFloat4ToU32(ImGui.vec4(1, 1, 1, 0.38));
		#end
	}

	/** Compact cached diagnostic containing resolved mod directory, icon dirs, requested key, and preload count. */
	public static function diagnostic():String {
		ensureDirs();
		var cachedN = 0;
		for (_ in cache.keys()) cachedN++;
		var failedN = 0;
		for (_ in failed.keys()) failedN++;
		var failedKeys:Array<String> = [];
		for (k in failed.keys()) {
			if (failedKeys.length >= 12)
				break;
			failedKeys.push(k);
		}
		var failedDetail = failedN > 0 ? " [" + failedKeys.join(", ") + (failedN > failedKeys.length ? ", ..." : "") + "]" : "";
		var dirCount = searchDirs != null ? searchDirs.length : 0;
		var mod = ModPaths.modDir();
		var req = lastRequestedKey != null ? lastRequestedKey : "none";
		var fail = lastFailedKey != null ? lastFailedKey : "none";
		var atlasN = atlasMap != null ? Lambda.count(atlasMap) : 0;
		return "ModDir: " + mod + " | IconDirs: " + dirCount + " | AtlasSheets: " + atlasSheetCount + " | AtlasFrames: " + atlasN + " | Cached: " + cachedN + " | Failed: " + failedN + failedDetail + " | AtlasLoad: [" + atlasTimings.join(", ") + "] | LastReq: " + req + " | LastFail: " + fail;
	}

	/** F6 / debug — which folders we search for `{SkillId}.png`. */
	public static function statusLine():String {
		return diagnostic();
	}

	static function loadPng(id:String):TextureHandle {
		if (StringTools.startsWith(id, CustomImageKey.PREFIX))
			return loadFilePng(CustomImages.pathFor(CustomImages.stemOf(id)), id, true);
		if (id == CHROME_SUN) {
			var icoPath = resolvePath(id + ".ico");
			if (icoPath != null) {
				var tex = loadFilePng(icoPath, id);
				if (tex != (0:TextureHandle))
					return tex;
			}
		}
		var path = resolvePath(id + ".png");
		if (path == null)
			return 0;
		return loadFilePng(path, id);
	}

	/** Extract the largest PNG frame from the shipped Windows icon. */
	static function iconPng(bytes:haxe.io.Bytes):haxe.io.Bytes {
		if (bytes.length < 6 || bytes.getUInt16(0) != 0 || bytes.getUInt16(2) != 1)
			return bytes;
		var count = bytes.getUInt16(4);
		if (count == 0 || count > Std.int((bytes.length - 6) / 16))
			throw "Invalid ICO directory";
		var bestOffset = -1;
		var bestLength = 0;
		var bestArea = 0;
		for (i in 0...count) {
			var entry = 6 + i * 16;
			var length = bytes.getInt32(entry + 8);
			var offset = bytes.getInt32(entry + 12);
			if (length < 8 || offset < 6 + count * 16 || offset > bytes.length - length)
				continue;
			if (bytes.get(offset) != 137 || bytes.getString(offset + 1, 7) != "PNG\r\n\x1a\n")
				continue;
			var width = bytes.get(entry) == 0 ? 256 : bytes.get(entry);
			var height = bytes.get(entry + 1) == 0 ? 256 : bytes.get(entry + 1);
			if (width * height > bestArea) {
				bestArea = width * height;
				bestOffset = offset;
				bestLength = length;
			}
		}
		if (bestOffset < 0)
			throw "ICO contains no PNG frame";
		return bytes.sub(bestOffset, bestLength);
	}

	/** Outline loops (unit square, solid side on the left) for a loaded custom image; null until it has loaded. */
	public static function contourFor(id:String):Array<Array<Float>> return id == null ? null : contours.get(id);

	static function loadFilePng(path:String, id:String, custom:Bool = false):TextureHandle {
		#if !hl
		return 0;
		#else
		try {
			if (path == null || !FileSystem.exists(path))
				return 0;
			if(custom) RasterImagePolicy.fileSize(FileSystem.stat(path).size);
			var fileBytes = File.getBytes(path);
			if (fileBytes == null || fileBytes.length == 0)
				return 0;
			var budgetKey = custom ? CustomTextureBudget.admitPng(fileBytes) : "";
			if(custom) ImageConvert.guardPng(fileBytes);
			var data = new Reader(new BytesInput(iconPng(fileBytes))).read();
			if (data == null)
				return 0;
			var header = Tools.getHeader(data);
			if (header == null || header.width <= 0 || header.height <= 0)
				return 0;
			var bgra = Tools.extract32(data);
			if (bgra == null || bgra.length < header.width * header.height * 4)
				return 0;
			// Found once per load, never while drawing: the outline layer effect follows the picture's visible shape.
			if (custom) {
				try contours.set(id, solarflare.aura.AuraAlphaContour.trace(bgra, header.width, header.height))
				catch (_:Dynamic) contours.remove(id);
			}
			var rgba = haxe.io.Bytes.alloc(bgra.length);
			var i = 0;
			var n = bgra.length;
			while (i < n) {
				rgba.set(i, bgra.get(i + 2));
				rgba.set(i + 1, bgra.get(i + 1));
				rgba.set(i + 2, bgra.get(i));
				rgba.set(i + 3, bgra.get(i + 3));
				i += 4;
			}
			var pitch = header.width * 4;
			var texture=ImGui.registerTexture(rgba.getData(), header.width, header.height, pitch);
			if (texture == (0:TextureHandle)) {
				if (custom) customErrors.set(id.toLowerCase(), "The renderer rejected this " + header.width + " x " + header.height + " texture. Try a smaller PNG.");
				contours.remove(id);
				return 0;
			}
			dimW.set(id, header.width);
			dimH.set(id, header.height);
			if(custom && texture!=(0:TextureHandle)) { CustomTextureBudget.commit(budgetKey,header.width,header.height); customErrors.remove(id.toLowerCase()); }
			return texture;
		} catch (error:Dynamic) {
			if(custom) customErrors.set(id.toLowerCase(),Std.string(error));
			return 0;
		}
		#end
	}

	static function resolvePath(fileName:String):String {
		ensureDirs();
		if (searchDirs == null)
			return null;
		for (root in prioritizeAssetsIcons(searchDirs)) {
			var p = Path.join([root, fileName]);
			try {
				if (FileSystem.exists(p))
					return p;
			} catch (_:Dynamic) {}
		}
		return null;
	}

	static function ensureDirs():Void {
		if (searchDirs != null)
			return;
		searchDirs = [];
		var candidates = new Array<String>();
		try {
			var modDir = ModPaths.modDir();
			candidates.push(Path.join([modDir, "icons"]));
			candidates.push(Path.join([modDir, "icons", "portraits"]));
			candidates.push(Path.join([modDir, "getrifty"]));
			candidates.push(Path.join([modDir, "assets", "icons"]));
			candidates.push(Path.join([modDir, "assets", "icons", "portraits"]));
			candidates.push(Path.join([modDir, "assets", "getrifty"]));
		} catch (_:Dynamic) {}
		try {
			var exeDir = Path.directory(Sys.programPath());
			// Mod-local pack (prayers / curated / GetRifty sun)
			candidates.push(Path.join([exeDir, "hlx", "mods", "solarflare", "icons"]));
			candidates.push(Path.join([exeDir, "hlx", "mods", "solarflare", "icons", "portraits"]));
			candidates.push(Path.join([exeDir, "hlx", "mods", "solarflare", "getrifty"]));
			candidates.push(Path.join([exeDir, "hlx", "mods", "solarflare", "assets", "icons"]));
			candidates.push(Path.join([exeDir, "hlx", "mods", "solarflare", "assets", "getrifty"]));
			candidates.push(Path.join([exeDir, "hlx", "mods", "SolarFlare", "icons"]));
			candidates.push(Path.join([exeDir, "hlx", "mods", "SolarFlare", "icons", "portraits"]));
			candidates.push(Path.join([exeDir, "hlx", "mods", "SolarFlare", "assets", "icons"]));
			// Full skill art already shipped with Farever DPS Meter
			candidates.push(Path.join([exeDir, "fareverDpsMeter", "group-dps-images", "skills"]));
		} catch (_:Dynamic) {}
		try
			candidates.push(Path.join([Sys.getCwd(), "hlx", "mods", "solarflare", "icons"]))
		catch (_:Dynamic) {}
		try
			candidates.push(Path.join([Sys.getCwd(), "hlx", "mods", "solarflare", "icons", "portraits"]))
		catch (_:Dynamic) {}
		try
			candidates.push(Path.join([Sys.getCwd(), "hlx", "mods", "solarflare", "assets", "icons"]))
		catch (_:Dynamic) {}
		try
			candidates.push(Path.join([Sys.getCwd(), "hlx", "mods", "solarflare", "getrifty"]))
		catch (_:Dynamic) {}
		try
			candidates.push(Path.join([Sys.getCwd(), "fareverDpsMeter", "group-dps-images", "skills"]))
		catch (_:Dynamic) {}
		try
			candidates.push(Path.join([Sys.getCwd(), "icons"]))
		catch (_:Dynamic) {}
		try
			candidates.push(Path.join([Sys.getCwd(), "icons", "portraits"]))
		catch (_:Dynamic) {}
		try
			candidates.push(Path.join([Sys.getCwd(), "assets", "getrifty"]))
		catch (_:Dynamic) {}
		try
			candidates.push(Path.join([Sys.getCwd(), "assets", "icons"]))
		catch (_:Dynamic) {}
		try
			candidates.push(Path.join([Sys.getCwd(), "assets", "icons", "portraits"]))
		catch (_:Dynamic) {}
		for (c in candidates) {
			try {
				if (c != null && FileSystem.exists(c) && FileSystem.isDirectory(c)) {
					var unique = true;
					for (existing in searchDirs) if (existing == c) { unique = false; break; }
					if (unique) searchDirs.push(c);
				}
			} catch (_:Dynamic) {}
		}
	}
}
