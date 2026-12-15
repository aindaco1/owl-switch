"""Test the CI toolchain policy with real arm64 Mach-O deployment targets."""
import os
from pathlib import Path
import plistlib
import subprocess
import sys
import tempfile
import unittest

SCRIPTS = Path(__file__).resolve().parents[1] / "scripts"
sys.path.insert(0, str(SCRIPTS))
from macos_ci_toolchain import latest_xcode, TARGET


class MacosToolchainTest(unittest.TestCase):
    def test_selects_latest_stable_27_numerically(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for name in ("26.3", "27.2_beta", "28.0", "27.3_rc"):
                (root / f"Xcode_{name}.app/Contents/Developer").mkdir(parents=True)
            with self.assertRaises(ValueError):
                latest_xcode(root)
            for name in ("27", "27.9", "27.10.1", "27.10"):
                (root / f"Xcode_{name}.app/Contents/Developer").mkdir(parents=True)
            self.assertEqual(latest_xcode(root), root / "Xcode_27.10.1.app/Contents/Developer")

    def test_verifies_app_and_nested_helper(self):
        with tempfile.TemporaryDirectory() as tmp:
            app = Path(tmp) / "Test App.app"
            contents = app / "Contents"
            (contents / "Frameworks").mkdir(parents=True)
            (contents / "MacOS").mkdir()
            helper = contents / "Resources/bin/helper"
            helper.parent.mkdir(parents=True)
            info = contents / "Info.plist"
            info.write_bytes(plistlib.dumps({"LSMinimumSystemVersion": TARGET}))

            def build(path, minimum):
                subprocess.run(["clang", "-arch", "arm64", f"-mmacosx-version-min={minimum}",
                                "-x", "c", "-", "-o", str(path)],
                               input="int main(void){return 0;}", text=True, check=True)

            def verify():
                return subprocess.run([str(SCRIPTS / "macos_verify_bundle.zsh"), str(app)],
                                      env={**os.environ, "OWL_MACOS_TARGET": TARGET},
                                      text=True, capture_output=True)

            build(contents / "MacOS/Test", TARGET)
            build(helper, "15.0")
            result = verify()
            self.assertEqual(result.returncode, 0, result.stderr)
            build(helper, "27.0")
            result = verify()
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("helper requires macOS 27.0", result.stderr)
            info.write_bytes(plistlib.dumps({"LSMinimumSystemVersion": "27.0"}))
            self.assertIn("LSMinimumSystemVersion", verify().stderr)


if __name__ == "__main__":
    unittest.main()
