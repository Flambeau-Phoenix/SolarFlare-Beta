"""Validate the patch's skill/portrait/custom atlas family and optionally install locally."""
import argparse
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import shutil
import sys

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
PATCH = ROOT / '9-30_Patch_Stuff'
sys.path.insert(0, str(PATCH / 'cdbstuff'))
from cdb_asset_core import AssetSession, pixel_hash

STEMS = {'atlas1': 'skill', 'atlas2': 'unit', 'atlas3': 'custom'}
CUSTOM_REQUIRED = {
    'menubutton.png', 'cfg_f6.png', 'RiftModsButtonNew_Test.png', 'cfg_f7.png',
    'castbar_solar.png', 'castbar_obsidian.png', 'castbar_gilded.png',
    '0NoCombo.png', '1AttackCombo.png', '2AttackCombo.png', '3AttackCombo.png', '4FullCombo.png',
    '0ComboAttack.png', '01ComboAttack.png', '02ComboAttack.png', '03ComboAttack.png', '04FullCombo.png',
    'chrome-sun.png', 'solarflarefulllogo.png', 'resource-max.png', 'BlankButton.png',
    'rift-sun.png', 'rifttimerbg.png',
}


def fingerprint(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def validate_family(source, session=None):
    frames_by_stem, report, owners = {}, {}, {}
    for stem, purpose in STEMS.items():
        data = json.loads((source / f'{stem}.json').read_text(encoding='utf-8'))
        frames = data['frames']
        if not frames:
            raise ValueError(f'{stem} has no frames')
        with Image.open(source / f'{stem}.png') as image:
            if image.format != 'PNG':
                raise ValueError(f'{stem} is not a genuine PNG')
            image.load()
            width, height = image.size
            if data['meta']['width'] != width or data['meta']['height'] != height:
                raise ValueError(f'{stem} JSON/image dimensions disagree')
            for key, frame in frames.items():
                if key.casefold() in owners:
                    raise ValueError(f'Atlas key collision: {key} in {owners[key.casefold()]} and {stem}')
                owners[key.casefold()] = stem
                x, y, w, h, aw, ah = (frame[v] for v in ('x', 'y', 'w', 'h', 'atlas_w', 'atlas_h'))
                if not all(isinstance(v, int) for v in (x, y, w, h, aw, ah)):
                    raise ValueError(f'{stem}/{key}: noninteger frame coordinates')
                if aw != width or ah != height or x < 0 or y < 0 or w <= 0 or h <= 0 or x+w > width or y+h > height:
                    raise ValueError(f'{stem}/{key}: invalid frame bounds')
            rectangles = {(f['x'], f['y'], f['w'], f['h']) for f in frames.values()}
            info = dict(purpose=purpose, width=width, height=height, keys=len(frames),
                        unique_rectangles=len(rectangles), duplicate_aliases=len(frames)-len(rectangles),
                        files={f'{stem}.{ext}': fingerprint(source / f'{stem}.{ext}') for ext in ('png', 'json')})
            if session and purpose != 'custom':
                records = [r for r in session.records if r.sheet == purpose and r.gfx is not None
                           and (purpose != 'unit' or 'portraits/units/' in r.gfx.file.casefold())]
                expected = {r.id+'.png' for r in records}
                missing, extra = sorted(expected-set(frames)), sorted(set(frames)-expected)
                info.update(cdb_image_rows=len(records), missing_cdb_keys=missing, extra_keys=extra)
                if missing or extra:
                    raise ValueError(f'{stem}: CDB key mismatch; missing={missing}, extra={extra}')
                for record in records:
                    f = frames[record.id+'.png']
                    cropped = image.crop((f['x'], f['y'], f['x']+f['w'], f['y']+f['h'])).convert('RGBA')
                    if pixel_hash(cropped) != pixel_hash(session.crop(record.gfx)):
                        raise ValueError(f'{stem}: pixels differ from current CDB image for {record.id}')
                info['verified_cdb_pixels'] = len(records)
            report[stem] = info
            print(f'{stem}: {len(frames)} keys, {len(rectangles)} frames, {width}x{height}', flush=True)
        frames_by_stem[stem] = frames
    missing_custom = sorted(CUSTOM_REQUIRED-set(frames_by_stem['atlas3']))
    if missing_custom:
        raise ValueError(f'Missing runtime custom art: {missing_custom}')
    return dict(source=str(source), atlases=report, required_custom_keys=sorted(CUSTOM_REQUIRED),
                cdb=session.cdb_origin if session else None)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source', type=Path, default=PATCH / 'New_CDB_Images')
    parser.add_argument('--apply', action='store_true', help='Back up and refresh the six local assets/icons files')
    parser.add_argument('--verify-cdb', action='store_true', help='Check all skill/portrait pixels against the patch CDB/PAKs')
    args = parser.parse_args()
    source = args.source.resolve()
    target = ROOT / 'assets/icons'
    if args.apply and (source == target or target.is_relative_to(source) or source.is_relative_to(target)):
        raise ValueError('Choose atlas sources separate from assets/icons')
    session = AssetSession.open(PATCH / 'cdbstuff', cdb_path=PATCH / 'data.cdb') if args.verify_cdb else None
    report = validate_family(source, session)
    if args.apply:
        stamp = datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%S-%fZ')
        backup = PATCH / 'backups' / f'icons-before-atlas-refresh-{stamp}'
        backup.mkdir(parents=True)
        # Keep the old legacy pair in the backup as well; current loader ignores it.
        for stem in ['atlas', *STEMS]:
            for ext in ('png', 'json'):
                previous = target / f'{stem}.{ext}'
                if previous.exists():
                    shutil.copy2(previous, backup / previous.name)
        target.mkdir(parents=True, exist_ok=True)
        for stem in STEMS:
            for ext in ('png', 'json'):
                filename = f'{stem}.{ext}'
                shutil.copy2(source / filename, target / filename)
                if fingerprint(target / filename) != report['atlases'][stem]['files'][filename]:
                    raise ValueError(f'Copy verification failed: {filename}')
        report.update(installed=str(target), backup=str(backup))
        print(f'Refreshed six local atlas files. Backup: {backup}', flush=True)
    (PATCH / 'atlas-refresh-report.json').write_text(json.dumps(report, indent=2)+'\n', encoding='utf-8')


if __name__ == '__main__':
    main()
