#!/usr/bin/env bash
set -euo pipefail

tree=$(realpath -e "${1:?Android source tree required}")
repo=$(cd "$(dirname "$0")/../.." && pwd)
profile="$repo/tv/mini-pc"
product="$tree/device/pc/pc_x86_64/lineage_pc_x86_64.mk"
staged="$tree/vendor/pc-tv-arc"
include='$(call inherit-product, vendor/pc-tv-arc/arc-tv.mk)'
test -f "$product"
remote_patch="$repo/tools/dual-boot/arc-remote-cursor-back.patch"
if ! git -C "$tree/frameworks/native" apply --reverse --check "$remote_patch" 2>/dev/null; then
    git -C "$tree/frameworks/native" apply "$remote_patch"
fi

# The upstream PC services carry debug permissive domains. Production must
# compile and run those domains under enforcing policy.
while read -r file domain; do
    policy="$tree/packages/apps/$file"
    sed -i "/^permissive $domain;$/c\\userdebug_or_eng(\`permissive $domain;')" "$policy"
    grep -Fxq "userdebug_or_eng(\`permissive $domain;')" "$policy"
done <<'POLICY'
PcInstaller/installd/sepolicy/private/pc_installd.te pc_installd
PcTerminal/containerd/sepolicy/private/pc_containerd.te pc_containerd
PcDisks/daemon/sepolicy/private/pc_disksd.te pc_disksd
PcAdBlock/daemon/sepolicy/private/pc_adblock.te pc_adblock_apply
PcNetwork/sepolicy/private/pc_netctl.te pc_netctl
POLICY

# PC images embed ODM below system/vendor. Preserve the same types used for
# standalone ODM so Zygote can load its app contexts under enforcing policy.
contexts="$tree/system/sepolicy/private/file_contexts"
sed -i 's@^/(odm|vendor/odm)/etc/selinux/odm_@/(odm|vendor/odm|system/vendor/odm)/etc/selinux/odm_@' "$contexts"
grep -Fq '/(odm|vendor/odm|system/vendor/odm)/etc/selinux/odm_seapp_contexts' "$contexts"
install -d "$staged"/{arc-banners,arc-wallpapers,overlays}
install -m 0644 "$profile/arc-tv.apk" "$profile/arc-icon-match-shortcut.apk" "$staged/"
install -m 0644 "$profile"/arc-banners/*.png "$staged/arc-banners/"
install -m 0644 "$profile"/wallpapers/*.jpg "$staged/arc-wallpapers/"
install -m 0644 "$profile"/overlays/{TvFullscreen,TvHideNavigation,TvBootOwner}.apk "$staged/overlays/"

IFS=$'\t' read -r name url digest < <(tr -d '\r' < "$repo/tv/apps.tsv" | awk -F '\t' '$1=="arcticons"')
test "$name" = arcticons
if ! (cd "$staged" && printf '%s  arcticons.apk\n' "$digest" | sha256sum -c --status); then
    curl -fLsS --retry 3 "$url" -o "$staged/arcticons.apk.download"
    printf '%s  %s\n' "$digest" "$staged/arcticons.apk.download" | sha256sum -c
    mv "$staged/arcticons.apk.download" "$staged/arcticons.apk"
fi

cat > "$staged/Android.bp" <<'EOF'
android_app_import {
    name: "ArcTvHome",
    apk: "arc-tv.apk",
    presigned: true,
    preprocessed: true,
    overrides: ["Launcher3", "Launcher3QuickStep", "Launcher3QuickStepGo", "Trebuchet", "TrebuchetQuickStep"],
    dex_preopt: { enabled: false },
}

android_app_import {
    name: "ArcIconMatchShortcut",
    apk: "arc-icon-match-shortcut.apk",
    presigned: true,
    preprocessed: true,
    dex_preopt: { enabled: false },
}

android_app_import {
    name: "ArcTvArcticons",
    apk: "arcticons.apk",
    presigned: true,
    preprocessed: true,
    dex_preopt: { enabled: false },
}
EOF

cat > "$staged/Android.mk" <<'EOF'
LOCAL_PATH := $(call my-dir)

define pc-tv-arc-overlay
include $(CLEAR_VARS)
LOCAL_MODULE := $(1)
LOCAL_MODULE_CLASS := ETC
LOCAL_MODULE_SUFFIX := .apk
LOCAL_SRC_FILES := overlays/$(1).apk
LOCAL_PRODUCT_MODULE := true
LOCAL_MODULE_PATH := $(TARGET_OUT_PRODUCT)/overlay
include $(BUILD_PREBUILT)
endef

$(foreach overlay,TvFullscreen TvHideNavigation TvBootOwner,$(eval $(call pc-tv-arc-overlay,$(overlay))))
EOF

{
    printf '%s\n' 'PRODUCT_PACKAGES += ArcTvHome ArcIconMatchShortcut ArcTvArcticons TvFullscreen TvHideNavigation TvBootOwner'
    for file in "$profile"/arc-banners/*.png "$profile"/wallpapers/*.jpg; do
        folder=arc-banners
        [[ $file != *.jpg ]] || folder=arc-wallpapers
        printf 'PRODUCT_COPY_FILES += vendor/pc-tv-arc/%s/%s:$(TARGET_COPY_OUT_SYSTEM)/etc/tv-apks/%s/%s\n' \
            "$folder" "${file##*/}" "$folder" "${file##*/}"
    done
} > "$staged/arc-tv.mk"

if ! grep -Fxq "$include" "$product"; then
    printf '\n%s\n' "$include" >> "$product"
fi
