"""Bake usable items, effects and portraits through projected CDB Agent exports."""
from pathlib import Path
import hashlib
import json
import subprocess
import sys
import tempfile
from cdb_source import DEFAULT_SOURCE

ROOT = Path(__file__).resolve().parents[1]
# These authored usable items have a native use skill rather than status effects.
# Keep the whitelist narrow: other Usable items include equipment/tools.
TELEPORT_STONES = {'TeleportationStone', 'TPDeathStone', 'TPRiftStone', 'TPRiftStone_Perma'}

def export(source, sheet, fields, output):
    command = [sys.executable, str(ROOT / 'tools/CDB_Agent_CLI/cdb_agent.py'),
               '--cdb', str(source), 'export', '--sheet', sheet, '--output', str(output)]
    for field in fields:
        command.extend(['--field', field])
    subprocess.run(command, check=True, capture_output=True)
    return json.loads(output.read_text(encoding='utf-8'))['categories'][sheet]

def bake(items, types):
    types = {row['id']: row for row in types}
    def lineage(kind):
        seen = set()
        while kind and kind not in seen:
            seen.add(kind)
            yield types.get(kind, {})
            kind = types.get(kind, {}).get('inherit')
    result = []
    for item in items:
        ancestors = list(lineage(item['type']))
        if not any(t.get('id') in ('Usable', 'Consumable') for t in ancestors):
            continue
        # Inherited item-type effects apply to food/potions too.
        effects = item.get('props.effects')
        if effects is None:
            effects = next((t.get('props', {}).get('effects') for t in ancestors
                            if t.get('props', {}).get('effects') is not None), [])
        statuses = {}
        if isinstance(effects, dict):
            effects = [effects]
        for effect in effects or []:
            for status in effect.get('status', []):
                key = status.get('ref')
                if key:
                    statuses[key] = dict(id=key, duration=status.get('duration') or 0)
        skills = item.get('skills') or []
        if isinstance(skills, dict):
            skills = [skills]
        teleport = item['id'] in TELEPORT_STONES and any(
            skill.get('skill') == 'TeleportationStone' for skill in skills)
        if not statuses and not teleport and not any(t.get('id') in ('Potion', 'HealthPotion', 'Elixir') for t in ancestors):
            continue
        flags = item.get('flags')
        if flags is None:
            flags = next((t['flags'] for t in ancestors if t.get('flags') is not None), 0)
        name = item.get('texts.name')
        if isinstance(name, dict):
            name = name.get('v')
        result.append(dict(id=item['id'], name=name or item['id'], type=item['type'],
                           refillable=bool(flags & 16), statuses=list(statuses.values()), gfx=item.get('gfx')))
    # Shared status IDs require a live source item; never alias all stat scrolls together.
    owners = {}
    for row in result:
        for status in row['statuses']:
            owners.setdefault(status['id'], set()).add(row['id'])
    for row in result:
        for status in row['statuses']:
            status['shared'] = len(owners[status['id']]) > 1
    return sorted(result, key=lambda r: (r['name'].lower(), r['id']))

def build(source=DEFAULT_SOURCE, output_dir=None):
    source = Path(source)
    with tempfile.TemporaryDirectory(prefix='solarflare-consumables-', dir=ROOT / 'tmp') as temporary:
        tmp = Path(temporary)
        items = export(source, 'item', ['id', 'type', 'texts.name', 'props.effects', 'gfx', 'flags', 'skills'], tmp / 'items.json')
        types = export(source, 'itemType', ['id', 'inherit', 'flags', 'props'], tmp / 'types.json')
    rows = bake(items, types)
    out = (Path(output_dir) if output_dir is not None else ROOT / 'assets/cdb') / 'consumables.json'
    out.write_text(json.dumps(dict(sourceSha256=hashlib.sha256(source.read_bytes()).hexdigest(),
                                   entries=rows), ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(f'Baked {len(rows)} consumable/usable items')

if __name__ == '__main__':
    build(sys.argv[1] if len(sys.argv) > 1 else DEFAULT_SOURCE)
