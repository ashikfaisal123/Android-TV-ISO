#!/system/bin/sh
# Keep the rooted mini PC online while Android blanks the display.
[ "$(getenforce)" = Permissive ] || exit 0
[ -x /system/bin/iw ] && [ -w /sys/power/wake_lock ] || exit 0

settings put global wifi_suspend_optimizations_enabled 0
while :; do
    if /system/bin/iw dev wlan0 get power_save 2>/dev/null | grep -q 'Power save:'; then
        if ! grep -qw arc_wifi_idle /sys/power/wake_lock; then
            echo arc_wifi_idle > /sys/power/wake_lock
        fi
        if /system/bin/iw dev wlan0 get power_save 2>/dev/null | grep -q 'Power save: on'; then
            /system/bin/iw dev wlan0 set power_save off
        fi
    elif grep -qw arc_wifi_idle /sys/power/wake_lock; then
        echo arc_wifi_idle > /sys/power/wake_unlock
    fi
    sleep 15
done
