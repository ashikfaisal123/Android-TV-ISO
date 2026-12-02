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

info=$(request INFO 2)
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
request "INSTALL $args" 75 > "$reply"
cat "$reply"
grep -qx 'OK' "$reply" || exit 1
sync
echo TVINSTALL_OK
