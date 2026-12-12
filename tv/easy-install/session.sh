#!/system/bin/sh
# Only the ephemeral, nonpersistent USB installer invokes this script.
. /system/etc/tv-apks/storage.sh
user=$1
component=org.androidtv.ssdsetup/.Setup
package=/system/etc/tv-apks/easy-installer.bin
trace() {
    log -t SsdInstaller "$*"
    if [ "$(cat /sys/class/dmi/id/sys_vendor)" = Android-TV-ISO-CI ]; then
        printf '%s\n' "$*" > /dev/ttyS0
    fi
}
message() {
    am start -W --windowingMode 1 --user "$user" -n "$component" --es message "$1" >/dev/null
}
request() {
    printf '%s\n' "$1" | nc -U -W "$2" /dev/socket/pc_installd
}
value() {
    printf '%s\n' "$1" | tr ' ' '\n' | sed -n "s/^$2=//p"
}
pm install -r --user "$user" -S "$(stat -c %s "$package")" < "$package" | grep -qx Success || exit 1
message 'Finding internal storage…'
setprop ctl.start pc_installd
for _ in $(seq 1 60); do
    info=$(request INFO 2 2>/dev/null)
    case "$info" in INFO*) break;; esac
    sleep 1
done
case "$info" in *'uefi=1 '*'live=1 '*) ;; *)
    message 'Restart and choose the UEFI USB boot entry.'; exit 1;;
esac
case "$info" in *'secure_boot=1 '*'mok_enrolled=0 '*)
    message 'Turn Secure Boot off in the firmware settings, then boot this USB again.'; exit 1;;
esac
dual=0
if [ -s /system/etc/tv-apks/dual-boot/payload/SHA256SUMS ]; then
    dual=1
    case "$info" in *'secure_boot=1 '*)
        message 'Turn Secure Boot off before installing both Android TV profiles.'
        exit 1;;
    esac
fi

parts=$(request LIST 10)
targets=
valid=/data/local/tmp/tv-install-targets
: > "$valid"
source=$(value "$info" source)
source_disk=$(basename "$(dirname "$(readlink -f "/sys/class/block/$source")")")
while IFS= read -r part; do
    case "$part" in 'PART '* ) ;; *) continue;; esac
    name=$(value "$part" name)
    disk=$(value "$part" disk)
    fs=$(value "$part" fs)
    size=$(value "$part" size)
    case "$name:$disk:$size" in *[!a-zA-Z0-9:_-]*) continue;; esac
    [ "$(value "$part" usable)" = 1 ] && [ "$(value "$part" source)" = 0 ] &&
        [ "$(value "$part" esp)" = 0 ] && [ -n "$name" ] && [ -n "$disk" ] || continue
    [ "$disk" != "$source" ] && [ "$disk" != "$source_disk" ] || continue
    [ "$(cat "/sys/class/block/$disk/removable")" = 0 ] || continue
    case "$(readlink -f "/sys/class/block/$disk")" in */usb[0-9]*/*) continue;; esac
    [ "$dual" = 0 ] || [ "$fs" = ext4 ] || continue
    case "$fs" in
        ext4|btrfs|f2fs) data='data=folder data_size=0';;
        ntfs|exfat) data='data=image data_size=8589934592';;
        *) continue;;
    esac
    args="part=$name folder=AndroidTV system=image $data"
    plan=$(request "CHECK $args" 10)
    case "$plan" in 'PLAN mode=install '*) ;; *) continue;; esac
    esp=$(value "$plan" esp)
    # Require the bootloader and Android to reside on the same internal disk.
    [ -n "$esp" ] && [ -e "/sys/class/block/$disk/$esp" ] || continue
    printf '%s\n' "$args" >> "$valid"
    targets="${targets:+$targets;}$name,$fs,$size"
done <<PARTS
$parts
PARTS
disks=/data/local/tmp/tv-install-disks
: > "$disks"
for sys in /sys/class/block/*; do
    disk=${sys##*/}
    identity=$(disk_identity "$disk") || continue
    size=$(($(cat "$sys/size") * 512))
    model=$(cat "$sys/device/model" 2>/dev/null | tr -cd 'A-Za-z0-9._ -' | cut -c1-40)
    targets="${targets:+$targets;}erase_$disk,Erase disk,$size,$model"
    printf '%s %s\n' "$disk" "$identity" >> "$disks"
done
if [ -z "$targets" ]; then
    message 'No available internal SSD detected. Check that the SSD is visible in UEFI and disconnect other external drives.'
    trace 'TVINSTALL_FAILED no available internal disk'
    exit 1
