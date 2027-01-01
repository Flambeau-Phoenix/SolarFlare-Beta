package solarflare.geaux;

import solarflare.ui.Localization;

import haxe.Json;
import solarflare.ui.EditorWindow;
import solarflare.ui.UiChrome;
import solarflare.ui.UiLayout;
import solarflare.ui.BuilderSlider;
import solarflare.ui.GameIcons;
import solarflare.ui.SettingsStore;
import solarflare.ui.ByteUtil;
import solarflare.ui.ConfigPanel;
import solarflare.ui.FeatureProfiles;
import solarflare.ui.SearchBar;
import solarflare.ui.UndoManager;
import solarflare.ui.ToastManager;
import solarflare.ui.DragDropHelper;
import solarflare.ui.ContextMenuSystem;
import solarflare.ui.CursorCaptureFix;
import solarflare.ui.UiActionQueue;
import solarflare.ui.UiActionQueue.UiActionKind;
import solarflare.geaux.GeauxConfig.GeauxStyle;
import imgui.ImGui;
import imgui.Enums.ImGuiCol;
import imgui.Enums.ImGuiChildFlags;
import imgui.ref.BoolRef;

/**
 * Floating Geaux action-bar designer — single full-height workspace (no tabs).
 */
class GeauxBuilder {
	public var open = new BoolRef(false);
	var cfg:GeauxConfig;
	var host:ConfigPanel;
	var preview:GeauxBar;
	var selected:Int = -1;
	var swapMode:Bool = false;
	var previewZoom = new imgui.ref.FloatRef(1);
	var previewFit:Bool = true;
	var glowEditBefore:Dynamic = null;
	static var glowNames = ["Neon Magenta", "Solar Gold", "Arcane Cyan", "Fel Green"];
	static var glowRgb = [0xFF40C0, 0xFFC040, 0x40DFFF, 0x69FF40];

	var searchBar = new SearchBar("Search skills & prayers...", 128);
	var search:String = "";
	var categoryFilter:String = "All";
	var undoMgr = new UndoManager<Dynamic>(30);

	static inline var DIAG_CAP:Int = 8192;
	var diagBuf = new hl.Bytes(DIAG_CAP);
	var diagRevision:Int = -1;
	var layoutRevision:Int = 0;
	var showDiag:Bool = false;
	var assignPopupCell:Int = -1;
	var assignSearch = new SearchBar("Filter skills to assign...", 96);

	public function new(cfg:GeauxConfig, host:ConfigPanel) {
		this.cfg = cfg;
		this.host = host;
		preview = new GeauxBar();
		ByteUtil.clearBytes(diagBuf, DIAG_CAP);
	}

	public function clearTransientState():Void {
		selected = -1;
		swapMode = false;
	}
 public function resetProfileState():Void {
  clearTransientState(); undoMgr.clear(); glowEditBefore=null; assignPopupCell=-1; bumpRevision();
 }

	public function applyExternalLayout(snap:Dynamic, actionName:String):Void {
		if (cfg == null || snap == null)
			return;
		snapshot(actionName);
		cfg.applyLayout(snap);
		selected = -1;
		swapMode = false;
		bumpRevision();
		SettingsStore.markDirty();
	}

	function bumpRevision():Void layoutRevision++;

	function drawGlowNumber(id:String, value:imgui.ref.FloatRef, spread:Bool):Void {
		var before = cfg.dumpLayout();
		var changed = ImGui.inputFloat(id, value, 0, 0, spread ? "%.1f px" : "%.2fx");
		if (ImGui.isItemActivated()) glowEditBefore = before;
		if (changed) {
			value.set(spread ? solarflare.aura.AuraGlowStyle.spread(value.get()) : solarflare.aura.AuraGlowStyle.strength(value.get()));
			SettingsStore.markDirty();
		}
		if (ImGui.isItemDeactivatedAfterEdit() && glowEditBefore != null) {
			undoMgr.push("Glow setting", glowEditBefore); glowEditBefore = null;
		}
	}
	function snapshot(actionName:String):Void {
		if (cfg != null)
			undoMgr.push(actionName, cfg.dumpLayout());
	}

	function applySnapshot(snap:Dynamic):Void {
		if (cfg != null && snap != null) {
			cfg.applyLayout(snap);
			selected = -1;
			swapMode = false;
			bumpRevision();
			SettingsStore.markDirty();
		}
	}

