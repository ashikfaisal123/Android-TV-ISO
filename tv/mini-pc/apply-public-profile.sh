#!/system/bin/sh
set -eu
user=$1
state=$2
case "$user" in ''|*[!0-9]*) exit 1;; esac
source=/system/etc/tv-apks/lenovo-profile
root="/data/user/$user/local.minipc.arc"
owner=$(stat -c '%u:%g' "$root")
context=$(ls -Zd "$root" | awk '{print $1}')
[ -n "$context" ]

seed_dir() {
    if [ ! -d "$1" ]; then
        mkdir -m 700 "$1"
        chown "$owner" "$1"
        chcon "$context" "$1"
    fi
}

seed_file() {
    [ -e "$2" ] && return 0
    temporary="$2.arc-public-tmp"
    cp "$1" "$temporary"
    chown "$owner" "$temporary"
    chmod 600 "$temporary"
    chcon "$context" "$temporary"
    mv "$temporary" "$2"
}

if [ ! -f "$state/lenovo-profile" ]; then
    seed_dir "$root/files"
    seed_dir "$root/app_flutter"
    seed_dir "$root/shared_prefs"
    media="$root/files/arc-public-media"
    seed_dir "$media"
    for kind in pictures videos banners; do
        [ -d "$source/profile/$kind" ] || continue
        seed_dir "$media/$kind"
        for file in "$source/profile/$kind/"*; do
            [ -f "$file" ] || continue
            seed_file "$file" "$media/$kind/${file##*/}"
        done
    done
    [ ! -f "$source/profile/wallpaper" ] ||
        seed_file "$source/profile/wallpaper" "$root/app_flutter/wallpaper"
    [ ! -f "$source/profile/arc_saver_image" ] ||
        seed_file "$source/profile/arc_saver_image" "$root/files/arc_saver_image"
    [ ! -f "$source/profile/arc_saver_video" ] ||
        seed_file "$source/profile/arc_saver_video" "$root/files/arc_saver_video"
    prefs="$root/shared_prefs/FlutterSharedPreferences.xml"
    if [ ! -e "$prefs" ]; then
        seed="$root/shared_prefs/.lenovo-profile"
        sed "s/@ARC_USER@/$user/g" "$source/profile/prefs.xml" > "$seed"
        seed_file "$seed" "$prefs"
        rm "$seed"
    fi
    # Never silently count pre-existing/different preferences as an imported profile.
    sed "s/@ARC_USER@/$user/g" "$source/profile/prefs.xml" > "$state/lenovo-prefs.expected"
    cmp "$state/lenovo-prefs.expected" "$prefs"
    rm "$state/lenovo-prefs.expected"
    touch "$state/lenovo-profile"
fi
