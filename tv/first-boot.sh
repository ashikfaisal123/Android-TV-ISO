#!/system/bin/sh
# Apply defaults once to each interactive user. Keep removed apps removed.
user=$(am get-current-user)
tries=0
while [ "$user" = 0 ] && [ "$(getprop ro.fw.mu.headless_system_user)" = true ]; do
    sleep 3
    user=$(am get-current-user)
    tries=$((tries+1))
    [ "$tries" -lt 300 ] || exit 1
done
case "$user" in ''|*[!0-9]*) exit 1;; esac
state=/data/local/tv-setup/$user
mkdir -p "$state" || exit 1
for file in /system/etc/tv-apks/*.apk; do
    name=${file##*/}
    [ -e "$state/$name" ] && continue
    result=$(cat "$file" | cmd package install -r --user "$user" -S "$(stat -c %s "$file")" 2>&1)
    log -t TvSetup "$name $result"
    [ "$result" = Success ] && touch "$state/$name"
done
if [ ! -f "$state/display" ]; then
    pm grant --user "$user" com.farmerbb.secondscreen.free android.permission.WRITE_SECURE_SETTINGS
    wm size 1920x1080 && touch "$state/display"
    settings put global enable_freeform_support 0
    settings put global force_desktop_mode_on_external_displays 0
    # 1 = WINDOWING_MODE_FULLSCREEN
    wm set-display-windowing-mode -d 0 1
fi
if [ ! -f "$state/home" ]; then
    home=$(cmd package resolve-activity --brief --user "$user" -a android.intent.action.MAIN -c android.intent.category.HOME -p com.omeda.arc | tail -1)
    case "$home" in com.omeda.arc/*)
        cmd package set-home-activity --user "$user" "$home" &&
        am start --user "$user" -a android.intent.action.MAIN -c android.intent.category.HOME &&
        touch "$state/home";;
    esac
fi

# Only the isolated CI guest sets this kernel boot property.
if [ "$(getprop ro.boot.tvtest)" = 1 ]; then
    {
        echo "TVTEST boot_completed=$(getprop sys.boot_completed) user=$user"
        cat /proc/version
        wm size
        wm get-display-windowing-mode
        cmd package list packages -3 --user "$user"
        am start --user "$user" -a android.settings.SETTINGS
        sleep 3
        input keyevent KEYCODE_HOME
        sleep 5
        dumpsys activity activities | grep -m 2 -E 'topResumedActivity|mResumedActivity'
        echo "TVTEST_END"
    } > /dev/ttyS0 2>&1
fi
