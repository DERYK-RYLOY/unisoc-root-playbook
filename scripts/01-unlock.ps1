# 01-unlock.ps1
# Four-stage BootROM bootloader unlock for UNISOC/Spreadtrum devices.
# REQUIRES: phone already in download mode (Volume-Down + USB combo).
# DESTRUCTIVE: erase splloader copies, replace uboot temporarily, patch misc.
# Back up all partitions before running (see scripts/02-dump-partitions.ps1).
#
# Usage:
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\01-unlock.ps1 -UnlockDir 'C:\phone\unlock'

param(
    [string]$UnlockDir = 'C:\path\to\phone\unlock',
    [int]$WaitSeconds = 300
)

$ErrorActionPreference = 'SilentlyContinue'
Set-Location $UnlockDir
$log = Join-Path $UnlockDir 'unlock-run.log'

function W([string]$m) {
    "$(Get-Date -Format 'HH:mm:ss')  $m" | Out-File -FilePath $log -Append -Encoding utf8
}

function Wait-Port([int]$sec) {
    $deadline = (Get-Date).AddSeconds($sec)
    while ((Get-Date) -lt $deadline) {
        $p = Get-PnpDevice -PresentOnly -Class Ports |
            Where-Object { $_.FriendlyName -like '*SPRD U2S Diag*' } |
            Select-Object -First 1
        if ($p) { W "port UP: $($p.FriendlyName)"; return $true }
        Start-Sleep -Milliseconds 500
    }
    W "port TIMEOUT after ${sec}s"
    return $false
}

function Run([string]$name, [string[]]$cmdArgs) {
    W "START $name"
    & '.\spd_dump.exe' @cmdArgs *> (Join-Path $UnlockDir "$name.log")
    W "END $name (exit $LASTEXITCODE)"
}

W '===== unlock run started ====='
if (-not (Wait-Port $WaitSeconds)) { W 'ABORT: download-mode port never appeared'; exit 1 }

# Stage 1: erase signed SPL copies, install cboot (keeps device in download mode)
Run 'stage1' @('--verbose','2','--wait','60','exec_addr','0x4ee8',
    'fdl','fdl1-dl.bin','0x5000',
    'fdl','fdl2-dl.bin','0x9efffe00',
    'exec','e','splloader','e','splloader_bak','w','uboot','fdl2-cboot.bin','reset')
Start-Sleep -Seconds 4
if (-not (Wait-Port 240)) { W 'STOP: port did not return after stage1'; exit 1 }

# Stage 2: unlock payload (exit code may be 1 from stderr; verify in stage 3)
Run 'stage2' @('--verbose','2','--wait','60','exec_addr','0x4ee8',
    'fdl','spl-unlock.bin','0x5000')
Start-Sleep -Seconds 4
if (-not (Wait-Port 240)) { W 'STOP: port missing before stage3'; exit 1 }

# Stage 3: verify unlock state
Run 'stage3' @('--verbose','2','--wait','60','exec_addr','0x4ee8',
    'fdl','fdl1-dl.bin','0x5000',
    'fdl','fdl2-dl.bin','0x9efffe00',
    'exec','verbose','2','read_part','miscdata','8192','64','m2.bin','reset')
if (Test-Path 'm2.bin') {
    $b = [IO.File]::ReadAllBytes((Join-Path $UnlockDir 'm2.bin'))
    $nz = ($b | Where-Object { $_ -ne 0 }).Count
    W "m2.bin non-zero bytes: $nz / 64  $(if ($nz -gt 0) {'=> UNLOCKED'} else {'=> STILL LOCKED - do not continue'})"
    if ($nz -eq 0) { W 'ABORT: unlock did not take'; exit 1 }
}
Start-Sleep -Seconds 4
if (-not (Wait-Port 240)) { W 'STOP: port missing before stage4'; exit 1 }

# Stage 4: restore patched SPL + original u-boot, wipe misc
Run 'stage4' @('--verbose','2','--wait','60','exec_addr','0x4ee8',
    'fdl','fdl1-dl.bin','0x5000',
    'fdl','fdl2-dl.bin','0x9efffe00',
    'exec','w','splloader','u-boot-spl-16k-sign.bin',
    'w','uboot','uboot_bak.bin',
    'w','misc','misc-wipe.bin','reset')

W '===== stages done; wait for Android, then run 05-verify.ps1 ====='
