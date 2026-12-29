#!/usr/bin/env bash
set -euo pipefail
mkdir -p work/apks evidence
cd work
url=https://downloads.sourceforge.net/project/capivaos/android-17/lineage-pc-microg-20261201-1530.iso
if [[ ! -s base.iso ]]; then curl -fL --retry 3 --max-time 1200 "$url" -o base.iso; fi
echo '0c86cb65f63a266043e9f3907fb7d01d792aadd8856c6b8d0871a326168252cb  base.iso' | sha256sum -c -
profile=../tv/mini-pc
boot_payload=()
if [[ -f "$profile/original-base.tsv" ]]; then
    mkdir -p original-base
    while IFS=$'\t' read -r name source digest; do
        case "$name" in kernel|initrd.img|system.img.gz.part[0-9][0-9]) ;; *) exit 1;; esac
        curl -fL --retry 3 --max-time 900 "$source" -o "original-base/$name"
        printf '%s  %s\n' "$digest" "original-base/$name" | sha256sum -c -
    done < "$profile/original-base.tsv"
    test -s original-base/kernel
    test -s original-base/initrd.img
    cat original-base/system.img.gz.part* | gzip -dc > system.img
    boot_payload=(-map original-base/kernel /lineage/kernel -map original-base/initrd.img /lineage/initrd.img)
else
    xorriso -osirrox on -indev base.iso -extract /lineage/system.img system.img
fi
mountdir=$(mktemp -d)
trap 'if mountpoint -q "$mountdir"; then sudo umount "$mountdir"; fi; rmdir "$mountdir"' EXIT
chmod u+w system.img
extra_bytes=$((1600 * 1024 * 1024))
truncate -s "+$extra_bytes" system.img
sudo e2fsck -pf system.img || [[ $? == 1 ]]
sudo resize2fs system.img
sudo mount -o loop system.img "$mountdir"
sudo find "$mountdir" -type f \( -iname '*iwlwifi*' -o -iname 'iwlmvm*' -o -iname 'iwldvm*' -o -iname 'i915*' -o -iname 'xe.ko*' -o -iname '*drv_video*' -o -name 'media_codecs*.xml' -o -iname '*iris*' -o -iname '*crocus*' -o -iname '*vulkan.intel*' \) -printf '%P\n' | sort | tee ../evidence/intel-inventory.txt
target="$mountdir/system/etc/tv-apks"
sudo mkdir -p "$target"
sudo install -m 0644 "$profile/arc-tv.apk" "$target/arc-tv.apk"
if [[ -f "$profile/public-profile.tsv" ]]; then
    IFS=$'\t' read -r payload_url payload_hash < "$profile/public-profile.tsv"
    curl -fL --retry 3 --max-time 600 "$payload_url" -o lenovo-profile.tar.gz
    echo "$payload_hash  lenovo-profile.tar.gz" | sha256sum -c -
    mkdir -p lenovo-profile
    tar -xzf lenovo-profile.tar.gz -C lenovo-profile --no-same-owner --no-same-permissions
    test -s lenovo-profile/profile/prefs.xml
    python3 "$profile/seed-lenovo-defaults.py" lenovo-profile/profile/prefs.xml
    test -s lenovo-profile/apks/com.donnnno.arcticons/base.apk
    sudo cp -R lenovo-profile "$target/"
    sudo install -m 0644 "$profile/lenovo-arc-layout.sqlite" "$target/lenovo-profile/profile/layout.sqlite"
    sudo install -m 0644 "$profile/apply-public-profile.sh" "$target/"
    sudo install -m 0644 "$profile/install-public-apps.sh" "$target/"
    cp lenovo-profile/packages.txt ../evidence/captured-packages.txt
    echo 'arcticons staged from Lenovo profile' >> ../evidence/apps.txt
