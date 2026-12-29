#!/system/bin/sh
# Apply defaults once to each interactive user. Keep removed apps removed.
if [ "$(getprop ro.boot.tvinstalltest)" = 1 ]; then
    {
        /system/bin/sh /system/etc/tv-apks/install-ci-guest.sh || echo TVINSTALL_FAILED
    } > /dev/ttyS0 2>&1
    exit
fi
# A framework restart can emit boot_completed a second time while the first
# setup is still in flight. The PID file is on the boot-scoped ramdisk.
lock=/dev/tv-setup.pid
if [ -f "$lock" ]; then
    previous=$(cat "$lock")
    case "$previous" in *[!0-9]*|'') ;; *)
        if [ -r "/proc/$previous/cmdline" ] && grep -aq 'tv-apks/first-boot.sh' "/proc/$previous/cmdline"; then exit 0; fi;;
    esac
fi
echo "$$" > "$lock"
persist_test=0
if [ "$(getprop ro.boot.tvpersisttest)" = 1 ] &&
        [ "$(cat /sys/class/dmi/id/sys_vendor)" = Android-TV-ISO-CI ] &&
        ! grep -qw pc.live=1 /proc/cmdline; then
    persist_test=1
    # Software-emulated boots can legitimately take longer than a physical boot.
    settings put global system_server_watchdog_timeout_ms 360000
    settings put global hide_error_dialogs 1
    echo "TVPERSIST entering Android check" > /dev/ttyS0
fi
installer=0
if [ "$(getprop ro.boot.tvinstaller)" = 1 ] && grep -qw pc.live=1 /proc/cmdline &&
        ! grep -qw pc.persist=1 /proc/cmdline; then
    installer=1
fi
user=$(am get-current-user)
tries=0
while [ "$user" = 0 ] && [ "$(getprop ro.fw.mu.headless_system_user)" = true ]; do
    if { [ "$persist_test" = 1 ] || [ "$installer" = 1 ]; } && [ "$tries" -lt 30 ]; then
        owner=$(cmd user get-main-user)
        case "$owner" in
            ''|0|*[!0-9]*) ;;
            *) am switch-user "$owner" ;;
        esac
    fi
    sleep 3
    user=$(am get-current-user)
    tries=$((tries+1))
    [ "$tries" -lt 300 ] || exit 1
done
case "$user" in ''|*[!0-9]*) exit 1;; esac
if [ "$persist_test" = 1 ]; then
    check_state=$(am get-started-user-state "$user")
    echo "TVPERSIST user $user state: $check_state" > /dev/ttyS0
    if [ "$check_state" != RUNNING_UNLOCKED ]; then
        # This disposable test profile has no screen-lock credential.
        am unlock-user "$user" > /dev/ttyS0 2>&1
    fi
    tries=0
    until [ "$(am get-started-user-state "$user")" = RUNNING_UNLOCKED ]; do
        sleep 3
        tries=$((tries + 1))
        if [ "$tries" -ge 100 ]; then
            echo "TVINSTALL_FAILED: user $user state $(am get-started-user-state "$user")" > /dev/ttyS0
            exit 1
        fi
    done
    echo "TVPERSIST user $user unlocked" > /dev/ttyS0
fi
state=/data/local/tv-setup/$user
mkdir -p "$state" || exit 1
if [ ! -f "$state/tv-display" ]; then
    settings put global enable_freeform_support 0
    settings put global force_desktop_mode_on_external_displays 0
    wm set-display-windowing-mode -d 0 1 && touch "$state/tv-display"
fi
if [ "$installer" = 1 ]; then
    # Bypass onboarding only in this temporary RAM-backed installer session.
    until [ "$(am get-started-user-state "$user")" = RUNNING_UNLOCKED ]; do
        am unlock-user "$user"
        sleep 2
    done
    settings --user "$user" put secure user_setup_complete 1
    settings put global device_provisioned 1
    cmd package disable-user --user "$user" org.lineageos.setupwizard
    exec /system/bin/sh /system/etc/tv-apks/easy-session.sh "$user"
