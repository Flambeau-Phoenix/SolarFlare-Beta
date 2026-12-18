import solarflare.aura.signal.AuraConditionPickerModel;
import solarflare.aura.signal.AuraConditionPickerLayout;
import solarflare.aura.signal.AuraSignalCatalog;
import solarflare.aura.signal.AuraSignalDescriptor;
import solarflare.aura.signal.AuraConditionDef;
import solarflare.aura.signal.AuraConditionValidator;
import solarflare.aura.signal.AuraRuleDef;
import solarflare.aura.signal.AuraRuleCodec;
import solarflare.aura.signal.AuraRuleMutations;
import solarflare.ui.UndoStack;
import solarflare.aura.AuraCanvasElement;
import solarflare.aura.AuraStateDef;

class AuraConditionPickerTest {
	static var checks = 0;
	static function check(ok:Bool, label:String):Void { checks++; if (!ok) throw label; }
	static function has(m:AuraConditionPickerModel, id:String):Bool {
		for (index in m.matches) if (m.entries[index].descriptor.id == id) return true; return false;
	}
	static function dump(r:AuraRuleDef):String return haxe.Json.stringify(AuraRuleCodec.toObj(r));
	static function main():Void { catalog(); filters(); navigation(); edits(); lifecycle(); owners(); history(); layouts(); localizedSearch(); Sys.println('Aura condition picker: $checks checks passed'); }