	public function draw():Void {
		if (!open.get() || cfg == null) {
			clearTransientState();
			return;
		}
		if (!CursorCaptureFix.cursorFree)
			return;

		cfg.ensureSlots();
		if (selected >= cfg.visibleCount()) {
			selected = -1;
			swapMode = false;
		}

		EditorWindow.drawMenuWindow(Localization.label("Geaux Builder###SolarFlare.GeauxBuilder"), open, 1400, 900, function() {
			drawMenuBar();
			drawTopToolbar();
			ImGui.separator();

			var avail = ImGui.getContentRegionAvail();
			var wide = avail.x >= UiLayout.WIDE_BREAKPOINT;
			var leftW:Single = wide ? Math.max(280, Math.min(360, avail.x * 0.25)) : Math.max(220, avail.x * 0.38);
			var rightW:Single = wide ? Math.min(300, avail.x * 0.24) : 0;
			var midW:Single = Math.max(1, avail.x - leftW - rightW - (wide ? 16 : 8));
			var paneH:Single = Math.max(1, avail.y - 4);
			UiChrome.celChild("##gb_left", ImGui.vec2(leftW, paneH), drawLeftControls);
			ImGui.sameLine();
			UiChrome.celChild("##gb_mid", ImGui.vec2(midW, paneH), function() {
				if (wide) drawCenterPreview();
				else {
					solarflare.ui.UiScope.child("##gb_preview_compact", ImGui.vec2(0, Math.max(1, paneH * 0.6)), drawCenterPreview);
					solarflare.ui.UiScope.child("##gb_catalog_compact", ImGui.vec2(0, 0), drawRightCatalog);
				}
			});
			if (wide) {
				ImGui.sameLine();
				UiChrome.celChild("##gb_right", ImGui.vec2(0, paneH), drawRightCatalog);
			}
		}, false, true);
	}

	function drawMenuBar():Void {
		if (!ImGui.beginMenuBar())
			return;
		if (ImGui.beginMenu(Localization.label("Open"))) {
			if (ImGui.menuItem(Localization.label("SolarFlare Hub"), "F6") && host != null)
				host.open.set(true);
			if (ImGui.menuItem(Localization.label("Aura Builder")) && host != null && host.auraBuilder != null)
				host.auraBuilder.open.set(true);
			if (ImGui.menuItem(Localization.label("Resource Tracker")) && host != null && host.resourceTracker != null)
				host.resourceTracker.open.set(true);
			ImGui.endMenu();
		}
		if (ImGui.beginMenu(Localization.label("File"))) {
			if (ImGui.menuItem(Localization.label("Save"), "Ctrl+S")) {
				cfg.ensureSlots();
				UiActionQueue.save();
			}
			if (ImGui.menuItem(Localization.label("Reset Dock Layout")))
				UiActionQueue.enqueue(UiActionKind.ResetDockLayout);
			ImGui.endMenu();
		}
		if (ImGui.beginMenu("Geaux")) {
			if (ImGui.menuItem(Localization.label("Diagnostics"), null, showDiag)) showDiag = !showDiag;
			if (ImGui.menuItem(Localization.label("Show Geaux Grid"), null, cfg.enabled.get())) {
				cfg.enabled.set(!cfg.enabled.get());
				SettingsStore.markDirty();
			}
			if (ImGui.menuItem(Localization.label("Lock Bar"), null, cfg.chrome.locked.get())) {
				cfg.chrome.locked.set(!cfg.chrome.locked.get());
				SettingsStore.markDirty();
			}
			ImGui.endMenu();
		}
		if (ImGui.beginMenu(Localization.label("Edit"))) {
			if (ImGui.menuItem(Localization.label("Undo"), "Ctrl+Z", false, undoMgr.canUndo())) {
				var snap = undoMgr.undo(cfg.dumpLayout());
				if (snap != null) applySnapshot(snap);
			}
			if (ImGui.menuItem(Localization.label("Redo"), "Ctrl+Y", false, undoMgr.canRedo())) {
				var snap = undoMgr.redo(cfg.dumpLayout());
				if (snap != null) applySnapshot(snap);
			}
			ImGui.endMenu();
		}
		ImGui.endMenuBar();
	}

	function drawTopToolbar():Void {
		var right = ImGui.getCursorScreenPos().x + ImGui.getContentRegionAvail().x;
		solarflare.ui.HudControls.draw("gb_top",cfg.enabled.get(),cfg.chrome.locked.get(),cfg.chrome.transparent.get(),function(i,on) {
			if(i==0) {
				cfg.enabled.set(on); cfg.sizeDirty=true; cfg.chrome.posDirty=true;
				ToastManager.info(on?"Geaux bar enabled":"Geaux bar hidden");
			} else if(i==1) cfg.chrome.locked.set(on); else cfg.chrome.transparent.set(on);
			SettingsStore.markDirty();
		});
		var historyWidth = ImGui.calcTextSize(Localization.text("Undo") + Localization.text("Redo") + Localization.text("Share")).x + 120;
		if (right - ImGui.getItemRectMax().x >= historyWidth) ImGui.sameLine(0, 14);
		ImGui.beginDisabled(!undoMgr.canUndo());
		if (UiChrome.ghostButton(Localization.label("Undo##gb_undo"))) {
			var snap = undoMgr.undo(cfg.dumpLayout());
			if (snap != null) applySnapshot(snap);
		}
		ImGui.endDisabled();

		ImGui.sameLine();
		ImGui.beginDisabled(!undoMgr.canRedo());
		if (UiChrome.ghostButton(Localization.label("Redo##gb_redo"))) {
			var snap = undoMgr.redo(cfg.dumpLayout());
			if (snap != null) applySnapshot(snap);
		}
		ImGui.endDisabled();

		ImGui.sameLine(0, 14);
		if (UiChrome.ghostButton(Localization.label("Share##gb_share"))) ImGui.openPopup("##gb_share_menu");
		if (ImGui.beginPopup("##gb_share_menu")) {
			if (ImGui.menuItem(Localization.label("Copy Share Key")))
				UiActionQueue.enqueue(UiActionKind.ExportGeauxClipboard);
			if (ImGui.menuItem(Localization.label("Import Share Key")))
				UiActionQueue.enqueue(UiActionKind.ImportGeauxClipboard);
			ImGui.endPopup();
		}
		FeatureProfiles.drawToolbar(host, "geaux", "geaux_builder");
	}

