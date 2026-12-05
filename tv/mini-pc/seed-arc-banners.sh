#!/system/bin/sh
set -eu
user=$1
case "$user" in ''|*[!0-9]*) exit 1;; esac
root="/data/user/$user/local.minipc.arc"
dest="$root/app_flutter/arcticons-tv-15.4.7"
prefs="$root/shared_prefs/FlutterSharedPreferences.xml"
source=/system/etc/tv-apks/arc-banners
owner=$(stat -c '%u:%g' "$root")
context=$(ls -Zd "$root" | awk '{print $1}')
[ -n "$context" ]

for directory in "$root/app_flutter" "$root/shared_prefs" "$dest"; do
    if [ ! -d "$directory" ]; then
        mkdir -m 700 "$directory"
        chown "$owner" "$directory"
        chcon "$context" "$directory"
    fi
done
for file in "$source/"*.png; do
    name=${file##*/}
    case "${name%.png}" in ''|*[!a-zA-Z0-9._-]*) exit 1;; esac
    target="$dest/$name"
    if [ ! -f "$target" ]; then
        cp "$file" "$target"
        chown "$owner" "$target"
        chmod 600 "$target"
        chcon "$context" "$target"
    fi
done

tmp=$(mktemp "$root/shared_prefs/.arcticons.XXXXXX")
trap 'rm -f "$tmp"' EXIT
{
    if [ -f "$prefs" ]; then
        grep -q '</map>' "$prefs"
        sed '/<\/map>/d' "$prefs"
    else
        printf '%s\n' '<?xml version="1.0" encoding="utf-8" standalone="yes"?>' '<map>'
    fi
    for file in "$dest/"*.png; do
        name=${file##*/}
        key="flutter.custom_banner_${name%.png}"
        if [ ! -f "$prefs" ] || ! grep -Fq "name=\"$key\"" "$prefs"; then
            printf '    <string name="%s">%s</string>\n' "$key" "$file"
        fi
    done
    printf '%s\n' '</map>'
} > "$tmp"
chown "$owner" "$tmp"
chmod 600 "$tmp"
chcon "$context" "$tmp"
mv "$tmp" "$prefs"
