from pathlib import Path
import sys
import unittest
from unittest.mock import Mock

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
from mirror_forgejo_release import Forgejo, mirror


class ForgejoMirrorTests(unittest.TestCase):
    def test_existing_wrong_tag_is_rejected(self):
        server = Forgejo("https://forgejo.test", "owner/repo", "fixture")
        server.api = Mock(return_value={"commit": {"sha": "other"}})
        with self.assertRaisesRegex(ValueError, "different commit"):
            server.ensure_tag("v8.0", "reviewed")

    def test_draft_checks_assets_before_publishing(self):
        server = Mock()
        server.api.side_effect = [None, {"id": 1, "draft": True}, [{"name": "release.zip"}], {"draft": False}]
        server.upload.return_value = {"name": "release.manifest.json"}
        mirror(server, "v8.0", {"name": "Release", "body": "", "prerelease": False},
               "reviewed", {"release.zip": b"archive", "release.manifest.json": b"manifest"})
        server.upload.assert_called_once_with(1, "release.manifest.json", b"manifest")
        self.assertEqual(2, server.verify_attachment.call_count)
        server.api.assert_called_with("/releases/1", method="PATCH", data={"draft": False})

    def test_failed_asset_verification_keeps_draft(self):
        server = Mock()
        server.api.side_effect = [{"id": 1, "draft": True}, [{"name": "release.zip"}]]
        server.verify_attachment.side_effect = ValueError("different bytes")
        with self.assertRaisesRegex(ValueError, "different bytes"):
            mirror(server, "v8.0", {}, "reviewed", {"release.zip": b"archive"})
        self.assertEqual(2, server.api.call_count)
        server.upload.assert_not_called()
