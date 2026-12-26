"""Boot the actual theme in GRUB with inert fixture entries, independent of Android."""
from pathlib import Path
import shutil
import socket
import struct
import subprocess
import tempfile
import time
import zlib

repo = Path(__file__).resolve().parents[1]
theme = repo / "tv/mini-pc/grub"
output = repo / "theme-evidence"
output.mkdir(exist_ok=True)

def png(path, width, height, pixels):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    stride = width * 3
    scan = b"".join(b"\x00" + pixels[i:i+stride] for i in range(0, len(pixels), stride))
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(scan, 6)) + chunk(b"IEND", b""))

def config(dual):
    theme_file = "theme-dual.txt" if dual else "theme.txt"
    entries = ['menuentry "Android TV" --class arc-tv --hotkey=t { sleep --interruptible 60; }']
    if dual:
        entries.append('menuentry "Android TV (Unrooted)" --class arc-fullscreen --hotkey=u { sleep --interruptible 60; }')
    entries.append('''submenu "More boot options" --class arc-more --hotkey=m {
    set timeout=-1
    set default=0
    set theme=/boot/grub/arc-theme/recovery-theme.txt
    export theme
    menuentry "Original text boot menu" { sleep --interruptible 60; }
    menuentry "Android TV - Safe graphics" { sleep --interruptible 60; }
    menuentry "Android TV - Previous system" { sleep --interruptible 60; }
    menuentry "UEFI firmware settings" { sleep --interruptible 60; }
}''')
    return f'''set timeout_style=menu
set timeout=15
set default=0
insmod all_video
insmod png
insmod gfxmenu
insmod gfxterm
loadfont /boot/grub/arc-theme/unicode.pf2
loadfont /boot/grub/arc-theme/icon-only.pf2
set gfxmode=1280x720,1024x768,auto
set gfxterm_font="Unifont Regular 16"
terminal_output gfxterm
set theme=/boot/grub/arc-theme/{theme_file}
export theme
''' + "\n".join(entries) + "\n"

def read_frame(ppm):
    try:
        with ppm.open("rb") as stream:
            if stream.readline().strip() != b"P6":
                return None
            w, h = map(int, stream.readline().split())
            if stream.readline().strip() != b"255":
                return None
            data = stream.read()
            return (w, h, data) if len(data) == w*h*3 else None
    except (FileNotFoundError, ValueError):
        return None

def matches(frame, offset, color, count):
    if not frame:
        return False
    w, h, pixels = frame
    if w < 640 or h < 400:
        return False
    x, y = w//2, h//2 + offset
    return sum(all(abs(a-b) <= 4 for a,b in zip(pixels[(row*w+col)*3:(row*w+col)*3+3], color))
               for row in range(y-2, y+3) for col in range(x-68, x+68)) >= count

for dual in (False, True):
    kind = "dual" if dual else "single"
    with tempfile.TemporaryDirectory(prefix="arc-grub-") as t:
        root = Path(t)
        boot = root / "iso/boot/grub"
        staged = boot / "arc-theme"
        staged.mkdir(parents=True)
        for name in ("theme.txt", "recovery-theme.txt", "unicode.pf2", "icon-only.pf2"):
            shutil.copy2(theme / name, staged / name)
        for asset in theme.glob("*.png"):
            shutil.copy2(asset, staged / asset.name)
        shutil.copytree(theme / "icons", staged / "icons")
        (staged / "theme-dual.txt").write_text((theme / "theme.txt").read_text()
            .replace("top = 50%-89", "top = 50%-176")
            .replace("height = 178", "height = 272")
            .replace("help-panel.png", "help-panel-dual.png"))
        (boot / "grub.cfg").write_text(config(dual))
        iso = root / "test.iso"
        subprocess.run(["grub-mkrescue", "-o", str(iso), str(root / "iso")], check=True)
        mon, ppm = root / "monitor.sock", root / "frame.ppm"
        proc = subprocess.Popen(["qemu-system-x86_64", "-m", "512", "-display", "none",
            "-vga", "std", "-nic", "none", "-boot", "d", "-cdrom", str(iso),
            "-monitor", f"unix:{mon},server=on,wait=off"])
        try:
            for _ in range(100):
                if mon.exists():
                    break
                time.sleep(.1)
            with socket.socket(socket.AF_UNIX) as s:
                s.settimeout(5)
                s.connect(str(mon))
                s.recv(4096)
                def command(text):
                    s.sendall((text + "\n").encode())
                    time.sleep(.15)
                    s.recv(65536)
                def capture(label, offset, color, minimum):
                    for _ in range(100):
                        ppm.unlink(missing_ok=True)
                        command(f"screendump {ppm}")
                        frame = read_frame(ppm)
                        if matches(frame, offset, color, minimum):
                            w, h, pixels = frame
                            help_y = h//2 + (150 if label == "boot-menu" else 165)
                            bright = sum(min(pixels[(row*w+col)*3:(row*w+col)*3+3]) >= 190
                                         for row in range(help_y+8, help_y+29)
                                         for col in range(w//2-365, w//2+365))
                            if bright < 180:
                                raise RuntimeError(f"{kind} {label}: shortcut text is not visible")
                            png(output / f"{kind}-{label}.png", *frame)
                            print(f"{kind} {label}: real GRUB screenshot {frame[0]}x{frame[1]}", flush=True)
                            return
                        time.sleep(.2)
                    raise RuntimeError(f"{kind}: did not see {label}")
                capture("boot-menu", 112, (120,156,181), 90)
                command("sendkey down")
                if dual:
                    command("sendkey down")
                command("sendkey ret")
                capture("recovery", -117, (161,231,226), 200)
        finally:
            proc.terminate()
            proc.wait(timeout=10)
