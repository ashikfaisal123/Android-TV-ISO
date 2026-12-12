"""Check the release gate with split Android properties and root payloads."""

import runpy
import tempfile
import unittest
from pathlib import Path


checker = Path(__file__).resolve().parents[2] / "tv" / "check-unrooted-system.py"
problems = runpy.run_path(str(checker))["problems"]


class ProductionImagePreflight(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.write("system/build.prop", "ro.build.type=user\n")
        self.write("system/etc/prop.default", "ro.debuggable=0\nro.secure=1\n")

    def write(self, name, content):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content)

    def test_production_properties_split_across_files(self):
        self.assertEqual(problems(self.root), [])

    def test_conflicting_property_rejected_even_when_system_is_secure(self):
        self.write("system/vendor/build.prop", "ro.debuggable=1\nservice.adb.root=1\n")
        findings = problems(self.root)
        self.assertTrue(any("ro.debuggable" in finding for finding in findings))
        self.assertTrue(any("service.adb.root" in finding for finding in findings))

    def test_userdebug_and_root_binaries_on_separate_partitions_rejected(self):
        self.write("system/build.prop", "ro.build.type=userdebug\n")
        self.write("system_ext/bin/su", "fixture")
        self.write("system/etc/tv-apks/magisk.apk", "fixture")
        findings = problems(self.root)
        for expected in ("userdebug", "system_ext/bin/su", "magisk.apk"):
            self.assertTrue(any(expected in finding for finding in findings))

    def test_missing_security_properties_rejected(self):
        self.write("system/etc/prop.default", "")
        self.assertTrue(any("ro.secure" in finding for finding in problems(self.root)))


if __name__ == "__main__":
    unittest.main()
