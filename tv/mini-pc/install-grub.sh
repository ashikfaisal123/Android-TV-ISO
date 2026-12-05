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
awk '
    !main && /^menuentry "/ {
        main=1
        sub(/ *\{$/, " --class arc-tv --hotkey=t {")
    }
    main && !more { print }
    main && !more && /^}/ {
        more=1
        print ""
        print "submenu \"More boot options\" --class arc-more --hotkey=m --id arc-more {"
        print "    set timeout=-1"
        print "    set default=0"
        print "    if [ -n \"$theme\" ]; then"
        print "        set theme=\"$prefix/arc-tv/theme/recovery-theme.txt\""
        print "        export theme"
        print "    fi"
        next
    }
    more { print "    " $0 }
    END { if (!more) exit 1; print "}" }
' grub.cfg.before-arc-theme >> grub.cfg.arc-new
grep -Eq '^[[:space:]]+linux .*pc.src=AndroidTV .*pc.id=' grub.cfg.arc-new
grep -Eq '^[[:space:]]+submenu ' grub.cfg.arc-new
mv arc-tv.new arc-tv
sync
mv grub.cfg.arc-new grub.cfg
sync
