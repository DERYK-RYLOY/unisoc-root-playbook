# Troubleshooting and recovery paths

## No port appears after the Volume-Down combo

Check, in this order:

1. Is the phone **fully off**? A screen showing a charging icon means it is off — that is correct.
2. Is the cable a **data** cable? Use the same cable that previously gave you ADB.
3. Is the cable plugged **directly into the PC**? No hub, no monitor port.
4. Did you **unplug first**, then hold Volume Down, then plug in? Pressing the button while already connected does nothing.
5. Did you hold for **20–30 seconds**? Short holds often fail.
6. Repeat **5–10 times**. The reference device needed ~11 attempts.
7. Check `Get-PnpDevice -Class Ports` for `SPRD U2S Diag (COMx)`. If you instead see `Unknown USB Device (Device Descriptor Request Failed)`, the cable/port is at fault.

If the phone has been in download mode for hours its battery may be flat — download mode does not charge. Wall-charge 45–60 minutes, then retry.

## `find port failed`

Means `spd_dump` could not open the diag port. Same checklist as above. Also confirm the SPRD driver is installed:

```powershell
Get-PnpDevice -Class Ports | Where-Object { $_.FriendlyName -match 'SPRD U2S Diag' }
```

## `fastboot oem unlock` fails / `fastboot flashing unlock` unknown

Expected on UNISOC. These are not supported. Use the BootROM unlock stages in [PLAYBOOK.md §6](../PLAYBOOK.md#6-phase-2--bootloader-unlock-four-staged-writes).

## `fastboot flash` hangs on `Fetching super`

This device's fastboot is broken for partition writes. Kill the stuck process:

```powershell
Get-CimInstance Win32_Process | Where-Object { $_.Name -eq 'fastboot.exe' } |
  ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
```

Then write the image with `spd_dump` instead. Do not retry fastboot repeatedly — each attempt can leave an orphaned process holding the USB interface.

## Stage 2 reports `exit 1`

PowerShell treats native stderr output from `spd_dump` as an error record. Judge stage 2 by stage 3's state byte, not the exit code.

## `m_check.bin` / `m2.bin` interpretation

```powershell
$b = [IO.File]::ReadAllBytes('m2.bin')
($b | Where-Object { $_ -ne 0 }).Count
```

- `0` → locked. Do not continue.
- `> 0` (typically 63/64 on this device) → unlocked.

## `init_boot` dump is all zeros

Not a failed dump — that partition is unused on this device. Check the `boot` image magic instead:

```powershell
$b = [IO.File]::ReadAllBytes('boot_b.bin')
[Text.Encoding]::ASCII.GetString($b[0..7])   # ANDROID!
```

Patch `boot_b`. See [PLAYBOOK.md §8.3](../PLAYBOOK.md#52-decision-point-boot-vs-init_boot).

## "Failed to patch" during Magisk patching

Those three lines are Samsung-specific kernel hexpatches (RKP, defex, PROCA) that do not apply on Unisoc. Harmless. Confirm success by checking that `new-boot.img` exists and starts with `ANDROID!`.

## `su -c id` → Permission denied, but `magisk --path` works

Magisk is installed. The shell simply has not been granted superuser. Grant **Shell** (`com.android.shell`) in the Magisk Superuser tab. See [PLAYBOOK.md §11](../PLAYBOOK.md#11-phase-7--grant-root-magisk-v31-explicit-model).

## `magisk --sqlite` → Accessed denied

The SQLite CLI is restricted to the Magisk app's UID. Use the Superuser tab UI.

## Magisk UI blocked by an overlay prompt

A third-party app (`com.hoffnung` on the reference device) may intercept Magisk's overlay request:

```powershell
& $ADB shell 'am force-stop com.hoffnung'
& $ADB shell 'am start -n com.topjohnwu.magisk/.ui.MainActivity'
```

## Screen locks while driving the UI

```powershell
& $ADB shell 'input keyevent 26'
& $ADB shell 'input keyevent 82'
```

If a PIN/pattern is set, the user must unlock it once.

## After reboot ADB disappears

The unlock wiped data, so USB debugging was reset. Complete the setup wizard and re-enable Developer Options + USB debugging. Expected behavior.

---

## Recovery paths

### Bootloop after writing a boot image

The phone is almost certainly still reachable in download mode. Do **not** factory reset.

1. Re-enter BootROM mode with the Volume-Down combo.
2. Rewrite the known-good backed-up image:

```powershell
Set-Location $UNLOCK
& $SPD --verbose 2 --wait 300 exec_addr 0x4ee8 `
  fdl fdl1-dl.bin 0x5000 fdl fdl2-dl.bin 0x9efffe00 `
  exec w boot_b boot_b.bin reset
```

### Phone stuck in download mode with a black screen

A wrong u-boot is installed. The BootROM is read-only and unbreakable by flashing. Rewrite the original u-boot:

```powershell
& $SPD --verbose 2 --wait 300 exec_addr 0x4ee8 `
  fdl fdl1-dl.bin 0x5000 fdl fdl2-dl.bin 0x9efffe00 `
  exec w uboot uboot_bak.bin reset
```

The reference device had an automatic restore watcher for exactly this case (`PHONE_RESTORE\RESTORE.bat`) plus a documented shop handoff: write the 3,145,728-byte `uboot_bak.bin` to the `uboot` partition with any SPD-capable box.

### Remove root but keep the unlock

Restore the original `boot_b` via `spd_dump`, or use Magisk → Uninstall → Restore Images.

### Re-lock the bootloader

Restore original `splloader`, `uboot`, and `misc` from `BACKUP\bootloader-originals` first, then write them via `spd_dump`. Verify `ro.boot.flash.locked` returns `1`. Re-locking with a patched boot image will not boot.
