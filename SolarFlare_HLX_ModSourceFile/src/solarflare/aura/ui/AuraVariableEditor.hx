package solarflare.aura.ui;

import solarflare.ui.Localization;

import imgui.ImGui;
import solarflare.ui.UiChrome;
import solarflare.ui.UiScope;
import solarflare.ui.ThemePalette;
import imgui.Enums.ImGuiChildFlags;
import imgui.Enums.ImGuiCol;
import imgui.Enums.ImGuiStyleVar;
import imgui.Enums.ImGuiKey;
import solarflare.aura.*;
import solarflare.aura.signal.*;
import solarflare.cdb.AuraCatalog;
import solarflare.ui.ByteUtil;
import solarflare.ui.SettingsStore;
import solarflare.ui.UiActionQueue;

/** Draft fields belong to the modal. Only Save changes the selected aura. */
class AuraVariableEditor {
	var selected:AuraVariableDef;
	var librarySearch = new hl.Bytes(160);
	var libraryFilter = "";
	var filtered:Array<AuraVariableDef> = [];
	var editing = false;
	var picker = new AuraConditionPicker("canvas_variable");
	var pending:Array<AuraVariableDef> = [];
	var reserved:Array<AuraVariableDef> = [];
	var browsing = false;
	var rawAlias = new hl.Bytes(128);
	var alias = "";
	var customAlias = false;
	var draftSignal:AuraConditionDef;
	var draftUi:AuraConditionUiState;
	var context = new AuraRuleEditorContext("var_source",new AuraRuleDef(),new AuraRuleResult(),[],false);
	var original:AuraVariableDef;
	var removing:AuraVariableDef;
	var replacement:AuraVariableDef;
	var owner:AuraDef;
	var host:CanvasHost;
	static function label(id:String):String {
		var s = AuraCatalog.label(id);
		return AuraCatalog.validName(s) ? s : id;
	}

	public function new(host:CanvasHost) this.host = host;

	public function start(a:AuraDef):Void {
		owner = a;
		picker.cancel();
		pending.resize(0);
		reserved.resize(0);
		editing = false;
		removing = null;
		selected = a == null || a.variables.length == 0 ? null : a.variables[0];
		resetFilter();
	}

	function draft(v:AuraVariableDef):Void {
		original = v;
		editing = true;
		pending.resize(0);
		reserved = owner.variables.copy();
		selectSignal(v == null ? "" : v.signal,v == null ? "" : v.subject,v == null ? null : v.activation);
		if (v == null) browse();
	}

	function browse():Void {
		var c = draftSignal;
		var previous = pending.length == 0 ? null : pending[pending.length - 1];
		context.rule.conditions = [c];
		picker.requestDraft(context.rule,c,function() {
			var d = AuraSignalCatalog.find(c.signal);
			AuraVariableDef.defaultTest(c);
			if (previous != null && d.subjectKind != "script" && d.subjectKind == previous.descriptor.subjectKind)
				c.subject = previous.subject;
			draftUi = new AuraConditionUiState();
			draftUi.draftOnly = true;
			suggestAlias();
		},owner.rule,function(row) selectSignal(row.signal,row.subject,row));
	}

	function commit(old:AuraVariableDef, next:AuraVariableDef, additions:Array<AuraVariableDef>):Void {
		host.canvasSnapshot("Canvas Variables");
		var vars = owner.variables.copy();
		if (old != null) {
			AuraVariables.references(owner.canvasElements,owner.states,old,next,true);
			if (editing) vars[vars.indexOf(old)] = next;
			else vars.remove(old);
		}
		for (v in additions) vars.push(v);
		owner.variables = vars;
		selected = additions.length > 0 ? additions[0] : next != null ? next : vars.length > 0 ? vars[0] : null;
		resetFilter();
		owner.sizeDirty = true;
		for (el in owner.canvasElements) el.variableText = null;
		SettingsStore.markDirty();
		editing = false;
		removing = null;
	}

	function resetFilter():Void {
		ByteUtil.clearBytes(librarySearch,160);
		libraryFilter = "";
		refilter();
	}

	function refilter():Void {
		filtered.resize(0);
		if (owner == null) return;
		for (v in owner.variables) if (libraryFilter == "" || (v.token + " " + v.descriptor.group + " " +
			v.descriptor.label + " " + (v.signal == "custom.script" ? "" : v.subject + " " + label(v.subject))).toLowerCase().indexOf(libraryFilter) >= 0)
			filtered.push(v);
	}

