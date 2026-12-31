import solarflare.combatlog.CombatLogLine;

class DamagePacketJsonTest {
    static function check(value:Bool, message:String):Void {
        if (!value) throw message;
    }
    static function main():Void {
        var line = new CombatLogLine();
        line.kind = 1;
        line.networkDamageInfo = true;
        line.amount = 470;
        line.crit = true;
        line.skillId = "TestSkill";
        line.skillLabel = "Test skill";
        line.sourceUid = "9007199254740993";
        line.sourcePlayerUid = "real-player-account";
        line.targetUid = "4123";
        line.targetName = "Target";
        line.targetPlayer = "Target player";
        line.targetRole = 3;
        line.targetHp = 300;
        line.targetMaxHp = 800;
        line.blockerId = "DamageDodge";
        var row:Dynamic = haxe.Json.parse(line.toJson());
        check(row.amount == 470 && row.crit == true, "Known damage facts were lost");
        check(row.sourceUid == "9007199254740993", "UID must remain an exact string");
        check(row.sourcePlayerUid == "real-player-account", "Keep the resolved user identity separate from the unit UID");
        check(row.targetUid == "4123" && row.target == "Target" && row.targetRole == 3, "Preserve the damage recipient");
        check(row.blocker == "DamageDodge", "Preserve blocker identity without guessing a block amount");
        for (field in ["block", "blocked", "kill", "hitCount", "shield", "physical", "magic"])
            check(Reflect.hasField(row, field) && Reflect.field(row, field) == null, field + " must remain unknown");
        check(row.skill == "" && row.skillName == "", "Damage rows do not report a skill");
        line.amount = 0;
        row = haxe.Json.parse(line.toJson());
        check(row.amount == 0 && row.block == null, "Known zero differs from missing data");
        line.networkDamageInfo = false;
        line.kind = 0;
        row = haxe.Json.parse(line.toJson());
        check(row.kind == "cast" && row.block == 0 && row.kill == false, "Existing cast export changed");
        check(row.skill == "TestSkill" && row.skillName == "Test skill", "Preserve the cast skill");
        check(row.target == "" && row.targetPlayer == "" && row.targetRole == 0, "Cast rows do not report a damage recipient");
        check(row.targetHp == 0 && row.targetMaxHp == 0 && row.targetHpPct == 0, "Cast rows do not report recipient health");
        Sys.println("Damage packet JSON checks passed");
    }
}
