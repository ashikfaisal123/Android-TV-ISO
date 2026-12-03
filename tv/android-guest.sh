#!/usr/bin/env bash
set -euo pipefail
image=Android-TV-Intel-Installer.iso
xorriso -osirrox on -indev "$image" -extract /lineage/kernel work/kernel -extract /lineage/initrd.img work/initrd.img
accel=(-accel tcg -cpu max)
if [[ -w /dev/kvm ]]; then accel=(-accel kvm -cpu host); fi
# An isolated guest, no ADB listener and no forwarded network ports.
LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a qemu-system-x86_64 "${accel[@]}" -smp 4 -m 6G -machine q35,vmport=off -device virtio-vga-gl -display sdl,gl=on -device qemu-xhci -device usb-kbd -device usb-mouse -nic none -kernel work/kernel -initrd work/initrd.img -append 'androidboot.hardware=pc androidboot.selinux=permissive androidboot.tvtest=1 firmware_class.path=/vendor/firmware console=ttyS0,115200 console=tty0 pc.src=lineage pc.live=1 pc.id=live' -drive file="$image",media=cdrom,readonly=on -serial file:evidence/android-serial.txt -pidfile work/guest.pid >evidence/qemu.txt 2>&1 &
wrapper=$!
finish() { if [[ -s work/guest.pid ]]; then kill "$(cat work/guest.pid)" 2>/dev/null || true; fi; wait "$wrapper" || true; }
trap finish EXIT
for _ in {1..144}; do
    if grep -q TVTEST_END evidence/android-serial.txt 2>/dev/null; then break; fi
    kill -0 "$wrapper" || break
    sleep 5
done
if [[ -f evidence/android-serial.txt ]]; then
    sed -n '/TVTEST boot_completed=/,/TVTEST_END/p' evidence/android-serial.txt | tee evidence/android-result.txt
fi
grep -q 'TVTEST boot_completed=1' evidence/android-result.txt
grep -Eq 'Physical size: [0-9]+x[0-9]+' evidence/android-result.txt
if grep -q 'Override size:' evidence/android-result.txt; then exit 1; fi
grep -E 'ResumedActivity.*com.klevico.monet' evidence/android-result.txt
