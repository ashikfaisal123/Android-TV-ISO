#!/usr/bin/env bash
set -euo pipefail
mkdir -p work/apks evidence
cd work
url=https://downloads.sourceforge.net/project/capivaos/android-17/lineage-pc-microg-20261201-1121.iso
curl -fL --retry 3 --max-time 1200 "$url" -o base.iso
echo '0f6faccf5fb63b99f70dc7523db6492c20be6f66d9fbb263ba318e7049766441  base.iso' | sha256sum -c -
xorriso -osirrox on -indev base.iso -extract /lineage/system.img system.img
mountdir=$(mktemp -d)
trap 'if mountpoint -q "$mountdir"; then sudo umount "$mountdir"; fi; rmdir "$mountdir"' EXIT
truncate -s +1600M system.img
sudo e2fsck -pf system.img || [[ $? == 1 ]]
sudo resize2fs system.img
sudo mount -o loop system.img "$mountdir"
target="$mountdir/system/etc/tv-apks"
sudo mkdir -p "$target"
while IFS=$'\t' read -r name url digest; do
    # F-Droid already ships in the base. Preserve the publisher signature.
    [[ "$name" == org.fdroid.fdroid ]] && continue
    file="apks/$name.apk"
    curl -fsSL --retry 3 --max-time 300 "$url" -o "$file" || {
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
test -s "$target/arc.apk"
sudo install -m 0644 ../tv/first-boot.sh "$target/first-boot.sh"
# Use the same SELinux file type as adjacent system configuration.
sudo find "$target" -exec chcon --reference="$mountdir/system/etc/hosts" {} + || sudo find "$target" -exec setfattr -n security.selinux -v 'u:object_r:system_file:s0' {} +
printf '%s\n' 'on property:sys.boot_completed=1' '    exec_background u:r:shell:s0 root root -- /system/bin/sh /system/etc/tv-apks/first-boot.sh' | sudo tee "$mountdir/system/etc/init/tv-setup.rc" >/dev/null
sudo chcon --reference="$mountdir/system/etc/hosts" "$mountdir/system/etc/init/tv-setup.rc" || sudo setfattr -n security.selinux -v 'u:object_r:system_file:s0' "$mountdir/system/etc/init/tv-setup.rc"
test -s "$mountdir/system/etc/init/tv-setup.rc"
sudo umount "$mountdir"
sudo e2fsck -pf system.img || [[ $? == 1 ]]
sudo resize2fs -M system.img
xorriso -indev base.iso -outdev ../Android-TV-Intel-Live-Test.iso -compliance iso_9660_level=3 -map system.img /lineage/system.img -boot_image any replay -commit
cd ..
sha256sum Android-TV-Intel-Live-Test.iso | tee evidence/sha256.txt
xorriso -indev Android-TV-Intel-Live-Test.iso -report_el_torito plain -report_system_area plain > evidence/boot-layout.txt
