# 05-verify.ps1
# Full verification suite: bootloader state, boot completion, Magisk install,
# live root, installed binaries, and a reboot-persistence check.
#
# Usage:
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\05-verify.ps1 `
#       -Adb 'C:\platform-tools\adb.exe'

param(
    [string]$Adb = 'C:\platform-tools\adb.exe',
    [switch]$SkipReboot
)

$ErrorActionPreference = 'SilentlyContinue'

function Q([string]$cmd) { (& $Adb shell $cmd 2>&1) -join "`n" }

$results = [ordered]@{}

$results['ADB device']        = Q 'getprop ro.product.model'
$results['Boot completed']    = Q 'getprop sys.boot_completed'
$results['Bootloader locked'] = Q 'getprop ro.boot.flash.locked'
$results['Active slot']       = Q 'getprop ro.boot.slot_suffix'
$results['vbmeta state']      = Q 'getprop ro.boot.vbmeta.device_state'
$results['su id']             = Q 'su -c id'
$results['su whoami']         = Q 'su -c whoami'
$results['Magisk daemon']     = Q 'su -c "/data/local/tmp/magisk/magisk -v"'
$results['Magisk path']       = Q 'su -c "/data/local/tmp/magisk/magisk --path"'
$results['Magisk files']      = (Q 'su -c "ls /data/adb/magisk 2>&1"').Split("`n") -join ', '

if (-not $SkipReboot) {
    Write-Host 'Rebooting for persistence check...'
    & $Adb reboot 2>&1 | Out-Null
    $deadline = (Get-Date).AddSeconds(240)
    do {
        Start-Sleep -Seconds 5
        $out = & $Adb devices 2>$null
    } while ($out -notmatch '(?m)^\S+\s+device\s*$' -and (Get-Date) -lt $deadline)
    $results['After reboot: boot completed'] = Q 'getprop sys.boot_completed'
    $results['After reboot: bootloader']     = Q 'getprop ro.boot.flash.locked'
    $results['After reboot: su id']          = Q 'su -c id'
}

Write-Host ''
Write-Host '======= VERIFICATION RESULT ======='
foreach ($k in $results.Keys) {
    "{0,-30} {1}" -f $k, ($results[$k] -replace "`n",' ')
}

$ok = ($results['su id'] -match 'uid=0\(root\)') -and
      ($results['Bootloader locked'] -match '^0') -and
      ($results['Magisk path'] -match '/debug_ramdisk')
if (-not $SkipReboot) {
    $ok = $ok -and ($results['After reboot: su id'] -match 'uid=0\(root\)')
}
Write-Host ''
Write-Host $(if ($ok) { 'RESULT: ROOT VERIFIED (persistent)' } else { 'RESULT: CHECK FAILED - see table above' })
