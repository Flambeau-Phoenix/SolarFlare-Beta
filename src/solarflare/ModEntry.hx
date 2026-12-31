package solarflare;

import imgui.ImGui;
import solarflare.runtime.RuntimeMetrics;
import solarflare.runtime.PerformanceReport;

/**
 * hl-imgui README: construct the panel once, then ImGui.register.
 * imgui.ImGuiFrame (pulled in by -lib hl-imgui) hooks DX12Driver.present and
 * drives init / newFrame / render. This class never calls those.
 */
@:build(hlx.runtime.Mod.build())
class ModEntry {
	/** Disk and session work requested while drawing is deferred to the service phase. */
	public static var inDraw(default, null):Bool = false;
	public static function main():Void {
		keepRoots();
		var panel:SolarFlarePanel = null;
		ImGui.register(HlxRuntime.moduleName(), () -> {
			try {
				if (panel == null)
					panel = new SolarFlarePanel();
				var started = haxe.Timer.stamp();
				try
					panel.observeAssets()
				catch (_:Dynamic) {}
				var app:GameApp = null;
				try
					app = GameApp.get()
				catch (_:Dynamic) {}
				if (app != null) {
					try
						panel.observe(app)
					catch (_:Dynamic) {}
				} else {
					if (HealthCache.localHero != null) HealthCache.clearLocalHero();
					solarflare.aura.AuraEngine.resetWeaponEquipment();
					panel.resetExtraBarsSession();
					panel.flushPendingSettings();
				}
				var beforeDraw = haxe.Timer.stamp();
				RuntimeMetrics.observeTime.note(beforeDraw - started);
				inDraw = true;
				try
					panel.draw()
				catch (_:Dynamic) {}
				inDraw = false;
				RuntimeMetrics.drawTime.note(haxe.Timer.stamp() - beforeDraw);
				#if !solarflare_no_perf_log
				var playing = app != null && HealthCache.identityConfirmed && solarflare.ui.FeatureProfiles.ready;
				if (PerformanceReport.ready(started, playing)) {
					var path = "";
					var recent:Dynamic = null;
					try path = solarflare.ui.SettingsStore.logFile(PerformanceReport.FILE) catch (_:Dynamic) {}
					try recent = solarflare.ui.PerformanceMonitor.frameStats() catch (_:Dynamic) {}
					PerformanceReport.write(path, started, playing, recent);
				}
				#end
			} catch (_:Dynamic) { inDraw = false; }
		});
	}

	/** Single DCE anchor for hook/table modules — do not duplicate in panel constructors. */
	static function keepRoots():Void {
		solarflare.cdb.CdbNames.keep();
		solarflare.cdb.CdbUnitNames.keep();
		solarflare.cdb.CdbSummonUnits.keep();
		solarflare.cdb.AuraCatalog.keep();
		solarflare.cdb.StatusTypeCatalog.keep();
		solarflare.cdb.ConsumableCatalog.keep();
		solarflare.cdb.WeaponCatalog.keep();
		solarflare.cdb.LootCatalog.keep();
		solarflare.cdb.AuraQuickStartCatalog.keep();
		solarflare.cdb.CdbAuraTable.keep();
		solarflare.castbar.LearnedCastTimes.keep();
		solarflare.geaux.GeauxCdTable.keep();
		solarflare.geaux.GeauxTalentTable.keep();
		solarflare.HealthHooks.keep();
		solarflare.hooks.IdentityVitalsHooks.keep();
		solarflare.attackcombo.AttackComboCache.keep();
		solarflare.ui.NativeHideHooks.keep();
		solarflare.combatlog.CombatLogHooks.keep();
		solarflare.combatlog.UniqueHeroName.keep();
		solarflare.lightsaber.Lightsaber.LightsaberHooks.keep();
		solarflare.lightsaber.Lightsaber.SaberJsonlArchive.keep();
		solarflare.EngineSkillId.keep();
		#if solarflare_telemetry
		solarflare.debug.PayloadProbe.keep();
		solarflare.debug.ResolutionLedger.keep();
		solarflare.debug.FieldWalkLog.keep();
		#end
		solarflare.ui.CursorCaptureFix.keep();
	}
}
