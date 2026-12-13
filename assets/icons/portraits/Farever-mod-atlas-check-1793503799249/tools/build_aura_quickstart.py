"""Canonical curated encounter projection shared with the legacy CLI."""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
from cdb_source import DEFAULT_SOURCE, ROOT
from build_combat_catalog import resolve_names
from build_aura_catalog import valid_name

ENCOUNTER_STARTER_EXCLUSIONS = {
    'Phrixes_NightGod': 'Unidentified phase variant: CDB name is ??? and portrait is portal artwork.',
    'Cleodora_Heroic_Dark_Champion': 'The Usurper: user has not confirmed this encounter in game.',
    'Ulserous': "ul'Serous: user has not confirmed this encounter in game.",
}

def should_include(unit_id):
    low = unit_id.lower()
    return unit_id not in ENCOUNTER_STARTER_EXCLUSIONS and not low.startswith('todo_') and 'falseclone' not in low and 'trueclone' not in low

def project(units, skills, digest):
    names = resolve_names(skills)
    bosses = []
    for sid, row in units.items():
        if not should_include(sid) or not (row.get('flags', 0) & (1 << 4)):
            continue
        value = (row.get('texts') or {}).get('name') or row.get('name')
        if isinstance(value, dict): value = value.get('v')
        name = value.strip() if valid_name(value) else sid
        ids = list(dict.fromkeys(s.get('skill') for s in row.get('skills', []) if s.get('skill') in skills))
        bosses.append(dict(id=sid, name=name, skills=[dict(id=k, name=names[k]) for k in ids]))
    return dict(source=dict(sha256=digest, toolVersion='refresh_cdb_assets'),
        bosses=sorted(bosses, key=lambda r: (r['name'].casefold(), r['id'])),
        excludedBosses=[dict(id=sid, reason=reason) for sid, reason in ENCOUNTER_STARTER_EXCLUSIONS.items() if sid in units])

def build(cdb=DEFAULT_SOURCE, agent=None, output=ROOT / 'assets/cdb/aura-quickstart.json'):
    # agent remains accepted for compatibility; this shares the refresh projection.
    source = Path(cdb).resolve()
    document = json.loads(source.read_text(encoding='utf-8-sig'))
    sheets = {s['name']: {r['id']: r for r in s.get('lines', []) if r.get('id')} for s in document['sheets']}
    payload = project(sheets['unit'], sheets['skill'], hashlib.sha256(source.read_bytes()).hexdigest())
    output = Path(output)
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(f"Baked {len(payload['bosses'])} curated encounter starters")

if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--cdb', type=Path, default=DEFAULT_SOURCE)
    parser.add_argument('--agent', type=Path, help='Legacy compatibility argument')
    parser.add_argument('--output', type=Path, default=ROOT / 'assets/cdb/aura-quickstart.json')
    args = parser.parse_args()
    build(args.cdb, args.agent, args.output)
