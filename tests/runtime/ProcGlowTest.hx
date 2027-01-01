import imgui.ImGui;
import solarflare.ui.VectorGlow;
import solarflare.aura.AuraGlowStyle;

class ProcGlowTest {
 static function main() {
  // The first input is #10CDD5FF from Geaux's custom color picker, in ABGR.
  for(picker in [0xFFD5CD10,0xFF0000FF,0xFFFF0000,0xFF40BFFF,0xFF030201,0xFFFFFFFF]) {
   ImGui.borders.resize(0); ImGui.sparks.resize(0);
   VectorGlow.procTinted({},0,0,48,48,0,AuraGlowStyle.fromImGuiColor(picker));
   if(ImGui.borders.length!=4 || ImGui.sparks.length!=10) throw "Missing proc layers";
   for(color in ImGui.borders) {
    if((color&0xFFFFFF)!=(picker&0xFFFFFF)) throw "Expected ABGR "+StringTools.hex(picker,8)+" got "+StringTools.hex(color,8);
   }
   if(ImGui.borders[0]>>>24!=59 || ImGui.borders[3]>>>24!=208) throw "Pulse opacity changed";
   if(picker==0xFFD5CD10 && (ImGui.sparks[0]&255)>=(ImGui.sparks[0]>>>16&255)) throw "Spark tint lost";
  }
  trace("Proc colors passed");
 }
}
