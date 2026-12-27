package solarflare.loot;

import imgui.ImGui;
import imgui.Enums.ImGuiChildFlags;
import imgui.ref.BoolRef;
import solarflare.ui.CursorCaptureFix;
import solarflare.ui.Loc;
import solarflare.ui.SearchBar;
import solarflare.ui.ToolWindow;
import solarflare.ui.UiCol;
import solarflare.ui.UiChrome;
import solarflare.ui.UiScope;

import solarflare.ui.ImGuiLists;
import imgui.Enums.ImGuiMouseCursor;
import imgui.Enums.ImGuiWindowFlags;
import solarflare.loot.WorldMapModel.Chart;
import solarflare.loot.WorldMapModel.MapView;
import solarflare.loot.WorldMapModel.MapZone;
import solarflare.loot.WorldMapModel.SpawnPoint;
import solarflare.ui.UiLayout;

/** Offline Siagarta chart. Only the embedded map and loot catalogs supply content. */
class WorldMap {
	public final open = new BoolRef(false);
	final search = new SearchBar("Find a monster...");
	final inspect:String->Bool->Void;
	var model:WorldMapModel;
	var chart:Chart;
	var view:MapView;
	var texture:hl.I64 = 0;
	var attempted = false;
	var focusWindow = false;
	var fitNext = false;
	var resetList = false;
	var resetLoot = false;
	var revealMonster = -1;
	var monsterHeight:Single;
	var lootHeight:Single;
	final monsterRowFn:Int->Void;
	var dragging = false;
	var pinned:SpawnPoint;
	var viewportW:Single;
	var viewportH:Single;

	public function new(inspect:String->Bool->Void) {
		this.inspect = inspect;
		monsterRowFn = monsterRow;
	}

	public function needsLootArt():Bool {
		if (!open.get() || model == null || model.selected == null) return false;
		return model.selected.unitTable != "" || model.selected.familyTable != "";
	}

	public function show():Void {
		open.set(true);
		focusWindow = true;
	}

	/** Decode once on first open, outside the ImGui window body. */
	public function prepare():Void {
		if (!open.get() || attempted) return;
		attempted = true;
		try {
			model = new WorldMapModel();
			var data = model.chart;
			var png = new format.png.Reader(new haxe.io.BytesInput(haxe.Resource.getBytes("monster-chart"))).read();
			var header = format.png.Tools.getHeader(png);
			if (header.width != data.width || header.height != data.height) return;
			var rgba = format.png.Tools.extract32(png);
			for (i in 0...data.width * data.height) {
				var j = i * 4;
				var b = rgba.get(j);
				rgba.set(j, rgba.get(j + 2));
				rgba.set(j + 2, b);
			}
			texture = ImGui.registerTexture(rgba.getData(), data.width, data.height, data.width * 4);
			chart = data;
			view = new MapView(chart);
		} catch (_:Dynamic) {
			trace("World Map resources unavailable");
		}
	}

	function browse(zone:String, place:String = ""):Void {
		search.clear();
		model.filter(zone, "", place);
		resetList = true;
		selectionChanged();
	}

	function selectionChanged():Void {
		fitNext = true;
		resetLoot = true;
		pinned = null;
	}

	public function draw():Void {
		if (!open.get() || !CursorCaptureFix.cursorFree) return;
		if (focusWindow) {
			ImGui.setNextWindowFocus();
			focusWindow = false;
		}
		// Retain the original window ID so the saved position and dimensions survive the rename.
		ToolWindow.drawMenuWindow(Loc.id("World Map", "SolarFlare.MonsterMap"), open, 1060, 760, body, false, true, 690, 500);
	}

