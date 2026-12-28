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
# The setup wizard owns HOME until Android setup is complete.
if [ "$(getprop ro.boot.tvtest)" = 1 ] &&
        [ "$(settings --user "$user" get secure user_setup_complete)" != 1 ]; then
    settings --user "$user" put secure user_setup_complete 1
    settings put global device_provisioned 1
    cmd package disable-user --user "$user" org.lineageos.setupwizard
fi
until [ "$(settings --user "$user" get secure user_setup_complete)" = 1 ]; do
    sleep 5
done

# Install the captured inventory before making Arc Home. CI uses this exact path.
if [ ! -f "$state/lenovo-apps-complete" ]; then
    if /system/bin/sh /system/etc/tv-apks/install-public-apps.sh "$user" "$state"; then
        touch "$state/lenovo-apps-complete"
    else
        log -t TvSetup "Lenovo application import incomplete; retry next boot"
        [ "$(getprop ro.boot.tvtest)" != 1 ] || { echo TVINSTALL_FAILED > /dev/ttyS0; exit 1; }
    fi
fi
if [ ! -f "$state/lenovo-profile" ]; then
    am force-stop --user "$user" local.minipc.arc
    if ! /system/bin/sh /system/etc/tv-apks/apply-public-profile.sh "$user" "$state"; then
        log -t TvSetup "Lenovo profile import failed; existing preferences preserved"
        [ "$(getprop ro.boot.tvtest)" != 1 ] || { echo TVINSTALL_FAILED > /dev/ttyS0; exit 1; }
    fi
fi
if [ ! -f "$state/dark-glass" ]; then
    cmd uimode night yes && settings --user "$user" put secure ui_night_mode 2 && touch "$state/dark-glass"
fi
if [ ! -f "$state/secondscreen" ]; then
    pm grant --user "$user" com.farmerbb.secondscreen.free android.permission.WRITE_SECURE_SETTINGS && touch "$state/secondscreen"
fi

