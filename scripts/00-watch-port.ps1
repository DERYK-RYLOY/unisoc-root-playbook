# 00-watch-port.ps1
# Waits for the SPRD U2S Diag port and runs a READ-ONLY BootROM probe.
# No writes. Safe to leave running while you do the Volume-Down combo.
#
# Usage:
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\00-watch-port.ps1

param(
    [string]$UnlockDir = 'C:\path\to\phone\unlock',
    [int]$WaitMinutes = 10
)

$ErrorActionPreference = 'SilentlyContinue'
Set-Location $UnlockDir
$log = Join-Path $UnlockDir 'watch-port.log'
$deadline = (Get-Date).AddMinutes($WaitMinutes)

function W([string]$m) {
    "$(Get-Date -Format 'HH:mm:ss')  $m" | Out-File -FilePath $log -Append -Encoding utf8
}

W 'watcher started; waiting for SPRD U2S Diag port'

$hit = $null
while ((Get-Date) -lt $deadline) {
    $hit = Get-PnpDevice -PresentOnly -Class Ports |
        Where-Object { $_.FriendlyName -like '*SPRD U2S Diag*' } |
        Select-Object -First 1
    if ($hit) {
        W "PORT UP: $($hit.FriendlyName) [$($hit.InstanceId)]"
        # Read-only: chip UID + unlock-state byte. No writes.
        & '.\spd_dump.exe' --verbose 2 --wait 60 `
            exec_addr 0x4ee8 `
            fdl fdl1-dl.bin 0x5000 `
            fdl fdl2-dl.bin 0x9efffe00 `
            exec verbose 2 chip_uid read_part miscdata 8192 64 m_check.bin reset `
            *> (Join-Path $UnlockDir 'watch-probe.log')
        W "probe finished (see watch-probe.log)"
        if (Test-Path 'm_check.bin') {
            $b = [IO.File]::ReadAllBytes((Join-Path $UnlockDir 'm_check.bin'))
            $nz = ($b | Where-Object { $_ -ne 0 }).Count
            W "m_check.bin non-zero bytes: $nz / 64  $(if ($nz -eq 0) {'=> LOCKED'} else {'=> UNLOCKED'})"
        }
        W 'watcher exiting'
        exit 0
    }
    Start-Sleep -Milliseconds 500
}

W 'TIMEOUT: port never appeared'
W 'watcher exiting'
