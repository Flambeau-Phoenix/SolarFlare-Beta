"""Mirror the published, verified GitHub release onto Forgejo."""
import argparse
from hashlib import sha256
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
from urllib.error import HTTPError
from urllib.parse import quote, urlencode, urlsplit
from urllib.request import Request, urlopen
from uuid import uuid4

from package_release import validate_version, verify_archive

GITHUB_REPO = 'Flambeau-Phoenix/SolarFlare-Beta'


def fetch(url, *, method='GET', body=None, token=None, optional=False, content_type='application/json'):
    request = Request(url, data=body, method=method, headers={
        'User-Agent': 'SolarFlare-release-mirror', 'Content-Type': content_type,
    })
    if token:
        request.add_unredirected_header('Authorization', 'token ' + token)
    try:
        with urlopen(request, timeout=120) as response:
            return response.read()
    except HTTPError as exc:
        if optional and exc.code == 404:
            return None
        raise ValueError(f'{method} {urlsplit(url).path} returned HTTP {exc.code}') from None


def github_artifacts(version):
    release = json.loads(fetch(f'https://api.github.com/repos/{GITHUB_REPO}/releases/tags/{version}'))
    if release['tag_name'] != version or release['draft']:
        raise ValueError('Publish the reviewed GitHub release before mirroring')
    archive_name = f'SolarFlare_{version}.zip'
    manifest_name = f'SolarFlare_{version}.manifest.json'
    files = {name: fetch(f'https://github.com/{GITHUB_REPO}/releases/download/{version}/{name}')
             for name in (archive_name, manifest_name)}
    manifest = json.loads(files[manifest_name])
    tag = 'refs/tags/' + version
    output = subprocess.check_output(['git', 'ls-remote', f'https://github.com/{GITHUB_REPO}.git', tag, tag + '^{}'], text=True)
    tags = {ref: commit for commit, ref in (line.split() for line in output.splitlines())}
    commit = tags.get(tag + '^{}', tags.get(tag))
    if commit is None or manifest['version'] != version or manifest['source_commit'] != commit:
        raise ValueError('The release manifest does not match the GitHub tag')
    archive = files[archive_name]
    if sha256(archive).hexdigest() != manifest['sha256']:
        raise ValueError('The ZIP does not match the release manifest')
    with tempfile.TemporaryDirectory(prefix='solarflare-forgejo-') as temporary:
        path = Path(temporary, archive_name)
        path.write_bytes(archive)
        verify_archive(path)
    return release, commit, files


class Forgejo:
    def __init__(self, server, repo, token):
        self.server = server.rstrip('/')
        if urlsplit(self.server).scheme not in ('http', 'https') or not re.fullmatch(r'[\w.-]+/[\w.-]+', repo):
            raise ValueError('Use a Forgejo server URL and an owner/repository pair')
        self.repo = repo
        self.endpoint = self.server + '/api/v1/repos/' + repo
        self.token = token

    def api(self, path, *, method='GET', data=None, optional=False):
        body = None if data is None else json.dumps(data).encode()
        response = fetch(self.endpoint + path, method=method, body=body, token=self.token, optional=optional)
        return None if response is None else json.loads(response)

    def ensure_tag(self, version, commit):
        tag = self.api('/tags/' + quote(version, safe=''), optional=True)
        if tag is None:
            if self.api('/git/commits/' + commit)['sha'] != commit:
                raise ValueError('Sync the reviewed commit to Forgejo first')
            tag = self.api('/tags', method='POST', data={'tag_name': version, 'target': commit})
        if tag['commit']['sha'] != commit:
            raise ValueError('Forgejo already has this tag on a different commit')

    def verify_attachment(self, asset, name, expected):
        path = urlsplit(asset['browser_download_url']).path
        if not path.startswith('/' + self.repo + '/releases/download/'):
            raise ValueError('Unexpected Forgejo download path for ' + name)
        if asset['size'] != len(expected) or fetch(self.server + path, token=self.token) != expected:
            raise ValueError('Forgejo already has different bytes for ' + name)

    def upload(self, release_id, name, data):
        boundary = uuid4().hex
        header = (f'--{boundary}\r\nContent-Disposition: form-data; name="attachment"; filename="{name}"\r\n'
                  'Content-Type: application/octet-stream\r\n\r\n').encode()
        body = header + data + f'\r\n--{boundary}--\r\n'.encode()
        path = f'/releases/{release_id}/assets?' + urlencode({'name': name})
        return json.loads(fetch(self.endpoint + path, method='POST', token=self.token, body=body,
                                content_type=f'multipart/form-data; boundary={boundary}'))


def mirror(forgejo, version, upstream, commit, files):
    forgejo.ensure_tag(version, commit)
    release = forgejo.api('/releases/tags/' + quote(version, safe=''), optional=True)
    if release is None:
        release = forgejo.api('/releases', method='POST', data={
            'tag_name': version, 'target_commitish': commit, 'name': upstream['name'],
            'body': upstream['body'], 'draft': True, 'prerelease': upstream['prerelease'],
        })
    path = f"/releases/{release['id']}"
    assets = {asset['name']: asset for asset in forgejo.api(path + '/assets')}
    for name, content in files.items():
        asset = assets.get(name)
        if asset is None:
            if not release['draft']:
                raise ValueError('The published Forgejo release is missing ' + name)
            asset = forgejo.upload(release['id'], name, content)
        forgejo.verify_attachment(asset, name, content)
    if release['draft'] and forgejo.api(path, method='PATCH', data={'draft': False})['draft']:
        raise ValueError('Forgejo left the verified release in draft')
    print(f'Forgejo release {version} matches the published GitHub ZIP and manifest')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('version', type=validate_version)
    parser.add_argument('--server', default=os.environ.get('GITHUB_SERVER_URL'))
    parser.add_argument('--repository', default=os.environ.get('GITHUB_REPOSITORY'))
    args = parser.parse_args()
    token = os.environ.get('FORGEJO_TOKEN')
    if not token or not args.server or not args.repository:
        parser.error('Forgejo server, repository and FORGEJO_TOKEN are required')
    try:
        release, commit, files = github_artifacts(args.version)
        mirror(Forgejo(args.server, args.repository, token), args.version, release, commit, files)
    except (OSError, ValueError, subprocess.CalledProcessError) as exc:
        parser.exit(1, str(exc) + '\n')


if __name__ == '__main__':
    main()
