"""GLB files must pass the same ledger checks as existing asset formats."""
import contextlib
import importlib.util
import io
import json
from pathlib import Path
import tempfile
import unittest


spec = importlib.util.spec_from_file_location(
    "manifest_guard", Path(__file__).resolve().parents[1] / "tools/manifest_guard.py"
)
guard = importlib.util.module_from_spec(spec)
spec.loader.exec_module(guard)


class GlbManifestTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.asset = self.root / "project/assets/models/hero.glb"
        self.asset.parent.mkdir(parents=True)
        self.asset.write_bytes(b"fixture: ledger checks do not parse GLB geometry")
        source = self.root / "assets_src/hero.glb"
        source.parent.mkdir()
        source.write_bytes(self.asset.read_bytes())
        (self.root / "docs").mkdir()
        self.entry = {
            "path": "project/assets/models/hero.glb",
            "source_path": "assets_src/hero.glb",
            "sha256": guard.sha256_file(str(self.asset)),
            "license": "Fixture license",
        }

    def verify(self, entries):
        (self.root / "docs/asset-manifest.json").write_text(
            json.dumps({"assets": entries}), encoding="utf-8"
        )
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            return guard.verify_manifest(str(self.root))

    def test_unregistered_glb_is_rejected(self):
        self.assertEqual(self.verify([]), 1)

    def test_registered_glb_is_accepted(self):
        self.assertEqual(self.verify([self.entry]), 0)

    def test_modified_glb_is_rejected(self):
        self.asset.write_bytes(b"modified model")
        self.assertEqual(self.verify([self.entry]), 1)

    def test_missing_source_is_rejected(self):
        (self.root / self.entry["source_path"]).unlink()
        self.assertEqual(self.verify([self.entry]), 1)


if __name__ == "__main__":
    unittest.main()