	function body():Void {
		if (chart == null || texture == 0) {
			ImGui.textDisabled(Loc.raw("Map unavailable"));
			return;
		}
		if (ImGui.beginMenuBar()) {
			if (ImGui.menuItem(Loc.id("World", "map_world"))) browse("");
			if (ImGui.menuItem(Loc.id("Show locations", "map_fit"))) fitNext = true;
			if (ImGui.menuItem("-##map_out")) view.magnify(1 / 1.4);
			ImGui.text(Std.string(Math.round(view.zoom * 100)) + "%");
			if (ImGui.menuItem("+##map_in")) view.magnify(1.4);
			ImGui.textDisabled(Loc.raw("Drag to pan") + "  /  " + Loc.raw("Scroll to zoom"));
			ImGui.endMenuBar();
		}
		var avail = ImGui.getContentRegionAvail();
		var left:Single = Math.min(352, avail.x * 0.39);
		UiScope.child("##monster_list", ImGui.vec2(left, avail.y), directory, ImGuiChildFlags.Borders);
		ImGui.sameLine();
		UiScope.child("##monster_chart", ImGui.vec2(0, avail.y), mapPane, ImGuiChildFlags.Borders);
	}

	function mapPane():Void {
		var title = model.zone == "" ? "Siagarta" : model.area(model.zone).name;
		if (model.place != "") title = model.place;
		if (model.selected != null) title = model.selected.name + "  (" + model.points.length + ")  /  " + title;
		ImGui.textWrapped(title);
		ImGui.textDisabled(Loc.raw("Gold = spawn    Cyan = obelisk"));
		if (pinned != null) ImGui.textWrapped(pinned.place + (pinned.group ? "  /  " + Loc.raw("Possible group spawn") : ""));
		else if (model.selected != null) ImGui.textWrapped(Loc.raw("Static locations only. Group and event spawns may vary."));
		else ImGui.textWrapped(Loc.raw("Select a zone to browse monsters and possible loot."));
		var size = ImGui.getContentRegionAvail();
		if (size.x < 40 || size.y < 40) return;
		viewportW = size.x;
		viewportH = size.y;
		UiScope.child("##world_viewport", size, drawChart, 0, ImGuiWindowFlags.NoScrollbar | ImGuiWindowFlags.NoNavInputs);
	}

	function zoneLabel(id:String):String {
		return (id == "" ? Loc.raw("All zones") : model.area(id).name) + "  (" + model.count(id) + ")";
	}

	function placeLabel(place:String):String {
		if (place == "") return Loc.raw("All locations");
		var split = place.indexOf(" / ");
		return split < 0 ? place : place.substr(split + 3);
	}

	function directory():Void {
		UiChrome.subHeader(Loc.raw("Zones"));
		ImGui.setNextItemWidth(ImGui.getContentRegionAvail().x);
		var area = UiLayout.stringCombo("world_zone", model.zone, model.zoneIds, zoneLabel);
		if (area != null) browse(area);
		if (model.placeOptions().length > 2) {
			ImGui.setNextItemWidth(ImGui.getContentRegionAvail().x);
			var place = UiLayout.stringCombo("world_place", model.place, model.placeOptions(), placeLabel);
			if (place != null) browse(model.zone, place);
		}
		ImGui.setNextItemWidth(Math.max(60, ImGui.getContentRegionAvail().x - 36));
		var next = StringTools.trim(search.draw("##monster_search"));
		if (model.query != next) {
			model.filter(model.zone, next, model.place);
			resetList = true;
			selectionChanged();
		}
		UiChrome.subHeader(Loc.raw("Monsters") + "  (" + model.results.length + ")");
		var textHeight = 2 * ImGui.getTextLineHeight() + 16;
		monsterHeight = Math.max(model.zone == "" ? 48 : 64, textHeight);
		lootHeight = Math.max(56, textHeight);
		var space = ImGui.getContentRegionAvail().y;
		var height:Single = model.selected == null ? 0 : Math.max(monsterHeight, space * 0.49);
		UiScope.child("##monster_results", ImGui.vec2(0, height), monsterList);
		if (height > 0 && model.selected != null) {
			UiChrome.subHeader(Loc.raw("Possible loot"));
			UiScope.child("##world_drops", ImGui.vec2(0, 0), possibleLoot);
		}
	}

