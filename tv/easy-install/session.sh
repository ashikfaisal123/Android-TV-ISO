#!/system/bin/sh
# Only the ephemeral, nonpersistent USB installer invokes this script.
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
    am start -W --user "$user" -n "$component" --es message "$1" >/dev/null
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
if [ -z "$targets" ]; then
    message 'No eligible internal partition. Use a GPT SSD with a FAT32 EFI partition and an ext4 partition, or a writable NTFS/exFAT partition with at least 15 GiB free.'
    trace 'TVINSTALL_FAILED no suitable internal target'
    exit 1
fi
am start -W --user "$user" -n "$component" --es targets "$targets" >/dev/null
last=
while :; do
    state=$(content call --user "$user" --uri content://org.androidtv.ssdsetup.choice --method state |
        sed -n 's/.*state=\([a-z]*:[a-zA-Z0-9_-]*\).*/\1/p')
    if [ "$state" != "$last" ]; then trace "TVINSTALL_UI $state"; last=$state; fi
    case "$state" in approved:*) break;; esac
    sleep 1
done
name=${state#approved:}
args=$(awk -v target="part=$name" '$1==target {print; exit}' "$valid")
[ -n "$args" ] || exit 1
plan=$(request "CHECK $args" 10)
case "$plan" in 'PLAN mode=install '*) ;; *) message 'The destination changed. Restart to select it again.'; exit 1;; esac
trace "$plan"
reply=/data/local/tmp/tv-install-result
request "INSTALL $args" 180 > "$reply"
if grep -qx OK "$reply"; then
    sync
    message 'Installation complete. Shut down the mini PC, unplug the USB, then start Android TV from the SSD.'
    trace TVINSTALL_OK
else
    error=$(grep '^ERR' "$reply" | tail -1)
    message "Installation failed on $name. ${error:-The installer service stopped responding.}"
    trace "TVINSTALL_FAILED $error"
fi
