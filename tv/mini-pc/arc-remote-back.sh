#!/system/bin/sh
# The rooted TV boot uses this helper. Production uses the input reader fix.
[ "$(getenforce)" = Permissive ] || exit 0
while :; do
    for input in /dev/input/event*; do
        if /system/etc/tv-apks/arc-remote-back "$input"; then
            log -t ArcRemote "Enabled cursor-mode Back on $input"
        fi
    done
    sleep 5
done
