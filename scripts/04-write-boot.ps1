# 04-write-boot.ps1
# Writes a Magisk-patched boot image to the active slot via BootROM (spd_dump).
# Used instead of fastboot because this device's fastboot hangs on "Fetching super".
# DESTRUCTIVE: overwrites the boot partition. Back up the original first.
#
# Usage:
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\04-write-boot.ps1 `
#       -UnlockDir 'C:\phone\unlock' -Image 'C:\phone\unlock\magisk_patched_boot.img' -Slot '_b'

param(
    [string]$UnlockDir = 'C:\path\to\phone\unlock',
    [Parameter(Mandatory=$true)][string]$Image,
    [ValidateSet('_a','_b')][string]$Slot = '_b',
    [int]$WaitMinutes = 10
)

$ErrorActionPreference = 'SilentlyContinue'

$imageName = Split-Path $Image -Leaf
Copy-Item $Image (Join-Path $UnlockDir $imageName) -Force
Set-Location $UnlockDir

$log = Join-Path $UnlockDir 'write-root.log'
$deadline = (Get-Date).AddMinutes($WaitMinutes)
function W([string]$m) {
    "$(Get-Date -Format 'HH:mm:ss')  $m" | Out-File -FilePath $log -Append -Encoding utf8
}

# Validate image before writing
$b = [IO.File]::ReadAllBytes((Join-Path $UnlockDir $imageName))
$magic = [Text.Encoding]::ASCII.GetString($b[0..7])
if ($magic -ne 'ANDROID!') { W "ABORT: image magic is '$magic', not ANDROID!"; exit 1 }
W "image verified: $imageName ($($b.Length) bytes), target boot$Slot"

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
            exec "w boot$Slot" $imageName reset `
            *> (Join-Path $UnlockDir 'write-root-out.log')
        W "spd_dump finished (exit $LASTEXITCODE)"
        W 'watcher exiting'
        exit 0
    }
    Start-Sleep -Milliseconds 500
}
W 'TIMEOUT: port never appeared'
W 'watcher exiting'