	function drawLeftControls():Void {
		UiChrome.sectionHeader(Localization.text("Grid & Slots"));
		if (ImGui.checkbox(Localization.label("Remember weapon cells##gb_weapon_cells"), cfg.rememberWeapons))
			cfg.weaponModeChanged();
		if (ImGui.isItemHovered()) ImGui.setTooltip(Localization.text("Assign each weapon skill once. Clear Slot forgets all weapons in that cell."));
		UiLayout.propertyGrid("##gb_grid_props", function() {
			UiLayout.propertyRow(Localization.text("Rows"), function() {
				var before = cfg.dumpLayout();
				if (ImGui.sliderInt("##gb_rows", cfg.rows, GeauxConfig.MIN_DIM, GeauxConfig.MAX_DIM)) {
					undoMgr.push("Resize Rows", before); cfg.ensureSlots(); GeauxCache.markSlotsDirty(); bumpRevision(); SettingsStore.markDirty();
				}
			});
			UiLayout.propertyRow(Localization.text("Columns"), function() {
				var before = cfg.dumpLayout();
				if (ImGui.sliderInt("##gb_cols", cfg.cols, GeauxConfig.MIN_DIM, GeauxConfig.MAX_DIM)) {
					undoMgr.push("Resize Columns", before); cfg.ensureSlots(); GeauxCache.markSlotsDirty(); bumpRevision(); SettingsStore.markDirty();
				}
			});
		}, 0, ImGui.getContentRegionAvail().x * 0.4, 24);

		UiChrome.subHeader(Localization.text("Quick Presets"));
		var presets = [
			{label: "1x4", r: 1, c: 4},
			{label: "1x6", r: 1, c: 6},
			{label: "2x3", r: 2, c: 3},
			{label: "2x4", r: 2, c: 4},
			{label: "2x5", r: 2, c: 5},
			{label: "3x4", r: 3, c: 4}
		];
		UiLayout.inlineSplit("##gb_presets_r0", 3, function(index:Int, cellW:Single) {
			var item = presets[index];
			if (UiChrome.ghostButton(item.label + "##gb_preset_" + index, ImGui.vec2(cellW, 28)))
				applyPreset(item.label, item.r, item.c);
		});
		UiLayout.inlineSplit("##gb_presets_r1", 3, function(index:Int, cellW:Single) {
			var item = presets[index + 3];
			if (UiChrome.ghostButton(item.label + "##gb_preset_" + (index + 3), ImGui.vec2(cellW, 28)))
				applyPreset(item.label, item.r, item.c);
		});

		UiChrome.sectionHeader(Localization.text("Selected Slot"));
		if (selected >= 0 && selected < cfg.visibleCount()) {
			var currentSkill = cfg.slotIds[selected];
			ImGui.text('Slot #${selected + 1}: ${currentSkill.length > 0 ? currentSkill : "Empty"}');
			UiLayout.propertyGrid("##gb_slot_props", function() {
				UiLayout.propertyRow(Localization.text("Actions"), function() {
					UiLayout.inlinePair(
						"##gb_slot_actions",
						function(w:Single) {
							if (UiChrome.ghostButton("Clear Slot##gb_clear_slot", ImGui.vec2(w, 0))) {
								snapshot("Clear Slot");
								cfg.clearCell(selected);
								bumpRevision();
								ToastManager.info('Slot #${selected + 1} cleared.');
							}
						},
						function(w:Single) {
							if (UiChrome.navButton(
								swapMode ? "Cancel Swap##gb_swap" : "Swap Mode##gb_swap",
								swapMode,
								ImGui.vec2(w, 0)
							)) {
								swapMode = !swapMode;
								ToastManager.info(swapMode ? "Click another cell to swap" : "Swap cancelled");
							}
						}
					);
				});
				UiLayout.propertyRow(
					Localization.text("Native key"),
					function() {
						var key = GeauxBindingLabels.at(selected).primary;
						ImGui.text(key.length == 0 ? "-" : key);
					}
				);
			}, 0, ImGui.getContentRegionAvail().x * 0.4, 24);
		} else {
			ImGui.textDisabled("Click a cell in the preview to configure it.");
		}

		UiChrome.sectionHeader(Localization.text("Looks"));
		var style = cfg.style != null ? cfg.style : (cfg.style = new GeauxStyle());

		if (UiChrome.groupHeader("Layout##gb_grp_layout", true)) {
			UiLayout.propertyGrid("##gb_look_layout", function() {
				UiLayout.propertyRow(Localization.text("Outer pad"), function() {
					if (BuilderSlider.draw("##gb_st_pad", style.padding, 0, 32, "%.0f px")) {
						cfg.sizeDirty = true;
						SettingsStore.markDirty();
					}
				});
				UiLayout.propertyRow(Localization.text("Cell gap"), function() {
					if (BuilderSlider.draw("##gb_st_gap", style.gap, 0, 24, "%.0f px"))
						SettingsStore.markDirty();
				});
				UiLayout.propertyRow(Localization.text("Border"), function() {
					if (BuilderSlider.draw("##gb_st_border", style.border, 0, 6, "%.1f px"))
						SettingsStore.markDirty();
				});
				UiLayout.propertyRow(Localization.text("Rounding"), function() {
					if (BuilderSlider.draw("##gb_st_round", style.rounding, 0, 16, "%.0f px"))
						SettingsStore.markDirty();
				});
				UiLayout.propertyRow(Localization.text("Icon scale"), function() {
					if (BuilderSlider.draw("##gb_st_glyph", style.glyphScale, 0.5, 1.4, "%.2f"))
						SettingsStore.markDirty();
				});
				UiLayout.propertyRow(Localization.text("Window alpha"), function() {
					if (BuilderSlider.draw("##gb_st_alpha", style.bgAlpha, 0, 1, "%.2f"))
						SettingsStore.markDirty();
				});
			}, 0, ImGui.getContentRegionAvail().x * 0.4, 24);

		}

		if (UiChrome.groupHeader("Bar Size##gb_grp_size", false)) {
			UiLayout.propertyGrid("##gb_bar_size", function() {
				UiLayout.propertyRow(Localization.text("Width"), function() {
					if (ImGui.sliderFloat("##gb_st_w", cfg.width, GeauxConfig.MIN_W, GeauxConfig.MAX_W, "%.0f px")) { cfg.sizeDirty = true; SettingsStore.markDirty(); }
				});
				UiLayout.propertyRow(Localization.text("Height"), function() {
					if (ImGui.sliderFloat("##gb_st_h", cfg.height, GeauxConfig.MIN_H, GeauxConfig.MAX_H, "%.0f px")) { cfg.sizeDirty = true; SettingsStore.markDirty(); }
				});
			}, 0, ImGui.getContentRegionAvail().x * 0.4, 24);
			ImGui.textDisabled('Grid ${cfg.rows.get()}x${cfg.cols.get()} - cells grow to fill the bar.');

		}

		if (UiChrome.groupHeader("Overlays##gb_grp_overlays", false)) {
			UiLayout.propertyGrid("##gb_overlays", function() {
				UiLayout.propertyRow(Localization.text("Pinwheel"), function() { if (ImGui.checkbox("##gb_st_pin", style.showPinwheel)) SettingsStore.markDirty(); });
				UiLayout.propertyRow(Localization.text("Seconds"), function() { if (ImGui.checkbox("##gb_st_cd", style.showCdText)) SettingsStore.markDirty(); });
				UiLayout.propertyRow(Localization.text("Keybind chips"), function() { if (ImGui.checkbox("##gb_st_hk", style.showHotkeys)) SettingsStore.markDirty(); });
				UiLayout.propertyRow(Localization.text("Binding text size"),function() { if(ImGui.sliderFloat("##gb_binding_scale",style.bindingScale,0.5,3,"%.2fx")) SettingsStore.markDirty(); });
				UiLayout.propertyRow(Localization.text("Charges"), function() { if (ImGui.checkbox("##gb_st_ch", style.showCharges)) SettingsStore.markDirty(); });
				UiLayout.propertyRow(Localization.text("Charge / stack size"),function() { if(ImGui.sliderFloat("##gb_charge_scale",style.chargeScale,0.5,3,"%.2fx")) SettingsStore.markDirty(); });
				UiLayout.propertyRow(Localization.text("Stacks"), function() { if (ImGui.checkbox("##gb_st_stacks", style.showStacks)) SettingsStore.markDirty(); }, "SkillScript stack count when > 1 (corner badge).");
				UiLayout.propertyRow(Localization.text("Group tags"), function() { if (ImGui.checkbox("##gb_st_tags", style.showGroupTags)) SettingsStore.markDirty(); });
			}, 0, ImGui.getContentRegionAvail().x * 0.4, 24);

		}

		if (UiChrome.groupHeader("On Cooldown##gb_grp_cd", false)) {
			UiLayout.propertyGrid("##gb_cd_props", function() {
				UiLayout.propertyRow(Localization.text("Display"), function() {
					var cdMode = style.effectiveCdDisplay();
					var cdLabel = switch (cdMode) {
						case GeauxStyle.CD_HIDE: "Hide while on cooldown";
						case GeauxStyle.CD_SHOW_FULL: "Always show (no dim)";
						default: "Show + dim on cooldown";
					};
					if (ImGui.beginCombo("##gb_cd_display", cdLabel)) {
						if (ImGui.selectable("Show + dim on cooldown##gb_cd_dim", cdMode == GeauxStyle.CD_SHOW_DIM)) {
							style.cdDisplay.set(GeauxStyle.CD_SHOW_DIM);
							style.dimOnCd.set(true);
							SettingsStore.markDirty();
						}
						if (ImGui.selectable("Hide while on cooldown##gb_cd_hide", cdMode == GeauxStyle.CD_HIDE)) {
							style.cdDisplay.set(GeauxStyle.CD_HIDE);
							style.dimOnCd.set(false);
							SettingsStore.markDirty();
						}
						if (ImGui.selectable("Always show (no dim)##gb_cd_full", cdMode == GeauxStyle.CD_SHOW_FULL)) {
							style.cdDisplay.set(GeauxStyle.CD_SHOW_FULL);
							style.dimOnCd.set(false);
							SettingsStore.markDirty();
						}
						ImGui.endCombo();
					}
				});
				UiLayout.propertyRow(Localization.text("Resources"), function() {
					if (ImGui.checkbox("##gb_st_dimnores", style.dimOnNoResource))
						SettingsStore.markDirty();
				});
				cfg.chrome.drawPositionRow("gb_st_pos");
			}, 0, ImGui.getContentRegionAvail().x * 0.4, 24);

		}

		if (UiChrome.groupHeader("Colors##gb_grp_colors", false)) {
			UiLayout.propertyGrid("##gb_colors", function() {
				var flags = imgui.Enums.ImGuiColorEditFlags.AlphaBar | imgui.Enums.ImGuiColorEditFlags.NoInputs;
				UiLayout.propertyRow(Localization.text("Window bg"), function() {
					if (ImGui.colorEdit4("##gb_col_win", style.windowBg, flags))
						SettingsStore.markDirty();
				});
				UiLayout.propertyRow(Localization.text("Empty slot"), function() {
					if (ImGui.colorEdit4("##gb_col_empty", style.emptyFill, flags))
						SettingsStore.markDirty();
				});
				UiLayout.propertyRow(Localization.text("Grid squares"), function() {
					if (ImGui.colorEdit4("##gb_col_ready", style.readyDefault, flags)) {
						style.syncReadyFillsFromDefault();
						SettingsStore.markDirty();
					}
				});
				UiLayout.propertyRow(Localization.text("Border ready"), function() {
					if (ImGui.colorEdit4("##gb_col_bready", style.borderReady, flags))
						SettingsStore.markDirty();
				});
				UiLayout.propertyRow(Localization.text("Border idle"), function() {
					if (ImGui.colorEdit4("##gb_col_bidle", style.borderIdle, flags))
						SettingsStore.markDirty();
				});
				UiLayout.propertyRow(Localization.text("CD text"), function() {
					if (ImGui.colorEdit4("##gb_col_cd", style.cdText, flags))
						SettingsStore.markDirty();
				});
			}, 0, ImGui.getContentRegionAvail().x * 0.4, 24);
			if (UiChrome.ghostButton("Reset colors##gb_col_reset", ImGui.vec2(ImGui.getContentRegionAvail().x, 28))) {
				style.resetColors();
				SettingsStore.markDirty();
			}

		}

		if (UiChrome.groupHeader("Vector Glow##gb_grp_glow", false)) {
			UiLayout.propertyGrid("##gb_glow", function() {
				UiLayout.propertyRow(Localization.text("Glow preset"), function() {
					if (ImGui.beginCombo("##gb_glow_preset", "Choose color")) {
						for (i in 0...glowNames.length) if (ImGui.selectable(glowNames[i])) {
							snapshot("Glow preset"); style.setGlowRgb(glowRgb[i]); SettingsStore.markDirty();
						}
						ImGui.endCombo();
					}
				});
				UiLayout.propertyRow(Localization.text("Custom hex"), function() {
					var before = cfg.dumpLayout();
					var changed = ImGui.colorEdit4("##gb_glow_hex", style.readyGlowColor, imgui.Enums.ImGuiColorEditFlags.DisplayHex);
					if (ImGui.isItemActivated()) glowEditBefore = before;
					if (changed) SettingsStore.markDirty();
					if (ImGui.isItemDeactivatedAfterEdit() && glowEditBefore != null) {
						undoMgr.push("Glow color", glowEditBefore); glowEditBefore = null;
					}
				});
				UiLayout.propertyRow(Localization.text("Ready glow"), function() {
					var modes = ["None", "Pulse", "Bright", "Aura glow"];
					var current = style.readyAttention.get();
					if (ImGui.beginCombo("##gb_ready_attention", modes[current >= 0 && current < modes.length ? current : 0])) {
						for (i in 0...modes.length) if (ImGui.selectable(modes[i], current == i)) { snapshot("Ready glow"); style.readyAttention.set(i); SettingsStore.markDirty(); }
						ImGui.endCombo();
					}
				}, "Cooldown completion flashes for 15 seconds.");
				// Shared appearance settings for cooldown-completion flashes.
				UiLayout.propertyRow(Localization.text("Glow style"), function() {
					if (ImGui.beginCombo("##gb_glow_style", style.glowStyle)) {
						for (name in ["proc", "soft", "pulse"]) if (ImGui.selectable(name + "##gb_gs_" + name, style.glowStyle == name)) {
							snapshot("Glow style"); style.glowStyle = name; SettingsStore.markDirty();
						}
						ImGui.endCombo();
					}
				});
				UiLayout.propertyRow(Localization.text("Strength"), function() drawGlowNumber("##gb_glow_strength", style.glowStrength, false));
				UiLayout.propertyRow(Localization.text("Outside spread"), function() drawGlowNumber("##gb_glow_outer", style.glowOuter, true));
				UiLayout.propertyRow(Localization.text("Inside spread"), function() drawGlowNumber("##gb_glow_inner", style.glowInner, true));
				UiLayout.propertyRow(Localization.text("Cooldown glow"), function() {
					var modes = ["None", "Dim", "Outline"];
					var current = style.cooldownAttention.get();
					if (ImGui.beginCombo("##gb_cd_attention", modes[current >= 0 && current < 3 ? current : 0])) {
						for (i in 0...3) if (ImGui.selectable(modes[i], current == i)) { snapshot("Cooldown glow"); style.cooldownAttention.set(i); SettingsStore.markDirty(); }
						ImGui.endCombo();
					}
				});
			}, 0, ImGui.getContentRegionAvail().x * 0.4, 24);
		}
		if (showDiag) {
			UiChrome.sectionHeader(Localization.text("Diagnostics"));
			if (diagRevision != layoutRevision) {
				diagRevision = layoutRevision;
				var json = try Json.stringify(cfg.dumpLayout(), null, "  ") catch (e:Dynamic) 'Error: $e';
				ByteUtil.clearBytes(diagBuf, DIAG_CAP);
				ByteUtil.fillBuf(diagBuf, DIAG_CAP, json);
			}
			ImGui.inputTextMultiline("##gb_diag_json", diagBuf, DIAG_CAP, ImGui.vec2(-1, 120));
			if (ImGui.button(Localization.label("Copy Diagnostics##gb_diag_copy")))
				UiActionQueue.copyText(ByteUtil.readBytes(diagBuf, DIAG_CAP), "Diagnostics JSON copied");
		}
	}

