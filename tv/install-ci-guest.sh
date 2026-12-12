#!/system/bin/sh
# The only write target is the disposable TVCI partition created by install-ci.sh.
[ "$(cat /sys/class/dmi/id/sys_vendor)" = Android-TV-ISO-CI ] || exit 1
grep -qw pc.live=1 /proc/cmdline || exit 1
[ -b /dev/block/sda2 ] || exit 1
setprop ctl.start pc_installd
tries=0
until [ -S /dev/socket/pc_installd ]; do
    sleep 1
    tries=$((tries + 1))
    [ "$tries" -lt 30 ] || exit 1
done

request() {
    printf '%s\n' "$1" | nc -U -W "$2" /dev/socket/pc_installd
}

tries=0
until info=$(request INFO 2 2>/dev/null) && printf '%s\n' "$info" | grep -q '^INFO '; do
    sleep 1
    tries=$((tries + 1))
    if [ "$tries" -ge 30 ]; then
        echo "Installer service did not answer INFO (state: $(getprop init.svc.pc_installd))"
        exit 1
    fi
done
printf '%s\n' "$info"
printf '%s\n' "$info" | grep -Eq '^INFO .*uefi=1 .*live=1 ' || exit 1
parts=$(request LIST 2)
printf '%s\n' "$parts"
printf '%s\n' "$parts" | grep -Eq '^PART name=sda2 .*fs=ext4 label=TVCI .*usable=1 ' || exit 1
args='part=sda2 folder=AndroidTV system=image data=folder data_size=0'
plan=$(request "CHECK $args" 2)
printf '%s\n' "$plan"
printf '%s\n' "$plan" | grep -Eq '^PLAN mode=install .*boot=uefi ' || exit 1

reply=/data/local/tmp/tv-ci-install.log
request "INSTALL $args" 240 > "$reply"
cat "$reply"
grep -qx 'OK' "$reply" || exit 1
/system/bin/sh /system/etc/tv-apks/install-grub.sh sda1 || {
    echo TVINSTALL_FAILED GRUB theme
    exit 1
}
echo TVINSTALL_GRUB_THEME_OK
if [ -s /system/etc/tv-apks/dual-boot/payload/SHA256SUMS ]; then
    /system/bin/sh /system/etc/tv-apks/dual-boot/install-unrooted.sh sda2 sda1 || {
        echo TVINSTALL_FAILED unrooted payload installation
        exit 1
    }
    echo TVINSTALL_DUAL_BOOT_OK
fi
sync
echo TVINSTALL_OK
