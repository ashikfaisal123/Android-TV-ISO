"""Exercise the generated GRUB targets against the upstream pc-init mount planner."""
import subprocess
import sys
import tempfile
from pathlib import Path

planner = Path(sys.argv[1]).resolve()
renderer = Path(__file__).with_name("installed-menu.sh")
folders = ("AndroidTV", "AndroidTV-Unrooted")
ids = ("a000000000000001", "b000000000000002")

with tempfile.TemporaryDirectory() as tmp:
    disk = Path(tmp)

    def render():
        return subprocess.run(["sh", renderer, disk], capture_output=True, text=True)

    for folder, identifier in zip(folders, ids):
        target = disk / folder
        target.mkdir()
        for name in ("kernel", "initrd.img", "system.img"):
            (target / name).write_bytes(b"fixture")
        (target / f"install-{identifier}.id").touch()

    menu = render()
    menu.check_returncode()
    kernels = [line.split(maxsplit=2) for line in menu.stdout.splitlines() if line.strip().startswith("linux ")]
    assert len(kernels) == 2
    for (command, kernel, args), folder in zip(kernels, folders):
        assert kernel == f"/{folder}/kernel"
        plan = subprocess.check_output([planner, "--plan", disk, args], text=True)
        paths = dict(line.split("=", 1) for line in plan.splitlines())
        assert paths["system"] == f"{folder}/system.img"
        assert paths["data"] == f"{folder}/userdata"
        assert paths["metadata"] == f"{folder}/metadata"
    assert "androidboot.selinux=enforcing" in kernels[1][2].split()
    assert "androidboot.selinux=permissive" not in kernels[1][2].split()
    for name in ("install-" + ids[1] + ".id", "initrd.img", "system.img", "kernel"):
        original = disk / folders[1] / name
        backup = original.rename(original.with_suffix(".bak"))
        failed = render()
        assert failed.returncode and not failed.stdout
        backup.rename(original)
    marker = disk / folders[1] / f"install-{ids[1]}.id"
    marker.rename(marker.with_name(f"install-{ids[0]}.id"))
    failed = render()
    assert failed.returncode and not failed.stdout
    print("Both pc-init mount plans are separate; all five incomplete or duplicate target cases rejected.")
