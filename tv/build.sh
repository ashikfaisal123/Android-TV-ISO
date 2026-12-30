#!/usr/bin/env bash
set -euo pipefail
if [[ -n "${TV_UNROOTED_PAYLOAD:-}" ]]; then
    TV_UNROOTED_PAYLOAD=$(realpath -e "$TV_UNROOTED_PAYLOAD")
fi
mkdir -p work/apks evidence
cd work
profile=../tv/mini-pc
build_version=${TV_BUILD_VERSION:-v$(date -u +%Y%m%d-%H%M%SZ)}
[[ "$build_version" =~ ^v[0-9]{8}-[0-9]{6}Z$ ]]
IFS=$'\t' read -r arc_name arc_code arc_release_stamp arc_hash arc_release_url arc_build_stamp arc_source_commit arc_asset_url arc_stamp_kind < "$profile/arc-release.tsv"
[[ "$arc_code" =~ ^[0-9]+$ && "$arc_release_stamp" =~ ^v[0-9]{8}-[0-9]{6}Z$ ]]
printf 'iso_version=%s\niso_source_commit=%s\narc_version=%s\narc_version_code=%s\narc_release_stamp=%s\narc_sha256=%s\narc_release_url=%s\n' \
    "$build_version" "${GITHUB_SHA:-unknown}" "$arc_name" "$arc_code" "$arc_release_stamp" "$arc_hash" "$arc_release_url" > ../evidence/build-version.txt
