"""Legacy timing entry point, using the canonical combat metadata projection.

Usage: python tools/build_status_durations.py [source] [out]
"""
from pathlib import Path
import json
import sys
from cdb_source import DEFAULT_SOURCE, ROOT
from build_combat_catalog import project

DEFAULT_OUT = ROOT / 'assets/cdb/status-durations.json'

def build(source=DEFAULT_SOURCE, out=DEFAULT_OUT):
    source = Path(source).resolve()
    document = json.loads(source.read_text(encoding='utf-8-sig'))
    payload = project(document, source)['status-durations.json']
    Path(out).write_text(json.dumps(payload, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(f"Baked {len(payload['skills'])} timing/identity rows from {source}")

if __name__ == '__main__':
    args = sys.argv[1:]
    build(args[0] if args else DEFAULT_SOURCE, args[1] if len(args) > 1 else DEFAULT_OUT)
