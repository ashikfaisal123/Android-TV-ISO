#!/system/bin/sh
# Run ONLY in the explicitly marked, disposable installed CI guest.
# Root state and grants are changed exclusively through the bundled manager UI.
set -eu
user=$1
state=$2
reboot_test=$3
base=/system/etc/tv-apks
package=local.minipc.rootprobe
manager=org.lineageos.pcroot
dump=/data/local/tmp/tv-root-ui-$$.xml
trap 'rm -f "$dump"' EXIT
[ "$(getprop ro.boot.tvtest)" = 1 ]
[ "$(getprop ro.boot.tvpersisttest)" = 1 ]
[ "$(cat /sys/class/dmi/id/sys_vendor)" = Android-TV-ISO-CI ]
! grep -qw pc.live=1 /proc/cmdline
grep -qw pc.ksu=0 /proc/cmdline
[ "$(getprop ro.pc.ksu)" != 1 ]
[ "$(getprop init.svc.pc_rootd)" = running ]
pm path --user "$user" "$manager" | grep -q PcRoot.apk

ui_dump() {
    rm -f "$dump"
    timeout 12 uiautomator dump "$dump" >/dev/null 2>&1 && [ -s "$dump" ]
}
ui_node() {
    # Match the exact visible label on the actual root manager (not arbitrary app UI).
    tr '>' '\n' < "$dump" | grep -F "package=\"$manager\"" |
        grep -F -e "text=\"$1\"" -e "content-desc=\"$1\""
}
ui_wait() {
    label=$1
    attempts=$2
    for _ in $(seq 1 "$attempts"); do
        if ui_dump && ui_node "$label" >/dev/null; then return 0; fi
        sleep 1
    done
    echo "TVROOT UI missing expected manager label: $label"
    dumpsys activity activities | grep -E 'topResumedActivity|mResumedActivity' || true
    return 1
}
ui_click() {
    label=$1
    nodes=$(ui_node "$label") || return 1
    coords=$(printf '%s\n' "$nodes" | sed -nE 's/.*bounds="\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\]".*/\1 \2 \3 \4/p' | sort -u)
    set -- $coords
    [ "$#" -eq 4 ] && [ "$3" -gt "$1" ] && [ "$4" -gt "$2" ] || return 1
    echo "TVROOT clicking actual manager label: $label"
    input -d 0 tap "$((($1+$3)/2))" "$((($2+$4)/2))"
}
launch_probe() {
    am force-stop --user "$user" "$package"
    am start -W --user "$user" --windowingMode 1 -n "$package/.RootProbeActivity" --es phase "$1"
}
probe_result() {
    phase=$1
    expected=$2
    attempts=$3
    for _ in $(seq 1 "$attempts"); do
        result=$(logcat -d -s TVRootProbe:I | sed -n "s/.*TVROOTPROBE phase=$phase app_uid=\([0-9][0-9]*\) result=\([a-z0-9-]*\).*/\1 \2/p" | tail -1)
        if [ -n "$result" ]; then
            set -- $result
            [ "$#" -eq 2 ] || return 1
            app_uid=$1
            app_id=$((app_uid % 100000))
            [ "$app_id" -ge 10000 ] && [ "$app_id" -le 19999 ] && [ "$((app_uid / 100000))" -eq "$user" ] || return 1
            echo "TVROOTPROBE phase=$phase app_uid=$app_uid result=$2"
            [ "$2" = "$expected" ] || return 1
            return 0
        fi
        sleep 2
    done
    echo "TVROOT probe result timed out: $phase"
    return 1
}
if [ "$reboot_test" = 0 ]; then
    # Fresh ordinary app, installed in /data/app, with no root permissions or grants.
    if pm path --user "$user" "$package" | grep -q '^package:'; then
        echo 'TVROOT fresh probe unexpectedly already installed'
        exit 1
    fi
    result=$(cmd package install --user "$user" -S "$(stat -c %s "$base/ci-root-probe.apk")" < "$base/ci-root-probe.apk" 2>&1)
    [ "$result" = Success ] || { echo "TVROOT probe install failed"; exit 1; }
    pm path --user "$user" "$package" | grep -q '^package:/data/app/'
    launch_probe before
    probe_result before unavailable 20
    first_uid=$app_uid
    am start -W --user "$user" --windowingMode 1 -n "$manager/.MainActivity"
    ui_wait 'Off. No app can get root.' 8
    ui_click 'Root access'
    ui_wait 'On. Apps you allow can run commands as root.' 8
    echo 'TVROOT manager root switch enabled through UI'
    # Wait for the daemon to attach its standard su client.
    for _ in $(seq 1 20); do command -v su >/dev/null 2>&1 && break; sleep 1; done
    command -v su >/dev/null 2>&1
    launch_probe approve
    ui_wait 'Allow root access to ISO Root Probe?' 4
    ui_click 'Always allow'
    echo 'TVROOT app approval prompt accepted through UI'
    probe_result approve uid0 35
    [ "$app_uid" = "$first_uid" ]
    printf '%s\n' "$app_uid" > "$state/ci-root-probe-uid"
    echo 'TVTEST ordinary-app root UID 0 approved'
else
    # No root switch or prompt is touched on reboot. The same app must retain its grant.
    test -s "$state/ci-root-probe-uid"
    pm path --user "$user" "$package" | grep -q '^package:/data/app/'
    launch_probe reboot
    probe_result reboot uid0 40
    [ "$app_uid" = "$(cat "$state/ci-root-probe-uid")" ]
    echo 'TVTEST ordinary-app root UID 0 persisted'
fi
am force-stop --user "$user" "$package"
input -d 0 keyevent KEYCODE_HOME
am start --user "$user" -a android.intent.action.MAIN -c android.intent.category.HOME
for _ in $(seq 1 40); do
    if dumpsys activity activities | grep -E 'topResumedActivity|mResumedActivity' | grep -q 'local.minipc.arc/com.omeda.arc.MainActivity'; then
        echo 'TVTEST Arc Home resumed after root test'
        exit 0
    fi
    sleep 3
done
echo 'TVROOT failed to return to Arc Home'
exit 1