else
    sudo install -m 0644 "$profile/arc-icon-match-shortcut.apk" "$target/arc-icon-match-shortcut.apk"
    sudo install -d -m 0755 "$target/arc-wallpapers"
    sudo install -m 0644 "$profile"/wallpapers/*.jpg "$target/arc-wallpapers/"
fi
sudo install -m 0644 "$profile/install-grub.sh" "$target/install-grub.sh"
sudo install -m 0644 "$profile/seed-arc-banners.sh" "$target/seed-arc-banners.sh"
sudo install -d -m 0755 "$target/grub-theme" "$target/arc-banners"
sudo cp -R "$profile/grub/"{*.txt,*.png,*.pf2,installed-header.cfg,installed-menu.awk,icons,x86_64-efi} "$target/grub-theme/"
sudo install -m 0644 "$profile"/arc-banners/*.png "$target/arc-banners/"
overlays="$mountdir/system/product/overlay"
sudo install -m 0644 "$profile"/overlays/*.apk "$overlays/"
keys="$mountdir/system/usr/keylayout/Generic.kl"
sudo sed -Ei 's/^(key[[:space:]]+1[[:space:]]+)ESCAPE$/\1BACK/; s/^(key[[:space:]]+102[[:space:]]+)MOVE_HOME$/\1HOME/' "$keys"
grep -Eq '^key[[:space:]]+1[[:space:]]+BACK$' "$keys"
grep -Eq '^key[[:space:]]+102[[:space:]]+HOME$' "$keys"
codec="$mountdir/system/vendor/etc/media_codecs.xml"
if [[ -f "$codec" ]]; then
    python3 "$profile/merge-codecs.py" "$codec" "$profile/media_codecs.xml" > media-codecs-merged.xml
else
    cp "$profile/media_codecs.xml" media-codecs-merged.xml
fi
sudo install -m 0644 media-codecs-merged.xml "$codec"
if [[ ! -f "$profile/public-profile.tsv" ]]; then
while IFS=$'\t' read -r name url digest; do
    # F-Droid already ships in the base. Preserve the publisher signature.
    [[ "$name" == org.fdroid.fdroid ]] && continue
    file="apks/$name.apk"
    if ! printf '%s  %s\n' "$digest" "$file" | sha256sum -c --status; then
        curl -A 'Mozilla/5.0' -fsSL --retry 3 --max-time 300 "$url" -o "$file" || {
            [[ "$url" == https://f-droid.org/repo/* ]] || exit 1
            curl -fsSL --retry 2 "https://ftp.fau.de/fdroid/repo/${url##*/}" -o "$file"
        }
    fi
    echo "$digest  $file" | sha256sum -c -
    abi=$(unzip -Z1 "$file" | awk -F/ '$1=="lib"{print $2}' | sort -u | xargs)
    if [[ -n "$abi" && " $abi " != *' x86_64 '* ]] &&
        [[ "$name" != smarttube || " $abi " != *' x86 '* ]]; then
        echo "$name skipped: $abi" | tee -a ../evidence/apps.txt
        continue
    fi
    sudo install -m 0644 "$file" "$target/$name.apk"
    echo "$name staged ($abi)" | tee -a ../evidence/apps.txt
done < ../tv/apps.tsv
fi
bash ../tv/easy-install/build.sh "$PWD/easy-installer.apk"
sudo install -m 0644 easy-installer.apk "$target/easy-installer.bin"
sudo install -m 0644 ../tv/easy-install/session.sh "$target/easy-session.sh"
bash ../tv/easy-install/bundle-storage.sh storage
sudo cp -R storage "$target/"
sudo install -m 0644 ../tv/easy-install/storage.sh "$target/storage.sh"
if [[ ! -f "$profile/public-profile.tsv" ]]; then
test -s "$target/monet.apk"
test -s "$target/minimalist-icons.apk"
test -s "$target/projectivy-icons.apk"
sudo install -d -m 0755 "$target/wallpapers"
while IFS=$'\t' read -r name url digest; do
    curl -fsSL --retry 3 --max-time 120 "$url" -o wallpaper.tmp
    echo "$digest  wallpaper.tmp" | sha256sum -c -
    sudo install -m 0644 wallpaper.tmp "$target/wallpapers/$name"
    echo "$digest  $name" >> ../evidence/wallpapers.sha256