	static function localizedSearch():Void {
		var model = new AuraConditionPickerModel();
		model.setHighlightById("skill.ready");
		solarflare.ui.Localization.setLanguage("fr");
		model.refreshLocale();
		check(model.highlighted().id == "skill.ready", "Locale change preserves highlighted signal ID");
		model.setQuery("Compétence prête");
		check(has(model, "skill.ready"), "Translated caption is searchable");
		model.setQuery("skill ready");
		check(has(model, "skill.ready"), "English aliases remain searchable");
		model.setQuery("skill.ready");
		check(has(model, "skill.ready") && model.entries[model.matches[0]].title == "Compétence prête", "Translated title keeps its catalog ID");
		solarflare.ui.Localization.setLanguage("en");
		model.refreshLocale();
		check(model.entries[model.matches[0]].title == "Skill ready", "Picker title follows a second locale change");
	}
	static function layouts():Void {
		var reports:Array<Dynamic> = [];
		var m = new AuraConditionPickerModel(); var layout = new AuraConditionPickerLayout();
		for (font in [13.0, 20.0]) for (width in [304.0, 472.0, 740.0, 968.0]) {
			var measure = function(s:String):Float return s.length * font * 0.52;
			var groups = m.groups.copy(); groups.unshift("");
			for (group in groups) {
				m.setGroup(group);
				layout.rebuild(m, width, font, AuraConditionPickerLayout.columnBudget(width, AuraConditionPickerLayout.minimumWidth(font)), measure);
				check(layout.cells.length == m.matches.length, "Layout covers " + group);
				var seen = new Map<String, Bool>(); var bottom = 0.0;
				for (i in 0...layout.rows.length) {
					var row = layout.rows[i];
					check(row.y == bottom + (i == 0 ? 0 : 12), "Clipped and visible rows share the same advance");
					bottom = row.y + row.height;
				}
				check(bottom == layout.contentHeight, "Final row establishes content extent");
				for (cell in layout.cells) {
					check(!seen.exists(cell.id), "Exact-once layout coverage"); seen.set(cell.id, true);
					check(cell.id == m.entries[m.matches[cell.matchIndex]].descriptor.id, "Stable descriptor identity");
					check(cell.x >= 0 && cell.x + cell.width <= width && cell.y + cell.height <= bottom, "Cell stays within canvas");
					check(cell.textWidth <= cell.width - 16 && cell.textHeight <= cell.height - 16, "Measured labels fit cell padding");
				}
				var last = layout.cells.length - 1;
				var maxScroll = Math.max(0, bottom - 180);
				check(layout.scrollTo(last, 0, 180) == maxScroll, "Last condition scrolls to bottom");
				check(layout.scrollTo(last, maxScroll, 180) == maxScroll, "Remaining at bottom never changes scroll target");
				var generation = layout.generation;
				check(!layout.rebuild(m, width, font, layout.columns, measure) && layout.generation == generation, "Unchanged frames reuse layout");
				var report = layout.report(group + " / " + width + " / " + font);
				report.expectedIds = [for (index in m.matches) m.entries[index].descriptor.id]; reports.push(report);
			}
		}
		var measure = function(s:String):Float return s.length * 6.5;
		m.setGroup("Resources"); layout.rebuild(m, 740, 13, 3, measure);
		check(layout.columns == 3, "Normal results canvas uses three columns");
		var current = m.entries[m.matches[2]].descriptor.id; m.setHighlightById(current);
		layout.rebuild(m, 304, 13, 1, measure);
		check(m.highlighted().id == current && layout.cells[m.highlight].id == current, "Resize retains highlighted descriptor");
		// Cross a partial row while preserving the preferred column on the next Down.
		layout.rebuild(m, 740, 13, 3, measure);
		var index = layout.rows[2].cells[2].matchIndex;
		var down = layout.move(index, 0, 1);
		check(layout.cells[down].column == 0, "Incomplete final family row clamps column");
		down = layout.move(down, 0, 1);
		check(layout.cells[down].column == 2, "Preferred column survives an incomplete row and heading");
		check(layout.cells[layout.move(down, -1, 0)].column == 1, "Left changes grid column");
		check(layout.move(0, 0, -1) == 0, "Up at first cell stays in bounds");
		for (count in [0, 1, 6, 8, 9, 10, 11, 13, 14, 93]) {
			var custom = [for (i in 0...count) new AuraSignalDescriptor("future." + i, "Future condition " + i, "New group", Boolean)];
			var future = new AuraConditionPickerModel(custom);
			for (columns in [1, 2, 3]) {
				layout.rebuild(future, columns * 224 + (columns - 1) * 12, 13, columns, measure);
				check(layout.cells.length == count, "Count regression: " + count);
				if (count == 0) check(layout.contentHeight == 0 && layout.move(0, 0, 1) == -1, "Empty layout is safe");
				else check(layout.scrollTo(count - 1, 0, 100) == Math.max(0, layout.contentHeight - 100), "Bottom regression: " + count);
				var report = layout.report("synthetic " + count + " / " + columns);
				report.expectedIds = [for (index in future.matches) future.entries[index].descriptor.id]; reports.push(report);
			}
		}
		m.setQuery("no-such-condition"); layout.invalidate(); layout.rebuild(m, 740, 13, 3, measure);
		check(layout.cells.length == 0 && layout.contentHeight == 0, "Filtering to zero removes stale extent");
		m.setQuery("health percent"); layout.rebuild(m, 740, 13, 3, measure);
		check(layout.cells.length == 1, "Filtering to one retains condition");
		var extended = AuraSignalCatalog.all().copy(); extended.push(new AuraSignalDescriptor("future.resource", "A newly added resource", "Resources", Boolean));
		var future = new AuraConditionPickerModel(extended); future.setGroup("Resources"); layout.invalidate(); layout.rebuild(future, 740, 13, 3, measure);
		check(layout.cells.length == 14 && layout.cells[13].id == "future.resource", "Unknown IDs have a visible fallback family");
		var long = new AuraConditionPickerModel([new AuraSignalDescriptor("future.long", "UnbrokenExtremelyLongConditionIdentifierThatNeedsWrappingAndMustRemainReadable", "Future group", Boolean)]);
		layout.invalidate(); layout.rebuild(long, 304, 13, 1, measure);
		check(layout.cells[0].lines.length > 1 && layout.cells[0].textWidth <= 288, "Unbroken long names wrap inside the card");
		var path = Sys.getEnv("AURA_PICKER_LAYOUT_REPORT");
		if (path != null && path != "") sys.io.File.saveContent(path, haxe.Json.stringify({cases:reports}));
	}
	static function catalog():Void {
		var m = new AuraConditionPickerModel(); var all = AuraSignalCatalog.all();
		check(m.matches.length == all.length && m.entries.length == all.length, "All catalog signals appear, without a separate allowlist");
		check(m.groups.length == AuraSignalCatalog.groups().length, "All catalog groups appear");
		var seen = new Map<String, Bool>();
		for (e in m.entries) { check(!seen.exists(e.descriptor.id), "No duplicate: " + e.descriptor.id); seen.set(e.descriptor.id, true); }
		for (d in all) check(has(m, d.id), "Catalog coverage: " + d.id);
		var sum = 0;
		for (i in 0...m.groups.length) {
			m.setGroup(m.groups[i]); var expected = AuraSignalCatalog.inGroup(m.groups[i]).length;
			check(m.matches.length == expected && m.groupCounts[i] == expected, "Group coverage: " + m.groups[i]); sum += expected;
		}
		check(sum == all.length, "Group coverage partitions the entire catalog");
		var custom = new AuraSignalDescriptor("future.test", "Future condition", "New group", Boolean);
		var expanded = all.copy(); expanded.push(custom); var future = new AuraConditionPickerModel(expanded);
		check(future.entries.length == all.length + 1 && future.groups.indexOf("New group") >= 0 && has(future, "future.test"), "Future signals and groups are discovered from catalog");
		var group = ""; var closed:Array<String> = [];
		for (e in future.entries) if (e.descriptor.group != group) {
			if (group != "") closed.push(group);
			check(closed.indexOf(e.descriptor.group) < 0, "All-groups list keeps each group contiguous"); group = e.descriptor.group;
		}
	}
	static function filters():Void {
		var m = new AuraConditionPickerModel();
		m.setQuery("hEaLtH PERCENT"); check(has(m, "resource.health.ratio") && !has(m, "resource.health.current"), "Case-insensitive label search");
		m.setQuery("resource.rage.current"); check(m.matches.length == 1 && has(m, "resource.rage.current"), "Exact ID search");
		m.setQuery("rage current"); check(m.matches.length == 1 && has(m, "resource.rage.current"), "Multiple tokens match independent parts");
		m.setQuery("CURRENT rage"); check(m.matches.length == 1 && has(m, "resource.rage.current"), "Token order does not matter");
		m.setQuery("ra_ge cur-rent"); check(has(m, "resource.rage.current"), "Underscore and hyphen normalization");
		m.setQuery("class mechanics"); check(has(m, "chaincast.ready") && has(m, "attackCombo.step"), "Group names are searchable");
		m.setQuery("\t  dash \n charges  "); check(has(m, "dash.charges"), "Whitespace tokenization");
		m.setQuery("healthpercent"); check(has(m, "resource.health.ratio"), "Compact query ignores label spaces");
		m.setGroup("Resources"); m.setQuery("health"); check(m.matches.length == 2 && !has(m, "target.hpRatio"), "Category and query intersect");
		m.setQuery("percent");
		check(m.queryCount > m.matches.length, "All-groups count still includes other matching categories");
		m.setGroup(""); check(has(m, "target.hpRatio"), "All groups restores other category results without clearing search");
		m.setQuery("definitely_no_such_condition_123"); check(m.matches.length == 0 && m.highlight == -1, "No-results state is explicit");
		m.setQuery("  "); check(m.matches.length == m.entries.length, "Whitespace-only query shows all entries");
		var revision = m.revision; var matches = m.matches;
		m.setQuery("  "); m.setGroup(""); check(m.revision == revision && m.matches == matches, "Unchanged search/category reuse cached results");
		m.setGroup("Not a real group"); check(m.group == "" && m.matches.length == m.entries.length, "Unknown category falls back to All");
	}
	static function navigation():Void {
		var m = new AuraConditionPickerModel(); m.moveHighlight(-1000); check(m.highlight == 0, "Up clamps to first result");
		m.moveHighlight(10000); check(m.highlight == m.matches.length - 1, "Down clamps to last result");
		m.setQuery("nothing_matches_123"); m.moveHighlight(1); check(m.highlight == -1 && m.highlighted() == null, "Keyboard navigation handles an empty result list");
		var r = new AuraRuleDef(); var c = new AuraConditionDef(); c.signal = "dash.available"; r.conditions.push(c);
		check(m.open(r, c, null, null, null), "Picker opens for existing leaf");
		check(m.highlighted().id == c.signal && m.group == "" && m.query == "", "Opening highlights current condition and resets filters");
		m.setQuery("resource.rage.current"); check(m.highlighted().id == "resource.rage.current", "Search selects first matching keyboard result");
		var before = dump(r); m.cancel(); check(dump(r) == before && !m.active, "Browsing and cancelling do not mutate configuration");
	}
	static function edits():Void {
		var r = new AuraRuleDef(); var c = new AuraConditionDef(); c.signal = "skill.ready"; c.subject = "Skill"; c.subjectLabel = "Skill name";
		c.op = "isNot"; c.numberValue = 7; c.boolValue = false; c.negate = true; c.stringValue = "retained"; r.conditions.push(c);
		var m = new AuraConditionPickerModel(); var snapshots = 0; var syncs = 0; var before = dump(r);
		m.open(r, c, null, function() snapshots++, function() syncs++);
		check(!m.choose(c.signal) && dump(r) == before && snapshots == 0 && syncs == 0 && !m.active, "Selecting current signal is a complete no-op");
		m.open(r, c, null, function() snapshots++, function() syncs++);
		check(!m.choose("unknown.signal") && m.active && snapshots == 0, "Unknown choice does not edit or close valid session");
		check(m.choose("resource.health.ratio") && snapshots == 1 && syncs == 1 && !m.active, "One selection performs one snapshot, one sync, then closes");
		check(c.op == AuraConditionValidator.defaultOperator(AuraSignalCatalog.find(c.signal)) && c.numberValue == 0.35 && c.boolValue, "Existing percentage/default comparison policy");
		check(c.subject == "" && c.subjectLabel == "" && c.negate && c.stringValue == "retained", "Existing subject reset and inversion/string preservation policy");
		check(m.target == null && m.targetRule == null, "Selection releases the target leaf and rule");
		m.open(r, c, null, function() snapshots++, function() syncs++); m.choose("event.combat.entered");
		check(c.op == "within" && c.numberValue == 1 && snapshots == 2 && syncs == 2, "Event selection uses normal default window");
		for (signal in ["custom.script", "status.present", "dash.charges"]) {
			m.open(r, c, null, null, null); check(m.choose(signal) && c.op == AuraConditionValidator.defaultOperator(AuraSignalCatalog.find(signal)), "Selection policy supports " + signal);
		}
	}
	static function lifecycle():Void {
		var m = new AuraConditionPickerModel(); var r = new AuraRuleDef(); var c = new AuraConditionDef(); c.signal = "player.alive"; r.conditions.push(c);
		var valid = true; var snapshots = 0;
		m.open(r, c, function() return valid, function() snapshots++, null); valid = false;
		check(!m.choose("dash.available") && c.signal == "player.alive" && snapshots == 0 && !m.active, "Closed/replaced owner cannot receive selection");
		valid = true; m.open(r, c, function() return valid, function() snapshots++, null); r.conditions = [c.clone()];
		check(!m.choose("dash.available") && snapshots == 0 && m.target == null, "Undo replacing an equal leaf invalidates identity");
		r.conditions = [c]; m.open(r, c, null, function() snapshots++, null); r.conditions.resize(0);
		check(!m.choose("dash.available") && snapshots == 0, "Deleted leaf cannot receive a late selection");
		check(!m.open(r, c, null, null, null) && !m.active, "Opening rejects a detached condition");
		r.conditions = [c]; var calls = 0;
		m.open(r, c, function() { calls++; return true; }, null, function() throw "Cancelled session must not sync");
		m.cancel(); var before = calls; check(!m.isValid() && !m.choose("dash.available") && calls == before, "Cancel releases owner and edit callbacks");
		m.open(r, c, function() return valid, function() { valid = false; }, null);
		check(!m.choose("dash.available") && c.signal == "player.alive", "Recheck identity after snapshot callback");
	}
	static function history():Void {
		var r = new AuraRuleDef(); var c = new AuraConditionDef(); c.signal = "player.alive"; c.op = "is"; c.boolValue = true;
		r.conditions.push(c); var group = AuraRuleMutations.addGroup(r); AuraRuleMutations.move(r, r.nodes[0], group); group.negate = true;
		var before = dump(r); var undo = new UndoStack<String>(); var m = new AuraConditionPickerModel(); var changes = 0;
		m.open(r, c, null, function() undo.push("Choose condition", dump(r)), function() changes++); m.choose("dash.available");
		var after = dump(r); var restored = AuraRuleCodec.fromDyn(haxe.Json.parse(undo.undo(after)));
		check(restored.conditions[0].signal == "player.alive" && restored.nodes[0].negate && changes == 1, "Undo restores nested leaf choice and group NOT");
		restored = AuraRuleCodec.fromDyn(haxe.Json.parse(undo.redo(before)));
		check(restored.conditions[0].signal == "dash.available" && restored.nodes[0].nodes[0].conditionIndex == 0 && !undo.canRedo(), "Redo restores selection without changing group references");
	}
	static function owners():Void {
		function newRule():AuraRuleDef {
			var r = new AuraRuleDef(); var c = new AuraConditionDef(); c.signal = "player.alive"; r.conditions.push(c); return r;
		}
		var picker = new AuraConditionPickerModel(); var current = newRule(); var owned = current;
		picker.open(owned, owned.conditions[0], function() return current == owned, null, null); current = newRule();
		check(!picker.choose("dash.available") && owned.conditions[0].signal == "player.alive", "Activation rule replacement cancels pending selection");
		var state = new AuraStateDef("state", "State"); state.rule = newRule(); var original = state.rule;
		var states = [state]; picker.open(original, original.conditions[0], function() return states.indexOf(state) >= 0 && state.rule == original, null, null);
		states.resize(0); check(!picker.choose("dash.available"), "Deleted state cannot receive a choice from its open picker");
		var element = AuraCanvasElement.text("Layer", 0, 0); element.visibilityRule = newRule(); original = element.visibilityRule;
		picker.open(original, original.conditions[0], function() return element.visibilityRule == original, null, null); element.visibilityRule = null;
		check(!picker.choose("dash.available"), "Removed canvas visibility rule cancels pending selection");
		var nested = newRule(); var group = AuraRuleMutations.addGroup(nested);
		picker.open(nested, nested.conditions[0], null, null, null); AuraRuleMutations.move(nested, nested.nodes[0], group);
		check(picker.choose("dash.available") && group.nodes[0].conditionIndex == 0 && nested.version == 2, "Nested node placement preserves leaf identity for selection");
		var empty = new AuraConditionPickerModel([]); empty.setQuery("anything"); empty.moveHighlight(1);
		check(empty.matches.length == 0 && empty.groups.length == 0 && empty.highlighted() == null, "Empty catalog state is safe");
	}
}
