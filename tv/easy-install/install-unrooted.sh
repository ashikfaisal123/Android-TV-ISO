#!/system/bin/sh
set -eu
partition=${1:?Android partition required}
esp=${2:?EFI partition required}
for device in "$partition" "$esp"; do
    case "$device" in ''|*[!a-zA-Z0-9]*) exit 1;; esac
    [ -b "/dev/block/$device" ] || exit 1
done
[ "$partition" != "$esp" ] || exit 1
stage=/system/etc/tv-apks/dual-boot
disk_mount=$(mktemp -d /dev/arc-android.XXXXXX)
efi_mount=
cleanup() {
    if [ -n "$efi_mount" ]; then
        umount "$efi_mount" 2>/dev/null || :
        rmdir "$efi_mount"
    fi
    umount "$disk_mount" 2>/dev/null || :
    rmdir "$disk_mount"
}
trap cleanup EXIT
efi_mount=$(mktemp -d /dev/arc-efi.XXXXXX)
mount -t ext4 "/dev/block/$partition" "$disk_mount"
mount -t vfat "/dev/block/$esp" "$efi_mount"
sh "$stage/provision-payload.sh" "$stage/payload" "$disk_mount" \
    "$efi_mount/EFI/LineageOS" "$stage/installed-menu.sh"
