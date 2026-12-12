"""Exercise staging and rollback without touching a real disk or EFI system."""

import hashlib
import subprocess
import tempfile
import unittest
from pathlib import Path


tools = Path(__file__).resolve().parent
names = ("kernel", "initrd.img", "system.img")


class ProvisionPayload(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.disk = self.root / "disk"
        self.efi = self.root / "efi"
        self.payload = self.root / "payload"
        self.target = self.disk / "AndroidTV-Unrooted"
        self.efi.mkdir()
        self.payload.mkdir()
        rooted = self.disk / "AndroidTV"
        rooted.mkdir(parents=True)
        for name in names:
            (rooted / name).write_bytes(b"original")
            (self.payload / name).write_bytes(name.encode())
        (rooted / "install-a000000000000001.id").touch()
        checksums = "".join(
            f"{hashlib.sha256((self.payload / name).read_bytes()).hexdigest()}  {name}\n"
            for name in names
        )
        (self.payload / "SHA256SUMS").write_text(checksums)
        self.original = b"set timeout=15\nmenuentry Rooted { echo rooted; }\n"
        self.menu = self.efi / "grub.cfg"
        self.menu.write_bytes(self.original)

    def provision(self):
        return subprocess.run(
            ["sh", tools / "provision-payload.sh", self.payload, self.disk, self.efi,
             tools / "installed-menu.sh"],
            capture_output=True,
            text=True,
        )

    def test_adds_separate_images_and_preserves_original_menu(self):
        result = self.provision()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.efi / "grub.cfg.before-unrooted").read_bytes(), self.original)
        self.assertTrue(self.menu.read_bytes().startswith(self.original))
        self.assertIn(b"androidboot.selinux=enforcing", self.menu.read_bytes())
        for name in names:
            self.assertEqual((self.target / name).read_bytes(), name.encode())
            self.assertEqual((self.disk / "AndroidTV" / name).read_bytes(), b"original")
        self.assertNotEqual(self.provision().returncode, 0)

    def test_bad_checksum_leaves_original_installation_untouched(self):
        (self.payload / "system.img").write_bytes(b"changed")
        self.assertNotEqual(self.provision().returncode, 0)
        self.assertFalse(self.target.exists())
        self.assertFalse(list(self.disk.glob(".arc-unrooted.*")))
        self.assertEqual(self.menu.read_bytes(), self.original)
        self.assertFalse((self.efi / "grub.cfg.before-unrooted").exists())


if __name__ == "__main__":
    unittest.main()