	static function reading(v:AuraVariableDef):String {
		if (!v.value.known) return v.statusSource() && v.value.code == MISSING_SUBJECT ? "Inactive" : "Unavailable";
		if (v.descriptor.kind == Boolean) return v.value.boolValue ? "True (1)" : "False (0)";
		var live = AuraVariableDef.display(v.value,false);
		return live == "" ? "Unavailable" : live;
	}

	public function draw(a:AuraDef,reference:Void->Void):Void {
		if (owner != a) start(a);
		var theme = ThemePalette.current();
		var warn = ThemePalette.status(ThemePalette.STATUS_WARN);
		ImGui.pushStyleColor(ImGuiCol.ChildBg,ImGui.vec4(warn.x,warn.y,warn.z,0.12));
		ImGui.pushStyleColor(ImGuiCol.Border,warn);
		ImGui.pushStyleColor(ImGuiCol.Text,warn);
		try {
			UiScope.child("##variable_scope",ImGui.vec2(0,0),function() {
				ImGui.textWrapped("Only available in this aura  /  " + a.displayLabel());
				ImGui.textWrapped("WHEN controls the whole aura. Each variable controls its own linked layers, independently of the main trigger.");
			},ImGuiChildFlags.Borders | ImGuiChildFlags.AutoResizeY | ImGuiChildFlags.AlwaysUseWindowPadding);
		} catch (e:Dynamic) { ImGui.popStyleColor(3); throw e; }
		ImGui.popStyleColor(3);
		ImGui.pushStyleVar(ImGuiStyleVar.FrameRounding,3);
		ImGui.pushStyleVar(ImGuiStyleVar.FramePadding,ImGui.vec2(9,6));
		ImGui.pushStyleVar(ImGuiStyleVar.FrameBorderSize,1);
		ImGui.pushStyleColor(ImGuiCol.FrameBg,theme.windowBg);
		ImGui.pushStyleColor(ImGuiCol.Button,ImGui.vec4(theme.border.x,theme.border.y,theme.border.z,0.34));
		try {
			drawPanels(a,reference);
		} catch (e:Dynamic) { ImGui.popStyleColor(2); ImGui.popStyleVar(3); throw e; }
		ImGui.popStyleColor(2);
		ImGui.popStyleVar(3);
		browsing = picker.isOpen();
		picker.draw();
	}

	public function closeRequested():Bool {
		if (editing || removing != null) {
			ImGui.textDisabled(editing ? "Cancel to discard unsaved changes." : "Confirm deletion or cancel.");
			if (!browsing && ImGui.isKeyPressed(ImGuiKey.Escape,false)) {
				editing = false;
				removing = null;
			}
			return false;
		}
		return UiChrome.ghostButton(Localization.label("Close##cv_variables_close"),ImGui.vec2(112,28)) || ImGui.isKeyPressed(ImGuiKey.Escape,false);
	}

	function drawPanels(a:AuraDef,reference:Void->Void):Void {
		var avail = ImGui.getContentRegionAvail();
		var wide = avail.x >= 780;
		var h:Single = Math.max(200,avail.y - 46);
		var left:Single = wide ? Math.max(310,Math.min(420,avail.x * 0.39)) : 0;
		var listH:Single = wide ? h : Math.min(218,h * 0.43);
		UiChrome.celChild("##var_library",ImGui.vec2(left,listH),drawLibrary);
		if (wide) ImGui.sameLine(0,10);
		UiChrome.celChild("##var_detail",ImGui.vec2(0,wide ? h : h-listH-8),function() {
			drawDetail(a);
			if (!editing && removing == null) {
				UiChrome.gap(12);
				reference();
			}
		});
	}

