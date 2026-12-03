#!/usr/bin/env bash
set -euo pipefail
mkdir -p work/apks evidence
cd work
url=https://downloads.sourceforge.net/project/capivaos/android-17/lineage-pc-microg-20261201-1530.iso
if [[ ! -s base.iso ]]; then curl -fL --retry 3 --max-time 1200 "$url" -o base.iso; fi
echo '0c86cb65f63a266043e9f3907fb7d01d792aadd8856c6b8d0871a326168252cb  base.iso' | sha256sum -c -
xorriso -osirrox on -indev base.iso -extract /lineage/system.img system.img
mountdir=$(mktemp -d)
trap 'if mountpoint -q "$mountdir"; then sudo umount "$mountdir"; fi; rmdir "$mountdir"' EXIT
chmod u+w system.img
truncate -s +1600M system.img
sudo e2fsck -pf system.img || [[ $? == 1 ]]
sudo resize2fs system.img
sudo mount -o loop system.img "$mountdir"
sudo find "$mountdir" -type f \( -iname '*iwlwifi*' -o -iname 'iwlmvm*' -o -iname 'iwldvm*' -o -iname 'i915*' -o -iname 'xe.ko*' -o -iname '*drv_video*' -o -name 'media_codecs*.xml' -o -iname '*iris*' -o -iname '*crocus*' -o -iname '*vulkan.intel*' \) -printf '%P\n' | sort | tee ../evidence/intel-inventory.txt
target="$mountdir/system/etc/tv-apks"
sudo mkdir -p "$target"
while IFS=$'\t' read -r name url digest; do
    # F-Droid already ships in the base. Preserve the publisher signature.
    [[ "$name" == org.fdroid.fdroid ]] && continue
    file="apks/$name.apk"
    curl -A 'Mozilla/5.0' -fsSL --retry 3 --max-time 300 "$url" -o "$file" || {
        [[ "$url" == https://f-droid.org/repo/* ]] || exit 1
        curl -fsSL --retry 2 "https://ftp.fau.de/fdroid/repo/${url##*/}" -o "$file"
    }
    echo "$digest  $file" | sha256sum -c -
    abi=$(unzip -Z1 "$file" | awk -F/ '$1=="lib"{print $2}' | sort -u | xargs)
    if [[ -n "$abi" && " $abi " != *' x86_64 '* ]]; then
        echo "$name skipped: $abi" | tee -a ../evidence/apps.txt
        continue
    fi
    sudo install -m 0644 "$file" "$target/$name.apk"
    echo "$name staged ($abi)" | tee -a ../evidence/apps.txt
done < ../tv/apps.tsv
bash ../tv/easy-install/build.sh "$PWD/easy-installer.apk"
sudo install -m 0644 easy-installer.apk "$target/easy-installer.bin"
sudo install -m 0644 ../tv/easy-install/session.sh "$target/easy-session.sh"
bash ../tv/easy-install/bundle-storage.sh storage
sudo cp -R storage "$target/"
sudo install -m 0644 ../tv/easy-install/storage.sh "$target/storage.sh"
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
sudo install -m 0644 ../tv/first-boot.sh "$target/first-boot.sh"
sudo install -m 0644 ../tv/install-ci-guest.sh "$target/install-ci-guest.sh"
printf '%s\n' 'on property:sys.boot_completed=1' '    exec_background u:r:shell:s0 root root -- /system/bin/sh /system/etc/tv-apks/first-boot.sh' | sudo tee "$mountdir/system/etc/init/tv-setup.rc" >/dev/null
test -s "$mountdir/system/etc/init/tv-setup.rc"
(
    cd "$mountdir"
    find system/etc/tv-apks system/etc/init/tv-setup.rc -print | while read -r entry; do
        printf 'ea_set /%s security.selinux "u:object_r:system_file:s0"\n' "$entry"
    done
) > labels.txt
sudo umount "$mountdir"
sudo debugfs -w -f labels.txt system.img
sudo e2fsck -pf system.img || [[ $? == 1 ]]
sudo resize2fs -M system.img
for cfg in grub loopback; do
    xorriso -osirrox on -indev base.iso -extract "/boot/grub/$cfg.cfg" "$cfg.original"
    python3 ../tv/installer-menu.py "$cfg.original" > "$cfg.cfg"
done
xorriso -indev base.iso -outdev ../Android-TV-Intel-Installer.iso -compliance iso_9660_level=3 -map grub.cfg /boot/grub/grub.cfg -map loopback.cfg /boot/grub/loopback.cfg -map system.img /lineage/system.img -boot_image any replay -commit
cd ..
sha256sum Android-TV-Intel-Installer.iso | tee evidence/sha256.txt
xorriso -indev Android-TV-Intel-Installer.iso -report_el_torito plain -report_system_area plain > evidence/boot-layout.txt