	function monsterList():Void {
		if (resetList) {
			ImGui.setScrollY(0);
			resetList = false;
			revealMonster = -1;
		} else if (revealMonster >= 0) {
			// Opening the loot pane shrinks this child. Keep the clicked row visible.
			var step = monsterHeight + ImGui.getTextLineHeightWithSpacing() - ImGui.getTextLineHeight();
			var center = step * revealMonster + monsterHeight / 2;
			ImGui.setScrollY(Math.max(0, center - ImGui.getWindowSize().y / 2));
			revealMonster = -1;
		}
		if (model.results.length == 0)
			ImGui.textWrapped(Loc.raw(model.query == "" ? "No mapped monsters in this zone." : "No matches"));
		ImGuiLists.forVisible(model.results.length, monsterRowFn);
	}

	function monsterRow(index:Int):Void {
		var monster = model.results[index];
		var form = model.variant(monster);
		var detail = "Lv " + form.level + (form.maxLevel > form.level ? "-" + form.maxLevel : "");
		var area = model.place != "" ? placeLabel(model.place) : model.area(form.zone).name;
		if (model.zone == "" && monster.variants.length > 1) area += "  +" + (monster.variants.length - 1);
		if (portraitRow("##world_unit_" + form.portrait, monsterHeight, form.portrait, monster.name,
				detail + "  /  " + area, model.selected == monster)) {
			if (model.selected == null) revealMonster = index;
			model.select(monster);
			selectionChanged();
		}
	}

	function possibleLoot():Void {
		if (resetLoot) {
			ImGui.setScrollY(0);
			resetLoot = false;
		}
		var monster = model.selected;
		if (monster.unitTable == "" && monster.familyTable == "") {
			ImGui.textWrapped(Loc.raw("No linked loot table."));
			return;
		}
		dropGroup(monster.unitTable, "Monster drops");
		if (monster.familyTable != monster.unitTable) dropGroup(monster.familyTable, "Family drops");
	}

	function dropGroup(id:String, label:String):Void {
		if (id == "") return;
		if (ImGui.smallButton(Loc.id(label, "map_table_" + id))) inspect(id, true);
		if (ImGui.isItemHovered()) ImGui.setTooltip(Loc.raw("Loot Browser") + "  /  " + id);
		var items = model.loot(id);
		if (items.length == 0) ImGui.textDisabled(Loc.raw("No listed items"));
		ImGuiLists.forVisible(items.length, function(i) {
			var item = items[i];
			var detail = item.rarity + "  /  " + item.type;
			if (portraitRow("##world_drop_" + id + "_" + item.id, lootHeight, item.art, item.displayName(), detail,
					false, LootBrowser.rarityColor(item.rarity), item.id))
				inspect(item.id, false);
		});
	}

	/** One button per row, including the image. Keep a fixed stride for the list clipper. */
	function portraitRow(id:String, h:Single, art:String, title:String, detail:String, selected:Bool,
			color:Int = 0, itemId:String = ""):Bool {
		var box = LootBrowser.rowBox(id, h, selected, color);
		var side:Single = h - 10;
		if (art == "" && (itemId == "WorldLoot" || itemId == "WorldRecipeWithJob"))
			rewardIcon(box.x + 9, box.y + 5, side, itemId == "WorldRecipeWithJob");
		else
			LootBrowser.thumb(art, title, box.x + 9, box.y + 5, side);
		var x:Single = box.x + side + 18;
		var w:Single = box.w - side - 26;
		var line = ImGui.getTextLineHeight();
		var y:Single = box.y + (h - 2 * line - 3) / 2;
		// On narrow panels give the name both lines before clipping it.
		var split = -1;
		if (ImGui.calcTextSize(title).x > w) {
			split = title.lastIndexOf(" ");
			while (split > 0 && ImGui.calcTextSize(title.substr(0, split)).x > w)
				split = title.lastIndexOf(" ", split - 1);
		}
		LootBrowser.textIn(x, y, w, split > 0 ? title.substr(0, split) : title, false, color);
		LootBrowser.textIn(x, y + line + 3, w, split > 0 ? title.substr(split + 1) : detail, split <= 0, split > 0 ? color : 0);
		if (box.hovered) {
			ImGui.setMouseCursor(ImGuiMouseCursor.Hand);
			ImGui.setTooltip(title + "\n" + detail + (itemId == "" ? "" : "\n" + Loc.raw("Open in Loot Browser")));
		}
		return box.clicked;
	}

