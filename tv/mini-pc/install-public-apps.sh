#!/system/bin/sh
# Install the captured publisher APK sets once per interactive user.
user=$1
state=$2
app_root=/system/etc/tv-apks/lenovo-profile/apks
failed=0
for directory in "$app_root/"*; do
    [ -d "$directory" ] || continue
    package=${directory##*/}
    [ -f "$state/lenovo-app.$package" ] && continue
    set -- "$directory/"*.apk
    [ -f "$1" ] || continue
    if [ "$#" -eq 1 ]; then
        result=$(cmd package install -r --user "$user" -S "$(stat -c %s "$1")" < "$1" 2>&1)
    else
        result=
        session=$(cmd package install-create -r --user "$user" | sed -n 's/.*\[\([0-9][0-9]*\)\].*/\1/p')
        if [ -n "$session" ]; then
            ok=yes
            for apk in "$@"; do
                response=$(cmd package install-write -S "$(stat -c %s "$apk")" "$session" "${apk##*/}" - < "$apk" 2>&1)
                case "$response" in Success*) ;; *) ok=no; break;; esac
            done
            if [ "$ok" = yes ]; then
                result=$(cmd package install-commit "$session" 2>&1)
            else
                cmd package install-abandon "$session" >/dev/null 2>&1
                result=$response
            fi
        fi
    fi
    log -t TvSetup "$package $result"
    if [ "$result" = Success ]; then
        touch "$state/lenovo-app.$package"
    else
        log -t TvSetup "Lenovo package install failed: $package"
        failed=1
    fi
done

exit "$failed"
