from pathlib import Path
import sys
import tempfile
import unittest
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'tools'))
import package_release as pack
import check_nexus_release as nexus


class ReleaseNotesTests(unittest.TestCase):
    def test_published_notes_supply_the_summary_to_vortex(self):
        notes_dir = Path(__file__).resolve().parents[2] / 'release-notes'
        for notes in sorted(notes_dir.glob('v*.md')):
            with self.subTest(version=notes.stem):
                summary = pack.release_description(notes, notes.stem)
                self.assertLessEqual(len(summary), 255)
                self.assertNotIn('[GitHub]', summary)
        summary = pack.release_description(notes_dir / 'v7.6b.md', 'v7.6b')
        self.assertTrue(summary.startswith('This update fixes Chaincast cooldown reporting'))

    def test_plain_first_line_is_no_longer_valid_release_notes(self):
        with tempfile.TemporaryDirectory() as temp:
            notes = Path(temp) / 'v7.6b.md'
            notes.write_text('This update has no release header or links.', encoding='utf-8')
            with self.assertRaisesRegex(ValueError, 'Start release notes'):
                pack.release_description(notes, 'v7.6b')


class PackagingTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.stage = self.root / 'SolarFlare_Mod_Install'
        for name in pack.REQUIRED | pack.BUNDLED_IMAGES | {pack.MOD + 'assets/icons/test.json'}:
            path = self.stage / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(b'fixture')
        (self.root / 'solarflare.hl').write_bytes(b'fixture')
        for helper in ('sfcanvas', 'sfcursor', 'sfimgui'):
            path = self.root / 'SF Helpers - HLX Plugins' / helper / (helper + '.hdll')
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(b'fixture')

        for font in ('NotoSans-Regular.ttf', 'NotoSansCJKsc-Regular.otf'):
            path = self.root / 'SF Helpers - HLX Plugins' / 'sfimgui' / 'fonts' / font
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(b'fixture')

    def test_mismatched_cjk_font_blocks_package(self):
        (self.stage / (pack.PLUGINS + 'sfimgui/fonts/NotoSansCJKsc-Regular.otf')).write_bytes(b'old')
        with self.assertRaisesRegex(ValueError, 'differs'):
            pack.package(self.root, 'v7.6b', self.root / 'out')

    def test_repeatable_archive_omits_legacy_metadata(self):
        (self.stage / 'mod.file').write_text('version=old')
        (self.stage / pack.RETIRED_CAST_CACHE).parent.mkdir(parents=True, exist_ok=True)
        (self.stage / pack.RETIRED_CAST_CACHE).write_text('{"obsolete":true}')
        a, manifest = pack.package(self.root, 'v7.6b', self.root / 'one')
        b, _ = pack.package(self.root, 'v7.6b', self.root / 'two')
        self.assertEqual(a.read_bytes(), b.read_bytes())
        with zipfile.ZipFile(a) as archive:
            self.assertNotIn('mod.file', archive.namelist())
            self.assertNotIn(pack.RETIRED_CAST_CACHE, archive.namelist())
        self.assertEqual(manifest['nexus']['file_id'], '8309172')

    def test_missing_helper_blocks_package(self):
        (self.stage / (pack.PLUGINS + 'sfcursor/sfcursor.hdll')).unlink()
        with self.assertRaisesRegex(ValueError, 'Missing release files'):
            pack.package(self.root, 'v7.6b', self.root / 'out')

    def test_windows_and_linux_asset_newlines_produce_identical_zip(self):
        asset = self.stage / (pack.MOD + 'assets/icons/test.json')
        asset.write_bytes(b'{\r\n}\r\n')
        windows, _ = pack.package(self.root, 'v7.6b', self.root / 'windows')
        asset.write_bytes(b'{\n}\n')
        linux, _ = pack.package(self.root, 'v7.6b', self.root / 'linux')
        self.assertEqual(windows.read_bytes(), linux.read_bytes())

    def test_mismatched_helper_blocks_package(self):
        (self.stage / (pack.PLUGINS + 'sfimgui/sfimgui.hdll')).write_bytes(b'old')
        with self.assertRaisesRegex(ValueError, 'differs'):
            pack.package(self.root, 'v7.6b', self.root / 'out')

    def test_player_settings_block_package(self):
        (self.stage / (pack.MOD + 'solarflare.json')).write_text('{}')
        with self.assertRaisesRegex(ValueError, 'forbidden'):
            pack.package(self.root, 'v7.6b', self.root / 'out')

    def test_unlisted_custom_image_blocks_package(self):
        (self.stage / (pack.MOD + 'custom_images/private.png')).write_bytes(b'player image')
        with self.assertRaisesRegex(ValueError, 'forbidden'):
            pack.package(self.root, 'v7.6b', self.root / 'out')

    def test_missing_bundled_image_blocks_package(self):
        (self.stage / next(iter(pack.BUNDLED_IMAGES))).unlink()
        with self.assertRaisesRegex(ValueError, 'Missing release files'):
            pack.package(self.root, 'v7.6b', self.root / 'out')

    def test_unsafe_paths_and_windows_collisions(self):
        for extra in ['../mod.file', pack.MOD + 'assets/../solarflare.json',
                      'C:/settings.json', 'HLX/MODS/SOLARFLARE/SOLARFLARE.HL']:
            with self.subTest(extra=extra), self.assertRaises(ValueError):
                pack.check_names(list(pack.REQUIRED) + [extra])

    def test_archive_validator_rejects_retired_runtime_cache(self):
        with self.assertRaisesRegex(ValueError, 'Retired runtime cache'):
            pack.check_names(list(pack.REQUIRED | pack.BUNDLED_IMAGES) + [pack.RETIRED_CAST_CACHE])

    def test_invalid_version_and_existing_output(self):
        with self.assertRaises(ValueError):
            pack.package(self.root, '../../v7.6b', self.root / 'out')
        pack.package(self.root, 'v7.6b', self.root / 'out')
        with self.assertRaisesRegex(ValueError, 'already exists'):
            pack.package(self.root, 'v7.6b', self.root / 'out')


