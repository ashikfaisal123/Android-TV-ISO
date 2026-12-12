#!/usr/bin/env bash
set -euo pipefail
payload=${1:?production payload directory required}
profile=${2:?Arc profile directory required}
stage=${3:?installer staging directory required}
for file in kernel initrd.img system.img; do
    [[ -f "$payload/$file" && -s "$payload/$file" && ! -L "$payload/$file" ]]
done
mounted=$(mktemp -d)
cleanup() {
    if mountpoint -q "$mounted"; then sudo umount "$mounted"; fi
    rmdir "$mounted"
}
trap cleanup EXIT
sudo mount -o loop,ro "$payload/system.img" "$mounted"
sudo python3 ../tv/check-unrooted-system.py "$mounted"
sudo cmp "$profile/arc-tv.apk" "$mounted/system/app/ArcTvHome/ArcTvHome.apk"
sudo cmp "$profile/arc-icon-match-shortcut.apk" "$mounted/system/app/ArcIconMatchShortcut/ArcIconMatchShortcut.apk"
sudo cmp apks/arcticons.apk "$mounted/system/app/ArcTvArcticons/ArcTvArcticons.apk"
sudo diff -qr "$profile/wallpapers" "$mounted/system/etc/tv-apks/arc-wallpapers"
sudo diff -qr "$profile/arc-banners" "$mounted/system/etc/tv-apks/arc-banners"
for overlay in TvFullscreen TvHideNavigation TvBootOwner; do
    sudo cmp "$profile/overlays/$overlay.apk" "$mounted/system/product/overlay/$overlay.apk"
done
sudo install -d -m 0755 "$stage/payload"
for file in kernel initrd.img system.img; do
    sudo install -m 0644 "$payload/$file" "$stage/payload/$file"
done
(cd "$stage/payload"; sha256sum kernel initrd.img system.img) |
    sudo tee "$stage/payload/SHA256SUMS"
sudo install -m 0644 ../tools/dual-boot/installed-menu.sh \
    ../tools/dual-boot/provision-payload.sh ../tv/easy-install/install-unrooted.sh "$stage/"
