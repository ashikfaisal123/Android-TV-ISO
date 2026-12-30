#!/usr/bin/env bash
set -euo pipefail
image=Android-TV-Intel-Installer.iso
disk=work/ci-disk.raw
aapt=$(command -v aapt || :)
if [[ -z "$aapt" && -n "${ANDROID_HOME:-}" ]]; then
    aapt=$(find "$ANDROID_HOME/build-tools" -type f -name aapt | sort -V | tail -1)
fi
if [[ ! -x "$aapt" ]]; then
    echo 'Android SDK build-tools aapt is required to verify the pinned Arc APK' >&2
    exit 1
fi
arc_version=$("$aapt" dump badging work/arc-release.apk | sed -n "s/^package: name='local.minipc.arc' versionCode='\([0-9]\+\)'.*/\1/p")
IFS=$'\t' read -r arc_name expected_arc_version arc_release_stamp arc_hash arc_release_url arc_build_stamp arc_source_commit arc_asset_url arc_stamp_kind < tv/mini-pc/arc-release.tsv
[[ "$arc_version" == "$expected_arc_version" ]]
printf '%s  %s\n' "$arc_hash" work/arc-release.apk | sha256sum -c -
truncate -s "${TV_TEST_DISK_SIZE:-24G}" "$disk"
# Default to exercising the actual installer on a disposable, preformatted SSD.
# The separate UI mode also covers destructive GPT preparation via the wizard.
install_mode=${TV_INSTALL_MODE:-service}
case "$install_mode" in
    ui) printf 'label: dos\n, ,7\n' | sfdisk "$disk";;
    service)
        sgdisk --clear --new=1:0:+512M --typecode=1:ef00 --new=2:0:0 --typecode=2:8300 "$disk"
        read -r esp_start < <(sgdisk -i 1 "$disk" | awk '/First sector/{print $3}')
        read -r esp_end < <(sgdisk -i 1 "$disk" | awk '/Last sector/{print $3}')
        read -r data_start < <(sgdisk -i 2 "$disk" | awk '/First sector/{print $3}')
        read -r data_end < <(sgdisk -i 2 "$disk" | awk '/Last sector/{print $3}')
        truncate -s "$(((esp_end - esp_start + 1) * 512))" work/ci-esp.fat
        mkfs.fat -F 32 -h "$esp_start" -n ANDROID_EFI work/ci-esp.fat
        dd if=work/ci-esp.fat of="$disk" bs=512 seek="$esp_start" conv=notrunc,sparse status=none
        rm -f work/ci-esp.fat
        truncate -s "$(((data_end - data_start + 1) * 512))" work/ci-data.ext4
        mkfs.ext4 -q -F -L TVCI work/ci-data.ext4
        dd if=work/ci-data.ext4 of="$disk" bs=512 seek="$data_start" conv=notrunc,sparse status=none
        rm -f work/ci-data.ext4
        sed '/androidboot.tvinstaller=1/s/androidboot.tvinstaller=1/androidboot.tvinstalltest=1/' work/grub.cfg > work/install-service-grub.cfg
        grep -Fq androidboot.tvinstalltest=1 work/install-service-grub.cfg
        xorriso -indev "$image" -outdev work/install-service.iso -compliance iso_9660_level=3 \
            -map work/install-service-grub.cfg /boot/grub/grub.cfg -boot_image any replay -commit
        image=work/install-service.iso;;
    *) echo "Unknown TV_INSTALL_MODE: $install_mode"; exit 1;;
esac
cp /usr/share/OVMF/OVMF_VARS_4M.fd work/install-vars.fd
accel=(-accel tcg -cpu max)
if [[ -w /dev/kvm ]]; then
    accel=(-accel kvm -cpu host)