class NexusTests(unittest.TestCase):
    def fetch(self, path):
        if path.startswith('/games/'):
            return {'id': pack.CONFIG['global_mod_id']}
        if path.endswith('/files'):
            return {'mod_files': [{'id': '8309172', 'name': 'SolarFlare'}]}
        if path.endswith('/versions'):
            return {'versions': [{'version': 'v7.5b'}]}
        return {'id': '123', 'file': {'id': '8309172'}, 'name': 'SolarFlare',
                'version': 'v7.6b', 'category': 'main', 'supports_mod_managers': True,
                'is_primary': True}

    def test_duplicate_version_rejected(self):
        with self.assertRaisesRegex(ValueError, 'already published'):
            nexus.preflight('v7.5b', self.fetch)
        nexus.preflight('v7.6b', self.fetch)

    def test_wrong_group_rejected_before_upload(self):
        def fetch(path):
            data = self.fetch(path)
            if path.endswith('/files'):
                data['mod_files'][0]['id'] = '999'
            return data
        with self.assertRaisesRegex(ValueError, 'never create'):
            nexus.preflight('v7.6b', fetch)

    def test_verify_rejects_wrong_publication(self):
        self.assertEqual(nexus.verify('v7.6b', '123', self.fetch)['name'], 'SolarFlare')
        for field, value in [('name', 'SolarFlare v6'), ('category', 'optional'),
                             ('version', 'v7.5b'), ('supports_mod_managers', False),
                             ('is_primary', False),
                             ('file', {'id': '999'})]:
            def fetch(path):
                data = self.fetch(path)
                data[field] = value
                return data
            with self.subTest(field=field), self.assertRaises(ValueError):
                nexus.verify('v7.6b', '123', fetch)

    def test_update_description_preserves_page_and_can_be_retried(self):
        version = 'v8.1b'
        notes = Path(__file__).resolve().parents[2] / 'release-notes' / (version + '.md')
        mod = {'id': pack.CONFIG['global_mod_id'], 'version': version,
               'description': 'Features &amp; setup\n<br />[quote][b]Latest update: SolarFlare v7.6b[/b]'
                              '\n<br />Old summary[/quote]\n<br />Installation instructions'}
        writes = []

        def patch(path, description):
            self.assertEqual(path, '/mods/' + pack.CONFIG['global_mod_id'])
            writes.append(description)
            mod['description'] = description

        nexus.update_description(version, notes, lambda _: mod, patch)
        nexus.update_description(version, notes, lambda _: mod, patch)
        self.assertEqual(len(writes), 1)
        self.assertTrue(writes[0].startswith('Features & setup\n'))
        self.assertTrue(writes[0].endswith('\nInstallation instructions'))
        self.assertIn('Latest update: SolarFlare v8.1b', writes[0])
        self.assertIn('/releases/tag/v8.1b', writes[0])

        mod['description'] = 'Installation instructions'
        with self.assertRaisesRegex(ValueError, 'exactly one Latest update'):
            nexus.update_description(version, notes, lambda _: mod, patch)
        self.assertEqual(len(writes), 1)


if __name__ == '__main__':
    unittest.main()