	/** The two generic CDB reward entries have no item art. */
	static function rewardIcon(x:Single, y:Single, s:Single, recipe:Bool):Void {
		var dl = ImGui.getWindowDrawList();
		var gold = UiCol.rgb(0xF2BE65), shade = UiCol.rgb(0x392717);
		ImGui.ImDrawList_AddRectFilled(dl, ImGui.vec2(x,y), ImGui.vec2(x+s,y+s), UiCol.rgb(0x201B29), 6);
		if (recipe) {
			ImGui.ImDrawList_AddRectFilled(dl, ImGui.vec2(x+s*.24,y+s*.14), ImGui.vec2(x+s*.76,y+s*.86), UiCol.rgb(0xFFE2AE), 3);
			for (i in 0...3) {
				var top:Single = y + s * (0.33 + i * 0.14);
				ImGui.ImDrawList_AddLine(dl, ImGui.vec2(x+s*.34,top), ImGui.vec2(x+s*.66,top), shade, 2);
			}
		} else {
			ImGui.ImDrawList_AddRectFilled(dl, ImGui.vec2(x+s*.14,y+s*.24), ImGui.vec2(x+s*.86,y+s*.78), gold, 5);
			ImGui.ImDrawList_AddLine(dl, ImGui.vec2(x+s*.14,y+s*.46), ImGui.vec2(x+s*.86,y+s*.46), shade, 3);
			ImGui.ImDrawList_AddRectFilled(dl, ImGui.vec2(x+s*.43,y+s*.40), ImGui.vec2(x+s*.57,y+s*.61), shade, 2);
		}
	}