	function applyPreset(label:String, rows:Int, cols:Int):Void {
		snapshot('Preset $label');
		cfg.rows.set(rows);
		cfg.cols.set(cols);
		cfg.sizeDirty = true;
		cfg.ensureSlots();
		GeauxCache.markSlotsDirty();
		bumpRevision();
		SettingsStore.markDirty();
		ToastManager.info('Applied layout $label');
	}

	function drawCenterPreview():Void {
		UiChrome.sectionHeader(Localization.text("Interactive Grid"));
		ImGui.textWrapped("Click to select; drag to swap; drop catalog skills; right-click to assign.");
		if (ImGui.smallButton(Localization.label("Fit##gb_fit"))) previewFit = true;
		ImGui.sameLine();
		if (ImGui.smallButton("100%##gb_actual")) { previewFit = false; previewZoom.set(1); }
		if (ImGui.smallButton("Test Ready Flash##gb_test_flash")) preview.previewFlashUntil = haxe.Timer.stamp() + 15;
		UiLayout.propertyGrid("##gb_preview_scale", function() {
			UiLayout.propertyRow(Localization.text("Zoom"), function() {
				if (ImGui.sliderFloat("##gb_zoom", previewZoom, 0.25, 4, "%.2fx")) previewFit = false;
			});
		}, 0, 60, 24);
		solarflare.ui.UiScope.child("##gb_grid_viewport", ImGui.vec2(0, 0), function() {
		preview.drawPreview(cfg, function(clickedIdx:Int) {
			if (swapMode && selected >= 0 && selected != clickedIdx) {
				snapshot("Swap Cells");
				cfg.swapCells(selected, clickedIdx);
				swapMode = false;
				selected = clickedIdx;
				bumpRevision();
				preview.flashCell(clickedIdx);
				ToastManager.success("Cells swapped!");
			} else {
				selected = clickedIdx;
				swapMode = false;
			}
		}, selected, true, function(idx:Int, skillId:String) {
			snapshot("DnD Assign Skill");
			cfg.assignCell(idx, skillId);
			selected = idx;
			bumpRevision();
			preview.flashCell(idx);
			ToastManager.success('Assigned $skillId to slot #${idx + 1}');
		}, function(fromIdx:Int, toIdx:Int) {
			snapshot("DnD Swap Cells");
			cfg.swapCells(fromIdx, toIdx);
			selected = toIdx;
			bumpRevision();
			preview.flashCell(fromIdx);
			preview.flashCell(toIdx);
			ToastManager.success("Cells swapped!");
		}, function(idx:Int) {
			selected = idx;
			assignPopupCell = idx;
			ImGui.openPopup("##gb_assign_cell");
		}, previewFit, previewZoom.get());
		drawAssignPopup();
		}, 0, imgui.Enums.ImGuiWindowFlags.HorizontalScrollbar);
	}