	function drawLibrary():Void {
		if (editing && original == null) {
			UiChrome.centeredHeader("New variables");
			ImGui.textWrapped("Choose a condition and name its token. Use Add another condition to include more in the same save.");
			UiChrome.gap(10);
			UiChrome.subHeader("Current token");
			ImGui.textWrapped(alias == "" ? "Choose a source to suggest a name." : "{" + alias + "}");
			if (pending.length > 0) UiChrome.subHeader("Also included  (" + pending.length + ")");
			var drop:AuraVariableDef = null;
			for (v in pending) {
				ImGui.separator();
				if (danger("Remove##" + v.id)) drop = v;
				AuraRuleChrome.sameLineIfFits(150);
				ImGui.textWrapped(v.token);
				ImGui.textWrapped(v.descriptor.label);
			}
			if (drop != null) { pending.remove(drop); reserved.remove(drop); }
			return;
		}
		UiChrome.centeredHeader("Aura variables  (" + owner.variables.length + ")");
		if (!editing && removing == null && UiChrome.accentButton("+ Add Variable",ImGui.vec2(0,36))) draft(null);
		ImGui.setNextItemWidth(-1);
		if (ImGui.inputTextWithHint("##var_filter","Search tokens, effects or signals...",librarySearch,160)) {
			libraryFilter = ByteUtil.readBytes(librarySearch,160).toLowerCase();
			refilter();
		}
		UiScope.child("##variable_list",ImGui.vec2(0,0),function() {
			if (filtered.length == 0) ImGui.textWrapped(owner.variables.length == 0 ?
				"Add a variable to display a live value on your canvas." : "No matches. Try another name or clear the search.");
			for (v in filtered) {
				if (ImGui.selectable(v.token + "##select_" + v.id,selected == v,imgui.Enums.ImGuiSelectableFlags.NoAutoClosePopups) && !editing && removing == null) selected = v;
				if (ImGui.isItemHovered()) ImGui.setTooltip(v.token + " / " + v.descriptor.label);
				ImGui.textColored(ThemePalette.status(v.value.known ? ThemePalette.STATUS_INFO : ThemePalette.STATUS_WARN),reading(v));
				AuraRuleChrome.sameLineIfFits(ImGui.calcTextSize(v.descriptor.group).x + 12);
				ImGui.textDisabled(v.descriptor.group);
				ImGui.separator();
			}
		});
	}

	function drawDetail(a:AuraDef):Void {
		if (editing) {
			UiChrome.centeredHeader(original == null ? "Configure variable" : "Edit variable");
			drawSignal();
			return;
		}
		if (removing != null) {
			var n = AuraVariables.references(a.canvasElements,a.states,removing);
			ImGui.textWrapped("Delete " + removing.token + "? " + n + " reference(s).");
			if (n > 0) {
				ImGui.textWrapped("Removing bindings clears tokens, restores default layer sources and keeps rule comparisons as independent conditions.");
				if (ImGui.beginCombo("Replace with",replacement == null ? "Remove bindings" : replacement.token)) {
					if (ImGui.selectable("Remove bindings",replacement == null)) replacement = null;
					for (v in a.variables) if (v != removing && v.property == removing.property && ImGui.selectable(v.token,replacement == v)) replacement = v;
					ImGui.endCombo();
				}
			}
			if (danger("Confirm deletion")) commit(removing,replacement,[]);
			ImGui.sameLine();
			if (ImGui.button(Localization.label("Cancel"))) removing = null;
			return;
		}
		var v = selected;
		if (v == null) {
			UiChrome.centeredHeader("Using variables");
			ImGui.textWrapped("A variable gives a live value a name. Use it to show a reminder, print a stack count or drive a timer. For self-buffs, use ANY in WHEN and give each missing buff its own canvas group. Each reminder disappears when you regain that buff.");
			return;
		}
		UiChrome.centeredHeader("Live value");
		ImGui.textWrapped(v.token + "   " + reading(v));
		if (v.activation != null) ImGui.textWrapped(AuraConditionEditor.humanConditionSummary(v.activation));
		var active = v.active();
		ImGui.textWrapped(v.activeToken + "   " + (active == null ? "Unavailable" : active ? "Active (1)" : "Inactive (0)"));
		UiChrome.gap(8);
		if (ImGui.button("Copy token",ImGui.vec2(112,27))) UiActionQueue.copyText(v.token,"Copied " + v.token);
		AuraRuleChrome.sameLineIfFits(134);
		if (ImGui.button("Copy active token")) UiActionQueue.copyText(v.activeToken,"Copied " + v.activeToken);
		AuraRuleChrome.sameLineIfFits(80);
		if (ImGui.button(Localization.label("Edit##var"),ImGui.vec2(76,27))) draft(v);
		AuraRuleChrome.sameLineIfFits(84);
		if (danger("Delete##var")) { removing = v; replacement = null; }
		UiChrome.gap(12);
		UiChrome.subHeader("Source and usage");
		ImGui.textWrapped(v.descriptor.group + " / " + v.descriptor.label);
		if (v.subject != "" && v.signal != "custom.script") {
			var name = label(v.subject);
			ImGui.textWrapped(name == v.subject ? name : name + "  [" + v.subject + "]");
		}
		ImGui.textDisabled(AuraVariables.references(a.canvasElements,a.states,v) + " layer and rule reference(s)");
	}

