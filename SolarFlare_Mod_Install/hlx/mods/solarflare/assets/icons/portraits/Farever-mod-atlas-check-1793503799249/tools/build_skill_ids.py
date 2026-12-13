#!/usr/bin/env python
"""Write the skill resources the mod resolves identity from, both derived from the CastleDB `skill` sheet:

  assets/cdb/skill-ids.json    every skill id (confirms single-word ids like Mount / PhysicalBlock)
  assets/cdb/skill-links.json  per skill: its `_Proc` partner and the status rows it relates to, found two ways:
                               exact `<id><suffix>` rows that exist, and `Skill.<Id>` references in its script/steps/props.

The mod used to guess `id + "_Proc"` / `id + "_Status"` for every skill; 98% / 87% of those guesses do not exist. With
this table a known skill probes only what the data says exists; ids the table does not know (new content after a
patch) still fall back to the old guess. Regenerate after each game patch:
    python tools/build_skill_ids.py [--cdb path/to/data.cdb]
Default CDB: newest engine-atlas bundle input, then tools/data.cdb. `atlas report` flags stale resources.
"""
from __future__ import annotations

import argparse
import glob
import hashlib
import json
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(Path(__file__).resolve().parent))
import skill_script_deps  # noqa: E402


def find_cdb(explicit: str | None) -> Path:
    cands = [Path(explicit)] if explicit else []
    cands += sorted((Path(p) for p in glob.glob(str(ROOT / "engine-atlas/builds/*/inputs/data.cdb"))),
                    key=lambda p: p.stat().st_mtime, reverse=True)
    cands.append(ROOT / "tools" / "data.cdb")
    for c in cands:
        if c.is_file():
            return c
    sys.exit("no data.cdb found; pass --cdb")


SUFFIXES = ("_Status", "_Proc", "_Buff", "_Shield", "_Debuff", "_Aura", "_Stealth")
REF = re.compile(r"\bSkill\.([A-Za-z0-9_]+)")


NATURE_STATUS = 4   # skill.nature: same definition tools/build_status_durations.py uses


def is_status(row: dict) -> bool:
    if row.get("nature") == NATURE_STATUS:
        return True
    props = row.get("props")
    return isinstance(props, dict) and "status" in props


def build_links(rows: dict[str, dict]) -> dict[str, dict]:
    ids = set(rows)
    out: dict[str, dict] = {}
    for sid, row in rows.items():
        related: list[str] = []
        proc = ""
        for suf in SUFFIXES:
            if sid + suf in ids:
                related.append(sid + suf)
                if suf == "_Proc":
                    proc = sid + suf
        text = json.dumps(row.get("props", "")) + " " + str(row.get("script", "")) + " " + json.dumps(row.get("steps", ""))
        for ref in REF.findall(text):
            if ref in ids and ref != sid and ref not in related:
                related.append(ref)
        script = row.get("script") if isinstance(row.get("script"), str) else ""
        # What the engine virtuals the HUD cares about actually look at, resolved through helpers and constants.
        virtuals = {"i": "shouldPlayInstantly", "h": "shouldHighlightSkill", "c": "onCooldownEval",
                    "o": "getOverrideSkill", "e": "checkEnabled", "x": "evalCost"}
        scripted = {k: skill_script_deps.deps(script, v, ids) for k, v in virtuals.items()}
        scripted = {k: [r for r in v if r != sid] for k, v in scripted.items()}
        scripted = {k: v for k, v in scripted.items() if v}
        # The proc status: what shouldPlayInstantly reads, else the `_Proc` row, else a script constant named Proc.
        if not proc:
            if scripted.get("i"):
                proc = scripted["i"][0]
            else:
                const = skill_script_deps.constants(script)
                for name, target in const.items():
                    if name.lower() == "proc" and target in ids:
                        proc = target
                        break
        statuses = sorted(r for r in related if r != proc and is_status(rows[r]))
        if proc or statuses or scripted:
            entry: dict = {}
            if proc:
                entry["p"] = proc
            if statuses:
                entry["s"] = statuses
            entry.update(scripted)
            out[sid] = entry
    return out


def write_json(path: Path, obj) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".json.part")
    tmp.write_text(json.dumps(obj, separators=(",", ":"), sort_keys=True), encoding="utf8")
    os.replace(tmp, path)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--cdb")
    ap.add_argument("--out", default=str(ROOT / "assets" / "cdb" / "skill-ids.json"))
    ap.add_argument("--links-out", default=str(ROOT / "assets" / "cdb" / "skill-links.json"))
    a = ap.parse_args()
    src = find_cdb(a.cdb)
    raw = src.read_bytes()
    doc = json.loads(raw.decode("utf8"))
    sheet = next((s for s in doc["sheets"] if s["name"] == "skill"), None)
    if sheet is None:
        sys.exit(f"{src}: no `skill` sheet")
    rows = {str(r["id"]): r for r in sheet["lines"] if isinstance(r, dict) and r.get("id")}
    if len(rows) < 500:
        sys.exit(f"{src}: only {len(rows)} skill ids; refusing to write a suspicious catalog")
    ids = sorted(rows)
    links = build_links(rows)
    sha = hashlib.sha256(raw).hexdigest()
    write_json(Path(a.out), ids)
    write_json(Path(a.links_out), {"v": 1, "cdb_sha256": sha, "ids": len(ids), "links": links})
    plain = [i for i in ids if "_" not in i]
    procs = sum(1 for v in links.values() if "p" in v)
    print(f"{src.name} ({src.parent.parent.name}) sha {sha[:12]}: {len(ids)} ids ({len(plain)} without underscore), "
          f"{len(links)} with links ({procs} _Proc partners) -> {Path(a.out).name}, {Path(a.links_out).name}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
