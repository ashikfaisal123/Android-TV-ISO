@echo off
setlocal EnableExtensions DisableDelayedExpansion
cd /d "%~dp0"
title Lenovo TV fullscreen test
if not exist adb.exe (
 echo Save this file in the platform-tools folder next to adb.exe.
 goto :finish
)
set "tv=192.168.50.106:32781"
adb.exe connect %tv% >nul 2>&1
adb.exe -s %tv% get-state 2>nul | findstr /x device >nul && goto :connected
echo Open Wireless debugging on the Lenovo. Read the connection port on the main page.
set "tvPort="
set /p "tvPort=Connection port for 192.168.50.106: "
set tvPort 2>nul | findstr /r /x "tvPort=[0-9][0-9]*" >nul || goto :finish
set "tv=192.168.50.106:%tvPort%"
adb.exe connect %tv%
adb.exe -s %tv% get-state 2>nul | findstr /x device >nul || goto :finish
:connected
adb.exe -s %tv% push "%~f0" /data/local/tmp/lenovo-tv-fullscreen.cmd >nul || goto :finish
adb.exe -s %tv% shell "tr -d '\r' < /data/local/tmp/lenovo-tv-fullscreen.cmd | sed '1,/^#ANDROID_START$/d' | sh"
:finish
pause
exit /b
#ANDROID_START
if ! wm shell desktopmode help 2>&1 | grep -q 'moveTaskOutOfDesk'; then
    echo 'This Android session does not expose the desktop fullscreen command. Send this message here.'
    exit 1
fi
echo 'Connected. Open Brave or VLC from Arc. Close this window to stop the test.'
echo 'Only foreground freeform apps on the main display will be moved.'
last=
pending=
while :; do
    snapshot=$(dumpsys activity activities | awk '
        /^Display #[0-9]+/ {main=($2 ~ /^#0(:|$)/)}
        main && /Task\{/ && /type=standard / && / mode=[^ ]+/ {
            for(i=1;i<=NF;i++) {
                if($i ~ /^#[0-9]+$/) id=substr($i,2)
                if($i ~ /^mode=/) mode[id]=substr($i,6)
            }
        }
        main && /topResumedActivity=ActivityRecord/ && !focused {
            for(i=1;i<=NF;i++) if($i ~ /^t[0-9]+[} ]?$/) {
                focused=$i; gsub(/[^0-9]/,"",focused)
            }
        }
        END {if(focused && mode[focused]) print focused,mode[focused]}
    ')
    if [ -n "$pending" ]; then
        [ "$snapshot" != "$pending freeform" ] || echo "Task $pending still reports freeform. Please share this result."
        pending=
    fi
    if [ -z "$snapshot" ]; then
        [ "$last" = unknown ] || echo 'Waiting for a foreground app task on display 0.'
        last=unknown
    elif [ "$snapshot" != "$last" ]; then
        last=$snapshot
        set -- $snapshot
        if [ "$2" = freeform ]; then
            echo "Requesting fullscreen for task $1."
            pending=$1
            wm shell desktopmode moveTaskOutOfDesk "$1"
        else
            echo "Foreground task $1 reports $2."
        fi
    fi
    sleep 3
done
