"""Bake complete static picker metadata; no runtime CastleDB discovery required."""
from pathlib import Path
import json
import re
import sys
from cdb_source import DEFAULT_SOURCE
from atlas_sources import atlas_json_paths

ROOT = Path(__file__).resolve().parents[1]

def valid_name(value):
    return isinstance(value, str) and value.strip().lower() not in ('', 'n/a', 'na', 'none', 'null')

def build(source=DEFAULT_SOURCE, output_dir=None):
    document = json.loads(Path(source).read_text(encoding='utf-8-sig'))
    entries = {}
    for sheet in document['sheets']:
        kind = sheet['name'].lower()
        if kind not in ('skill', 'icon', 'statustype', 'unit'):
            continue
        for row in sheet.get('lines', []):
            key = row.get('id')
            if not isinstance(key, str) or not key:
                continue
            name = (row.get('texts') or {}).get('name') or row.get('name')
            if isinstance(name, dict):
                name = name.get('v')
            entries[key] = dict(id=key, name=name.strip() if valid_name(name) else key, kind=kind)
    # CastleDB names can refer to another row, e.g. [PhysicalBlock].
    def resolve(key, visiting=frozenset()):
        if key in visiting or key not in entries:
            return key
        return re.sub(r'\[([^\[\]]+)\]', lambda m: resolve(m[1], visiting | {key}), entries[key]['name'])
    resolved = {key: resolve(key) for key in entries}
    for key, name in resolved.items():
        entries[key]['name'] = name
    for path in (ROOT / 'assets/icons').glob('*.png'):
        if not path.stem.startswith('atlas'):
            entries.setdefault(path.stem, dict(id=path.stem, name=path.stem, kind='icon'))
    for path in atlas_json_paths(ROOT / 'assets/icons'):
        frames = json.loads(path.read_text(encoding='utf-8-sig')).get('frames', {})
        for key in frames:
            key = key.removesuffix('.png')
            entries.setdefault(key, dict(id=key, name=key, kind='icon'))
    rows = sorted(entries.values(), key=lambda row: (row['name'].lower(), row['id']))
    out = (Path(output_dir) if output_dir is not None else ROOT / 'assets/cdb') / 'aura-catalog.json'
    out.write_text(json.dumps(dict(entries=rows), ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(f'Baked {len(rows)} unique catalog entries')

if __name__ == '__main__':
    build(sys.argv[1] if len(sys.argv) > 1 else DEFAULT_SOURCE)
