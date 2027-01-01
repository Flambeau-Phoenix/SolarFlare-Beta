"""Verify Nexus release metadata and update the mod page's release summary."""
import argparse
import html
import json
import os
from pathlib import Path
import re
import urllib.error
import urllib.request

from package_release import CONFIG, release_description, validate_version


LATEST_UPDATE = re.compile(r'\[quote\]\[b\]Latest update: SolarFlare [^\]\n]+\[/b\][\s\S]*?\[/quote\]')


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        raise ValueError('API redirect refused')


def request(path, description=None):
    key = os.environ.get('NEXUS_MODS_API_KEY')
    if not key:
        raise ValueError('NEXUS_MODS_API_KEY is required')
    headers = {'apikey': key, 'Accept': 'application/json'}
    data = None
    if description is not None:
        headers['Content-Type'] = 'application/json'
        data = json.dumps({'description': description}).encode('utf-8')
    req = urllib.request.Request('https://api.nexusmods.com/v3' + path, data=data,
                                 headers=headers, method='GET' if data is None else 'PATCH')
    try:
        with urllib.request.build_opener(NoRedirect()).open(req, timeout=30) as response:
            if data is None:
                return json.load(response)['data']
            if response.status != 204:
                raise ValueError('Unexpected Nexus description update status')
    except urllib.error.HTTPError as exc:
        raise ValueError('Nexus HTTP ' + str(exc.code) + '; inspect before retrying') from None


def get(path):
    return request(path)


def editor_description(description):
    if '\n<br />' in description:
        return html.unescape(description.replace('\n<br />', '\n'))
    return description


def update_description(version, notes, fetch=get, patch=request):
    summary = release_description(notes, version)
    mod_path = '/games/' + CONFIG['game'] + '/mods/' + CONFIG['website_mod_id']
    mod = fetch(mod_path)
    if str(mod['id']) != CONFIG['global_mod_id'] or mod['version'] != version:
        raise ValueError('Nexus mod identity or current version differs from this release')
    current = editor_description(mod['description'] or '')
    if len(list(LATEST_UPDATE.finditer(current))) != 1:
        raise ValueError('Expected exactly one Latest update quote in the Nexus description')
    url = f'https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/{version}'
    block = (f'[quote][b]Latest update: SolarFlare {version}[/b]\n{summary}\n'
             f'[url={url}]Full {version} release notes[/url][/quote]')
    updated = LATEST_UPDATE.sub(lambda _: block, current)
    if updated != current:
        patch('/mods/' + CONFIG['global_mod_id'], description=updated)
    published = editor_description(fetch(mod_path)['description'] or '')
    if published.strip() != updated.strip():
        raise ValueError('Nexus description readback differs from the expected page')


def preflight(version, fetch=get):
    validate_version(version)
    mod = fetch('/games/' + CONFIG['game'] + '/mods/' + CONFIG['website_mod_id'])
    if str(mod['id']) != CONFIG['global_mod_id']:
        raise ValueError('Unexpected Nexus mod identity')
    files = fetch('/mods/' + CONFIG['global_mod_id'] + '/files')['mod_files']
    if not any(str(f['id']) == CONFIG['file_id'] and f['name'] == CONFIG['display_name'] for f in files):
        raise ValueError('Stable Nexus file ID/name not found; never create a replacement group')
    versions = fetch('/mod-files/' + CONFIG['file_id'] + '/versions')['versions']
    if any(v['version'].casefold() == version.casefold() for v in versions):
        raise ValueError('Version already published; inspect it rather than retrying an upload')


def verify(version, version_id, fetch=get):
    validate_version(version)
    if not version_id.isdigit():
        raise ValueError('Missing/invalid version ID; inspect Nexus before retrying')
    actual = fetch('/mod-file-versions/' + version_id)
    expected = {'version': version, 'name': CONFIG['display_name'], 'category': CONFIG['category']}
    if str(actual['file']['id']) != CONFIG['file_id']:
        raise ValueError('Published version belongs to the wrong update group')
    for field, value in expected.items():
        if actual[field] != value:
            raise ValueError('Published metadata differs: ' + field)
    if not actual['supports_mod_managers']:
        raise ValueError('Mod manager downloads are disabled')
    if not actual['is_primary']:
        raise ValueError('New Main release is not the primary manager download')
    return {k: actual[k] for k in ('id', 'name', 'version', 'category')}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('mode', choices=['preflight', 'verify', 'update-description'])
    parser.add_argument('--version', required=True)
    parser.add_argument('--version-id', default='')
    args = parser.parse_args()
    try:
        if args.mode == 'preflight':
            preflight(args.version)
            print('Verified SolarFlare target and unused release version')
        elif args.mode == 'verify':
            print(json.dumps(verify(args.version, args.version_id)))
        else:
            version = validate_version(args.version)
            notes = Path(__file__).resolve().parent.parent / 'release-notes' / (version + '.md')
            update_description(version, notes)
            print('Verified the Nexus mod page description for ' + version)
    except (ValueError, OSError, KeyError) as exc:
        parser.exit(1, str(exc) + '\n')
