"""Build the offline World Map. Usage: python tools/build_monster_map.py <Farever folder> [--check]"""
import argparse
from collections import defaultdict
import hashlib
import io
import json
import math
from pathlib import Path
import re
import struct

from PIL import Image, ImageDraw
from extract_unit_portraits import read_header, iter_files

OUT = Path(__file__).resolve().parents[1] / "assets/cdb"
# One minimap coordinate represents three world units. Keep north up (negative Y).
WIDTH, HEIGHT = 1536, 2304
LEFT, TOP = -590, -1380
WORLD = "Level/World/W1_Siagarta.dat/"


def read_files(path, wanted):
    offset, root = read_header(path)
    with path.open("rb") as archive:
        for name, entry in iter_files(root):
            if wanted(name):
                archive.seek(offset + entry["pos"])
                yield name, archive.read(entry["size"])


def prefab(data):
    """Read Heaps HBSON objects with a per-file string dictionary."""
    stream = io.BytesIO(data)
    if stream.read(6) != b"HBSON\0":
        raise ValueError("Expected HBSON")
    strings = []

    def byte():
        return stream.read(1)[0]

    def integer():
        return struct.unpack("<I", stream.read(4))[0]

    def string():
        index = integer()
        if not index >> 30:
            return strings[index]
        value = stream.read(index & 0x3FFFFFFF).decode()
        if index & 0x40000000:
            strings.append(value)
        return value

    def read():
        kind = byte()
        if kind == 0:
            return 0
        if kind == 1:
            return byte()
        if kind == 2:
            return struct.unpack("<i", stream.read(4))[0]
        if kind == 3:
            return struct.unpack("<d", stream.read(8))[0]
        if kind <= 7:
            return [True, False, None, {}][kind - 4]
        if kind <= 9:
            return {string(): read() for _ in range(byte() if kind == 8 else integer())}
        if kind == 10:
            return string()
        if kind == 11:
            return []
        if kind <= 13:
            return [read() for _ in range(byte() if kind == 12 else integer())]
        raise ValueError(f"Unknown HBSON code {kind}")

    return read()


def spawners(node, origin=0j, direction=1+0j):
    # Child spawners in activity prefabs are relative to the activity's pivot.
    point = origin + direction * complex(node.get("x", 0), node.get("y", 0))
    props = node.get("props") or {}
    if props.get("$cdbtype") == "spawner":
        yield props, point
    angle = math.radians(node.get("rotationZ", 0))
    for child in node.get("children", []):
        yield from spawners(child, point, direction * complex(math.cos(angle), math.sin(angle)))


def rings(data):
    # Haxe-serialized arrays of integer pairs. Zero is encoded as z.
    def coord(value):
        return 0 if value == "z" else int(value[1:])

    pattern = r"(?:1:x|R1)(i-?[0-9]+|z)(?:y1:y|R2)(i-?[0-9]+|z)"
    for ring in data.decode().split("ha"):
        points = [(coord(x) - LEFT, coord(y) - TOP) for x, y in re.findall(pattern, ring)]
        if len(points) >= 3:
            yield points


