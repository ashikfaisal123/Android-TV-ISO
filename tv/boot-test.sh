#!/usr/bin/env bash
set -euo pipefail
iso=Android-TV-Intel-Installer.iso
if [[ -s work/Arc-TV-Remote-Back-Update.tar ]]; then
    maintenance=$(mktemp -d)
    trap 'rm -f -- "$maintenance"/Arc-TV-Remote-Back-Update.{tar,sha256} "$maintenance"/Arc-TV-Maintenance-Certificate.der; rmdir "$maintenance"' EXIT
    xorriso -osirrox on -indev "$iso" -extract /arc-maintenance "$maintenance"
    cmp work/Arc-TV-Remote-Back-Update.sha256 "$maintenance/Arc-TV-Remote-Back-Update.sha256"
    (cd "$maintenance"; sha256sum -c Arc-TV-Remote-Back-Update.sha256) |
        tee evidence/maintenance-iso-checksums.txt
fi
for mode in bios uefi; do
    fw=()
    if [[ "$mode" == uefi ]]; then
        cp /usr/share/OVMF/OVMF_VARS_4M.fd work/vars.fd
        fw=(-drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd -drive if=pflash,format=raw,file=work/vars.fd)
    fi
    accel=(-accel tcg -cpu max)
    if [[ -w /dev/kvm ]]; then accel=(-accel kvm -cpu host); fi
    qemu-system-x86_64 "${accel[@]}" "${fw[@]}" -machine q35 -m 3072 -smp 2 -device qemu-xhci -drive if=none,id=stick,file="$iso",format=raw,readonly=on -device usb-storage,drive=stick,bootindex=1 -display none -nic none -serial file:evidence/$mode-serial.txt -monitor unix:work/$mode,server=on,wait=off -daemonize
    python3 - "$mode" <<'PY'
import pathlib, socket, sys, time
mode = sys.argv[1]
monitor = socket.socket(socket.AF_UNIX)
monitor.connect('work/' + mode)
for i in range(14):
    time.sleep(1)
    path = pathlib.Path(f'evidence/{mode}-{i:02d}.ppm').resolve()
    monitor.sendall(f'screendump {path}\n'.encode())
time.sleep(40)
monitor.sendall(f'screendump {pathlib.Path("evidence",mode+"-later.ppm").resolve()}\n'.encode())
time.sleep(1)
monitor.sendall(b'quit\n')
PY
    for img in evidence/$mode-*.ppm; do tesseract "$img" "${img%.ppm}" 2>/dev/null; done
    grep -Eih 'lineage|capiva|android' evidence/$mode-*.txt > evidence/$mode-menu.log || { echo "$mode menu detection failed"; exit 1; }
done
