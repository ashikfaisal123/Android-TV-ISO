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
        self.write_build_properties()
        self.write("system/etc/prop.default", "ro.debuggable=0\nro.secure=1\n")

    def write(self, name, content):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content)

    def write_build_properties(self, build_type="user", release="17", sdk="37"):
        self.write(
            "system/build.prop",
            f"ro.build.type={build_type}\nro.build.version.release={release}\n"
            f"ro.build.version.sdk={sdk}\n",
        )

    def test_production_properties_split_across_files(self):
        self.assertEqual(problems(self.root), [])

    def test_conflicting_property_rejected_even_when_system_is_secure(self):
        self.write("system/vendor/build.prop", "ro.debuggable=1\nservice.adb.root=1\n")
        findings = problems(self.root)
        self.assertTrue(any("ro.debuggable" in finding for finding in findings))
        self.assertTrue(any("service.adb.root" in finding for finding in findings))

    def test_userdebug_and_root_binaries_on_separate_partitions_rejected(self):
        self.write_build_properties(build_type="userdebug")
        self.write("system_ext/bin/su", "fixture")
        self.write("system/etc/tv-apks/magisk.apk", "fixture")
        findings = problems(self.root)
        for expected in ("userdebug", "system_ext/bin/su", "magisk.apk"):
            self.assertTrue(any(expected in finding for finding in findings))

    def test_missing_security_properties_rejected(self):
        self.write("system/etc/prop.default", "")
        self.assertTrue(any("ro.secure" in finding for finding in problems(self.root)))

    def test_android_16_production_image_rejected(self):
        self.write_build_properties(release="16", sdk="36")
        findings = problems(self.root)
        self.assertTrue(any("ro.build.version.release" in finding for finding in findings))
        self.assertTrue(any("ro.build.version.sdk" in finding for finding in findings))

    def test_missing_or_conflicting_version_rejected(self):
        self.write("system/build.prop", "ro.build.type=user\nro.build.version.sdk=37\n")
        self.write("system/vendor/build.prop", "ro.build.version.sdk=36\n")
        findings = problems(self.root)
        self.assertTrue(any("ro.build.version.release" in finding for finding in findings))
        self.assertTrue(any("ro.build.version.sdk" in finding for finding in findings))

    def test_root_helpers_rejected_on_a_user_image(self):
        for helper in ("adb_root", "pcroot/pcroot-client"):
            self.write(f"system/system_ext/bin/{helper}", "fixture")
        findings = problems(self.root)
        for helper in ("adb_root", "pcroot-client"):
            self.assertTrue(any(helper in finding for finding in findings))


if __name__ == "__main__":
    unittest.main()