	function selectSignal(id:String,subject:String,?test:AuraConditionDef):Void {
		draftSignal = test == null ? new AuraConditionDef() : test.clone();
		draftSignal.signal = id;
		draftSignal.subject = subject;
		if (test == null) AuraVariableDef.defaultTest(draftSignal);
		draftUi = new AuraConditionUiState();
		draftUi.draftOnly = true;
		customAlias = original != null;
		alias = customAlias ? original.alias : "";
		suggestAlias();
	}

	function suggestAlias():Void {
		var d = AuraSignalCatalog.find(draftSignal.signal);
		if (!customAlias && d != null) {
			var base = draftSignal.subject == "" || d.subjectKind == "script" ? d.label : label(draftSignal.subject) + "_" +
				(AuraVariableDef.batch(d.id) ? AuraVariableDef.suffix(d.id.substr(d.id.lastIndexOf(".") + 1)) : d.label);
			alias = AuraVariableDef.unique(reserved,AuraVariableDef.slug(base));
		}
		ByteUtil.fillBuf(rawAlias,128,alias);
	}

	function usedByMeter():Bool {
		if (original != null) for (el in owner.canvasElements) if (el.timerLayer() && el.variableId == original.id) return true;
		return false;
	}

	static function danger(caption:String):Bool {
		ImGui.pushStyleColor(ImGuiCol.Text,ThemePalette.status(ThemePalette.STATUS_DANGER));
		var clicked = ImGui.button(caption);
		ImGui.popStyleColor();
		return clicked;
	}

	static final NUMERIC_OPS = ["gte","gt","eq","lte","lt","neq"];
	static final TIME_OPS = ["within","gte","gt","eq","lte","lt","neq"];
	static final PRESENCE_OPS = ["present","absent"];
	static final BOOLEAN_OPS = ["is","isNot"];

	static function opLabel(op:String):String return switch (op) {
		case "gte": "At least";
		case "gt": "More than";
		case "eq": "Exactly";
		case "lte": "At most";
		case "lt": "Less than";
		case "neq": "Not equal to";
		case "within": "Within";
		case "present": "Present";
		case "absent": "Absent";
		case "is": "True";
		case "isNot": "False";
		default: op;
	}

	function drawActivation(c:AuraConditionDef,d:AuraSignalDescriptor):Void {
		draftUi.bind(c);
		var presence = AuraConditionValidator.isStatusPresence(d.id);
		var numeric = d.kind != Boolean;
		if (!numeric && !presence && !c.boolValue) {
			c.op = c.op == "is" ? "isNot" : "is";
			c.boolValue = true;
			draftUi.boolRef.set(true);
		}
		var options = presence ? PRESENCE_OPS : !numeric ? BOOLEAN_OPS : d.kind == Duration ? TIME_OPS : NUMERIC_OPS;
		UiChrome.subHeader("2. Active when");
		ImGui.setNextItemWidth(150);
		var picked = solarflare.ui.UiLayout.stringCombo("activation",c.op,options,opLabel);
		if (picked != null) c.op = picked;
		if (numeric) {
			AuraRuleChrome.sameLineIfFits(170);
			ImGui.setNextItemWidth(164);
			var pct = d.kind == Percent;
			var ref = pct ? draftUi.percentRef : draftUi.numberRef;
			var max = pct ? 100.0 : d.kind == Count ? 9999.0 : d.kind == Duration ? 3600.0 : 1e12;
			var format = pct ? "%.1f%%" : d.kind == Count ? "%.0f" : d.kind == Duration ? "%.1fs" : "%.2f";
			if (solarflare.ui.NumberField.draw("##activation_value",ref,d.kind == Number ? -1e12 : 0,max,format)) {
				if (d.kind == Count) ref.set(Math.round(ref.get()));
				c.numberValue = ref.get() / (pct ? 100 : 1);
			}
		}
		AuraRuleChrome.sameLineIfFits(95);
		if (ImGui.checkbox("Invert##activation",draftUi.negateRef)) c.negate = draftUi.negateRef.get();
		ImGui.textWrapped(AuraConditionEditor.humanConditionSummary(c));
	}

