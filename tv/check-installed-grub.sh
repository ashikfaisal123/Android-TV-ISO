#!/usr/bin/env bash
set -euo pipefail
disk=$1
cp work/install-vars.fd work/grub-test-vars.fd
accel=(-accel tcg -cpu max)
if [[ -w /dev/kvm ]]; then accel=(-accel kvm -cpu host); fi
qemu-system-x86_64 "${accel[@]}" -machine q35 -m 768 -display none -nic none \
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
    -drive if=pflash,format=raw,file=work/grub-test-vars.fd \
    -drive file="$disk",format=raw,snapshot=on,if=none,id=target \
    -device ide-hd,drive=target,bus=ide.1,bootindex=1 \
    -serial file:evidence/installed-grub-firmware.txt \
    -monitor unix:work/grub-test.sock,server=on,wait=off -daemonize -pidfile work/grub-test.pid
trap 'kill "$(cat work/grub-test.pid)" 2>/dev/null || true' EXIT
python3 - <<'PY'
import os
import pathlib
import re
import socket
import subprocess
import time

def screenshot(label):
    path = pathlib.Path("evidence", f"installed-grub-{label}.ppm").resolve()
    path.unlink(missing_ok=True)
    monitor.sendall(f"screendump {path}\n".encode())
    for _ in range(20):
        time.sleep(0.1)
        try:
            with path.open("rb") as frame:
                if frame.readline().strip() != b"P6":
                    continue
                width, height = map(int, frame.readline().split())
                if frame.readline().strip() != b"255":
                    continue
                pixels = frame.read()
                if len(pixels) == width * height * 3:
                    return width, height, pixels
        except (FileNotFoundError, ValueError):
            continue
    return 0, 0, b""

def matches_band(frame, y_offset, rgb, minimum):
    width, height, pixels = frame
    if width < 640 or height < 400:
        return False
    x, y = width // 2, height // 2 + y_offset
    count = 0
    for row in range(y - 2, y + 3):
        for column in range(x - 68, x + 68):
            start = (row * width + column) * 3
            if all(abs(found - expected) <= 4 for found, expected in zip(pixels[start:start + 3], rgb)):
                count += 1
    return count >= minimum

with socket.socket(socket.AF_UNIX) as monitor:
    monitor.connect("work/grub-test.sock")
    for _ in range(60):
        frame = screenshot("front")
        if matches_band(frame, 112, (120, 156, 181), 90):
            break
        time.sleep(0.3)
    else:
        raise SystemExit("Installed graphical GRUB countdown did not appear")
    print("Installed graphical GRUB countdown detected", flush=True)
    monitor.sendall(b"sendkey down\n")
    time.sleep(0.5)
    if os.environ.get("TV_EXPECT_DUAL_BOOT") == "1":
        monitor.sendall(b"sendkey down\n")
        time.sleep(0.5)
    monitor.sendall(b"sendkey ret\n")
    for _ in range(25):
        frame = screenshot("recovery")
        if matches_band(frame, -117, (161, 231, 226), 200):
            break
        time.sleep(0.5)
    else:
        raise SystemExit("Keyboard navigation did not open the installed recovery submenu")
    print("Keyboard navigation opened the installed graphical recovery submenu", flush=True)
    if os.environ.get("TV_EXPECT_DUAL_BOOT") == "1":
        # The first recovery entry loads the preserved, firmware-compatible text menu.
        monitor.sendall(b"sendkey ret\n")
        for _ in range(8):
            time.sleep(0.4)
            frame = screenshot("original-text-menu")
            if not frame[2] or matches_band(frame, -117, (161, 231, 226), 200):
                continue
            text_menu = subprocess.run(
                ["tesseract", "evidence/installed-grub-original-text-menu.ppm", "stdout", "--psm", "6"],
                capture_output=True, text=True, check=True,
            ).stdout
            if re.search(r"gnu\s*grub|lineage\s*os|android\s*tv", text_menu, re.I):
                print("The preserved original text boot menu opened from recovery", flush=True)
                break
        else:
            raise SystemExit("The original text boot menu did not open from recovery")
    monitor.sendall(b"quit\n")
PY