fi
run_guest() {
    local phase=$1 marker=$2
    shift 2
    local serial="evidence/${phase}-serial.txt" cores=4
    # Use the same virtual CPU topology and acceleration for both detached
    # installed boots. The two-vCPU single-thread workaround was for an
    # older kernel; with the newer 7.2.15 base it repeatedly hit framework
    # watchdogs on reboot, whereas the first four-vCPU boot completed.
    # Preserve the real root, persistence and application test gates.
    printf '%s: guest accelerator %s, vCPUs %s\n' "$phase" "${accel[1]}" "$cores"
    local screenshot=0
    if [[ "$phase" == installed-reboot ]]; then
        screenshot=1
    fi
    rm -f work/install-guest.pid "$serial"
    LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a qemu-system-x86_64 "${accel[@]}" -smp "$cores" -m 6G -machine q35,vmport=off \
        -smbios type=1,manufacturer=Android-TV-ISO-CI -device virtio-vga-gl -display sdl,gl=on \
        -device qemu-xhci -device usb-kbd -device usb-tablet -nic none \
        -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
        -drive if=pflash,format=raw,file=work/install-vars.fd \
        -drive if=none,id=target,format=raw,file="$disk" -device ide-hd,drive=target,bus=ide.1 \
        -serial file:"$serial" -pidfile work/install-guest.pid "$@" > "evidence/${phase}-qemu.txt" 2>&1 &
    local wrapper=$! success=1 clean_exit=0 attempts=0 last_state= next_input=0
    trap 'if [[ -s work/install-guest.pid ]]; then kill -KILL "$(cat work/install-guest.pid)" 2>/dev/null || true; fi' EXIT
    local max_checks=480
    if [[ "$phase" == install ]]; then max_checks=300; fi
    for ((check=0; check<max_checks; check++)); do
        if [[ "$phase" == install && "$install_mode" == ui ]]; then
            local state
            state=$(grep -oE 'TVINSTALL_UI [a-z]+:' "$serial" 2>/dev/null | tail -1 || true)
            if [[ "$state" != "$last_state" ]]; then
                last_state=$state
                attempts=0
                next_input=$check
            fi
            if [[ "$attempts" -lt 6 && "$check" -ge "$next_input" ]]; then
                case "$state" in
                    'TVINSTALL_UI choose:') drive_installer choose "$attempts";;
                    'TVINSTALL_UI eraseconfirm:') drive_installer confirm "$attempts";;
                    *) state=;;
                esac
                if [[ -n "$state" ]]; then
                    attempts=$((attempts + 1))
                    next_input=$((check + 3))
                fi
            fi
        fi
        if grep -Fq "$marker" "$serial" 2>/dev/null; then success=0; break; fi
        if grep -Eq 'TVINSTALL_FAILED|Shell>|Kernel panic - not syncing' "$serial" 2>/dev/null; then break; fi
        kill -0 "$wrapper" 2>/dev/null || break
        sleep 5
    done
    if [[ "$success" == 0 && "$phase" == installed-* ]]; then
        if [[ "$screenshot" == 1 ]]; then
            /usr/bin/python3 tv/capture-vm-display.py work/install-guest.pid evidence/rooted-home.ppm
        fi
        for _ in {1..45}; do
            if ! kill -0 "$wrapper" 2>/dev/null; then
                if wait "$wrapper"; then clean_exit=1; fi
                break
            fi
            sleep 2
        done
        if [[ "$clean_exit" != 1 ]]; then
            echo "$phase did not shut down normally"
            success=1
        fi
    fi
    # A failed detached boot stays a failed test. Capture the visible state
    # before terminating the disposable guest when it is still running.
    if [[ "$success" != 0 && "$phase" == installed-* && -s work/install-guest.pid ]]; then
        timeout 20 /usr/bin/python3 tv/capture-vm-display.py work/install-guest.pid "evidence/${phase}-failure.ppm" \
            > "evidence/${phase}-failure-display.txt" 2>&1 || true
    fi
    if [[ -s work/install-guest.pid ]]; then kill -KILL "$(cat work/install-guest.pid)" 2>/dev/null || true; fi
    wait "$wrapper" || true
    trap - EXIT
    if [[ "$success" != 0 ]]; then tail -n 70 "$serial" || true; fi
    return "$success"
}