done < ../tv/wallpapers.tsv
python3 ../tv/monet-theme.py > monet-theme.pb
sudo install -m 0644 monet-theme.pb "$target/monet-theme.pb"
fi
sudo install -m 0644 ../tv/first-boot.sh "$target/first-boot.sh"
cc -static -O2 -Wall -Wextra -Werror "$profile/arc-remote-back.c" -o arc-remote-back
sudo install -m 0755 arc-remote-back "$target/arc-remote-back"
sudo install -m 0644 "$profile/arc-remote-back.sh" "$target/arc-remote-back.sh"
sudo install -m 0644 "$profile/arc-wifi-idle.sh" "$target/arc-wifi-idle.sh"
sudo install -m 0644 "$profile/arc-remote-back.rc" "$mountdir/system/etc/init/arc-remote-back.rc"
sudo install -m 0644 ../tv/install-ci-guest.sh "$target/install-ci-guest.sh"
printf '%s\n' 'on property:sys.boot_completed=1' '    exec_background u:r:shell:s0 root root -- /system/bin/sh /system/etc/tv-apks/first-boot.sh' | sudo tee "$mountdir/system/etc/init/tv-setup.rc" >/dev/null
test -s "$mountdir/system/etc/init/tv-setup.rc"
(
    cd "$mountdir"
    find system/etc/tv-apks system/etc/init/tv-setup.rc system/etc/init/arc-remote-back.rc -print | while read -r entry; do
        printf 'ea_set /%s security.selinux "u:object_r:system_file:s0"\n' "$entry"
    done
    for overlay in TvFullscreen TvHideNavigation TvBootOwner; do
        printf 'ea_set /system/product/overlay/%s.apk security.selinux "u:object_r:system_file:s0"\n' "$overlay"
    done
    printf '%s\n' 'ea_set /system/vendor/etc/media_codecs.xml security.selinux "u:object_r:vendor_configs_file:s0"'
) > labels.txt
sudo umount "$mountdir"
sudo debugfs -w -f labels.txt system.img
sudo e2fsck -pf system.img || [[ $? == 1 ]]
sudo resize2fs -M system.img
for cfg in grub loopback; do
    xorriso -osirrox on -indev base.iso -extract "/boot/grub/$cfg.cfg" "$cfg.original"
    python3 ../tv/installer-menu.py "$cfg.original" > "$cfg.cfg"
done
maintenance=()
if [[ -s Arc-TV-Remote-Back-Update.tar ]]; then
    sha256sum -c Arc-TV-Remote-Back-Update.sha256
    maintenance=(-map Arc-TV-Remote-Back-Update.tar /arc-maintenance/Arc-TV-Remote-Back-Update.tar
                 -map Arc-TV-Remote-Back-Update.sha256 /arc-maintenance/Arc-TV-Remote-Back-Update.sha256
                 -map Arc-TV-Maintenance-Certificate.der /arc-maintenance/Arc-TV-Maintenance-Certificate.der)
fi
xorriso -indev base.iso -outdev ../Android-TV-Intel-Installer.iso -compliance iso_9660_level=3 -map grub.cfg /boot/grub/grub.cfg -map loopback.cfg /boot/grub/loopback.cfg -map system.img /lineage/system.img "${boot_payload[@]}" "${maintenance[@]}" -boot_image any replay -commit
cd ..
sha256sum Android-TV-Intel-Installer.iso | tee evidence/sha256.txt
xorriso -indev Android-TV-Intel-Installer.iso -report_el_torito plain -report_system_area plain > evidence/boot-layout.txt
