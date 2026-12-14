# UNISOC / SPREADTRUM ROOT PLAYBOOK

> **Complete field guide — itel A665L / A70, SC9863A (`sp9863a`), Android 13**
>
> This document is the ordered record of a real root performed on a physical device.
> Commands shown here were executed; outputs shown are the actual outputs observed.
> Read it top to bottom before touching a phone.

---

## 0. Document conventions

Commands are written for **Windows PowerShell** unless a `sh` block is shown (those run on the phone through ADB).

Set these once at the start of every session:

```powershell
$PHONE   = 'C:\path\to\your\phone\folder'
$ADB     = "$PHONE\platform-tools\adb.exe"
$FB      = "$PHONE\platform-tools\fastboot.exe"
$UNLOCK  = "$PHONE\unlock"
$SPD     = '.\spd_dump.exe'          # run from inside $UNLOCK
```

Device-specific values discovered during the real run:

| Property | Value |
|---|---|
| `ro.product.model` | `itel_A665L` |
| `ro.product.brand` | `itel` |
| `ro.hardware` | `A665L` |
| `ro.board.platform` | `sp9863a` |
| Chipset | UNISOC / Spreadtrum SC9863A |
| Android | 13 |
| Active slot | `_b` |
| Boot header version | 4 |
| Original u-boot SHA256 | `04A728B3AFC4F7AAF28ED4AB683E7FA78F7A1C7776729E9CB3793993744D7E3F` |

**Never hardcode a partition file from another phone.** Generate everything from the target device or verify its hash against a known-good backup of that same device.

---

## 1. Scope and applicability

### Works on

- UNISOC / Spreadtrum chipsets: SC9863A, SC9863A1, UM312/512, UMS312/512, and closely related platforms where `spd_dump` supports the BootROM path.
- itel, Tecno, Infinix, and other Transsion-group phones using those chipsets.
- Android 10–14 devices with A/B slots and a `boot` partition that contains the ramdisk.

### Does not transfer directly

