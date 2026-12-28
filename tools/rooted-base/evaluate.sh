#!/usr/bin/env bash
# Read-only upstream root-provider and filesystem conversion evaluation.
# No installer ISO, raw image, APK, root policy, or user profile is published.
set -euo pipefail
test "${GITHUB_ACTIONS:-}" = true
mkdir -p work/rooted-base evidence/rooted-base
work=$(realpath work/rooted-base)
evidence=$(realpath evidence/rooted-base)
stamp="v$(date -u +%Y%m%d-%H%M%SZ)"
upstream='lineage-pc-combined-20261227-2101.iso'
url="https://downloads.sourceforge.net/project/capivaos/android-17/$upstream"
digest='778ccf22618f1760e43f1900344319d28f2524b98cc3c1286146f3ba17b18eec'
printf 'evaluation_version=%s\nsource_commit=%s\nupstream_filename=%s\nupstream_sha256=%s\nupstream_source_commit=unknown\n' \
    "$stamp" "$GITHUB_SHA" "$upstream" "$digest" > "$evidence/provenance.txt"
iso="$work/$upstream"
if [[ ! -s "$iso" ]]; then
    if ! curl -fL --retry 3 --max-time 1200 "$url" -o "$iso.partial"; then
        rm -f "$iso.partial"
        # The publisher also advertises a rotating "latest" mirror. Accept
        # it ONLY if the download still matches the exact dated digest.
        curl -fL --retry 3 --max-time 1200 'https://download.capivapp.com.br/ISO/lineageos-pc-latest.iso' -o "$iso.partial"
    fi
    printf '%s  %s\n' "$digest" "$iso.partial" | sha256sum -c -
    mv "$iso.partial" "$iso"
fi
printf '%s  %s\n' "$digest" "$iso" | sha256sum -c - | tee "$evidence/upstream-verified.txt"
if [[ "${1:-}" == --fetch-only ]]; then exit 0; fi
xorriso -indev "$iso" -report_el_torito plain -report_system_area plain > "$evidence/boot-layout.txt" 2>&1
for file in system.img kernel initrd.img; do
    xorriso -osirrox on -indev "$iso" -extract "/lineage/$file" "$work/$file"
done
(cd "$work"; sha256sum system.img kernel initrd.img) | tee "$evidence/payload-sha256.txt"
src=$(mktemp -d)
dst=$(mktemp -d)
cleanup() {
    if mountpoint -q "$dst"; then sudo umount "$dst"; fi
    if mountpoint -q "$src"; then sudo umount "$src"; fi
    rmdir "$dst" "$src"
}
trap cleanup EXIT
# Never execute the official image on the runner. The mount is read-only and noexec.
sudo mount -t erofs -o loop,ro,nosuid,nodev,noexec "$work/system.img" "$src"
sudo grep -E '^ro.build.(version.release|version.sdk|type|fingerprint)=' "$src/system/build.prop" | tee "$evidence/android-build.txt"
grep -Fx 'ro.build.version.release=17' "$evidence/android-build.txt"
grep -Fx 'ro.build.version.sdk=37' "$evidence/android-build.txt"
grep -Fx 'ro.build.type=userdebug' "$evidence/android-build.txt"
# Verify the complete bundled PcRoot components, not merely a manager APK or adb_root.
sudo test -f "$src/system/system_ext/bin/pc-rootd"
# Inspect execute bits without trying to execute anything on the noexec mount.
sudo python3 - "$src" <<'PYROOT'
import os
from pathlib import Path
import stat
import sys
root = Path(sys.argv[1])
for relative in ("system/system_ext/bin/pc-rootd", "system/system_ext/bin/pcroot/pcroot-client"):
    p = root / relative
    st = p.lstat()
    assert stat.S_ISREG(st.st_mode) and st.st_mode & 0o111, f"Non-executable root component: {relative}"
    assert os.getxattr(p, "security.selinux", follow_symlinks=False), f"Missing SELinux label: {relative}"
PYROOT
sudo find "$src/system" -xdev -type f \( -iname 'PcRoot*.apk' -o -name 'pc-rootd.rc' -o -name 'kernelsu.ko' \) -printf '%P\n' | sort | tee "$evidence/root-components.txt"
grep -iE 'PcRoot[^/]*\.apk$' "$evidence/root-components.txt"
grep -E 'pc-rootd\.rc$' "$evidence/root-components.txt"
(cd "$src"; sudo sha256sum system/system_ext/bin/pc-rootd system/system_ext/bin/pcroot/pcroot-client) >> "$evidence/root-components.txt"
# Convert to the ext4 representation required by tv/build.sh, preserving the original
# file tree. The official image remains untouched, and neither filesystem is booted.
bytes=$(sudo du -sb "$src" | cut -f1)
nodes=$(sudo find "$src" -xdev -printf '.' | wc -c)
size=$((bytes + bytes / 5 + 1024 * 1024 * 1024))
size=$(((size + 4095) / 4096 * 4096))
inodes=$((nodes + nodes / 3 + 4096))
available=$(df --output=avail -B1 "$work" | tail -1 | tr -d ' ')
if ((available < size + 1024 * 1024 * 1024)); then
    echo "Insufficient disk space for a verified conversion" >&2
    exit 1
fi
truncate -s "$size" "$work/system-conversion.ext4"
mkfs.ext4 -q -F -m 0 -N "$inodes" "$work/system-conversion.ext4"
sudo mount -t ext4 -o loop,rw,nosuid,nodev,noexec "$work/system-conversion.ext4" "$dst"
sudo rsync -aHAXx --numeric-ids --modify-window=-1 --delete "$src/" "$dst/"
sync
sudo umount "$dst"
sudo e2fsck -fn "$work/system-conversion.ext4" | tee "$evidence/ext4-check.txt"
# Remount read-only so verification measures the on-disk conversion, not an in-flight copy.
sudo mount -t ext4 -o loop,ro,nosuid,nodev,noexec "$work/system-conversion.ext4" "$dst"
sudo python3 -u tools/rooted-base/verify-copy.py "$src" "$dst" 2>&1 | tee "$evidence/conversion-verification.txt"
(cd "$work"; sha256sum system-conversion.ext4) | tee "$evidence/converted-image-sha256.txt"
echo 'ROOTED_BASE_CONVERSION_VERIFIED (static only; no VM boot, root approval, or Lenovo test)' | tee -a "$evidence/conversion-verification.txt"
