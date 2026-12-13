"""Unified combat harvest: timings, granted-status span, Geaux CD columns, gfx.

Reads a CastleDB (`sheets` / skill lines) or a skills_only.json (`database.skill`).

Writes:
  assets/cdb/status-durations.json  — CdbAuraTable resource (extended rows)
  assets/cdb/combat-catalog.json    — compact projection
  assets/cdb/skill-cooldowns.json   — GeauxCdTable; keeps existing extra columns

Usage:
  python tools/build_combat_catalog.py [source]
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path
from cdb_source import DEFAULT_SOURCE

ROOT = Path(__file__).resolve().parents[1]
OUT_DUR = ROOT / "assets/cdb/status-durations.json"
OUT_CAT = ROOT / "assets/cdb/combat-catalog.json"
OUT_CD = ROOT / "assets/cdb/skill-cooldowns.json"

TYPE_ITEM_USE = 15
TYPE_ACTION = 16
NATURE_STATUS = 4
MIN_DURATION = 0.5

ADD_STATUS = re.compile(
    r"addStatus\s*\(\s*[^,]+,\s*(?:Skill\.)?([A-Za-z_][A-Za-z0-9_]*)"
)
VAR_SKILL = re.compile(r"var\s+([A-Za-z_][A-Za-z0-9_]*)\s*=\s*Skill\.([A-Za-z_][A-Za-z0-9_]*)")
REF_NAME = re.compile(r"\[([^\[\]]+)\]")
RESET_CD = re.compile(r"resetCooldown\s*\(")

# Script order is not semantic. Inner Demon creates its rank-3 shield before
# its onRegUpdate ready marker appears in source, so the generic first-status
# heuristic otherwise selects the wrong relationship.
GRANTED_OVERRIDES = {
    "Staff_SummonDemon_Passive": "Staff_SummonDemon_Passive_Buff",
}


def as_number(value):
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return 0.0
    return float(value)


def skill_rows(document):
    sheets = document.get("sheets")
    if isinstance(sheets, list):
        for sheet in sheets:
            if isinstance(sheet, dict) and sheet.get("name") == "skill":
                return sheet.get("lines") or []
        raise SystemExit('no "skill" sheet in CastleDB source')
    database = document.get("database")
    if isinstance(database, dict):
        return database.get("skill") or []
    raise SystemExit("unrecognised source shape")


def raw_name(row):
    texts = row.get("texts")
    if not isinstance(texts, dict):
        return ""
    name = texts.get("name")
    if isinstance(name, dict):
        name = name.get("v")
    if isinstance(name, str):
        return name.strip()
    return ""


def gfx_obj(row):
    gfx = row.get("gfx")
    if not isinstance(gfx, dict):
        return None
    file = gfx.get("file")
    if not isinstance(file, str) or not file:
        return None
    return {
        "file": file,
        "size": gfx.get("size"),
        "x": gfx.get("x"),
        "y": gfx.get("y"),
        "width": gfx.get("width"),
        "height": gfx.get("height"),
    }


def status_types(row):
    st = row.get("statusTypes") or row.get("statusType")
    if not st:
        st = (row.get("props") or {}).get("status", {}).get("types", [])
    if isinstance(st, list):
        return [str(x.get("type")) if isinstance(x, dict) else str(x) for x in st if x]
    if isinstance(st, str) and st:
        return [st]
    return []


def granted_from_row(row, by_id):
    sid = row.get("id")
    if sid in GRANTED_OVERRIDES and (by_id.get(GRANTED_OVERRIDES[sid]) or {}).get("nature") == NATURE_STATUS:
        return GRANTED_OVERRIDES[sid]
    found = []
    texts = row.get("texts")
    if isinstance(texts, dict):
        refs = texts.get("refs")
        if isinstance(refs, dict):
            ref = refs.get("ref")
            if isinstance(ref, str) and ref in by_id:
                found.append(ref)
        if isinstance(refs, list):
            for r in refs:
                if isinstance(r, dict):
                    ref = r.get("ref")
                    if isinstance(ref, str) and ref in by_id:
                        found.append(ref)
    script = row.get("script")
    aliases = {}
    if isinstance(script, str):
        for m in VAR_SKILL.finditer(script):
            aliases[m.group(1)] = m.group(2)
        for m in ADD_STATUS.finditer(script):
            token = m.group(1)
            resolved = aliases.get(token, token)
            if resolved in by_id:
                found.append(resolved)
    for suffix in ("_Proc", "_Status"):
        other = str(sid) + suffix
        if other in by_id:
            found.append(other)
    procs = [gid for gid in found if str(gid).endswith("_Proc") and (by_id.get(gid) or {}).get("nature") == NATURE_STATUS]
    if procs:
        return procs[0]
    statuses = [gid for gid in found if (by_id.get(gid) or {}).get("nature") == NATURE_STATUS]
    if statuses:
        return statuses[0]
    return ""


def span_mod(row):
    flags = []
    script = row.get("script")
    if isinstance(script, str) and RESET_CD.search(script):
        flags.append("reset")
    props = row.get("props")
    if isinstance(props, dict):
        ranks = props.get("rankOverride")
        if isinstance(ranks, list):
            for r in ranks:
                if isinstance(r, dict):
                    inner = r.get("props") if isinstance(r.get("props"), dict) else r
                    if as_number(inner.get("cooldown")) > 0:
                        flags.append("rank")
                        break
        if as_number(props.get("varsCooldown")) > 0 or "vars.cooldown" in str(script or ""):
            flags.append("vars")
    vars_block = row.get("vars")
    if isinstance(vars_block, dict) and as_number(vars_block.get("cooldown")) > 0:
        if "vars" not in flags:
            flags.append("vars")
    return ",".join(flags)


def rank_cooldown(row):
    props = row.get("props")
    if not isinstance(props, dict):
        return []
    ranks = props.get("rankOverride")
    if not isinstance(ranks, list):
        return []
    out = []
    for r in ranks:
        if not isinstance(r, dict):
            continue
        inner = r.get("props") if isinstance(r.get("props"), dict) else r
        cd = as_number(inner.get("cooldown"))
        if cd <= 0:
            continue
        min_rank = r.get("minRank")
        try:
            min_rank = int(min_rank) if min_rank is not None else 2
        except (TypeError, ValueError):
            min_rank = 2
        out.append({"cooldown": cd, "minRank": min_rank})
    return out


def costs(row):
    props = row.get("props")
    if not isinstance(props, dict):
        return []
    raw = props.get("costs") or row.get("costs")
    if not isinstance(raw, list):
        return []
    out = []
    for c in raw:
        if not isinstance(c, dict):
            continue
        atb = str(c.get("atb") or c.get("res") or "")
        amt = as_number(c.get("amount") or c.get("v") or 0)
        if atb:
            out.append({"atb": atb, "amount": amt})
    return out


def resolve_names(by_id):
    names = {sid: raw_name(row) or sid for sid, row in by_id.items()}

    def resolve(key, visiting=frozenset()):
        if key in visiting or key not in names:
            return key
        return REF_NAME.sub(lambda m: resolve(m.group(1), visiting | {key}), names[key])

    return {key: resolve(key) for key in names}


def project(document, source):
    """Pure projections shared by generation, legacy timings, and drift checks."""
    rows = skill_rows(document)
    by_id = {}
    for row in rows:
        key = row.get("id")
        if isinstance(key, str) and key:
            by_id[key] = row
    names = resolve_names(by_id)

    duration_rows = []
    catalog = []
    geaux = []
    for sid, row in sorted(by_id.items()):
        typ = row.get("type")
        duration = as_number(row.get("duration"))
        cooldown = as_number(row.get("cooldown"))
        nature = row.get("nature")
        granted = granted_from_row(row, by_id)
        gfx = gfx_obj(row)
        entry = {"id": sid}
        if duration >= MIN_DURATION:
            entry["duration"] = duration
        if cooldown > 0:
            entry["cooldown"] = cooldown
        if nature == NATURE_STATUS:
            entry["isStatus"] = True
            max_stacks = as_number((row.get("props") or {}).get("status", {}).get("maxStacks"))
            if max_stacks != 0:
                entry["maxStacks"] = int(max_stacks)
        elif granted and granted != sid:
            entry["grantedStatus"] = granted
        mod = span_mod(row)
        if mod:
            entry["spanMod"] = mod
        if gfx:
            entry["gfx"] = gfx
        if duration >= MIN_DURATION or cooldown > 0 or nature == NATURE_STATUS or entry.get("grantedStatus"):
            duration_rows.append(entry)

        # Item-use/action rows may still supply status identity metadata above.
        if typ in (TYPE_ITEM_USE, TYPE_ACTION):
            continue

        cat = {
            "id": sid,
            "name": names.get(sid, sid),
            "nature": nature,
            "type": typ,
        }
        if duration > 0:
            cat["duration"] = duration
        if cooldown > 0:
            cat["cooldown"] = cooldown
        vars_cd = as_number((row.get("vars") or {}).get("cooldown") if isinstance(row.get("vars"), dict) else 0)
        if vars_cd > 0:
            cat["varsCooldown"] = vars_cd
        charges = 0
        props = row.get("props")
        if isinstance(props, dict):
            try:
                charges = int(props.get("charges") or 0)
            except (TypeError, ValueError):
                charges = 0
            if props.get("chargedCd") or (isinstance(row.get("flags"), int) and row["flags"] & (1 << 18)):
                cat["chargedCd"] = True
        if charges:
            cat["charges"] = charges
        if gfx:
            cat["gfx"] = gfx
        st = status_types(row)
        if st:
            cat["statusTypes"] = st
        if entry.get("maxStacks"):
            cat["maxStacks"] = entry["maxStacks"]
        if granted and granted != sid and nature != NATURE_STATUS:
            cat["grantedStatus"] = granted
        if mod:
            cat["spanMod"] = mod
        catalog.append(cat)

        if cooldown > 0 or vars_cd > 0 or rank_cooldown(row) or charges:
            g = {"id": sid, "name": names.get(sid, sid), "cooldown": cooldown}
            if typ is not None:
                g["type"] = typ
            if vars_cd > 0:
                g["varsCooldown"] = vars_cd
            if cat.get("chargedCd"):
                g["chargedCd"] = True
            if charges:
                g["charges"] = charges
            ranks = rank_cooldown(row)
            if ranks:
                g["rankCooldown"] = ranks
            cst = costs(row)
            if cst:
                g["costs"] = cst
            if mod:
                g["spanMod"] = mod
            geaux.append(g)

    return {
        "status-durations.json": {"skills": duration_rows},
        "combat-catalog.json": {"skills": catalog},
        "skill-cooldowns.json": {
                "source": str(source),
                "notes": [
                    "Generated by tools/build_combat_catalog.py",
                    "Player + combat skills; type 15/16 excluded.",
                ],
                "skills": geaux,
        },
    }


def build(source=DEFAULT_SOURCE, output_dir=None):
    output_dir = Path(output_dir) if output_dir is not None else OUT_DUR.parent
    document = json.loads(Path(source).read_text(encoding="utf-8-sig"))
    payloads = project(document, source)
    output_dir.mkdir(parents=True, exist_ok=True)
    for name, payload in payloads.items():
        options = {"separators": (",", ":")} if name == "combat-catalog.json" else {"indent": 2}
        (output_dir / name).write_text(json.dumps(payload, ensure_ascii=False, **options) + "\n", encoding="utf-8")
    print(
        f"Baked {len(payloads['status-durations.json']['skills'])} timing/identity rows, "
        f"{len(payloads['combat-catalog.json']['skills'])} combat rows, "
        f"{len(payloads['skill-cooldowns.json']['skills'])} cooldown rows from {source}"
    )


if __name__ == "__main__":
    build(sys.argv[1] if len(sys.argv) > 1 else DEFAULT_SOURCE)
