"""Bake the CDB summon -> minion map used by combat-log attribution.

Inputs are produced with the CDB Agent CLI (never a full data.cdb dump):

    python cdb_agent.py --cdb data.cdb export --sheet skill \
        --field id --field steps --output tmp/cdb_skills.json
    python cdb_agent.py --cdb data.cdb export --sheet unit \
        --field id --field texts.name --field skills --output tmp/cdb_units.json

Output: assets/cdb/summon-units.json

    {
      "source": "<data.cdb sha256>",
      "units":  { "<minion unit id>": "<display name>" },
      "skills": { "<skill id>": "<minion unit id>" }
    }

`skills` covers both the *summon* skill (e.g. Staff_SummonDemon_Skill2) and the
minion's own skills (e.g. Summon_Imp_Auto), so a collapsed DamageResult whose
actor resolved to the summoner can still be credited to the summoned demon.
"""
from pathlib import Path
import json
import sys

ROOT = Path(__file__).resolve().parents[1]
SKILLS_IN = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "tmp/cdb_skills.json"
UNITS_IN = Path(sys.argv[2]) if len(sys.argv) > 2 else ROOT / "tmp/cdb_units.json"
OUT = Path(sys.argv[3]) if len(sys.argv) > 3 else ROOT / "assets/cdb/summon-units.json"


def rows(document, sheet):
    value = (document.get("categories") or {}).get(sheet)
    if isinstance(value, list):
        return value
    if isinstance(value, dict):
        return list(value.values())
    return []


def steps_of(row):
    steps = row.get("steps")
    if steps is None:
        return []
    if isinstance(steps, dict):
        return [steps]
    if isinstance(steps, list):
        return [s for s in steps if isinstance(s, dict)]
    return []


def as_list(value):
    if value is None:
        return []
    if isinstance(value, list):
        return value
    return [value]


def display_name(row):
    name = row.get("texts.name")
    if isinstance(name, str) and name.strip():
        return name.strip()
    texts = row.get("texts")
    if isinstance(texts, dict):
        name = texts.get("name")
        if isinstance(name, str) and name.strip():
            return name.strip()
    return ""


def main():
    skills_doc = json.loads(SKILLS_IN.read_text(encoding="utf-8"))
    units_doc = json.loads(UNITS_IN.read_text(encoding="utf-8"))

    summoned = set()
    summon_skill_to_unit = {}
    for row in rows(skills_doc, "skill"):
        sid = row.get("id")
        for step in steps_of(row):
            summon = (step.get("props") or {}).get("summon")
            if not isinstance(summon, dict):
                continue
            unit = summon.get("unit")
            if not isinstance(unit, str) or not unit:
                continue
            summoned.add(unit)
            if sid:
                summon_skill_to_unit[sid] = unit

    units = {}
    skills = dict(summon_skill_to_unit)
    for row in rows(units_doc, "unit"):
        uid = row.get("id")
        if not isinstance(uid, str) or not uid:
            continue
        name = display_name(row)
        if uid in summoned:
            units[uid] = name if name else uid
            for entry in as_list(row.get("skills")):
                sk = entry.get("skill") if isinstance(entry, dict) else None
                if isinstance(sk, str) and sk:
                    skills.setdefault(sk, uid)

    payload = {
        "source": (skills_doc.get("source") or {}).get("sha256", ""),
        "units": dict(sorted(units.items())),
        "skills": dict(sorted(skills.items())),
    }
    OUT.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Baked {len(units)} summon units / {len(skills)} skills -> {OUT}")
    for uid, name in payload["units"].items():
        print(f"  unit {uid} = {name}")


if __name__ == "__main__":
    main()