	function drawAssignPopup():Void {
		ImGui.setNextWindowSize(ImGui.vec2(320, 400), imgui.Enums.ImGuiCond.Appearing);
		if (!ImGui.beginPopup("##gb_assign_cell"))
			return;

		var cell = assignPopupCell;
		UiChrome.subHeader(cell >= 0 ? 'Assign to slot #${cell + 1}' : "Assign skill");
		var q = assignSearch.draw("##gb_assign_search");
		ImGui.separator();

		if (cell >= 0 && cell < cfg.visibleCount()) {
			if (UiChrome.ghostButton("Clear Slot##gb_pop_clear", ImGui.vec2(ImGui.getContentRegionAvail().x, 28))) {
				snapshot("Clear Slot");
				cfg.clearCell(cell);
				bumpRevision();
				ImGui.closeCurrentPopup();
			}
			ImGui.separator();
		}

		ImGui.beginChild("##gb_assign_list", ImGui.vec2(0, 0), 0);
		var skills = getFilteredSkills();
		if (q.length > 0) {
			var ql = q.toLowerCase();
			skills = skills.filter(s ->
				s.id.toLowerCase().indexOf(ql) >= 0
				|| (s.label != null && s.label.toLowerCase().indexOf(ql) >= 0));
		}
		for (skill in skills) {
			ImGui.pushID_Str("ap_" + skill.id);
			var label = skill.label != null && skill.label.length > 0 ? skill.label : skill.id;
			if (ImGui.selectable(label + "##asg")) {
				if (cell >= 0 && cell < cfg.visibleCount()) {
					snapshot('Assign $label');
					cfg.assignCell(cell, skill.id);
					selected = cell;
					bumpRevision();
					preview.flashCell(cell);
					ToastManager.success('Assigned $label to slot #${cell + 1}');
				}
				ImGui.closeCurrentPopup();
			}
			ImGui.popID();
		}
		ImGui.endChild();
		ImGui.endPopup();
	}

