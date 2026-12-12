#!/usr/bin/env bash
set -euo pipefail

disk=${1:?disposable virtual disk required}
esp=${2:?EFI FAT image required}
menu=work/installed-grub.cfg
id=$(sed -nE 's/^menuentry "Android TV \(Unrooted\)" .*--id (lineage-[0-9a-f]{16}) \{$/\1/p' "$menu")
[[ $id =~ ^lineage-[0-9a-f]{16}$ ]]
sed -E "s/^set default=.*/set default=$id/; /pc.src=AndroidTV-Unrooted /s/ quiet$/ console=ttyS0,115200 loglevel=6/" \
    "$menu" > work/unrooted-test-grub.cfg
grep -Fx "set default=$id" work/unrooted-test-grub.cfg
mcopy -o -i "$esp" work/unrooted-test-grub.cfg ::/EFI/LineageOS/grub.cfg

cleanup() {
    if [[ -s work/unrooted-guest.pid ]]; then
        kill "$(cat work/unrooted-guest.pid)" 2>/dev/null || :
    fi
    mcopy -o -i "$esp" "$menu" ::/EFI/LineageOS/grub.cfg
}
trap cleanup EXIT
accel=(-accel tcg -cpu max)
if [[ -w /dev/kvm ]]; then accel=(-accel kvm -cpu host); fi
cp work/install-vars.fd work/unrooted-vars.fd
LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a qemu-system-x86_64 "${accel[@]}" -machine q35,vmport=off \
    -smp 4 -m 6G -device virtio-vga-gl -display sdl,gl=on -nic none \
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
    -drive if=pflash,format=raw,file=work/unrooted-vars.fd \
    -drive if=none,id=target,format=raw,file="$disk",snapshot=on -device ide-hd,drive=target,bus=ide.1 \
    -serial file:evidence/unrooted-serial.txt -pidfile work/unrooted-guest.pid \
    -monitor unix:work/unrooted.sock,server=on,wait=off > evidence/unrooted-qemu.txt 2>&1 &
wrapper=$!
python3 - <<'PY'
from pathlib import Path
import socket
import time

monitor = socket.socket(socket.AF_UNIX)
for _ in range(60):
    try:
        monitor.connect("work/unrooted.sock")
        break
    except (FileNotFoundError, ConnectionRefusedError):
        time.sleep(1)
else:
    raise SystemExit("Unrooted VM did not start")
with monitor:
    for seconds in (45, 75, 120):
        time.sleep(seconds)
        path = Path("evidence", f"unrooted-{seconds}s.ppm").resolve()
        monitor.sendall(f"screendump {path}\n".encode())
        for _ in range(20):
            if path.is_file() and path.stat().st_size > 4096:
                break
            time.sleep(0.5)
        else:
            raise SystemExit("Unrooted display capture was not created")
    monitor.sendall(b"quit\n")
PY
wait "$wrapper"
grep -E 'Kernel command line:.*androidboot.selinux=enforcing .*pc.src=AndroidTV-Unrooted ' evidence/unrooted-serial.txt
if grep -q 'Kernel panic - not syncing' evidence/unrooted-serial.txt; then exit 1; fi
