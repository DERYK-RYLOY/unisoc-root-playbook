# 03-patch-boot.ps1
# Extracts Magisk's official patcher from the APK and patches the boot image
# ON THE PHONE through ADB. No Magisk app UI interaction required.
#
# REQUIRES: bootloader unlocked, Android booted, ADB working, USB debugging on.
#
# Usage:
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\03-patch-boot.ps1 `
#       -Apk 'C:\phone\Magisk-v31.1.apk' `
#       -BootImage 'C:\phone\unlock\boot_b.bin' `
#       -Output 'C:\phone\unlock\magisk_patched_boot.img'

param(
    [Parameter(Mandatory=$true)][string]$Apk,
    [Parameter(Mandatory=$true)][string]$BootImage,
    [Parameter(Mandatory=$true)][string]$Output,
    [string]$Adb = 'C:\platform-tools\adb.exe',
    [string]$Abi = 'arm64-v8a',           # use 'armeabi-v7a' for 32-bit devices
    [string]$ExpectedSha256 = '89cefac0a318afa39fb3880c45c87b036c05bc1ebf02a7a715b7f8d7c26ac6e7'
)

$ErrorActionPreference = 'Stop'

# 1. Verify the official Magisk APK
$actual = (Get-FileHash $Apk -Algorithm SHA256).Hash.ToLower()
if ($actual -ne $ExpectedSha256) {
    throw "Magisk APK hash mismatch. Got $actual, expected $ExpectedSha256. Do not use this APK."
}
Write-Host "Magisk APK verified: $actual"

# 2. Extract the APK (it is a ZIP)
$src = Join-Path $env:TEMP 'magiskapk'
Remove-Item $src -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $src | Out-Null
Copy-Item $Apk "$src\magisk.apk"
Set-Location $src
tar -xf magisk.apk

# 3. Install the app and push the stock boot image
& $Adb install -r $Apk
& $Adb push $BootImage /sdcard/Download/boot.img
& $Adb shell mkdir -p /data/local/tmp/magisk

$pair = @{
    'assets\boot_patch.sh'                 = 'boot_patch.sh'
    'assets\util_functions.sh'             = 'util_functions.sh'
    "lib\$Abi\libmagiskboot.so"            = 'magiskboot'
    "lib\$Abi\libmagiskinit.so"            = 'magiskinit'
    "lib\$Abi\libmagisk.so"                = 'magisk'
    "lib\$Abi\libinit-ld.so"               = 'init-ld'
    "lib\$Abi\libbusybox.so"               = 'busybox'
}
foreach ($k in $pair.Keys) {
    if (-not (Test-Path (Join-Path $src $k))) { throw "Missing in APK: $k" }
    & $Adb push (Join-Path $src $k) "/data/local/tmp/magisk/$($pair[$k])"
}
& $Adb shell chmod -R 755 /data/local/tmp/magisk

# 4. Run Magisk's official patcher
& $Adb shell "cd /data/local/tmp/magisk && KEEPVERITY=false KEEPFORCEENCRYPT=false PATCHVBMETAFLAG=false RECOVERYMODE=false LEGACYSAR=false sh boot_patch.sh /sdcard/Download/boot.img"

# 5. Pull and validate the patched image
& $Adb pull /data/local/tmp/magisk/new-boot.img $Output
$b = [IO.File]::ReadAllBytes($Output)
$magic = [Text.Encoding]::ASCII.GetString($b[0..7])
if ($magic -ne 'ANDROID!') { throw "Patched image is not a valid boot image (magic: '$magic')" }
Write-Host "Patched image OK: $Output"
Write-Host "SHA256: $((Get-FileHash $Output -Algorithm SHA256).Hash)"