	function drawRightCatalog():Void {
		UiChrome.sectionHeader(Localization.text("Skill Catalog"));
		search = searchBar.draw("##gb_cat_search");

		var categories = ["All", "Weapons", "Prayers", "Signatures"];
		ImGui.setNextItemWidth(ImGui.getContentRegionAvail().x);
		var category = UiLayout.stringCombo("gb_cat", categoryFilter, categories, Localization.text);
		if (category != null) categoryFilter = category;

		var skills = getFilteredSkills();
		var total = countCatalogSkills();
		ImGui.textDisabled('Showing ${skills.length} of $total skills');
		ImGui.separator();

		if (skills.length == 0) {
			ImGui.textDisabled("No matching skills.");
			return;
		}

		ImGui.beginChild("##gb_cat_scroll", ImGui.vec2(0, 0), 0);
		for (i in 0...skills.length) {
			var skill = skills[i];
			var isAssigned = cfg.slotIds.indexOf(skill.id) >= 0;
			ImGui.pushID_Str(skill.id);

			var label = skill.label != null && skill.label.length > 0 ? skill.label : skill.id;
			var rowH:Single = Math.max(36, ImGui.getTextLineHeight() * 2 + 6);
			var rowPos = ImGui.getCursorScreenPos();
			var rowW = ImGui.getContentRegionAvail().x;
			var assignW = Math.max(62, ImGui.calcTextSize(Localization.text("Assign")).x + 18);
			var showButton = rowW >= assignW + 108;
			var hitW = Math.max(1, rowW - (showButton ? assignW + 8 : 0));
			var visible = UiChrome.fitText(label, hitW - 46);
			var selectedHere = selected >= 0 && selected < cfg.slotIds.length && cfg.slotIds[selected] == skill.id;

			if (ImGui.selectable("##gb_sk_row", selectedHere, 0, ImGui.vec2(hitW, rowH))) {
				if (selected >= 0)
					assignSkill(skill.id);
				else
					assignSkillEmpty(skill.id);
			}
			if (visible != label && ImGui.isItemHovered()) ImGui.setTooltip(label);
			if (DragDropHelper.beginSkillDrag(skill.id, label))
				DragDropHelper.endSkillDrag();

			ContextMenuSystem.openForItem("##gb_sk_ctx");
			if (ContextMenuSystem.begin("##gb_sk_ctx")) {
				if (ContextMenuSystem.menuItem("Assign to selected slot"))
					assignSkill(skill.id);
				if (ContextMenuSystem.menuItem("Assign to first empty slot"))
					assignSkillEmpty(skill.id);
				if (ContextMenuSystem.menuItem("Copy ID"))
					UiActionQueue.copyText(skill.id, "Skill ID copied");
				ContextMenuSystem.end();
			}

			var dl = ImGui.getWindowDrawList();
			var iconSize:Single = 28;
			GameIcons.draw(dl, GameIcons.get(skill.id), rowPos.x + 4, rowPos.y + (rowH - iconSize) * 0.5, iconSize);
			var textCol = ImGui.colorConvertFloat4ToU32(ImGui.vec4(0.92, 0.90, 0.84, 1.0));
			var textY = rowPos.y + (rowH - ImGui.getTextLineHeight() * (isAssigned ? 2 : 1)) * 0.5;
			ImGui.ImDrawList_AddText_Vec2(dl, ImGui.vec2(rowPos.x + 40, textY), textCol, visible);
			if (isAssigned)
				ImGui.ImDrawList_AddText_Vec2(dl, ImGui.vec2(rowPos.x + 40, textY + ImGui.getTextLineHeight()),
					ImGui.colorConvertFloat4ToU32(ImGui.vec4(0.4, 0.85, 0.4, 1.0)), Localization.text("In Bar"));

			if (showButton) {
				ImGui.sameLine(0, 8);
				if (UiChrome.ghostButton(Localization.label("Assign##asn"), ImGui.vec2(assignW, rowH)))
					assignSkill(skill.id);
			}

			ImGui.popID();
		}
		ImGui.endChild();
	}

