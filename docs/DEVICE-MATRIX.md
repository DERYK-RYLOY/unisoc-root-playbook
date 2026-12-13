# Device matrix — what transfers and what must be re-derived

## Reference device

| Item | Value |
|---|---|
| Brand / model | itel A665L (marketed as itel A70) |
| Build ID | `A665L-SE673SBCEFHJKLMNOPQRSTUVWX-TGo-OP-260116V1755` |
| Chipset | UNISOC / Spreadtrum SC9863A |
| Platform (`ro.board.platform`) | `sp9863a` |
| USB VID/PID (ADB) | `VID_1782 / PID_4003` |
| USB VID/PID (download) | `VID_1782 / PID_4D00` → `SPRD U2S Diag (COMx)` |
| USB VID/PID (fastboot) | `VID_18D1 / PID_4EE0` |
| Android | 13 |
| Slots | A/B, active `_b` |
| Boot header version | 4 |
| Ramdisk location | `boot` (`init_boot` present but all zeros) |

## Transferable without changes

These steps are essentially the same across the UNISOC/Spreadtrum family:

- The four-stage BootROM unlock using `spd_dump` and `exec_addr 0x4ee8`.
- The read-only `miscdata` probe and its interpretation (64 zeros = locked; 63/64 non-zero = unlocked).
- The need for a physical Volume-Down + USB entry into download mode.
- The `stage1` trick of writing `fdl2-cboot.bin` so the device remains in download mode for later stages.
- The post-unlock data wipe and re-enabling of USB debugging.
- Writing images with `spd_dump` instead of fastboot when fastboot is broken.
- The Magisk v31 explicit superuser grant model.

## Must be re-derived on every device

Never copy these from this repo to another phone:

1. **FDL files and addresses** — `fdl1-dl.bin`, `fdl2-dl.bin`, load addresses (`0x5000`, `0x9efffe00`), and the `exec_addr` bypass address. Confirm against the tool's documentation for your chipset.
2. **Patched SPL** — generated from **that phone's** `splloader.bin`; hash-compare before use.
3. **Original u-boot / misc / boot images** — dump from the target; never reuse another phone's.
4. **Active slot** — read `ro.boot.slot_suffix`; patch and write that slot.
5. **Ramdisk partition** — check `boot` vs `init_boot` by inspecting the image magic and contents.
6. **Slot similarity** — hash `boot_a` and `boot_b`; only patch the active slot unless they are identical.

## Other brands in the same family

itel, Tecno, Infinix, and other Transsion-group devices frequently share SC9863A / T603 / UMS312 platforms. The USB VID `1782` (Spreadtrum) and the `SPRD U2S Diag` port are strong indicators that this playbook applies.

## Strong signs this playbook does NOT apply

- `ro.board.platform` = `qcom` / `msm*` → Qualcomm; use EDL/fastboot methods.
- `ro.board.platform` = `mt*` → MediaTek; use MTK download mode tools.
- `spd_dump --wait` never finds a port even with the correct combo → BootROM may be locked or the drivers/cable are wrong.
- `exec_addr 0x4ee8` probe reports signature verification failure → the bypass does not apply to that BootROM revision.

## A note on firmware

The exact official firmware for the reference build is a ~7.3 GB PAC file. If you need a stock image, download it only from a reputable source and verify the build ID against `ro.build.display.id` before flashing anything. Do not flash a different build's `boot` or `vbmeta` onto your phone.
