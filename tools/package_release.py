"""Package the reviewed install tree without compiling or installing anything."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import stat
import subprocess
import tempfile
import textwrap
import zipfile

CONFIG = json.loads(Path(__file__).with_name('release-config.json').read_text())
MOD = 'hlx/mods/solarflare/'
PLUGINS = 'hlx/plugins/'
RETIRED_CAST_CACHE = MOD + 'assets/cdb/skill-cast-times.json'
REQUIRED = {
    MOD + 'solarflare.hl',
    PLUGINS + 'sfcanvas/sfcanvas.hdll',
    PLUGINS + 'sfcursor/sfcursor.hdll',
    PLUGINS + 'sfimgui/sfimgui.hdll',
    PLUGINS + 'sfimgui/fonts/NotoSans-Regular.ttf',
    PLUGINS + 'sfimgui/fonts/NotoSansCJKsc-Regular.otf',
}
BUNDLED_IMAGES = {MOD + 'custom_images/' + name for name in CONFIG['bundled_images']}


def validate_version(version):
    if not re.fullmatch(r'v[0-9]+\.[0-9]+[a-zA-Z0-9.-]*', version) or len(version) > 50:
        raise ValueError('Use a release tag such as v7.6b (maximum 50 characters)')
    return version


def release_description(path, version):
    """Validate the Markdown layout and derive the Nexus file description."""
    version = validate_version(version)
    lines = Path(path).read_text(encoding='utf-8-sig').strip().splitlines()
    title = rf'# Solar Flare {re.escape(version)} [–—-] \S.*'
    if not lines or not re.fullmatch(title, lines[0]):
        raise ValueError(f'Start release notes with "# Solar Flare {version} – Update Focus"')
    links = (
        f'## [GitHub](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/{version})'
        f' || [Vortex](https://www.nexusmods.com/{CONFIG["game"]}/mods/{CONFIG["website_mod_id"]}?tab=files)'
    )
    if len(lines) < 2 or lines[1].strip() != links:
        raise ValueError('Put the versioned GitHub and Nexus Files links directly under the title')
    body = '\n'.join(lines[2:]).lstrip()
    match = re.match(r'# [^\n]+\n+([^#\n][^\n]*(?:\n[^#\n][^\n]*)*)', body)
    if not match or not re.search(r'(?m)^## \S.*\n+\s*- \S', body[match.end():]):
        raise ValueError('Add an update focus heading, a summary paragraph, and a feature section with bullets')
    return textwrap.shorten(match.group(1), width=255, placeholder='…')


def check_names(names):
    seen = set()
    for name in names:
        if name.casefold() == RETIRED_CAST_CACHE.casefold():
            raise ValueError('Retired runtime cache must not ship: ' + name)
        if '\\' in name or name.startswith('/') or ':' in name or '..' in name.split('/'):
            raise ValueError('Unsafe archive path: ' + name)
        if name.casefold() in seen:
            raise ValueError('Duplicate Windows installation path: ' + name)
        seen.add(name.casefold())
        if name not in REQUIRED | BUNDLED_IMAGES and not name.startswith(MOD + 'assets/'):
            raise ValueError('Unexpected runtime file (settings and backups are forbidden): ' + name)
        if name.startswith(MOD + 'assets/'):
            suffix = Path(name).suffix.lower()
            if suffix not in {'.json', '.png', '.txt', '.webp', '.jpg', '.jpeg', '.gif'}:
                raise ValueError('Unexpected asset type: ' + name)
    required = REQUIRED | BUNDLED_IMAGES
    if not required.issubset(names):
        raise ValueError('Missing release files: ' + ', '.join(sorted(required - set(names))))
    if not any(name.startswith(MOD + 'assets/') for name in names):
        raise ValueError('Runtime assets are missing')


def verify_archive(path):
    with zipfile.ZipFile(path) as archive:
        names = archive.namelist()
        check_names(names)
        if any(info.file_size == 0 or stat.S_ISLNK(info.external_attr >> 16)
               for info in archive.infolist()):
            raise ValueError('Empty files or symlinks in release archive')
        if archive.testzip():
            raise ValueError('Archive CRC verification failed')


def package(root, version, output):
    validate_version(version)
    root, output = Path(root).resolve(), Path(output).resolve()
    stage = root / 'SolarFlare_Mod_Install'
    files = {}
    for path in sorted(stage.rglob('*'), key=lambda p: p.relative_to(stage).as_posix()):
        if path.is_symlink():
            raise ValueError('Symlinks are forbidden in the install tree')
        if path.is_file():
            name = path.relative_to(stage).as_posix()
            if path.name.casefold() == 'mod.file' or name.casefold() == RETIRED_CAST_CACHE.casefold():
                continue
            if not path.resolve().is_relative_to(stage.resolve()):
                raise ValueError('Install path escapes the staging directory')
            files[name] = path
    check_names(list(files))
    # Existing mirrors are checked rather than silently mixing different builds.
    mirrors = {MOD + 'solarflare.hl': root / 'solarflare.hl'}
    for helper in ('sfcanvas', 'sfcursor', 'sfimgui'):
        mirrors[PLUGINS + helper + '/' + helper + '.hdll'] = (
            root / 'SF Helpers - HLX Plugins' / helper / (helper + '.hdll'))
    for font in ('NotoSans-Regular.ttf', 'NotoSansCJKsc-Regular.otf'):
        relative = 'sfimgui/fonts/' + font
        mirrors[PLUGINS + relative] = root / 'SF Helpers - HLX Plugins' / relative
    for name, mirror in mirrors.items():
        if not mirror.is_file() or mirror.read_bytes() != files[name].read_bytes():
            raise ValueError('Staged binary differs from release mirror: ' + name)
    output.mkdir(parents=True, exist_ok=True)
    archive = output / ('SolarFlare_' + version + '.zip')
    manifest_path = archive.with_suffix('.manifest.json')
    if archive.exists() or manifest_path.exists():
        raise ValueError('Release output already exists; choose a fresh output directory')
    entries = []
    with tempfile.TemporaryDirectory(dir=output) as temp:
        candidate = Path(temp) / archive.name
        with zipfile.ZipFile(candidate, 'w', compression=zipfile.ZIP_DEFLATED, compresslevel=6) as z:
            for name, path in files.items():
                data = path.read_bytes()
                # Existing Windows checkouts can retain CRLF even after attributes
                # change. Canonicalize only the curated textual runtime assets.
                if path.suffix.lower() in {'.json', '.txt', '.svg'}:
                    data = data.replace(b'\r\n', b'\n')
                info = zipfile.ZipInfo(name, date_time=(2020, 1, 1, 0, 0, 0))
                info.create_system = 3
                info.compress_type = zipfile.ZIP_DEFLATED
                info.external_attr = (stat.S_IFREG | 0o644) << 16
                z.writestr(info, data)
                entries.append({'path': name, 'size': len(data),
                                'sha256': hashlib.sha256(data).hexdigest()})
        verify_archive(candidate)
        digest = hashlib.sha256(candidate.read_bytes()).hexdigest()
        revision = subprocess.run(['git', '-C', str(root), 'rev-parse', 'HEAD'],
                                  capture_output=True, text=True, check=False)
        manifest = {'version': version, 'nexus': CONFIG, 'archive': archive.name,
                    'source_commit': revision.stdout.strip() if revision.returncode == 0 else None,
                    'sha256': digest, 'files': entries}
        candidate.replace(archive)
        manifest_path.write_text(json.dumps(manifest, indent=2) + '\n', encoding='utf-8')
    return archive, manifest


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--version', required=True)
    parser.add_argument('--root', type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument('--output', type=Path, default=Path('build/releases'))
    args = parser.parse_args()
    try:
        archive, manifest = package(args.root, args.version, args.output)
    except (ValueError, OSError, zipfile.BadZipFile) as exc:
        parser.exit(1, str(exc) + '\n')
    print(json.dumps({'archive': str(archive), 'version': args.version,
                      'sha256': manifest['sha256'], 'files': len(manifest['files'])}))