fi
am start -W --windowingMode 1 --user "$user" -n "$component" --es targets "$targets" >/dev/null
last=
while :; do
    state=$(content call --user "$user" --uri content://org.androidtv.ssdsetup.choice --method state |
        sed -n 's/.*state=\([a-z]*:[a-zA-Z0-9_-]*\).*/\1/p')
    if [ "$state" != "$last" ]; then
        case "$state" in
            choose:*|eraseconfirm:*)
                if [ "$(cat /sys/class/dmi/id/sys_vendor)" = Android-TV-ISO-CI ] &&
                   ! dumpsys window displays | grep -F 'mCurrentFocus' | grep -Eq 'org\.androidtv\.ssdsetup/(org\.androidtv\.ssdsetup)?\.Setup'; then
                    sleep 1
                    continue
                fi;;
        esac
        trace "TVINSTALL_UI $state"
        if [ "$state" = choose: ]; then trace "$(wm get-display-windowing-mode)"; fi
        last=$state
    fi
    case "$state" in approved:*) break;; esac
    sleep 1
done
name=${state#approved:}
case "$name" in erase_*)
    disk=${name#erase_}
    identity=$(awk -v d="$disk" '$1==d {print $2;exit}' "$disks")
    message "Preparing $disk for Android TV… Keep the USB connected."
    if ! prepare_disk "$disk" "$identity"; then
        message "Could not prepare $disk. Check the disk connection and restart the installer."
        trace "TVINSTALL_FAILED storage preparation $disk"; exit 1
    fi
    prefix=$disk
    case "$disk" in nvme*) prefix=${disk}p;; esac
    name=${prefix}2
    args="part=$name folder=AndroidTV system=image data=folder data_size=0"
    for _ in $(seq 1 15); do
        parts=$(request LIST 10)
        if printf '%s\n' "$parts" | grep -Eq "^PART name=$name .*fs=ext4 .*usable=1 "; then break; fi
        sleep 1
    done
    trace "TVINSTALL prepared $disk"
    ;;
*) args=$(awk -v target="part=$name" '$1==target {print; exit}' "$valid");;
esac
[ -n "$args" ] || exit 1
plan=$(request "CHECK $args" 10)
case "$plan" in 'PLAN mode=install '*) ;; *) message 'The destination changed. Restart to select it again.'; exit 1;; esac
esp=$(value "$plan" esp)
parent=$(basename "$(dirname "$(readlink -f "/sys/class/block/$name")")")
[ -n "$esp" ] && [ -e "/sys/class/block/$parent/$esp" ] || { message 'The installer cannot use the EFI partition on the selected SSD.'; exit 1; }
trace "$plan"
reply=/data/local/tmp/tv-install-result
request "INSTALL $args" 180 > "$reply" &
writer=$!
last_line=
while kill -0 "$writer" 2>/dev/null; do
    line=$(grep '^PROGRESS ' "$reply" | tail -1)
    percent=$(value "$line" percent)
    case "$(value "$line" step)" in
        prepare) phase='Preparing destination';;
        kernel) phase='Copying kernel';;
        system) phase='Copying Android system';;
        data) phase='Preparing user storage';;
        boot) phase='Installing UEFI boot files';;
        finish) phase='Finishing installation';;
        *) phase=;;
    esac
    case "$percent" in ''|*[!0-9]*) ;; *)
        if [ -n "$phase" ] && [ "$line" != "$last_line" ]; then
            am start --windowingMode 1 --user "$user" -n "$component" --ei percent "$percent" --es phase "$phase" >/dev/null
            last_line=$line
        fi;;
    esac
    sleep 2
done
wait "$writer"
if grep -qx OK "$reply"; then
    case "$info" in
        *'secure_boot=1 '*) trace 'TVINSTALL GRUB uses the firmware-compatible text menu with Secure Boot';;
        *)
            if /system/bin/sh /system/etc/tv-apks/install-grub.sh "$esp"; then
                trace TVINSTALL_GRUB_THEME_OK
            else
                trace 'TVINSTALL GRUB uses the upstream menu because theme installation did not complete'
            fi;;
    esac
    if [ "$dual" = 1 ]; then
        message 'Copying the separate unrooted Android TV system… Keep the USB connected.'
        if ! /system/bin/sh /system/etc/tv-apks/dual-boot/install-unrooted.sh "$name" "$esp"; then
            message 'The rooted system was installed. The separate unrooted profile could not be added.'
            trace 'TVINSTALL_FAILED unrooted payload installation'
            exit 1
        fi
        trace TVINSTALL_DUAL_BOOT_OK
    fi
    sync
    am start -W --windowingMode 1 --user "$user" -n "$component" --ez complete true >/dev/null
    trace TVINSTALL_OK
    until content call --user "$user" --uri content://org.androidtv.ssdsetup.choice --method state | grep -q "state=poweroff:"; do sleep 2; done
    setprop sys.powerctl shutdown
else
    error=$(grep '^ERR' "$reply" | tail -1)
    message "Installation failed on $name. ${error:-The installer service stopped responding.}"
    trace "TVINSTALL_FAILED $error"
fi