[[ "$arc_build_stamp" =~ ^v[0-9]{8}-[0-9]{6}Z$ && "$arc_source_commit" =~ ^[0-9a-f]{40}$ && "$arc_hash" =~ ^[0-9a-f]{64}$ && "$arc_stamp_kind" == publisher-declared-build ]]
[[ "$arc_release_url" == "https://github.com/ashikfaisal123/AFLauncher/releases/tag/v$arc_name" ]]
[[ "$arc_asset_url" == https://github.com/ashikfaisal123/AFLauncher/releases/download/v"$arc_name"/* ]]
printf 'arc_build_stamp=%s\narc_build_stamp_kind=%s\narc_source_commit=%s\narc_asset_url=%s\n' \
    "$arc_build_stamp" "$arc_stamp_kind" "$arc_source_commit" "$arc_asset_url" >> ../evidence/build-version.txt
# Use only the pinned exact signed publisher release; never fall back to the historic APK.
arc_apk=arc-release.apk
rm -f "$arc_apk" "$arc_apk.partial"
curl -fL --proto '=https' --proto-redir '=https' --retry 3 --max-time 300 "$arc_asset_url" -o "$arc_apk.partial"
printf '%s  %s\n' "$arc_hash" "$arc_apk.partial" | sha256sum -c -
mv "$arc_apk.partial" "$arc_apk"
# This delivery must use the published, sanitized Lenovo capture, not the generic preset.
IFS=$'\t' read -r payload_url payload_hash < "$profile/public-profile.tsv"
curl -fL --retry 3 --max-time 900 "$payload_url" -o lenovo-profile.tar.gz
echo "$payload_hash  lenovo-profile.tar.gz" | sha256sum -c -
rm -rf lenovo-profile
mkdir -p lenovo-profile
tar -xzf lenovo-profile.tar.gz -C lenovo-profile --no-same-owner --no-same-permissions
test -s lenovo-profile/profile/prefs.xml
test -s lenovo-profile/apks/com.donnnno.arcticons/base.apk
test -s lenovo-profile/packages.txt
# Do not include separately supplied private APKs; this input is the existing public capture.
test ! -e lenovo-profile/apks/app.aksports.live
printf '%s  %s\n' "$arc_hash" "$arc_apk" | sha256sum -c -
# Reconcile the captured launcher and shortcut with the pinned signed release.
for package in local.minipc.arc local.minipc.arciconmatch; do
    rm -rf "lenovo-profile/apks/$package"
    mkdir -p "lenovo-profile/apks/$package"
done
cp "$arc_apk" lenovo-profile/apks/local.minipc.arc/base.apk
cp "$profile/arc-icon-match-shortcut.apk" lenovo-profile/apks/local.minipc.arciconmatch/base.apk
sdk_tools=$(find "$ANDROID_HOME/build-tools" -type f -name aapt | sort -V | tail -1)
test -x "$sdk_tools"
"$sdk_tools" dump badging "$arc_apk" | grep -F "package: name='local.minipc.arc' versionCode='$arc_code' versionName='$arc_name'"
signer="${sdk_tools%/*}/apksigner"
# Compare actual APK signer certificate digests rather than report text.
# In particular, a source-stamp certificate is not the APK signing certificate.
apk_signer_digest() {
    local apk=$1 report=$2 out=$3
    "$signer" verify --print-certs "$apk" > "$report" || return 1
    sed -nE 's/^(Signer #[0-9]+|V[1-4](\.[0-9]+)? Signer:|V[1-4](\.[0-9]+)? Signer #[0-9]+:) certificate SHA-256 digest:[[:space:]]*([[:xdigit:]]{64})[[:space:]]*$/\4/p' "$report" |
        tr '[:upper:]' '[:lower:]' | sort -u > "$out"
    # Fail closed for a missing or unexpected signer (including multiple distinct signers).
    if [[ $(wc -l < "$out") -ne 1 ]]; then
        echo "Expected one distinct APK signer fingerprint in $report" >&2
        return 1
    fi
}
apk_signer_digest "$arc_apk" ../evidence/arc-apksigner.txt arc.cert
apk_signer_digest "$profile/arc-icon-match-shortcut.apk" ../evidence/shortcut-apksigner.txt shortcut.cert
printf '%s\n' '1f8ad44fd94fb3ab02094b6bf82cdab6523a81956614315d2c5f15dc8dd09cf6' > expected-arc.cert
cmp expected-arc.cert arc.cert
cmp arc.cert shortcut.cert
cp arc.cert ../evidence/arc-certificate.txt
cp shortcut.cert ../evidence/shortcut-certificate.txt
# Inspect package identities without requiring optional icon/label resources to resolve.
# Keep per-package diagnostics so a failed capture is identifiable, not silently skipped.
cp lenovo-profile/packages.txt ../evidence/captured-packages.txt
: > ../evidence/expected-apps.tsv
for directory in lenovo-profile/apks/*; do
    package=${directory##*/}
    echo "Checking captured package: $package"
    if [[ ! -d "$directory" || ! -s "$directory/base.apk" ]]; then
        echo "Missing captured base APK: $package" >&2
        exit 1
    fi
    report="../evidence/package-$package.badging.txt"
    # aapt may reject optional application resources; the manifest is sufficient
    # for the package/version gate. Actual installed bytes are checked in the VM.
    "$sdk_tools" dump badging "$directory/base.apk" > "$report" 2>&1 || true
    version=$(awk -F "'" -v p="$package" '$1=="package: name=" && $2==p && $3==" versionCode=" && $4 ~ /^[0-9]+$/ {print $4}' "$report")
    if [[ ! "$version" =~ ^[0-9]+$ ]]; then
        manifest="../evidence/package-$package.manifest.txt"
        "$sdk_tools" dump xmltree "$directory/base.apk" AndroidManifest.xml > "$manifest" 2>&1 || {
            echo "Cannot read captured manifest: $package; see evidence reports" >&2
            exit 1
        }
        version=$(python3 - "$manifest" "$package" <<'PYMANIFEST'
import re
import sys
from pathlib import Path
manifest = Path(sys.argv[1]).read_text()
root = re.search(r"(?m)^\s*E: manifest(?:\s|$)", manifest)
if not root:
    raise SystemExit("Missing root manifest")
attrs = manifest[root.end():]
# Only read the manifest's own attributes, not nested components.
attrs = re.split(r"(?m)^\s*E: ", attrs, maxsplit=1)[0]
package = re.search(r'(?m)^\s*A: package="([^"]+)"', attrs)
version = re.search(r"(?m)^\s*A: android:versionCode(?:\([^)]*\))?=\(type 0x10\)(0x[0-9a-fA-F]+|[0-9]+)", attrs)
if not package or package.group(1) != sys.argv[2]:
    raise SystemExit("Captured package identity mismatch: " + sys.argv[2])
if version:
    print(int(version.group(1), 16 if version.group(1).startswith("0x") else 10))
elif re.search(r"(?m)^\s*A: android:versionCode(?:\(|=)", attrs):
    raise SystemExit("Unreadable explicit versionCode: " + sys.argv[2])
else:
    # Android's default versionCode is 0 when the manifest has no attribute.
    # The installed-package gate still requires versionCode=0 and exact APK bytes.
    print(0)
PYMANIFEST
)
    fi
    [[ "$version" =~ ^[0-9]+$ ]] || { echo "Unreadable captured version: $package" >&2; exit 1; }
    count=$(find "$directory" -maxdepth 1 -type f -name '*.apk' | wc -l)
    [[ "$count" -ge 1 ]]
    printf '%s\t%s\t%s\n' "$package" "$version" "$count" | tee -a ../evidence/expected-apps.tsv
done
cp ../evidence/expected-apps.tsv lenovo-profile/expected-apps.tsv
cut -f1 lenovo-profile/expected-apps.tsv | sort > actual-packages.txt
sort -u lenovo-profile/packages.txt > captured-packages.sorted
diff -u captured-packages.sorted actual-packages.txt
python3 - <<'PYPROFILE'
from pathlib import Path
import xml.etree.ElementTree as ET
root = Path("lenovo-profile/profile")
prefs = ET.parse(root / "prefs.xml")
names = sorted({x.attrib["name"] for x in prefs.getroot() if "name" in x.attrib and x.attrib["name"].startswith("flutter.custom_banner_")})
if not names:
    raise SystemExit("No captured Arc banner assignments")
Path("lenovo-profile/banner-keys.txt").write_text("\n".join(names) + "\n")
PYPROFILE
cp lenovo-profile/banner-keys.txt ../evidence/captured-banner-keys.txt
rm -f lenovo-profile.tar.gz
# Use the publisher ISO, its own kernel/initrd and the freshly verified ext4 conversion.
# Never transplant only the root files into the older Android system.
upstream=rooted-base/lineage-pc-combined-20261227-2101.iso
upstream_digest=778ccf22618f1760e43f1900344319d28f2524b98cc3c1286146f3ba17b18eec
printf '%s  %s\n' "$upstream_digest" "$upstream" | sha256sum -c -
grep -Fx 'ROOTED_BASE_CONVERSION_VERIFIED (static only; no VM boot, root approval, or Lenovo test)' ../evidence/rooted-base/conversion-verification.txt
(cd rooted-base; sha256sum -c ../../evidence/rooted-base/converted-image-sha256.txt)
converted_hash=$(cut -d ' ' -f1 ../evidence/rooted-base/converted-image-sha256.txt)
printf 'upstream_iso=%s\nupstream_iso_sha256=%s\nupstream_source_commit=unknown\nconverted_system_sha256=%s\n' "${upstream##*/}" "$upstream_digest" "$converted_hash" >> ../evidence/build-version.txt
ln -sfn "$upstream" base.iso
mv rooted-base/system-conversion.ext4 system.img
# These extracted originals are no longer needed after their verification;
# keep the source ISO and evidence; recover disk space for the final ISO/VM.
rm -f rooted-base/system.img rooted-base/kernel rooted-base/initrd.img
mountdir=$(mktemp -d)
trap 'if mountpoint -q "$mountdir"; then sudo umount "$mountdir"; fi; rmdir "$mountdir"' EXIT
chmod u+w system.img
extra_bytes=$((800 * 1024 * 1024 + $(du -sb lenovo-profile | cut -f1)))
if [[ -n "${TV_UNROOTED_PAYLOAD:-}" ]]; then
    for file in kernel initrd.img system.img; do
        extra_bytes=$((extra_bytes + $(stat -c %s "$TV_UNROOTED_PAYLOAD/$file")))
    done
fi
truncate -s "+$extra_bytes" system.img
sudo e2fsck -pf system.img || [[ $? == 1 ]]
sudo resize2fs system.img
sudo mount -o loop system.img "$mountdir"
# This stock-system-only installer does not patch the kernel or ramdisk. A root
# manager APK or adb_root alone is not a working ordinary-app root provider.
# Check before spending an hour installing an image known to lack runtime su.
sudo find "$mountdir" \( -type f -o -type l \) \( -path '*/bin/su' -o -path '*/xbin/su' -o -path '*/bin/pc-rootd' -o -path '*/bin/magisk' -o -path '*/bin/magiskinit' -o -path '*/bin/ksud' -o -path '*/bin/apd' \) -printf '%P\n' | sort | tee ../evidence/root-provider-preflight.txt
if [[ ! -s ../evidence/root-provider-preflight.txt ]]; then
    echo 'ROOT_BASE_BLOCKED: no system root-provider binary; supply a verified compatible rooted Android 17 PC base. A manager APK, userdebug or adb_root alone does not qualify.' | tee -a ../evidence/root-provider-preflight.txt >&2
    exit 1
fi
echo 'Root provider file present; runtime su and ordinary-app approval still require validation.' | tee -a ../evidence/root-provider-preflight.txt
sudo find "$mountdir" -type f \( -iname '*iwlwifi*' -o -iname 'iwlmvm*' -o -iname 'iwldvm*' -o -iname 'i915*' -o -iname 'xe.ko*' -o -iname '*drv_video*' -o -name 'media_codecs*.xml' -o -iname '*iris*' -o -iname '*crocus*' -o -iname '*vulkan.intel*' \) -printf '%P\n' | sort | tee ../evidence/intel-inventory.txt
target="$mountdir/system/etc/tv-apks"
sudo mkdir -p "$target"
sudo install -m 0644 ../evidence/build-version.txt "$target/build-version.txt"
profile=../tv/mini-pc
sudo install -m 0644 "$arc_apk" "$target/arc-tv.apk"
sudo install -m 0644 "$profile/arc-icon-match-shortcut.apk" "$target/arc-icon-match-shortcut.apk"
sudo cp -R lenovo-profile "$target/"
sudo install -m 0644 "$profile/apply-public-profile.sh" "$target/"
sudo install -m 0644 "$profile/install-public-apps.sh" "$target/"
sudo install -m 0644 "$profile/verify-public-profile.sh" "$target/"
sudo install -m 0644 "$profile/install-grub.sh" "$target/install-grub.sh"
sudo install -m 0644 "$profile/seed-arc-banners.sh" "$target/seed-arc-banners.sh"
sudo install -d -m 0755 "$target/grub-theme" "$target/arc-banners"
sudo cp -R "$profile/grub/"{*.txt,*.png,*.pf2,installed-header.cfg,installed-menu.awk,icons,x86_64-efi} "$target/grub-theme/"
if [[ -n "${TV_UNROOTED_PAYLOAD:-}" ]]; then
    sed -e 's/top = 50%-89/top = 50%-176/' -e 's/height = 178/height = 272/' \
        -e 's/help-panel\.png/help-panel-dual.png/' \
        "$profile/grub/theme.txt" | sudo tee "$target/grub-theme/theme-dual.txt" >/dev/null
fi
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
bash ../tv/easy-install/build.sh "$PWD/easy-installer.apk"
sudo install -m 0644 easy-installer.apk "$target/easy-installer.bin"
sudo install -m 0644 ../tv/easy-install/session.sh "$target/easy-session.sh"
bash ../tv/easy-install/bundle-storage.sh storage
sudo cp -R storage "$target/"
sudo install -m 0644 ../tv/easy-install/storage.sh "$target/storage.sh"
sudo install -m 0644 ../tv/first-boot.sh "$target/first-boot.sh"
if [[ "${TV_CI_ROOT_PROBE:-0}" == 1 ]]; then
    bash ../tv/root-probe/build.sh "$PWD/ci-root-probe.apk"
    sudo install -m 0644 ci-root-probe.apk "$target/ci-root-probe.apk"
    sudo install -m 0644 ../tv/root-probe/test.sh "$target/ci-root-test.sh"
fi
cc -static -O2 -Wall -Wextra -Werror "$profile/arc-remote-back.c" -o arc-remote-back
sudo install -m 0755 arc-remote-back "$target/arc-remote-back"
sudo install -m 0644 "$profile/arc-remote-back.sh" "$target/arc-remote-back.sh"
sudo install -m 0644 "$profile/arc-wifi-idle.sh" "$target/arc-wifi-idle.sh"
sudo install -m 0644 "$profile/arc-remote-back.rc" "$mountdir/system/etc/init/arc-remote-back.rc"
sudo install -m 0644 ../tv/install-ci-guest.sh "$target/install-ci-guest.sh"
if [[ -n "${TV_UNROOTED_PAYLOAD:-}" ]]; then
    bash ../tv/stage-unrooted-payload.sh "$TV_UNROOTED_PAYLOAD" "$profile" "$target/dual-boot" |
        tee ../evidence/unrooted-staging.txt
fi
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
# Record whether this mounted candidate can serve as the unrooted payload.
# An image passing this static check still needs separate installed guest tests.
if sudo python3 ../tv/check-unrooted-system.py "$mountdir" > ../evidence/unrooted-preflight.txt 2>&1; then
    echo "Static preflight passed" >> ../evidence/unrooted-preflight.txt
else
    echo "Ineligible for unrooted boot" >> ../evidence/unrooted-preflight.txt
fi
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
xorriso -indev base.iso -outdev ../Android-TV-Intel-Installer.iso -compliance iso_9660_level=3 -map grub.cfg /boot/grub/grub.cfg -map loopback.cfg /boot/grub/loopback.cfg -map system.img /lineage/system.img "${maintenance[@]}" -boot_image any replay -commit
cd ..
sha256sum Android-TV-Intel-Installer.iso | tee evidence/sha256.txt
# Verify remaster retained the exact publisher kernel and initrd.
mkdir -p work/iso-payload-verify
for file in kernel initrd.img; do
    xorriso -osirrox on -indev Android-TV-Intel-Installer.iso -extract "/lineage/$file" "work/iso-payload-verify/$file"
done
awk '$2 == "kernel" || $2 == "initrd.img"' evidence/rooted-base/payload-sha256.txt > work/iso-payload-verify/expected.sha256
test "$(wc -l < work/iso-payload-verify/expected.sha256)" -eq 2
(cd work/iso-payload-verify; sha256sum -c expected.sha256) | tee evidence/remastered-boot-payload-verification.txt
rm -rf work/iso-payload-verify
xorriso -indev Android-TV-Intel-Installer.iso -report_el_torito plain -report_system_area plain > evidence/boot-layout.txt