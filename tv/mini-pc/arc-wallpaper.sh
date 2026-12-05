#!/system/bin/sh
pkg=local.minipc.arc
export LC_ALL=C
rotate() {
    mode="$1"
    force="$2"
    [ -d "$dest" ] || return 1
    metadata=$(stat -c '%u:%g' "$dest") || return 1
    context=$(ls -Zd "$dest" | awk '{print $1}') || return 1
    wallpaper="$dest/wallpaper"
    state="$dest/.tv-last-auto-wallpaper"
    signature=
    if [ -f "$wallpaper" ]; then
        signature=$(stat -c '%i:%s:%y' "$wallpaper") || return 1
        if [ "$force" != yes ] && { [ ! -f "$state" ] || [ "$(cat "$state")" != "$signature" ]; }; then
            return 1
        fi
    fi
    current=
    [ ! -f "$dest/wallpaper" ] || current=$(sha256sum "$dest/wallpaper" | cut -d ' ' -f1)
    choice=$(for file in "$photos"/*; do
        case "$file" in *.jpg|*.jpeg|*.png|*.webp|*.JPG|*.JPEG|*.PNG|*.WEBP) ;; *) continue ;; esac
        [ -f "$file" ] || continue
        hash=$(sha256sum "$file" | cut -d ' ' -f1)
        if [ "$hash" = "$current" ]; then
            printf '1%s\n' "$file"
        else
            printf '0%s\n' "$file"
        fi
    done | awk -v mode="$mode" -v seed="$(od -An -N4 -tu4 /dev/urandom)" '
        BEGIN { srand(seed) }
        /^1/ { passed = 1; next }
        /^0/ {
            path = substr($0, 2)
            if (!first) first = path
            if (mode == "ordered" && passed && !after) after = path
            if (rand() < 1 / ++count) random = path
        }
        END {
            if (mode == "ordered") print (after ? after : first)
            else print random
        }')
    [ -n "$choice" ] || return 1
    tmp=$(mktemp "$dest/.tv-wallpaper.XXXXXX") || return 1
    if ! (cat "$choice" > "$tmp" && chmod 600 "$tmp" && chown "$metadata" "$tmp" && chcon "$context" "$tmp"); then
        rm -f "$tmp"
        return 1
    fi
    if [ "$(stat -c '%i:%s:%y' "$wallpaper" 2>/dev/null)" != "$signature" ]; then
        rm -f "$tmp"
        return 1
    fi
    if ! mv "$tmp" "$wallpaper"; then
        rm -f "$tmp"
        return 1
    fi
    stat -c '%i:%s:%y' "$wallpaper" > "$state" || return 1
    # Arc observes atomic changes to the wallpaper file.
    log -t TvHome "Arc wallpaper: ${choice##*/}"
}
while :; do
    user=$(am get-current-user)
    case "$user" in ''|0|*[!0-9]*) sleep 10; continue;; esac
    photos="/data/media/$user/Pictures/Arc-TV-Dark"
    home=$(cmd package resolve-activity --brief --user "$user" -a android.intent.action.MAIN -c android.intent.category.HOME | tail -1)
    case "$home" in
        local.minipc.arc/*) ;;
        *) sleep 10; continue;;
    esac
    dest="/data/user/$user/$pkg/app_flutter"
    config="$dest/rotation.conf"
    request="$dest/.tv-rotation-request"
    if [ "$(am get-current-user)" = "$user" ] && [ -d "$dest" ]; then
        mode=shuffle
        minutes=60
        token=
        action=
        if [ -f "$config" ]; then
            read -r mode minutes token action < "$config"
        fi
        case "$mode" in shuffle|ordered|off) ;; *) mode=shuffle ;; esac
        case "$minutes" in 5|15|30|60|120|240|720|1440) ;; *) minutes=60 ;; esac
        if [ -n "$token" ] && [ "$token" != "$(cat "$request" 2>/dev/null)" ]; then
            if [ "$action" = next ] || { [ "$action" = apply ] && [ "$mode" != off ]; }; then
                if rotate "$mode" yes; then
                    printf '%s\n' "$token" > "$request"
                fi
            else
                printf '%s\n' "$token" > "$request"
            fi
        elif [ "$mode" != off ]; then
            last=$(stat -c %Y "$dest/wallpaper" 2>/dev/null) || last=0
            now=$(date +%s)
            if [ "$((now - last))" -ge "$((minutes * 60))" ]; then
                rotate "$mode" no || :
            fi
        fi
    fi
    sleep 10
done
