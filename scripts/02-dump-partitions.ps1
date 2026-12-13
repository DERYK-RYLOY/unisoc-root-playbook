# 02-dump-partitions.ps1
# Dumps boot/init_boot/vbmeta partitions through BootROM for backup and patching.
# REQUIRES: phone in download mode. Read-only with respect to the phone's data.
#
# Usage:
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\02-dump-partitions.ps1 -UnlockDir 'C:\phone\unlock'

param(
    [string]$UnlockDir = 'C:\path\to\phone\unlock',
    [int]$WaitMinutes = 10
)

$ErrorActionPreference = 'SilentlyContinue'
Set-Location $UnlockDir
$log = Join-Path $UnlockDir 'dump-initboot.log'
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
        W "port UP: $($hit.FriendlyName) [$($hit.InstanceId)]"
        & '.\spd_dump.exe' --verbose 2 --wait 300 `
            exec_addr 0x4ee8 `
            fdl fdl1-dl.bin 0x5000 `
            fdl fdl2-dl.bin 0x9efffe00 `
            exec r init_boot_a r init_boot_b r boot_a r boot_b r vbmeta_a r vbmeta_b reset `
            *> (Join-Path $UnlockDir 'dump-out.log')
        W "dump finished (exit $LASTEXITCODE)"
        foreach ($f in @('init_boot_a.bin','init_boot_b.bin','boot_a.bin','boot_b.bin','vbmeta_a.bin','vbmeta_b.bin')) {
            if (Test-Path $f) { W "$f = $((Get-Item $f).Length) bytes" } else { W "$f MISSING" }
        }
        # Identify which partition actually holds the ramdisk
        foreach ($f in @('boot_a.bin','boot_b.bin','init_boot_a.bin','init_boot_b.bin')) {
            if (Test-Path $f) {
                $fs = [IO.File]::OpenRead((Join-Path $UnlockDir $f))
                $buf = New-Object byte[] 8
                $null = $fs.Read($buf, 0, 8)
                $fs.Close()
                W "$f magic = $([Text.Encoding]::ASCII.GetString($buf))"
            }
        }
        W 'watcher exiting'
        exit 0
    }
    Start-Sleep -Milliseconds 500
}
W 'TIMEOUT: port never appeared'
W 'watcher exiting'
