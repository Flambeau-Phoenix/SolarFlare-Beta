import solarflare.HealthCache;
import solarflare.preview.PreviewState;

class RageCapTest {
    static function main() {
        HealthCache.setRage(19);
        HealthCache.setRage(20);
        if (HealthCache.rageMax != 30 || Math.abs(HealthCache.rageRatio()-2/3)>0.0001 || HealthCache.rageAlertActive()) throw "Premature Rage cap";
        HealthCache.setRage(30);
        if (HealthCache.rageRatio()!=1 || !HealthCache.rageAlertActive()) throw "Full Rage alert";
        HealthCache.setRage(15,0);
        if (HealthCache.rageRatio()!=0.5) throw "Missing cap fallback";
        HealthCache.setRage(10,20);
        if (HealthCache.rageRatio()!=0.5) throw "Explicit cap";
        var sample = new PreviewState();
        if (sample.rageMax != 30) throw "Preview cap";
        Sys.println("Rage cap, alert, override and preview passed");
    }
}