if [ ! -f "$state/home-arc-tv" ]; then
    home=$(cmd package resolve-activity --brief --user "$user" -a android.intent.action.MAIN -c android.intent.category.HOME -p local.minipc.arc | tail -1)
    case "$home" in local.minipc.arc/*)
        cmd package set-home-activity --user "$user" "$home" &&
        am start --user "$user" -a android.intent.action.MAIN -c android.intent.category.HOME &&
        touch "$state/home-arc-tv";;
    esac
fi

# Only the isolated CI guest sets this kernel boot property.
if [ "$(getprop ro.boot.tvtest)" = 1 ]; then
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
        cat /system/etc/tv-apks/build-version.txt
        echo "TVTEST boot_completed=$(getprop sys.boot_completed) user=$user"
        echo "TVTEST Android release=$(getprop ro.build.version.release) sdk=$(getprop ro.build.version.sdk)"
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
                input -d 0 keyevent KEYCODE_BACK
                input -d 0 keyevent KEYCODE_HOME
            else
                echo 'TVTEST Arc Icon Match signature permission=denied'
                cat "$icon_match_start"
            fi
        fi
        dumpsys package local.minipc.arc | sed -n 's/^ *versionCode=\([0-9][0-9]*\).*$/TVTEST Arc versionCode=\1/p' | head -n 1
        cat /proc/version
        wm size
        wm get-display-windowing-mode
        cmd package resolve-activity --brief --user "$user" -a android.intent.action.MAIN -c android.intent.category.HOME
        logcat -d -s TvSetup | tail -15
        # Keep the unattended VM awake during software rendering and first-launch compilation.
        settings put system screen_off_timeout 1800000
        settings --user "$user" put system screen_off_timeout 1800000
        input keyevent KEYCODE_WAKEUP
        wm dismiss-keyguard
        if [ "$reboot_test" = 0 ] && [ "$(getprop ro.boot.tvvisualonly)" != 1 ]; then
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
        if [ "$reboot_test" = 0 ]; then
            # Local launch probes only; this VM has no network and cannot prove streaming.
            for package in org.videolan.vlc org.smarttube.beta com.brave.browser; do
                component=$(cmd package resolve-activity --brief --user "$user" -a android.intent.action.MAIN -c android.intent.category.LEANBACK_LAUNCHER -p "$package" | tail -1)
                case "$component" in "$package/"*) ;; *)
                    component=$(cmd package resolve-activity --brief --user "$user" -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -p "$package" | tail -1);;
                esac
                case "$component" in "$package/"*)
                    am start -W --windowingMode 1 --user "$user" -n "$component"
                    observed=not-resumed
                    for _ in $(seq 1 15); do
                        if dumpsys activity activities | grep -E 'topResumedActivity|mResumedActivity' | grep -Fq "$package/"; then
                            observed=resumed; break
                        fi
                        sleep 2
                    done
                    echo "TVPROFILE launch $package $observed";;
                *) echo "TVPROFILE launch $package no-launcher";;
                esac
                input -d 0 keyevent KEYCODE_HOME
            done
        fi
        resumed=
        for _ in $(seq 1 40); do
            resumed=$(dumpsys activity activities | grep -E 'topResumedActivity|mResumedActivity')
            case "$resumed" in *local.minipc.arc/com.omeda.arc.MainActivity*) break;; esac
            sleep 3
        done
        printf '%s\n' "$resumed"
        case "$resumed" in *local.minipc.arc/com.omeda.arc.MainActivity*) echo 'TVTEST Arc Home resumed';; *) echo 'TVTEST Arc Home not resumed'; echo TVINSTALL_FAILED; exit 1;; esac
        cmd uimode night
        if ! /system/bin/sh /system/etc/tv-apks/verify-public-profile.sh "$user" "$state"; then
            echo TVINSTALL_FAILED
            exit 1
        fi
        echo "TVTEST root build=$(getprop ro.build.type) selinux=$(getenforce)"
        echo "TVTEST root provider pc.ksu=$(getprop ro.pc.ksu) pc_rootd=$(getprop init.svc.pc_rootd)"
        pm path --user "$user" org.lineageos.pcroot || true
        # An actual UI-approved ordinary application is mandatory in the
        # disposable CI guest; no root grants or policy files are injected.
        if [ "$persist_test" != 1 ] ||
                ! /system/bin/sh /system/etc/tv-apks/ci-root-test.sh "$user" "$state" "$reboot_test"; then
            echo 'TVTEST ordinary-app root verification failed'
            echo TVINSTALL_FAILED
            exit 1
        fi
        # Additional shell diagnostic only; the app test above is the actual approval gate.
        if command -v su >/dev/null 2>&1 && su_result=$(timeout 15 su -c id 2>&1); then
            printf '%s\n' "$su_result"
            case "$su_result" in *'uid=0(root)'*) echo 'TVTEST shell su UID 0 verified';;
                *) echo 'TVTEST shell su did not return UID 0'; echo TVINSTALL_FAILED; exit 1;; esac
        else
            echo "TVTEST shell su unavailable or failed: ${su_result:-su not in PATH}"
            echo TVINSTALL_FAILED
            exit 1
        fi
        case "$resumed" in *local.minipc.arc/*) ;; *)
            logcat -b crash -d -t 180
            dumpsys window | grep -E 'mCurrentFocus|mFocusedApp'
            dumpsys power | grep -E 'mWakefulness=|Display Power:'
        esac
        echo "TVTEST_END"
    } > /dev/ttyS0 2>&1
    if [ "$persist_test" = 1 ]; then
        if [ "$(getprop ro.boot.tvvisualonly)" = 1 ] || [ -d /system/etc/tv-apks/lenovo-profile ]; then
            # Let the host record the displayed Arc Home before the CI guest powers off.
            sleep 15
        fi
        sync
        setprop sys.powerctl shutdown
    fi
fi


