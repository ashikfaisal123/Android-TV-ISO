#!/system/bin/sh
# Keep wireless connections available while Android blanks the display.
[ "$(getenforce)" = Permissive ] || exit 0

settings put global wifi_suspend_optimizations_enabled 0
[ -w /sys/power/wake_lock ] && [ -w /sys/power/wake_unlock ] || exit 0
while :; do
    wifi=$(settings get global wifi_on)
    bluetooth=$(settings get global bluetooth_on)
    if [ "$wifi" = 1 ] || [ "$bluetooth" = 1 ]; then
        if ! grep -qw arc_wifi_idle /sys/power/wake_lock; then
            echo arc_wifi_idle > /sys/power/wake_lock
        fi
    elif grep -qw arc_wifi_idle /sys/power/wake_lock; then
        echo arc_wifi_idle > /sys/power/wake_unlock
    fi
    if [ "$wifi" = 1 ] && [ -x /system/bin/iw ]; then
        for interface in $(/system/bin/iw dev | awk '$1 == "Interface" { print $2 }'); do
            if /system/bin/iw dev "$interface" get power_save 2>/dev/null | grep -q 'Power save: on'; then
                /system/bin/iw dev "$interface" set power_save off
            fi
        done
    fi
    sleep 15
done