fi
install_apk() {
    file=$1
    name=${file##*/}
    [ -e "$state/$name" ] && return 0
    result=$(cmd package install -r --user "$user" -S "$(stat -c %s "$file")" < "$file" 2>&1)
    log -t TvSetup "$name $result"
    [ "$result" = Success ] && touch "$state/$name"
}

public_profile=/system/etc/tv-apks/lenovo-profile
if ! install_apk /system/etc/tv-apks/arc-tv.apk; then
    if [ "$persist_test" = 1 ]; then
        logcat -d -s TvSetup | tail -15 > /dev/ttyS0
        echo 'TVINSTALL_FAILED: Arc could not be installed' > /dev/ttyS0
        exit 1
    fi
fi
if [ ! -d "$public_profile" ]; then
    install_apk /system/etc/tv-apks/monet.apk
    install_apk /system/etc/tv-apks/arcticons.apk
    install_apk /system/etc/tv-apks/arc-icon-match-shortcut.apk
    install_apk /system/etc/tv-apks/easy-installer.bin
    install_apk /system/etc/tv-apks/minimalist-icons.apk
    install_apk /system/etc/tv-apks/projectivy-icons.apk
fi
install_optional_apps() {
    if [ -d "$public_profile" ]; then
        /system/bin/sh /system/etc/tv-apks/install-public-apps.sh "$user" "$state"
    else
        for file in /system/etc/tv-apks/*.apk; do
            [ "$file" = /system/etc/tv-apks/monet.apk ] && continue
            install_apk "$file"
        done
    fi

    if { [ -f "$state/com.farmerbb.secondscreen.free.apk" ] ||
         [ -f "$state/lenovo-app.com.farmerbb.secondscreen.free" ]; } && [ ! -f "$state/secondscreen" ]; then
        pm grant --user "$user" com.farmerbb.secondscreen.free android.permission.WRITE_SECURE_SETTINGS &&
            touch "$state/secondscreen"
    fi
}

# Seed Monet before its first launch. A configured profile belongs to the user.
apply_theme() {
    app=/data/user/$user/com.klevico.monet
    dir=$app/files/datastore
    prefs=$dir/launcher_preferences.preferences_pb
    [ -d "$app" ] || return 1
    if [ ! -e "$prefs" ]; then
        owner=$(stat -c '%u:%g' "$app") || return 1
        mkdir -p "$dir" && chown "$owner" "$app/files" "$dir" || return 1
        cp /system/etc/tv-apks/monet-theme.pb "$dir/tv-theme.tmp" &&
            chown "$owner" "$dir/tv-theme.tmp" && chmod 0600 "$dir/tv-theme.tmp" &&
            restorecon -RF "$dir" && mv "$dir/tv-theme.tmp" "$prefs" || return 1
    fi
    # The shell command persists its caller's user; headless PCs display a separate user.
    cmd uimode night yes &&
        settings --user "$user" put secure ui_night_mode 2 &&
        touch "$state/dark-glass"
}

if [ -d "$public_profile" ]; then
    if [ ! -f "$state/lenovo-system-defaults" ]; then
        cmd uimode night yes &&
            settings --user "$user" put secure ui_night_mode 2 &&
            settings put global low_power_trigger_level 0 &&
            settings put global low_power_sticky 0 &&
            cmd power set-mode 0 &&
            touch "$state/lenovo-system-defaults"
        if pm has-feature android.hardware.bluetooth | grep -qx true; then
            cmd bluetooth_manager enable || log -t TvSetup 'Bluetooth could not be enabled during first-run setup'
        fi
    fi
    if [ "$(settings --user "$user" get secure user_setup_complete)" != 1 ]; then
        setup=org.lineageos.setupwizard/.SetupWizardActivity
        if ! dumpsys activity activities | grep -q 'topResumedActivity.*org.lineageos.setupwizard/'; then
            cmd package enable --user "$user" "$setup"
            am start --user "$user" -n "$setup"
        fi
        if [ "$persist_test" = 1 ]; then
            # Verify onboarding is presented before the offline guest advances.
            for _ in $(seq 1 45); do
                if dumpsys activity activities | grep -q 'topResumedActivity.*org.lineageos.setupwizard/'; then
                    echo 'TVPUBLIC LineageOS first-run wizard visible' > /dev/ttyS0
                    settings --user "$user" put secure user_setup_complete 1
                    settings put global device_provisioned 1
                    cmd package disable-user --user "$user" org.lineageos.setupwizard
                    break
                fi
                sleep 2
            done
            if [ "$(settings --user "$user" get secure user_setup_complete)" != 1 ]; then
                echo 'TVINSTALL_FAILED: first-run wizard did not appear' > /dev/ttyS0
                exit 1
            fi
        fi
    fi
elif [ "$(getprop ro.boot.tvtest)" = 1 ] &&
        [ "$(settings --user "$user" get secure user_setup_complete)" != 1 ]; then
    settings --user "$user" put secure user_setup_complete 1
    settings put global device_provisioned 1
    cmd package disable-user --user "$user" org.lineageos.setupwizard
fi
until [ "$(settings --user "$user" get secure user_setup_complete)" = 1 ]; do
    sleep 5
done

if [ "$persist_test" = 1 ]; then
    echo 'TVPERSIST Android setup complete; applying Arc appearance' > /dev/ttyS0
fi
if [ -d "$public_profile" ]; then
    if [ "$persist_test" = 1 ]; then
        /system/bin/sh /system/etc/tv-apks/apply-public-profile.sh "$user" "$state" > /dev/ttyS0 2>&1 ||
            { echo 'TVINSTALL_FAILED: Arc appearance could not be provisioned' > /dev/ttyS0; exit 1; }
    else
        /system/bin/sh /system/etc/tv-apks/apply-public-profile.sh "$user" "$state" || exit 1
    fi
else
    [ -f "$state/dark-glass" ] || apply_theme
fi

if [ ! -d "$public_profile" ] && [ ! -f "$state/arc-wallpapers" ] && [ -d "/data/media/$user" ]; then
    photos="/data/media/$user/Pictures/Arc-TV-Dark"
    if [ -d "$photos" ]; then
        touch "$state/arc-wallpapers"
    else
        pending="$photos.tv-seed"
        owner=$(stat -c '%u:%g' "/data/media/$user")
        if mkdir -p "$pending" &&
           cp /system/etc/tv-apks/arc-wallpapers/*.jpg "$pending/" &&
           chown -R "$owner" "$pending" &&
           chmod 2770 "$pending" &&
           chmod 0660 "$pending"/*.jpg &&
           restorecon -RF "$pending" &&
           mv "$pending" "$photos"; then
            touch "$state/arc-wallpapers"
            for photo in "$photos"/*.jpg; do
                content call --user "$user" --uri content://media --method scan_file --arg "/storage/emulated/$user/Pictures/Arc-TV-Dark/${photo##*/}" >/dev/null
            done
        fi
    fi
fi

if [ ! -f "$state/home-arc-tv" ]; then
    if [ ! -f "$state/arc-banners" ] &&
       /system/bin/sh /system/etc/tv-apks/seed-arc-banners.sh "$user"; then
        touch "$state/arc-banners"
    fi
    home=$(cmd package resolve-activity --brief --user "$user" -a android.intent.action.MAIN -c android.intent.category.HOME -p local.minipc.arc | tail -1)
    case "$home" in local.minipc.arc/*)
        cmd package set-home-activity --user "$user" "$home" &&
        am start --user "$user" -a android.intent.action.MAIN -c android.intent.category.HOME &&
        touch "$state/home-arc-tv";;
    esac
fi

# Only the isolated CI guest sets this kernel boot property.
if [ "$(getprop ro.boot.tvtest)" = 1 ]; then
    if [ -d "$public_profile" ]; then
        echo 'TVPERSIST installing the public app inventory' > /dev/ttyS0
        install_optional_apps
        echo 'TVPERSIST public app inventory installation returned' > /dev/ttyS0
    fi
    {
        reboot_test=0
        if [ "$persist_test" = 1 ]; then
            if [ -f "$state/ci-persistent-marker" ]; then
                reboot_test=1
                echo 'TVPERSIST saved marker found'
            else
                touch "$state/ci-persistent-marker"
                echo 'TVPERSIST first boot'
            fi
            sync
        fi
        echo "TVTEST boot_completed=$(getprop sys.boot_completed) user=$user"
        echo "TVTEST Android release=$(getprop ro.build.version.release) sdk=$(getprop ro.build.version.sdk)"
        if [ -d "$public_profile" ]; then
            if [ -x /system_ext/bin/su ] && [ -x /system_ext/bin/pc-rootd ] &&
                pm path --user "$user" org.lineageos.pcroot | grep -q '^package:'; then
                echo 'TVPUBLIC CapivaOS root manager and helper present'
            fi
            missing=0
            while IFS= read -r package; do
                if ! pm path --user "$user" "$package" | grep -q '^package:'; then
                    echo "TVPUBLIC missing package $package"
                    missing=1
                fi
            done < "$public_profile/packages.txt"
            [ "$missing" = 1 ] || echo 'TVPUBLIC all captured packages installed'
            app="/data/user/$user/local.minipc.arc"
            if [ -f "$state/lenovo-profile" ] &&
                grep -Fq 'name="flutter.home_icon_pack"' "$app/shared_prefs/FlutterSharedPreferences.xml" &&
                [ -s "$app/app_flutter/wallpaper" ] &&
                [ -s "$app/app_flutter/db.sqlite" ] &&
                [ "$(find "$app/files/arc-public-media/pictures" -type f | wc -l)" -eq 11 ] &&
                [ "$(find "$app/files/arc-public-media/videos" -type f | wc -l)" -eq 6 ]; then
                echo 'TVPUBLIC Arc appearance and media provisioned'
            fi
            prefs="$app/shared_prefs/FlutterSharedPreferences.xml"
            if grep -Eq 'name="flutter.uhdpaper_enabled" value="true"' "$prefs" &&
                grep -Eq 'name="flutter.arc_saver_background">UHD Paper</string>' "$prefs" &&
                [ "$(settings --user "$user" get secure ui_night_mode)" = 2 ] &&
                [ "$(settings get global low_power)" = 0 ]; then
                echo 'TVPUBLIC UHD Paper, dark mode and power defaults applied'
            fi
        fi
        pm path --user "$user" com.hqnscl.minimalist.app
        pm path --user "$user" com.donnnno.arcticons
        pm path --user "$user" local.minipc.arciconmatch
        if [ "$reboot_test" = 1 ]; then
            # Exercise the exported Arc activity through the standalone app.
            # If the signature permission is missing, the shortcut falls back
            # to a browser and this activity never becomes the resumed screen.
            icon_match_start=/data/local/tmp/arc-icon-match-start.txt
            am start -W --windowingMode 1 --user "$user" \
                -n local.minipc.arciconmatch/.OpenIconMatch > "$icon_match_start" 2>&1
            icon_match_activity=
            for _ in $(seq 1 20); do
                icon_match_activity=$(dumpsys activity activities | \
                    grep -E 'topResumedActivity.*local.minipc.arc/com.omeda.arc.IconMatchActivity' | head -n 1)
                [ -n "$icon_match_activity" ] && break
                sleep 1
            done
            if [ -n "$icon_match_activity" ]; then
                echo 'TVTEST Arc Icon Match signature permission=granted'
                printf '%s\n' "$icon_match_activity"
                input -d 0 keyevent KEYCODE_HOME
            else
                echo 'TVTEST Arc Icon Match signature permission=denied'
                cat "$icon_match_start"
            fi
        fi
        dumpsys package local.minipc.arc | sed -n 's/^ *versionCode=\([0-9][0-9]*\).*$/TVTEST Arc versionCode=\1/p' | head -n 1
        cat /proc/version
        pm path --user "$user" dev.projectivy.blueprint.app
        wm size
        wm get-display-windowing-mode
        cmd package resolve-activity --brief --user "$user" -a android.intent.action.MAIN -c android.intent.category.HOME
        logcat -d -s TvSetup | tail -15
        # Keep the unattended VM awake during software rendering and first-launch compilation.
        settings put system screen_off_timeout 1800000
        settings --user "$user" put system screen_off_timeout 1800000
        input keyevent KEYCODE_WAKEUP
        wm dismiss-keyguard
        if [ "$reboot_test" = 0 ]; then
            am start -W --windowingMode 1 --user "$user" -n org.androidtv.ssdsetup/.TvLibrary
            dumpsys activity activities | grep -E 'topResumedActivity.*ssdsetup/.TvLibrary'
            am start -W --windowingMode 1 --user "$user" -n org.androidtv.ssdsetup/.TvSettings
            dumpsys activity activities | grep -E 'topResumedActivity.*ssdsetup/.TvSettings'
            for _ in $(seq 1 30); do
                dumpsys window | grep 'mCurrentFocus=.*ssdsetup.*TvSettings' && break
                sleep 1
            done
            input -d 0 keyevent KEYCODE_HOME
        fi
        resumed=
        for _ in $(seq 1 40); do
            resumed=$(dumpsys activity activities | grep -E 'topResumedActivity|mResumedActivity')
            case "$resumed" in *local.minipc.arc/*) break;; esac
            sleep 3
        done
        printf '%s\n' "$resumed"
        launch_dir="/data/user/$user/local.minipc.arc/app_flutter"
        for _ in $(seq 1 18); do
            if [ -s "$launch_dir/wallpaper_rotation" ]; then
                echo "TVTEST Arc wallpaper rotation image ready"
                break
            fi
            sleep 3
        done
        logcat -d -s TvIcons:I | tail -8
        cmd uimode night
        photos="/data/media/$user/Pictures/Arc-TV-Dark"
        photo_count=$(find "$photos" -maxdepth 1 -name '*.jpg' | wc -l)
        if [ "$photo_count" -ge 10 ]; then
            echo "TVTEST Arc wallpaper library present"
        fi
        if [ -s "/data/user/$user/local.minipc.arc/app_flutter/arcticons-tv-15.4.7/com.android.settings.png" ] &&
           grep -Fq 'name="flutter.custom_banner_com.android.settings"' "/data/user/$user/local.minipc.arc/shared_prefs/FlutterSharedPreferences.xml"; then
            echo "TVTEST Arc Arcticons defaults present"
        fi
        case "$resumed" in *local.minipc.arc/*) ;; *)
            logcat -b crash -d -t 180
            dumpsys window | grep -E 'mCurrentFocus|mFocusedApp'
            dumpsys power | grep -E 'mWakefulness=|Display Power:'
        esac
        echo "TVTEST_END"
    } > /dev/ttyS0 2>&1
    if [ "$persist_test" = 1 ]; then
        sync
        setprop sys.powerctl shutdown
    fi
fi

if [ "$(getprop ro.boot.tvtest)" != 1 ]; then
    install_optional_apps
fi
