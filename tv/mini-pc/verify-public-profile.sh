#!/system/bin/sh
# Installed, per-user package versions and media content; never expose preferences in logs.
set -eu
user=$1
state=$2
source=/system/etc/tv-apks/lenovo-profile
root="/data/user/$user/local.minipc.arc"
prefs="$root/shared_prefs/FlutterSharedPreferences.xml"
test -f "$state/lenovo-profile"
test -s "$prefs"
count=0
while IFS="$(printf '\t')" read -r package version splits; do
    paths=$(pm path --user "$user" "$package") || { echo "TVPROFILE missing package: $package"; exit 1; }
    actual_count=$(printf '%s\n' "$paths" | grep -c '^package:' || true)
    actual=$(dumpsys package "$package" | sed -n 's/^ *versionCode=\([0-9][0-9]*\).*$/\1/p' | head -n 1)
    if [ "$actual" != "$version" ] || [ "$actual_count" != "$splits" ]; then
        echo "TVPROFILE package mismatch: $package expected=$version/$splits actual=$actual/$actual_count"
        exit 1
    fi
    # Check the exact installed APK bytes, including split APKs.
    expected=$(sha256sum "$source/apks/$package/"*.apk | awk '{print $1}' | sort)
    installed=$(printf '%s\n' "$paths" | sed 's/^package://' | while IFS= read -r path; do sha256sum "$path"; done | awk '{print $1}' | sort)
    [ "$expected" = "$installed" ] || { echo "TVPROFILE APK digest mismatch: $package"; exit 1; }
    count=$((count + 1))
    echo "TVPROFILE installed $package version=$actual apks=$actual_count"
done < "$source/expected-apps.tsv"
[ "$count" -eq 30 ]
banners=0
while IFS= read -r key; do
    grep -Fq "name=\"$key\"" "$prefs" || { echo "TVPROFILE missing captured banner key"; exit 1; }
    banners=$((banners + 1))
done < "$source/banner-keys.txt"
[ "$banners" -gt 0 ]
for key in flutter.arc_app_folders flutter.home_icon_pack flutter.home_icon_opacity flutter.arc_saver_background flutter.video_folder_home_uri flutter.video_folder_saver_uri flutter.saver_picture_folder; do
    grep -Fq "name=\"$key\"" "$prefs" || { echo "TVPROFILE missing visual preference: $key"; exit 1; }
done
media=0
for kind in pictures videos banners; do
    [ -d "$source/profile/$kind" ] || continue
    for file in "$source/profile/$kind/"*; do
        [ -f "$file" ] || continue
        cmp "$file" "$root/files/arc-public-media/$kind/${file##*/}" >/dev/null || { echo "TVPROFILE media mismatch: $kind"; exit 1; }
        media=$((media + 1))
    done
done
for item in wallpaper arc_saver_image arc_saver_video; do
    [ -f "$source/profile/$item" ] || continue
    case "$item" in wallpaper) destination="$root/app_flutter/wallpaper";; *) destination="$root/files/$item";; esac
    # Active wallpaper/screensaver images can legitimately rotate after launch;
    # immutable captured source folders are verified above.
    [ -s "$destination" ] || { echo "TVPROFILE missing active media: $item"; exit 1; }
done
[ "$media" -gt 0 ]
echo "TVPROFILE verified packages=$count banner_assignments=$banners media=$media"
