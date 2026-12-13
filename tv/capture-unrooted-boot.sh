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
import socket
import subprocess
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
        subprocess.run(["python3", "tv/capture-vm-display.py", "work/unrooted-guest.pid",
                        f"evidence/unrooted-{seconds}s.ppm"], check=True)
    monitor.sendall(b"quit\n")
PY
wait "$wrapper"
grep -E 'Kernel command line:.*androidboot.selinux=enforcing .*pc.src=AndroidTV-Unrooted ' evidence/unrooted-serial.txt
if grep -q 'Kernel panic - not syncing' evidence/unrooted-serial.txt; then exit 1; fi

if grep -Eq 'avc:.*denied.*name="odm_seapp_contexts".*scontext=u:r:zygote:' evidence/unrooted-serial.txt; then
    echo 'Unrooted Zygote cannot load ODM app contexts under SELinux enforcing' >&2
    exit 1
fi
if grep -Eq 'avc:.*denied.*name="(libui\.so|android\.hardware\.graphics\.allocator@[234]\.0\.so|libaconfig_storage_read_api_cc\.so)".*scontext=u:r:surfaceflinger:' evidence/unrooted-serial.txt; then
    echo 'Unrooted SurfaceFlinger cannot load the Mesa EGL graphics dependency' >&2
    exit 1
fi
if grep -Eq 'avc:.*denied.*ISharedSecret/gatekeeper.*scontext=u:r:hal_gatekeeper_default:' evidence/unrooted-serial.txt; then
    echo 'Unrooted software Gatekeeper cannot register its shared-secret service' >&2
    exit 1
fi
if grep -Eq 'avc:.*denied.*name="dri".*scontext=u:r:surfaceflinger:.*tcontext=u:object_r:device:' evidence/unrooted-serial.txt; then
    echo 'Unrooted SurfaceFlinger cannot enumerate DRM devices under enforcing policy' >&2
    exit 1
fi
screen_text=$(tesseract evidence/unrooted-120s.ppm stdout --psm 11 2>/dev/null)
if grep -Eiq 'Preparing the system|The first start takes a few minutes' <<< "$screen_text"; then
    echo 'Unrooted Android did not leave the first-start screen in the VM' >&2
    exit 1
fi