# Drive the disposable VM by keyboard first, then by the visible installer button.
drive_installer() {
    python3 - "$1" "$2" <<'PYKEY'
import csv, io, json, pathlib, socket, subprocess, sys, time
phase, attempt = sys.argv[1:]
with socket.socket(socket.AF_UNIX) as monitor:
    monitor.settimeout(30)
    monitor.connect("work/ci-ui.sock")
    with monitor.makefile("rwb", buffering=0) as stream:
        def execute(command, **args):
            stream.write(json.dumps({"execute": command, "arguments": args}).encode() + b"\n")
            while True:
                reply = json.loads(stream.readline())
                if "error" in reply:
                    raise RuntimeError(reply["error"])
                if "return" in reply:
                    return
        assert "QMP" in json.loads(stream.readline())
        execute("qmp_capabilities")
        screenshot = pathlib.Path(f"evidence/installer-{phase}-{attempt}.ppm").resolve()
        execute("screendump", filename=str(screenshot))
        if attempt != "0":
            ocr = subprocess.run(["tesseract", str(screenshot), "stdout", "--psm", "11", "tsv"],
                                 capture_output=True, text=True, check=True).stdout
            rows = list(csv.DictReader(io.StringIO(ocr), delimiter="\t"))
            width, height = (int(rows[0][axis]) for axis in ("width", "height"))
            lines = {}
            for row in rows:
                if row["text"].strip():
                    index = tuple(row[key] for key in ("block_num", "par_num", "line_num"))
                    lines.setdefault(index, []).append(row)
            target = ("erase and use entire ssd" if phase == "choose"
                      else "erase ssd and install android tv")
            for words in lines.values():
                label = " ".join(word["text"] for word in words).lower()
                if target not in label:
                    continue
                first = words[0]
                x = int(first["left"]) + int(first["width"]) // 2
                y = int(first["top"]) + int(first["height"]) // 2
                print("Clicking verified installer button:", label, flush=True)
                events = [
                    {"type": "abs", "data": {"axis": "x", "value": x * 32767 // width}},
                    {"type": "abs", "data": {"axis": "y", "value": y * 32767 // height}},
                ]
                execute("input-send-event", events=events)
                for down in (True, False):
                    execute("input-send-event", events=[
                        {"type": "btn", "data": {"down": down, "button": "left"}}])
                    time.sleep(0.2)
                sys.exit(0)
        print("Sending Enter to", phase, flush=True)
        if phase == "confirm":
            execute("send-key", keys=[{"type": "qcode", "data": "down"}], **{"hold-time": 120})
            time.sleep(1)
        execute("send-key", keys=[{"type": "qcode", "data": "ret"}], **{"hold-time": 120})
        time.sleep(0.5)
PYKEY
}
run_guest install TVINSTALL_OK \
    -qmp unix:work/ci-ui.sock,server=on,wait=off \
    -drive if=none,id=stick,file="$image",format=raw,readonly=on \
    -device usb-storage,drive=stick,bootindex=1
if [[ "$install_mode" == ui ]]; then
    grep -F 'TVINSTALL_UI approved:erase_sda' evidence/install-serial.txt
    grep -F 'TVINSTALL prepared sda' evidence/install-serial.txt
    grep -Fi 'windowing mode=fullscreen' evidence/install-serial.txt
fi
grep -F 'TVINSTALL_GRUB_THEME_OK' evidence/install-serial.txt
sgdisk -v "$disk"
read -r esp_start < <(sgdisk -i 1 "$disk" | awk '/First sector/{print $3}')

# Keep the installer-generated EFI bootloader, disk ID and kernel paths. Add only
# serial diagnostics to the generated menu in this disposable VM's EFI partition.
grep -E '^(INFO|PLAN|PROGRESS step=finish|TVINSTALL_OK)' evidence/install-serial.txt
esp="$disk@@$((esp_start * 512))"
mdir -i "$esp" ::/EFI/BOOT/
mdir -i "$esp" ::/EFI/LineageOS/
mcopy -i "$esp" ::/EFI/LineageOS/grub.cfg work/installed-grub.cfg
mdir -i "$esp" ::/EFI/LineageOS/arc-tv/theme/icons/arc-tv.png
mdir -i "$esp" ::/EFI/LineageOS/arc-tv/theme/icons/arc-more.png
mdir -i "$esp" ::/EFI/LineageOS/grub.cfg.before-arc-theme
grep -Fx 'set timeout=15' work/installed-grub.cfg
grep -E '^submenu "More boot options" --class arc-more --hotkey=m ' work/installed-grub.cfg
grep -E 'linux[[:space:]].*pc.src=AndroidTV .*pc.id=' work/installed-grub.cfg
awk '/^[[:space:]]+linux[[:space:]]/ {print; exit}' work/installed-grub.cfg | grep -Eq '(^|[[:space:]])pc[.]ksu=0([[:space:]]|$)'
if [[ "${TV_EXPECT_DUAL_BOOT:-0}" == 1 ]]; then
    tr -d '\r' < evidence/install-serial.txt | grep -Fx 'TVINSTALL_DUAL_BOOT_OK'
    grep -E '^menuentry "Android TV \(Unrooted\)" .*--id lineage-[0-9a-f]{16}' work/installed-grub.cfg
    grep -E 'linux[[:space:]].*androidboot.selinux=enforcing .*pc.src=AndroidTV-Unrooted .*pc.id=' work/installed-grub.cfg
    mdir -i "$esp" ::/EFI/LineageOS/arc-tv/theme/theme-dual.txt
    mcopy -i "$esp" ::/EFI/LineageOS/grub.cfg.before-unrooted work/before-unrooted.cfg
    python3 - <<'PY'
from pathlib import Path
import re

original = Path("work/before-unrooted.cfg").read_text()
installed = Path("work/installed-grub.cfg").read_text()
entry = r'\nmenuentry "Android TV \(Unrooted\)"[^\n]*\{\n(?:    [^\n]+\n)+\}\n'
previous, count = re.subn(entry, "", installed)
previous = previous.replace('set theme="$prefix/theme/theme-dual.txt"', 'set theme="$prefix/theme/theme.txt"', 1)
if count != 1 or previous != original:
    raise SystemExit("The dual-boot menu altered the rooted or recovery configuration")
PY
fi
bash tv/check-installed-grub.sh "$disk"
test_args="loglevel=6 androidboot.tvtest=1 androidboot.tvpersisttest=1 console=ttyS0,115200"
if [[ "${TV_EXPECT_DUAL_BOOT:-0}" == 1 ]]; then test_args+=" androidboot.tvvisualonly=1"; fi
sed -E "/^[[:space:]]*linux[[:space:]].*pc.src=AndroidTV /s/ quiet([[:space:]]|\$)/\1/; /^[[:space:]]*linux[[:space:]].*pc.src=AndroidTV /s/\$/ $test_args/" work/installed-grub.cfg > work/test-grub.cfg
mcopy -o -i "$esp" work/test-grub.cfg ::/EFI/LineageOS/grub.cfg
sync

# No CD-ROM, direct kernel, or initrd appears in these two invocations.
run_guest installed-boot TVTEST_END
grep -F 'TVPERSIST first boot' evidence/installed-boot-serial.txt
grep -F 'TVTEST Arc Home resumed' evidence/installed-boot-serial.txt
grep -F 'TVTEST shell su UID 0 verified' evidence/installed-boot-serial.txt
grep -F 'TVROOT manager root switch enabled through UI' evidence/installed-boot-serial.txt
grep -F 'TVROOT app approval prompt accepted through UI' evidence/installed-boot-serial.txt
grep -F 'TVTEST ordinary-app root UID 0 approved' evidence/installed-boot-serial.txt
grep -F 'TVTEST Arc Home resumed after root test' evidence/installed-boot-serial.txt
if [[ "${TV_EXPECT_DUAL_BOOT:-0}" != 1 ]]; then
    grep -E 'topResumedActivity.*ssdsetup/.TvSettings' evidence/installed-boot-serial.txt
    grep -E 'topResumedActivity.*ssdsetup/.TvLibrary' evidence/installed-boot-serial.txt
fi
run_guest installed-reboot TVTEST_END
grep -F 'TVPERSIST saved marker found' evidence/installed-reboot-serial.txt
grep -F 'TVTEST ordinary-app root UID 0 persisted' evidence/installed-reboot-serial.txt
grep -F 'TVTEST Arc Home resumed after root test' evidence/installed-reboot-serial.txt
if grep -Fq 'TVROOT app approval prompt accepted through UI' evidence/installed-reboot-serial.txt; then exit 1; fi
grep -E 'Physical size: [0-9]+x[0-9]+' evidence/installed-reboot-serial.txt
if grep -q 'Override size:' evidence/installed-reboot-serial.txt; then exit 1; fi
grep -F 'TVTEST Arc Home resumed' evidence/installed-reboot-serial.txt
grep -Fi 'Night mode: yes' evidence/installed-reboot-serial.txt
grep -F 'com.donnnno.arcticons' evidence/installed-reboot-serial.txt | grep -F 'package:/data/app/'
grep -E "TVTEST Arc versionCode=$arc_version([^0-9]|$)" evidence/installed-reboot-serial.txt
grep -F 'local.minipc.arciconmatch' evidence/installed-reboot-serial.txt | grep -F 'package:/data/app/'
grep -F 'TVTEST Arc Icon Match signature permission=granted' evidence/installed-reboot-serial.txt
for phase in installed-boot installed-reboot; do
    grep -F "iso_version=${TV_BUILD_VERSION:-}" "evidence/$phase-serial.txt"
    grep -F "arc_release_stamp=$arc_release_stamp" "evidence/$phase-serial.txt"
    grep -F "arc_build_stamp=$arc_build_stamp" "evidence/$phase-serial.txt"
    grep -F "arc_source_commit=$arc_source_commit" "evidence/$phase-serial.txt"
    grep -F "arc_sha256=$arc_hash" "evidence/$phase-serial.txt"
    grep -E 'TVPROFILE verified packages=30 banner_assignments=[1-9][0-9]* media=[1-9][0-9]*' "evidence/$phase-serial.txt"
    grep -E "TVTEST Arc versionCode=$expected_arc_version([^0-9]|$)" "evidence/$phase-serial.txt"
    grep -F 'TVTEST Android release=17 sdk=37' "evidence/$phase-serial.txt"
    grep -F 'TVTEST root build=userdebug selinux=Permissive' "evidence/$phase-serial.txt"
    grep -F 'TVTEST shell su UID 0 verified' "evidence/$phase-serial.txt"
done
if [[ "${TV_EXPECT_DUAL_BOOT:-0}" == 1 ]]; then
    bash tv/capture-unrooted-boot.sh "$disk" "$esp"
fi
