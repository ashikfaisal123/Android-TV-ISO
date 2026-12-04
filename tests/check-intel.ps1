[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$Serial,
    [string]$Adb = "adb",
    [string]$PreviousReport
)
$ErrorActionPreference = "Stop"
function Read-Guest([string]$Command) {
    # Preserve embedded quotes across Windows PowerShell's native argument parsing.
    $encoded = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Command))
    $ErrorActionPreference = "Continue"
    $result = & $Adb -s $Serial shell "echo $encoded | base64 -d | sh" 2>&1
    if ($LASTEXITCODE -ne 0) { return "Unavailable ($LASTEXITCODE): $result" }
    return ($result -join "`n").Trim()
}
if ((& $Adb -s $Serial get-state) -ne "device") { throw "Authorize this device and check its serial with adb devices." }
$report = [ordered]@{
    time = (Get-Date -Format o)
    build = Read-Guest 'getprop ro.build.fingerprint'
    boot = Read-Guest 'cat /proc/sys/kernel/random/boot_id'
    cpu = Read-Guest 'grep -m1 "model name" /proc/cpuinfo'
    abi = Read-Guest 'getprop ro.product.cpu.abilist'
    pci = Read-Guest 'for p in /sys/bus/pci/devices/*; do c=$(cat $p/class); case "$c" in 0x03*|0x02*) echo "$c $(cat $p/vendor):$(cat $p/device) $(readlink $p/driver)";; esac; done'
    graphics = Read-Guest 'dumpsys SurfaceFlinger | grep -iE '^[[:space:]]*GLES[[:space:]]*:''
    wifi = Read-Guest 'cmd wifi status'
    size = Read-Guest 'wm size'
    windowMode = Read-Guest 'wm get-display-windowing-mode'
    home = Read-Guest 'cmd package resolve-activity --brief --user current -a android.intent.action.MAIN -c android.intent.category.HOME'
    packages = Read-Guest 'pm list packages -3 --user current'
    installer = Read-Guest 'logcat -d -s TvSetup | tail -60'
}
Read-Guest 'am start --user current -a android.settings.SETTINGS' | Out-Null
Start-Sleep -Seconds 2
Read-Guest 'input keyevent KEYCODE_HOME' | Out-Null
Start-Sleep -Seconds 3
$report['resumed'] = Read-Guest 'dumpsys activity activities | grep topResumedActivity | head -n 1'
$report['syntheticHomePassed'] = $report.resumed -match 'com\.klevico\.monet/'
if ($PreviousReport) {
    $previous = Get-Content -LiteralPath $PreviousReport -Raw | ConvertFrom-Json
    $report['sameBuild'] = ($previous.build -eq $report.build)
    $report['bootChanged'] = ($previous.boot -ne $report.boot)
    $report['sizeMatchesPreviousBoot'] = ($previous.size -eq $report.size)
    $report['homeMatchesPreviousBoot'] = ($previous.home -eq $report.home)
}
$output = Join-Path (Get-Location) ("intel-tv-" + (Get-Date -Format "yyyyMMdd-HHmmss") + ".json")
$report | ConvertTo-Json -Depth 4 | Set-Content -Encoding UTF8 -LiteralPath $output
Write-Output $output