def chart(shapes, zones, bounds):
    """Plot administrative areas and their subdivisions in an original four-region palette."""
    canvas = Image.new("RGB", (WIDTH, HEIGHT), "#101d31")
    draw = ImageDraw.Draw(canvas)
    for x in range(0, WIDTH, 96):
        draw.line((x, 0, x, HEIGHT), fill="#172940")
    for y in range(0, HEIGHT, 96):
        draw.line((0, y, WIDTH, y), fill="#172940")
    palette = {"Z1": (49, 105, 88), "Z2": (141, 93, 57), "Z3": (132, 66, 79), "Z4": (63, 96, 142)}
    # The small hit map uses 1-based indices into labels. Zero means open water.
    hits = Image.new("L", (WIDTH, HEIGHT))
    hit_draw = ImageDraw.Draw(hits)
    labels = []
    for depth in (0, 1, 2):
        for key, zone in zones.items():
            if key not in shapes or zone.get("type") != depth:
                continue
            color = palette.get(key[:2], palette["Z1"])
            contours = shapes[key]
            if not contours:
                continue
            for polygon in contours:
                if depth == 0:
                    draw.polygon(polygon, tuple(i * 2 // 3 for i in color), "#8caeb4", 3)
                elif depth == 1:
                    draw.polygon(polygon, color, "#b6bea7", 2)
                else:
                    draw.line(polygon + [polygon[0]], fill=tuple(i + 20 for i in color))
            if depth == 1 or key in bounds:
                x, y = zip(*max(contours, key=len))
                xs, ys = zip(*(bounds[key] + [point for contour in contours for point in contour]))
                labels.append(dict(id=key, name=zone["texts"]["name"], x=(min(x)+max(x))//2, y=(min(y)+max(y))//2,
                                   left=min(xs), right=max(xs), top=min(ys), bottom=max(ys)))
                for polygon in contours:
                    hit_draw.polygon(polygon, len(labels))
    unknown = set(bounds) - {label["id"] for label in labels}
    if unknown:
        raise ValueError(f"Missing map zones: {unknown}")
    indices = {label["id"]: i for i, label in enumerate(labels, 1)}
    # Broad region outlines overlap at cliffs. Prefer the smaller authored subdivisions.
    for key, zone in zones.items():
        parent = zone.get("parent")
        if parent in indices and zone.get("type") == 2:
            for polygon in shapes.get(key, []):
                hit_draw.polygon(polygon, indices[parent])
    hits = hits.resize((WIDTH // 4, HEIGHT // 4), Image.Resampling.NEAREST)
    for key, points in bounds.items():
        for x, y in points:
            hits.putpixel((x // 4, y // 4), indices[key])
    # Keep labels on their own clickable area even for irregular coastlines.
    for i, label in enumerate(labels, 1):
        x, y = label["x"], label["y"]
        if hits.getpixel((x // 4, y // 4)) != i:
            candidates = ((a * 4 + 2, b * 4 + 2) for b in range(0, hits.height, 2)
                          for a in range(0, hits.width, 2) if hits.getpixel((a, b)) == i)
            label["x"], label["y"] = min(candidates, key=lambda p: (p[0]-x)**2 + (p[1]-y)**2)
    buf = io.BytesIO()
    canvas.save(buf, "PNG")
    return buf.getvalue(), labels, hits.tobytes()


def build(root):
    _, source = next(read_files(root / "res.light.pak", lambda k: k == "data.cdb"))
    sheets = {s["name"]: {r["id"]: r for r in s["lines"]} for s in json.loads(source)["sheets"]
              if s["name"] in ("unit", "unitType", "unitGroup", "zone", "lootTable")}
    zones = sheets["zone"]
    shapes, monsters, missing, landmarks = {}, defaultdict(set), set(), []
    bounds, sources = defaultdict(list), {}
    variants = defaultdict(dict)
    total = 0

    def wanted(name):
        return name.startswith(WORLD) and (name.endswith(".mogshape") or "/gameplayData/" in name and name.endswith(".prefab"))

    for path, data in read_files(root / "res.map.pak", wanted):
        if path.endswith(".mogshape"):
            shapes[Path(path).stem] = list(rings(data))
            continue
        scene = prefab(data)
        for obj in scene.get("children", []):
            if obj.get("source") == "Gameplay/Elements/Obelisk.prefab":
                landmarks.append(dict(x=round(obj["x"]/3)-LEFT, y=round(obj["y"]/3)-TOP))
        for props, point in spawners(scene):
            total += 1
            zone = zones[props["zoneBaked"]]
            parent = zones.get(zone.get("parent"), {})
            # Obral Sea belongs directly to a region rather than a named area.
            zone_id = parent["id"] if parent.get("type") == 1 else zone["id"]
            title = zone.get("texts", {}).get("name", "")
            area = parent.get("texts", {}).get("name", "")
            place = " / ".join(dict.fromkeys(v for v in (area, title) if v))
            x, y = round(point.real / 3) - LEFT, round(point.imag / 3) - TOP
            unit = props.get("unit")
            candidates = {unit} if unit else set()
            if not unit and props.get("unitGroup"):
                group = sheets["unitGroup"][props["unitGroup"]]
                candidates.update(member["unit"] for variant in group["composition"] if variant.get("weight", 1) > 0
                                  for member in variant["group"])
            for uid in candidates:
                row = sheets["unit"].get(uid)
                if not row:
                    missing.add(uid)
                    continue
                if row.get("type") in ("Critter", "Environment") or not row.get("lvl"):
                    continue
                if not (0 <= x < WIDTH and 0 <= y < HEIGHT and place):
                    raise ValueError((uid, place, x, y))
                name = row["texts"]["name"]
                unit_table = (row.get("props") or {}).get("lootTable") or ""
                family_table = sheets["unitType"][row["type"]].get("lootTable") or ""
                for table in (unit_table, family_table):
                    if table and table not in sheets["lootTable"]:
                        raise ValueError(f"Missing loot table {table} for {uid}")
                # Never merge different drop lists solely because display names coincide.
                tables = (unit_table, family_table)
                if sources.setdefault(name, tables) != tables:
                    raise ValueError(f"Split the variants of {name} before combining their loot")
                # The portrait atlas is keyed by unit kind. Several display names
                # have different appearances and level bands in different zones.
                if variants[name].setdefault(zone_id, uid) != uid:
                    raise ValueError(f"Ambiguous portrait for {name} in {zone_id}")
                bounds[zone_id].append((x, y))
                monsters[name].add((x, y, place, not unit, zone_id))
    image, labels, hits = chart(shapes, zones, bounds)

    def variant(zone, uid):
        row = sheets["unit"][uid]
        return dict(zone=zone, portrait=uid, level=row["lvl"], maxLevel=row.get("maxLvl") or row["lvl"])

    entries = [dict(name=name, unitTable=sources[name][0], familyTable=sources[name][1],
                    variants=[variant(zone, uid) for zone, uid in sorted(variants[name].items())],
                    points=[dict(x=x, y=y, place=p, group=g, zone=z) for x, y, p, g, z in sorted(points)])
               for name, points in sorted(monsters.items())]
    if not entries or not labels:
        raise ValueError("No map data found")
    catalog = dict(sourceSha256=hashlib.sha256(source).hexdigest(), width=WIDTH, height=HEIGHT,
                   labels=labels, landmarks=landmarks, entries=entries)
    print(f"{total} spawners, {len(entries)} monster names, {len(labels)} areas. Unresolved IDs skipped: {sorted(missing)}")
    return {"monster-map.json": json.dumps(catalog, ensure_ascii=False, separators=(",", ":")).encode(),
            "monster-map.png": image, "world-map-zones.bin": hits}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    for name, content in build(args.root).items():
        target = OUT / name
        if args.check:
            if target.read_bytes() != content:
                raise SystemExit(f"Out of date: {target}")
        else:
            target.write_bytes(content)
