"""Refresh every shipped CDB table from one patch source and audit atlas coverage.

Usage: python tools/refresh_cdb_assets.py [path/to/data.cdb]
Raw atlas PNGs are intentionally left for the separate extraction/packing step.
"""
from __future__ import annotations

import argparse
import contextlib
import io
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

from cdb_source import DEFAULT_SOURCE, ROOT
import build_combat_catalog as combat
import build_aura_catalog as aura
from atlas_sources import atlas_json_paths
import build_aura_quickstart as quickstart
from build_aura_quickstart import ENCOUNTER_STARTER_EXCLUSIONS

ASSETS = ROOT / 'assets/cdb'
SIGNATURES = ('Warrior_Rage_Strike', 'Mage_RayOfSpark', 'Priest_Sig_DivineIntervention', 'Rogue_Sig_Finisher')
CLASSES = ('Warrior', 'Mage', 'Priest', 'Rogue')



def write_table(name, data, assets):
    # Runtime cast observations are user evidence. Regeneration can only seed absence.
    if name == 'skill-cast-times.json' and (assets / name).exists():
        return
    (assets / name).write_text(json.dumps(data, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')


def display_name(row):
    value = (row.get('texts') or {}).get('name') or row.get('name')
    if isinstance(value, dict):
        value = value.get('v')
    return value.strip() if aura.valid_name(value) else row['id']


def talents_from(skills, names):
    talents = []
    for sid, row in sorted(skills.items()):
        props = row.get('props') or {}
        talent = props.get('talent')
        klass = sid.split('_')[0]
        if not isinstance(talent, dict) or klass not in CLASSES:
            continue
        texts, variables = row.get('texts') or {}, row.get('vars') or {}
        script = row.get('script') or ''
        affixes = []
        for affix in row.get('affixes') or []:
            attribute = (affix.get('target') or {}).get('attribute')
            if not attribute:
                continue
            entry = dict(attribute=attribute, val=affix.get('val'), ref=affix.get('ref'))
            entry.update({k: v for k, v in (affix.get('conds') or {}).items() if k in ('minRank', 'maxRank')})
            affixes.append(entry)
        cdr = [a for a in affixes if a['attribute'] == 'CooldownReduction']
        kinds = [('cooldownReductionPct' if a['attribute'] == 'CooldownReduction' else 'stat:' + a['attribute']) for a in affixes]
        weapon = 'reduceWeaponsCooldown' in script or ('forAllWeaponSkills' in script and 'reduceCooldown' in script)
        named = re.findall(r'reduceCooldown\s*\(\s*Skill\.([A-Za-z_][A-Za-z0-9_]*)', script)
        refs = texts.get('refs') or {}
        affected = list(refs.values()) if isinstance(refs, dict) else [v for r in refs if isinstance(r, dict) for v in r.values()]
        affected = sorted({sid for sid in affected + named if isinstance(sid, str) and sid in skills})
        if weapon:
            kinds.append('reduceWeaponSkills')
        if named:
            kinds.append('reduceNamedSkill')
        self_cd = row.get('cooldown') or variables.get('cooldown')
        if isinstance(self_cd, (int, float)) and self_cd > 0:
            kinds.append('selfCooldown')
        else:
            self_cd = None
        talents.append(dict(
            id=sid, name=names[sid], **{'class': klass}, maxPoints=talent.get('maxPoints', 1),
            kinds=list(dict.fromkeys(kinds)) or ['other'],
            scope='global' if cdr else 'weaponSkills' if weapon else 'skill' if named else 'other',
            affectedSkills=affected, cooldownReduction=cdr, affixes=affixes,
            procChance=variables.get('chance'), reduceSeconds=variables.get('time') if weapon or named else None,
            selfCooldown=self_cd, desc=texts.get('desc', ''), rankDescs=texts.get('rankDescs', []),
        ))
    return talents


def audit_lookups(source, sheets):
    result = {}
    for filename, sheet in [('skills_lookup.json', 'skill'), ('units_monsters_lookup.json', 'unit'), ('items_lookup.json', 'item')]:
        path = source.parent / filename
        if not path.exists():
            continue
        raw = json.loads(path.read_text(encoding='utf-8-sig'))
        mismatches = []
        ids = []
        for row in raw:
            sid = row.get('id')
            ids.append(sid)
            original = sheets[sheet].get(sid, {})
            for key, value in row.items():
                expected = (original.get('texts') or {}).get('name') if key == 'name' else original.get(key)
                if expected != value:
                    mismatches.append(dict(id=sid, field=key, lookup=value, cdb=expected))
        result[filename] = dict(rows=len(raw), duplicateIds=len(ids)-len(set(ids)),
                                missingIds=sorted(set(sheets[sheet])-set(ids)), mismatches=mismatches)
    return result


def main(source=DEFAULT_SOURCE, assets=ASSETS, archive=True, write_report=True):
    assets = Path(assets)
    def write(name, data):
        write_table(name, data, assets)
    source = Path(source).resolve()
    document = json.loads(source.read_text(encoding='utf-8-sig'))
    sheets = {s['name']: {r['id']: r for r in s.get('lines', []) if r.get('id')} for s in document['sheets']}
    for required in ('skill', 'unit', 'statusType', 'icon'):
        if not sheets.get(required):
            raise ValueError(f'Missing or empty required CDB sheet: {required}')
    skills, units = sheets['skill'], sheets['unit']
    for sid in SIGNATURES:
        if sid not in skills:
            raise ValueError(f'Missing class signature: {sid}')
    digest = hashlib.sha256(source.read_bytes()).hexdigest()
    assets.mkdir(parents=True, exist_ok=True)
    # Preserve the whole previous generation once per CDB fingerprint.
    backup = ROOT / 'backup files/cdb-patches' / digest[:12]
    if archive and not backup.exists():
        shutil.copytree(assets, backup)
    before = {p.name: json.loads(p.read_text(encoding='utf-8-sig')) for p in assets.glob('*.json') if p.name != 'skill-cast-times.json'}
    names = combat.resolve_names(skills)
    write('unit-names.json', {'units': sorted([dict(id=sid, name=display_name(r)) for sid, r in units.items()], key=lambda r: (r['name'].casefold(), r['id']))})
    signatures = []
    for sid in SIGNATURES:
        row = skills[sid]
        entry = {k: row.get(k) for k in ('id', 'duration', 'cooldown', 'type', 'nature', 'flags', 'vars', 'aiProps', 'gfx')}
        entry['name'] = names[sid]
        entry['steps'] = [dict(**{k: s.get(k) for k in ('id', 'on', 'type', 'delay', 'duration', 'range')},
                               targetSkill=(s.get('props') or {}).get('targetSkill'), summon=(s.get('props') or {}).get('summon')) for s in row.get('steps', [])]
        signatures.append(entry)
    write('class-signatures.json', {'skills': signatures})
    talents = talents_from(skills, names)
    cooldown_talents = [r['id'] for r in talents if any(k in r['kinds'] for k in ('cooldownReductionPct', 'reduceWeaponSkills', 'reduceNamedSkill', 'selfCooldown'))]
    write('talent-effects.json', dict(source=str(source), notes=[
        'Generated from current CDB skill rows with props.talent.',
        'CooldownReduction affixes carry authored percentages and rank conditions.',
        'Weapon and named cooldown reductions are script metadata; live remaining CD comes from Skill getters.',
    ], talents=talents, cooldownTalents=cooldown_talents))
    combat.build(source, assets)
    aura.build(source, assets)
    import build_consumable_catalog
    build_consumable_catalog.build(source, assets)
    agent = ROOT / 'tools/CDB_Agent_CLI/cdb_agent.py'
    with tempfile.TemporaryDirectory(prefix='solarflare-cdb-', dir=ROOT / 'tmp') as tmp:
        exported = []
        for sheet, fields in [('skill', ['id', 'steps']), ('unit', ['id', 'texts.name', 'skills'])]:
            path = Path(tmp) / f'{sheet}.json'
            command = [sys.executable, str(agent), '--cdb', str(source), 'export', '--sheet', sheet]
            for field in fields:
                command.extend(['--field', field])
            subprocess.run(command + ['--output', str(path)], check=True, capture_output=True)
            exported.append(path)
        subprocess.run([sys.executable, str(ROOT / 'tools/build_summon_units.py'), *map(str, exported), str(assets / 'summon-units.json')], check=True, capture_output=True)
    write('aura-quickstart.json', quickstart.project(units, skills, digest))
    cooldowns = json.loads((assets / 'skill-cooldowns.json').read_text(encoding='utf-8'))['skills']
    write('geaux-skill-feed.json', dict(title='Geaux skill feed', source=str(source),
        observe='TelemetryKernel.observe -> GeauxCache.sample -> GeauxBar.draw snapshots',
        deployDir='hlx/mods/solarflare/assets/cdb', regen='python tools/refresh_cdb_assets.py',
        keep=['solarflare.geaux.GeauxCdTable', 'solarflare.geaux.GeauxTalentTable', 'solarflare.cdb.CdbNames'],
        files={'skill-cooldowns.json': {'loader': 'solarflare.geaux.GeauxCdTable'}, 'talent-effects.json': {'loader': 'solarflare.geaux.GeauxTalentTable'}, 'class-signatures.json': {'loader': 'solarflare.cdb.CdbNames'}},
        chargesMax=[{k: r[k] for k in ('id', 'name', 'charges', 'cooldown')} for r in cooldowns if r.get('charges')],
        cooldownTalents=cooldown_talents, signatures=list(SIGNATURES)))
    frames = set()
    for path in atlas_json_paths(ROOT / 'assets/icons'):
        frames.update(k.removesuffix('.png') for k in json.loads(path.read_text(encoding='utf-8-sig')).get('frames', {}))
    frames.update(p.stem for p in (ROOT / 'assets/icons').glob('*.png') if not p.stem.startswith('atlas'))
    frames.update(p.stem for p in (ROOT / 'assets/icons/portraits').glob('*.png'))
    gfx_refs = []
    for sheet, rows in sheets.items():
        for sid, row in rows.items():
            gfx = row.get('gfx')
            if isinstance(gfx, dict) and gfx.get('file'):
                gfx_refs.append(dict(sheet=sheet, id=sid, gfx=gfx, existingIconKey=sid in frames))
    write('skill-cast-times.json', dict(version=1, sourceFingerprint=digest, skills=[]))
    after = {p.name: json.loads(p.read_text(encoding='utf-8-sig')) for p in assets.glob('*.json') if p.name not in ('patch-source.json', 'skill-cast-times.json',
                                                                                                   # owned by tools/build_skill_ids.py, not by this generator
                                                                                                   'skill-ids.json', 'skill-links.json')}
    files = {name: dict(sha256=hashlib.sha256((assets / name).read_bytes()).hexdigest(), changed=before.get(name) != data) for name, data in sorted(after.items())}
    write('patch-source.json', dict(source=str(source), sha256=digest, generator='tools/refresh_cdb_assets.py', files={n: {'sha256': v['sha256']} for n, v in files.items()}))
    report = dict(source=str(source), sha256=digest, files=files, lookupAudit=audit_lookups(source, sheets),
                  sheetCounts={n: len(r) for n, r in sheets.items() if '@' not in n},
                  atlasPixelsVerified=False, gfxReferences=gfx_refs,
                  missingIconKeys=[r for r in gfx_refs if not r['existingIconKey']],
                  note='Existing key coverage does not verify pixel freshness. Repack from clean patch atlas PNGs before claiming current artwork.')
    if write_report:
        (source.parent / 'mod-asset-refresh-report.json').write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(f'Refreshed {len(files)} tables; {len(report["missingIconKeys"])} CDB gfx keys need art/aliases. Source SHA256: {digest}')


GENERATED_FILES = frozenset(('aura-catalog.json', 'aura-quickstart.json', 'class-signatures.json',
    'combat-catalog.json', 'consumables.json', 'geaux-skill-feed.json', 'skill-cooldowns.json',
    'status-durations.json', 'summon-units.json', 'talent-effects.json', 'unit-names.json'))


def check(source=DEFAULT_SOURCE, assets=ASSETS, game_dir=None):
    """Regenerate in a temporary directory; never modify canonical data or reports."""
    source, assets = Path(source).resolve(), Path(assets)
    digest = hashlib.sha256(source.read_bytes()).hexdigest()
    manifest = json.loads((assets / 'patch-source.json').read_text(encoding='utf-8-sig'))
    problems = []
    if manifest.get('sha256') != digest or Path(manifest.get('source', '')).resolve() != source:
        problems.append('source fingerprint/path differs from the generation manifest')
    if set(manifest.get('files', {})) != GENERATED_FILES:
        problems.append('manifest does not cover the complete canonical table set')
    if game_dir is not None:
        # Seek only the data.cdb member; no unpacking or game-file writes.
        sys.path.insert(0, str(ROOT / 'CDBTooley'))
        from cdb_asset_core import PakArchive
        pak = PakArchive(Path(game_dir) / 'res.light.pak')
        entry = pak.entries.get('data.cdb')
        if entry is None or hashlib.sha256(pak.read(entry, limit=64 * 1024 * 1024)).hexdigest() != digest:
            problems.append('source CDB differs from the installed game PAK; refresh the source first')
    with tempfile.TemporaryDirectory(prefix='solarflare-cdb-check-', dir=ROOT / 'tmp') as temporary:
        staged = Path(temporary)
        with contextlib.redirect_stdout(io.StringIO()):
            main(source, staged, archive=False, write_report=False)
        for name in sorted(GENERATED_FILES):
            path = assets / name
            if not path.exists():
                problems.append(f'{name}: missing generated table')
                continue
            actual = hashlib.sha256(path.read_bytes()).hexdigest()
            if actual != manifest.get('files', {}).get(name, {}).get('sha256'):
                problems.append(f'{name}: differs from manifest')
            if path.read_bytes() != (staged / name).read_bytes():
                problems.append(f'{name}: differs from current generator output')
    if problems:
        raise ValueError('CDB generation check failed:\n' + '\n'.join(problems))
    print(f'CDB generation check passed: {len(GENERATED_FILES)} tables; source {digest}')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', nargs='?', type=Path, default=DEFAULT_SOURCE)
    parser.add_argument('--check', action='store_true', help='Non-mutating source/manifest/output drift check')
    parser.add_argument('--game-dir', type=Path, help='Also compare source with this installed game PAK')
    args = parser.parse_args()
    if args.check:
        check(args.source, game_dir=args.game_dir)
    else:
        main(args.source)

