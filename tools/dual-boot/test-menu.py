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

    original = disk / "original.cfg"
    original.write_text(f"""set timeout=15
set default=lineage-{ids[0]}
menuentry "My existing TV" --id lineage-{ids[0]} {{
    search --no-floppy --set=root --file /AndroidTV/install-{ids[0]}.id
    linux /AndroidTV/kernel pc.src=AndroidTV pc.id={ids[0]} quiet video=1920x1080
    initrd /AndroidTV/initrd.img
}}
submenu "Original recovery" {{
    menuentry "Firmware" {{ fwsetup }}
}}
""")

    def render():
        return subprocess.run(["sh", renderer, disk, original], capture_output=True, text=True)

    for folder, identifier in zip(folders, ids):
        target = disk / folder
        target.mkdir()
        for name in ("kernel", "initrd.img", "system.img"):
            (target / name).write_bytes(b"fixture")
        (target / f"install-{identifier}.id").touch()

    menu = render()
    menu.check_returncode()
    assert menu.stdout.encode().startswith(original.read_bytes())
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
    original.write_text('set theme="$prefix/theme/theme.txt"\n' + original.read_text().replace(
        'submenu "Original recovery"', 'submenu "More boot options" --class arc-more --hotkey=m'
    ))
    themed = render()
    themed.check_returncode()
    assert themed.stdout.index('menuentry "My existing TV"') < themed.stdout.index('menuentry "Android TV (Unrooted)"')
    assert themed.stdout.index('menuentry "Android TV (Unrooted)"') < themed.stdout.index('submenu "More boot options"')
    assert '--class arc-fullscreen --hotkey=u' in themed.stdout
    assert 'set theme="$prefix/theme/theme-dual.txt"' in themed.stdout
    assert '    menuentry "Firmware" { fwsetup }' in themed.stdout
    for name in ("install-" + ids[1] + ".id", "initrd.img", "system.img", "kernel"):
        payload = disk / folders[1] / name
        backup = payload.rename(payload.with_suffix(".bak"))
        failed = render()
        assert failed.returncode and not failed.stdout
        backup.rename(payload)
    marker = disk / folders[1] / f"install-{ids[1]}.id"
    marker.rename(marker.with_name(f"install-{ids[0]}.id"))
    failed = render()
    assert failed.returncode and not failed.stdout
    print("Both pc-init mount plans are separate; all five incomplete or duplicate target cases rejected.")
