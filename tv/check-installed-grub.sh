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
import pathlib
import socket
import subprocess
import time

def screenshot(label):
    path = pathlib.Path("evidence", f"installed-grub-{label}.ppm").resolve()
    path.unlink(missing_ok=True)
    monitor.sendall(f"screendump {path}\n".encode())
    for _ in range(20):
        time.sleep(0.1)
        if path.exists() and path.stat().st_size > 10000:
            return subprocess.run(["tesseract", str(path), "stdout", "--psm", "11"],
                                  capture_output=True, text=True).stdout
    return ""

with socket.socket(socket.AF_UNIX) as monitor:
    monitor.connect("work/grub-test.sock")
    for attempt in range(28):
        text = screenshot("front")
        if "Starting Android TV" in text and "More options" in text:
            break
        if "Shell>" in text:
            raise SystemExit("UEFI entered its shell before starting GRUB")
        if attempt % 5 == 0:
            print(f"Firmware frame {attempt}: {text.strip()}", flush=True)
        time.sleep(0.3)
    else:
        raise SystemExit("Installed graphical GRUB countdown did not appear")
    pathlib.Path("evidence/installed-grub-front.txt").write_text(text)
    monitor.sendall(b"sendkey down\n")
    time.sleep(0.5)
    monitor.sendall(b"sendkey ret\n")
    for _ in range(12):
        text = screenshot("recovery")
        if "firmware settings" in text.lower() and "back" in text.lower():
            break
        time.sleep(0.5)
    else:
        raise SystemExit("Down + Enter did not open the installed recovery submenu")
    pathlib.Path("evidence/installed-grub-recovery.txt").write_text(text)
    monitor.sendall(b"quit\n")
PY