	function drawSignal():Void {
		UiChrome.subHeader("1. Condition source");
		if (ImGui.button("Choose from all conditions...",ImGui.vec2(232,34))) browse();
		var c = draftSignal;
		var d = AuraSignalCatalog.find(c.signal);
		if (d != null) {
			UiChrome.gap(8);
			if (d.subjectKind == "status" || d.subjectKind == "skill" || d.subjectKind == "consumable") {
				ImGui.setNextItemWidth(-1);
				if (ImGui.beginCombo("##variable_property",d.group + " / " + d.label)) {
					for (prop in AuraSignalCatalog.all()) {
						if (prop.subjectKind != d.subjectKind || prop.group != d.group) continue;
						if (ImGui.selectable(prop.label + "##prop_" + prop.id,prop.id == d.id) && prop.id != d.id) {
							var keepAlias = customAlias;
							var name = alias;
							selectSignal(prop.id,c.subject);
							if (keepAlias) { customAlias = true; alias = name; ByteUtil.fillBuf(rawAlias,128,name); }
						}
					}
					ImGui.endCombo();
					if (draftSignal != c) return;
				}
			} else ImGui.textColored(ThemePalette.status(ThemePalette.STATUS_INFO),d.group + " / " + d.label);
			var before = c.subject;
			AuraConditionEditor.variableSubject(context,c,draftUi);
			if (before != c.subject || d.id != c.signal) suggestAlias();
			if (d.id != c.signal) return;
			UiChrome.gap(10);
			drawActivation(c,d);
			UiChrome.gap(8);
			UiChrome.subHeader("3. Token name");
			ImGui.setNextItemWidth(-1);
			if (ImGui.inputText("##Token alias",rawAlias,128)) {
				alias = ByteUtil.readBytes(rawAlias,128);
				customAlias = true;
			}
			var existing = AuraVariableDef.named(reserved,alias);
			var issue = !AuraVariableDef.validSubject(c.signal,c.subject) ? "Choose a valid subject or expression."
				: !AuraVariableDef.valid(alias) || (existing != null && existing != original) ? "Use a unique lowercase alias with letters, digits and underscores."
				: original == null && reserved.length >= AuraVariableDef.MAX ? "Variable limit reached."
				: usedByMeter() && !AuraVariableDef.canMeter(c.signal) ? "Unbind timer layers before choosing this signal." : "";
			if (original != null && !AuraVariableDef.batch(c.signal) && !StringTools.startsWith(c.signal,"consumable."))
				for (el in owner.canvasElements) if (el.kind == "text" && el.variableId == original.id)
					issue = "Set the linked text layer source to Aura default before switching. Insert this token directly.";
			if (issue != "") ImGui.textWrapped(issue);
			else {
				ImGui.textWrapped("Value  {" + alias + "}     Active (1 or 0)  {" + alias + ".active}");
				UiChrome.gap(12);
				if (original == null && reserved.length + 1 < AuraVariableDef.MAX && ImGui.button("+ Add another condition")) {
					var v = new AuraVariableDef(AuraVariableDef.nextId(reserved),alias,c.signal,c.subject,c);
					pending.push(v);
					reserved.push(v);
					selectSignal("","");
					browse();
					return;
				}
				var caption = original != null ? "Save changes" : pending.length == 0 ? "Create variable" : "Create " + (pending.length + 1) + " variables";
				if (UiChrome.accentButton(caption,ImGui.vec2(0,36))) {
					var v = new AuraVariableDef(original == null ? AuraVariableDef.nextId(reserved) : original.id,alias,c.signal,c.subject,c);
					if (original == null) {
						pending.push(v);
						commit(null,null,pending);
					} else commit(original,v,[]);
					return;
				}
			}
		} else if (pending.length > 0) {
			if (UiChrome.accentButton("Create " + pending.length + (pending.length == 1 ? " variable" : " variables"),ImGui.vec2(0,36))) {
				commit(null,null,pending);
				return;
			}
		}
		if (ImGui.button(Localization.label("Cancel##draft"))) editing = false;
	}
}