- Qualcomm devices (EDL / `fastboot flashing unlock` instead).
- MediaTek devices (MTK download mode / different toolchain).
- Phones with a **locked BootROM** where the CVE-2022-38694 signature-bypass stub does not execute. The read-only probe in Phase 3 tells you before any write.
- Devices where the generic ramdisk lives in `init_boot` instead of `boot` — see [the decision point in Phase 5](#52-decision-point-boot-vs-init_boot).

### What you need on the PC

1. **platform-tools** (ADB + fastboot).
2. **spd_dump** — the Spreadtrum BootROM/FDL tool (`TomKing062/spreadtrum_flash` builds), plus the matching `fdl1-dl.bin`, `fdl2-dl.bin`, and the `custom_exec_no_verify_4ee8.bin` signature-bypass stub.
3. **SPRD USB drivers** — specifically the `SPRD U2S Diag` COM port driver. Without it, Windows will never expose the download-mode port.
4. **Official Magisk APK** — only from `github.com/topjohnwu/Magisk/releases`.
5. A **data-capable USB cable** and a direct USB port on the PC (no hub, no monitor port).

---

## 2. How this root actually works — architecture

Understanding the layers prevents most mistakes.

```
┌─────────────────────────────────────────────┐
│ Android (ADB, Wireless debugging, Dev opts) │  ← what the toggles control
├─────────────────────────────────────────────┤
│ boot / init_boot partition (ramdisk, Magisk)│  ← what root patches
├─────────────────────────────────────────────┤
│ uboot / splloader (bootloader)              │  ← what "locked" lives in
├─────────────────────────────────────────────┤
│ BootROM (read-only silicon)                 │  ← where spd_dump talks
└─────────────────────────────────────────────┘
```

Four separate facts that are constantly confused:

1. **OEM unlocking toggle** = a permission bit saying "an unlock command may be accepted". It is set through Developer Options and stored in the `misc` partition.
2. **Bootloader unlock** = patching the unlock-state bytes in `misc` and replacing the signed SPL with a patched one. Done through BootROM, **not** through Android.
3. **Root** = a modified ramdisk in the boot image containing Magisk's `init`. Done by patching and rewriting the boot partition.
4. **ADB/root shell** = a consequence of 3, not a way to achieve 2.

The BootROM is read-only silicon and cannot be damaged by flashing; a "brick" here is almost always a wrong image that can be overwritten again. That is why every step in this guide is reversible.

---

## 3. Preflight and safety gates

### 3.1 Do these before anything else

```powershell
# Confirm the phone is visible
& $ADB devices -l

# Record the real state (write these down)
& $ADB shell getprop ro.product.model
& $ADB shell getprop ro.board.platform
& $ADB shell getprop ro.build.version.release
& $ADB shell getprop ro.boot.slot_suffix
& $ADB shell getprop ro.boot.flash.locked
& $ADB shell getprop ro.boot.vbmeta.device_state
```

Expected on the target device:

```text
itel_A665L
sp9863a
13
_b
1                       ← locked, before the unlock
unlocked                ← vbmeta state (may already report unlocked)
```

### 3.2 Charge

Bootloader/download mode does not charge the battery. **Start at 100%** or wall-charge for 45–60 minutes first. A phone showing a charging icon but no USB data connection is off and only drawing trickle power — it will not enumerate.

### 3.3 Verify the cable and driver

```powershell
Get-PnpDevice -PresentOnly -Class Ports |
  Where-Object { $_.FriendlyName -match 'SPRD|Diag' } |
  Select-Object Status, FriendlyName
```

You want to see `SPRD U2S Diag (COMx)` registered. If you see `Unknown USB Device (Device Descriptor Request Failed)`, the cable or port is the problem, not the phone.

### 3.4 Back up before every write

The four stages of the unlock each overwrite something. Dump and hash first:

```powershell
Set-Location $UNLOCK
& $SPD --wait 300 exec_addr 0x4ee8 `
  fdl fdl1-dl.bin 0x5000 `
  fdl fdl2-dl.bin 0x9efffe00 `
  exec r splloader r uboot r misc r boot_a r boot_b r vbmeta_a r vbmeta_b reset

Get-FileHash splloader.bin,uboot.bin,misc.bin,boot_a.bin,boot_b.bin,vbmeta_a.bin,vbmeta_b.bin -Algorithm SHA256
```

Keep these files outside the working folder too. They are the rollback path.

---

## 4. Phase 0 — Why ADB cannot do this

This is the question that causes the most wasted time. Answer it before proceeding.

```powershell
& $ADB shell settings get global adb_enabled          # 1  → USB debugging is on
& $ADB shell getprop ro.boot.flash.locked             # 1  → bootloader still LOCKED
```

Turning on **OEM unlocking**, **USB debugging**, and **Wireless debugging** gives you an ADB shell *inside* Android. The bootloader sits *below* Android. No developer option crosses that boundary:

- `fastboot oem unlock` → `FAILED (remote: 'Unlock bootloader fail.')`
- `fastboot flashing unlock` → `FAILED (remote: 'unknown cmd.')`
- `spd_dump --kick` from a booted Android → `find port failed`
- `spd_dump e_bl` from fastboot → no diag port found

These were all tested on the target device. The only reliable entry is the physical BootROM combo described next.

---

## 5. Phase 1 — Entering BootROM mode (the one unavoidable button press)

**This is the only step that requires hands on the phone.** It is a hardware security gate, not a software limitation.

### Exact sequence

1. Power the phone **fully off** (hold Power → Power off; wait until the screen is black and vibration stops).
2. **Unplug** the USB cable from the phone.
3. Press and **hold Volume Down**.
4. While holding, **plug the cable into the phone**.
5. Keep holding for **20–30 seconds**, then release.
6. If the port does not appear, **repeat 5–10 times**. On the target device it took about 11 attempts over ~10 minutes before the port stuck. This is normal.

### Confirm before writing anything

```powershell
Get-PnpDevice -PresentOnly -Class Ports |
  Where-Object { $_.FriendlyName -like '*SPRD U2S Diag*' } |
  Select-Object Status, FriendlyName, InstanceId
```

Success looks like:

```text
OK   SPRD U2S Diag (COM7)   USB\VID_1782&PID_4D00\...
```

To avoid missing the short window, use the watcher in [`scripts/00-watch-port.ps1`](scripts/00-watch-port.ps1). It waits for the port and runs a **read-only** probe automatically:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\00-watch-port.ps1
```

### Read-only unlock-state probe

```powershell
Set-Location $UNLOCK
& $SPD --verbose 2 --wait 60 `
  exec_addr 0x4ee8 `
  fdl fdl1-dl.bin 0x5000 `
  fdl fdl2-dl.bin 0x9efffe00 `
  exec verbose 2 chip_uid read_part miscdata 8192 64 m_check.bin reset
```

Interpret `m_check.bin`:

- **64 zero bytes** → still locked.
- **32-byte string + two 16-byte hashes** (63/64 non-zero) → unlocked.

On the target device the first probe returned 64 zeros — locked, as expected.

---

## 6. Phase 2 — Bootloader unlock (four staged writes)

`exec_addr 0x4ee8` is the CVE-2022-38694 signature-bypass stub. It runs from BootROM and lets unsigned loaders execute. It lives in RAM only and changes nothing permanently by itself.

> **Critical:** stage 1 writes a custom loader (`fdl2-cboot.bin`) into `uboot`. After stage 1's reset the phone boots into that loader and **stays in download mode**, so stages 2–4 reconnect without another button press. Only Phase 1's combo is needed.

### Stage 1 — erase signed SPL copies, install cboot

```powershell
& $SPD --verbose 2 --wait 300 `
  exec_addr 0x4ee8 `
  fdl fdl1-dl.bin 0x5000 `
  fdl fdl2-dl.bin 0x9efffe00 `
  exec e splloader e splloader_bak w uboot fdl2-cboot.bin reset
```

### Stage 2 — run the unlock payload

```powershell
& $SPD --verbose 2 --wait 300 `
  exec_addr 0x4ee8 `
  fdl spl-unlock.bin 0x5000
```

> PowerShell may report `exit 1` here because `spd_dump` writes progress to stderr. Do not judge this stage by its exit code — judge it by the state byte in stage 3.

### Stage 3 — verify the unlock byte

```powershell
& $SPD --verbose 2 --wait 300 `
  exec_addr 0x4ee8 `
  fdl fdl1-dl.bin 0x5000 `
  fdl fdl2-dl.bin 0x9efffe00 `
  exec verbose 2 read_part miscdata 8192 64 m2.bin reset
```

Observed result:

```text
m2.bin non-zero bytes: 63 / 64  => UNLOCKED
```

**Do not proceed to stage 4 unless this says UNLOCKED.**

### Stage 4 — restore patched SPL + original u-boot

```powershell
& $SPD --verbose 2 --wait 300 `
  exec_addr 0x4ee8 `
  fdl fdl1-dl.bin 0x5000 `
  fdl fdl2-dl.bin 0x9efffe00 `
  exec w splloader u-boot-spl-16k-sign.bin w uboot uboot_bak.bin w misc misc-wipe.bin reset
```

### Verify the patched SPL came from this phone

`u-boot-spl-16k-sign.bin` must be generated from the target's own `splloader.bin`:

```powershell
$tmp = "$env:TEMP\splcheck"
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
Copy-Item "$PHONE\BACKUP\bootloader-originals\splloader.bin" "$tmp\splloader.bin"
Copy-Item "$UNLOCK\gen_spl-unlock.exe" $tmp
Set-Location $tmp
& .\gen_spl-unlock.exe splloader.bin
Get-FileHash splloader.bin -Algorithm SHA256
```

This must match the hash of `unlock\u-boot-spl-16k-sign.bin`. On the target device both were `93F105244A65A00CF7A443D48C9A7D8E41B97ACDC7CC4205B05BE7DC6366E70F`.

Use [`scripts/01-unlock.ps1`](scripts/01-unlock.ps1) to run all four stages with automatic port detection and logging.

---

## 7. Phase 3 — After the unlock: data wipe and ADB recovery

Unlocking wipes user data. The phone boots into the setup wizard, and **USB debugging is off again** — so ADB disappears. This is expected, not a failure.

1. Complete or skip the setup wizard to reach the home screen.
2. Settings → About phone → tap **Build number** 7 times.
3. Settings → Developer options → **USB debugging ON** (and OEM unlocking again, for completeness).
4. Leave the phone plugged in with the same data cable.

The wipe also removes user-installed apps. If a dialer or messaging app was
installed from Play/F-Droid before the unlock, it is gone now. This ROM has no
stock `DIAL` activity of its own, so the calling app must be reinstalled after
ADB returns. The debloat playbook documents the full recovery, including the
Transsion broadcast gate that can block SMS to a third-party replacement:
[`docs/07-comms-recovery.md`](../itel-a665l-debloat-playbook/docs/07-comms-recovery.md).

Verify:

```powershell
& $ADB devices -l
& $ADB shell getprop ro.boot.flash.locked   # → 0
& $ADB shell getprop sys.boot_completed      # → 1
& $ADB shell getprop ro.boot.vbmeta.device_state  # → unlocked
```

---

## 8. Phase 4 — Get the boot image

### 8.1 Check which partition holds the ramdisk

```powershell
& $ADB shell "ls /dev/block/by-name/ | grep -E 'boot|vbmeta|init|recovery' | sort"
```

The target device reported both `boot_a/b` and `init_boot_a/b`, and active slot `_b`.

### 8.2 ADB cannot read the partition

```powershell
& $ADB shell "dd if=/dev/block/by-name/boot_b of=/sdcard/boot_b.img bs=1M count=64"
# dd: /dev/block/by-name/boot_b: Permission denied
```

Fastboot cannot fetch it either:

```text
fastboot: error: Unable to get max-fetch-size. Device does not support fetch command.
```

So dump it through BootROM. Use the watcher in [`scripts/02-dump-partitions.ps1`](scripts/02-dump-partitions.ps1), which requires one more short Volume-Down entry:

```powershell
& $SPD --verbose 2 --wait 300 `
  exec_addr 0x4ee8 `
  fdl fdl1-dl.bin 0x5000 `
  fdl fdl2-dl.bin 0x9efffe00 `
  exec r init_boot_a r init_boot_b r boot_a r boot_b r vbmeta_a r vbmeta_b reset
```

Observed dump on the target device:

```text
init_boot_a.bin   8,388,608 bytes
init_boot_b.bin   8,388,608 bytes
boot_a.bin       67,108,864 bytes
boot_b.bin       67,108,864 bytes
vbmeta_a.bin      1,048,576 bytes
vbmeta_b.bin      1,048,576 bytes
```

### <a name="52-decision-point-boot-vs-init_boot"></a>8.3 Decision point — `boot` vs `init_boot`

Check the magic and header:

```powershell
$p = "$UNLOCK\boot_b.bin"
$b = [IO.File]::ReadAllBytes($p)
[Text.Encoding]::ASCII.GetString($b[0..7])       # must be "ANDROID!"
```

On the target device:

- `boot_b.bin` → valid `ANDROID!` header, header version **4**, kernel 37,411,328 bytes, ramdisk 1,567,262 bytes.
- `init_boot_a.bin` / `init_boot_b.bin` → **all zeros**, no embedded image.

**Conclusion:** patch `boot_b`, not `init_boot_b`. Do not assume Android 13 always means `init_boot` — check the actual image. An all-zero `init_boot` means the phone uses the classic `boot` ramdisk.

Also check whether the two slots are identical:

```powershell
Get-FileHash boot_a.bin,boot_b.bin -Algorithm SHA256
```

On the target device they differed, so only the active slot `_b` was patched and flashed.

---

## 9. Phase 5 — Patch the boot image with official Magisk tooling (no app UI)

### 9.1 Download and verify Magisk

```powershell
$apk = "$PHONE\Magisk-v31.1.apk"
Invoke-WebRequest "https://github.com/topjohnwu/Magisk/releases/download/v31.1/Magisk-v31.1.apk" -OutFile $apk
(Get-FileHash $apk -Algorithm SHA256).Hash
# expected: 89cefac0a318afa39fb3880c45c87b036c05bc1ebf02a7a715b7f8d7c26ac6e7
```

Compare against the digest published in the GitHub release API. Never take a Magisk APK from a mirror, forum, or Telegram channel.

### 9.2 Extract the official patcher from the APK

An APK is a ZIP. Extract `assets/boot_patch.sh`, `assets/util_functions.sh`, and the `arm64-v8a` native libraries:

```powershell
$src = "$env:TEMP\magiskapk"
New-Item -ItemType Directory -Force -Path $src | Out-Null
Copy-Item $apk "$src\magisk.apk"
Set-Location $src
tar -xf magisk.apk
```

### 9.3 Stage the patcher on the phone

```powershell
& $ADB install -r $apk
& $ADB push "$UNLOCK\boot_b.bin" /sdcard/Download/boot_b.img
& $ADB shell mkdir -p /data/local/tmp/magisk

$pair = @{
  'assets\boot_patch.sh'              = 'boot_patch.sh'
  'assets\util_functions.sh'          = 'util_functions.sh'
  'lib\arm64-v8a\libmagiskboot.so'    = 'magiskboot'
  'lib\arm64-v8a\libmagiskinit.so'    = 'magiskinit'
  'lib\arm64-v8a\libmagisk.so'        = 'magisk'
  'lib\arm64-v8a\libinit-ld.so'       = 'init-ld'
  'lib\arm64-v8a\libbusybox.so'       = 'busybox'
}
foreach ($k in $pair.Keys) { & $ADB push "$src\$k" "/data/local/tmp/magisk/$($pair[$k])" }
& $ADB shell chmod -R 755 /data/local/tmp/magisk
```

This runs **Magisk's own patching script** — the same code the app uses — without needing to drive the app UI.

### 9.4 Run the patch

```powershell
& $ADB shell "cd /data/local/tmp/magisk && `
  KEEPVERITY=false KEEPFORCEENCRYPT=false PATCHVBMETAFLAG=false `
  RECOVERYMODE=false LEGACYSAR=false `
  sh boot_patch.sh /sdcard/Download/boot_b.img"
```

Actual output on the target device (abridged):

```text
- Unpacking boot image
HEADER_VER      [4]
KERNEL_SZ       [37411328]
RAMDISK_SZ      [1567262]
OS_VERSION      [13.0.0]
OS_PATCH_LEVEL  [2026-01]
PAGESIZE        [4096]
VBMETA
- Checking ramdisk status
- Stock boot image detected
- Patching ramdisk
Add file [init] (100750)
Create directory [overlay.d] (0750)
Add file [overlay.d/sbin/magisk.xz] (100644)
Add file [overlay.d/sbin/init-ld.xz] (100644)
Backup [init] -> [.backup/init.xz]
- Repacking boot image
Repack to boot image: [new-boot.img]
```

> The three `Failed to patch` lines that appear are the Samsung-specific kernel hexpatches (RKP, defex, PROCA) failing to apply on a Unisoc device. They are harmless and expected. The script then keeps the raw kernel to avoid bootloops on unusual devices.

Pull and verify:

```powershell
& $ADB pull /data/local/tmp/magisk/new-boot.img "$UNLOCK\magisk_patched_boot.img"
$b = [IO.File]::ReadAllBytes("$UNLOCK\magisk_patched_boot.img")
[Text.Encoding]::ASCII.GetString($b[0..7])    # must be "ANDROID!"
Get-FileHash "$UNLOCK\magisk_patched_boot.img" -Algorithm SHA256
```

---

## 10. Phase 6 — Write the patched image (BootROM, not fastboot)

### 10.1 Why not fastboot

On the target device, `fastboot flash boot_b <image>` hung indefinitely and finally reported:

```text
Fetching super (offset=0, size=100000)
```

This device's fastboot implementation does not handle partition writes reliably (even `getvar all` returns empty). Do not waste time fighting it — use the BootROM writer that already worked for the unlock.

### 10.2 Write via spd_dump

Copy the patched image into the `unlock` folder, then, after one more short Volume-Down entry:

```powershell
Set-Location $UNLOCK
& $SPD --verbose 2 --wait 300 `
  exec_addr 0x4ee8 `
  fdl fdl1-dl.bin 0x5000 `
  fdl fdl2-dl.bin 0x9efffe00 `
  exec w boot_b magisk_patched_boot.img reset
```

Observed: `spd_dump` exit 0, phone reset and booted back into Android automatically.

Use [`scripts/04-write-boot.ps1`](scripts/04-write-boot.ps1) for the watcher-driven version.

### 10.3 First boot check

```powershell
& $ADB shell getprop sys.boot_completed    # → 1
& $ADB shell getprop ro.boot.flash.locked   # → 0
```

At this point Magisk is installed but `su` may still be denied — that is Phase 7.

---

## 11. Phase 7 — Grant root (Magisk v31 explicit model)

Magisk v31 removed interactive `su` prompts. Root must be granted ahead of time in the Superuser tab. Symptom before granting:

```text
$ su -c id
Permission denied
$ magisk --path
/debug_ramdisk          ← this proves Magisk IS loaded
```

### Grant via the app UI (drivable from ADB)

1. Unlock the screen (`input keyevent 26`, then `input keyevent 82`).
2. Launch Magisk: `am start -n com.topjohnwu.magisk/.ui.MainActivity`.
3. A third-party overlay prompt may appear — force-stop the blocking app first if needed: `am force-stop com.hoffnung`.
4. Tap the **Superuser** tab (bottom nav).
5. Tap the **Grant Superuser** button (a floating action button).
6. Select **Shell** (`com.android.shell`) from the list.

The UI can be driven entirely with `uiautomator dump` + `input tap`; no physical screen press is required once ADB is up.

### Why the database CLI is not a shortcut

```sh
magisk --sqlite "INSERT OR REPLACE INTO policies (uid,policy,until_time) VALUES (2000,1,0);"
# → Accessed denied
```

The `--sqlite` interface is gated to the Magisk app's own UID. Use the Superuser tab.

---

## 12. Phase 8 — Verification (do not skip)

### 12.1 Live root proof

```powershell
& $ADB shell 'su -c id; su -c whoami; su -c "/data/local/tmp/magisk/magisk -v"'
```

Expected:

```text
uid=0(root) gid=0(root) groups=0(root) context=u:r:magisk:s0
root
31.1:MAGISK:R
```

### 12.2 Installed Magisk files

```powershell
& $ADB shell 'su -c "ls -la /data/adb/magisk"'
```

`/data/adb/magisk` containing `magisk`, `magiskboot`, `magiskinit`, `magiskpolicy`, `busybox`, owned by `root:root`, only exists when Magisk installed itself into the boot image.

### 12.3 Persistence test — the real proof

```powershell
& $ADB reboot
# wait for boot_completed = 1, then:
& $ADB shell 'su -c id'
& $ADB shell getprop ro.boot.flash.locked
```

Observed after a full reboot:

```text
uid=0(root) gid=0(root) groups=0(root) context=u:r:magisk:s0
0
```

A temporary root will fail here. This is the check that separates a real install from a one-shot exploit.

Use [`scripts/05-verify.ps1`](scripts/05-verify.ps1) to run all checks in one shot.

---

## 13. Rollback / unroot

### Remove root, keep the unlock

Restore the original `boot_b` through BootROM (one short Volume-Down entry):

```powershell
Set-Location $UNLOCK
& $SPD --verbose 2 --wait 300 `
  exec_addr 0x4ee8 `
  fdl fdl1-dl.bin 0x5000 `
  fdl fdl2-dl.bin 0x9efffe00 `
  exec w boot_b boot_b.bin reset
```

Or, inside Android, open Magisk → **Uninstall Magisk** → **Restore Images** if an original image is stored.

### Re-lock the bootloader

Only after restoring the **original** `splloader`, `uboot`, and `misc` from `BACKUP/bootloader-originals`:

```powershell
& $SPD --verbose 2 --wait 300 `
  exec_addr 0x4ee8 `
  fdl fdl1-dl.bin 0x5000 `
  fdl fdl2-dl.bin 0x9efffe00 `
  exec w splloader splloader.bin w uboot uboot.bin w misc misc.bin reset
```

Verify: `getprop ro.boot.flash.locked` → `1`.

> Re-locking with a patched boot image will not boot. Restore everything first.

### Bootloop recovery

If the phone will not boot after a write, it is almost certainly still reachable in download mode. Do **not** factory reset. Re-enter BootROM mode with the Volume-Down combo and rewrite the known-good backed-up image. The BootROM is read-only silicon and cannot be damaged by flashing.

---

## 14. Failure modes encountered (and fixes)

| Symptom | Cause | Fix |
|---|---|---|
| `find port failed` | Phone not in download mode, or bad cable/port | Repeat the combo 5–10 times; use a data cable and a direct PC port |
| Charging icon, no USB device | Phone is off and only drawing power | Wall-charge 45–60 min; use the same known-good data cable |
| `fastboot oem unlock` → `Unlock bootloader fail.` | No fastboot unlock on Unisoc | Use the BootROM `spd_dump` stages |
| `fastboot flash` hangs on `Fetching super` | Broken fastboot partition handling | Write with `spd_dump` instead |
| Stage 2 `exit 1` | PowerShell treating native stderr as error | Ignore; verify with stage 3's state byte |
| `init_boot` dump all zeros | Partition unused on this device | Patch `boot` instead |
| `su` → Permission denied after boot | Magisk v31 explicit-grant model | Grant Shell in Superuser tab |
| `magisk --sqlite` → Accessed denied | CLI gated to app UID | Use the app UI |
| `com.hoffnung` overlay prompt blocks app | Third-party overlay manager | `am force-stop com.hoffnung`, relaunch Magisk |
| Screen locks while driving UI | Idle timeout | `input keyevent 26` then `82`, continue |
| Dialer missing after unlock | Wipe removed a user-installed dialer | Install Fossify Phone and set the DIALER role holder |
| SMS codes never arrive | Transsion `Griffin/ComponentManager` drops `SMS_DELIVER` to third-party apps | Promote the SMS app to `/system/priv-app` with a Magisk module; see the debloat playbook's `docs/07-comms-recovery.md` |

Full details in [`docs/TROUBLESHOOTING.md`](docs/TROUBLESHOOTING.md).

---

## 15. Rules that prevented breakage

1. **Read-only probe before every write.** The `chip_uid` + `miscdata` probe confirmed the port and current state before stage 1.
2. **Hash every binary before flashing.** The patched SPL was regenerated from the phone's own backup and hash-compared before it was trusted.
3. **One variable at a time.** When `init_boot` was empty, the root cause was identified by checking magic bytes, not by guessing.
4. **Never flash another phone's image.** Active slot differed from the other slot, so only `_b` was touched.
5. **Every write had a rollback file on disk before it ran.**
6. **No OTA while rooted.** OTA would overwrite the patched boot image and can re-lock the bootloader.

---

## 16. Credits and references

- **Magisk** — topjohnwu and contributors; `boot_patch.sh` from the official APK; [documentation](https://topjohnwu.github.io/Magisk/).
- **spd_dump / spreadtrum_flash** — TomKing062 and ilyakurdyukov; BootROM/FDL tooling and the CVE-2022-38694 bypass.
- **Unisoc-SU community** — documentation of the EngineerMode vulnerability class (alternative root path, not used here because the bootloader was unlocked).
- **Wikimedia Commons / AOSP** — official itel and Android logos.

See [`docs/CREDITS.md`](docs/CREDITS.md) for exact source URLs and licenses.
