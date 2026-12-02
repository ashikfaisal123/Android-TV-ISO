#!/usr/bin/env bash
set -euo pipefail
image=Android-TV-Intel-Installer.iso
raw=work/ci-disk.raw
disk=work/ci-disk.qcow2
truncate -s 24G "$raw"
sgdisk -o -n 1:2048:+512M -t 1:ef00 -n 2:0:0 -t 2:8300 "$raw"
read -r esp_start esp_end < <(sgdisk -i 1 "$raw" | awk '/First sector/{f=$3} /Last sector/{l=$3} END{print f, l}')
read -r os_start os_end < <(sgdisk -i 2 "$raw" | awk '/First sector/{f=$3} /Last sector/{l=$3} END{print f, l}')
mkfs.fat -F32 --offset="$esp_start" "$raw" $(((esp_end - esp_start + 1) / 2))
mke2fs -q -t ext4 -L TVCI -E "offset=$((os_start * 512))" "$raw" $(((os_end - os_start + 1) / 2))K
qemu-img convert -O qcow2 "$raw" "$disk"
rm "$raw"

cp /usr/share/OVMF/OVMF_VARS_4M.fd work/install-vars.fd
xorriso -osirrox on -indev "$image" -extract /lineage/kernel work/install-kernel -extract /lineage/initrd.img work/install-initrd
accel=(-accel tcg -cpu max)
if [[ -w /dev/kvm ]]; then accel=(-accel kvm -cpu host); fi
run_guest() {
    local phase=$1 marker=$2
    shift 2
    local serial="evidence/${phase}-serial.txt"
    rm -f work/install-guest.pid
    LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a qemu-system-x86_64 "${accel[@]}" -smp 4 -m 6G -machine q35,vmport=off \
        -smbios type=1,manufacturer=Android-TV-ISO-CI -device virtio-vga-gl -display sdl,gl=on \
        -device qemu-xhci -device usb-kbd -device usb-mouse -nic none \
        -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
        -drive if=pflash,format=raw,file=work/install-vars.fd \
        -drive if=none,id=target,format=qcow2,file="$disk" -device virtio-blk-pci,drive=target,bootindex=1 \
        -serial file:"$serial" -pidfile work/install-guest.pid "$@" > "evidence/${phase}-qemu.txt" 2>&1 &
    local wrapper=$! success=1
    trap 'if [[ -s work/install-guest.pid ]]; then kill "$(cat work/install-guest.pid)" 2>/dev/null || true; fi' EXIT
    for _ in {1..180}; do
        if grep -Fq "$marker" "$serial" 2>/dev/null; then success=0; break; fi
        if grep -Fq 'TVINSTALL_FAILED' "$serial" 2>/dev/null; then break; fi
        kill -0 "$wrapper" 2>/dev/null || break
        sleep 5
    done
    if [[ -s work/install-guest.pid ]]; then kill "$(cat work/install-guest.pid)" 2>/dev/null || true; fi
    wait "$wrapper" || true
    trap - EXIT
    if [[ "$success" != 0 ]]; then tail -n 70 "$serial" || true; fi
    return "$success"
}

# Install from the input ISO using the same daemon and protocol as PcInstaller.
run_guest install TVINSTALL_OK \
    -kernel work/install-kernel -initrd work/install-initrd \
    -append 'androidboot.hardware=pc androidboot.selinux=permissive androidboot.tvtest=1 androidboot.tvinstalltest=1 firmware_class.path=/vendor/firmware console=ttyS0,115200 pc.src=lineage pc.live=1 pc.id=live' \
    -drive file="$image",media=cdrom,readonly=on

# Keep the installer-generated EFI bootloader, disk ID and kernel paths. Add only
# serial diagnostics to the generated menu in this disposable VM's EFI partition.
qemu-img convert -O raw "$disk" "$raw"
esp="work/ci-disk.raw@@$((esp_start * 512))"
mcopy -i "$esp" ::/EFI/LineageOS/grub.cfg work/installed-grub.cfg
grep -E 'linux[[:space:]].*pc.src=AndroidTV .*pc.id=' work/installed-grub.cfg
sed -E '/^[[:space:]]*linux[[:space:]].*pc.src=AndroidTV /s/$/ androidboot.tvtest=1 androidboot.tvpersisttest=1 console=ttyS0,115200/' work/installed-grub.cfg > work/test-grub.cfg
mcopy -o -i "$esp" work/test-grub.cfg ::/EFI/LineageOS/grub.cfg
rm "$disk"
qemu-img convert -O qcow2 "$raw" "$disk"
rm "$raw"

# No CD-ROM, direct kernel, or initrd appears in these two invocations.
run_guest installed-boot TVTEST_END
grep -F 'TVPERSIST first boot' evidence/installed-boot-serial.txt
grep -E 'topResumedActivity.*com.omeda.arc' evidence/installed-boot-serial.txt
run_guest installed-reboot TVTEST_END
grep -F 'TVPERSIST saved marker found' evidence/installed-reboot-serial.txt
grep -E 'Override size: 1920x1080' evidence/installed-reboot-serial.txt
grep -E 'topResumedActivity.*com.omeda.arc' evidence/installed-reboot-serial.txt