	function assignSkill(skillId:String):Void {
		if (selected >= 0 && selected < cfg.visibleCount()) {
			snapshot('Assign to #${selected + 1}');
			cfg.assignCell(selected, skillId);
			bumpRevision();
			preview.flashCell(selected);
			ToastManager.success('Assigned $skillId to slot #${selected + 1}');
		} else {
			assignSkillEmpty(skillId);
		}
	}

	function assignSkillEmpty(skillId:String):Void {
		var emptyIdx = cfg.slotIds.indexOf("");
		if (emptyIdx >= 0 && emptyIdx < cfg.visibleCount()) {
			snapshot('Auto-Assign $skillId');
			cfg.assignCell(emptyIdx, skillId);
			selected = emptyIdx;
			bumpRevision();
			preview.flashCell(emptyIdx);
			ToastManager.success('Assigned $skillId to slot #${emptyIdx + 1}');
		} else {
			ToastManager.warn("Select a slot first, or free an empty cell.");
		}
	}

	function countCatalogSkills():Int {
		var n = 0;
		var seen = new Map<String, Bool>();
		for (s in GeauxCache.weapons) {
			if (s != null && s.id != null && s.id.length > 0 && !seen.exists(s.id)) {
				seen.set(s.id, true);
				n++;
			}
		}
		for (bid in GeauxCache.bookIds) {
			if (bid != null && bid.length > 0 && !seen.exists(bid)) {
				seen.set(bid, true);
				n++;
			}
		}
		return n;
	}