	function drawChart():Void {
		view.resize(viewportW, viewportH);
		if (fitNext) {
			view.fit(model);
			fitNext = false;
		}
		// MouseGuard routes wheel input to ImGui. This child scrolls around a fixed
		// midpoint so direction and distance are available without native IO offsets.
		var scroll = ImGui.getScrollY();
		var middle = 1024;
		if (scroll != middle) ImGui.setScrollY(middle);
		ImGui.setCursorPosY(ImGui.getCursorPosY() + scroll);
		var corner = ImGui.getCursorScreenPos();
		var centerX = corner.x + viewportW / 2, centerY = corner.y + viewportH / 2;
		ImGui.invisibleButton("##map_drag", ImGui.vec2(viewportW, viewportH));
		var hovered = ImGui.isItemHovered();
		var mouse = ImGui.getMousePos();
		if (hovered && ImGui.getScrollMaxY() >= middle && scroll != middle)
			view.magnify(Math.pow(1.25, Math.max(-3, Math.min(3, (middle - scroll) / (5 * ImGui.getFontSize())))),
				mouse.x - centerX, mouse.y - centerY);
		if (ImGui.isItemClicked()) dragging = false;
		if (ImGui.isItemActive() && ImGui.isMouseDragging(0)) {
			dragging = true;
			var delta = ImGui.getMouseDragDelta();
			view.pan(delta.x, delta.y);
			ImGui.resetMouseDragDelta();
			ImGui.setMouseCursor(ImGuiMouseCursor.ResizeAll);
		}
		var clicked = hovered && !dragging && ImGui.isItemDeactivated() && ImGui.isMouseReleased(0);
		var scale = view.scale;
		var origin = ImGui.vec2(centerX - view.halfX * scale, centerY - view.halfY * scale);
		var w = view.halfX * scale * 2, h = view.halfY * scale * 2;
		ImGui.setCursorScreenPos(origin);
		ImGui.image(texture, ImGui.vec2(w, h), ImGui.vec2((view.cx-view.halfX)/chart.width, (view.cy-view.halfY)/chart.height),
			ImGui.vec2((view.cx+view.halfX)/chart.width, (view.cy+view.halfY)/chart.height));
		ImGui.setCursorPosY(2 * middle + viewportH);
		ImGui.dummy(ImGui.vec2(1, 1));
		var dl = ImGui.getWindowDrawList();
		var ox = centerX - view.cx * scale, oy = centerY - view.cy * scale;
		var target:MapZone = hovered ? model.zoneAt((mouse.x-ox)/scale, (mouse.y-oy)/scale) : null;
		var right = origin.x + w, bottom = origin.y + h;
		var used:Array<{x:Float, y:Float, width:Float}> = [];
		for (label in chart.labels) {
			var size = ImGui.calcTextSize(label.name);
			var x = ox + label.x * scale - size.x / 2, y = oy + label.y * scale - size.y / 2;
			if (x < origin.x + 4 || x + size.x > right - 4 || y < origin.y + 2 || y + size.y > bottom - 2) continue;
			var overlap = false;
			for (rect in used) if (Math.abs(rect.y - y) < size.y + 5 && x < rect.x + rect.width + 10 && x + size.x + 10 > rect.x) {
				overlap = true;
				break;
			}
			if (overlap) continue;
			used.push({x:x, y:y, width:size.x});
			if (hovered && mouse.x >= x-4 && mouse.x <= x+size.x+4 && mouse.y >= y-2 && mouse.y <= y+size.y+2)
				target = label;
			ImGui.ImDrawList_AddRectFilled(dl, ImGui.vec2(x-4,y-2), ImGui.vec2(x+size.x+4,y+size.y+2), UiCol.rgb(0x101423, 185), 4);
			ImGui.ImDrawList_AddText_Vec2(dl, ImGui.vec2(x,y), UiCol.rgb(model.zone == label.id ? 0xFFD154 : 0xF4EFE3), label.name);
		}
		for (p in chart.landmarks) {
			var x = ox + p.x * scale, y = oy + p.y * scale;
			if (x < origin.x+4 || x > right-4 || y < origin.y+4 || y > bottom-4) continue;
			ImGui.ImDrawList_AddRectFilled(dl, ImGui.vec2(x-4,y-4), ImGui.vec2(x+4,y+4), UiCol.rgb(0x102338));
			ImGui.ImDrawList_AddRectFilled(dl, ImGui.vec2(x-3,y-3), ImGui.vec2(x+3,y+3), UiCol.rgb(0x5DF4F8));
		}
		var nearest:SpawnPoint = null;
		var distance = 100.0;
		for (p in model.points) {
			var x = ox + p.x * scale, y = oy + p.y * scale;
			if (x < origin.x+5 || x > right-5 || y < origin.y+5 || y > bottom-5) continue;
			var pos = ImGui.vec2(x,y);
			if (p == pinned) ImGui.ImDrawList_AddCircle(dl, pos, 8, UiCol.rgb(0xFFFFFF), 20, 2);
			ImGui.ImDrawList_AddCircleFilled(dl, pos, 5, UiCol.rgb(0x2B1621));
			ImGui.ImDrawList_AddCircleFilled(dl, pos, 3.5, UiCol.rgb(0xFFD154));
			var dx = mouse.x - x, dy = mouse.y - y;
			if (dx*dx + dy*dy < distance) {
				nearest = p;
				distance = dx*dx + dy*dy;
			}
		}
		if (!hovered || dragging && ImGui.isMouseDown(0)) return;
		if (nearest != null) {
			ImGui.setMouseCursor(ImGuiMouseCursor.Hand);
			ImGui.setTooltip(model.selected.name + "\n" + nearest.place + (nearest.group ? "\n" + Loc.raw("Possible group spawn") : ""));
			if (clicked) pinned = pinned == nearest ? null : nearest;
		} else if (target != null) {
			ImGui.setMouseCursor(ImGuiMouseCursor.Hand);
			ImGui.setTooltip(zoneLabel(target.id) + "  /  " + Loc.raw("Monsters"));
			if (clicked) browse(target.id);
		}
	}
}
