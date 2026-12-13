"""Pack the catalog's official item portraits from a read-only Farever res.pak.

Usage: python tools/build_consumable_icons.py path/to/res.pak
Reads only the PAK index and requested textures; never loads the full archive.
"""
from pathlib import Path
import hashlib
import io
import json
import math
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / '9-30_Patch_Stuff/cdbstuff'))
import asset_extractor  # Also discovers the asset tool's existing Pillow environment.
from PIL import Image, ImageDraw
from cdb_asset_core import PakArchive


def build(pak_path):
    catalog = json.loads((ROOT / 'assets/cdb/consumables.json').read_text(encoding='utf-8'))
    pak = PakArchive(Path(pak_path))
    entries = catalog['entries']
    cell, columns = 128, 8
    rows = math.ceil(len(entries) / columns)
    sheet = Image.new('RGBA', (columns * cell, rows * cell))
    contact = Image.new('RGB', (columns * 160, rows * 164), '#20232a')
    draw = ImageDraw.Draw(contact)
    frames, records = {}, []
    for index, row in enumerate(entries):
        gfx = row.get('gfx') or {}
        path = gfx.get('file', '').replace('\\', '/').strip('/')
        member = pak.entries.get(path.casefold())
        if member is None:
            raise ValueError(f"Missing official portrait: {row['id']} / {path}")
        payload = pak.read(member)
        with Image.open(io.BytesIO(payload)) as source:
            source.load()
            size = gfx.get('size', 0)
            x, y = gfx.get('x', 0), gfx.get('y', 0)
            w, h = gfx.get('width', 1), gfx.get('height', 1)
            box = (x, y, x + w, y + h) if size == 1 else (
                (x * size, y * size, (x + w) * size, (y + h) * size) if size > 1 else (0, 0, source.width, source.height))
            if box[0] < 0 or box[1] < 0 or box[2] > source.width or box[3] > source.height:
                raise ValueError(f"Portrait crop outside texture: {row['id']} / {box} / {source.size}")
            tile = source.convert('RGBA').crop(box)
        tile.thumbnail((cell, cell), Image.Resampling.LANCZOS)
        px, py = index % columns * cell, index // columns * cell
        # Pad, preserving portrait aspect and transparency.
        sheet.paste(tile, (px + (cell - tile.width) // 2, py + (cell - tile.height) // 2))
        # Item and skill IDs can overlap (e.g. FastSwimPotion); keep art ownership separate.
        frames['consumable_' + row['id'] + '.png'] = dict(x=px, y=py, w=cell, h=cell, atlas_w=sheet.width, atlas_h=sheet.height)
        cx, cy = index % columns * 160, index // columns * 164
        contact.paste(tile, (cx + (160 - tile.width) // 2, cy), tile)
        draw.text((cx + 3, cy + 132), row['id'][:25], fill='#ffffff')
        records.append(dict(id=row['id'], member=member.path, payloadSha256=hashlib.sha256(payload).hexdigest(), crop=box))
    out = ROOT / 'assets/icons'
    sheet.save(out / 'atlas_consumables.png')
    (out / 'atlas_consumables.json').write_text(json.dumps(dict(frames=frames, meta=dict(width=sheet.width, height=sheet.height)), indent=2) + '\n', encoding='utf-8')
    report = ROOT / 'build/consumable-auras-2026-10-02'
    report.mkdir(parents=True, exist_ok=True)
    contact.save(report / 'consumable-portraits.png')
    (report / 'portrait-provenance.json').write_text(json.dumps(dict(catalogSourceSha256=catalog['sourceSha256'], pak=pak.info(), portraits=records), indent=2) + '\n', encoding='utf-8')
    print(f'Packed {len(frames)} official portraits into {sheet.width}x{sheet.height}')


if __name__ == '__main__':
    build(sys.argv[1])
