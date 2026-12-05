set -eu
user=10
app=com.omeda.arc
root=/data/user/$user/$app
prefs="$root/shared_prefs/FlutterSharedPreferences.xml"
dest="$root/app_flutter/arcticons-tv-15.4.7"
test -f "$prefs"
test ! -e "$dest"
backup="$root/shared_prefs/FlutterSharedPreferences.before-arcticons.xml"
test ! -e "$backup"
am force-stop --user "$user" "$app"
cp -p "$prefs" "$backup"
mkdir -m 700 "$dest"
tar -xf /data/local/tmp/arc-banners.tar -C "$dest"
owner=$(stat -c '%u:%g' "$prefs")
ctx=$(ls -Zd "$root/app_flutter" | awk '{print $1}')
chown "$owner" "$dest" "$dest"/*.png "$backup"
chmod 600 "$dest"/*.png
chcon "$ctx" "$dest" "$dest"/*.png "$backup"
expected=$(find "$dest" -maxdepth 1 -type f -name '*.png' | wc -l)
test "$expected" -eq 44
tmp=$(mktemp "$root/shared_prefs/.arcticons.XXXXXX")
awk -v dir="$dest" '
BEGIN {
    cmd = "ls " dir "/*.png"
    while ((cmd | getline path) > 0) {
        package = path
        sub(/^.*\//, "", package)
        sub(/\.png$/, "", package)
        banners["flutter.custom_banner_" package] = path
    }
    close(cmd)
}
/<\/map>/ {
    for (key in banners)
        printf "    <string name=\"%s\">%s</string>\n", key, banners[key]
}
{
    if (match($0, /name="flutter\.custom_banner_[^"]+"/)) {
        key = substr($0, RSTART + 6, RLENGTH - 7)
        if (key in banners) next
    }
    print
}' "$prefs" > "$tmp"
test "$(grep -c "$dest/" "$tmp")" -eq "$expected"
chown "$owner" "$tmp"
chmod 660 "$tmp"
chcon "$(ls -Zd "$prefs" | awk '{print $1}')" "$tmp"
mv "$tmp" "$prefs"
am start --user "$user" -a android.intent.action.MAIN -c android.intent.category.HOME -n "$app/.MainActivity"
echo "Applied $expected Arc banners"