	function getFilteredSkills():Array<{id:String, label:String, group:String}> {
		var list:Array<{id:String, label:String, group:String}> = [];
		var seen = new Map<String, Bool>();

		for (s in GeauxCache.weapons) {
			if (s != null && s.id != null && s.id.length > 0 && !seen.exists(s.id)) {
				seen.set(s.id, true);
				list.push({
					id: s.id,
					label: s.label != null && s.label.length > 0 ? s.label : s.id,
					group: s.group != null ? s.group : "WEAPON"
				});
			}
		}
		for (i in 0...GeauxCache.bookIds.length) {
			var bid = GeauxCache.bookIds[i];
			if (bid != null && bid.length > 0 && !seen.exists(bid)) {
				seen.set(bid, true);
				list.push({
					id: bid,
					label: i < GeauxCache.bookLabels.length ? GeauxCache.bookLabels[i] : bid,
					group: i < GeauxCache.bookGroups.length ? GeauxCache.bookGroups[i] : "SKILL"
				});
			}
		}
		if (categoryFilter != "All") {
			list = list.filter(item -> {
				if (categoryFilter == "Weapons") return item.group == "WEAPON" || item.group == "BAR";
				if (categoryFilter == "Prayers") return item.group == "PRAYER" || item.group == "PR";
				if (categoryFilter == "Signatures") return item.group == "SIG" || item.group == "SIGNATURE";
				return true;
			});
		}
		if (search.length > 0) {
			var q = search.toLowerCase();
			list = list.filter(item ->
				item.id.toLowerCase().indexOf(q) >= 0
				|| (item.label != null && item.label.toLowerCase().indexOf(q) >= 0));
		}
		return list;
	}
}
