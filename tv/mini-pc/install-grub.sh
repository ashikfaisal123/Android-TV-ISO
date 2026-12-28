#!/system/bin/sh
set -eu
partition=$1
case "$partition" in ''|*[!a-zA-Z0-9]*) exit 1;; esac
test -b "/dev/block/$partition"
stage=/system/etc/tv-apks/grub-theme
esp=$(mktemp -d /dev/tv-grub.XXXXXX)
cleanup() {
    cd /
    umount "$esp" 2>/dev/null || :
    rmdir "$esp"
}
trap cleanup EXIT
mount -t vfat "/dev/block/$partition" "$esp"
cd "$esp/EFI/LineageOS"
test -s grub.cfg
test -s grubx64.efi
test ! -e grub.cfg.before-arc-theme
# The modules shipped with this profile match Fedora GRUB 2.12-83.fc45.
grep -aFq 'grub2,2.12-83.fc45' grubx64.efi
grep -q '^menuentry "' grub.cfg

cp grub.cfg grub.cfg.before-arc-theme
mkdir arc-tv.new arc-tv.new/theme
cp -R "$stage/x86_64-efi" arc-tv.new/
cp "$stage/unicode.pf2" arc-tv.new/
cp "$stage/"*.txt "$stage/"*.png "$stage/icon-only.pf2" arc-tv.new/theme/
cp -R "$stage/icons" arc-tv.new/theme/
cat "$stage/installed-header.cfg" > grub.cfg.arc-new
awk -f "$stage/installed-menu.awk" grub.cfg.before-arc-theme >> grub.cfg.arc-new
grep -Eq '^[[:space:]]+linux .*pc.src=AndroidTV .*pc.id=' grub.cfg.arc-new
awk '/^[[:space:]]+linux[[:space:]]/ {print; exit}' grub.cfg.arc-new | grep -Eq '(^|[[:space:]])pc[.]ksu=0([[:space:]]|$)'
grep -Eq '^[[:space:]]+submenu ' grub.cfg.arc-new
mv arc-tv.new arc-tv
sync
mv grub.cfg.arc-new grub.cfg
sync
