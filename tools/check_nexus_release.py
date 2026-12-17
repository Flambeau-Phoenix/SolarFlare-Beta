"""Read-only preflight/readback; publication uses the official Nexus action."""
import argparse
import json
import os
import urllib.error
import urllib.request

from package_release import CONFIG, validate_version


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        raise ValueError('API redirect refused')


def get(path):
    key = os.environ.get('NEXUS_MODS_API_KEY')
    if not key:
        raise ValueError('NEXUS_MODS_API_KEY is required')
    request = urllib.request.Request('https://api.nexusmods.com/v3' + path,
                                     headers={'apikey': key, 'Accept': 'application/json'})
    try:
        with urllib.request.build_opener(NoRedirect()).open(request, timeout=30) as response:
            return json.load(response)['data']
    except urllib.error.HTTPError as exc:
        raise ValueError('Nexus HTTP ' + str(exc.code) + '; inspect before retrying') from None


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
    parser.add_argument('mode', choices=['preflight', 'verify'])
    parser.add_argument('--version', required=True)
    parser.add_argument('--version-id', default='')
    args = parser.parse_args()
    try:
        if args.mode == 'preflight':
            preflight(args.version)
            print('Verified SolarFlare target and unused release version')
        else:
            print(json.dumps(verify(args.version, args.version_id)))
    except (ValueError, OSError, KeyError) as exc:
        parser.exit(1, str(exc) + '\n')
