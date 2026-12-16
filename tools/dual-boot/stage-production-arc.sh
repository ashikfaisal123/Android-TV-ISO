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

# Label the vendor libui dependency of the process-local Mesa EGL driver and
# register only the software Gatekeeper and external-camera service instances.
vendor_policy="$tree/device/pc/pc_x86_64/sepolicy/vendor"
while IFS= read -r graphics_context; do
    if ! grep -Fxq "$graphics_context" "$vendor_policy/file_contexts"; then
        printf '\n%s\n' "$graphics_context" >> "$vendor_policy/file_contexts"
    fi
done <<'GRAPHICS'
/(vendor|system/vendor)/lib(64)?/libui\.so u:object_r:same_process_hal_file:s0
/(vendor|system/vendor)/lib(64)?/android\.hardware\.graphics\.allocator@[234]\.0\.so u:object_r:same_process_hal_file:s0
/(vendor|system/vendor)/lib(64)?/libaconfig_storage_read_api_cc\.so u:object_r:same_process_hal_file:s0
/(vendor|system/vendor)/lib(64)?/gbm/dri_gbm\.so u:object_r:same_process_hal_file:s0
/dev/dri                          u:object_r:gpu_device:s0
/dev/dri/renderD[0-9]+            u:object_r:gpu_device:s0
/dev/dri/card[0-9]+               u:object_r:graphics_device:s0
/(vendor|system/vendor)/bin/hw/android\.hardware\.lights-service\.pc u:object_r:hal_light_default_exec:s0
GRAPHICS
while IFS= read -r service_context; do
    if ! grep -Fxq "$service_context" "$vendor_policy/service_contexts"; then
        printf '%s\n' "$service_context" >> "$vendor_policy/service_contexts"
    fi
done <<'SERVICES'
android.hardware.security.sharedsecret.ISharedSecret/gatekeeper u:object_r:pc_gatekeeper_sharedsecret_service:s0
android.hardware.camera.provider.ICameraProvider/external/0 u:object_r:hal_camera_service:s0
SERVICES
gatekeeper_policy="$tree/system/sepolicy/vendor/hal_gatekeeper_default.te"
if ! grep -Fq 'type pc_gatekeeper_sharedsecret_service,' "$gatekeeper_policy"; then
    cat >> "$gatekeeper_policy" <<'GATEKEEPER'

type pc_gatekeeper_sharedsecret_service, protected_service, hal_service_type, service_manager_type;
add_service(hal_gatekeeper_default, pc_gatekeeper_sharedsecret_service)
allow keystore pc_gatekeeper_sharedsecret_service:service_manager find;
binder_call(keystore, hal_gatekeeper_default)
GATEKEEPER
fi


# The PC composer enumerates DRM devices and the allocator uses render nodes.
composer_policy="$tree/system/sepolicy/vendor/hal_graphics_composer_default.te"
while IFS= read -r composer_rule; do
    if ! grep -Fxq "$composer_rule" "$composer_policy"; then
        printf '\n%s\n' "$composer_rule" >> "$composer_policy"
    fi
done <<'COMPOSER'
gpu_sphal_use(hal_graphics_composer_default)
hal_client_domain(hal_graphics_composer_default, hal_graphics_allocator)
allow hal_graphics_composer_default self:netlink_kobject_uevent_socket create_socket_perms_no_ioctl;
COMPOSER
graphics_genfs="$tree/system/sepolicy/private/genfs_contexts"
# libdrm reads PCI identity through sysfs for the reference QEMU and Intel GPUs.
# Label the identity files only, leaving PCI configuration space restricted.
for path in /class/drm /class/backlight \
    /devices/pci0000:00/0000:00:0{1,2}.0/{uevent,vendor,device,subsystem_vendor,subsystem_device,revision}; do
    gpu_genfs="genfscon sysfs $path u:object_r:sysfs_gpu:s0"
    if ! grep -Fxq "$gpu_genfs" "$graphics_genfs"; then
        printf '\n%s\n' "$gpu_genfs" >> "$graphics_genfs"
    fi
done
allocator_policy="$tree/system/sepolicy/vendor/hal_graphics_allocator_default.te"
while IFS= read -r allocator_rule; do
    if ! grep -Fxq "$allocator_rule" "$allocator_policy"; then
        printf '\n%s\n' "$allocator_rule" >> "$allocator_policy"
    fi
done <<'ALLOCATOR'
gpu_sphal_use(hal_graphics_allocator_default)
allow hal_graphics_allocator_default graphics_device:chr_file getattr;
ALLOCATOR
system_server_policy="$tree/system/sepolicy/private/system_server.te"
system_server_rule='allow system_server graphics_device:chr_file getattr;'
if ! grep -Fxq "$system_server_rule" "$system_server_policy"; then
    printf '\n%s\n' "$system_server_rule" >> "$system_server_policy"
fi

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
